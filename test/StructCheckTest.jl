# Runs programs whose structs have conditions, at the safety level 2 and at the lower levels.

load_helpers("LanguageRun", "LanguageText")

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
    # The `return` drops the exception, so this `finally` checks the values as a `catch` does.
    function fail_dropped!(list::List)
        try
            fail_inside!(list)
        finally
            return list.count
        end
    end
    function fail_in_loop!(list::List)
        for index in 1:3
            try
                fail_inside!(list)
            finally
                break
            end
        end
        return list.count
    end
    # The jumps stay in the loop of the `finally`, so the exception goes on.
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
        elseif name == "dropped"
            return fail_dropped!(list)
        elseif name == "in_loop"
            return fail_in_loop!(list)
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

# Each step, with its result, or with the reason and the type of the exception.
const STEPS = [
    "add" => "3", "drop" => broken_list("drop!(List)", "[1], 2"), "add_wrong" => broken_list("add_wrong!(List, Int)", "[1, 2], 3"),
    "give_push" => "2", "give_drop" => broken_list("give_drop!(List)", "[1], 2"), "give_read" => "1", "stack" => broken_stack("drop_stack(Stack)", "[1], 2"),
    "make" => broken_list("do_step(String)", "[1], 2"), "make_stack" => broken_stack("do_step(String)", "[1], 2"),
    "pair" => broken_list("drop_pair!(List)", "[1], 2"), "each" => "2", "later" => broken_list("Closure {1, drop_later!(List)}()", "[1], 2"),
    "chosen" => "3", "chosen_wrong" => broken_list("drop_chosen!(List, List, Bool)", "[1], 2"),
    "inner" => broken_list("set_inner!(Holder)", "[1, 2], 8"), "inner_nothing" => "0", "element" => broken_list("set_element!(Holder)", "[1, 2], 9"),
    "loop" => "1002", "many" => "100", "many_wrong" => broken_list("step_many!(Vector{List}, Int, Int)", "[1], 2"),
    "new_values" => "1", "new_values_wrong" => broken_list("make_many(Int, Int)", "[1, 2], 3"),
    "many_stacks" => "100", "many_stacks_wrong" => broken_stack("drop_many!(Vector{Stack}, Int, Bool)", "Int64[], 1"),
    "queue" => "1", "queue_wrong" => broken("set_first!(Queue, Int)", "queue.items[queue.first] >= 0", "Queue", "Queue([1, -1], 2)"),
    "queue_throws" => "the index 3 is outside, the number of elements is 2",
    "group" => "2", "group_wrong" => broken("set_size!(Group, Int)", "count_up(group.size) < 4", "Group", "Group(3)"),
    "make_group" => broken("do_step(String)", "count_up(group.size) < 4", "Group", "Group(3)"),
    "checked" => "2", "checked_both" => broken_list("add_checked!(List, Int)", "[1, 2], 3"),
    "with" => "2", "with_wrong" => broken_list("add_with!(List; item::Int)", "[1, 2], 4"),
    "quiet" => "2", "quiet_wrong" => broken_stack("drop_quietly(Stack, Bool)", "[5], 2"),
    "inside" => "inside", "finally" => "inside",
    "dropped" => broken_list("fail_inside!(List)", "[1, 2], 100"), "in_loop" => broken_list("fail_inside!(List)", "[1, 2], 100"), "kept" => "inside",
    "repaired" => "2", "after" => "deep", "deep" => "the stack is full"]

"The steps that do not give what a table says, with what they gave. A result is a number, and each other text is a reason."
function find_wrong(program, caller, steps)
    results = run_calls(program, [caller => name for (name, _) in steps])
    return [name => result.text for ((name, text), result) in zip(steps, results) if text != result.text || all(isdigit, text) != (result.outcome == Giulia.passed)]
end

@testset "a run at level 2 checks the condition of a struct" begin
    small = filter(((name, _),) -> !startswith(name, r"many|new_values|loop|deep"), STEPS)
    for copy_limit in (100, 0)
        program = compile_program(STRUCT_TEXT; copy_limit)
        for (search, settings) in SEARCHES
            withenv(settings...) do
                @test (search, find_wrong(program, "run_step", search == "the tests" ? STEPS : small)) == (search, [])
            end
        end
    end
end

# An exception leaves these steps, and the value stays broken.
const LEFT_BROKEN = Dict("inside" => broken_list("fail_inside!(List)", "[1, 2], 100"), "after" => broken_list("fail_after!(List, Int)", "[1, 2], 100"))

"What `run_caught_twice` gives for a step."
function describe_caught(name, text)
    all(isdigit, text) && return text
    name == "queue_throws" && return "bounds"
    name == "deep" && return "stack"
    return contains(text, "` broke `") || haskey(LEFT_BROKEN, name) ? "maintains" : text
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
    @test find_wrong(program, "run_caught", [name => get(LEFT_BROKEN, name, describe_caught(name, text)) for (name, text) in STEPS]) == []
    @test find_wrong(program, "run_caught_twice", [name => describe_caught(name, text) for (name, text) in STEPS]) == []
    @test find_wrong(program, "run_value", [name => describe_value(name, text) for (name, text) in STEPS]) == []
    again = [name => describe_caught(name, text) for (name, text) in STEPS]
    results = run_calls(program, ["run_again" => name for (name, _) in STEPS])
    @test [name => result.text for ((name, _), result) in zip(STEPS, results)] == [name => "$text $text 3" for (name, text) in again]
end

@testset "a run below level 2 has no check of the condition of a struct" begin
    # The steps whose run at level 2 checks no broken value give the same in stock Julia, and below level 2 each step does.
    kept = [name for (name, text) in STEPS if !contains(text, "` broke `") && name != "queue_throws"]
    @test find_differences(STRUCT_TEXT, ["run_step" => name for name in kept]) == []
    plain = join(filter(line -> !startswith(line, "maintains("), split(STRUCT_TEXT, '\n')), '\n')
    slots = list_all_methods(ask_about(plain))
    get_codes(text, safety_level) = (questions = ask_about(text; safety_level); [get_answer(questions, Compiler.ASK_CODE, slot) for slot in slots])
    for safety_level in (1, 0)
        # The `provides` of this step is broken at level 1.
        @test find_differences(STRUCT_TEXT, ["run_step" => name for (name, _) in STEPS if name != "checked_both"]; safety_level) == []
        @test get_codes(STRUCT_TEXT, safety_level) == get_codes(plain, safety_level)
    end
    # At level 2, only a method that can break a condition, or that has a `catch`, has other code.
    changed = [slot for (slot, code, other) in zip(slots, get_codes(STRUCT_TEXT, 2), get_codes(plain, 2)) if code != other]
    @test issubset(["add!(List, Int)", "drop!(List)", "fail_inside!(List)", "do_step(String)", "run_caught(String)"], changed)
    @test isdisjoint(["push_items!(Vector{Int}, Int)", "drop_items!(Vector{Int})", "read_first(Vector{Int})", "describe_exception(Any)", "run_step(String)"], changed)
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
    # The `finally` lets the exception through, and the one with a `return` or a `break` checks the values.
    @test find_types("fail_finally!(List)") == (["ConditionError", "ErrorException"], broken)
    @test find_types("fail_dropped!(List)") == (["ConditionError", "ErrorException"], broken)
    # The constant with a flag for each array that only goes to methods.
    get_flags(slot) = get_answer(questions, Compiler.ASK_CHANGED_READS, slot)
    @test [get_flags(slot) for slot in ("give_read(List)", "give_drop!(List)", "drop!(List)", "read_first(Vector{Int})")] == ["00", "11", "", ""]
end
