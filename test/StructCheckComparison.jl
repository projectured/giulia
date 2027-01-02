# Random programs that break the conditions of their structs and make them true again, at the safety level 2. A model in stock Julia says which value the run must
# name, and at which method.
#
# The generator makes the text of each statement together with its action in the model, so the model reads no text of the program. Each function calls only
# functions before it, and each loop has at most 3 passes, so each run ends.

load_helpers("LanguageRun", "LanguageText")

const STRUCT_START = """
    mutable struct List
        items::Vector{Int}
        count::Int
    end
    maintains(List, list -> list.count <= length(list.items))
    struct Stack
        items::Vector{Int}
        limit::Int
    end
    maintains(Stack, stack -> stack.items[1] <= stack.limit)
    function push_item!(items::Vector{Int}, item::Int)
        push!(items, item)
        return
    end
    function pop_item!(items::Vector{Int})
        if length(items) > 0
            pop!(items)
        end
        return
    end
    function pass_item!(items::Vector{Int}, item::Int)
        if item > 1
            pop_item!(items)
        end
        return
    end
    function read_items(items::Vector{Int})
        return length(items)
    end
    function pass_items(items::Vector{Int})
        return read_items(items) + 1
    end
    function describe(exception::Any)
        if exception isa ConditionError
            return "condition"
        elseif exception isa BoundsError
            return "bounds"
        end
        return "error"
    end
    """

"What `describe(exception)` puts into the log, without a call whose method the run selects."
const NAME_EXCEPTION = """
    if exception isa ConditionError
        push!(log, "condition")
    elseif exception isa BoundsError
        push!(log, "bounds")
    else
        push!(log, "error")
    end"""

mutable struct ModelList
    items::Vector{Int}
    count::Int
end

struct ModelStack
    items::Vector{Int}
    limit::Int
end

const ModelValue = Union{ModelList,ModelStack}

"""
An exception of the model: the text that the program writes into its log for it, and what gives the reason of a run that it ends. The run prints a value at its end, so the reason has what
each `finally` did to the value.
"""
struct ModelFault <: Exception
    kind::String
    make_reason::Function
end

"A value in the list of the machine. The number is larger than that of each entry before it, and the depth is that of the call which touched the value. An entry that does not wait needs no check."
mutable struct ModelEntry
    const number::Int
    const depth::Int
    const method::String
    const value::ModelValue
    is_waiting::Bool
end

"The state of a run of the model. `entries` is the list of the machine, and `last_number` the number of its last new entry."
mutable struct ModelRun
    const entries::Vector{ModelEntry}
    const log::Vector{String}
    last_number::Int
end

add_model_entry!(run::ModelRun, depth, method, value, is_waiting) = push!(run.entries, ModelEntry(run.last_number += 1, depth, method, value, is_waiting))
get_newest_number(run::ModelRun) = isempty(run.entries) ? 0 : last(run.entries).number

"A call that runs in the model, with its variables and its depth."
struct ModelCall
    run::ModelRun
    method::String
    depth::Int
    variables::Dict{String,ModelValue}
    total::Base.RefValue{Int}
end

is_same_model_value(value::ModelList, other) = value === other
is_same_model_value(value::ModelStack, other) = other isa ModelStack && value.items === other.items && value.limit == other.limit

"The text of an array in a reason. The run shows only the first and the last ten of more than 20 elements, as Julia does with `:limit`."
show_items(items) = repr(items; context = :limit => true)

"How the run names a value and its condition."
describe_model_value(value::ModelList) = ("list.count <= length(list.items)` of `List`, with list = List($(show_items(value.items)), $(value.count))")
describe_model_value(value::ModelStack) = ("stack.items[1] <= stack.limit` of `Stack`, with stack = Stack($(show_items(value.items)), $(value.limit))")

is_good_model_value(value::ModelList) = value.count <= length(value.items)
is_good_model_value(value::ModelStack) = !isempty(value.items) && value.items[1] <= value.limit

"Check the condition of a value that a method made, gives to another function, or leaves."
function check_model_value(value::ModelValue, method)
    # The run counts the elements at its end too, so a `finally` that adds one changes this number, as in the message of a `BoundsError` of Julia.
    value isa ModelStack && isempty(value.items) && throw(ModelFault("bounds", () -> "the index 1 is outside, the number of elements is $(length(value.items))"))
    is_good_model_value(value) || throw(ModelFault("condition", () -> "`$method` broke `$(describe_model_value(value))"))
