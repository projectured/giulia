# The tests of the programs of this repository that do not always have the same outcome: part 2 of step 1 of plan/pending/a-team-has-a-common-program.md.
#
#   record   Runs a test file of `test/`, and keeps the text of each program whose tests a server or the run process runs in it.
#   list     Takes the tests with another text out of these programs. A test with an equal text, whose functions have equal texts, counts one time.
#   run      Puts a part of these programs into a store of the server in the language, and runs each test many times: first alone, and then beside processes
#            that compute without an end on the same processors. The probe takes the kept results out of the store before each round, so each round runs
#            each test.
#   limit    Does the same with tests that need a known part of the limit of the time, 1 s of processor time, and prints the outcomes of each one.
#
#   julia --startup-file=no --project probe/tests-with-two-outcomes.jl record <folder> <name of a test file>
#   julia --startup-file=no --project probe/tests-with-two-outcomes.jl list <folder>
#   julia --startup-file=no --project probe/tests-with-two-outcomes.jl run <folder> <part> <parts> <rounds of each half>
#   julia --startup-file=no --project probe/tests-with-two-outcomes.jl limit <folder> <rounds of each half>
include(joinpath(dirname(@__DIR__), "test", "Workers.jl"))
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("NewServerUse", "StoreUse", "InstanceUse")
using Giulia: close_database!, open_database, run_commands!, run_query!

const KIND, FOLDER = ARGS[1], abspath(ARGS[2])
const PROGRAMS, CHOSEN = joinpath(FOLDER, "programs"), joinpath(FOLDER, "chosen")

# ------------------------------------------------------------------------------------------------------------------------------- record

const HELPER_WORLD = Base.get_world_counter()
const UNKNOWN_COUNT = Ref(0)

"Keep the text of a program under its hash, and add the test file that has it."
function keep_program(text)
    name = bytes2hex(sha256(text))[1:16]
    path = joinpath(PROGRAMS, "$name.gl")
    isfile(path) || write(path, text)
    open(file -> println(file, name, '\t', ARGS[3]), joinpath(FOLDER, "origins-$(ARGS[3]).tsv"), "a")
end

keep_checked_program(checked) = try
    keep_program(remove_group_lines(Giulia.write_program(checked)))
catch
    UNKNOWN_COUNT[] += 1
end

const COMMANDS_WITH_TESTS = Dict("set" => 2, "delete" => 2, "bind" => 2, "merge" => 3, "load" => 3, "test" => 2)

"Load a test file with helpers that also keep each program whose tests run."
function record_programs(name)
    mkpath(PROGRAMS)
    @eval function send_request(folder, arguments, input = "")
        result = Base.invoke_in_world(HELPER_WORLD, send_request, folder, arguments, input)
        place = isempty(arguments) ? 0 : get(COMMANDS_WITH_TESTS, arguments[1], 0)
        if 0 < place <= length(arguments) && contains(last(result), r"\"ran(_count)?\": (\[\"|[1-9])")
            code, text = Base.invoke_in_world(HELPER_WORLD, send_request, folder, ["show", arguments[place]])
            code == 0 && keep_program(remove_group_lines(replace(text, r"\A# program .*\n+" => "")))
        end
        return result
    end
    @eval function compile_and_run_tests(runtime_path, store, checked, tests; options...)
        keep_checked_program(checked)
        return Base.invoke_in_world(HELPER_WORLD, compile_and_run_tests, runtime_path, store, checked, tests; options...)
    end
    @eval Giulia function run_checked_tests(server::Server, checked::CheckedProgram, tests::Vector{String})
        $keep_checked_program(checked)
        return Base.invoke_in_world($HELPER_WORLD, run_checked_tests, server, checked, tests)
    end
    try
        Base.include(Main, joinpath(dirname(@__DIR__), "test", "$name.jl"))
    catch exception
        println("$name: the test file ended with $(typeof(exception))")
    end
    path = joinpath(FOLDER, "origins-$name.tsv")
    println("$name: $(isfile(path) ? length(unique(readlines(path))) : 0) programs, and $(UNKNOWN_COUNT[]) programs without a text")
end

# --------------------------------------------------------------------------------------------------------------------------------- list

"The definitions of a program by their names. Methods of one function have one name."
function split_definitions(text)
    definitions = Dict{String,Vector{String}}()
    current, name = String[], ""
    keep() = isempty(name) || push!(get!(definitions, name, String[]), join(current, '\n'))
    for line in split(text, '\n')
        found = match(r"^(?:function|(?:mutable )?struct|abstract type|const|macro|primitive type) +([\w₀-₉!]+)", line)
        if found !== nothing || startswith(line, r"[^\s#]") && !startswith(line, "end")
            keep()
            empty!(current)
            name = found === nothing ? String(first(split(line, r"[(\s]"))) : String(found[1])
        end
        push!(current, line)
    end
    keep()
    return definitions
