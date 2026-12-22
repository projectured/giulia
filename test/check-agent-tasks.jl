# Checks the tasks that compare the ways in which an agent works, without an agent:
#
#   julia --project test/check-agent-tasks.jl [<task>...]
#
# In stock Julia, the check of a task must refuse the start and each wrong solution, and it must accept the solution. In the server in the language, each
# program of the start and the solution must have no error, and the check must also accept the solution in the text that the server prints. In both, only the
# tests that the task names do not pass at the start. The exit code is 1 when a task does not have this.

include("Setup.jl")
load_helpers("AgentTasks", "InstanceUse", "NewServerUse")

"The faults of a task in stock Julia."
function check_in_julia(task, print_line)
    faults, main = String[], get_start_files(task)
    definitions = read_shop_definitions(join_files(main))
    failing = find_failing_tests(load_shop(definitions), definitions)
    issetequal(failing, task.failing_tests) || push!(faults, "at the start, these tests do not pass: $(join(failing, ", "))")
    first_definitions = read_shop_definitions(join_files(last(first(task.versions))))
    failing = find_failing_tests(load_shop(first_definitions), first_definitions)
    isempty(failing) || push!(faults, "in the first program, these tests do not pass: $(join(failing, ", "))")
    find_faults_of(solution) = solution isa String ? find_faults(task, join_files(main), solution) : find_faults(task, join_files(change_files(main, solution)))
    for (name, solution) in ["the start" => (task.solution isa String ? "" : []); task.wrong_solutions]
        refused = find_faults_of(solution)
        print_line("refuses $name: $(join(refused, " | "))")
        isempty(refused) && push!(faults, "the check accepts $name")
    end
    append!(faults, ("the check refuses the solution: $fault" for fault in find_faults_of(task.solution)))
    return faults
end

"The faults of a task in the server in the language."
function check_in_giulia(task, print_line)
    faults = String[]
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            function set_files(branch, files)
                answer = read_json_answer(send("set", branch, "--whole"; input = join_files(files)))
                answer["code"] == 0 && isempty(answer["errors"]) || push!(faults, "$branch has errors: $(answer["errors"])")
                return answer
            end
            check_tests(name, expected) = begin
                tests = read_json_answer(send("test", "main"))
                failing = [chopsuffix(problem["test"], "()") for problem in [tests["problems"]; tests["blocked"]]]
                print_line("$name in Giulia: $(tests["passed"]) tests pass, $(length(failing)) do not")
                issetequal(failing, expected) || push!(faults, "$name in Giulia: these tests do not pass: $(join(failing, ", "))")
            end
            branches = Set(["main"])
            for (branch, files) in task.versions
                branch in branches || send("branch", branch, "main")
                push!(branches, branch)
                set_files(branch, files)
            end
            check_tests("the start", task.failing_tests)
            task.solution isa String && return
            set_files("main", change_files(get_start_files(task), task.solution))
            check_tests("the solution", [])
            append!(faults, ("the check refuses the solution that Giulia prints: $fault" for fault in find_faults(task, last(send("show", "main")))))
        end
    end
    return faults
end

"Check a task, and print what the check said. Return whether the task has no fault."
function check_agent_task(name)
    lines = String[]
    time = @elapsed faults = try
        task = read_agent_task(name)
        print_line(text) = push!(lines, "  $text")
        [Base.invokelatest(check_in_julia, task, print_line); Base.invokelatest(check_in_giulia, task, print_line)]
    catch exception
        [first(sprint(showerror, exception, catch_backtrace()), 1500)]
    end
    println(isempty(faults) ? "good " : "FAULT", " $name, $(round(time; digits = 1)) s")
    foreach(println, lines)
    foreach(fault -> println("  FAULT: $fault"), faults)
    return isempty(faults)
end

const CHOSEN_TASKS = isempty(ARGS) ? list_agent_tasks() : ARGS
issubset(CHOSEN_TASKS, list_agent_tasks()) || (println(stderr, "the tasks are $(join(list_agent_tasks(), ", "))"); exit(2))
const ARE_GOOD = map(check_agent_task, CHOSEN_TASKS)
println("$(count(ARE_GOOD)) of $(length(ARE_GOOD)) tasks are good")
exit(all(ARE_GOOD) ? 0 : 1)
