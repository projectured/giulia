load_helpers("Example", "GitUse", "NewServerUse")

using Sockets

"The target of a link, or `nothing` when the link went away."
tryreadlink(path) = try readlink(path) catch; nothing end

"The numbers of the holders of a server: the processes under it with the name `holder`."
list_holders(server) = [process.id for process in list_process_tree(getpid(server)) if process.name == "holder"]

"""
Whether a server has one holder and no next one. The next holder is a copy of the process of the request that made it, and it has the name `request` until
it runs. So a server with a process of this name can still get another holder.
"""
function has_one_holder(server)
    names = [process.name for process in list_process_tree(getpid(server))]
    return count(==("holder"), names) == 1 && !("request" in names)
end

"""
Call a function with a function that sends a command to a new server, the process of the server and the folder of its store. `holders` and `pause` are
the settings `GIULIA_HOLDERS` and `GIULIA_HOLDER_PAUSE` of the server, and `nothing` leaves a setting out.
"""
function with_holders(action; holders = nothing, pause = nothing, seed = 0)
    mktempdir() do folder
        server = withenv(() -> start_new_server(folder; seed), "GIULIA_HOLDERS" => holders, "GIULIA_HOLDER_PAUSE" => pause)
        try
            action((arguments...; input = "") -> send_command(folder, arguments...; input), server, folder)
        finally
            kill(server, Base.SIGKILL)
            wait(server)
        end
    end
end

"The program of a branch in the answer of `show`."
read_program(send, branch) = parse(Int, match(r"^# program (\d+)", last(send("show", branch)))[1])

"The answer of each command of a sequence that goes each path of a request."
function answer_commands(send)
    answers = Tuple{Int,String}[]
    ask(arguments...; input = "") = push!(answers, send(arguments...; input))
    ask("set", "main"; input = EXAMPLE)
    ask("show", "main"), ask("show", "main", "--numbers"), ask("show", "main", "wrap")
    ask("test", "main")
    ask("uses", "main", "wrap(Int)"), ask("list", "main"), ask("list", "main", "position", "--in", "main.gl")
    ask("branch", "agent-a", "main")
    ask("set", "agent-a"; input = replace(EXAMPLE, "< 100" => "< 50"))
    ask("compare", "main", "agent-a")
    ask("rename", "agent-a", "wrap", "turn")
    ask("merge", "agent-a", "main")
    ask("set", "main", "model/other.gl"; input = "const OTHER = 1\n\nfunction clip(position::Int)\n    return rem(position, 100)\nend\n")
    ask("move", "main", "OTHER", "main.gl")
    ask("bind", "main", "turn(Int)", "clip(Int)")
    ask("delete", "main", "model/other.gl")
    ask("set", "main"; input = "function test_clip()\n    return clip(100) == 1\nend\n")
    ask("explain", "main", "test_clip")
    mktempdir() do files
        git(files, "init", "-q", "-b", "main")
        ask("save", "main", files)
    end
    # `collect` changes the lines and the records of the programs that stay, so the holder of main must not answer from its program.
    ask("collect"), ask("show", "main"), ask("set", "main"; input = "const AFTER = 1"), ask("show", "main", "--numbers")
    ask("delete-branch", "agent-a")
    ask("show", "agent-a"), ask("set", "agent-a"; input = "const A = 1")
    ask("merge", "nobody", "main"), ask("tset", "main")
    return answers
end