end

"The texts of a definition and of all that it names, and that these name."
function find_reached_texts(definitions, name)
    reached, waiting = Set([name]), [name]
    while !isempty(waiting)
        for text in definitions[pop!(waiting)], word in eachmatch(r"[\w₀-₉!]+", text)
            haskey(definitions, word.match) && !(word.match in reached) && (push!(reached, word.match); push!(waiting, word.match))
        end
    end
    return hash(sort!([text for found in reached for text in definitions[found]]))
end

function choose_programs()
    known, chosen_count, test_count = Set{UInt64}(), 0, 0
    mkpath(CHOSEN)
    paths = sort!(readdir(PROGRAMS; join = true); by = path -> (-filesize(path), path))
    for path in paths
        # A number behind a name says which one of two things it means. Another store gives other numbers, so the number becomes a part of the name.
        text = replace(read(path, String), r"[₀-₉]+" => digits -> "_n" * map(digit -> '0' + (digit - '₀'), digits))
        definitions = split_definitions(text)
        tests = [name for name in keys(definitions) if startswith(name, "test")]
        new_tests = filter(name -> !(find_reached_texts(definitions, name) in known), tests)
        isempty(new_tests) && continue
        foreach(name -> push!(known, find_reached_texts(definitions, name)), new_tests)
        chosen_count += 1
        test_count += length(new_tests)
        write(joinpath(CHOSEN, basename(path)), text)
        write(joinpath(CHOSEN, basename(path) * ".tests"), join(sort!(new_tests), '\n'))
    end
    println("$(length(paths)) programs; $chosen_count of them have all $test_count different tests")
end

# ---------------------------------------------------------------------------------------------------------------------------------- run

"The outcome of each test in an answer of `test`, with the reason of a stop. A test that passed has no entry in the answer, so `ran` gives it."
function read_test_outcomes(answer)
    value = read_json_answer((0, answer))
    outcomes = Dict{String,String}(test => "passed" for test in value["ran"])
    for problem in value["problems"]
        outcomes[problem["test"]] = strip(join([problem["outcome"], get(problem, "exception", ""), get(problem, "reason", ""), get(problem, "signal", 0) == 0 ? "" : "signal $(problem["signal"])"], " "))
    end
    return outcomes
end

"Call a function while processes compute on each processor that this process can use, two for each one."
function with_other_work(action)
    count = 2 * parse(Int, readchomp(`nproc`))
    processes = [run(`sh -c "while :; do :; done"`; wait = false) for _ in 1:count]
    try
        return action()
    finally
        foreach(process -> kill(process, Base.SIGKILL), processes)
        foreach(process -> wait(process), processes)
    end
end

# `julia --project server/build.jl` makes it.
const SERVER = joinpath(dirname(@__DIR__), "build", "giulia")

