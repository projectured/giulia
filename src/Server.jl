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

const EMPTY_STATE = BranchState(0, EMPTY_PROGRAM, Dict())

# Each request has a task of its own. A task holds the lock of the store while it uses the store, `branches`, `runs` or
# the results of a branch. It does not hold the lock while it checks a program, makes machine code or runs tests.
struct Server
    store::Store
    time_limit::Float64                    # seconds of processor time for a test, and for a step of a program
    draw_seed::Function                    # the chance from which the numbers of new things come
    runtime_path::String
    runtime_version::String
    branches::Dict{String,BranchState}
    runs::Vector{ProgramRun}
    folder_lock::ReentrantLock             # a task holds it while it writes the files of a program
end

"""
Open a store for a server, and put the command `giulia` into its folder.
"""
function open_server(folder::String; time_limit::Real = 1.0, draw_seed::Function = draw_seed)
    get_llvm_version()                                           # without LLVM the server ends here, and not at the first edit
    store = open_store(folder)
    runtime_path = build_runtime(joinpath(abspath(folder), "giulia"))
    return Server(store, time_limit, draw_seed, runtime_path, compute_runtime_version(), Dict(), [], ReentrantLock())
end

close_server!(server::Server) = close_store!(server.store)

"""
The state of a branch as the store has it now.
"""
function get_branch_state!(server::Server, branch::String)
    known, number, program = @lock server.store.lock begin
        number = get_program_number(server.store, branch)
        # The state of any branch saves time, because most definitions are the same.
        known = get(() -> isempty(server.branches) ? EMPTY_STATE : first(values(server.branches)), server.branches, branch)
        known.number == number && !has_new_library(known.checked) && return server.branches[branch] = known
        known, number, get_program(server.store, number, known.number, known.checked.program)
    end
    return make_branch_state!(server, branch, known, number, program)
end

"Check a program of a branch, and keep its state. `known` is another state, which saves time."
make_branch_state!(server::Server, branch::String, known::BranchState, number::Int, program::Program) =
    keep_branch_state!(server, branch, known, number, make_checked_program(program, known.checked))

function keep_branch_state!(server::Server, branch::String, known::BranchState, number::Int, checked::CheckedProgram)
    # A result holds again when each function that ran and each method that a call selected has the same key.
    changed_slots = Set(slot for (slot, key) in known.checked.keys if get(checked.keys, slot, nothing) != key)
    selections = collect(union(Set{String}(), (result.selections for result in values(known.results))...))
    known_keys, keys = compute_selection_keys(known.checked, selections), compute_selection_keys(checked, selections)
    changed_selections = Set(name for name in selections if known_keys[name] != keys[name])
    @lock server.store.lock begin
        results = filter(((_, result),) -> isdisjoint(result.used_slots, changed_slots) && isdisjoint(result.selections, changed_selections), known.results)
        return server.branches[branch] = BranchState(number, checked, results)
    end
end

"""
Put an edited program of a branch into the store, and return its state and the answer that describes the edit. The program was made from the programs
`origins`, and `known` is the state with the first one. Return `nothing` when the branch has another program now. The answer is made before the store
changes, so a fault in it changes nothing. Its entries have at most `room` characters together. `source` is the program from which a merge took its parts. `own` is as in `put_program!`.
"""
function put_branch_state!(server::Server, branch::String, known::BranchState, origins::Vector{Int}, edited::EditedProgram, room::Int; source::Union{Program,Nothing} = nothing,
                           own::Union{Pair{Int,EditedProgram},Nothing} = nothing)
    (; store) = server
    checked = make_checked_program(edited.program, known.checked)
    answer = describe_edit(known.checked, checked, edited, room; source)
    @lock store.lock begin
        number = put_program!(store, branch, origins, edited; own)
        number === nothing && return nothing
        state = known
        if number != known.number
            foreach(run -> run.branch == branch && notify(run.news), server.runs)
            state = keep_branch_state!(server, branch, known, number, checked)
        end
        return (; state, answer)
    end
end

"Let a branch have the program of another one. Return its state, or `nothing` when it has another program than `known` now."
function move_branch_state!(server::Server, branch::String, known::BranchState, source::BranchState)
    (; store) = server
    @lock store.lock begin
        get_program_number(store, branch) == known.number || return nothing
        change_store!(() -> move_branch!(store, branch, source.number), store)
        foreach(run -> run.branch == branch && notify(run.news), server.runs)
        return keep_branch_state!(server, branch, known, source.number, source.checked)
    end
end

"What a request for the tests of a branch gave. `obstacles` holds the tests that can not run. `faults` says why the server could not make some machine code."
struct TestReport
    checked::CheckedProgram
    results::Vector{TestResult}
    obstacles::Dict{String,String}
    compiled::Vector{String}
    ran::Vector{String}
    faults::Vector{MachineCodeException}
end

"""
Give the result of each test of a program. Compile and run only what no kept result answers.
"""
function run_state_tests!(server::Server, state::BranchState)
    (; checked, results) = state
    store = server.store
    tests = [slot for slot in keys(checked.program.definitions) if is_test(checked.program, slot)]
    obstacles = filter(((slot, _),) -> haskey(checked.program.definitions, slot) && is_test(checked.program, slot), find_obstacles(checked))
    filter!(test -> !haskey(obstacles, test), tests)
    known_results = @lock store.lock begin
        known = copy(results)
        for test in tests
            haskey(results, test) && continue
            result = find_result(server, checked, test)
            result === nothing || (known[test] = result)
            # The next request looks at the files of the machine again.
            result === nothing || !isempty(result.inputs) || (results[test] = result)
        end
        known
    end
    waiting = filter(test -> !haskey(known_results, test), tests)
    isempty(waiting) && return TestReport(checked, [known_results[test] for test in tests], obstacles, [], [], [])
    (; new_results, compiled, ran, unmade, faults) = run_waiting_tests(server, checked, waiting)
    @lock store.lock begin
        add_results!(server, checked, new_results)
        foreach(result -> is_kept(result) && isempty(result.inputs) && (results[result.test] = result), new_results)
    end
    foreach(result -> known_results[result.test] = result, new_results)
    filter!(test -> !haskey(unmade, test), tests)
    return TestReport(checked, [known_results[test] for test in tests], merge(obstacles, unmade), compiled, ran, faults)
