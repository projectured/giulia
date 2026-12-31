# Runs programs whose structs have conditions, at the safety level 2 and at the lower levels.

load_helpers("LanguageRun", "LanguageText", "StructCheckComparison")

const STRUCT_TEXT = TEXT_FUNCTIONS * """
    mutable struct List
        items::Vector{Int}
        count::Int
    end
    maintains(List, list -> list.count <= length(list.items))
    struct Stack
        items::Vector{Int}
        count::Int
    end
    maintains(Stack, stack -> stack.count == length(stack.items))
    # The condition reads an element, so it can throw.
    mutable struct Queue
        items::Vector{Int}
        first::Int
    end
    maintains(Queue, queue -> queue.items[queue.first] >= 0)
    # The condition calls a method that makes a value and breaks its condition between two of its own steps.
    mutable struct Group
        size::Int
    end
    maintains(Group, group -> count_up(group.size) < 4)
    mutable struct Holder
        list::Union{Nothing, List}
        lists::Vector{List}
    end

    abstract type Counted end
    mutable struct Wallet <: Counted
        count::Int
    end
    maintains(Wallet, wallet -> wallet.count < 5)
    mutable struct Purse <: Counted
        count::Int
    end

    function count_up(size::Int)
        list = List([1], 1)
        list.count = list.count + size
        for index in 1:size
            push!(list.items, index)
        end
        return length(list.items)
    end
    function add!(list::List, item::Int)
        list.count = list.count + 1
        push!(list.items, item)
        return list.count
    end
    function add_wrong!(list::List, item::Int)
        list.count = list.count + 1
        return list.count
    end
    function drop!(list::List)
        items = list.items
        pop!(items)
        return length(items)
    end
    function push_items!(items::Vector{Int}, item::Int)
        push!(items, item)
        return
    end
    function drop_items!(items::Vector{Int})
        pop!(items)
        return
    end
    function read_first(items::Vector{Int})
        return items[1]
    end
    function give_push!(list::List)
        push_items!(list.items, 3)
        return list.count
    end
    function give_drop!(list::List)
        drop_items!(list.items)
        return list.count
    end
    # The method changes the array through a new value, whose type parameter comes from the array.
    struct Boxed{T}
        value::T
    end
    function drop_boxed_items!(items::Vector{Int})
        boxed = Boxed(items)
        pop!(boxed.value)
        return
    end
    function give_boxed_drop!(list::List)
        drop_boxed_items!(list.items)
        return list.count
    end
    function give_read(list::List)
        return read_first(list.items)
    end
    function drop_stack(stack::Stack)
        pop!(stack.items)
        return stack.count
    end
    function drop_pair!(list::List)
        (items, count) = (list.items, list.count)
        pop!(items)
        return count
    end
    # The compiler does not follow an array that another array holds.
    function drop_each!(list::List)
        for items in [list.items]
            pop!(items)
        end
        return list.count
    end
    function drop_later!(list::List)
        drop = () -> pop!(list.items)
        drop()
        return list.count
    end
    function drop_chosen!(list::List, other::List, takes_first::Bool)
        items = other.items
        if takes_first
            items = list.items
        end
        pop!(items)
        return list.count + other.count
    end
    function set_inner!(holder::Holder)
        list = holder.list
        if list !== nothing
            list.count = 8
        end
        return
    end
    function set_element!(holder::Holder)
        holder.lists[2].count = 9
        return
    end
    # The run finds the field, and the value can be of more than one struct with a condition.
    function set_open!(value::Any, count::Int)
        value.count = count
        return count
    end
    function drop_open!(value::Any)
        items = value.items
        pop!(items)
        return length(items)
    end
    function give_drop_open!(value::Any)
        drop_items!(value.items)
        return 1
    end
    function give_read_open(value::Any)
        return read_first(value.items::Vector{Int})
    end
    # The language computes these operations for the array that the run finds.
    function push_open!(value::Any)
        push!(value.items, 5)
        return length(value.items)::Int
    end
    function set_first_open!(value::Any, item::Int)
        value.items[1] = item
        return value.items[1]::Int
    end
    function drop_union!(list::List, is_dropped::Bool)
        items = nothing
        if is_dropped
            items = list.items
        end
        if items !== nothing
            pop!(items)
        end
        return 1
    end
    function set_counted!(value::Counted, count::Int)
        value.count = count
        return count
    end
    function set_maybe!(value::Union{Nothing, List}, count::Int)
        value.count = count
        return count
    end
    function step_all!(list::List, count::Int)
        for index in 1:count
            push!(list.items, index)
            list.count = list.count + 1
        end
        return list.count
    end
    # Each pass touches another one of the lists, so the last entries never have the value of the step.
    function step_many!(lists::Vector{List}, count::Int, last::Int)
        for index in 1:count
            list = lists[rem(index, length(lists)) + 1]
            list.count = 0
        end
        lists[5].count = last
        return length(lists)
    end
    # Each pass touches a new value.
    function make_many(count::Int, last::Int)
        list = List([1], 1)
        for index in 1:count
            list = List([1, 2], 2)
            list.count = 1
        end
        list.count = last
        return list.count
    end
    function drop_many!(stacks::Vector{Stack}, count::Int, is_right::Bool)
        for index in 1:count
            items = stacks[rem(index, length(stacks)) + 1].items
            push!(items, index)
            pop!(items)
        end
        if !is_right
            pop!(stacks[3].items)
        end
        return length(stacks)
    end
    function set_first!(queue::Queue, first::Int)
        queue.first = first
        return first
    end
    function set_size!(group::Group, size::Int)
        group.size = size
        return size
    end
    function add_checked!(list::List, item::Int)
        requires(item > 0)
        provides(count -> count < 3)
        list.count = list.count + item
        return list.count
    end
    function add_with!(list::List; item::Int = 1)
        list.count = list.count + item
        return list.count
    end
    # The method makes no value of the program, also when the run checks the condition of a struct that can not change.
    function drop_quietly(stack::Stack, is_right::Bool)
        declares(makes_nothing)
        stack.items[1] = 5
        if !is_right
            pop!(stack.items)
        end
        return stack.count
    end
    function fail_inside!(list::List)
        list.count = 100
        error("inside")
    end
    function fail_finally!(list::List)
        try
            fail_inside!(list)
        finally
            list.count = 1
        end
        return
    end
    function fail_kept!(list::List)
        try
            fail_inside!(list)
        finally
            for index in 1:3
                if index == 2
                    break
                end
            end
            list.count = 1
        end
        return list.count
    end
    # The condition holds again before the `catch` takes the exception.
    function fail_repaired!(list::List)
        list.count = 100
        try
            error("inside")
        catch
            list.count = 2
        end
        return list.count
    end
    function fail_after!(list::List, count::Int)
        if count == 0
            list.count = 100
            error("deep")
        end
        fail_after!(list, count - 1)
        return
    end
    function walk_down(list::List, count::Int)::Int
        list.count = 1
        return walk_down(list, count + 1) + 1
    end

    function describe_exception(exception::Any)
        if exception isa ConditionError
            if exception.kind === :maintains
                return "maintains"
            end
            return "another kind"
        elseif exception isa ErrorException
            return exception.msg
        elseif exception isa BoundsError
            return "bounds"
        elseif exception isa StackOverflowError
            return "stack"
        end
        return "other"
    end
    function make_lists(count::Int)
        lists = List[]
        for index in 1:count
            push!(lists, List([1], 1))
        end
        return lists
    end
    function make_stacks(count::Int)
        stacks = Stack[]
        for index in 1:count
            push!(stacks, Stack([1], 1))
        end
        return stacks
    end
    function do_step(name::String)
        list = List([1, 2], 2)
        if name == "add"
            return add!(list, 3)
        elseif name == "add_wrong"
            return add_wrong!(list, 3)
        elseif name == "drop"
            return drop!(list)
        elseif name == "give_push"
            return give_push!(list)
        elseif name == "give_drop"
            return give_drop!(list)
        elseif name == "give_boxed_drop"
            return give_boxed_drop!(list)
        elseif name == "give_read"
            return give_read(list)
        elseif name == "stack"
            return drop_stack(Stack([1, 2], 2))
        elseif name == "make"
            return List([1], 2).count
        elseif name == "make_stack"
            return Stack([1], 2).count
        elseif name == "pair"
            return drop_pair!(list)
        elseif name == "each"
            return drop_each!(list)
        elseif name == "later"
            return drop_later!(list)
        elseif name == "chosen"
            return drop_chosen!(list, List([1, 2], 1), false)
        elseif name == "chosen_wrong"
            return drop_chosen!(list, List([1, 2], 1), true)
        elseif name == "inner"
            set_inner!(Holder(list, List[]))
        elseif name == "inner_nothing"
            set_inner!(Holder(nothing, List[]))
        elseif name == "element"
            set_element!(Holder(nothing, [list, list]))
        elseif name == "open"
            return set_open!(list, 1)
        elseif name == "open_wrong"
            return set_open!(list, 3)
        elseif name == "open_drop"
            return drop_open!(list)
        elseif name == "open_drop_stack"
            return drop_open!(Stack([1, 2], 2))
        elseif name == "open_drop_queue"
            return drop_open!(Queue([1, 2], 1))
        elseif name == "open_give"
            return give_drop_open!(list)
        elseif name == "open_give_queue"
            return give_drop_open!(Queue([1, 2], 1))
        elseif name == "open_push"
            return push_open!(list)
        elseif name == "open_push_stack"
            return push_open!(Stack([1, 2], 2))
        elseif name == "open_set"
            return set_first_open!(Queue([1, 2], 1), 7)
        elseif name == "open_set_wrong"
            return set_first_open!(Queue([1, 2], 1), -1)
        elseif name == "union"
            return drop_union!(list, false)
        elseif name == "union_drop"
            return drop_union!(list, true)
        elseif name == "open_read"
            return give_read_open(list)
        elseif name == "counted"
            return set_counted!(Wallet(1), 4)
        elseif name == "counted_wrong"
            return set_counted!(Wallet(1), 5)
        elseif name == "counted_other"
            return set_counted!(Purse(1), 5)
        elseif name == "maybe"
            return set_maybe!(list, 1)
        elseif name == "maybe_wrong"
            return set_maybe!(list, 4)
        elseif name == "loop"
            return step_all!(list, 1000)
        elseif name == "many"
            return step_many!(make_lists(100), 30000, 1)
        elseif name == "many_wrong"
            return step_many!(make_lists(100), 30000, 2)
        elseif name == "new_values"
            return make_many(30000, 1)
        elseif name == "new_values_wrong"
            return make_many(30000, 3)
        elseif name == "many_stacks"
            return drop_many!(make_stacks(100), 30000, true)
        elseif name == "many_stacks_wrong"
            return drop_many!(make_stacks(100), 30000, false)
        elseif name == "queue"
            return set_first!(Queue([1, 0 - 1], 1), 1)
        elseif name == "queue_wrong"
            return set_first!(Queue([1, 0 - 1], 1), 2)
        elseif name == "queue_throws"
            return set_first!(Queue([1, 0 - 1], 1), 3)
        elseif name == "group"
            return set_size!(Group(1), 2)
        elseif name == "group_wrong"
            return set_size!(Group(1), 3)
        elseif name == "make_group"
            return Group(3).size
        elseif name == "checked"
            return add_checked!(List([1, 2, 3], 1), 1)
        elseif name == "checked_both"
            return add_checked!(list, 1)
        elseif name == "with"
            return add_with!(List([1, 2], 1))
        elseif name == "with_wrong"
            return add_with!(list; item = 2)
        elseif name == "quiet"
            return drop_quietly(Stack([1, 2], 2), true)
        elseif name == "quiet_wrong"
            return drop_quietly(Stack([1, 2], 2), false)
        elseif name == "inside"
            fail_inside!(list)
        elseif name == "finally"
            fail_finally!(list)
        elseif name == "kept"
            return fail_kept!(list)
        elseif name == "repaired"
            return fail_repaired!(list)
        elseif name == "after"
            fail_after!(list, 5)
        elseif name == "deep"
            return walk_down(list, 0)
        end
        return 0
    end
    function run_step(name::String)
        return make_number_text(do_step(name))
    end
    function run_caught(name::String)
        try
            return make_number_text(do_step(name))
        catch exception
            return describe_exception(exception)
        end
    end
    function run_caught_twice(name::String)
        try
            return run_caught(name)
        catch exception
            return describe_exception(exception)
        end
    end
    # The value in the exception is the one of the program, and a value of a struct that can not change is equal to it.
    function run_value(name::String)
        try
            do_step(name)
        catch exception
            if exception isa ConditionError
                value = exception.value
                if value isa List
                    return make_number_text(value.count + 1000 * length(value.items))
                elseif value isa Stack
                    return make_number_text(value.count + 1000 * length(value.items))
                end
            end
        end
        return "no value"
    end
    # After a `catch` took the exception, the list of the machine has none of the values.
    function run_again(name::String)
        list = List([1, 2], 2)
        first = run_caught_twice(name)
        add!(list, 3)
        return combine_texts([first, " ", run_caught_twice(name), " ", make_number_text(list.count)])
    end
    """

