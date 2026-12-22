# The tasks that compare the ways in which an agent works: the start of each one, a solution, and the check of what an agent made.
#
# All tasks change one program, a small shop in `agent-tasks/program/`. Each task has a folder in `agent-tasks/` with two files. `task.md` is the text that
# the agent gets. `Task.jl` has the start, a solution, wrong solutions, and the requirements of the check. The check runs a program in stock Julia, so it is
# the same for each way of work. A task has the shop alone, or the large program with the shop in it.

include("LargeProgram.jl")

const AGENT_TASK_FOLDER = joinpath(@__DIR__, "agent-tasks")

"The text of each file of a program."
const ProgramFiles = Vector{Pair{String,String}}

"The files of the shop, in the order of the program."
const SHOP_FILES = ["text.gl", "date.gl", "money.gl", "catalog.gl", "customer.gl", "stock.gl", "order.gl", "price.gl", "invoice.gl", "shop.gl", "report.gl",
                    "sample.gl", "test.gl"]

const PROGRAM_NAMES = ["shop", "large"]

read_shop() = ProgramFiles([file => read(joinpath(AGENT_TASK_FOLDER, "program", file), String) for file in SHOP_FILES])

"The files of a program without a change."
make_program_files(program) = [read_shop(); program == "large" ? make_area_files() : ProgramFiles()]

"""
A task. `versions` has the branch and the files of each program of the start, in the order in which they are made. A new branch starts from `main`.
`solution` has the files of a solution in `main`, or the answer to a question, and so has each wrong solution. `failing_tests` are the tests of `main` that do
not pass at the start, without those of the areas. A requirement is a text and a function that gets a `Result` and gives a `Bool`.
"""
struct AgentTask
    name::String
    program::String                          # one of `PROGRAM_NAMES`
    text::String
    versions::Vector{Tuple{String,ProgramFiles}}
    solution::Union{ProgramFiles,String}
    wrong_solutions::Vector{Pair{String,Union{ProgramFiles,String}}}
    failing_tests::Vector{String}
    requirements::Vector{Pair{String,Function}}
end

"The names of the tasks. Each one starts with its number."
list_agent_tasks() =
    sort!(filter(name -> isfile(joinpath(AGENT_TASK_FOLDER, name, "Task.jl")), readdir(AGENT_TASK_FOLDER)); by = name -> parse(Int, first(split(name, '-'))))

"""
Read a task with one of the programs. The file `Task.jl` gives its parts. `versions` there has pairs of a branch and of the changes in it. `keeps_tests` says
that each test of the start must stay as it is. For the large program, the parts in `large` take the place of the others. Two of them are about the areas:
`areas` has the `AreaSettings` of each version, and `solution_areas` those of the solution. Without it, the solution has the areas of the last version.
"""
function read_agent_task(name, program = "shop")
    folder, is_large = joinpath(AGENT_TASK_FOLDER, name), program == "large"
    parts = include(joinpath(folder, "Task.jl"))
    is_large && (parts = merge(parts, get(parts, :large, (;))))
    (; versions, solution, requirements) = parts
    areas = get(parts, :areas, [AreaSettings() for _ in versions])
    make_areas(settings) = is_large ? make_area_files(settings) : ProgramFiles()
    branches, start = Dict("main" => read_shop()), Tuple{String,ProgramFiles}[]
    for ((branch, changes), settings) in zip(versions, areas)
        branches[branch] = change_files(get(branches, branch, branches["main"]), changes)
        push!(start, (branch, [branches[branch]; make_areas(settings)]))
    end
    solution_start = [branches["main"]; make_areas(get(parts, :solution_areas, areas[end]))]
    make_solution(solution) = solution isa String ? solution : change_files(solution_start, solution)
    solution isa String || (requirements = [make_program_requirements(get(parts, :keeps_tests, true)); requirements])
    return AgentTask(name, program, read(joinpath(folder, "task.md"), String), start, make_solution(solution),
                     [text => make_solution(solution) for (text, solution) in get(parts, :wrong_solutions, [])], get(parts, :failing_tests, String[]), requirements)
end

"The files of a branch at the start of a task."
get_start_files(task, branch = "main") = last(task.versions[findlast(version -> first(version) == branch, task.versions)])

"""
Change the files of a program. A change is `file => old text => new text`. The old text is one time in the file. An empty old text puts the new text at the
end. With an expression in place of the old text, each place that fits it changes.
"""
function change_files(files, changes)
    texts = Dict(files)
    for (file, (old, new)) in changes
        place_count = old isa Regex ? count(old, texts[file]) : isempty(old) ? 1 : count(old, texts[file])
        (old isa Regex ? place_count > 0 : place_count == 1) || error("the old text is $place_count times in $file: $old")
        texts[file] = old == "" ? texts[file] * "\n" * new : replace(texts[file], old => new)
    end
    return ProgramFiles([file => texts[file] for (file, _) in files])
