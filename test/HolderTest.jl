load_helpers("Example", "GitUse", "HolderKills", "NewServerUse")

using Sockets

"The target of a link, or `nothing` when the link went away."
tryreadlink(path) = try readlink(path) catch; nothing end

"The numbers of the holders of a server: the processes under it with the name `holder`."
list_holders(server) = [process.id for process in list_process_tree(getpid(server)) if process.name == "holder"]

"Whether one of some holders ended, and another process took its place. The system can leave a process out of the list while another one ends, so the list alone does not show it."
has_other_holder(server, holders) = any(holder -> !ispath("/proc/$holder"), holders) && length(list_holders(server)) == length(holders)

"""
Whether a server has one holder and no next one. The next holder is a copy of the process of the request that made it, and it has the name `request` until
it runs. So a server with a process of this name can still get another holder. A holder has its name before it reads its program, and it waits for a request
after it closed the store.
"""
function has_one_holder(server)
    processes = filter(process -> process.name in ("holder", "request"), list_process_tree(getpid(server)))
    length(processes) == 1 && only(processes).name == "holder" || return false
    holder = only(processes).id
    is_waiting = contains(try read("/proc/$holder/stat", String) catch; "" end, ") S ")
    return is_waiting && !any(file -> contains(file, "store.sqlite"), list_open_files(holder))
end

"The settings with which the server of a test searches for free memory after each 100 values. An agent has none of them."
const MEMORY_SETTINGS = ("GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY")

"""
Call a function with a function that sends a command to a new server, the process of the server and the folder of its store. `holders` and `pause` are
the settings `GIULIA_HOLDERS` and `GIULIA_HOLDER_PAUSE` of the server, and `nothing` leaves a setting out. With `searches_seldom`, the server searches for
free memory as the one of an agent, and not after each 100 values. `search_reserve` is the setting `GIULIA_SEARCH_RESERVE`. With `store`, the server starts with
a copy of the store in this folder.
"""
function with_holders(action; holders = nothing, pause = nothing, seed = 0, searches_seldom = false, search_reserve = nothing, store = nothing)
    memory_settings = searches_seldom ? [name => nothing for name in MEMORY_SETTINGS] : []
    mktempdir() do folder
        store === nothing || foreach(name -> isfile(joinpath(store, name)) && cp(joinpath(store, name), joinpath(folder, name)), readdir(store))
        server = withenv(() -> start_new_server(folder; seed), "GIULIA_HOLDERS" => holders, "GIULIA_HOLDER_PAUSE" => pause,
                         "GIULIA_SEARCH_RESERVE" => search_reserve, memory_settings...)
        try
            action((arguments...; input = "") -> send_command(folder, arguments...; input), server, folder)
        finally
            kill(server, Base.SIGKILL)
            wait(server)
        end
    end
end

"Send a request to a server and return its connection. The agent of the command always waits for its answer, and a test here must not."
function start_request(folder, arguments...)
    text = join(argument * '\0' for argument in (arguments..., pwd()))
    connection = Sockets.connect(joinpath(folder, "socket"))
    write(connection, sizeof(text), -(length(arguments) + 1), text)
    return connection
end

"The files that a process has open."
list_open_files(process) = [something(tryreadlink("/proc/$process/fd/$file"), "") for file in readdir("/proc/$process/fd")]

"The memory in MB that a process has and that no file has."
read_own_memory(process) = parse(Int, match(r"RssAnon:\s+(\d+)", read("/proc/$process/status", String))[1]) ÷ 1024

"The value of a function, and the largest memory in MB that a process under a server had while it ran."
function measure_largest_memory(action, server)
    task = Threads.@spawn action()
    largest = 0
    while !istaskdone(task)
        for process in list_process_tree(getpid(server))
            # A process can end before the read, and a process that ended has no memory.
            found = match(r"VmHWM:\s+(\d+)", try read("/proc/$(process.id)/status", String) catch; "" end)
            largest = max(largest, found === nothing ? 0 : parse(Int, found[1]) ÷ 1024)
        end
        sleep(0.005)
    end
    return fetch(task), largest
end

"""
What is wrong with the holders of a server that must have one holder with less than 50 MB: "" or, when the time is over, the processes under the server, each
with its state, its memory in MB and the files of the store that it has open.
"""
function find_holder_fault(server)
    wait_until(() -> has_one_holder(server) && read_own_memory(only(list_holders(server))) < 50) && return ""
    processes = list_process_tree(getpid(server))
    return join(["$(length(processes)) processes"; map(describe_process, processes)], "; ")
end