const SEARCHES = ("each value" => ("GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1"),
                  "each check" => ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1"),
                  "the tests" => ())

"The reason of a broken condition of a struct."
broken(method, condition, type, value) = "`$method` broke `$condition` of `$type`, with $(lowercase(type)) = $value"
broken_list(method, value) = broken(method, "list.count <= length(list.items)", "List", "List($value)")
broken_stack(method, value) = broken(method, "stack.count == length(stack.items)", "Stack", "Stack($value)")
broken_named(method, value) = broken(method, "named.count == length(named.items)", "Named", "Named($value)")

# Each step, with its result, or with the reason and the type of the exception.
const STEPS = [
    "add" => "3", "drop" => broken_list("drop!(List)", "[1], 2"), "add_wrong" => broken_list("add_wrong!(List, Int)", "[1, 2], 3"),
    "give_push" => "2", "give_drop" => broken_list("give_drop!(List)", "[1], 2"),
    "give_boxed_drop" => broken_list("give_boxed_drop!(List)", "[1], 2"), "give_read" => "1", "stack" => broken_stack("drop_stack(Stack)", "[1], 2"),
    "make" => broken_list("do_step(String)", "[1], 2"), "make_stack" => broken_stack("do_step(String)", "[1], 2"),
    "pair" => broken_list("drop_pair!(List)", "[1], 2"), "each" => "2", "later" => broken_list("Closure {1, drop_later!(List)}()", "[1], 2"),
    "chosen" => "3", "chosen_wrong" => broken_list("drop_chosen!(List, List, Bool)", "[1], 2"),
    "inner" => broken_list("set_inner!(Holder)", "[1, 2], 8"), "inner_nothing" => "0", "element" => broken_list("set_element!(Holder)", "[1, 2], 9"),
    "open" => "1", "open_wrong" => broken_list("set_open!(Any, Int)", "[1, 2], 3"), "open_drop" => broken_list("drop_open!(Any)", "[1], 2"),
    "open_drop_stack" => broken_stack("drop_open!(Any)", "[1], 2"), "open_drop_queue" => "1", "open_give" => broken_list("give_drop_open!(Any)", "[1], 2"),
    "open_give_queue" => "1", "open_read" => "1",
    "open_push" => "3", "open_push_stack" => broken_stack("push_open!(Any)", "[1, 2, 5], 2"),
    "open_set" => "7", "open_set_wrong" => broken("set_first_open!(Any, Int)", "queue.items[queue.first] >= 0", "Queue", "Queue([-1, 2], 1)"),
    "union" => "1", "union_drop" => broken_list("drop_union!(List, Bool)", "[1], 2"),
    "counted" => "4", "counted_wrong" => broken("set_counted!(Counted, Int)", "wallet.count < 5", "Wallet", "Wallet(5)"), "counted_other" => "5",
    "maybe" => "1", "maybe_wrong" => broken_list("set_maybe!(Union{Nothing,List}, Int)", "[1, 2], 4"),
    "loop" => "1002", "many" => "100", "many_wrong" => broken_list("step_many!(Vector{List}, Int, Int)", "[1], 2"),
    "new_values" => "1", "new_values_wrong" => broken_list("make_many(Int, Int)", "[1, 2], 3"),
    "many_stacks" => "100", "many_stacks_wrong" => broken_stack("drop_many!(Vector{Stack}, Int, Bool)", "Int64[], 1"),
    "queue" => "1", "queue_wrong" => broken("set_first!(Queue, Int)", "queue.items[queue.first] >= 0", "Queue", "Queue([1, -1], 2)"),
    "queue_throws" => "the index 3 is outside, the number of elements is 2",
    "group" => "2", "group_wrong" => broken("set_size!(Group, Int)", "count_up(group.size) < 4", "Group", "Group(3)"),
    "make_group" => broken("do_step(String)", "count_up(group.size) < 4", "Group", "Group(3)"),
    "checked" => "2", "checked_both" => broken_list("add_checked!(List, Int)", "[1, 2], 3"),
    "with" => "2", "with_wrong" => broken_list("add_with!(List)", "[1, 2], 4"),
    "quiet" => "2", "quiet_wrong" => broken_stack("drop_quietly(Stack, Bool)", "[5], 2"),
    "inside" => "inside", "finally" => "inside", "kept" => "inside", "repaired" => "2", "after" => "deep", "deep" => "the stack is full"]

