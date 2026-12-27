load_helpers("Example", "NewServerUse")

using Sockets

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
Let a server have `count` open files, with connections of agents that send no request: each one takes a number. Return the connections. The server closes the files of the
request before after its answer, and it takes a connection after the agent has it. So only two equal looks count, and each such look corrects the connections.
"""
function fill_file_numbers(folder, server, count)
    idle = Sockets.PipeEndpoint[]
    before = 0
    @test wait_until() do
        found = length(list_file_numbers(server))
        is_quiet, before = found == before, found
        is_quiet && found == count && return true
        if is_quiet
            append!(idle, [Sockets.connect(joinpath(folder, "socket")) for _ in 1:count-found])
            foreach(_ -> close(pop!(idle)), 1:min(found - count, length(idle)))
            before = 0
        end
        return false
    end
    return idle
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

    @testset "an agent gets the reason when the server can open no more files" begin
        mktempdir() do folder
            check_server_files(folder, devnull) do send, server
                run(`prlimit --pid $server --nofile=64:`)
                messages = Set{String}()
                for free in 0:6, command in (("branches",), ("show", "main"), ("set", "main"), ("branch", "side-$free", "main"))
                    send("show", "main")
                    idle = fill_file_numbers(folder, server, 64 - free)
                    code, answer = send(command...; input = first(command) == "set" ? "const B = $free" : "")
                    @test code == 0 || contains(answer, r"\"a fault in the server: .*[Tt]oo many open files\"")
                    code == 0 || push!(messages, answer)
                    foreach(close, idle)
                    @test wait_until(() -> length(list_file_numbers(server)) < 32)
                end
                @test any(contains("\"a fault in the server: the server has too many open files\""), messages) && length(messages) > 2
                foreach(free -> send("delete-branch", "side-$free"), 0:6)
            end
        end
    end
end
