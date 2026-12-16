# The server of one store. It holds the programs of the branches in memory, with all that the
# compiler knows about them. The store has each fact too, so a new server gives the same answers.

using Sockets: PipeServer, accept, listen

"""
The program of a branch, and the results of its tests that the server knows. `results` grows when tests run.
"""
struct BranchState
    number::Int
    checked::CheckedProgram
    results::Dict{String,TestResult}
end

struct Server
    store::Store
    time_limit::Float64                    # seconds of processor time for a test, and for a step of a program
    runtime_path::String
    runtime_version::String
    branches::Dict{String,BranchState}
    runs::Vector{ProgramRun}
end

"""
Open a store for a server, and put the command `giulia` into its folder.
"""
function open_server(folder::String; time_limit::Real = 1.0)
    store = open_store(folder)
    runtime_path = build_runtime(joinpath(abspath(folder), "giulia"))
    return Server(store, time_limit, runtime_path, compute_runtime_version(), Dict(), [])
end

close_server!(server::Server) = close_store!(server.store)

"""
The state of a branch as the store has it now.
"""
function get_branch_state!(server::Server, branch::String)
    number = get_program_number(server.store, branch)
    known = get(server.branches, branch, nothing)
    known !== nothing && known.number == number && return known
    return server.branches[branch] = make_branch_state(server.store, number, known)
end

make_branch_state(store::Store, number::Int, ::Nothing) = BranchState(number, make_checked_program(get_program(store, number)), Dict())

# A result holds again when each function that ran has the same key.
function make_branch_state(store::Store, number::Int, known::BranchState)
    checked = make_checked_program(get_program(store, number, known.number, known.checked.program), known.checked)
    changed_slots = Set(slot for (slot, key) in known.checked.keys if get(checked.keys, slot, nothing) != key)
    return BranchState(number, checked, filter(((_, result),) -> isdisjoint(result.used_slots, changed_slots), known.results))
end

"What a request for the tests of a branch gave. `obstacles` holds the tests that can not run."
struct TestReport
    results::Vector{TestResult}
    obstacles::Dict{String,String}
    compiled::Vector{String}
    ran::Vector{String}
end

"""
Give the result of each test of a branch. Compile and run only what no kept result answers.
"""
function run_branch_tests!(server::Server, branch::String)
    (; checked, results) = get_branch_state!(server, branch)
    store = server.store
    tests = sort!([slot for (slot, definition) in checked.program.definitions if is_test(definition)])
    obstacles = filter(((slot, _),) -> is_test(checked.program.definitions[slot]), find_obstacles(checked.checks))
    filter!(test -> !haskey(obstacles, test), tests)
    for test in tests
        haskey(results, test) && continue
        result = find_result(store, checked, server.runtime_version, test)
        result === nothing || (results[test] = result)
    end
    waiting = filter(test -> !haskey(results, test), tests)
    offsets, compiled = compile_functions!(store, checked, find_reached_slots(checked.checks, waiting))
    new_results = isempty(waiting) ? TestResult[] : run_tests(server.runtime_path, store, checked.program, offsets, waiting; server.time_limit)
    add_results!(store, checked, server.runtime_version, new_results)
    foreach(result -> result.outcome in KEPT_OUTCOMES && (results[result.test] = result), new_results)
    all_results = merge(results, Dict(result.test => result for result in new_results))
    return TestReport([all_results[test] for test in tests], obstacles, sort!(compiled), waiting)
end

"""
Send the new program of its branch to each program that runs and does not have it.
"""
function update_runs!(server::Server)
    for run in copy(server.runs)
        number = get_program_number(server.store, run.branch)
        number == run.number && continue
        try
            update_run!(server.store, run, number, get_branch_state!(server, run.branch).checked)
        catch exception
            exception isa InterruptException && rethrow()
            report_fault!(server, "an update of a program gave a fault in the server", exception)
            refuse_update!(run, server.store, describe_fault(exception))
        end
    end
end

"Report a fault in the log of the server. What the server learned before it can be wrong, and the store has it all."
function report_fault!(server::Server, message::String, exception)
    empty!(server.branches)
    @error message exception = (exception, catch_backtrace())
end

describe_fault(exception) = string("a fault in the server: ", sprint(showerror, exception))

"""
Open the store in a folder and answer requests until the process ends.
"""
function run_server(folder::String)
    server = open_server(folder)
    listener = open_socket(server)
    println("The server is ready. Its command is ", server.runtime_path)
    flush(stdout)
    answer_requests!(server, listener)
end

function open_socket(server::Server)
    socket_path = joinpath(dirname(server.runtime_path), "socket")
    rm(socket_path; force = true)                                # no other server has this store open
    listener = listen(socket_path)
    chmod(socket_path, 0o600)
    return listener
end

function answer_requests!(server::Server, listener::PipeServer)
    while isopen(listener)
        connection = accept(listener)
        try
            answer_connection!(server, connection)
        catch exception
            exception isa InterruptException && rethrow()
            @warn "a client got no answer" exception
            close(connection)
        end
        # The agent has its answer, and does not wait for the programs that run.
        update_runs!(server)
    end
end

# A request is its size, the number of its arguments, each argument with a zero byte after it, and
# the input. An answer is one byte, `0` when the request was good, and then the text. The answer to `run` is
# the byte `r`, and then the messages of the run until its process ends.
function answer_connection!(server::Server, connection::IO)
    size, argument_count = read(connection, Int), read(connection, Int)
    request = IOBuffer(read(connection, size))
    arguments = [String(readuntil(request, 0x00)) for _ in 1:argument_count]
    answer = answer_request!(server, arguments, read(request, String))
    if answer isa ProgramRun
        write(connection, 'r')
        connect_run!(server, answer, connection)
    else
        write(connection, answer.is_good ? '0' : '1', answer.text)
        close(connection)
    end
end

# Two tasks serve a run, so a program that never reads its messages does not hold the server.
function connect_run!(server::Server, run::ProgramRun, connection::IO)
    push!(server.runs, run)
    ignore_end(action) = try
        action()
    catch exception
        exception isa Base.IOError || rethrow()                  # the process ended before it read each message
    end
    errormonitor(@async ignore_end(() -> foreach(message -> write(connection, message), run.messages)))
    errormonitor(@async begin
        ignore_end(() -> eof(connection))                        # the process sends nothing, so this waits for its end
        filter!(!=(run), server.runs)
        close(run.messages)
        close(connection)
    end)
end

function (@main)(arguments)
    length(arguments) == 1 || (println(stderr, "usage: julia --project=<giulia> -m Giulia <folder of the store>"); return 1)
    return run_server(only(arguments))
end