"The steps that do not give what a table says, with what they gave. `is_result` says whether a text of the table is a result, and not the reason of a fault."
function find_wrong(is_result, program, caller, steps)
    results = run_calls(program, [caller => name for (name, _) in steps])
    return [name => result.text for ((name, text), result) in zip(steps, results) if text != result.text || is_result(text) != (result.outcome == Giulia.passed)]
end

is_number_text(text) = all(isdigit, text)
names_broken_value(text) = contains(text, "` broke `")

# The steps that do not take much time with a search at each value.
const SMALL_STEPS = filter(((name, _),) -> !startswith(name, r"many|new_values|loop|deep"), STEPS)

@testset "a run at level 2 checks the condition of a struct" begin
    for copy_limit in (100, 0)
        program = compile_program(STRUCT_TEXT; copy_limit)
        for (search, settings) in SEARCHES
            withenv(settings...) do
                @test (search, find_wrong(is_number_text, program, "run_step", search == "the tests" ? STEPS : SMALL_STEPS)) == (search, [])
            end
        end
    end
end

# An exception leaves these steps, and the value stays broken.
const LEFT_BROKEN = Dict("inside" => broken_list("fail_inside!(List)", "[1, 2], 100"), "after" => broken_list("fail_after!(List, Int)", "[1, 2], 100"))

"What `run_caught_twice` gives for a step."
function describe_caught(name, text)
    is_number_text(text) && return text
    name == "queue_throws" && return "bounds"
    name == "deep" && return "stack"
    return names_broken_value(text) || haskey(LEFT_BROKEN, name) ? "maintains" : text
end

"What `run_value` gives for a step: the count and the items of the value in the exception."
function describe_value(name, text)
    value = match(r" = (?:List|Stack)\((\[.*\]|Int64\[\]), (\d+)\)$", text)
    value === nothing && return get(LEFT_BROKEN, name, "no value")
    return string(parse(Int, value[2]) + 1000 * count(isdigit, replace(value[1], "Int64" => "")))
end

# The run names a broken value one time, also when a loop touched it many times: the exception of the check gets to the next `catch`, and no later `catch`
# gets it again.
@testset "a `catch` gets the broken condition of a struct, and it checks the values that the exception left" begin
    program = compile_program(STRUCT_TEXT)
    @test find_wrong(!names_broken_value, program, "run_caught", [name => get(LEFT_BROKEN, name, describe_caught(name, text)) for (name, text) in STEPS]) == []
    @test find_wrong(!names_broken_value, program, "run_caught_twice", [name => describe_caught(name, text) for (name, text) in STEPS]) == []
    @test find_wrong(!names_broken_value, program, "run_value", [name => describe_value(name, text) for (name, text) in STEPS]) == []
    again = [name => describe_caught(name, text) for (name, text) in STEPS]
    results = run_calls(program, ["run_again" => name for (name, _) in STEPS])
    @test [name => result.text for ((name, _), result) in zip(STEPS, results)] == [name => "$text $text 3" for (name, text) in again]
end

@testset "a run below level 2 has no check of the condition of a struct" begin
    # A step whose run at level 2 names no broken value gives the result of stock Julia there. Below level 2 each step does, but the `provides` of one is broken.
    is_broken = Dict(name => names_broken_value(text) || name == "queue_throws" for (name, text) in SMALL_STEPS)
    calls(is_chosen) = ["run_step" => name for (name, _) in SMALL_STEPS if is_chosen(name)]
    @test find_differences(STRUCT_TEXT, calls(name -> !is_broken[name]); is_interpreted = true) == []
    for safety_level in (1, 0)
        @test find_differences(STRUCT_TEXT, calls(!=("checked_both")); is_interpreted = true, safety_level) == []
    end
    # The code of a function, with the slots in place of their numbers.
    function get_code(questions, slot)
        code = Compiler.read_code(questions, get_answer(questions, Compiler.ASK_CODE, slot))
        return replace(code.text, r"\$\d+" => number -> "<$(questions.names.texts[code.slots[parse(Int, number[2:end])+1]])>")
    end
    plain = join(filter(line -> !startswith(line, "maintains("), split(STRUCT_TEXT, '\n')), '\n')
    changing = ["add!(List, Int)", "fail_inside!(List)", "make_stacks(Int)", "run_caught(String)", "give_read(List)"]
    others = ["push_items!(Vector{Int}, Int)", "read_first(Vector{Int})", "describe_exception(Any)", "run_step(String)"]
    for safety_level in 0:2
        checked, unchecked = ask_about(STRUCT_TEXT; safety_level), ask_about(plain; safety_level)
        has_same_code(slot) = get_code(checked, slot) == get_code(unchecked, slot)
        @test all(has_same_code, others) && all(slot -> has_same_code(slot) == (safety_level < 2), changing)
    end
end

# A `requires`, a `provides`, a measure and a condition of a struct that make a struct with a condition of its own.
const MADE_TEXT = """
    struct Box
        size::Int
    end
    maintains(Box, box -> box.size < 5)
    struct Crate
        size::Int
    end
    maintains(Crate, crate -> Box(crate.size).size > 0)
    function make_in_requires(text::String)
        requires(Box(ncodeunits(text)).size > 0)
        return text
    end
    function make_in_provides(text::String)
        provides(result -> Box(ncodeunits(result)).size > 0)
        return text
    end
    function make_in_measure(text::String)
        count = ncodeunits(text)
        while count > 0
            declares(ends, measure = Box(count).size)
            count = count - 1
        end
        return text
    end
    function make_in_maintains(text::String)
        crate = Crate(ncodeunits(text))
        return text
    end
    """