end

function touch_model_value!(call::ModelCall, value::ModelValue)
    (; entries) = call.run
    any(entry -> entry.is_waiting && entry.depth == call.depth && is_same_model_value(value, entry.value), last(entries, 8)) && return
    add_model_entry!(call.run, call.depth, call.method, value, true)
end

"Check the value of an entry. The run names a broken value one time, so no other entry of it waits then, also none of a call that goes on after a `catch`."
function check_model_entry!(run::ModelRun, entry)
    try
        check_model_value(entry.value, entry.method)
    catch
        for other in run.entries
            is_same_model_value(entry.value, other.value) && (other.is_waiting = false)
        end
        rethrow()
    end
end

"""
Check the values that are newer than the number `old` and that a call below a depth touched, the newest one first. The entries that need no check then go out of the end of the list: those
newer than `old` at the end of a method, whose depth is 0 here, and all of them at a `catch`.
"""
function check_model_entries!(run::ModelRun, old, depth)
    for entry in reverse(run.entries)
        entry.number > old && entry.is_waiting && entry.depth > depth || continue
        check_model_entry!(run, entry)
        entry.is_waiting = false
    end
    while get_newest_number(run) > (depth == 0 ? old : 0) && !last(run.entries).is_waiting
        pop!(run.entries)
    end
end

"Check the values that a call touched before it gives some values to another function, the newest one first. The run stops when one of the given values has a broken condition."
function check_given_values!(call::ModelCall, given)
    for entry in reverse(call.run.entries)
        entry.is_waiting && entry.depth == call.depth && any(value -> is_same_model_value(entry.value, value), given) || continue
        try
            check_model_entry!(call.run, entry)
        catch
            # The machine ends the check of a new entry, which counts when a later touch looks at the last 8 entries.
            add_model_entry!(call.run, call.depth, entry.method, entry.value, false)
            rethrow()
        end
    end
end

"""
A function of the random program: its name, the types of its arguments, and what its body does in the model. The second list has the type `Any` in some functions, so the run finds its
fields. `is_open` says whether the function has a call whose method the run selects, or a call of such a function. The compiler then knows nothing about what the calls of the function
change, so each array that the function gives to a method counts as an array that changes.
"""
struct ModelFunction
    name::String
    types::String
    actions::Vector{Function}
    is_open::Base.RefValue{Bool}
end

"The end of a call by a `return`. The value is the one from before each `finally` on the way."
struct ModelReturn <: Exception
    value::Int
end

function run_model_function(model::ModelFunction, run::ModelRun, depth, first, second, stack)
    old = get_newest_number(run)
    call = ModelCall(run, "$(model.name)($(model.types))", depth, Dict{String,ModelValue}("a" => first, "b" => second, "s" => stack), Ref(0))
    value = try
        foreach(action -> action(call), model.actions)
        call.total[]
    catch exception
        exception isa ModelReturn || rethrow()
        exception.value
    end
    check_model_entries!(run, old, 0)
    return value
end

mutable struct StructGenerator
    const random::MersenneTwister
    const functions::Vector{ModelFunction}
    call_count::Int                          # the calls that the function can still hold
    is_open::Base.RefValue{Bool}             # as in the `ModelFunction` that the generator makes now
    open_name::String                        # the argument of the function with the type `Any`, or ""
    place::Int                               # gives each variable and each line of the log a number of its own
end

choose(generator::StructGenerator, values) = rand(generator.random, values)
make_place!(generator::StructGenerator) = generator.place += 1

"""
What a function does with a variable that holds an array: it gives the array to a method, and one of its steps can change the array. A variable of the type `Any` has the array of the open
argument. The run selects the method of each call with it, also of `length`, so such a call counts as one that gives the array to a method.
"""
mutable struct ArrayUse
    const has_open_type::Bool
    is_given::Bool
    is_changed::Bool
end

"The names that a statement can use: the lists, the stacks, and the arrays with what the method does with each one."
struct StructNames
    lists::Vector{String}
    stacks::Vector{String}
    arrays::Vector{Pair{String,ArrayUse}}
