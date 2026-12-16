# The server of one store. It holds the programs of the branches in memory, with all that the
# compiler knows about them. The store has each fact too, so a new server gives the same answers.

using Sockets: accept, listen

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
    runtime_path::String
    runtime_version::String
    branches::Dict{String,BranchState}
end

"""
Open a store for a server, and put the command `giulia` into its folder.
"""
function open_server(folder::String)
    store = open_store(folder)
    runtime_path = joinpath(abspath(folder), "giulia")
    build_runtime(runtime_path * ".new")
    mv(runtime_path * ".new", runtime_path; force = true)        # a process that runs keeps the old file
    return Server(store, runtime_path, compute_runtime_version(), Dict())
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
    new_results = isempty(waiting) ? TestResult[] : run_tests(server.runtime_path, store, checked.program, offsets, waiting)
    add_results!(store, checked, server.runtime_version, new_results)
    foreach(result -> result.outcome in KEPT_OUTCOMES && (results[result.test] = result), new_results)
    all_results = merge(results, Dict(result.test => result for result in new_results))
    return TestReport([all_results[test] for test in tests], obstacles, sort!(compiled), waiting)
end

"""
Open the store in a folder and answer requests until the process ends.
"""
function run_server(folder::String)
    server = open_server(folder)
    socket_path = joinpath(abspath(folder), "socket")
    rm(socket_path; force = true)                                # no other server has this store open
    listener = listen(socket_path)
    chmod(socket_path, 0o600)
    println("The server is ready. Its command is ", server.runtime_path)
    flush(stdout)
    while true
        connection = accept(listener)
        try
            answer_connection!(server, connection)
        catch exception
            exception isa InterruptException && rethrow()
            @warn "a client got no answer" exception
        finally
            close(connection)
        end
    end
end

# A request is its size, the number of its arguments, each argument with a zero byte after it, and
# the input. An answer is one byte, `0` when the request was good, and then the text.
function answer_connection!(server::Server, connection::IO)
    size, argument_count = read(connection, Int), read(connection, Int)
    request = IOBuffer(read(connection, size))
    arguments = [String(readuntil(request, 0x00)) for _ in 1:argument_count]
    answer = answer_request!(server, arguments, read(request, String))
    write(connection, answer.is_good ? '0' : '1', answer.text)
end

function (@main)(arguments)
    length(arguments) == 1 || (println(stderr, "usage: julia --project=<giulia> -m Giulia <folder of the store>"); return 1)
    return run_server(only(arguments))
end