@testset "a condition and a measure check the struct that they make" begin
    names = ["make_in_requires", "make_in_provides", "make_in_measure", "make_in_maintains"]
    for copy_limit in (100, 0)
        program = compile_program(MADE_TEXT; copy_limit)
        @test [result.text for result in run_calls(program, [name => "abcd" for name in names])] == fill("abcd", 4)
        slots = ["make_in_requires(String)", "make_in_provides(String)", "make_in_measure(String)", "maintains(Crate)"]
        @test [result.text for result in run_calls(program, [name => "abcdefg" for name in names])] == ["`$slot` broke `box.size < 5` of `Box`, with box = Box(7)" for slot in slots]
    end
    for safety_level in (1, 0)
        @test [result.text for result in run_calls(compile_program(MADE_TEXT; safety_level), [name => "abcdefg" for name in names])] == fill("abcdefg", 4)
    end
end

@testset "the facts of a method count the checks of the conditions of structs" begin
    questions = ask_about(STRUCT_TEXT)
    find_types(slot) = (summary = Compiler.read_summary(get_answer(questions, Compiler.ASK_SUMMARY, slot)); (summary.thrown, summary.late_thrown))
    broken = ["ConditionError"]
    @test find_types("read_first(Vector{Int})") == (["BoundsError"], [])
    @test find_types("give_read(List)") == (["BoundsError"], [])           # the called method only reads the array
    @test find_types("give_push!(List)") == (broken, broken)
    @test find_types("make_stacks(Int)") == (broken, [])                   # the check of a made value runs at once
    @test find_types("set_first!(Queue, Int)") == (["BoundsError", "ConditionError"], ["BoundsError", "ConditionError"])
    @test find_types("fail_inside!(List)") == (["ConditionError", "ErrorException"], broken)
    # The `finally` lets the exception through.
    @test find_types("fail_finally!(List)") == (["ConditionError", "ErrorException"], broken)
    # A field that the run finds counts for each struct whose condition reads a field with this name.
    @test "ConditionError" in find_types("set_open!(Any, Int)")[2] && "ConditionError" in find_types("set_counted!(Counted, Int)")[2]
    @test !("ConditionError" in find_types("give_read_open(Any)")[1])
    # The constant with a flag for each array that only goes to methods.
    get_flags(slot) = get_answer(questions, Compiler.ASK_CHANGED_READS, slot)
    @test [get_flags(slot) for slot in ("give_read(List)", "give_drop!(List)", "give_drop_open!(Any)", "drop!(List)", "read_first(Vector{Int})")] == ["00", "11", "11", "", ""]
    # A call that selects its method when the program runs can change the array, unless the set of the function says that each method only reads.
    make_selecting_text(line) = """
        mutable struct List
            items::Vector{Int}
            count::Int
        end
        maintains(List, list -> list.count <= length(list.items))
        $line
        function measure(items::Vector{Int}, unit::Int)
            return length(items) * unit
        end
        function measure(items::Vector{Int}, unit::String)
            return length(items) + ncodeunits(unit)
        end
        function measure_list(list::List, unit::Any)
            measure(list.items, unit)
            return nothing
        end
        """
    get_selecting_flags(line) = get_answer(ask_about(make_selecting_text(line)), Compiler.ASK_CHANGED_READS, "measure_list(List, Any)")
    @test (get_selecting_flags(""), get_selecting_flags("keeps(measure, reads_only)")) == ("11", "00")
end

