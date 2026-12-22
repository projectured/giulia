# Checks the tasks that compare the ways in which an agent works, without an agent:
#
#   julia --project test/check-agent-tasks.jl [--program large] [<task>...]
#
# In stock Julia, the check of a task must refuse the start and each wrong solution, and it must accept the solution. In the server in the language, each
# program of the start and the solution must have no error, and the check must also accept the solution in the text that the server prints. In both, the same
# tests do not pass at the start: those that the task names, and in the large program tests of the areas. The exit code is 1 when a task does not have this.
#
# Each task has a process of its own, and so has each wrong solution, because Julia keeps the code of each program that it loads. Another process runs all tests
# of the program without a change, so that of a task runs only the tests that a difference reaches. `--processes` says how many run at the same time. Before
# them, the command checks the numbers of the comparison.

include("Workers.jl")
include("Setup.jl")
load_helpers("AgentNumbers", "AgentRuns")

# A process that does a part of the work gets `stores`, the folder with the prepared stores, and `part`: `program`, `task` or the number of a wrong solution.
const OPTIONS, NAMES = read_options(ARGS, (; program = "shop", processes = find_process_count(3 * 2^30), stores = "none", part = "none"))
OPTIONS.program in PROGRAM_NAMES || (println(stderr, "the programs are $(join(PROGRAM_NAMES, " and "))"); exit(2))
const TIME_LIMIT, MEMORY_LIMIT = 300, 6 * 2^30

"The tests that do not pass in stock Julia, of those that a difference to the program without a change reaches."
function list_failing_tests(files)
    definitions = read_shop_definitions(join_files(files))
    return find_failing_tests(load_shop(definitions), find_reached_tests(read_shop_definitions(join_files(make_program_files(OPTIONS.program))), definitions))
end

"The faults of the program without a change: each of its tests must pass in stock Julia."
function check_program()
    definitions = read_shop_definitions(join_files(make_program_files(OPTIONS.program)))
    return ["the test $test of the program does not pass" for test in find_failing_tests(load_shop(definitions), definitions)]
end

"The faults of a task in stock Julia, without its wrong solutions. `failing` are the tests that do not pass at the start."
function check_in_julia(task, failing)
    faults, main = String[], get_start_files(task)
    shop_tests = Set(definition.name for definition in read_shop_definitions(Dict(main)["test.gl"]))
    failing_in_shop = filter(in(shop_tests), failing)
    issetequal(failing_in_shop, task.failing_tests) || push!(faults, "at the start, these tests of the shop do not pass: $(join(failing_in_shop, ", "))")
    isempty(task.failing_tests) && !isempty(failing) && push!(faults, "at the start, these tests of the areas do not pass: $(join(failing, ", "))")
    failing_at_first = list_failing_tests(last(first(task.versions)))
    isempty(failing_at_first) || push!(faults, "in the first program, these tests do not pass: $(join(failing_at_first, ", "))")
    return append!(faults, ("the check refuses the solution: $fault" for fault in check_solution(task, task.solution)))
end

check_solution(task, solution) = solution isa String ? find_faults(task, join_files(get_start_files(task)), solution) : find_faults(task, join_files(solution))

"The wrong solutions of a task. The first one is the start, without a change and without an answer."
list_wrong_solutions(task) = ["the start" => (task.solution isa String ? "" : get_start_files(task)); task.wrong_solutions]

"The faults of a task in the server in the language. The work is in a copy of the prepared store, because a job that the system ended starts again."
function check_in_giulia(task, failing, print_line)
    mktempdir(OPTIONS.stores) do folder
        store = joinpath(folder, "store")
        copy_store(get_prepared_store(OPTIONS.stores, task), store)
        with_new_server(send -> check_store(send, task, failing, print_line), store; seed = 1)
    end
end

function check_store(send, task, failing, print_line)
    faults = String[]
    function check_tests(name, expected)
        tests = read_json_answer(send("test", "main", "--all"; limit = STORE_LIMIT))
        not_passed = [chopsuffix(problem["test"], "()") for problem in [tests["problems"]; tests["blocked"]]]
        print_line("$name in Giulia: $(tests["passed"]) tests pass, $(length(not_passed)) do not")
        issetequal(not_passed, expected) || push!(faults, "$name in Giulia: other tests do not pass than in Julia: $(join(symdiff(not_passed, expected), ", "))")
    end
    check_tests("the start", failing)
    task.solution isa String && return faults
    answer = read_json_answer(send("set", "main", "--whole"; input = join_files(task.solution), limit = STORE_LIMIT))
    answer["code"] == 0 && isempty(answer["errors"]) || push!(faults, "the solution has errors: $(answer["errors"])")
    check_tests("the solution", [])
    return append!(faults, ("the check refuses the solution that Giulia prints: $fault" for fault in find_faults(task, last(send("show", "main"; limit = STORE_LIMIT)))))