@testset "holders" begin
    @testset "each command gives the answer that it gives without holders" begin
        answer(send, server, has_holders) = (answers = answer_commands(send); @test isempty(list_holders(server)) != has_holders; answers)
        without = with_holders((send, server, folder) -> answer(send, server, false); holders = "0", seed = 1)
        with = with_holders((send, server, folder) -> answer(send, server, true); seed = 1)
        @test length(with) == length(without)
        for (one, other) in zip(with, without)
            @test one == other
        end
    end

    @testset "a read keeps the holder, and an edit makes the next one" begin
        with_holders() do send, server, folder
            send("set", "main"; input = EXAMPLE)
            @test wait_until(() -> has_one_holder(server))
            first_holder = only(list_holders(server))
            @test startswith(last(send("show", "main")), "# program 2") && first(send("list", "main")) == 0
            @test list_holders(server) == [first_holder]
            @test first(send("set", "main"; input = replace(EXAMPLE, "< 100" => "< 50"))) == 0
            @test wait_until(() -> has_one_holder(server) && list_holders(server) != [first_holder])
            @test wait_until(() -> !isdir("/proc/$first_holder"))
            @test startswith(last(send("show", "main")), "# program 3") && contains(last(send("show", "main", "wrap")), "< 50")
        end
    end

    @testset "a holder keeps no connection to the store, and its files stay as many after many edits" begin
        with_holders() do send, server, folder
            list_files(holder) = [something(tryreadlink("/proc/$holder/fd/$file"), "") for file in readdir("/proc/$holder/fd")]
            set_limit(limit) = @test first(send("set", "main"; input = replace(EXAMPLE, "< 100" => "< $limit"))) == 0
            send("set", "main"; input = EXAMPLE), set_limit(50)
            @test wait_until(() -> has_one_holder(server))
            files = list_files(only(list_holders(server)))
            foreach(set_limit, 51:60)
            @test wait_until(() -> has_one_holder(server))
            @test length(list_files(only(list_holders(server)))) == length(files)
            @test !any(file -> contains(file, "store.sqlite"), files)
        end
    end

    @testset "the server closes a connection that ends before its request" begin
        with_holders() do send, server, folder
            send("show", "main")
            count_files() = length(readdir("/proc/$(getpid(server))/fd"))
            @test wait_until(() -> !any(process -> process.name == "request", list_process_tree(getpid(server))))
            before = count_files()
            # Three bytes, and a header whose arguments do not come.
            for bytes in (UInt8[1, 2, 3], [collect(reinterpret(UInt8, [100, 3])); UInt8('s')])
                socket = Sockets.connect(joinpath(folder, "socket"))
                write(socket, bytes)
                close(socket)
            end
            @test wait_until(() -> count_files() == before)
            @test first(send("show", "main")) == 0
        end
    end

    @testset "two edits of a branch at the same time both hold" begin
        with_holders() do send, server, folder
            send("set", "main"; input = EXAMPLE)
            number = string(read_program(send, "main"))
            edit(name) = @async send_request(folder, ["set", "main", "--from", number], "function $name()\n    return 1\nend\n")
            edits = [edit("first_new"), edit("second_new")]
            @test all(edit -> first(fetch(edit)) == 0, edits)
            text = last(send("show", "main"))
            @test startswith(text, "# program 4") && contains(text, "first_new()") && contains(text, "second_new()")
            @test wait_until(() -> has_one_holder(server))
            @test first(send("set", "main"; input = "function third_new()\n    return 1\nend\n")) == 0
            @test contains(last(send("show", "main")), "first_new()")
        end
    end

    @testset "a request reads the program that another process gave the branch" begin
        # Another store writes the commits, because a program comes only from the files that `save` writes.
        with_holders() do send_other, other_server, other_folder
            with_holders() do send, server, folder
                mktempdir() do files
                    git(files, "init", "-q", "-b", "main")
                    send_other("set", "main"; input = EXAMPLE), send_other("save", "main", files), commit_folder(files)
                    send("load", files, "main")
                    @test startswith(last(send("show", "main")), "# program 2")
                    @test wait_until(() -> has_one_holder(server))
                    old = only(list_holders(server))
                    send_other("set", "main"; input = replace(EXAMPLE, "< 100" => "< 50")), send_other("save", "main", files), commit_folder(files)
                    # A copy of the server answers `load`, and the holder of main has the old program.
                    @test contains(last(send("load", files, "main")), "\"commits\": 1")
                    @test contains(last(send("show", "main", "wrap")), "< 50")
                    @test wait_until(() -> !(old in list_holders(server)))
                    @test first(send("set", "main"; input = "function new_one()\n    return 1\nend\n")) == 0
                    text = last(send("show", "main"))
                    @test contains(text, "< 50") && contains(text, "new_one()")
                end
                # Another branch at the place of a deleted one.
                send("branch", "agent-a", "main")
                send("set", "agent-a"; input = "function only_in_a()\n    return 1\nend\n")
                @test contains(last(send("show", "agent-a")), "only_in_a()")
                send("delete-branch", "agent-a"), send("branch", "agent-a", "main")
                @test !contains(last(send("show", "agent-a")), "only_in_a()")
            end
        end
    end

    @testset "a holder ends after the pause" begin
        with_holders(; pause = "1") do send, server, folder
            send("set", "main"; input = EXAMPLE)
            @test wait_until(() -> isempty(list_holders(server)))
            @test startswith(last(send("show", "main")), "# program 2")
        end
    end

    @testset "the holder that waited longest ends when a new one would be holder N + 1" begin
        with_holders(; holders = "2") do send, server, folder
            send("set", "main"; input = EXAMPLE), send("branch", "agent-a", "main"), send("branch", "agent-b", "main")
            @test wait_until(() -> has_one_holder(server))
            holder_of_main = only(list_holders(server))
            send("show", "agent-a")
            @test wait_until(() -> length(list_holders(server)) == 2)
            send("show", "agent-b")
            @test wait_until(() -> length(list_holders(server)) == 2 && !(holder_of_main in list_holders(server)))
            @test all(branch -> startswith(last(send("show", branch)), "# program 2"), ("main", "agent-a", "agent-b"))
        end
    end
end