const GIVEN_TEXT = TEXT_FUNCTIONS * """
    mutable struct List
        items::Vector{Int}
        count::Int
    end
    maintains(List, list -> list.count <= length(list.items))
    struct Stack
        items::Vector{Int}
        count::Int
    end
    maintains(Stack, stack -> stack.count == length(stack.items))
    struct Named
        name::String
        items::Vector{Int}
        count::Int
    end
    maintains(Named, named -> named.count == length(named.items))
    # The condition throws an exception when it is broken, and it makes a value only then.
    mutable struct Meter
        count::Int
    end
    maintains(Meter, meter -> check_meter(meter.count))
    function check_meter(count::Int)
        if count >= 5
            error("the meter is high")
        end
        return true
    end
    mutable struct Node
        value::Any
        next::Union{Nothing, Node}
    end
    struct Box
        name::Symbol
        list::List
    end
    mutable struct Table
        lists::Vector{List}
    end
    function Base.setindex!(table::Table, list::List, index::Int)
        push!(table.lists, list)
        return
    end

    function Base.isless(first::List, second::List)
        return first.count < second.count
    end

    # The result shows when one of these runs.
    function read_count(list::List)
        return 1000
    end
    function read_count(stack::Stack)
        return 1000
    end
    function read_count(meter::Meter)
        return 1000
    end
    function read_any(value)::Int
        return 1000
    end
    function get_count(value)::Int
        return value.count
    end
    # A run that gives this method a broken list has another reason than the check of the condition.
    function use_list(list::List)
        if list.count > length(list.items)
            error("a method got a broken list")
        end
        return list.count
    end
    function count_items(items::Vector{Int})
        return length(items)
    end
    function count_boxes(boxes::Vector{Box})
        return length(boxes)
    end
    function count_nodes(node::Node)
        return 1
    end
    function count_lists(lists::Vector{List})
        return length(lists)
    end
    function count_values(values::Vector{Any})
        return length(values)
    end
    function get_first(pair::Tuple{Int, List})
        return pair[1]
    end
    function run_function(f)::Int
        return f()::Int
    end

    # The language computes the `push!`, so no method of the program gets the list.
    function give_operation!(list::List)
        lists = Any[List[]][1]
        list.count = 3
        push!(lists, list)
        push!(list.items, 3)
        return length(lists)::Int
    end

    # The list is good again at the end, so only the check before a call can name it.
    function give_holding!(list::List, name::String)::Int
        list.count = 3
        total = 0
        if name == "itself"
            total = read_count(list)
        elseif name == "open"
            total = read_any(list)
        elseif name == "box"
            total = count_boxes([Box(:a, List([1], 1)), Box(:b, list)])
        elseif name == "node"
            total = count_nodes(Node(1, Node(list, nothing)))
        elseif name == "cycle"
            node = Node(1, nothing)
            node.next = Node(node, node)
            total = count_nodes(node)
            node.value = list
            total = total + count_nodes(node)
        elseif name == "vector"
            total = count_lists([List([1], 1), list])
        elseif name == "values"
            total = count_values(Any[1, "a", (2, list)])
        elseif name == "tuple"
            total = get_first((1, list))
        elseif name == "closure"
            total = run_function(() -> list.count)
        elseif name == "value"
            f = Any[get_count][1]
            total = f(list)::Int
        elseif name == "index"
            table = Table(List[])
            table[1] = list
        elseif name == "open_index"
            table = Any[Table(List[])][1]
            table[1] = list
        elseif name == "less"
            values = Any[list, List([1], 1)]
            if values[1] < values[2]
                total = 1000
            end
        elseif name == "again"
            total = give_holding!(list, "nothing")
        end
        list.count = 1
        return total + list.count
    end
    # No argument is or holds the broken value.
    function give_others!(list::List, is_given::Bool)
        list.count = 3
        total = count_items(list.items) + get_count(List([1], 1)) + count_boxes([Box(:a, List([1, 2], 2))])
        total = total + count_nodes(Node(1, Node(List([1, 2], 2), nothing))) + count_values(Any[1, "a", (2, 3)]) + run_function(() -> 5)
        if is_given
            total = total + use_list(list)
        end
        list.count = 2
        return total + use_list(list)
    end
    function give_stack(stack::Stack, is_other::Bool)
        pop!(stack.items)
        if is_other
            return get_count(Stack(stack.items, 1)) + get_count(Stack([7], 1))
        end
        total = count_values(Any[1, stack])
        push!(stack.items, 2)
        return total
    end
    # The other value has the same parts, and its text is another object with the same characters, so it is the same value.
    function give_named(named::Named, other::Named)
        pop!(named.items)
        total = get_count(other)
        push!(named.items, 2)
        return total
    end
    # The variable has the array, and the array changes after a call that got the value.
    function give_after!(list::List, is_dropped::Bool)
        items = list.items
        total = use_list(list)
        if is_dropped
            pop!(items)
        end
        return total + use_list(list)
    end
    # The array of the first pass changes in the second one.
    function give_earlier!(lists::Vector{List}, is_dropped::Bool)
        total = 0
        old = Int[]
        for list in lists
            items = list.items
            total = total + use_list(list)
            if is_dropped && length(old) > 0
                pop!(old)
            end
            total = total + use_list(lists[1])
            old = items
        end
        return total
    end
    function give_between!(list::List)
        push!(list.items, use_list(list))
        list.count = 3
        total = use_list(list)
        pop!(list.items)
        return total + use_list(list)
    end
    function give_caught!(list::List, count::Int)
        name = ""
        list.count = 3
        try
            read_any(list)
        catch exception
            name = describe(exception)
        end
        list.count = count
        return combine_texts([name, " ", make_number_text(use_list(list))])
    end
    # The run names the value one time, also when this method broke it: no later call and no end of a method says it again.
    function give_caught_only!(list::List)
        list.count = 3
        try
            read_any(list)
        catch
        end
        return combine_texts(["maintains ", make_number_text(read_count(list))])
    end
    # Another method breaks the value that this one touched before, by a field and by an array.
    function catch_left!(list::List, name::String)
        items = list.items
        push!(items, 7)
        list.count = 0
        try
            leave_broken!(list)
        catch
        end
        if name == "caught_dropped"
            pop!(list.items)
        elseif name == "caught_set"
            list.count = 6
        elseif name == "caught_repaired"
            list.count = 1
            pop!(items)
            pop!(items)
            pop!(items)
        end
        return length(items)
    end
    # The `catch` stands in a method that this one calls.
    function call_catch!(list::List, name::String)
        push!(list.items, 8)
        list.count = 0
        count = catch_left!(list, name)
        return combine_texts(["maintains ", make_number_text(count), " ", make_number_text(read_count(list))])
    end
    # A value of a struct that can not change is the same one when it has the same parts.
    function catch_stack!(items::Vector{Int}, is_changed::Bool)
        stack = Stack(items, 2)
        push!(stack.items, 1)
        pop!(stack.items)
        try
            drop_item(Stack(items, 2))
        catch
        end
        if is_changed
            push!(stack.items, 1)
            push!(stack.items, 1)
        end
        return combine_texts(["maintains ", make_number_text(length(items))])
    end
    function drop_item(stack::Stack)
        pop!(stack.items)
        return
    end
    # The `finally` changes the value again, so the `catch` checks it for the method with the `finally`.
    function catch_finally!(list::List)
        try
            break_finally!(list)
        catch
        end
        return "maintains"
    end
    function break_finally!(list::List)
        list.count = 1
        try
            leave_broken!(list)
        finally
            list.count = 9
        end
        return
    end
    # Each pass leaves entries that need no check, and the run takes them out of a long list.
    function catch_many!(list::List, count::Int, is_given::Bool)
        found = 0
        for index in 1:count
            list.count = 1
            try
                if is_given
                    list.count = 5
                    read_any(list)
                else
                    leave_broken!(list)
                end
            catch
                found = found + 1
            end
        end
        return found
    end
    function describe(exception::ConditionError)
        return "maintains"
    end
    function describe(exception)
        return "other"
    end

    function give_meter!(meter::Meter, others::Vector{Any}, count::Int, is_given::Bool)
        declares(makes_nothing)
        meter.count = count
        total = count_values(others)
        if is_given
            total = get_meter(meter)
        end
        meter.count = 1
        return total
    end
    function get_meter(meter::Meter)
        return meter.count
    end
    # Each pass touches another value and gives it to a method.
    function give_many!(count::Int, last::Int)
        total = 0
        for index in 1:count
            list = List([index], 0)
            list.count = 1
            items = list.items
            total = total + use_list(list)
            if index == last
                pop!(items)
            end
            total = total + use_list(list)
        end
        return total
    end
    # The values of the first passes stay in the list of the run, and the equal ones go out of it.
    function give_same!(lists::Vector{List}, count::Int, last::Int)
        total = 0
        for index in 1:count
            list = lists[(index & 63) + 1]
            list.count = 1
            total = total + use_list(list)
            if index == last
                list.count = 2
                total = total + use_list(list)
            end
        end
        return total
    end

    # Each call leaves a value with a broken condition, also the one at whose touch the run takes equal entries out of a long list.
    function leave_broken!(list::List)
        list.count = 5
        return
    end
    function count_broken!(lists::Vector{List}, other::List, count::Int)
        found = 0
        for index in 1:count
            lists[(index & 63) + 1].count = 1
            try
                leave_broken!(other)
            catch
                found = found + 1
            end
            other.count = 1
        end
        return found
    end
    # The list of the run has room for 18,724 entries of 56 bytes. In one of the calls, the last assignment to `others` is the first one without room, and
    # the run takes the equal entries out. The value of `lists` waits for its check then, so its newest entry must stay.
    function give_rotating!(lists::Vector{List}, others::Vector{List}, count::Int, is_other_first::Bool)
        total = 0
        if is_other_first
            others[100].count = 1
        end
        for index in 1:count
            place = (index & 63) + 1
            if index == count
                lists[place].count = 5
            else
                lists[place].count = 1
            end
            others[place].count = 1
            total = total + use_list(lists[place])
        end
        return total
    end
    # The count goes down, because a check that fills the list makes it longer for the calls after it.
    function count_rotating!(first::Int, last::Int)
        found = 0
        count = last
        while count >= first
            for is_other_first in (true, false)
                try
                    give_rotating!(make_lists(), make_lists(), count, is_other_first)
                catch exception
                    if exception isa ConditionError
                        found = found + 1
                    end
                end
            end
            count = count - 1
        end
        return found
    end
    # The `finally` gives a list to a method while the values of the calls that the exception left wait for their checks. The `catch` then takes them out,
    # so the next value has fewer entries before it than the check in the `finally` read.
    function give_after_finally!(list::List, other::List)
        name = ""
        try
            try
                fail_changed!([List([1], 1), List([1], 1), List([1], 1)])
            finally
                use_list(other)
            end
        catch exception
            name = describe(exception)
        end
        list.count = 3
        use_list(list)
        return name
    end
    function fail_changed!(lists::Vector{List})
        for list in lists
            list.count = 0
        end
        error("changed")
    end
    function make_lists()
        lists = List[]
        for index in 1:100
            push!(lists, List([1], 1))
        end
        return lists
    end
    function run_given(name::String)
        list = List([1, 2], 2)
        if name == "others"
            return make_number_text(give_others!(list, false))
        elseif name == "others_wrong"
            return make_number_text(give_others!(list, true))
        elseif name == "operation"
            return make_number_text(give_operation!(list))
        elseif name == "stack"
            return make_number_text(give_stack(Stack([1, 2], 2), false))
        elseif name == "stack_other"
            stack = Stack([1, 2], 2)
            try
                return make_number_text(give_stack(stack, true))
            catch exception
                return combine_texts([describe(exception), " ", make_number_text(length(stack.items))])
            end
        elseif name == "named"
            items = [1, 2]
            return make_number_text(give_named(Named("ab", items, 2), Named(combine_texts(["a", "b"]), items, 2)))
        elseif name == "after"
            return make_number_text(give_after!(list, false))
        elseif name == "after_dropped"
            return make_number_text(give_after!(list, true))
        elseif name == "earlier"
            return make_number_text(give_earlier!([list, List([1], 1), List([1], 1)], false))
        elseif name == "earlier_dropped"
            return make_number_text(give_earlier!([list, List([1], 1), List([1], 1)], true))
        elseif name == "between"
            return make_number_text(give_between!(list))
        elseif name == "caught"
            return give_caught!(list, 2)
        elseif name == "caught_wrong"
            return give_caught!(list, 4)
        elseif name == "caught_only"
            return give_caught_only!(list)
        elseif name == "caught_left" || name == "caught_dropped" || name == "caught_set" || name == "caught_repaired"
            return call_catch!(list, name)
        elseif name == "caught_stack"
            return catch_stack!([1, 2], false)
        elseif name == "caught_stack_changed"
            return catch_stack!([1, 2], true)
        elseif name == "caught_finally"
            return catch_finally!(list)
        elseif name == "many_caught"
            return make_number_text(catch_many!(list, 60000, false))
        elseif name == "many_caught_given"
            return make_number_text(catch_many!(list, 60000, true))
        elseif name == "meter"
            return make_number_text(give_meter!(Meter(1), Any[1, 2], 9, false))
        elseif name == "meter_given"
            return make_number_text(give_meter!(Meter(1), Any[1, 2], 9, true))
        elseif name == "meter_good"
            return make_number_text(give_meter!(Meter(1), Any[1, 2], 4, true))
        elseif name == "many"
            return make_number_text(give_many!(30000, 0))
        elseif name == "many_wrong"
            return make_number_text(give_many!(30000, 29999))
        elseif name == "same"
            return make_number_text(give_same!(make_lists(), 60000, 0))
        elseif name == "same_wrong"
            return make_number_text(give_same!(make_lists(), 60000, 59999))
        elseif name == "rotating"
            return make_number_text(count_rotating!(9300, 9420))
        elseif name == "after_finally"
            return give_after_finally!(list, List([1], 1))
        elseif name == "many_broken"
            return make_number_text(count_broken!(make_lists(), list, 60000))
        end
        return make_number_text(give_holding!(list, name))
    end
    """