end

copy_names(names::StructNames) = StructNames(copy(names.lists), copy(names.stacks), copy(names.arrays))

"""
The start of a use of an array of a value: its text, and what gives the array in the model. A method touches the value at the read of the array when one of its steps can change this array.
`is_given` says whether the use gives an array of the type `Vector{Int}` to a method. The array of the open argument has the type `Any`, and each use gives it to a method.
"""
function choose_array(generator, names::StructNames, changes::Bool, arrays::Dict{String,Vector{Int}}; is_given = true)
    (; is_open) = generator
    if !isempty(names.arrays) && choose(generator, 1:2) == 1
        name, use = choose(generator, names.arrays)
        use.is_given |= is_given || use.has_open_type
        use.is_changed |= changes
        return name, call -> arrays[name]
    end
    name = choose(generator, [names.lists; names.stacks])
    is_given |= name == generator.open_name
    return "$name.items", function (call)
        value = call.variables[name]
        (changes || is_given && is_open[]) && touch_model_value!(call, value)
        return value.items
    end
end

"Whether the conditions of some variables hold, as a line such as `a.count <= length(a.items) && …` asks. The call `length(b.items)` for the open argument touches its value."
function are_good_arguments!(call::ModelCall, names, open_name)
    return all(names) do name
        name == open_name && touch_model_value!(call, call.variables[name])
        is_good_model_value(call.variables[name])
    end
end

"""
What gives the number in the model that a line such as `if b.count > 2` compares. The field of the open argument has the type `Any`, so the run selects the method of the comparison, and
this call touches the value.
"""
function choose_compared_count(generator, list)
    is_open_argument = list == generator.open_name
    return function (call)
        is_open_argument && touch_model_value!(call, call.variables[list])
        return call.variables[list].count
    end
end