end

"The program as one text, with a line for each group."
join_files(files) = join(("# group $file\n$text" for (file, text) in files), "\n")

# The definitions of a program in stock Julia.

"A definition of a program. `slot` is the name, and for a method also the types of its arguments."
struct ShopDefinition
    name::String
    slot::String
    is_function::Bool
    expression::Any
end

is_test(definition) = definition.is_function && startswith(definition.slot, "test_") && endswith(definition.slot, "()")

"Read the definitions of a text. Comments and the numbers of the lines are not a part of them."
function read_shop_definitions(text)
    definitions = ShopDefinition[]
    for expression in Meta.parseall(text).args
        expression isa LineNumberNode && continue
        # A text before a definition is its documentation.
        Meta.isexpr(expression, :macrocall) && expression.args[1] == GlobalRef(Core, Symbol("@doc")) && (expression = expression.args[end])
        expression isa String && continue
        Meta.isexpr(expression, (:error, :incomplete)) && error("the text is no program: $(expression.args[1])")
        push!(definitions, make_shop_definition(Base.remove_linenums!(expression)))
    end
    return definitions
end

function make_shop_definition(expression)
    head = expression isa Expr ? expression.head : :none
    if head in (:function, :(=)) && Meta.isexpr(expression.args[1], (:call, :where, :(::)))
        signature = expression.args[1]
        while !Meta.isexpr(signature, :call)
            signature = signature.args[1]
        end
        types = [Meta.isexpr(argument, :(::)) ? argument.args[end] : :Any for argument in signature.args[2:end]]
        return ShopDefinition(string(signature.args[1]), "$(signature.args[1])($(join(types, ", ")))", true, expression)
    end
    name = head == :struct ? expression.args[2] : head in (:abstract, :const, :(=)) ? expression.args[1] : expression
    while name isa Expr && name.head in (:(=), :<:, :curly, :(::))
        name = name.args[1]
    end
    return ShopDefinition(string(name), string(name), false, expression)
end

"""
Define the definitions in a new module. The order of the text does not count: a definition that names a missing one waits for it. A definition of a name
that is there gets no second meaning, so the text has each slot one time. The name of the module is one that no program has, because a module knows itself
by its name.
"""
function load_shop(definitions)
    slots = [definition.slot for definition in definitions]
    allunique(slots) || error("the program has two definitions of $(first(slot for slot in slots if count(==(slot), slots) > 1))")
    shop, waiting = Module(Symbol("the program")), collect(definitions)
    while !isempty(waiting)
        still_waiting = filter(waiting) do definition
            try
                Core.eval(shop, copy(definition.expression))
                return false
            catch exception
                exception isa UndefVarError || rethrow()
                return true
            end
        end
        length(still_waiting) < length(waiting) || error("the program has no definition for a name in $(join((definition.slot for definition in waiting), ", "))")
        waiting = still_waiting
    end
    return shop
end

# The check of a result.

"""
What an agent made. `program` and `start` are the modules of `main` after and before the work, with their definitions. `solution_tests` are the definitions of
the file `test.gl` of the solution, and the tests of the areas that it changes. `failing_tests` are those of the task.
"""
struct Result
    answer::String
    program::Module
    definitions::Vector{ShopDefinition}
    start::Module
    start_definitions::Vector{ShopDefinition}
    solution_tests::Vector{ShopDefinition}
    failing_tests::Vector{String}
end

"""
Check the text of the program of `main` and the answer of an agent. Return a line for each requirement that does not hold. A program that Julia can not load
has one line.
"""
function find_faults(task::AgentTask, program_text, answer = "")
    start_definitions = read_shop_definitions(join_files(get_start_files(task)))
    solution_tests = task.solution isa String ? ShopDefinition[] : find_solution_tests(task)
    result = try
        definitions = read_shop_definitions(program_text)
        Result(answer, load_shop(definitions), definitions, load_shop(start_definitions), start_definitions, solution_tests, task.failing_tests)
    catch exception
        return ["the program does not load: $(shorten_error(exception))"]
    end
    return filter!(!isnothing, [find_fault(text, holds, result) for (text, holds) in task.requirements])
end

function find_solution_tests(task)
    start_files = Dict(get_start_files(task))
    changed_files = [file => text for (file, text) in task.solution if file != "test.gl" && text != start_files[file]]
    start_expressions = Set(definition.expression for (file, _) in changed_files for definition in read_shop_definitions(start_files[file]))
    changed_tests = filter(definition -> is_test(definition) && !(definition.expression in start_expressions), read_shop_definitions(join_files(changed_files)))
    return [read_shop_definitions(Dict(task.solution)["test.gl"]); changed_tests]