# What gives a value with a broken condition, or a value that holds it, to a method.
const HOLDING_STEPS = ["itself", "open", "box", "node", "cycle", "vector", "values", "tuple", "closure", "value", "index", "open_index", "less", "again"]

const GIVEN_STEPS = [
    (name => broken_list("give_holding!(List, String)", "[1, 2], 3") for name in HOLDING_STEPS)..., "nothing" => "1", "operation" => "1",
    "others" => "15", "others_wrong" => broken_list("give_others!(List, Bool)", "[1, 2], 3"),
    "stack" => broken_stack("give_stack(Stack, Bool)", "[1], 2"), "stack_other" => "maintains 1",
    "named" => broken_named("give_named(Named, Named)", "\"ab\", [1], 2"),
    "after" => "4", "after_dropped" => broken_list("give_after!(List, Bool)", "[1], 2"),
    "earlier" => "10", "earlier_dropped" => broken_list("give_earlier!(Vector{List}, Bool)", "[1], 2"),
    "between" => broken_list("give_between!(List)", "[1, 2], 3"),
    "caught" => "maintains 2", "caught_wrong" => broken_list("give_caught!(List, Int)", "[1, 2], 4"),
    "caught_only" => "maintains 1000",
    "caught_left" => "maintains 4 1000", "caught_dropped" => broken_list("catch_left!(List, String)", "[1, 2, 8], 5"),
    "caught_set" => broken_list("catch_left!(List, String)", "[1, 2, 8, 7], 6"), "caught_repaired" => "maintains 1 1000",
    "caught_stack" => "maintains 1", "caught_stack_changed" => broken_stack("catch_stack!(Vector{Int}, Bool)", "[1, 1, 1], 2"),
    "caught_finally" => broken_list("break_finally!(List)", "[1, 2], 9"), "many_caught" => "60000", "many_caught_given" => "60000",
    "meter" => "2", "meter_given" => "the meter is high", "meter_good" => "4",
    "many" => "60000", "many_wrong" => broken_list("give_many!(Int, Int)", "Int64[], 1"),
    "same" => "60000", "same_wrong" => broken_list("give_same!(Vector{List}, Int, Int)", "[1], 2"),
    "many_broken" => "60000", "rotating" => "242", "after_finally" => broken_list("give_after_finally!(List, List)", "[1, 2], 3")]

@testset "a run at level 2 stops when a method gives a value with a broken condition to another method" begin
    for copy_limit in (100, 0)
        program = compile_program(GIVEN_TEXT; copy_limit)
        for (search, settings) in SEARCHES
            steps = search == "the tests" ? GIVEN_STEPS : filter(((name, _),) -> !startswith(name, r"many|same|rotating"), GIVEN_STEPS)
            is_result(text) = is_number_text(text) || startswith(text, "maintains ")
            withenv(settings...) do
                @test (search, find_wrong(is_result, program, "run_given", steps)) == (search, [])
            end
        end
    end
end