"""
Some statements of a function: their lines, and their actions in the model. `arrays` holds the arrays of the variables of the call that runs, and `can_return` says whether a `return`
can stand here.
"""
function make_struct_statements!(generator::StructGenerator, names::StructNames, arrays, depth, can_return)
    indent = "    "^depth
    lines, actions = String[], Function[]
    add!(action, line) = (push!(lines, line); push!(actions, action))
    # The statements of a block see the names from before it, and the names in it end with it.
    function make_block(can_return = can_return)
        block_lines, block_actions = make_struct_statements!(generator, copy_names(names), arrays, depth + 1, can_return)
        return join(block_lines), call -> foreach(action -> action(call), block_actions)
    end
    for _ in 1:choose(generator, 1:(depth < 3 ? 6 : 3))
        kind = choose(generator, 1:20)
        list, number = choose(generator, names.lists), choose(generator, 0:4)
        if kind <= 3
            add!("$list.count = $number") do call
                touch_model_value!(call, call.variables[list])
                call.variables[list].count = number
            end
        elseif kind == 4
            add!("$list.count = $list.count + 1") do call
                touch_model_value!(call, call.variables[list])
                call.variables[list].count += 1
            end
        elseif kind <= 6
            text, get_array = choose_array(generator, names, true, arrays)
            add!(call -> push!(get_array(call), number), "$(choose(generator, ("push!", "push_item!")))($text, $number)")
        elseif kind == 7
            text, get_array = choose_array(generator, names, true, arrays)
            add!(call -> (items = get_array(call); isempty(items) || pop!(items)), "pop_item!($text)")
        elseif kind == 8
            # The called method can change the array, so the value counts also when this call does not change it.
            text, get_array = choose_array(generator, names, true, arrays)
            add!(call -> (items = get_array(call); number > 1 && !isempty(items) && pop!(items)), "pass_item!($text, $number)")
        elseif kind == 9
            name, more = choose(generator, ("read_items" => 0, "pass_items" => 1, "length" => 0))
            text, get_array = choose_array(generator, names, false, arrays; is_given = name != "length")
            add!(call -> call.total[] += length(get_array(call)) + more, "total = total + $name($text)")
        elseif kind == 10
            name, source = "items$(make_place!(generator))", choose(generator, [names.lists; names.stacks])
            use = ArrayUse(source == generator.open_name, false, false)
            (; is_open) = generator
            add!("$name = $source.items") do call
                (use.is_changed || use.is_given && is_open[]) && touch_model_value!(call, call.variables[source])
                arrays[name] = call.variables[source].items
            end
            push!(names.arrays, name => use)
        elseif kind == 11
            other = choose(generator, [names.lists; names.stacks])
            is_new = choose(generator, 1:2) == 1
            add!("$list.items = $(is_new ? "[$number, 1]" : "$other.items")") do call
                items = is_new ? [number, 1] : call.variables[other].items
                touch_model_value!(call, call.variables[list])
                call.variables[list].items = items
            end
        elseif kind == 12
            name, source = "v$(make_place!(generator))", choose(generator, [names.lists; names.stacks])
            is_list, is_new = choose(generator, 1:2) == 1, choose(generator, 1:2) == 1
            add!("$name = $(is_list ? "List" : "Stack")($(is_new ? "[1, 2]" : "$source.items"), $number)") do call
                items = is_new ? [1, 2] : call.variables[source].items
                call.variables[name] = (is_list ? ModelList : ModelStack)(items, number)
                check_model_value(call.variables[name], call.method)
            end
            push!(is_list ? names.lists : names.stacks, name)
        elseif kind <= 14 && !isempty(generator.functions) && generator.call_count > 0
            generator.call_count -= 1
            called, second, stack = choose(generator, generator.functions), choose(generator, names.lists), choose(generator, names.stacks)
            generator.is_open[] |= called.is_open[] || generator.open_name in (list, second)
            # A call that gets a value with a broken condition ends the run, so most calls look at their values first, and the programs run longer.
            is_guarded, text = choose(generator, 1:4) > 1, "total = total + $(called.name)(log, $list, $second, $stack)"
            (; open_name) = generator
            guard = "$list.count <= length($list.items) && $second.count <= length($second.items) && length($stack.items) > 0 && $stack.items[1] <= $stack.limit"
            add!(is_guarded ? "if $guard\n$indent    $text\n$(indent)end" : text) do call
                given = [call.variables[name] for name in (list, second, stack)]
                is_guarded && !are_good_arguments!(call, (list, second, stack), open_name) && return
                check_given_values!(call, given)
                call.total[] += run_model_function(called, call.run, call.depth + 1, given...)
            end
        elseif kind == 15 && depth < 4
            text, action = make_block()
            get_count = choose_compared_count(generator, list)
            add!(call -> get_count(call) > number && action(call), "if $list.count > $number\n$text$(indent)end")
        elseif kind == 16 && depth < 4
            count = choose(generator, 1:3)
            text, action = make_block()
            add!(call -> foreach(_ -> action(call), 1:count), "for index$(make_place!(generator)) in 1:$count\n$text$(indent)end")
        elseif kind <= 18 && depth < 4
            text, action = make_block()
            has_finally = choose(generator, 1:3) == 1
            caught_text, caught_action = make_block()
            last_text, last_action = has_finally ? make_block(false) : ("", call -> nothing)
            selects = choose(generator, 1:2) == 1
            selects && (generator.is_open[] = true)
            name_exception = selects ? "$indent    push!(log, describe(exception))\n" : replace(NAME_EXCEPTION, r"^"m => "$indent    ") * "\n"
            # Half of the `catch` blocks make the lists true again, so the function can go on.
            repaired = choose(generator, 1:2) == 1 ? copy(names.lists) : String[]
            repair_text = join("$indent    $name.count = 0\n" for name in repaired)
            add!("try\n$text$(indent)catch exception\n$name_exception$repair_text$caught_text$(has_finally ? "$(indent)finally\n$last_text" : "")$(indent)end") do call
                old = get_newest_number(call.run)
                try
                    try
                        action(call)
                    catch exception
                        exception isa ModelFault || rethrow()
                        # The exception left the calls below this one, and the program can still use their values.
                        check_model_entries!(call.run, old, call.depth)
                        push!(call.run.log, exception.kind)
                        for name in repaired
                            touch_model_value!(call, call.variables[name])
                            call.variables[name].count = 0
                        end
                        caught_action(call)
                    end
                finally
                    last_action(call)
                end
            end
        elseif kind == 19
            get_count = choose_compared_count(generator, list)
            add!(call -> get_count(call) > number && throw(ModelFault("error", () -> "fail")), "if $list.count > $number\n$indent    error(\"fail\")\n$(indent)end")
        elseif kind == 20 && can_return
            get_count = choose_compared_count(generator, list)
            add!(call -> get_count(call) == number && throw(ModelReturn(call.total[])), "if $list.count == $number\n$indent    return total\n$(indent)end")
        end
    end
    return map(line -> "$indent$line\n", lines), actions
