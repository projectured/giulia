load_helpers("Example", "NewServerUse")

# Each connection of an agent ends in a short time with an answer, also when the server can not do a step of its own work: its error output takes no text, or
# the system gives it no process or no file. `HolderTest` ends the processes of a request at each place.

"The numbers of the open files of a process."
list_file_numbers(process) = parse.(Int, readdir("/proc/$process/fd"))

"The numbers of the holders of a server."
list_holders(server) = [process.id for process in list_process_tree(server) if process.name == "holder"]

"How many processes of a server ended and wait for it."
function count_ended_processes(process)
    children = split(read("/proc/$process/task/$process/children", String))
    return count(child -> contains(try read("/proc/$child/stat", String) catch; "" end, ") Z "), children)
end

"""
Call a function with a function that sends a command to a new server, and with the process of the server. After it, the server has the files from before, and
no process that ended waits for it. The server has one holder, so no holder of another branch counts. `errors` gets what the server prints about its own faults.
"""
function check_server_files(action, folder, errors)
    server = withenv(() -> start_new_server(folder; errors), "GIULIA_HOLDERS" => "1")
    try
        send(arguments...; input = "") = send_command(folder, arguments...; input, limit = 10)
        @test first(send("set", "main"; input = EXAMPLE)) == 0
        count_files() = (send("show", "main"); length(list_file_numbers(getpid(server))))
        # The server closes the files of a request after the agent has the answer, and the ones of the holder of an edit after the next one took its place.
        @test wait_until(() -> (before = count_files(); sleep(0.1); before == count_files()))
        before = count_files()
        action(send, getpid(server))
        @test wait_until(() -> count_files() == before && count_ended_processes(getpid(server)) == 0)
    finally
        kill(server, Base.SIGKILL)
        wait(server)
    end
end

"A pipe with room for one page: the numbers of its two ends."
function make_small_pipe()
    ends = zeros(Cint, 2)
    @assert @ccall(pipe2(ends::Ptr{Cint}, Base.Filesystem.JL_O_CLOEXEC::Cint)::Cint) == 0
    @assert @ccall(fcntl(ends[2]::Cint, 1031::Cint; 4096::Cint)::Cint) == 4096                # `F_SETPIPE_SZ`
    return ends
end

close_file_number(file) = @ccall close(file::Cint)::Cint

"""
The number of the spare file of a server, which is the last one of the files that it keeps from its start to its end. It is a copy of the socket that takes the connections,
so the two have one socket.
"""
function find_spare_number(server)
    sockets = Dict{String,Int}()
    for number in sort(list_file_numbers(server))
        link = try readlink("/proc/$server/fd/$number") catch; "" end
        startswith(link, "socket:") && haskey(sockets, link) && return number
        sockets[link] = number
    end
    return error("the server has no spare file")
end