function describe_process(process)
    try
        state = match(r"State:\s+(\S)", read("/proc/$(process.id)/status", String))[1]
        files = [basename(file) for file in list_open_files(process.id) if contains(file, "store.sqlite")]
        return join(["$(process.name) $(process.id) in $(process.parent)"; state; "$(read_own_memory(process.id)) MB"; files], ' ')
    catch
        return "$(process.name) $(process.id) ended"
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
            set_limit(limit) = @test first(send("set", "main"; input = replace(EXAMPLE, "< 100" => "< $limit"))) == 0
            send("set", "main"; input = EXAMPLE), set_limit(50)
            @test wait_until(() -> has_one_holder(server))
            files = list_open_files(only(list_holders(server)))
            foreach(set_limit, 51:60)
            @test wait_until(() -> has_one_holder(server))
            @test length(list_open_files(only(list_holders(server)))) == length(files)
            @test !any(file -> contains(file, "store.sqlite"), files)
        end
    end

    # The program of the deleted branch has a larger number than the one that the new branch with its name starts from.
    @testset "a branch that was deleted after an edit and made again has no holder of the old program" begin
        edit = "const A = 1\n\nfunction wrap(position::Int)\n    return position\nend\n"
        late_text = replace(EXAMPLE, "< 100" => "< 60") * "\nfunction test_late()\n    return wrap(70) == 0\nend\n"
        # The numbers of the programs and of the versions count what the store made before.
        hide_numbers((code, answer)) = (code, replace(answer, r"(# program |\"(?:program|from|source|target|old|new)\": )\d+" => s"\1"))
        ask(send) = [hide_numbers(send(arguments...; input)) for (input, arguments...) in (
            ("", "show", "agent-a"), ("", "uses", "agent-a", "wrap(Int)"), ("", "test", "agent-a"), (late_text, "set", "agent-a"), ("", "show", "agent-a"), ("", "test", "agent-a"), ("", "compare", "main", "agent-a"))]
        make_branches(send) = (send("set", "main"; input = EXAMPLE), send("branch", "agent-a", "main"))
        expected = with_holders((send, server, folder) -> (make_branches(send); ask(send)))
        for is_deleted_during_tests in (false, true)
            with_holders() do send, server, folder
                has_holders(count) = wait_until(() -> filter(in(("holder", "request")), [process.name for process in list_process_tree(getpid(server))]) == fill("holder", count))
                make_branches(send)
                @test has_holders(2)
                if is_deleted_during_tests
                    wait_text = """
                        \nconst LIBC = "libc.so.6"

                        function make_folder(path::String)
                            return ccall((:mkdir, LIBC), Int32, (Ptr{UInt8}, UInt32), path, UInt32(448)) == Int32(0)
                        end

                        function has_file(path::String)
                            return ccall((:access, LIBC), Int32, (Ptr{UInt8}, Int32), path, Int32(0)) == Int32(0)
                        end

                        function test_wait()
                            declares(outside_effect)
                            make_folder("$folder/started")
                            while !has_file("$folder/go")
                                ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(1000))
                            end
                            return true
                        end
                        """
                    running = @async send("set", "agent-a"; input = edit * wait_text)
                    @test wait_until(() -> ispath("$folder/started")) && first(send("delete-branch", "agent-a")) == 0
                    touch("$folder/go")
                    fetch(running)
                else
                    @test first(send("set", "agent-a"; input = edit)) == 0 && has_holders(2)
                    @test first(send("delete-branch", "agent-a")) == 0
                end
                @test has_holders(1) && first(send("show", "agent-a")) == 1
                @test first(send("branch", "agent-a", "main")) == 0 && has_holders(2)
                holders = list_holders(server)
                # A request that finds another program in its holder ends it.
                @test first(send("test", "agent-a")) == 0 && has_holders(2) && list_holders(server) == holders
                @test ask(send) == expected
            end
        end
    end

    @testset "the first holder of a new branch takes the place of a holder with the same name" begin
        with_holders() do send, server, folder
            send("set", "main"; input = EXAMPLE), send("branch", "agent-a", "main"), send("set", "agent-a"; input = "const A = 1")
            @test wait_until(() -> length(list_holders(server)) == 2)
            # An edit that runs while a request deletes the branch leaves such a holder. Its program has a larger number than the one of the new branch.
            run_store_query(folder, "DELETE FROM branches WHERE name = 'agent-a'")
            before = list_holders(server)
            @test first(send("branch", "agent-a", "main")) == 0
            @test wait_until(() -> has_other_holder(server, before))
            holders = list_holders(server)
            @test first(send("show", "agent-a")) == 0 && send("show", "agent-a", "A") == (1, "{\"error\": \"the program has no A\"}\n")
            @test list_holders(server) == holders
        end
    end

    @testset "a new branch gets a copy of the holder of its source" begin
        with_holders() do send, server, folder
            has_holders(count) = wait_until(() -> filter(in(("holder", "request")), [process.name for process in list_process_tree(getpid(server))]) == fill("holder", count))
            send("set", "main"; input = EXAMPLE)
            @test wait_until(() -> has_one_holder(server))
            holder_of_main = only(list_holders(server))
            @test first(send("branch", "agent-a", "main")) == 0 && has_holders(2)
            holders = list_holders(server)
            @test holder_of_main in holders
            # A read of the branch needs no new holder, and an edit changes only its own branch.
            @test send("show", "agent-a") == send("show", "main") && list_holders(server) == holders
            @test first(send("set", "agent-a"; input = "const A = 1")) == 0 && has_holders(2)
            @test contains(last(send("show", "agent-a")), "const A = 1") && !contains(last(send("show", "main")), "const A = 1")
            @test holder_of_main in list_holders(server)
            # A branch that goes away at once, and then others with its name: one from a newer program, and one from an older program.
            @test first(send("branch", "agent-b", "main")) == 0 && first(send("delete-branch", "agent-b")) == 0
            @test first(send("show", "agent-b")) == 1
            @test first(send("branch", "agent-b", "agent-a")) == 0 && contains(last(send("show", "agent-b")), "const A = 1")
            @test first(send("delete-branch", "agent-b")) == 0 && first(send("branch", "agent-b", "main")) == 0
            @test send("show", "agent-b") == send("show", "main")
            # A refused request makes no branch and no holder.
            @test has_holders(3) && first(send("branch", "agent-b", "main")) == 1 && has_holders(3)
            # After a `collect`, the holder of the new branch must not answer from its program.
            @test first(send("branch", "agent-c", "main")) == 0 && first(send("collect")) == 0
            @test contains(last(send("set", "agent-c"; input = "function test_own()\n    return wrap(1) == wrap(1)\nend\n")), "\"problems\": []")
            @test contains(last(send("show", "agent-c")), "test_own()") && !contains(last(send("show", "main")), "test_own()")
        end
        # A source without a holder gives none to the new branch.
        mktempdir() do folder
            with_new_server(send -> send("set", "main"; input = EXAMPLE), folder)
            with_new_server(folder) do send
                @test first(send("branch", "agent-a", "main")) == 0 && send("show", "agent-a") == send("show", "main")
            end
        end
    end

    # An edit with the text of `get_size` gives the method another tree until the field has its struct. Then the method has its old tree and its old answer again.
    # The holder of main read the records of the method for this, and after it agent-a stores one more.
    @testset "a holder finds an answer that another branch stored" begin
        size = "struct Item\n    size::Int\nend\n\nfunction get_size(item::Item)\n    return item.size + get_step()\nend\n\n"
        step(value) = "function get_step()\n    return $value\nend\n"
        # The number behind each command is the count of the branches.
        in_an_edit = [("set main", size * step("1"), 1), ("branch agent-a main", "", 2), ("set main", size * "const AFTER = 1\n", 2),
                      ("set agent-a", step("1.5"), 2), ("set main", step("1.5"), 2)]
        # `uses` checks a caller again when the function has two methods. Each holder computes the same answer for it, and the next edit of each branch keeps it.
        other_method = "function get_step(scale::Int)\n    return scale\nend\n"
        in_a_read = [("set main", size * step("1") * other_method, 1), ("branch agent-a main", "", 2), ("set agent-a", "const FIRST = 1\n", 2), ("uses main get_step()", "", 2),
                     ("uses agent-a get_step()", "", 2), ("set agent-a", "const NEXT = 1\n", 2), ("set main", "const OTHER = 1\n", 2)]
        for commands in (in_an_edit, in_a_read)
            with_holders() do send, server, folder
                for (command, input, count) in commands
                    @test (command, first(send(split(command)...; input))) == (command, 0)
                    # Each branch has its holder, and no next one is on its way.
                    has_holders() = filter(in(("holder", "request")), [process.name for process in list_process_tree(getpid(server))]) == fill("holder", count)
                    @test (command, wait_until(has_holders)) == (command, true)
                end
                made_again = run_store_query(folder, """SELECT new.question % 64, text FROM records AS new JOIN records AS old ON old.question = new.question
                    AND old.answer = new.answer AND old.reads IS new.reads AND old.number < new.number JOIN texts ON texts.number = new.question / 64""")
                @test made_again == []
            end
        end
    end

    @testset "a holder answers a read after a refused read and after a fault in a read" begin
        # The server has one holder, so a request to the other branch would end the holder of main.
        with_holders(; holders = "1") do send, server, folder
            send("set", "main"; input = EXAMPLE), send("branch", "agent-a", "main"), send("set", "agent-a"; input = "const A = 1")
            shown = send("show", "main")
            @test wait_until(() -> has_one_holder(server))
            holder = only(list_holders(server))
            @test startswith(last(shown), "# program 2")
            files = sort!(list_open_files(holder))
            @test send("show", "main", "nothing_here") == (1, "{\"error\": \"the program has no nothing_here\"}\n")
            mktempdir() do other
                write(joinpath(other, "main.gl"), "const OTHER = 1\n")
                @test contains(last(send("save", "main", other)), "no `giulia save` wrote the files")
            end
            @test send("show", "main") == shown && list_holders(server) == [holder]
            # A branch whose program is not there is a fault of the store. The holder of main reads this program for the comparison.
            run_store_query(folder, "UPDATE branches SET program = 1000 WHERE name = 'agent-a'")
            code, answer = send("compare", "main", "agent-a")
            @test code == 1 && contains(answer, "a fault in the server: ") && contains(answer, "the store has no program or check 1000")
            @test send("show", "main") == shown && first(send("list", "main")) == 0 && list_holders(server) == [holder]
            @test wait_until(() -> sort!(list_open_files(holder)) == files)
            @test first(send("set", "main"; input = "const AFTER = 1")) == 0
        end
    end

    # The tests run in a copy of the request, whose memory goes away. The store shows what the request itself keeps: the next edit writes these answers into it.
    @testset "an edit writes nothing about the tests of other branches" begin
        with_holders() do send, server, folder
            # The list of the possible tests belongs to the store, so it has the tests of each branch, also of one that is gone.
            count_states() = only(only(run_store_query(folder, "SELECT COUNT(*) FROM states")))
            edit(branch, input, count) = @test contains(last(send("set", branch; input)), "\"passed\": $count, \"problems\": []")
            # The search for the tests of the first edit stays in the memory of the holder, so the second edit writes its answers.
            function count_written_states(branch)
                edit(branch, "function test_own()\n    return true\nend", 1)
                before = count_states()
                edit(branch, "const LIMIT = 2", 1)
                return count_states() - before
            end
            send("set", "main"; input = "const LIMIT = 1")
            foreach(branch -> send("branch", branch, "main"), ("first", "second", "third", "others"))
            expected = count_written_states("first")
            edit("others", join("function test_other_$index()\n    return $index > 0\nend\n" for index in 1:20), 20)
            @test count_written_states("second") == expected
            @test first(send("delete-branch", "others")) == 0
            @test count_written_states("third") == expected
        end
    end

    @testset "what the tests of an edit need stays in the memory of the next holder of the branch $branch" for branch in ("main", "agent-a")
        with_holders() do send, server, folder
            # The answers about the code that selects a method for a call. Only the search for what the tests reach asks for this code.
            count_selections() = only(only(run_store_query(folder, "SELECT COUNT(*) FROM states JOIN texts ON number = question / 64 WHERE question % 64 = ? AND text LIKE 'select %'",
                                                           Giulia.CompilerInJulia.ASK_CODE)))
            input = """
                abstract type Shape end
                struct Square <: Shape
                    side::Int
                end
                struct Line <: Shape
                    length::Int
                end
                function measure(shape::Square)::Int
                    return shape.side * shape.side
                end
                function measure(shape::Line)::Int
                    return shape.length
                end
                function add_sizes(shapes::Vector{Shape})::Int
                    sum = 0
                    for shape in shapes
                        sum = sum + measure(shape)
                    end
                    return sum
                end
                function test_sizes()
                    return add_sizes(Shape[Square(3), Line(4)]) == 13
                end
                """
            @test contains(last(send("set", "main"; input)), "\"passed\": 1, \"problems\": []")
            @test count_selections() == 0
            # A new branch gets the memory of its source, so its first edit writes the answer.
            branch == "main" || @test first(send("branch", branch, "main")) == 0
            @test contains(last(send("set", branch; input = "const LIMIT = 3")), "\"passed\": 1, \"problems\": []")
            @test count_selections() == 1
        end
    end

    # The run gets the names of the fields of each type that it can make. Only the process of the tests writes them, and it asks which own methods such a type has.
    @testset "what the names of a run need stays in the memory of the next holder" begin
        with_holders() do send, server, folder
            count_answers() = only(only(run_store_query(folder, "SELECT COUNT(*) FROM states WHERE question % 64 = ?", Giulia.CompilerInJulia.ASK_TAKES_PROPERTY)))
            input = """
                struct Box{T}
                    value::T
                end
                function wrap(value::T) where {T}
                    return Box{T}(value)
                end
                function test_wrap()
                    values = Any[1, "a"]
                    return length(fieldnames(typeof(wrap(values[1])))) == 1
                end
                """
            @test contains(last(send("set", "main"; input)), "\"passed\": 1, \"problems\": []")
            # The layout of a struct reads the answers for `getproperty(Any)` and for `setproperty!(Any)`.
            @test count_answers() == 2
            @test contains(last(send("set", "main"; input = "const LIMIT = 3")), "\"passed\": 1, \"problems\": []")
            # The answers for `getproperty(Box)` and for `setproperty!(Box)` came to them, and those for the two functions themselves, which name the methods for a name of a type.
            @test count_answers() == 6
        end
    end

    # The memory of a holder keeps the functions that can not run. Each edit below changes them. The random comparison `obstacles` of `run-comparisons.jl` does such edits with much work.
    @testset "a holder finds again what can not run after each change" begin
        make_step(name, result) = "function $name(x::Int)::Int\n    return $result\nend\n"
        program = make_step("first_step", "missing_first") * make_step("second_step", "missing_second") * make_step("both", "first_step(x) + second_step(x)") * make_step("select", "x") * """
            function open_it(x)::Any
                return x
            end
            function choose(x)::Int
                return select(open_it(x))
            end
            function test_both()
                return both(1) == 2
            end
            function test_choose()
                return choose(1) == 1
            end
            """
        mktempdir() do folder
            list_blocked(answer) = [found[1] => found[2] for found in eachmatch(r"\"test\": \"(\w+)\(\)\", \"error_in\": \"([^\"]*)\"", last(answer))]
            with_new_server(folder) do send
                "Do an edit, and return the blocked tests. Two answers about them must be equal."
                function change(arguments...; branch = "main", options...)
                    @test first(send(arguments...; options...)) == 0
                    blocked = list_blocked(send("test", branch))
                    @test list_blocked(send("test", branch)) == blocked
                    return blocked
                end
                @test change("set", "main"; input = program) == ["test_both" => "first_step(Int)"]
                @test change("rename", "main", "first_step", "third_step") == ["test_both" => "second_step(Int)"]
                @test change("set", "main"; input = make_step("second_step", "x")) == ["test_both" => "third_step(Int)"]
                # The new method has no error of its own, and the call in `choose` can select it.
                @test change("set", "main"; input = "function select(x::String)::Int\n    return both(1)\nend") == ["test_both" => "third_step(Int)", "test_choose" => "third_step(Int)"]
                @test change("delete", "main", "select(String)") == ["test_both" => "third_step(Int)"]
                @test first(send("branch", "side", "main")) == 0
                @test change("set", "side"; branch = "side", input = make_step("third_step", "x")) == []
                @test list_blocked(send("test", "main")) == ["test_both" => "third_step(Int)"]
                @test change("set", "main"; input = make_step("select", "both(x)")) == ["test_both" => "third_step(Int)", "test_choose" => "third_step(Int)"]
                @test change("merge", "side", "main") == []
                @test change("set", "main"; input = make_step("second_step", "missing_second")) == ["test_both" => "second_step(Int)", "test_choose" => "second_step(Int)"]
            end
            with_new_server(folder) do send
                @test list_blocked(send("test", "main")) == ["test_both" => "second_step(Int)", "test_choose" => "second_step(Int)"]
                @test first(send("set", "main"; input = make_step("select", "x"))) == 0
                @test list_blocked(send("test", "main")) == ["test_both" => "second_step(Int)"]
                @test contains(last(send("set", "main"; input = make_step("second_step", "x"))), "\"passed\": 2, \"problems\": [], \"blocked\": []")
            end
        end
    end

    # The stored code of `count_down` starts with the number of the names in its head. Here this number is too large, so each reader of the head has a fault. An edit
    # elsewhere does not read it, but the search for what the new tests reach does.
    @testset "a fault in the search for the tests of an edit loses no edit, and the next request reads the program again" begin
        make_test(name, count) = "function test_$name()\n    return count_down($count) == 0\nend"
        mktempdir() do folder
            change_count!(before, after) = run_store_query(folder, "UPDATE texts SET text = ? || substr(text, 4) WHERE substr(text, 1, 3) = ? AND number IN (SELECT answer FROM states WHERE question % 64 = ?)",
                                                           after, before, Giulia.CompilerInJulia.ASK_CODE)
            with_new_server(folder) do send
                @test first(send("set", "main"; input = "function count_down(n::Int)::Int\n    if n < 1\n        return 0\n    end\n    return count_down(n - 1)\nend")) == 0
            end
            change_count!("1:1", "1:9")
            with_new_server(folder) do send
                for (name, count) in (("three", 3), ("four", 4))
                    code, answer = send("set", "main"; input = make_test(name, count))
                    @test code == 0 && contains(answer, "\"tests\": {\"error\": \"a fault in the server: ")
                    @test contains(last(send("show", "main", "test_$name")), "count_down($count)")
                end
                # A branch with the setting `tests` takes no edit whose tests have no result.
                @test first(send("branch-settings", "main", "tests=all-pass")) == 0
                code, answer = send("set", "main"; input = make_test("five", 5))
                @test code == 1 && contains(answer, "\"refused\": {\"setting\": \"tests=all-pass\"") && contains(answer, "a fault in the server: ")
                @test first(send("show", "main", "test_five")) == 1
                change_count!("1:9", "1:1")
                code, answer = send("set", "main"; input = make_test("six", 6))
                @test code == 0 && contains(answer, "\"passed\": 3, \"problems\": []")
            end
        end
    end

    # A holder that read its program from the store has none of the answers that the plan of a test needs.
    @testset "the next holder of a `test` request" begin
        """
        Two groups of 1,000 functions, each with a test, and a test that needs all its time when a file is not there. The plan of a test that reaches 200 functions has too few new
        answers for a next holder.
        """
        make_two_groups(file) = join("function $(group)_$index(x::Int)\n    return x + $index\nend\n" for group in ("work", "other") for index in 1:1000) *
                                join("function test_$group()\n    sum = 0\n$(join("    sum = sum + $(group)_$index(0)\n" for index in 1:1000))    return sum == 500500\nend\n" for group in ("work", "other")) *
                                "function test_wait()\n    while call_system(:stat, $(repr(file)), Vector{Int}(undef, 14)) < 0\n    end\n    return test_work()\nend\n"

        list_named(server, name) = [process.id for process in list_process_tree(getpid(server)) if process.name == name]
        continue_process(process_id) = ccall(:kill, Cint, (Cint, Cint), process_id, 18)

        "End the holder of `main`, and return the next one, which read its program from the store."
        function start_holder_again(send, server)
            foreach(holder -> ccall(:kill, Cint, (Cint, Cint), holder, 9), list_holders(server))
            # The process goes away when the server knows its end.
            @test wait_until(() -> isempty(list_holders(server)))
            @test first(send("list", "main", "work_1")) == 0 && wait_until(() -> has_one_holder(server))
            return only(list_holders(server))
        end

        "Stop the processes that run the tests of a request, and return them. A test has a limit of processor time, which stands still then."
        function stop_test_run(server)
            stopped = Int[]
            wait_until(() -> !isempty(list_named(server, "giulia")))
            while (processes = list_named(server, "giulia")) != stopped
                foreach(stop_process, processes)
                stopped = processes
            end
            return stopped
        end

        "Start a `test` request in a new holder, and stop its process before it makes the next holder. Return its connection and its process."
        function stop_test_request(send, server, folder, arguments...)
            for _ in 1:20
                holder = start_holder_again(send, server)
                connection = start_request(folder, "test", "main", arguments...)
                requests, start = Int[], time()
                while isempty(requests) && time() < start + 1
                    pause_look()
                    requests = list_named(server, "request")
                end
                !isempty(requests) && stop_process(first(requests)) && list_holders(server) == [holder] && return connection, first(requests)
                foreach(continue_process, requests)
                read(connection)
                wait_until(() -> has_one_holder(server))
            end
            error("each request made the next holder before it could stop")
        end

        has_next_holder(server, holder) = has_one_holder(server) && list_holders(server) != [holder]

        mktempdir() do place
            file, store = joinpath(place, "go"), mkdir(joinpath(place, "store"))
            touch(file)
            withenv([name => nothing for name in MEMORY_SETTINGS]...) do
                with_new_server(store) do send
                    @test contains(last(send("set", "main"; input = make_two_groups(file), limit = 120)), "\"passed\": 3, \"problems\": []")
                end
            end

            @testset "it has the answers that the plan needs" begin
                with_holders(; store) do send, server, folder
                    first_holder = start_holder_again(send, server)
                    answer = send("test", "main", "test_work", "--again")
                    @test first(answer) == 0 && contains(last(answer), "\"ran\": [\"test_work()\"]")
                    @test wait_until(() -> has_next_holder(server, first_holder))
                    second_holder = only(list_holders(server))
                    # The holder has each answer of this plan now, so the same request makes no next holder.
                    @test send("test", "main", "test_work", "--again") == answer
                    @test wait_until(() -> has_one_holder(server)) && list_holders(server) == [second_holder]
                    # The plan of another test brings new answers.
                    @test first(send("test", "main", "test_other", "--again")) == 0
                    @test wait_until(() -> has_next_holder(server, second_holder))
                    third_holder = only(list_holders(server))
                    @test send("test", "main", "test_work", "--again") == answer && first(send("test", "main", "test_other", "--again")) == 0
                    @test wait_until(() -> has_one_holder(server)) && list_holders(server) == [third_holder]
                    # The next edit starts from this holder, and the edit after it from the next one.
                    number = read_program(send, "main")
                    for value in (2, 1)
                        edited = last(send("set", "main"; input = "function work_1(x::Int)\n    return x + $value\nend\n"))
                        @test contains(edited, "\"errors\": []") && contains(edited, "\"test\": \"test_work()\"") == (value == 2)
                    end
                    @test read_program(send, "main") == number + 2
                end
            end

            @testset "a request with more memory than the limit makes none" begin
                withenv("GIULIA_HOLDER_MEMORY" => "1") do
                    with_holders(; store, searches_seldom = true) do send, server, folder
                        holder = start_holder_again(send, server)
                        for _ in 1:2
                            @test first(send("test", "main", "test_work", "--again")) == 0
                            @test wait_until(() -> has_one_holder(server)) && list_holders(server) == [holder]
                        end
                    end
                end
            end

            @testset "it answers the other requests while the test runs, and it stays when the agent of the test leaves" begin
                with_holders(; store, searches_seldom = true) do send, server, folder
                    first_holder = start_holder_again(send, server)
                    rm(file)
                    waiting = start_request(folder, "test", "main", "test_wait", "--again")
                    @test !isempty(stop_test_run(server))
                    @test wait_until(() -> has_other_holder(server, [first_holder]))
                    next_holder = only(list_holders(server))
                    @test contains(last(send("show", "main", "work_2")), "x + 2")
                    @test first(send("test", "main", "test_work", "--again")) == 0
                    close(waiting)
                    @test wait_until(() -> has_one_holder(server)) && list_holders(server) == [next_holder]
                    # The edit during a test makes the next holder, and the answer of the test is that of its own program.
                    waiting = start_request(folder, "test", "main", "test_wait", "--again")
                    stopped = stop_test_run(server)
                    touch(file)
                    @test contains(last(send("set", "main"; input = "function work_1(x::Int)\n    return x + 3\nend\n")), "\"test\": \"test_work()\"")
                    foreach(continue_process, stopped)
                    @test startswith(String(read(waiting)), "0{\"passed\": 1")
                    @test wait_until(() -> has_next_holder(server, next_holder))
                    @test contains(last(send("show", "main", "work_1")), "x + 3")
                end
            end

            @testset "it takes the place of no holder that another request made meanwhile" begin
                with_holders(; store, searches_seldom = true) do send, server, folder
                    for other in (() -> send("test", "main", "test_work", "--again"), () -> send("set", "main"; input = "const LIMIT = 3"))
                        connection, process = stop_test_request(send, server, folder, "test_other", "--again")
                        holder = only(list_holders(server))
                        @test first(other()) == 0
                        @test wait_until(() -> has_other_holder(server, [holder]))
                        next_holder = only(list_holders(server))
                        continue_process(process)
                        @test startswith(String(read(connection)), "0{\"passed\": 1")
                        @test wait_until(() -> has_one_holder(server)) && list_holders(server) == [next_holder]
                    end
                    @test contains(last(send("show", "main", "LIMIT")), "const LIMIT = 3")
                end
            end
        end
    end

    @testset "an agent that does not read its answer, or that leaves, stops no other request" begin
        with_holders() do send, server, folder
            # The answer is longer than what a connection holds.
            long = "const LONG = \"$("long "^200_000)\"\n"
            send("set", "main"; input = EXAMPLE), send("set", "main"; input = long)
            shown = last(send("show", "main"))
            @test wait_until(() -> has_one_holder(server))
            holder = only(list_holders(server))
            count_files() = length(list_open_files(getpid(server)))
            before = count_files()
            slow = start_request(folder, "show", "main")
            @test contains(last(send("show", "main", "wrap")), "function wrap")
            # The copy of the holder that waits for the slow agent has the name `holder` until it runs.
            @test wait_until(() -> list_holders(server) == [holder])
            @test String(read(slow)) == "0" * shown
            for request in (("show", "main"), ("list", "main"), ("show", "main", "wrap"))
                close(start_request(folder, request...))
                @test last(send("show", "main")) == shown
            end
            # An agent that leaves in its read ends the holder, and the next request makes a new one.
            @test wait_until(() -> first(send("show", "main", "wrap")) == 0 && has_one_holder(server) && count_files() == before)
        end
    end

    @testset "a holder that gets SIGKILL before a system call gives the agent one answer, and the store one edit or one branch, or none" begin
        # Only one call of a read lies between the last byte of its answer and the word that it is done, so the test takes each call.
        for case in ("read", "copy", "branch")
            (; counts, differences) = check_kills(case)
            @test differences == String[]
            @test counts["the fault"] > 0 && counts["a good answer"] > 0
        end
    end

    @testset "the next holder of a `test` request gets SIGKILL before a system call, alone or with the request, also when the request makes a process then, and the agent gets one answer" begin
        for (partner, step) in (NO_PARTNER => 2, PARTNER_AFTER => 3, PARTNER_IN_FORK => 8)
            (; counts, differences) = check_kills("test"; step, partner)
            @test differences == String[]
            @test counts["kills"] > 0 && haskey(counts, partner == NO_PARTNER ? "a good answer" : "the fault")
        end
    end

    @testset "a holder and the copy that it made for a request get SIGKILL at the same time, and the agent gets one answer" begin
        for partner in (PARTNER_AFTER, PARTNER_BEFORE)
            @test check_kills("copy"; partner).differences == String[]
            (; counts, differences) = check_kills("edit"; first_call = partner == PARTNER_AFTER ? 1 : 4, step = 7, partner)
            @test differences == String[]
            @test counts["the fault"] > 0
        end
    end

    @testset "the command takes the fault after a part of an answer, also when the server closes the connection early" begin
        mktempdir() do folder
            cp(get_server_program(), joinpath(folder, "giulia"))
            listener = Sockets.listen(joinpath(folder, "socket"))
            # A server that takes a connection, sends an answer, and closes the connection before it reads the request.
            function answer_command(answer, arguments...; input = "")
                server = @async (connection = accept(listener); write(connection, answer); close(connection))
                result = send_request(folder, collect(arguments), input)
                wait(server)
                return result
            end
            fault = "1{\"error\": \"a fault\"}\n"
            @test answer_command("0{\"a\": 1}\n", "show", "main") == (0, "{\"a\": 1}\n")
            @test answer_command("\0" * fault, "show", "main") == (1, chop(fault; head = 1, tail = 0))
            # A comment of a program can have a zero byte.
            @test answer_command("0# program 2\n# a\0b\n", "show", "main") == (0, "# program 2\n# a\0b\n")
            for start in ("0# a\0b\n", "0{\"a\": 1}\n", "0{\"a\": ")
                @test answer_command(start * "\0" * fault, "show", "main") == (1, chop(fault; head = 1, tail = 0))
            end
            # The request is larger than what a connection holds, so the server closes it before the command sent all.
            @test answer_command("\0" * fault, "set", "main"; input = "#"^1_000_000) == (1, chop(fault; head = 1, tail = 0))
            @test answer_command("0{\"a\": ", "show", "main") == (100, "")
            close(listener)
        end
    end

    @testset "a holder does not grow with each edit" begin
        with_holders() do send, server, folder
            # Each edit gives the store 100 new texts, and the server compiles only one new function.
            make_functions(limit) = join("function work_$index(x::Int)\n    return x + $(index + limit)\nend\n" for index in 1:100)
            foreach(limit -> send("set", "main"; input = make_functions(limit)), 1:15)
            @test find_holder_fault(server) == ""
        end
        # The server checks the program after each edit of a request by code, so each request leaves 100 texts of the code of the test.
        with_holders() do send, server, folder
            make_function(index, limit) = "function work_$index(x::Int)\n    return x + $(index + limit)\nend\n"
            send("set", "main"; input = join(make_function(index, 0) for index in 1:200) *
                                        "function test_works()\n    return $(join(("work_$index(0)" for index in 1:200), " + ")) > 0\nend\n")
            send("start", "main", "work")
            foreach(1:10) do limit
                answer = last(send("evaluate", "work", "-"; input = join("set_text!(program, $(repr(make_function(index, limit))))\n" for index in 1:100)))
                @test contains(answer, "\"edit\": {\"program\": ")
                @test wait_until(() -> has_one_holder(server))
            end
            # Each edit takes about 21 MB. A holder without a request searches for free memory when it has 64 MB more than after its last search.
            @test wait_until(() -> read_own_memory(only(list_holders(server))) < 100)
        end
    end

    @testset "a holder does not grow with each edit when the holder before it ends late" begin
        # The agent makes one edit after the other, so no holder searches in a pause. Each edit takes about 21 MB, and the next holder searches after 128 MB.
        list_requests(server) = [process.id for process in list_process_tree(getpid(server)) if process.name == "request"]
        with_holders() do send, server, folder
            make_function(index, limit) = "function work_$index(x::Int)\n    return x + $(index + limit)\nend\n"
            send("set", "main"; input = join(make_function(index, 0) for index in 1:200) *
                                        "function test_works()\n    return $(join(("work_$index(0)" for index in 1:200), " + ")) > 0\nend\n")
            send("start", "main", "work")
            @test wait_until(() -> has_one_holder(server))
            holder = only(list_holders(server))
            memories = map(1:12) do limit
                # The process of the edit before can still end now.
                earlier_requests = list_requests(server)
                edit = @async send("evaluate", "work", "-"; input = join("set_text!(program, $(repr(make_function(index, limit))))\n" for index in 1:100))
                # The holder stops after it made the copy for the edit, and goes on 50 ms after the answer.
                @test wait_until(() -> !isempty(setdiff(list_requests(server), earlier_requests)))
                ccall(:kill, Cint, (Cint, Cint), holder, 19)                     # `SIGSTOP`
                @test contains(last(fetch(edit)), "\"edit\": {\"program\": ")
                sleep(0.05)
                ccall(:kill, Cint, (Cint, Cint), holder, 18)                     # `SIGCONT`
                @test wait_until(() -> length(setdiff(list_holders(server), holder)) == 1)
                holder = only(setdiff(list_holders(server), holder))
                return read_own_memory(holder)
            end
            @test maximum(memories) < 240
        end
    end

    @testset "1,000 reads take no more memory of a holder than its next search" begin
        with_holders(; searches_seldom = true) do send, server, folder
            # The reads take about 290 MB. The machine searches by itself after 64 to 256 MB, and it keeps the free pages for the run. The holder must give them back.
            send("set", "main"; input = EXAMPLE * join("function work_$index(x::Int)\n    return x + $index\nend\n" for index in 1:1300)), send("show", "main")
            @test wait_until(() -> has_one_holder(server))
            holder = only(list_holders(server))
            answers = Set{String}()
            foreach(_ -> push!(answers, String(read(start_request(folder, "list", "main", "position")))), 1:1000)
            @test length(answers) == 1 && list_holders(server) == [holder]
            @test wait_until(() -> read_own_memory(holder) < 120)
        end
    end

    # With enough free memory in the machine, the process of a request takes 1 GB before its first search, and the search of another process starts after 256 MB.
    @testset "a request that gives one function many methods drops the old lists of them, and its program has all methods" begin
        # Each method gives the function a longer list. The lists of 1,300 methods have 22 MB together, and those of 650 methods have less than `REPLACED_SIZE_LIMIT`.
        methods = ["function measure(::Val{:case_$index})\n    return $index\nend\n" for index in 1:1300]
        test = "function test_measure()\n    return measure(Val{:case_7}()) + measure(Val{:case_1300}()) == 1307\nend\n"
        list_methods(text) = [parse(Int, found[1]) for found in eachmatch(r"function measure\(::Val\{:case_(\d+)\}\)", text)]
        for parts in ((methods,), (methods[1:650], methods[651:end]))
            with_holders(; searches_seldom = true) do send, server, folder
                foreach(part -> @test(first(send("set", "main"; input = join(part))) == 0), parts)
                answer = last(send("set", "main"; input = test * replace(methods[7], "return 7" => "return 0 + 7")))
                @test contains(answer, "\"passed\": 1") && contains(answer, "\"errors\": []")
                @test sort(list_methods(last(send("show", "main")))) == 1:1300
            end
        end
    end

    @testset "a request searches late when the machine has the free memory, and its answer stays the same" begin
        program = join("function work_$index(x::Int)\n    return x + $index\nend\n" for index in 1:4000)
        # An arena frees the garbage of an answer without a search, so the difference is clear only without arenas.
        results = map(("0", "100000000")) do search_reserve
            withenv("GIULIA_ARENAS" => "0") do
                with_holders(; searches_seldom = true, search_reserve, seed = 1) do send, server, folder
                    return measure_largest_memory(() -> send("set", "main"; input = program), server)
                end
            end
        end
        @test results[1][1] == results[2][1] && first(results[1][1]) == 0
        @test results[1][2] > results[2][2] + 200
    end

    @testset "a search that asks the system for the free memory keeps the error number of the last call of C" begin
        program = """
            const RUNTIME = ""
            const LIBC = "libc.so.6"

            function test_error_number()
                declares(outside_effect)
                ccall((:delay_searches, RUNTIME), Cvoid, (Int, Int), 0, 100)
                place = ccall((:__errno_location, LIBC), Int, ())
                ccall((:memset, LIBC), Int, (Int, Int32, Int), place, Int32(17), 1)
                GC.gc()
                number = [0]
                ccall((:memcpy, LIBC), Int, (Ptr{Int}, Int, Int), number, place, 4)
                return number[1] == 17
            end
            """
        with_holders() do send, server, folder
            @test contains(last(send("set", "main"; input = program)), "\"tests\": {\"passed\": 1, \"problems\": []")
        end
    end

    @testset "a run that watches the free memory stops when the system has less than the reserve, and it says how much is left" begin
        program = """
            const RUNTIME = ""

            function take_memory(reserve::Int)
                declares(outside_effect)
                ccall((:watch_free_memory, RUNTIME), Cvoid, (Int, Int), 0, reserve)
                values = Int[]
                for index in 1:1000000
                    push!(values, index)
                end
                return length(values) == 1000000
            end

            function test_enough()
                declares(outside_effect)
                return take_memory(0)
            end

            function test_not_enough()
                declares(outside_effect)
                return take_memory(4611686018427387904)
            end
            """
        with_holders() do send, server, folder
            answer = last(send("set", "main"; input = program))
            @test contains(answer, "\"tests\": {\"passed\": 1, \"problems\": [")
            (used, left) = parse.(Int, match(r"the run used (\d+) bytes of memory, and the system has only (\d+) more for it", answer).captures)
            @test used < 2^20 && 0 < left <= Sys.total_memory()
        end
    end

    @testset "the server closes a connection that ends before its request" begin
        with_holders() do send, server, folder
            send("show", "main")
            count_files() = length(list_open_files(getpid(server)))
            # The server closes the files of a request after the process of the request ended. Then it watches only the process of the holder.
            @test wait_until(() -> has_one_holder(server) && count(contains("pidfd"), list_open_files(getpid(server))) == 1)
            before = count_files()
            # Three bytes, and a header whose arguments do not come.
            for bytes in (UInt8[1, 2, 3], [collect(reinterpret(UInt8, [100, -3])); UInt8('s')])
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
            # The second edit is merged, so the store also has the program of its agent.
            @test startswith(text, "# program 5") && contains(text, "first_new()") && contains(text, "second_new()")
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
                    # A copy of the server answers `load`, and the holder of main has the old program until its next read.
                    @test contains(last(send("load", files, "main")), "\"commits\": 1")
                    @test contains(last(send("show", "main", "wrap")), "< 50")
                    @test list_holders(server) == [old]
                    # An edit finds the old program too, and a new holder comes after it.
                    send_other("set", "main"; input = "const THIRD = 3"), send_other("save", "main", files), commit_folder(files)
                    send("load", files, "main")
                    @test first(send("set", "main"; input = "function new_one()\n    return 1\nend\n")) == 0
                    text = last(send("show", "main"))
                    @test contains(text, "< 50") && contains(text, "new_one()") && contains(text, "THIRD")
                    @test wait_until(() -> !(old in list_holders(server)))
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

    @testset "a branch keeps its holder, whatever the length of its name" begin
        # The last two names differ only in the last byte that a row of the table can have.
        branches = [["a"^length for length in 1:9]; "a"^199 * "b"; "a"^199 * "c"]
        with_holders(; holders = "20") do send, server, folder
            send("set", "main"; input = EXAMPLE)
            foreach(branch -> send("branch", branch, "main"), branches)
            @test all(branch -> startswith(last(send("show", branch)), "# program 2"), branches)
            holders = list_holders(server)
            @test length(holders) == length(branches) + 1
            @test all(branch -> startswith(last(send("show", branch)), "# program 2"), branches)
            @test list_holders(server) == holders
        end
    end

    @testset "the holder that waited longest ends when a new one would be holder N + 1, but first one that had no request" begin
        with_holders(; holders = "2") do send, server, folder
            send("set", "main"; input = EXAMPLE)
            @test wait_until(() -> has_one_holder(server))
            holder_of_main = only(list_holders(server))
            send("branch", "agent-a", "main")
            @test wait_until(() -> length(list_holders(server)) == 2)
            holders = list_holders(server)
            # The holder of agent-a had no request, so it ends before that of main.
            send("branch", "agent-b", "main")
            @test wait_until(() -> has_other_holder(server, holders))
            @test holder_of_main in list_holders(server)
            # Now both holders had a request, so another new branch gets no holder.
            send("show", "agent-b")
            holders = list_holders(server)
            @test first(send("branch", "agent-c", "main")) == 0 && wait_until(() -> list_holders(server) == holders)
            send("show", "agent-c"), send("show", "agent-a")
            @test wait_until(() -> length(list_holders(server)) == 2 && !(holder_of_main in list_holders(server)))
            @test all(branch -> startswith(last(send("show", branch)), "# program 2"), ("main", "agent-a", "agent-b", "agent-c"))
        end
    end
end