end

function find_fault(text, holds, result)
    try
        return Base.invokelatest(holds, result) === true ? nothing : text
    catch exception
        return "$text: $(shorten_error(exception))"
    end
end

"The start of the first line of the text of an error."
shorten_error(exception) = first(first(split(Base.invokelatest(sprint, showerror, exception), '\n')), 160)

"The names of the tests in a module that do not pass."
find_failing_tests(shop, definitions) = [definition.name for definition in definitions if is_test(definition) && !passes_test(shop, definition.name)]

function passes_test(shop, name)
    try
        return Base.invokelatest(() -> getglobal(shop, Symbol(name))()) === true
    catch
        return false
    end
end

"""
The tests that the difference of two programs reaches, from the definitions of both. Each other test gives the same result in both. A test reaches a definition
when it has its name, or when it reaches one that has this name.
"""
function find_reached_tests(start_definitions, definitions)
    start_expressions = Dict(definition.slot => definition.expression for definition in start_definitions)
    slots = Set(definition.slot for definition in definitions)
    reached = Set(definition.name for definition in definitions if get(start_expressions, definition.slot, nothing) != definition.expression)
    union!(reached, (definition.name for definition in start_definitions if !(definition.slot in slots)))
    users = Dict{String,Vector{String}}()
    for definition in definitions, name in collect_names(definition.expression)
        push!(get!(users, name, String[]), definition.name)
    end
    waiting = collect(reached)
    while !isempty(waiting)
        for user in get(users, pop!(waiting), String[])
            user in reached || (push!(reached, user); push!(waiting, user))
        end
    end
    return filter(definition -> is_test(definition) && definition.name in reached, definitions)
end

"Whether each test passes. The check runs those that the change reaches, and those that do not pass at the start."
function passes_each_test(result)
    reached_tests = find_reached_tests(result.start_definitions, result.definitions)
    failing_at_start = filter(definition -> definition.name in result.failing_tests, result.definitions)
    return isempty(find_failing_tests(result.program, unique(definition -> definition.slot, [reached_tests; failing_at_start])))
end

"All names in an expression."
function collect_names(expression, names = Set{String}())
    expression isa Symbol && push!(names, string(expression))
    expression isa Expr && foreach(part -> collect_names(part, names), expression.args)
    return names
end

"The requirements of each task that changes the program."
function make_program_requirements(keeps_tests)
    requirements = Pair{String,Function}[
        "each test passes" => passes_each_test,
        "the tests of the solution pass" => passes_solution_tests,
    ]
    keeps_tests && push!(requirements, "each test of the start is there, and it did not change" => has_tests_of_start)
    return requirements
end

"Put other definitions in the place of those with the same slot, and add the new ones."
function replace_definitions(definitions, others)
    slots = Set(definition.slot for definition in others)
    return [filter(definition -> !(definition.slot in slots), definitions); others]
end

function passes_solution_tests(result)
    shop = load_shop(replace_definitions(result.definitions, result.solution_tests))
    failing = find_failing_tests(shop, result.solution_tests)
    return isempty(failing) || error(join(failing, ", "))
end

function has_tests_of_start(result)
    held = Dict(definition.slot => definition.expression for definition in result.definitions)
    changed = [definition.name for definition in result.start_definitions if is_test(definition) && get(held, definition.slot, nothing) != definition.expression]
    return isempty(changed) || error(join(changed, ", "))
end

"Whether each test of the start is there. Its text can be another one."
has_test_names_of_start(result) =
    issubset([definition.name for definition in result.start_definitions if is_test(definition)], [definition.name for definition in result.definitions if is_test(definition)])

"Whether a new test does not pass in the program of the start. This program gets each new definition, but none of the changed ones."
function has_test_of_correction(result)
    start_slots = Set(definition.slot for definition in result.start_definitions)
    new_definitions = filter(definition -> !(definition.slot in start_slots), result.definitions)
    shop = load_shop([result.start_definitions; new_definitions])
    return !isempty(find_failing_tests(shop, new_definitions))
end

"Whether a call ends with an error."
function has_error(action)
    try
        action()
        return false
    catch
        return true
    end
end

"The text of the error of a call, or `nothing`."
function find_error_text(action)
    try
        action()
        return nothing
    catch exception
        return exception isa ErrorException ? exception.msg : string(typeof(exception))
    end
end

"The lines of a text of the shop."
get_lines(text) = split(text, '\n'; keepempty = false)

"The names of functions in an answer: the first word of each line."
read_answer_names(answer) = Set(String(found[1]) for found in eachmatch(r"^[^\w\n]*(\w+!?)"m, answer))