@testset "the end of a request" begin
    @testset "an agent gets the fault of its request when the error output of the server is $state" for state in ("closed", "full")
        reader, writer = make_small_pipe()
        mktempdir() do folder
            check_server_files(folder, RawFD(writer)) do send, server
                if state == "closed"
                    close_file_number(reader)
                else
                    @test @ccall(write(writer::Cint, zeros(UInt8, 4096)::Ptr{UInt8}, 4096::Csize_t)::Cssize_t) == 4096
                end
                # A branch whose program is not there is a fault of the store, for its holder and then for the copy of the server that answers in its place.
                send("branch", "broken", "main")
                run_store_query(folder, "UPDATE branches SET program = 1000 WHERE name = 'broken'")
                for command in (("show", "broken"), ("test", "broken"), ("list", "broken"))
                    code, answer = send(command...)
                    @test code == 1 && contains(answer, "a fault in the server: ") && contains(answer, "the store has no program or check 1000")
                    @test first(send("show", "main")) == 0
                end
                run_store_query(folder, "DELETE FROM branches WHERE name = 'broken'")
            end
        end
        state == "closed" || close_file_number(reader)
        close_file_number(writer)
    end

    @testset "an agent gets the reason when the system gives the server no process" begin
        mktempdir() do folder
            check_server_files(folder, devnull) do send, server
                send("branch", "agent-a", "main"), send("show", "main")
                before = strip(read(`prlimit --pid $server --nproc --output SOFT --noheadings`, String))
                run(`prlimit --pid $server --nproc=1:`)
                fault = (1, "{\"error\": \"a fault in the server: can not make a process: Resource temporarily unavailable\"}\n")
                @test send("branches") == fault && send("delete-branch", "agent-a") == fault
                # The holder that is there makes its copies itself. It ends for the holder of another branch, which can not start.
                @test first(send("show", "main")) == 0 && first(send("set", "main"; input = "const A = 1")) == 0
                @test send("show", "agent-a") == fault
                run(`prlimit --pid $server --nproc=$before:`)
                @test first(send("branches")) == 0 && first(send("show", "agent-a")) == 0 && first(send("delete-branch", "agent-a")) == 0
                # A holder that gets no process ends, and the next request gets a new holder.
                send("show", "main")
                @test wait_until(() -> length(list_holders(server)) == 1)
                run(`prlimit --pid $(only(list_holders(server))) --nproc=1:`)
                @test send("set", "main"; input = "const B = 1") == fault
                @test first(send("set", "main"; input = "const C = 1")) == 0
            end
        end
    end

    @testset "a command without an answer shows what the processes of its store do, $state" for state in ("the server stands", "the request works")
        mktempdir() do folder
            server = start_new_server(folder)
            process = getpid(server)
            try
                command = ["show", "main"]
                if state == "the server stands"
                    run(`kill -STOP $process`)
                else
                    loop = "function compute_forever()\n    count = 1\n    while true\n        count = xor(3 * count, 1)\n    end\nend\n"
                    @test first(send_command(folder, "set", "main"; input = loop)) == 0
                    @test first(send_command(folder, "start", "main", "first")) == 0
                    command = ["evaluate", "first", "compute_forever()"]
                end
                path, output = mktemp()
                message = redirect_stdout(() -> try run_client(folder, command, devnull, 1) catch exception; exception.msg end, output)
                close(output)
                text = read(path, String)
                @test message == "the command $(join(command, ' ')) got no answer in time"
                @test contains(text, Regex("look 2, process $process of $(getpid()), thread $process giulia: state $(state == "the server stands" ? 'T' : 'S'), "))
                @test contains(text, Regex("look 2, process \\d+ of $(getpid()), thread \\d+ giulia: state S, "))        # the client
                @test contains(text, r"look 2, process \d+ of \d+, thread \d+ \S+: state R, ") == (state == "the request works")
            finally
                kill(server, Base.SIGKILL)
                wait(server)
            end
        end
    end

    # The limit of the system is one for the numbers, not for the count of the files: a new file gets the lowest free number, and that must be below the limit. So files with
    # larger numbers, such as those of a request that ends just now, change nothing in what the server can open.
    @testset "an agent gets the reason when the server can open no more files" begin
        mktempdir() do folder
            check_server_files(folder, devnull) do send, server
                before = strip(read(`prlimit --pid $server --nofile --output SOFT --noheadings`, String))
                spare = find_spare_number(server)
                @test issubset(0:spare, list_file_numbers(server))
                commands(name) = (("branches",), ("show", "main"), ("set", "main"), ("branch", name, "main"))
                send_with_input(command) = send(command...; input = first(command) == "set" ? "const B = 1" : "")
                run(`prlimit --pid $server --nofile=$(spare + 1):`)
                @testset "no free number, $(first(command))" for command in commands("no-file")
                    @test send_with_input(command) == (1, "{\"error\": \"a fault in the server: the server has too many open files\"}\n")
                end
                # With some free numbers, a request comes to a later step before it ends, or it gets its answer.
                @testset "$free free numbers, $(first(command))" for free in 1:8, command in commands("side-$free")
                    run(`prlimit --pid $server --nofile=$(spare + 1 + free):`)
                    code, answer = send_with_input(command)
                    @test code == 0 || contains(answer, r"\"a fault in the server: .*[Tt]oo many open files\"")
                end
                run(`prlimit --pid $server --nofile=$before:`)
                @test first(send("branches")) == 0
                foreach(free -> send("delete-branch", "side-$free"), 1:8)
            end
        end
    end
end

# The type of a closure of a request has the text of the request in it, so the reason of a fault that names the type is as long as the request.
@testset "an agent gets the whole reason for a closure of a request with $(length(text)) letters" for text in ("x"^10, "x"^170, "x"^400)
    program = "function find_one(test::F, value::Int)::Int where {F<:Function}\n    if test(value)\n        return value\n    end\n    return 0\nend\n"
    mktempdir() do folder
        with_new_server(folder) do send
            @test first(send("set", "main"; input = program)) == 0 && first(send("start", "main", "work")) == 0
            reason = "closure 1 of a request(Any) gives no value; a block of lines gives a value only with `return`"
            @test contains(last(send("evaluate", "work", "-"; input = "find_one(number -> print(\"$text\"), 1)")), "\"$reason\"")
            @test contains(last(send("evaluate", "work", "-"; input = "find_one(number -> number > 0, 1) # $text")), "\"value\": \"1\"")
        end
    end
end