# Each task has its own touched values, and the numbers of the values are common to the run.
const WAITING_TEXT = TEXT_FUNCTIONS * """
    mutable struct List
        items::Vector{Int}
        count::Int
    end
    maintains(List, list -> list.count <= length(list.items))
    struct Stack
        items::Vector{Int}
        count::Int
    end
    maintains(Stack, stack -> stack.count == length(stack.items))

    function add!(list::List, item::Int)
        list.count = list.count + 1
        push!(list.items, item)
        return list.count
    end
    function read_count(list::List)
        return list.count
    end
    # The condition is false while the method waits.
    function add_slowly!(list::List, item::Int, is_whole::Bool)
        list.count = list.count + 1
        yield()
        if is_whole
            push!(list.items, item)
        end
        return list.count
    end
    function add_series!(list::List, count::Int, last::Int)
        for item in 1:count
            add_slowly!(list, item, item != last)
            add!(list, item)
        end
        return list.count
    end
    # The list of the touched values has the only copy of the struct, and a search can move the array.
    function drop_stack(count::Int, is_whole::Bool)
        items = Stack([1, 2], count).items
        yield()
        pop!(items)
        if is_whole
            push!(items, count)
        end
        yield()
        return length(items)
    end
    function fail_slowly!(list::List, is_repaired::Bool)
        try
            list.count = 100
            yield()
            error("inside")
        finally
            if is_repaired
                list.count = 1
            end
        end
    end
    function give_slowly!(list::List)
        list.count = list.count + 1
        yield()
        count = read_count(list)
        push!(list.items, count)
        return count
    end
    # The check of the inner `catch` throws the exception that the outer one takes.
    function catch_slowly!(list::List)
        try
            try
                fail_slowly!(list, false)
            catch
                return 0
            end
        catch exception
            yield()
            if exception isa ConditionError
                list.count = 1
                return 10
            end
        end
        return list.count
    end
    # The task gets the list while the condition is false, and it runs when the condition is true again.
    function start_early!(list::List)
        list.count = list.count + 1
        task = @async read_count(list)
        push!(list.items, 3)
        return fetch(task)::Int
    end
    function wait_forever!(list::List, condition::Base.Condition)
        list.count = 100
        wait(condition)
        return list.count
    end
    function touch_many!(lists::Vector{List}, last::Int)
        for index in 1:length(lists)
            list = lists[index]
            list.count = 2
            if rem(index, 1000) == 0
                yield()
            end
            if index != last
                push!(list.items, index)
            end
        end
        return length(lists)
    end
    # Only the list of the touched values holds the lists of the steps before. They fill many pages, and a search gives a page back as a whole.
    function forget_lists(count::Int, last::Int)
        for index in 1:count
            list = List([index], 1)
            list.count = 2
            yield()
            if index != last
                push!(list.items, index)
            end
        end
        return count
    end
    function make_lists(count::Int)
        lists = List[]
        for index in 1:count
            push!(lists, List([index], 1))
        end
        return lists
    end
    # It makes its values while the other task has almost all of its touched values, so no page holds values of both.
    function make_later(count::Int)
        for index in 1:count
            yield()
        end
        return length(make_lists(20000))
    end
    function make_list()
        return List([1, 2], 2)
    end

    function run_step(name::String)
        list = make_list()
        other = make_list()
        last = 1
        if name == "two" || name == "many" || name == "forget" || name == "forget_first"
            last = 0
        end
        if name == "two" || name == "two_wrong"
            first = @async add_series!(list, 40, 0)
            second = @async add_series!(other, 40, last)
            return make_number_text(fetch(first)::Int + fetch(second)::Int)
        elseif name == "shared"
            first = @async add_slowly!(list, 3, true)
            second = @async add_slowly!(list, 4, true)
            return make_number_text(fetch(first)::Int + fetch(second)::Int)
        elseif name == "stack" || name == "stack_wrong"
            first = @async drop_stack(2, true)
            second = @async drop_stack(2, name == "stack")
            return make_number_text(drop_stack(2, true) + fetch(first)::Int + fetch(second)::Int)
        elseif name == "forget" || name == "forget_wrong"
            first = @async forget_lists(3000, 1000 * last)
            second = @async forget_lists(3000, 0)
            return make_number_text(fetch(first)::Int + fetch(second)::Int)
        elseif name == "forget_first" || name == "forget_first_wrong"
            first = @async make_later(2900)
            return make_number_text(forget_lists(3000, 1000 * last) + fetch(first)::Int)
        elseif name == "failed" || name == "failed_repaired"
            first = @async add_series!(other, 5, 0)
            second = @async fail_slowly!(list, name == "failed_repaired")
            wait(first)
            return make_number_text(fetch(second)::Int)
        elseif name == "given"
            first = @async add_series!(other, 5, 0)
            second = @async give_slowly!(list)
            return make_number_text(fetch(first)::Int + fetch(second)::Int)
        elseif name == "caught"
            first = @async add_series!(other, 5, 0)
            second = @async catch_slowly!(list)
            return make_number_text(fetch(first)::Int + fetch(second)::Int + list.count)
        elseif name == "early"
            return make_number_text(start_early!(list))
        elseif name == "forever"
            condition = Base.Condition()
            task = @async wait_forever!(list, condition)
            yield()
            return make_number_text(add_series!(other, 5, 0))
        end
        first = @async touch_many!(make_lists(25000), 0)
        second = @async touch_many!(make_lists(25000), 12345 * last)
        return make_number_text(fetch(first)::Int + fetch(second)::Int)
    end
    """

# The run makes the text of a fault at its end, so the list of `shared` has the item of the second task there.
const WAITING_STEPS = [
    "two" => "164", "two_wrong" => broken_list("add_slowly!(List, Int, Bool)", "[1, 2], 3"), "shared" => broken_list("add_slowly!(List, Int, Bool)", "[1, 2, 3, 4], 4"),
    "stack" => "6", "stack_wrong" => broken_stack("drop_stack(Int, Bool)", "[1], 2"),
    "forget" => "6000", "forget_wrong" => broken_list("forget_lists(Int, Int)", "[1000], 2"),
    "forget_first" => "23000", "forget_first_wrong" => broken_list("forget_lists(Int, Int)", "[1000], 2"),
    "failed" => broken_list("fail_slowly!(List, Bool)", "[1, 2], 100"), "failed_repaired" => "inside",
    "given" => broken_list("give_slowly!(List)", "[1, 2], 3"), "caught" => "23", "early" => "3", "forever" => "12",
    "many" => "50000", "many_wrong" => broken_list("touch_many!(Vector{List}, Int)", "[12345], 2")]

@testset "each task has its own values that wait for the check of a condition" begin
    for copy_limit in (100, 0)
        program = compile_program(WAITING_TEXT; copy_limit)
        for (search, settings) in SEARCHES
            steps = search == "the tests" ? WAITING_STEPS : filter(((name, _),) -> !startswith(name, "many"), WAITING_STEPS)
            withenv(settings...) do
                @test (search, find_wrong(is_number_text, program, "run_step", steps)) == (search, [])
            end
        end
    end
    calls = ["run_step" => name for (name, _) in WAITING_STEPS]
    @test find_differences(WAITING_TEXT, calls; is_interpreted = true, safety_level = 1) == []
end

"""
`STRUCT_TEXT` with a type parameter in three of its structs. Each use of one of them has the type in braces, as `List{Int}`, and `get_condition_type` says what the
`maintains` of a struct names.
"""
function make_typed_text(get_condition_type)
    lines = split(STRUCT_TEXT, '\n')
    for name in ("List", "Stack", "Queue"), index in eachindex(lines)
        line = lines[index]
        if endswith(line, "struct $name")
            lines[index], lines[index+1] = "$line{T}", replace(lines[index+1], "Vector{Int}" => "Vector{T}")
        elseif startswith(strip(line), "maintains($name,")
            lines[index] = replace(line, "maintains($name," => "maintains($(get_condition_type(name)),")
        elseif !startswith(strip(line), '#')
            lines[index] = replace(line, Regex("\\b$name\\b(?!\\{)") => "$name{Int}")
        end
    end
    return join(lines, '\n')
end

@testset "the condition of a struct with type parameters gives what that of a struct without them gives" begin
    program = compile_program(make_typed_text(name -> "$name{Int}"))
    results = run_calls(program, ["run_step" => name for (name, _) in SMALL_STEPS])
    # The reasons name the types with their braces.
    remove_braces(text) = replace(text, r"\b(List|Stack|Queue)\{Int(64)?\}" => s"\1")
    @test [name => result.text for ((name, text), result) in zip(SMALL_STEPS, results) if remove_braces(result.text) != text] == []
end

# A use of an open value checks the condition of each struct that has one and the field. `Pile{Int}` has a condition, and the other types of `Pile` have none.
const TYPED_TEXT = TEXT_FUNCTIONS * """
    mutable struct List
        items::Vector{Int}
        count::Int
    end
    mutable struct Pile{T}
        items::Vector{T}
        count::Int
    end
    maintains(List, list -> list.count <= length(list.items))
    maintains(Pile{Int}, pile -> pile.count < 9)
    function change!(object, count::Int)
        object.count = count
        return count
    end
    function change_pile!(pile::Pile{T}, count::Int) where {T}
        pile.count = count
        return pile.count
    end
    function run_step(name::String)::String
        if name == "list"
            return make_number_text(change!(List([1, 2], 0), 2))
        elseif name == "list_wrong"
            return make_number_text(change!(List([1, 2], 0), 3))
        elseif name == "pile"
            return make_number_text(change!(Pile([1, 2], 0), 3))
        elseif name == "pile_wrong"
            return make_number_text(change!(Pile([1, 2], 0), 9))
        elseif name == "pile_changed"
            return make_number_text(change_pile!(Pile([1, 2], 0), 9))
        elseif name == "pile_made"
            return make_number_text(Pile([1, 2], 9).count)
        elseif name == "pile_any"
            return make_number_text(change!(Pile(["a"], 0), 9))
        end
        return make_number_text(change_pile!(Pile(["a"], 9), 10))
    end
    """