end

"""
Run tests of a checked program. A test that reaches a function without machine code does not run, and `unmade` names this function. The others run.
"""
function run_waiting_tests(server::Server, checked::CheckedProgram, waiting::Vector{String})
    unmade, faults, compiled = Dict{String,String}(), MachineCodeException[], String[]
    ran = waiting
    while !isempty(ran)
        try
            new_results, made = run_checked_tests(server, checked, ran)
            return (; new_results, compiled = [compiled; made], ran, unmade, faults)
        catch exception
            exception isa MachineCodeException || rethrow()
            is_unmade(slot) = checked.keys[slot] in exception.keys
            blocked = Dict(test => first(filter(is_unmade, sort!(collect(reached)))) for test in ran
                           for reached in (find_reached_slots(checked.checks, [test]),) if any(is_unmade, reached))
            # Without the code that calls a test, no test can run.
            isempty(blocked) && rethrow()
            report_fault!(server, "the server could not make some machine code", exception)
            merge!(unmade, blocked), push!(faults, exception), append!(compiled, exception.compiled)
            ran = filter(test -> !haskey(blocked, test), ran)
        end
    end
    return (; new_results = TestResult[], compiled, ran, unmade, faults)
end

run_branch_tests!(server::Server, branch::String) = run_state_tests!(server, get_branch_state!(server, branch))

"Run tests of a checked program. Return their results, and the slots whose code was made for this run."
function run_checked_tests(server::Server, checked::CheckedProgram, tests::Vector{String})
    (; store) = server
    code = use_code!(store, checked, find_reached_slots(checked.checks, tests), [TEST_SIGNATURE])
    try
        return run_tests(server.runtime_path, store, checked, code, tests; server.time_limit), code.compiled
    finally
        release_code!(store, code)
    end
end

"""
The message with the newest program of its branch for a program that runs, or `nothing` when it has this program.
"""
function update_run!(server::Server, run::ProgramRun)
    (; store) = server
    number = @lock store.lock get_program_number(store, run.branch)
    number == run.number && return nothing
    run.number = number
    try
        state = get_branch_state!(server, run.branch)
        run.number = state.number
        return make_update!(store, run, state.checked)
    catch exception
        exception isa InterruptException && rethrow()
        report_fault!(server, "an update of a program gave a fault in the server", exception)
        return make_refusal(store, run, describe_fault(exception))
    end
end

"Report a fault in the log of the server. What the server learned before it can be wrong, and the store has it all."
function report_fault!(server::Server, message::String, exception)
    @lock server.store.lock empty!(server.branches)
    @error message exception = (exception, catch_backtrace())
end

"The text of an answer about an exception. A function that can have no block is no fault in the server."
function describe_fault(exception)
    reason = sprint(showerror, exception)
    return startswith(reason, NO_BLOCK_START) ? reason : "a fault in the server: $reason"
end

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

# A request runs on all threads, also while another one makes much machine code, because this work gives its threads
# away after each function. A program that runs needs little time, and it has the thread for short work.
function answer_requests!(server::Server, listener::PipeServer)
    while isopen(listener)
        connection = accept(listener)
        errormonitor(Threads.@spawn :interactive try
            answer_connection!(server, connection)
        catch exception
            exception isa InterruptException && rethrow()
            @warn "a client got no answer" exception
        finally
            close(connection)
        end)
    end
end

const OLD_CLIENT_REFUSAL = "this giulia is older than its server: start the server again, and it writes the right giulia into the folder of the store"

# A request is its size, the number of its texts, each text with a zero byte after it, and the input. The texts are the arguments and then the working folder of the agent.
# Their number is negative. A client that sends no folder gives a positive one, and gets a refusal: its last argument is no folder.
# An answer is one byte, `0` when the request was good, and then the text. The answer to `run` is
# the byte `r`, and then the messages of the run until its process ends.
function answer_connection!(server::Server, connection::IO)
    size, text_count = read(connection, Int), -read(connection, Int)
    request = IOBuffer(read(connection, size))
    if text_count < 1
        write(connection, '1', make_answer(false, (; error = OLD_CLIENT_REFUSAL)).text)
        return
    end
    arguments = [String(readuntil(request, 0x00)) for _ in 1:text_count]
    folder = pop!(arguments)
    input = read(request, String)
    answer = with(() -> fetch(Threads.@spawn answer_request!(server, arguments, input)), AGENT_FOLDER => folder)
    if answer isa ProgramRun
        (; store) = server
        try
            serve_run!(() -> update_run!(server, answer), store, answer, connection)
        finally
            @lock store.lock filter!(!=(answer), server.runs)
        end
    else
        write(connection, answer.is_good ? '0' : '1', answer.text)
    end
end

function (@main)(arguments)
    length(arguments) == 1 || (println(stderr, "usage: julia --project=<giulia> -m Giulia <folder of the store>"); return 1)
    try
        run_server(only(arguments))
    catch exception
        exception isa Union{DatabaseException,LibraryException,StoreException} || rethrow()
        println(stderr, "the server can not run: ", exception.message)
        return 1
    end
end