"Send a command to the server of a store without a limit of the time."
function ask_store(folder, arguments...; input = devnull)
    process = open(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) $(collect(String, arguments))`); stdin = input))
    answer = read(process, String)
    wait(process)
    return process.exitcode, answer
end

"""
Compile the tests of a program one time, and run them many times with the run process alone, without a server. It is for
the program whose test file has a setting of the compiler.
"""
function run_rounds_without_server(path, round_count)
    chosen_tests, seen = Set(readlines("$path.tests")), Dict{String,Dict{Tuple{String,Bool},Int}}()
    checked = make_checked_program(make_program(read(path, String)))
    tests = [slot for slot in keys(checked.program.definitions) if first(split(slot, '(')) in chosen_tests]
    with_store() do store
        code = use_code!(store, checked, find_reached_slots(checked.checks, tests), [Giulia.TEST_SIGNATURE])
        function run_round(is_beside)
            for result in run_tests(get_runtime_path(), store, code, tests; time_limit = 1.0)
                outcome = strip("$(result.outcome) $(Giulia.describe_run_fault(checked, result.fault))")
                found = get!(Dict{Tuple{String,Bool},Int}, seen, result.test)
                found[(outcome, is_beside)] = get(found, (outcome, is_beside), 0) + 1
            end
        end
        foreach(_ -> run_round(false), 1:round_count)
        with_other_work(() -> foreach(_ -> run_round(true), 1:round_count))
    end
    return seen
end

# This program of `TestRunTest` has 100 tests with an endless recursion. With the normal settings the compiler makes a loop of it, so each test runs until the limit
# of the time, and 200 rounds need more than 5 hours of processor time. With `GIULIA_SETTINGS="copy limit=0"`, as in the test file, the stack becomes full at once. A
# program with 10 of these tests goes to the server with the normal settings.
is_for_run_process(path) = contains(read(path, String), "struct Large9") && length(readlines("$path.tests")) > 10

"Run the tests of a program many times. Return how many times each chosen test had each outcome, alone and beside other work."
function run_rounds(path, round_count)
    chosen_tests, seen = Set(readlines("$path.tests")), Dict{String,Dict{Tuple{String,Bool},Int}}()
    mktempdir() do folder
        process = open(pipeline(addenv(`$SERVER start $folder`, "GIULIA_SEED" => "1"); stderr))
        try
            startswith(readline(process), "The server is ready.") || error("the server did not start")
            code, answer = ask_store(folder, "set", "main", "--from", "1"; input = path)
            code == 0 || error(first(answer, 200))
            database = open_database(joinpath(folder, "store.sqlite"))
            run_commands!(database, "PRAGMA busy_timeout = 10000")
            function run_round(is_beside)
                run_commands!(database, "DELETE FROM results")
                for (test, outcome) in read_test_outcomes(last(ask_store(folder, "test", "main")))
                    first(split(test, '(')) in chosen_tests || continue
                    found = get!(Dict{Tuple{String,Bool},Int}, seen, test)
                    found[(outcome, is_beside)] = get(found, (outcome, is_beside), 0) + 1
                end
            end
            foreach(_ -> run_round(false), 1:round_count)
            with_other_work(() -> foreach(_ -> run_round(true), 1:round_count))
            close_database!(database)
        finally
            kill(process, Base.SIGKILL)
            wait(process)
        end
    end
    return seen
end

function run_programs(part, part_count, round_count)
    names = filter(endswith(".gl"), sort!(readdir(CHOSEN); by = name -> (-filesize(joinpath(CHOSEN, name)), name)))[part:part_count:end]
    faults, kinds, test_count, run_count = String[], Dict{String,Int}(), 0, 0
    for name in names
        time = @elapsed seen = try
            path = joinpath(CHOSEN, name)
            (is_for_run_process(path) ? run_rounds_without_server : run_rounds)(path, round_count)
        catch exception
            push!(faults, "$name did not run: $(first(sprint(showerror, exception), 300))")
            continue
        end
        time > 60 && println("$name: $(round(Int, time)) s")
        # A name that starts with `test` is no test when it is no function without arguments, or when a server refuses it.
        missing_names = setdiff(readlines(joinpath(CHOSEN, "$name.tests")), [String(first(split(test, '('))) for test in keys(seen)])
        isempty(missing_names) || println("$name, no outcome: $(join(missing_names, ", "))")
        for (test, found) in seen
            test_count += 1
            run_count += sum(values(found))
            kind = first(split(first(first(keys(found))), ' '))
            kinds[kind] = get(kinds, kind, 0) + 1
            sum(values(found)) == 2round_count || push!(faults, "$name $test: $(sum(values(found))) of $(2round_count) rounds ran it")
            length(unique(first.(keys(found)))) == 1 || push!(faults, "$name $test, DIFFERENT: " *
                join(("$count times $(repr(outcome))$(is_beside ? " beside other work" : "")" for ((outcome, is_beside), count) in found), ", "))
        end
        flush(stdout)
    end
    println("part $part of $part_count: $test_count tests of $(length(names)) programs, $run_count runs, ", join(("$count $kind" for (kind, count) in sort!(collect(kinds))), ", "))
    foreach(line -> println("  ", line), faults)
end

const LOOP = """
    function compute_long(count::Int)
        value = 1
        for index in 1:count
            value = rem(value * 31 + index, 1000003)
        end
        return value
    end
    """

"Run tests that need from 50 % to 110 % of the limit when no other work runs, by the time of the same loop in Julia."
function check_time_limit(round_count)
    path = joinpath(mkpath(joinpath(FOLDER, "limit")), "limit.gl")
    compute_long = Core.eval(Module(), Meta.parse(LOOP))
    Base.invokelatest(compute_long, 1000)
    count = round(Int, 3 * 10^8 / minimum(@elapsed(Base.invokelatest(compute_long, 3 * 10^8)) for _ in 1:3))
    shares = 50:5:110
    write(path, LOOP * join("\nfunction test_share_$share()\n    return compute_long($(count * share ÷ 100)) >= 0\nend\n" for share in shares))
    write("$path.tests", join(("test_share_$share" for share in shares), '\n'))
    seen = run_rounds(path, round_count)
    println("the outcomes of $round_count runs alone, and of $round_count runs beside other work, by the part of the limit:")
    for share in shares
        found = seen["test_share_$share()"]
        describe(is_beside) = join(("$count $outcome" for ((outcome, beside), count) in sort!(collect(found)) if beside == is_beside), ", ")
        println("  ", lpad(share, 3), " %: ", describe(false), "; beside: ", describe(true))
    end
end

if KIND == "record"
    record_programs(ARGS[3])
elseif KIND == "list"
    choose_programs()
elseif KIND == "run"
    run_programs(parse.(Int, ARGS[3:5])...)
elseif KIND == "limit"
    check_time_limit(parse(Int, ARGS[3]))
else
    error("the kinds are record, list, run and limit")
end