broken_pile(method) = "`$method` broke `pile.count < 9` of `Pile{Int}`, with pile = Pile{Int64}([1, 2], 9)"
const TYPED_STEPS = [
    "list" => "2", "list_wrong" => "`change!(Any, Int)` broke `list.count <= length(list.items)` of `List`, with list = List([1, 2], 3)", "pile" => "3",
    "pile_wrong" => broken_pile("change!(Any, Int)"), "pile_changed" => broken_pile("change_pile!(Pile{T}, Int) with T = Int"), "pile_made" => broken_pile("run_step(String)"), "pile_any" => "9", "pile_texts" => "10"]

@testset "a condition beside a struct with type parameters" begin
    for copy_limit in (100, 0)
        program = compile_program(TYPED_TEXT; copy_limit)
        @test find_wrong(is_number_text, program, "run_step", TYPED_STEPS) == []
    end
    @test find_differences(TYPED_TEXT, ["run_step" => name for (name, _) in TYPED_STEPS]; is_interpreted = true, safety_level = 1) == []
end

# A method that changes a value with a condition and calls a closure of its own. While the body of the method is checked, only the checker knows the variables of the
# closure, and the check before the call needs them: a call gets the value when the closure holds it.
const OWN_CLOSURE_HEAD = TEXT_FUNCTIONS * """
    mutable struct List
        items::Vector{Int}
        count::Int
    end
    maintains(List, list -> list.count <= length(list.items))
    struct Holder{T}
        value::T
    end
    @noinline function run_open(action)
        return action()
    end
    @noinline function run_first(actions::Vector{F})::Int where {F}
        return actions[1]()
    end
    @noinline function run_held(holder::Holder{F})::Int where {F}
        return holder.value()
    end
    @noinline function run_pair(pair::Tuple{F,Int})::Int where {F}
        return pair[1]()
    end
    @noinline function take_two(list::List, action)
        return list.count
    end
    @noinline function change_count!(list::List, action::F)::Int where {F}
        list.count = action()
        return list.count
    end
    mutable struct Free
        size::Int
    end
    """

"The bodies of methods with a closure of their own: a name, the statements, and the text of the run that ends at a broken condition, or an empty text."
const OWN_CLOSURE_STEPS = [
    ("call_before", "next = () -> count + 1\nresult = next()\nlist.count = 1", ""),
    ("call_after", "next = () -> count + 1\nlist.count = 1\nresult = next()", ""),
    ("array", "next = () -> count + 1\npush!(list.items, next())\nresult = next()", ""),
    ("holds", "read = () -> list.count\nlist.count = 1\nresult = read()", ""),
    ("argument", "read = (other::List) -> other.count\nlist.count = 1\nresult = read(list)", ""),
    ("shared", "total = 0\nadd = () -> begin\n    total = total + 1\n    return total\nend\nlist.count = 1\nadd()\nresult = add()", ""),
    ("changes", "drop = () -> begin\n    list.count = 0\n    return pop!(list.items)\nend\nlist.count = 1\nresult = drop()", ""),
    ("two", "next = () -> count + 1\nafter = () -> next() + 1\nlist.count = 1\nresult = after()", ""),
    ("local", "function count_down(size::Int)::Int\n    if size == 0\n        return 0\n    end\n    return count_down(size - 1) + 1\nend\nlist.count = 1\nresult = count_down(3)", ""),
    ("try", "next = () -> count + 1\ntry\n    list.count = 1\n    result = next()\n    error(\"a\")\ncatch\n    result = result + next()\nend", ""),
    ("loop", "for index in 0:2\n    add = () -> index + count\n    list.count = index\n    result = result + add()\nend", ""),
    ("struct", "holder = Holder(() -> list.count)\nlist.count = 1\nresult = holder.value() + run_held(holder)", ""),
    ("tuple", "pair = (() -> count, 2)\nlist.count = 1\nresult = pair[1]() + run_pair(pair)", ""),
    ("vector", "actions = [() -> list.count]\nlist.count = 1\nresult = actions[1]() + run_first(actions)", ""),
    ("open", "next = () -> count + 1\nlist.count = 1\nresult = run_open(next)::Int", ""),
    ("beside", "next = () -> count + 1\nlist.count = 1\nresult = take_two(list, next) + next()", ""),
    ("both_change", "next = () -> count + 1\nlist.count = 1\nresult = change_count!(list, next)", ""),
    ("given", "next = () -> count + 1\nlist.count = 1\nresult = run_open(Holder(next).value)::Int", ""),
    ("any", "actions = Any[() -> count + 1]\nlist.count = 1\nresult = actions[1]()::Int", ""),
    ("named", "pair = (next = () -> list.count, size = 2)\nlist.count = 1\nresult = pair.next()", ""),
    ("task", "next = () -> count + 1\nlist.count = 1\ntask = @async next()\nresult = fetch(task)::Int", ""),
    ("compared", "next = () -> count + 1\nlist.count = 1\nif next === next\n    result = next()\nend", ""),
    ("free", "next = () -> count + 1\nfree = Free(1)\nfree.size = next()\nresult = free.size", ""),
    # The condition is false at the call, and the closure does not hold the list, so the call can stand there.
    ("other", "next = () -> count + 1\nlist.count = 9\nresult = next()\nlist.count = 1", ""),
    ("other_struct", "holder = Holder(() -> count)\nlist.count = 9\nresult = run_held(holder)\nlist.count = 1", ""),
    ("broken", "read = () -> list.count\nlist.count = 9\nresult = read()\nlist.count = 1", "holds"),
    ("broken_shared", "other = list\nread = () -> other.count\nother = list\nlist.count = 9\nresult = read()\nlist.count = 1", "holds"),
    ("broken_struct", "holder = Holder(() -> list.count)\nlist.count = 9\nresult = run_held(holder)\nlist.count = 1", "holds"),
    ("broken_tuple", "pair = (() -> list.count, 2)\nlist.count = 9\nresult = run_pair(pair)\nlist.count = 1", "holds"),
    ("broken_vector", "actions = [() -> list.count]\nlist.count = 9\nresult = run_first(actions)\nlist.count = 1", "holds"),
    ("broken_end", "next = () -> count + 1\nlist.count = 9\nresult = next()", "holds")]

@testset "a method that changes a value with a condition calls a closure of its own" begin
    program_text = OWN_CLOSURE_HEAD * join(("""
        function use_$name(list::List, count::Int)
            result = 0
            $statements
            return result
        end
        function run_$name(text::String)
            list = List([4, 5, 6], 2)
            result = use_$name(list, ncodeunits(text))
            return string(result, " ", list.count, " ", length(list.items))
        end
        """ for (name, statements, _) in OWN_CLOSURE_STEPS))
    program = compile_program(program_text)
    good = ["run_$name" => text for (name, _, broken) in OWN_CLOSURE_STEPS if broken == "" for text in ("", "ab")]
    @test find_differences(program, program_text, good) == []
    withenv(() -> (@test find_differences(program, program_text, good) == []), "GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")
    for (name, _, broken) in OWN_CLOSURE_STEPS
        broken == "" && continue
        @test only(run_calls(program, ["run_$name" => ""])).text ==
              "`use_$name(List, Int)` broke `list.count <= length(list.items)` of `List`, with list = List([4, 5, 6], 9)"
    end
end

# A small round. The comparison `structs` of `run-comparisons.jl` does the large rounds, with new seeds.
@testset "random programs name the broken value that a model names" begin
    counts = compare_struct_programs(MersenneTwister(8), 10)
    @test (counts.different, counts.named > 0, counts.caught > 0) == (0, true, true)
end