end

"The faults of a task without its wrong solutions."
function check_agent_task(task, print_line)
    failing = list_failing_tests(get_start_files(task))
    # The server needs its memory first, because Julia keeps that of each program.
    faults = check_in_giulia(task, failing, print_line)
    return append!(faults, check_in_julia(task, failing))
end

"The faults of the check of a task with a wrong solution. It must refuse this solution."
function check_wrong_solution(task, number, print_line)
    name, solution = list_wrong_solutions(task)[number]
    refused = check_solution(task, solution)
    print_line("refuses $name: $(join(refused, " | "))")
    return isempty(refused) ? ["the check accepts $name"] : String[]
end

"Do the work of a process, and print what the check said. Return whether it found no fault."
function run_part(name)
    lines, print_line = String[], text -> push!(lines, "  $text")
    time = @elapsed faults = try
        if OPTIONS.part == "program"
            check_program()
        else
            task, number = read_agent_task(name, OPTIONS.program), tryparse(Int, OPTIONS.part)
            number === nothing ? Base.invokelatest(check_agent_task, task, print_line) : Base.invokelatest(check_wrong_solution, task, number, print_line)
        end
    catch exception
        [first(sprint(showerror, exception, catch_backtrace()), 1500)]
    end
    println(isempty(faults) ? "good " : "FAULT", " $name, $(round(time; digits = 1)) s")
    foreach(println, lines)
    foreach(fault -> println("  FAULT: $fault"), faults)
    return isempty(faults)
end

OPTIONS.part == "none" || exit(run_part(get(NAMES, 1, "the program")) ? 0 : 1)
const CHOSEN_TASKS = isempty(NAMES) ? list_agent_tasks() : NAMES
issubset(CHOSEN_TASKS, list_agent_tasks()) || (println(stderr, "the tasks are $(join(list_agent_tasks(), ", "))"); exit(2))

@testset "the comparison of the numbers" begin
    # Two times as much in one task and half in another one, whatever the size of the numbers is.
    (; ratio, low, high) = compare_numbers([[200, 200], [5, 5]], [[100, 100], [10, 10]])
    @test ratio ≈ 1 && low ≈ 1 && high ≈ 1
    less, more = [[10, 11, 12, 13, 14] for _ in 1:3], [[20, 22, 24, 26, 28] for _ in 1:3]
    (; ratio, low, high) = compare_numbers(less, more)
    @test low < ratio < high < 0.65 && ratio ≈ 0.5
    @test describe_interval.((compare_numbers(less, more), compare_numbers(more, less), compare_numbers(less, less))) ==
          ("the tools need less", "the files need less", "no difference is shown")
    # From 44 solved runs on, a way is less safe than one that solves all 50.
    @test compute_fisher_chance((44, 50), (50, 50)) ≈ 0.0267 atol = 1e-4
    @test compute_fisher_chance((44, 50), (50, 50)) == compute_fisher_chance((50, 50), (44, 50))
    @test compute_fisher_chance((45, 50), (50, 50)) ≈ 0.0563 atol = 1e-4
    @test compute_fisher_chance((50, 50), (50, 50)) ≈ 1
end

build_package()
get_server_program()
# The folder is on the disk and not in the memory, because the stores of the large program have more than 1 GB together.
const RESULTS = mktempdir(joinpath(dirname(@__DIR__), "build"); prefix = "agent-stores-") do stores
    tasks = [read_agent_task(name, OPTIONS.program) for name in CHOSEN_TASKS]
    time = @elapsed prepare_task_stores(stores, tasks, OPTIONS.processes)
    println("the stores are ready after $(round(time; digits = 1)) s")
    make_job(part, name...) = Job(join([name...; part], " "), `$(make_julia_command()) --optimize=0 --heap-size-hint=1500M $(@__FILE__) --program $(OPTIONS.program) --stores $stores --part $part $name`)
    jobs = [make_job("program"); [make_job("task", task.name) for task in tasks];
            [make_job(number, task.name) for task in tasks for number in 1:length(list_wrong_solutions(task))]]
    run_jobs(jobs; process_count = OPTIONS.processes, time_limit = TIME_LIMIT, memory_limit = MEMORY_LIMIT) do result
        print(result.output)
        isempty(result.fault) || println("  $(result.job.name): $(result.fault)")
    end
end
const FAULTY_PARTS = [result.job.name for result in RESULTS if !isempty(result.fault)]
println(isempty(FAULTY_PARTS) ? "the $(length(CHOSEN_TASKS)) tasks are good" : "$(length(FAULTY_PARTS)) of $(length(RESULTS)) parts have a fault: $(join(FAULTY_PARTS, ", "))")
exit(isempty(FAULTY_PARTS) ? 0 : 1)
