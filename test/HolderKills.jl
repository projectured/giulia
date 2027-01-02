# The proof that a holder can die at each place. A process of a holder gets SIGKILL before one of its system calls. Then these rules hold: the agent gets one
# answer; the edit or the new branch is in the store as a whole or not at all, and it is there after a good answer; one process at most did the request; the next
# request gets an answer; and the server has the files and the processes from before. The same rules hold when a second process ends at the same time.

load_helpers("Example", "NewServerUse")

using Mmap, Sockets

"The process that gets the signal, as `KillAtCall.c` numbers it."
@enum KillTarget HOLDER = 1 REQUEST_COPY NEXT_HOLDER SERVER_COPY

"The place of each number that the tests and `KillAtCall.c` share."
@enum OrderPlace ORDER = 1 TARGET CALL DONE PROCESS KILLED_CALL COUNT FOUND FINISHED PARTNER SECOND

"Whether the partner of the target gets the signal too, as `KillAtCall.c` says: the process that made the target, or the copy that a holder made for the request. `PARTNER_IN_FORK` gives it the signal when it makes its next process."
@enum PartnerKill NO_PARTNER = 0 PARTNER_AFTER PARTNER_BEFORE PARTNER_IN_FORK

const KILL_CASES = [
    "read" => HOLDER,             # the holder answers `show`
    "list" => HOLDER,             # the holder answers `list`
    "save" => HOLDER,             # the holder answers `save`
    "slow" => HOLDER,             # the holder answers a large `show` for an agent that takes no bytes for some time
    "rest" => REQUEST_COPY,       # the copy that then gives this agent the rest of the answer
    "copy" => HOLDER,             # the holder makes the copy for an edit
    "edit" => REQUEST_COPY,       # the copy does the edit
    "next" => NEXT_HOLDER,        # the holder that the copy of an edit makes
    "test" => NEXT_HOLDER,        # the holder that the copy for `test` makes after the plan of its test
    "branch" => REQUEST_COPY,     # the copy makes a branch
    "first" => NEXT_HOLDER,       # the holder of the new branch that this copy makes
    "start" => SERVER_COPY]       # the holder that the server makes, for a `show`

const KILL_ANSWER_LIMIT = 20.0

"A server whose processes can get SIGKILL before a system call."
struct KillServer
    tracer::Base.Process
    process::Int
    folder::String
    orders::Vector{Int}
end