end

"The text of a random program without the functions of `Text.gl`, and what its function `run` does in the model."
function make_struct_program(random)
    generator = StructGenerator(random, ModelFunction[], 0, Ref(false), "", 0)
    texts = String[]
    for index in 1:choose(generator, 1:5)
        generator.call_count = 2
        type = choose(generator, ("List", "Any"))
        # The first line of the function calls `length(b.items)`, and the run selects its method when the type of `b` is `Any`.
        generator.is_open, generator.open_name = Ref(type == "Any"), type == "Any" ? "b" : ""
        lines, actions = make_struct_statements!(generator, StructNames(["a", "b"], ["s"], []), Dict{String,Vector{Int}}(), 1, true)
        # A run that gives a function a broken value has another reason than the check before the call. Only two calls can give one: that in a `finally`, for a value of a call which an
        # exception left, and that after a `catch`, for a value that the exception named.
        pushfirst!(lines, "    if !(a.count <= length(a.items) && b.count <= length(b.items) && length(s.items) > 0 && s.items[1] <= s.limit)\n        error(\"got\")\n    end\n")
        (; open_name) = generator
        pushfirst!(actions, call -> are_good_arguments!(call, ("a", "b", "s"), open_name) || throw(ModelFault("error", () -> "got")))
        push!(generator.functions, ModelFunction("f$index", "Vector{String}, List, $type, Stack", actions, generator.is_open))
        push!(texts, "function f$index(log::Vector{String}, a::List, b::$type, s::Stack)::Int\n    total = 0\n$(join(lines))    return total\nend\n")
    end
    last_function = last(generator.functions)
    push!(texts, """
        function run(text::String)
            log = String[]
            total = $(last_function.name)(log, List([1, 2, 3], ncodeunits(text)), List([4, 5], 1), Stack([1, 2], 3))
            push!(log, make_number_text(total))
            return join_texts(log, "; ")
        end
        """)
    function run_model(argument)
        run = ModelRun(ModelEntry[], String[], 0)
        try
            total = run_model_function(last_function, run, 2, ModelList([1, 2, 3], ncodeunits(argument)), ModelList([4, 5], 1), ModelStack([1, 2], 3))
            return Giulia.passed, join([run.log; string(total)], "; ")
        catch exception
            exception isa ModelFault || rethrow()
            return Giulia.stopped, exception.make_reason()
        end
    end
    return join([STRUCT_START; texts], "\n"), run_model
end

"""
Run `count` random programs at the safety level 2, and compare each call with the model. `named` counts the calls that end with a broken condition, and `caught` those whose log
has one.
"""
function compare_struct_programs(random, count)
    calls = different = named = caught = 0
    for _ in 1:count
        text, run_model = make_struct_program(random)
        arguments = ("", "a", "abc")
        copy_limit = rand(random, (Compiler.COPY_LIMIT, 0))
        searches = ("GIULIA_SEARCH_EACH" => rand(random, ("1", "100")), "GIULIA_SEARCH_EACH_CHECKS" => rand(random, (nothing, nothing, "1")))
        results = withenv(() -> run_calls(compile_program(TEXT_FUNCTIONS * text; copy_limit), ["run" => argument for argument in arguments]), searches...)
        for (argument, result) in zip(arguments, results)
            expected = run_model(argument)
            calls += 1
            named += contains(expected[2], "` broke `")
            caught += expected[1] == Giulia.passed && contains(expected[2], "condition")
            expected == (result.outcome, result.text) && continue
            different += 1
            println("run($(repr(argument))) with the copy limit $copy_limit gives $((result.outcome, result.text)), and the model gives $expected, in the program:\n$text\n")
        end
    end
    return (; calls, different, named, caught)
end