function start_kill_server(folder)
    tracer, path = joinpath(folder, "tracer"), joinpath(folder, "orders")
    run(`cc -O1 -o $tracer $(joinpath(@__DIR__, "KillAtCall.c"))`)
    write(path, zeros(Int, length(instances(OrderPlace))))
    orders = open(file -> mmap(file, Vector{Int}, length(instances(OrderPlace))), path, "r+")
    settings = [name => nothing for name in ("GIULIA_HOLDERS", "GIULIA_HOLDER_PAUSE", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY")]
    process = open(pipeline(addenv(`$tracer $path $(get_server_program()) start $folder`, settings...); stderr = joinpath(folder, "errors")))
    startswith(readline(process), "The server is ready.") || error("the server did not start")
    return KillServer(process, only(process.id for process in list_process_tree(getpid(process)) if process.depth == 1), folder, orders)
end

"""
The example with two functions that give `mark`, so that a part of an edit shows. With more functions, the answer of `show` is larger than what a connection
holds. With `has_large_test`, a test reaches all these functions.
"""
function make_marked_program(mark, function_count; has_large_test = false)
    return EXAMPLE * "function first_mark()\n    return $mark\nend\n\nfunction second_mark()\n    return $mark\nend\n\n" *
           "function test_marks()\n    return first_mark() == second_mark()\nend\n" *
           join("function work_$index(x::Int)\n    return x + $index\nend\n" for index in 1:function_count) *
           (has_large_test ? "function test_work()\n    sum = 0\n$(join("    sum = sum + work_$index(0)\n" for index in 1:function_count))    return sum > 0\nend\n" : "")
end

"""
Send a request as the command `giulia`, and return the bytes that come until the end of the connection. The agent takes no bytes during the first `pause`
seconds. An answer that does not come in time is an error.
"""
function read_answer_bytes(server, arguments...; input = "", pause = 0.0)
    connection = Sockets.connect(joinpath(server.folder, "socket"))
    text = join(argument * '\0' for argument in (arguments..., pwd())) * input
    write(connection, sizeof(text), -(length(arguments) + 1), text)
    is_late = Ref(false)
    timer = Timer(_ -> (is_late[] = true; close(connection)), KILL_ANSWER_LIMIT)
    pause > 0 && sleep(pause)
    bytes = UInt8[]
    # The system reports an error after the last byte when the server closed the connection and did not read the whole request.
    while (try !eof(connection) catch; bytesavailable(connection) > 0 end)
        append!(bytes, readavailable(connection))
    end
    close(timer), close(connection)
    is_late[] && error("no answer came to $(join(arguments, ' '))")
    return bytes
end

"""
What the bytes of an answer are for an agent. The fault after a zero byte takes the place of all before it, and an answer ends with a line end. So a second
answer without a zero byte is a difference.
"""
function describe_answer(bytes)
    isempty(bytes) && return "no answer"
    text = String(bytes[something(findlast(iszero, bytes), 0)+1:end])
    endswith(text, '\n') || return "a part of an answer"
    contains(text, r"\n[01][{#]") && return "two answers"
    startswith(text, '0') && return "a good answer"
    return contains(text, "the process of the request ended") ? "the fault" : text
end

"The number of the program of a branch, and its marks."
function read_marked_program(server, branch = "main")
    text = String(read_answer_bytes(server, "show", branch))
    return (; number = parse(Int, match(r"^0# program (\d+)", text)[1]),
            marks = [parse(Int, found[1]) for found in eachmatch(r"_mark\(\)\n    return (\d+)", text)])
end

"The number, the name and the state of each process that the server made. The state `Z` is that of a process that ended and that nobody waited for."
function list_server_processes(server)
    found = @NamedTuple{id::Int, name::String, state::Char}[]
    for id in parse.(Int, split(read("/proc/$(server.process)/task/$(server.process)/children", String)))
        status = try read("/proc/$id/stat", String) catch; "" end
        parts = match(r"^\d+ \((.*)\) (\w)"s, status)
        parts === nothing || push!(found, (; id, name = String(parts[1]), state = only(parts[2])))
    end
    return found
end

count_server_files(server) = length(readdir("/proc/$(server.process)/fd"))

"The kinds and the names of the open files of the server, without the numbers of the sockets and of the pipes."
function describe_server_files(server)
    folder = "/proc/$(server.process)/fd"
    names = [replace(basename(try readlink(joinpath(folder, file)) catch; "closed" end), r":?\[\d+\]$" => "") for file in readdir(folder)]
    return join(("$(count(==(name), names)) $name" for name in sort!(unique(names))), ", ")
end

"""
Wait until the server has one holder that waits, no request, and `file_count` open files. A holder that got the signal after its answer leaves no holder and
two files less, and then the next read makes a holder.
"""
function wait_until_quiet(server, file_count)
    for _ in 1:400
        names = [process.name for process in list_server_processes(server) if process.state != 'Z' && process.name != "giulia"]
        names == ["holder"] && count_server_files(server) == file_count && return true
        isempty(names) && count_server_files(server) == file_count - 2 ? read_answer_bytes(server, "show", "main", "wrap") : sleep(0.005)
    end
    return false
end

"Let the target of the next request get SIGKILL before its system call with the number `call`, and its partner as `partner` says."
function order_kill!(server, target, call, partner)
    foreach(place -> server.orders[Int(place)] = 0, (DONE, PROCESS, KILLED_CALL, COUNT, FOUND, FINISHED, SECOND))
    server.orders[Int(TARGET)], server.orders[Int(CALL)], server.orders[Int(PARTNER)] = Int(target), call, Int(partner)
    Threads.atomic_fence()
    server.orders[Int(ORDER)] += 1
end

"""
Take the order back. Return whether the target got the signal. A holder does a part of its work after the agent has the answer, so an order for it ends with
its work.
"""
function end_kill_order!(server, target)
    order = server.orders[Int(ORDER)]
    if target == HOLDER && timedwait(() -> order in (server.orders[Int(DONE)], server.orders[Int(FINISHED)]), KILL_ANSWER_LIMIT; pollint = 0.001) != :ok
        error("the holder did not end its request")
    end
    is_killed = server.orders[Int(DONE)] == server.orders[Int(ORDER)]
    server.orders[Int(DONE)] = server.orders[Int(ORDER)]
    return is_killed
end

"""
Kill the process of a case before its system calls with the numbers `first_call`, `first_call + step`, and so on, one in each request, until it ends before the
call. Return how many processes got the signal, how many agents got which answer, and the differences from the rules.
"""
function check_kills(case; first_call = 1, step = 1, partner = NO_PARTNER)
    target, is_edit, is_slow, is_branch = Dict(KILL_CASES)[case], case in ("copy", "edit", "next"), case in ("slow", "rest"), case in ("branch", "first")
    # The plan of a test needs enough answers of the compiler for a next holder.
    function_count = is_slow ? 5000 : case == "test" ? 1000 : 40
    counts, differences = Dict{String,Int}(), String[]
    mktempdir() do folder
        server = start_kill_server(folder)
        try
            describe_answer(read_answer_bytes(server, "set", "main", "--from", "1"; input = make_marked_program(0, function_count; has_large_test = case == "test"))) == "a good answer" ||
                error("the store does not take the program")
            file_count, answer_size = wait_for_holder(server), length(read_answer_bytes(server, "show", "main"))
            program = read_marked_program(server)
            for (mark, call) in enumerate(Iterators.countfrom(first_call, step))
                report(text) = push!(differences, "$case, $partner, call $call (system call $(server.orders[Int(KILLED_CALL)])): $text")
                case in ("start", "test") && end_holders(server)
                # A holder that read its program from the store has none of the answers of the plan.
                case == "test" && (read_answer_bytes(server, "list", "main", "work_1"), wait_until_quiet(server, file_count))
                order_kill!(server, target, call, partner)
                bytes = is_edit ? read_answer_bytes(server, "set", "main", "--from", string(program.number); input = make_marked_program(mark, function_count)) :
                        is_branch ? read_answer_bytes(server, "branch", "side", "main") :
                        case == "list" ? read_answer_bytes(server, "list", "main", "work_1") :
                        case == "save" ? read_answer_bytes(server, "save", "main", joinpath(folder, "files")) :
                        case == "test" ? read_answer_bytes(server, "test", "main", "test_work", "--again") :
                        read_answer_bytes(server, "show", "main"; pause = is_slow ? 0.15 : 0.0)
                # The next requests make processes too, so the count is that of now.
                server.orders[Int(SECOND)] == 0 || report("two processes did the request")
                case in ("next", "first", "test") && sleep(0.03)
                is_killed, answer = end_kill_order!(server, target), describe_answer(bytes)
                counts[answer] = get(counts, answer, 0) + 1
                # The server does not wait for an agent, so an agent that takes no bytes can not get the fault.
                answer in ("a good answer", "the fault") || is_slow && answer == "a part of an answer" || report(answer)
                is_slow && answer == "a good answer" && length(bytes) != answer_size && report("$(length(bytes)) bytes of $answer_size")
                if is_branch
                    is_there = contains(String(read_answer_bytes(server, "branches")), "\"side\"")
                    answer == "a good answer" && !is_there && report("a good answer for a branch that is not in the store")
                    is_there && read_marked_program(server, "side") != program && report("the new branch has another program")
                    is_there && describe_answer(read_answer_bytes(server, "delete-branch", "side")) != "a good answer" && report("the new branch stays")
                    end_holders(server)
                end
                # The next request gets an answer at once. A copy that nobody watches can still do the edit, so the program counts when the server is quiet.
                read_marked_program(server)
                wait_until_quiet(server, file_count) || report("$(count_server_files(server)) files, $file_count at the start: $(describe_server_files(server)); $(list_server_processes(server))")
                new_program = read_marked_program(server)
                is_new = new_program.number != program.number
                new_program == (is_new ? (; number = program.number + 1, marks = [mark, mark]) : program) || report("$program, and then $new_program")
                is_edit && answer == "a good answer" && !is_new && report("a good answer to an edit that is not in the store")
                program = new_program
                is_killed || break
                counts["kills"] = get(counts, "kills", 0) + 1
            end
        finally
            kill(server.tracer, Base.SIGKILL)
            wait(server.tracer)
        end
    end
    return (; counts, differences)
end

"""
Wait for the first holder of the server, and until the store and the server did their work after an edit. Return the number of the open files of the server
then. On a machine with much work the server can stand still for some time, so the number must stay the same for 200 ms.
"""
function wait_for_holder(server)
    file_count, equal_looks, start = 0, 0, time()
    while equal_looks < 10
        processes = list_server_processes(server)
        # The server still has the files of a process that ended (`Z`) until it takes the process away. The keeper of the store has the name `giulia`.
        is_ready = sort([process.name for process in processes]) == ["giulia", "holder"]
        before, file_count = file_count, count_server_files(server)
        equal_looks = is_ready && file_count == before ? equal_looks + 1 : 0
        time() - start < KILL_ANSWER_LIMIT || error("the server did not end its work after an edit: $file_count files, $processes")
        sleep(0.02)
    end
    return file_count
end

"The numbers of the processes that the server watches. It takes each of them away after its end."
function list_watched_processes(server)
    folder = "/proc/$(server.process)/fdinfo"
    found = [match(r"^Pid:\s+(\d+)"m, try read(joinpath(folder, file), String) catch; "" end) for file in readdir(folder)]
    return Set(parse(Int, part[1]) for part in found if part !== nothing)
end

"""
End the holders of a server, so that the next request needs a new one. A holder whose maker got the signal before it told the server the number of the holder ends by
itself. The server does not know it, so it stays as a process that ended.
"""
function end_holders(server)
    holders = [process.id for process in list_server_processes(server) if process.name == "holder" && process.state != 'Z']
    foreach(holder -> ccall(:kill, Cint, (Cint, Cint), holder, Base.SIGKILL), holders)
    function list_left()
        watched = list_watched_processes(server)
        return filter(process -> process.id in holders && (process.state != 'Z' || process.id in watched), list_server_processes(server))
    end
    timedwait(() -> isempty(list_left()), KILL_ANSWER_LIMIT; pollint = 0.001) == :ok ||
        error("the server $(server.process) did not take away these holders, which are its children and got the signal: $(list_left())")
end

"Kill the process of each case before each `step`-th system call, from a random first one, alone or with its partner."
function compare_kills(random, step)
    kills, answers, faults, different = 0, 0, 0, 0
    for (case, _) in KILL_CASES
        (; counts, differences) = check_kills(case; first_call = rand(random, 1:step), step, partner = rand(random, instances(PartnerKill)))
        foreach(println, differences)
        kills += get(counts, "kills", 0)
        answers += get(counts, "a good answer", 0)
        faults += get(counts, "the fault", 0)
        different += length(differences)
    end
    return (; kills, answers, lost = faults, different)
end
