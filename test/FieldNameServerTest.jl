# The functions that find the fields of a struct by their names, in the store and in each kind of run: what a new name of a field compiles and repeats, what the
# commands show, and what an instance, `giulia run` and an executable find.

load_helpers("InstanceUse", "NewServerUse", "OpenValueProgram", "ServerUse")

const FIELD_STORE_PROGRAM = """
    abstract type Shape end
    struct Box <: Shape
        size::Int
        weight::Int
    end
    struct Ring <: Shape
        size::Int
    end
    mutable struct Counter
        total::Int
        step::Int
    end
    function read_field(value, name::Symbol)
        return getfield(value, name)
    end
    function get_total(counter::Counter)
        return getfield(counter, :total)
    end
    function set_total!(counter::Counter, total::Int)
        setfield!(counter, :total, total)
        return isdefined(counter, :total) && hasfield(Counter, :total) && fieldtype(Counter, :total) === Int
    end
    function list_names(type::DataType)
        text = ""
        for name in fieldnames(type)
            text = string(text, name, " ")
        end
        return text
    end
    function has_weight(type::DataType)
        return hasfield(type, :weight)
    end
    function test_box()
        return read_field(Box(2, 3), :size) === 2
    end
    function test_ring()
        return read_field(Ring(1), :size) === 1
    end
    function test_weight()
        return has_weight(Box) && !has_weight(Ring)
    end
    function test_names()
        return list_names(Ring) == "size "
    end
    function test_total()
        return get_total(Counter(5, 1)) == 5
    end
    function test_change()
        counter = Counter(1, 2)
        setfield!(counter, Symbol("step"), 7)
        return counter.step == 7
    end
    function test_set()
        counter = Counter(1, 2)
        return set_total!(counter, 5) && counter.total == 5
    end
    """

"The tests in an answer that did not pass."
find_broken_tests(answer) = [String(name[1]) for name in eachmatch(r"\"test\": \"(test_\w+)\(\)\", \"outcome\"", answer)]

@testset "a new name of a field compiles nothing, and repeats only the tests that went through the fields of the struct" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = FIELD_STORE_PROGRAM), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 7,")
        find_counts(answer) = parse.(Int, match(r"\"compiled_count\": (\d+), \"ran_count\": (\d+)", answer).captures)
        # The program gets fields by names that are values, so a `rename` runs the tests. Return how many ran, and which ones did not pass.
        function rename_and_test(old, new)
            answer = ask("rename", old, new)
            compiled_count, ran_count = find_counts(answer)
            @test compiled_count == 0 && find_broken_tests(ask("test")) == find_broken_tests(answer)
            return ran_count, find_broken_tests(answer)
        end
        @test rename_and_test("Box.size", "width") == (1, ["test_box"])
        # The report has the call where the two runs differ, although no code changed.
        @test contains(ask("explain", "test_box()"), "\"first_difference\": {\"call\": \"read_field(Box(2, 3), :size)\", \"before\": \"2\", \"now\": \"a value of Box has no field size\"")
        # The old name gives the old results.
        @test rename_and_test("Box.width", "size") == (0, [])
        @test rename_and_test("Ring.size", "width") == (2, ["test_names", "test_ring"])
        @test contains(ask("explain", "test_names()"),
                       "\"first_difference\": {\"call\": \"list_names(Ring)\", \"place\": \"result\", \"before\": \"\\\"size \\\"\", \"now\": \"\\\"width \\\"\"")
        @test rename_and_test("Ring.width", "size") == (0, [])
        # `setfield!` with a name that is a value.
        @test rename_and_test("Counter.step", "pace") == (1, ["test_change"])
        @test contains(ask("explain", "test_change()"), "\"reason\": \"a value of Counter has no field step\"")
        @test rename_and_test("Counter.pace", "step") == (0, [])
        # No test looks at the new struct. Another order of the fields changes what each name finds.
        @test find_counts(ask("set"; input = "struct Cube <: Shape\n    size::Int\nend\n")) == [0, 0]
        answer = ask("set"; input = "struct Box <: Shape\n    weight::Int\n    size::Int\nend\n")
        @test find_counts(answer) == [0, 2] && contains(answer, "\"test\": \"test_box()\", \"outcome\": \"failed\"")
        @test find_counts(ask("set"; input = "struct Box <: Shape\n    size::Int\n    weight::Int\nend\n")) == [0, 0]
        # A test keeps a name that the struct did not have, so a field with this name repeats the test.
        answer = ask("set"; input = "struct Ring <: Shape\n    size::Int\n    weight::Int\nend\nfunction test_ring()\n    return read_field(Ring(1, 2), :size) === 1\nend\n")
        @test contains(answer, "\"test\": \"test_weight()\", \"outcome\": \"failed\"") && contains(answer, "\"test\": \"test_names()\", \"outcome\": \"failed\"")
    end
end

# The run finds the type and the name of the field here, and no use in the text has the name. So the key of the kept result is the only thing that knows the field.
@testset "a test that asks for a field of a struct with type parameters runs again: $title" for (title, old, check, new) in [
        ("the field gets another type", "struct Case{T}\n    content::T\n    count::Int\nend\n", "fieldtype(hide(Case)::Type, hide(:count)::Symbol) === Int", "struct Case{T}\n    content::T\n    count::String\nend\n"),
        ("the field gets another name", "struct Case{T}\n    content::T\n    count::Int\nend\n", "hasfield(hide(Case)::Type, hide(:count)::Symbol)", "struct Case{T}\n    content::T\n    number::Int\nend\n"),
        ("the field is new", "struct Case{T}\n    content::T\nend\n", "!hasfield(hide(Case)::Type, hide(:count)::Symbol)", "struct Case{T}\n    content::T\n    count::Int\nend\n"),
        ("the type parameter gets another limit", "struct Case{T<:Number}\n    content::T\nend\n", "fieldtype(hide(Case)::Type, hide(:content)::Symbol) === Number", "struct Case{T<:Integer}\n    content::T\nend\n"),
        ("the type leaves one of two parameters open", "struct Case{S,T}\n    content::T\n    count::Int\nend\n", "fieldtype(hide(Case{Int})::Type, hide(:count)::Symbol) === Int", "struct Case{S,T}\n    content::T\n    count::String\nend\n")]
    with_both_servers() do ask
        program = "$(old)function hide(value)::Any\n    return value\nend\nfunction test_case()\n    return $check\nend\n"
        @test contains(ask("set"; input = program), "\"tests\": {\"passed\": 1, \"problems\": []")
        @test contains(ask("set"; input = new), "\"test\": \"test_case()\", \"outcome\": \"failed\"")
        # The old definition gives the kept result of the first run.
        @test contains(ask("set"; input = old), "\"tests\": {\"passed\": 1, \"problems\": [], \"blocked\": [], \"compiled_count\": 0, \"ran_count\": 0}")
    end
end

const FIELD_NUMBER_STORE_PROGRAM = """
    struct Box
        size::Int
        weight::Int
    end
    function get_first(box::Box)
        return getfield(box, 1)
    end
    function read_at(value, number::Int)
        return getfield(value, number)
    end
    function test_first()
        box = Box(2, 3)
        return get_first(box) == box.size && isdefined(box, 2) && !isdefined(box, 3)
    end
    function test_at()
        box = Box(2, 3)
        return read_at(box, 2) === box.weight
    end
    """

@testset "a new name of a field changes no use with its number, and a new order of the fields does" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = FIELD_NUMBER_STORE_PROGRAM), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 2,")
        # The record of the second test has the names of all fields.
        answer = ask("rename", "Box.size", "width")
        @test contains(answer, "\"compiled_count\": 0, \"ran_count\": 1") && find_broken_tests(answer) == []
        @test contains(ask("show", "get_first"), "return getfield(box, 1)")
        # No field names a text, because a number in the text is no name.
        @test !contains(answer, r"open_uses|texts")
        answer = ask("set"; input = "struct Box\n    weight::Int\n    width::Int\nend\n")
        @test sort(find_broken_tests(answer)) == ["test_at", "test_first"]
        # A shorter struct has an error in each use of a number that it lost.
        answer = ask("set"; input = "struct Box\n    width::Int\nend\nfunction get_first(box::Box)\n    return getfield(box, 2)\nend\n")
        @test contains(answer, "Box has no field 2")
    end
end

const OPEN_USE_PROGRAM = """
    abstract type Item end
    abstract type Tool end
    struct Label <: Item
        size::Int
        width::Int
    end
    struct Icon <: Item
        size::Int
    end
    struct Saw <: Tool
        size::Int
    end
    function get_size(item::Item)
        requires(item.size > 0)
        return item.size
    end
    function get_tool_size(tool::Tool)
        return tool.size
    end
    function get_symbol_size(value)
        return getfield(value, :size)
    end
    function has_size(type::DataType, tool::Tool)
        return hasfield(type, :size) && isdefined(tool, :size)
    end
    function get_largest(item::Item, others::Vector{Tool})
        measure = tool::Tool -> tool.size
        return max(item.size, measure(others[1]))
    end
    function get_label_size(label::Label)
        return label.size
    end
    function get_dead_size(count::Int)
        if count isa Label
            return count.size
        end
        return count
    end
    function get_any_size(value::T) where {T}
        return value.size
    end
    function get_unused_size(value::T) where {T<:Tool}
        return value.size
    end
    function add_sizes(value::T, tool::Tool) where {T}
        return get_any_size(value) + tool.size
    end
    function get_wrong_size()
        return find_nothing().size
    end
    function test_sizes()
        return add_sizes(Label(1, 2), Saw(3)) == 4
    end
    """

"The definitions in a list of the answer to `uses`, each one with its lines."
function find_listed_uses(answer, list)
    found = match(Regex("\"$list\": \\[\\{\"\\w+\": \"[^\"]*\", \"definitions\": \\[(.*?)\\]\\}\\]"), answer)
    found === nothing && return Pair{String,Vector{String}}[]
    return [String(entry[1]) => [String(line[1]) for line in eachmatch(r"\"([^\"]*)\"", entry[2])] for entry in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"lines\": \[(.*?)\]\}", found[1] * "]}")]
end

@testset "the uses of a field that only the run finds" begin
    with_both_servers() do ask
        ask("set"; input = OPEN_USE_PROGRAM)
        find_slots(reference, list = "open_uses") = first.(find_listed_uses(ask("uses", reference), list))
        # Only the definitions whose object can be a `Label`. A method with type parameters counts for the types that a call gives it.
        label_uses = ["get_size(Item)" => ["requires(item.size > 0)", "return item.size"], "get_symbol_size(Any)" => ["return getfield(value, :size)"],
                      "has_size(DataType, Tool)" => ["return hasfield(type, :size) && isdefined(tool, :size)"],
                      "get_largest(Item, Vector{Tool})" => ["return max(item.size, measure(others[1]))"], "get_any_size(Any)" => ["return value.size"]]
        answer = ask("uses", "Label.size")
        @test find_listed_uses(answer, "uses") == ["get_label_size(Label)" => ["return label.size"]]
        @test find_listed_uses(answer, "open_uses") == label_uses
        # The compiler knows nothing about an object with an error, and about code that never runs.
        unbound = ["get_dead_size(Int)" => ["return count.size"], "get_wrong_size()" => ["return find_nothing().size"]]
        @test find_listed_uses(answer, "unbound") == unbound
        @test find_slots("Icon.size") == ["get_size(Item)", "get_symbol_size(Any)", "has_size(DataType, Tool)", "get_largest(Item, Vector{Tool})"]
        # Without a call, the limit of the type parameter counts.
        @test find_slots("Saw.size") == ["get_tool_size(Tool)", "get_symbol_size(Any)", "has_size(DataType, Tool)", "get_largest(Item, Vector{Tool})", "get_unused_size(Tool)", "add_sizes(Any, Tool)"]
        @test contains(ask("uses", "Saw.size"), "\"measure = (tool::Tool) -> tool.size\"")
        # An abstract type has no field. Its name asks for each struct below it.
        @test ask("uses", "Item.size") == replace(ask("uses", "Label.size"), r"\"uses\": \[\{.*?\]\}\]\}\]" => "\"uses\": []", "Label.size" => "Item.size")
        @test contains(ask("uses", "Label.depth"), "the program has no Label.depth") && contains(ask("uses", "Nobody.size"), "the program has no Nobody.size")
        # The name from before finds the places that have it still.
        ask("rename", "Label.size", "height")
        answer = ask("uses", "Label.size")
        @test contains(answer, "\"uses\": [], ") && find_listed_uses(answer, "open_uses") == label_uses && find_listed_uses(answer, "unbound") == unbound
        @test isempty(find_slots("Label.height")) && find_slots("Label.height", "uses") == ["get_label_size(Label)"]
        # A new content of a definition leaves the list, and `--in` and the limit of an answer hold here too.
        ask("set"; input = "function get_size(item::Item)\n    return 1\nend")
        @test find_slots("Icon.size") == ["get_symbol_size(Any)", "has_size(DataType, Tool)", "get_largest(Item, Vector{Tool})"]
        @test contains(ask("uses", "Icon.size", "--in", "other.gl"), "error")
    end
end

const LOST_USE_PROGRAM = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Icon <: Item
        size::Int
    end
    struct Box
        width::Int
    end
    function print_size(item::Item)
        return string(item.size)
    end
    function get_size(item::Item)
        return item.size
    end
    function get_width(box::Box)
        return box.width
    end
    function test_label()
        return get_size(Label(1)) == 1
    end
    function test_both()
        return get_size(Icon(1)) + get_size(Label(2)) == 3
    end
    function test_icon()
        return get_size(Icon(1)) == 1
    end
    """

"The definitions in the list `open_uses` of the answer to a change, each one with the number of its tests."
find_lost_uses(answer) = [String(found[1]) => parse(Int, found[2]) for found in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"lines\": \[[^\]]*\], \"tests\": (\d+)\}", answer)]

@testset "an answer lists the uses that only the run finds when a struct loses the name of a field" begin
    # A test ran `get_size` with a `Label`, so it is the first one.
    lost = ["get_size(Item)" => 2, "print_size(Item)" => 0]
    with_both_servers() do ask
        ask("set"; input = LOST_USE_PROGRAM)
        answer = ask("rename", "Label.size", "height")
        @test find_lost_uses(answer) == lost
        @test contains(answer, "\"open_uses\": [{\"field\": \"Label.size\", \"definitions\": [{\"slot\": \"get_size(Item)\", \"lines\": [\"return item.size\"], \"tests\": 2}, ")
        @test contains(answer, "\"tests\": {\"passed\": 1, ") && contains(answer, "\"ran_count\": 2}")
        # The old name comes back. No use has the name that goes away, and the results of the tests are there.
        answer = ask("rename", "Label.height", "size")
        @test !contains(answer, "open_uses") && contains(answer, "\"tests\": {\"passed\": 3, ") && contains(answer, "\"ran_count\": 0}")
        # A new name that no use looks for runs no test.
        foreach(((thing, name),) -> @test(!contains(ask("rename", thing, name), r"open_uses|passed")), ("Box.width" => "depth", "Label" => "Tag", "Tag" => "Label", "get_width" => "get_depth"))
        # A text without the field takes the name too. With `delete`, no value has the struct any more.
        answer = ask("set"; input = "struct Label <: Item\n    height::Int\nend")
        @test find_lost_uses(answer) == lost
        ask("rename", "Label.height", "size")
        @test !contains(ask("delete", "Label"), "open_uses")
        # A use that no struct answers any more is an error, and it is not in the list.
        ask("set"; input = "struct Label <: Item\n    size::Int\nend")
        ask("rename", "Label.size", "height")
        answer = ask("rename", "Icon.size", "height")
        @test !contains(answer, "open_uses") && contains(answer, "\"slot\": \"get_size(Item)\", \"line\": 2")
        # `get_next` calls a function with an error, so its check knows no type, and the answer does not show an error of it. The list has its use.
        ask("rename", "Icon.height", "size"), ask("rename", "Label.height", "size")
        ask("set"; input = "function make_label(size::Int)\n    return Label(size)\nend\nfunction find_first(size::Int)\n    return make_label(size).size\nend\n" *
                           "function get_next(item::Item)\n    first = find_first(1)\n    other = choose_item(item)\n    return other.size + first\nend\nfunction choose_item(item::Item)\n    return item\nend")
        ask("set"; input = "function find_first(size::Int)\n    return missing_name\nend")
        answer = ask("rename", "Label.size", "height")
        @test contains(answer, "\"slot\": \"find_first(Int)\"") && Set(first.(find_lost_uses(answer))) == Set(["get_size(Item)", "print_size(Item)", "get_next(Item)"])
        # The list has the limit of the answer, and the definitions with a test stay in it.
        ask("set", "--whole"; input = "# group main.gl\n\n$LOST_USE_PROGRAM")
        # The answer has the changes of all definitions, because the versions of one server use a part of its limit.
        ask("set", "--all"; input = join("function get_size_$index(item::Item)\n    return item.size + $index\nend\n" for index in 1:300) * "function test_last()\n    return get_size_300(Label(1)) == 301\nend")
        answer = ask("rename", "Label.size", "height")
        shown = find_lost_uses(answer)
        @test shown[1:3] == ["get_size(Item)" => 2, "get_size_300(Item)" => 1, "print_size(Item)" => 0]
        @test contains(answer, "\"left_out\": {\"open_uses\": $(302 - length(shown))}") && 20 < length(shown) < 200 && length(answer) < 11_000
    end
    # A branch with the setting `tests` runs them before it has the program, and the list has their numbers too.
    with_new_server(mktempdir()) do send
        send("set", "main"; input = LOST_USE_PROGRAM), send("branch-settings", "main", "tests=no-worse")
        code, answer = send("rename", "main", "Label.size", "height")
        @test code != 0 && contains(answer, "\"refused\"") && find_lost_uses(answer) == lost
    end
end

const EXACT_USE_PROGRAM = """
    struct Label
        size::Int
    end
    struct Icon
        size::Int
    end
    function get_size(item::T) where {T}
        return item.size
    end
    function has_size(item::T) where {T}
        return hasfield(T, :size)
    end
    function test_get()
        return get_size(Label(1)) == 1
    end
    function test_has()
        return has_size(Label(1))
    end
    function test_icon()
        return has_size(Icon(1))
    end
    """

@testset "a use in a method with type parameters is in the warnings or has the tests of its exact codes" begin
    with_both_servers() do ask
        ask("set"; input = EXACT_USE_PROGRAM)
        answer = ask("rename", "Label.size", "height")
        # The compiler answers `hasfield` in the exact code for `Label`, so the run looks for no name.
        @test find_lost_uses(answer) == ["has_size(Any)" => 1] && find_broken_tests(answer) == ["test_get", "test_has"]
        @test contains(answer, "\"warnings\": [{\"slot\": \"test_get()\", \"line\": 2, \"message\": \"get_size(T) with T = Label, line 2: Label has no field size, so the run stops there\"}]")
    end
end

const NAME_TEXT_PROGRAM = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Icon <: Item
        size::Int
    end
    function make_name()
        return "size"
    end
    function join_names(name::String)
        return "\$(name)size"
    end
    function choose_name(is_first::Bool)
        if is_first
            return :size
        end
        return :sizes
    end
    function get_label_size(label::Label)
        return getfield(label, :size)
    end
    function get_symbol_size(item::Item)
        return getfield(item, :size)
    end
    function test_symbol()
        return choose_name(true) === :size
    end
    """

const NAME_READER = """
    function read_value(item::Item, name::Symbol)
        return getfield(item, name)
    end
    function test_read()
        return read_value(Label(1), Symbol(make_name())) === 1
    end
    function test_choice()
        return read_value(Icon(1), choose_name(true)) === 1
    end
    """

const NAME_SEARCH = """
    function has_name(item::Item, name::Symbol)
        for other in fieldnames(typeof(item))
            if other === name
                return true
            end
        end
        return false
    end
    function test_search()
        return has_name(Label(1), :size)
    end
    """

@testset "an answer lists the texts with a lost name only when code gets a field by a name that is a value" begin
    find_texts(answer) = find_lost_uses(split(answer, "\"texts\": ")[2])
    with_both_servers() do ask
        ask("set"; input = NAME_TEXT_PROGRAM)
        answer = ask("rename", "Label.size", "height")
        @test find_lost_uses(answer) == ["get_symbol_size(Item)" => 0] && !contains(answer, "\"texts\": ")
        ask("rename", "Label.height", "size"), ask("set"; input = NAME_READER)
        # The test that made the name from the text comes first. A part of a text and another symbol are no names.
        answer = ask("rename", "Label.size", "height")
        @test find_texts(answer) == ["make_name()" => 1, "choose_name(Bool)" => 0, "test_symbol()" => 0]
        @test contains(answer, "\"texts\": [{\"field\": \"Label.size\", \"definitions\": [{\"slot\": \"make_name()\", \"lines\": [\"return \\\"size\\\"\"], \"tests\": 1}, ")
        @test contains(answer, "\"open_uses\": [{\"field\": \"Label.size\", ") && contains(answer, "\"test\": \"test_read()\", \"outcome\": \"stopped\"")
        # A name that no text has gives no list, but the tests run, because the code can make each name.
        answer = ask("rename", "Label.height", "width")
        @test !contains(answer, r"open_uses|texts") && contains(answer, "\"tests\": {")
        # `fieldnames` gives names as values too, and code can compare each one with a text. So a test that read all names of the struct counts.
        ask("rename", "Label.width", "size"), ask("delete", "test_read"), ask("delete", "test_choice"), ask("delete", "read_value")
        ask("set"; input = NAME_SEARCH)
        @test find_texts(ask("rename", "Label.size", "height")) == ["test_search()" => 1, "make_name()" => 0, "choose_name(Bool)" => 0, "test_symbol()" => 0]
        # Each function that gives names as values, or takes one, is enough for the list.
        ask("rename", "Label.height", "size"), ask("delete", "test_search"), ask("delete", "has_name")
        for use in ("getproperty(item, name)", "setproperty!(item, name, 5)", "hasproperty(item, name)", "propertynames(item)", "item")
            @test contains(ask("set"; input = "function use_name(item, name::Symbol)\n    return $use\nend\n"), "\"errors\": []")
            @test (use, contains(ask("rename", "Label.size", "height"), "\"texts\": ")) == (use, use != "item")
            ask("rename", "Label.height", "size"), ask("delete", "use_name")
        end
    end
end

"""
Call a function with the commands of each server, so that a command can name each branch. Both servers must give equal answers. They draw the same long numbers, because these
decide the order of two definitions that two branches put at the end of the program.
"""
function with_all_branches(action)
    program_count = Ref{Function}()
    with_server(; draw_seed = () -> UInt64(7 + program_count[]())) do server
        program_count[] = () -> first(only(Giulia.run_query!(server.store.database, "SELECT COALESCE(MAX(seq), 0) FROM sqlite_sequence WHERE name = 'programs'")))
        with_new_server(mktempdir(); seed = 7) do send
            function ask(arguments...; input = "")
                expected, (code, text) = ask_server(server, arguments...; input), send(arguments...; input)
                @test (code == 0, hide_numbers(remove_versions(text))) == (expected.is_good, hide_numbers(expected.text))
                return text
            end
            action(ask)
        end
    end
end

# `read_all` selects `read_size` in the run, which then runs its general code. `read_row` gives the same method an exact code, in which the compiler knows the type.
const GENERAL_USE_STRUCTS = """
    struct Box
        size::Int
    end
    struct Row
        size::Int
    end
    """
const GENERAL_USE_PROGRAM = """
    function read_size(value::P) where {P}
        return value.size
    end
    function read_all(values::Vector{Any})
        total = 0
        for value in values
            total = total + read_size(value)
        end
        return total
    end
    function read_box()
        return read_all(Any[Box(3)])
    end
    function read_row()
        return read_size(Row(3))
    end
    """
# With a second method, the call asks for the method in the run too.
const SECOND_READ = "function read_size(value::String)\n    return ncodeunits(value)\nend\n"

"Check that a run of the general code stops at the use, after an answer named it. No test ran the use before, so nothing else says it."
function check_general_stop(answer)
    @test find_broken_tests(answer) == ["test_box"] && contains(answer, "\"outcome\": \"stopped\"") && contains(answer, "Box has no field size")
end

@testset "a use in a general code counts, also when another call gives the method an exact code" begin
    box_test = "function test_box()\n    return read_box() == 3\nend\n"
    use = ["read_size(Any)" => ["return value.size"]]
    lost = ["read_size(Any)" => 0]
    with_all_branches() do ask
        for (index, more) in enumerate(("", SECOND_READ))
            branch(name) = "$name-$index"
            foreach(name -> ask("branch", branch(name), "main"), ("all", "source", "target"))
            ask("set", branch("all"); input = GENERAL_USE_STRUCTS * GENERAL_USE_PROGRAM * more)
            foreach(name -> ask("branch", branch(name), branch("all")), ("renamed", "edited"))
            @testset "uses" begin
                @test find_listed_uses(ask("uses", branch("all"), "Box.size"), "open_uses") == use
                @test find_listed_uses(ask("uses", branch("all"), "Row.size"), "open_uses") == use
            end
            @testset "rename" begin
                answer = ask("rename", branch("renamed"), "Box.size", "width")
                @test contains(answer, "\"errors\": []") && find_lost_uses(answer) == lost
                check_general_stop(ask("set", branch("renamed"); input = box_test))
            end
            @testset "set" begin
                answer = ask("set", branch("edited"); input = "struct Box\n    width::Int\nend\n")
                @test contains(answer, "\"errors\": []") && find_lost_uses(answer) == lost
                check_general_stop(ask("set", branch("edited"); input = box_test))
            end
            @testset "merge" begin
                # The target wrote the use, and the source took the name away.
                ask("set", branch("source"); input = GENERAL_USE_STRUCTS), ask("branch", branch("reader"), branch("source"))
                ask("rename", branch("source"), "Box.size", "width"), ask("set", branch("reader"); input = GENERAL_USE_PROGRAM * more)
                answer = ask("merge", branch("source"), branch("reader"))
                @test contains(answer, "\"errors\": []") && find_lost_uses(answer) == lost
                check_general_stop(ask("set", branch("reader"); input = box_test))
            end
        end
        # When each call gives the method an exact code, no run comes to the general code, and only the types of the calls count.
        ask("branch", "exact", "all-1"), ask("delete", "exact", "read_box"), ask("delete", "exact", "read_all")
        @test isempty(find_listed_uses(ask("uses", "exact", "Box.size"), "open_uses")) && find_listed_uses(ask("uses", "exact", "Row.size"), "open_uses") == use
    end
end

const KNOWN_USE_PROGRAM = """
    abstract type Item end
    struct Label <: Item
        width::Int
        size::Int
    end
    struct Icon <: Item
        size::Int
    end
    function get_size(item::Item)
        return item.size
    end
    function read_size(item::Item)
        name = :size
        return getfield(item, name)
    end
    function make_label()::Item
        return Label(1, 2)
    end
    function test_get()
        return get_size(make_label()) == 2
    end
    function test_read()
        return read_size(make_label()) == 2
    end
    """

@testset "the lists of a lost name are the same with and without uses that the compiler knows" begin
    struct_text(field) = "struct Label <: Item\n    width::Int\n$(field)end\n"
    make_lists(count) = "\"open_uses\": [{\"field\": \"Label.size\", \"definitions\": [{\"slot\": \"get_size(Item)\", \"lines\": [\"return item.size\"], \"tests\": $count}]}], " *
                        "\"texts\": [{\"field\": \"Label.size\", \"definitions\": [{\"slot\": \"read_size(Item)\", \"lines\": [\"name = :size\"], \"tests\": $count}]}]"
    known_uses = ["function get_label_size(label::Label)\n    return label.size\nend\n", "function has_size()\n    return hasfield(Label, :size)\nend\n"]
    with_all_branches() do ask
        for (index, uses) in enumerate((String[], known_uses[1:1], known_uses[2:2], known_uses))
            branch(name) = "$name-$index"
            ask("branch", branch("all"), "main"), ask("set", branch("all"); input = KNOWN_USE_PROGRAM * join(uses))
            foreach(name -> ask("branch", branch(name), branch("all")), ("lost", "named", "renamed", "whole", "target", "named-target"))
            # Without the field, `make_label` is an error too, so no test runs.
            @test contains(ask("set", branch("lost"); input = struct_text("")), make_lists(0))
            @test contains(ask("set", branch("named"); input = struct_text("    height::Int\n")), make_lists(1))
            @test contains(ask("rename", branch("renamed"), "Label.size", "height"), make_lists(1))
            # In a new whole text, no name has the number of the field, so `hasfield(Label, :size)` is an open use too.
            answer = ask("set", branch("whole"), "--whole"; input = "# group main.gl\n\n" * replace(KNOWN_USE_PROGRAM, "    size::Int\nend\nstruct Icon" => "    height::Int\nend\nstruct Icon") * join(uses))
            @test find_lost_uses(answer) == ["get_size(Item)" => 1; index < 3 ? [] : ["has_size()" => 0]; "read_size(Item)" => 1]
            @test contains(ask("merge", branch("lost"), branch("target")), make_lists(0))
            @test contains(ask("merge", branch("named"), branch("named-target")), make_lists(1))
            # The source gave the field another name and then took it away. The struct of the target lost the name that it had, and not the other one.
            ask("branch", branch("gone"), branch("renamed")), ask("set", branch("gone"); input = struct_text(""))
            ask("branch", branch("gone-target"), branch("all"))
            ask("set", branch("gone-target"); input = "struct Box <: Item\n    height::Int\nend\nfunction get_height(item::Item)\n    return item.height\nend")
            answer = ask("merge", branch("gone"), branch("gone-target"))
            @test contains(answer, make_lists(0)) && !contains(answer, "\"field\": \"Label.height\"")
            # The next edit of the struct lost nothing, although the field keeps its name for the known uses.
            @test !contains(ask("set", branch("named"); input = struct_text("    height::Int\n    depth::Int\n")), "\"field\": \"Label.size\"")
        end
    end
end

@testset "a struct loses a field one time, also when a use keeps the name of the field" begin
    program = """
        struct Label
            width::Int
            size::Int
        end
        struct Icon
            size::Int
        end
        function get_label_size(label::Label)
            return label.size
        end
        function get_size(item)
            return item.size
        end
        """
    struct_text(field) = "struct Label\n    width::Int\n$(field)end\n"
    lost = ["get_size(Any)" => 0]
    with_all_branches() do ask
        ask("set", "main"; input = program)
        number = match(r"size(\S+)::Int", ask("show", "main", "Label", "--numbers"))[1]
        @test find_lost_uses(ask("set", "main"; input = struct_text(""))) == lost
        foreach(branch -> ask("branch", branch, "main"), ("alice", "bob", "carol"))
        # The field loses its name with its last use, but the struct has not had it since the edit before.
        @test isempty(find_lost_uses(ask("set", "alice"; input = "function get_label_size(label::Label)\n    return label.width\nend")))
        ask("set", "bob"; input = "function get_width(label::Label)\n    return label.width\nend")
        @test isempty(find_lost_uses(ask("merge", "alice", "bob")))
        # The field comes back with its number, so the struct can lose it again, with another name and with another text.
        for _ in 1:2
            @test isempty(find_lost_uses(ask("set", "carol"; input = struct_text("    size$number::Int\n"))))
            @test find_lost_uses(ask("rename", "carol", "Label.size", "height")) == lost
            @test isempty(find_lost_uses(ask("rename", "carol", "Label.height", "size")))
            @test find_lost_uses(ask("set", "carol"; input = struct_text(""))) == lost
        end
    end
end

const RUN_USE_PROGRAM = """
    struct Label
        size::Int
    end
    struct Icon
        size::Int
    end
    const NAME = :size
    function read_first(item, size = item.size)
        return size
    end
    function read_keyword(item; size = item.size)
        return size
    end
    function read_constant(item)
        return getfield(item, NAME)
    end
    function test_first()
        return read_first(Label(3)) == 3
    end
    function test_keyword()
        return read_keyword(Label(3)) == 3
    end
    function test_constant()
        return read_constant(Label(3)) == 3
    end
    """

@testset "a use in a default value or in a constant has the number of the tests that ran it" begin
    with_both_servers() do ask
        ask("set"; input = RUN_USE_PROGRAM)
        @test Set(find_lost_uses(ask("rename", "Label.size", "height"))) == Set(["read_first(Any, Any)" => 1, "read_keyword(Any)" => 1, "NAME" => 1])
    end
end

@testset "a merge lists the uses of a lost name" begin
    make_use(name) = "function $name(item::Item)\n    return item.size\nend"
    find_names(answer) = first.(find_lost_uses(answer))
    find_number(answer) = match(r"\"program\": (\d+)", answer)[1]
    with_all_branches() do ask
        ask("set", "main"; input = LOST_USE_PROGRAM)
        foreach(branch -> ask("branch", branch, "main"), ("alice", "bob", "carol"))
        ask("rename", "bob", "Label.size", "height")
        ask("set", "alice"; input = "$(make_use("find_size"))\n$(make_use("find_more"))\nfunction test_more()\n    return find_more(Label(1)) == 1\nend")
        # The agent of `bob` saw the other uses with the new name, so the answer has only the definitions that the merge brings.
        @test find_lost_uses(ask("merge", "alice", "bob")) == ["find_more(Item)" => 1, "find_size(Item)" => 0]
        @test isempty(find_names(ask("merge", "alice", "bob")))
        # A line about a condition can bring a use too, and then the whole definition counts.
        ask("set", "alice"; input = "function find_more(item::Item)\n    requires(item.size > 0)\n    return item.size\nend")
        @test find_names(ask("merge", "alice", "bob")) == ["find_more(Item)"]
        # The merge brings the new name into a branch with the old one, so the answer has all uses.
        ask("set", "carol"; input = make_use("ask_size"))
        @test sort(find_names(ask("merge", "bob", "carol"))) == ["ask_size(Item)", "find_more(Item)", "find_size(Item)", "get_size(Item)", "print_size(Item)"]
        @test length(find_names(ask("merge", "bob", "alice"))) == 4
        # An edit in an older program follows the same rule.
        number = find_number(ask("branch", "erin", "main"))
        ask("rename", "erin", "Label.size", "height")
        @test find_names(ask("set", "erin", "--from", number; input = make_use("late_size"))) == ["late_size(Item)"]
        answer = ask("set", "erin"; input = make_use("next_size"))
        @test isempty(find_names(answer))
        # With code that gets a field by a name that is a value, the texts count too.
        ask("set", "erin"; input = "function read_value(item::Item, name::Symbol)\n    return getfield(item, name)\nend")
        @test find_names(ask("set", "erin", "--from", number; input = "$(make_use("other_size"))\nfunction make_name()\n    return \"size\"\nend")) == ["other_size(Item)", "make_name()"]
        # So does a text alone.
        @test find_names(ask("set", "erin", "--from", number; input = "function make_other_name()\n    return :size\nend")) == ["make_other_name()"]
        ask("branch", "frank", "main"), ask("set", "frank"; input = "function make_third_name()\n    return :size\nend")
        @test find_names(ask("merge", "frank", "erin")) == ["make_third_name()"]
        foreach(name -> ask("delete", "erin", name), ("read_value", "other_size", "make_name", "make_other_name", "make_third_name"))
        number = find_number(answer)
        ask("set", "erin"; input = make_use("last_size"))
        # Without `size` in both structs, each use is an error and not in the list.
        answer = ask("rename", "erin", "--from", number, "Icon.size", "width")
        @test isempty(find_names(answer)) && contains(answer, "\"slot\": \"last_size(Item)\", \"line\": 2")
    end
    with_new_server(mktempdir(); seed = 7) do send
        send("set", "main"; input = LOST_USE_PROGRAM), send("branch", "alice", "main"), send("branch", "bob", "main"), send("rename", "bob", "Label.size", "height")
        send("set", "alice"; input = "$(make_use("find_size"))\n$(make_use("find_more"))")
        @test find_names(last(send("merge", "alice", "bob", "--only", "find_size"))) == ["find_size(Item)"]
    end
    # A struct that comes back has the names of its fields, so the answer lists no use of them.
    with_all_branches() do ask
        ask("set", "main"; input = "struct Point\n    x::Int\nend\nfunction get_x(item)\n    return item.x\nend\nfunction keep(x::Int)\n    return x\nend")
        foreach(branch -> ask("branch", branch, "main"), ("alice", "bob", "carol"))
        number = find_number(ask("branch", "dora", "main"))
        ask("delete", "alice", "Point"), ask("set", "bob"; input = "function Point(x::Bool)\n    return Point(1)\nend")
        ask("branch", "erin", "alice")
        for answer in (ask("merge", "alice", "bob"), ask("set", "erin", "--from", number; input = "function Point(x::Bool)\n    return Point(2)\nend"))
            @test contains(answer, "\"errors\": []") && isempty(find_names(answer))
        end
        foreach(branch -> @test(contains(ask("show", branch, "Point"), "x::Int")), ("bob", "erin"))
        # One side deletes the struct, and the other one gives its field a new name.
        ask("rename", "carol", "Point.x", "place"), ask("delete", "dora", "Point")
        @test isempty(find_names(ask("merge", "carol", "dora"))) && isempty(find_names(ask("merge", "dora", "carol")))
    end
end

@testset "an answer lists the fields of a struct that got one name" begin
    program = "struct Point\n    left::Int\n    top::Int\n    depth::Int\nend\nfunction get_top(point)\n    return point.top\nend\n"
    has_pair(answer, name) = contains(answer, Regex("\"same_names\": \\[\\[\"Point\\.$name[₀-₉]+\", \"Point\\.$name[₀-₉]+\"\\]\\]"))
    with_server() do server
        with_new_server(mktempdir()) do send
            ask_first(arguments...; input = "") = ask_server(server, arguments...; input).text
            ask_second(arguments...; input = "") = last(send(arguments...; input))
            for ask in (ask_first, ask_second)
                ask("set", "main"; input = program)
                foreach(branch -> ask("branch", branch, "main"), ("alice", "bob", "carol", "dora"))
                @test has_pair(ask("rename", "carol", "Point.left", "top"), "top")
                # The next edit gives no field this name. The use can mean both fields, and `uses` has it one time.
                @test !contains(ask("rename", "carol", "Point.depth", "size"), "same_names")
                @test count("get_top(Any)", ask("uses", "carol", "Point.top")) == 1
                ask("rename", "alice", "Point.left", "place")
                foreach(branch -> ask("rename", branch, "Point.top", "place"), ("bob", "dora"))
                # The server in Julia has no merge of single definitions.
                ask === ask_second && @test has_pair(ask("merge", "alice", "dora", "--only", "Point"), "place")
                @test has_pair(ask("merge", "alice", "bob"), "place")
            end
        end
    end
end

const TYPE_PARAMETER_STORE_PROGRAM = """
    mutable struct Slot{T}
        value::T
        count::Int
    end
    function get_value(slot::Slot{T}) where {T}
        return getfield(slot, :value)
    end
    function set_value!(slot::Slot{T}, value::T) where {T}
        setfield!(slot, :value, value)
        return isdefined(slot, :value) && hasfield(Slot{T}, :value) && fieldtype(Slot{T}, :value) === T
    end
    function read_field(value, name::Symbol)
        return getfield(value, name)
    end
    function test_value()
        slot = Slot("a", 1)
        return set_value!(slot, "b") && get_value(slot) == "b" && get_value(Slot(3, 1)) == 3
    end
    function test_name()
        return read_field(Slot(4, 1), :value) === 4
    end
    """

@testset "a new name of a field of a struct with type parameters changes its uses in the methods with type parameters" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = TYPE_PARAMETER_STORE_PROGRAM), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 2,")
        ask("rename", "Slot.value", "content")
        answer = ask("test")
        @test contains(answer, "\"compiled\": []") && find_broken_tests(answer) == ["test_name"]
        @test contains(ask("show", "get_value"), "return getfield(slot, :content)")
        shown = ask("show", "set_value!")
        @test contains(shown, "setfield!(slot, :content, value)") && contains(shown, "isdefined(slot, :content) && hasfield(Slot{T}, :content) &&") && contains(shown, "fieldtype(Slot{T}, :content) === T")
    end
end

@testset "a symbol beside its struct is a use of the field" begin
    with_both_servers() do ask
        ask("set"; input = FIELD_STORE_PROGRAM)
        ask("rename", "Counter.total", "sum")
        @test contains(ask("test"), "\"passed\": 7, \"problems\": [], \"blocked\": [], \"compiled\": [], \"ran\": []")
        @test contains(ask("show", "get_total"), "return getfield(counter, :sum)")
        @test contains(ask("show", "set_total!"), "setfield!(counter, :sum, total)\\n    return isdefined(counter, :sum) && hasfield(Counter, :sum) && fieldtype(Counter, :sum) === Int")
        uses = ask("uses", "Counter.sum")
        @test all(name -> contains(uses, name), ("getfield(counter, :sum)", "setfield!(counter, :sum, total)", "hasfield(Counter, :sum)", "counter.sum == 5"))
        # A symbol without a struct names no field, so it keeps its name.
        ask("rename", "Box.weight", "mass")
        @test contains(ask("show", "has_weight"), "hasfield(type, :weight)") && !contains(ask("uses", "Box.mass"), "has_weight")
        # The use holds the number of a field that is gone, so `hasfield` has an error too, in place of `false`.
        answer = ask("set"; input = "mutable struct Counter\n    step::Int\nend\n")
        @test count("Counter has no field sum", answer) == 5
        @test contains(answer, "{\"slot\": \"get_total(Counter)\", \"line\": 2, ") && contains(answer, "{\"slot\": \"set_total!(Counter, Int)\", \"line\": 3, ")
        # A symbol of a field that the struct never had is `false`, and it gets the number of the field that comes later.
        ask("set"; input = "function has_depth(ring::Ring)\n    return hasfield(typeof(ring), :depth)\nend\nfunction test_depth()\n    return has_depth(Ring(1))\nend\n")
        @test "test_depth" in find_broken_tests(ask("test"))
        ask("set"; input = "struct Ring <: Shape\n    depth::Int\nend\n")
        @test !("test_depth" in find_broken_tests(ask("test")))
        ask("rename", "Ring.depth", "height")
        @test contains(ask("show", "has_depth"), "hasfield(typeof(ring), :height)")
    end
end

const PROPERTY_STORE_PROGRAM = """
    abstract type Item end
    mutable struct Label <: Item
        size::Int
        text::String
    end
    struct Icon <: Item
        size::Int
    end
    function change_size!(label::Label, size::Int)
        setproperty!(label, :size, getproperty(label, :size) + size)
        return hasproperty(label, :size)
    end
    function get_open_size(item::Item)
        return getproperty(item, :size)
    end
    function count_names(item::Item, name::Symbol)
        count = 0
        for other in propertynames(item)
            if other === name
                count = count + 1
            end
        end
        return count
    end
    function has_name(item::Item, name::Symbol)
        return hasproperty(item, name)
    end
    function test_change()
        label = Label(1, "a")
        return change_size!(label, 2) && label.size == 3
    end
    function test_open()
        return get_open_size(Label(1, "a")) === 1
    end
    function test_count()
        return count_names(Label(1, "a"), :size) == 1
    end
    function test_name()
        return has_name(Label(1, "a"), Symbol("size"))
    end
    function test_icon()
        return has_name(Icon(1), :size) && count_names(Icon(1), :size) == 1
    end
    """

@testset "a new name of a field reaches the calls that find a property" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = PROPERTY_STORE_PROGRAM), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 5,")
        uses = ask("uses", "Label.size")
        @test all(name -> contains(uses, name), ("setproperty!(label, :size, getproperty(label, :size) + size)", "return hasproperty(label, :size)", "\"open_uses\": "))
        # A symbol beside its struct has the new name, and the answer lists the open use and the symbols that code compares with a name.
        answer = ask("rename", "Label.size", "height")
        @test contains(ask("show", "change_size!"), "setproperty!(label, :height, getproperty(label, :height) + size)\\n    return hasproperty(label, :height)")
        @test contains(ask("show", "get_open_size"), "return getproperty(item, :size)")
        lists = split(answer, "\"texts\": ")
        @test first.(find_lost_uses(lists[1])) == ["get_open_size(Item)"]
        @test issubset(["test_count()", "test_name()"], first.(find_lost_uses(lists[2])))
        # The tests that looked for the name run again, and those of the other struct do not.
        @test sort(find_broken_tests(answer)) == ["test_count", "test_name", "test_open"]
        @test contains(ask("test"), "\"compiled\": []")
        # A field that is gone is an error at each symbol that holds its number.
        @test count("Label has no field height", ask("set"; input = "mutable struct Label <: Item\n    text::String\nend\n")) == 3
    end
end

const OWN_PROPERTY_STORE_PROGRAM = """
    mutable struct Cell
        value::Any
    end
    struct Document
        title::Cell
        size::Cell
    end
    struct Label
        size::Int
    end
    function Base.getindex(cell::Cell)
        return cell.value
    end
    function Base.getproperty(document::Document, name::Symbol)
        return getfield(document, name)[]
    end
    function Base.setproperty!(document::Document, name::Symbol, value)
        getfield(document, name).value = value
        return value
    end
    function get_title(document::Document)
        return document.title
    end
    function change_size!(document::Document, size::Int)
        document.size = size
        return document.size
    end
    function test_title()
        return get_title(Document(Cell("a"), Cell(1))) == "a"
    end
    function test_size()
        return change_size!(Document(Cell("a"), Cell(1)), 5) === 5
    end
    function test_label()
        return Label(3).size == 3
    end
    """

@testset "a new name of a field reaches an own `getproperty` and compiles nothing" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = OWN_PROPERTY_STORE_PROGRAM), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 3,")
        @test contains(ask("uses", "Document.size"), "document.size = size")
        answer = ask("rename", "Document.size", "height")
        @test contains(answer, "\"compiled_count\": 0, \"ran_count\": 0")
        @test contains(ask("show", "change_size!"), "document.height = size\\n    return document.height")
        @test contains(ask("test"), "\"passed\": 3")
        # A new `getproperty` compiles its readers, and a test that reads no such property does not run again.
        answer = ask("set"; input = "function Base.getproperty(document::Document, name::Symbol)\n    if name === :title\n        return \"b\"\n    end\n    return getfield(document, name)[]\nend\n")
        @test find_broken_tests(answer) == ["test_title"]
        # Without the method, the field itself is the value again.
        answer = ask("delete", "getproperty(Document, Symbol)")
        @test sort(find_broken_tests(answer)) == ["test_size", "test_title"]
        # The first own method of another struct reaches its users.
        answer = ask("set"; input = "function Base.getproperty(label::Label, name::Symbol)\n    return 4\nend\n")
        @test "test_label" in find_broken_tests(answer)
    end
end

@testset "an own `getproperty` changes the tests that use the property where only the run knows the struct" begin
    with_both_servers() do ask
        program = OWN_PROPERTY_STORE_PROGRAM * "    function get_size(value)\n        return value.size\n    end\n    function test_open()\n        return get_size(Label(3)) === 3\n    end\n"
        @test contains(ask("set"; input = program), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 4,")
        get_method(body) = "function Base.getproperty(label::Label, name::Symbol)\n    return $body\nend\n"
        @test sort(find_broken_tests(ask("set"; input = get_method("getfield(label, name) + 1")))) == ["test_label", "test_open"]
        # The report has the name of the property, which the code of the method gets as no value.
        @test contains(ask("explain", "test_open"), "\"call\": \"getproperty(Label(3), :size)\", \"place\": \"result\", \"before\": \"3\", \"now\": \"4\"")
        # A method with an error blocks each test that can reach it.
        @test contains(ask("set"; input = get_method("unknown(label)")), "{\"test\": \"test_open()\", \"error_in\": \"getproperty(Label, Symbol)\"}")
        @test find_broken_tests(ask("set"; input = get_method("getfield(label, name)"))) == []
        @test sort(find_broken_tests(ask("set"; input = get_method("name")))) == ["test_label", "test_open"]
        # Without the method, the field itself is the value again.
        @test find_broken_tests(ask("delete", "getproperty(Label, Symbol)")) == []
        # An own `setproperty!` does not change what a read gives.
        @test find_broken_tests(ask("set"; input = "function Base.setproperty!(label::Label, name::Symbol, value)\n    return value\nend\n")) == []
    end
end

# The same uses get a struct and a tuple with names. The fields `size` have three types, so the use has the type `Any`, also when one of the structs loses the name.
const NAMED_VALUE_STORE_PROGRAM = """
    struct Label
        size::Int
    end
    struct Note
        size::String
    end
    struct Mark
        size::Symbol
    end
    function get_size(value)
        return value.size
    end
    function read_part(value, name::Symbol)
        return getproperty(value, name)
    end
    function test_label()
        return get_size(Label(3)) === 3
    end
    function test_tuple()
        return get_size((a = 1, size = 4)) === 4
    end
    function test_name()
        return read_part((a = 1, size = 4), :size) === 4
    end
    function test_names()
        return propertynames(Any[(a = 1, size = 4)][1]) === (:a, :size) && hasproperty(Any[(a = 1, size = 4)][1], :size)
    end
    """

@testset "a use of a name takes a tuple with names in the store, in an instance and in an executable" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = NAMED_VALUE_STORE_PROGRAM), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 4,")
        # The part of a tuple has no number, so its name stays.
        answer = ask("rename", "Label.size", "width")
        @test find_broken_tests(answer) == ["test_label"] && contains(answer, "\"open_uses\"")
        @test find_broken_tests(ask("rename", "Label.width", "size")) == []
        # The first own method changes the code of each use, and not what a tuple gives.
        @test find_broken_tests(ask("set"; input = "function Base.getproperty(label::Label, name::Symbol)\n    return getfield(label, name) + 1\nend\n")) == ["test_label"]
        @test find_broken_tests(ask("rename", "Label.size", "width")) == ["test_label"]
        @test find_broken_tests(ask("delete", "getproperty(Label, Symbol)")) == ["test_label"]
        @test contains(ask("test"), "\"passed\": 3")
    end
    mktempdir() do folder
        with_new_server(folder) do send
            @test first(send("set", "main"; input = NAMED_VALUE_STORE_PROGRAM)) == 0
            ask_json(send, "start", "main", "a")
            evaluate(codes...) = [get(answer, "value", get(answer, "reason", answer)) for code in codes for answer in [ask_json(send, "evaluate", "a", code)]]
            reads = ("get_size(value)", "read_part(value, :a)", "propertynames(value)", "hasproperty(value, :b)", "get_size((b = 1,))")
            shown = ["\"text\"", "1", "(:a, :size)", "false", "no part of the tuple has the name size, its names are b"]
            @test evaluate("value = Any[(a = 1, size = \"text\")][1]", reads...) == ["(a = 1, size = \"text\")"; shown]
            @test evaluate("pair = Any[(1, 2)][1]", "get_size(pair)") == ["(1, 2)", "a value of Tuple{Int64, Int64} has no field size"]
            send("set", "main"; input = "function Base.getproperty(label::Label, name::Symbol)\n    return getfield(label, name) + 1\nend\n")
            @test ask_json(send, "update", "a")["code"] == 0 && evaluate(reads..., "get_size(pair)") == [shown; "a value of Tuple{Int64, Int64} has no field size"]
            send("stop", "a")
            @test first(send("set", "main"; input = """
                function find_sizes(arguments::Vector{String})::Int
                    total = 0
                    for value in Any[Label(1), (a = 5, size = 10), (size = ncodeunits(arguments[1]),)]
                        total = total + get_size(value)::Int + read_part(value, :size)::Int
                    end
                    return total
                end
                """)) == 0
            path = joinpath(folder, "find-sizes")
            @test first(send("build", "main", "find_sizes(Vector{String})", path)) == 0
            @test run(ignorestatus(`$path abc`)).exitcode == 2 * (2 + 10 + 3)
        end
    end
end

# The store has no empty input that no question read, so after a start only the open uses say that the name needs its structs.
@testset "a use finds a field that a struct gets after a start of the server" begin
    program = "struct Ship\n    size::Int\nend\n\nfunction pick(count::Int)::Thing\n    return Ship(count)\nend\n\nfunction read_width(count::Int)\n    return pick(count).width\nend\n\n" *
              "function test_width()\n    return read_width(1) == 1\nend\n"
    mktempdir() do folder
        with_new_server(send -> (@test contains(last(send("set", "main"; input = program)), "Thing")), folder)
        with_new_server(folder) do send
            answer = last(send("set", "main"; input = "abstract type Thing end\n\nstruct Ship <: Thing\n    width::Int\nend\n"))
            @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 1, \"problems\": []")
        end
    end
end

@testset "a field that no struct has gets a warning until a struct with the field comes, in each order of the edits" begin
    warning(slot, name) = "\"warnings\": [{\"slot\": \"$slot\", \"line\": 2, \"message\": \"no struct of the program has a field $name, so only a tuple with names can have it\"}]"
    get_width = "function get_width(label)\n    return label.width\nend\n"
    label = "struct Label\n    width::Int\nend\n"
    tests = "function test_tuple()::Bool\n    return get_width((width = 3,)) == 3\nend\n"
    with_both_servers() do ask
        answer = ask("set"; input = get_width * tests)
        @test contains(answer, "\"errors\": []") && contains(answer, warning("get_width(Any)", "width")) && contains(answer, "\"passed\": 1")
        # The answer of each edit has the warnings of the whole program.
        @test contains(ask("set"; input = "function other()\n    return 1\nend\n"), warning("get_width(Any)", "width"))
        @test !contains(ask("set"; input = label * "function test_label()::Bool\n    return get_width(Label(4)) == 4\nend\n"), "warnings")
        @test contains(ask("test"), "\"passed\": 2")
        # The last struct with the field loses its name, so the warning comes back.
        @test contains(ask("rename", "Label.width", "height"), warning("get_width(Any)", "width")) && contains(ask("test"), "\"passed\": 1")
        @test !contains(ask("rename", "Label.height", "width"), "warnings")
        # An own method that takes each name can give a value for this name too.
        ask("rename", "Label.width", "height")
        @test !contains(ask("set"; input = "function Base.getproperty(label::Label, name::Symbol)\n    return getfield(label, :height)\nend\n"), "warnings")
        @test contains(ask("test"), "\"passed\": 2")
        @test contains(ask("delete", "getproperty(Label, Symbol)"), warning("get_width(Any)", "width"))
    end
    with_both_servers() do ask
        @test !contains(ask("set"; input = label), "warnings")
        @test !contains(ask("set"; input = get_width), "warnings")
        @test contains(ask("delete", "Label"), warning("get_width(Any)", "width"))
    end
end

@testset "a run finds the names of now" begin
    program = replace(FOUND_FIELD_RUN, "return value.size" => "return getfield(value, Symbol(\"size\"))")
    @test program != FOUND_FIELD_RUN
    with_open_server() do server, send
        send("set", "main"; input = program)
        with_run(process -> (@test edit_found_field_run(send, process) == FOUND_FIELD_RUN_LINES), server, "main")
    end
    mktempdir() do folder
        with_new_server(folder) do send
            @test first(send("set", "main"; input = program)) == 0
            process = open(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) run main 1`); stderr = devnull))
            try
                @test edit_found_field_run(send, process) == FOUND_FIELD_RUN_LINES
            finally
                kill(process, Base.SIGKILL)
                wait(process)
            end
        end
    end
end

# The names of the fields of a closure come from its variables, so each change of them must repeat the tests that found a field.
const CLOSURE_NAME_PROGRAM = """
    function make_step(size::Int, title::String)
        return step -> string(title, size, step)
    end
    function make_sum(first::Int)
        return other -> first + other
    end
    function list_fields(value)
        text = ""
        for name in fieldnames(typeof(value))
            text = string(text, name, " ")
        end
        return text
    end
    function read_field(value, name::Symbol)
        return getfield(value, name)
    end
    function test_step()
        return list_fields(make_step(3, "a")) == "size title "
    end
    function test_size()
        return read_field(make_step(3, "a"), :size) === 3
    end
    function test_sum()
        return list_fields(make_sum(3)) == "first "
    end
    function make_difference(left::Int, right::Int)
        return () -> left - right
    end
    function test_left()
        return read_field(make_difference(5, 3), :left) === 5
    end
    """

make_step_text(arguments, body) = "function make_step($arguments)\n$body\nend"
make_step_test(names) = "function test_step()\n    return list_fields(make_step(3, \"a\")) == \"$names\"\nend"

@testset "a closure has the names of its variables of now" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = CLOSURE_NAME_PROGRAM), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 4,")
        # The tests that do not pass with the old names, and then with the new names in `test_step`.
        function change(arguments, body, names)
            ask("set"; input = make_step_text(arguments, body))
            before = find_broken_tests(ask("test"))
            ask("set"; input = make_step_test(names))
            return before, find_broken_tests(ask("test"))
        end
        # A new name, a variable less, one more, and one in a `Core.Box` of Julia, whose value ends the run.
        @test change("width::Int, title::String", "return step -> string(title, width, step)", "title width ") == (["test_size", "test_step"], ["test_size"])
        @test change("size::Int, title::String", "return step -> string(size, step)", "size ") == (["test_step"], [])
        @test change("size::Int, title::String", "depth = 1\nreturn step -> string(title, size, step, depth)", "depth size title ") == (["test_step"], [])
        @test change("size::Int, title::String", "size = size + 0\nsize = size + 0\nreturn step -> string(title, size, step)", "size title ") == (["test_size", "test_step"], ["test_size"])
        # Another closure before it takes its number.
        @test change("size::Int, title::String", "other = () -> title\nother()\nreturn step -> string(title, size, step)", "size title ") == ([], [])
        # A local function that uses its own name has a field with it.
        count = "function count(n::Int)::Int\nif n == 0\nreturn size\nend\nreturn count(n - 1)\nend\nreturn count"
        @test change("size::Int, title::String", count, "count size ") == (["test_step"], [])
        @test change("size::Int, title::String", "return step -> string(title, size, step)", "size title ") == (["test_step"], [])
        # Two variables take the names of each other, which changes no code.
        answer = ask("set"; input = "function make_difference(right::Int, left::Int)\n    return () -> right - left\nend")
        @test contains(answer, "\"compiled_count\": 0, \"ran_count\": 1}") && find_broken_tests(answer) == ["test_left"]
    end
end

@testset "a merge, a second start and another compiler give the names of a closure" begin
    mktempdir() do folder
        function find_all_broken(send, branch)
            answer = last(send("test", branch, "--again"))
            @test contains(answer, "\"passed\": ")
            return find_broken_tests(answer)
        end
        with_new_server(folder; seed = 7) do send
            @test first(send("set", "main"; input = CLOSURE_NAME_PROGRAM)) == 0
            foreach(branch -> send("branch", branch, "main"), ("alice", "bob"))
            # Each branch has a test with the names that the other one makes.
            send("set", "alice"; input = "$(make_step_test("depth size title "))\nfunction make_sum(start::Int)\n    return other -> start + other\nend")
            send("set", "bob"; input = make_step_text("size::Int, title::String", "depth = 1\nreturn step -> string(title, size, step, depth)") *
                                       "\nfunction test_sum()\n    return list_fields(make_sum(3)) == \"start \"\nend")
            @test find_all_broken(send, "alice") == find_all_broken(send, "bob") == ["test_step", "test_sum"]
            @test first(send("merge", "alice", "bob")) == 0 && find_all_broken(send, "bob") == []
        end
        for settings in ("", "copy limit=0")
            with_new_server(folder; seed = 8, settings) do send
                @test (find_all_broken(send, "main"), find_all_broken(send, "alice"), find_all_broken(send, "bob")) == ([], ["test_step", "test_sum"], [])
                send("set", "main"; input = make_step_text("width::Int, title::String", "return step -> string(title, width, step)"))
                @test find_all_broken(send, "main") == ["test_size", "test_step"]
                send("set", "main"; input = make_step_text("size::Int, title::String", "return step -> string(title, size, step)"))
                @test find_all_broken(send, "main") == []
            end
        end
    end
end

@testset "an instance and an executable find the fields" begin
    mktempdir() do folder
        with_new_server(folder) do send
            @test first(send("set", "main"; input = FIELD_STORE_PROGRAM)) == 0
            ask_json(send, "start", "main", "a")
            describe(answer) = get(answer, "value", get(answer, "reason", answer))
            evaluate(codes...) = [describe(ask_json(send, "evaluate", "a", code)) for code in codes]
            # The code of the first request names no field, and the values of the instance get the names from the store.
            evaluate("box = Any[Box(2, 3)][1]", "counter = Any[Counter(4, 5)][1]")
            @test evaluate("getfield(box, :size)", "getfield(box, Symbol(\"weight\"))", "fieldnames(typeof(box))", "fieldcount(typeof(counter))", "isdefined(box, :depth)",
                           "setfield!(counter, :step, 6)", "counter", "getfield(counter, Symbol(\"pace\"))", "setfield!(Any[box][1], :size, 1)", "fieldtype(typeof(box), :weight)",
                           "setfield!(counter, Symbol(\"step\"), 6.5)", "getfield(box, 2)", "getfield(counter, 3)", "isdefined(counter, 2)") ==
                  ["2", "3", "(:size, :weight)", "2", "false", "6", "Counter(4, 6)", "a value of Counter has no field pace",
                   "Box is no `mutable struct`, so `setfield!` can not change its fields", "Int64", "TypeError(:setfield!, \"\", Int64, 6.5)",
                   "3", "a value of Counter has no field 3", "true"]
            send("rename", "main", "Box.size", "width")
            send("rename", "main", "Counter.step", "pace")
            @test evaluate("fieldnames(typeof(box))") == ["(:size, :weight)"]
            @test ask_json(send, "update", "a")["code"] == 0
            @test evaluate("fieldnames(typeof(box))", "getfield(box, :width)", "getfield(box, Symbol(\"size\"))", "setfield!(counter, Symbol(\"pace\"), 7)", "counter") ==
                  ["(:width, :weight)", "2", "a value of Box has no field size", "7", "Counter(4, 7)"]
            @test first(send("set", "main"; input = """
                function find_all(arguments::Vector{String})::Int
                    counter = Counter(1, 2)
                    for value in Any[Box(3, 4), counter]
                        if hasfield(typeof(value), Symbol(arguments[1]))
                            return getfield(value, Symbol(arguments[1]))::Int
                        end
                    end
                    setfield!(counter, Symbol(arguments[2]), 50)
                    return counter.pace + ncodeunits(list_names(typeof(Any[counter][1])))
                end
                """)) == 0
            path = joinpath(folder, "find-all")
            @test first(send("build", "main", "find_all(Vector{String})", path)) == 0
            run_file(arguments...) = (errors = IOBuffer(); process = run(pipeline(ignorestatus(`$path $arguments`); stderr = errors)); (process.exitcode, String(take!(errors))))
            @test run_file("width") == (3, "") && run_file("pace") == (2, "")
            @test run_file("none", "pace") == (50 + ncodeunits("total pace "), "")
            @test first(run_file("none", "none")) == 1 && startswith(last(run_file("none", "none")), "find-all: a value of Counter has no field none")
            # A new name can give a struct two fields of one name. Then the name says nothing, so each of these functions ends the run but `fieldcount`.
            send("rename", "main", "Box.weight", "width")
            @test ask_json(send, "update", "a")["code"] == 0
            @test evaluate("getfield(box, Symbol(\"width\"))", "hasfield(typeof(box), Symbol(\"width\"))", "isdefined(box, Symbol(\"width\"))", "fieldnames(typeof(box))",
                           "hasfield(typeof(box), Symbol(\"weight\"))", "fieldcount(typeof(box))") == [fill("Box has more than one field width", 4); "false"; "2"]
            send("stop", "a")
        end
    end
end

@testset "an instance and an executable use an own `getproperty`" begin
    mktempdir() do folder
        with_new_server(folder) do send
            @test first(send("set", "main"; input = OWN_PROPERTY_STORE_PROGRAM)) == 0
            ask_json(send, "start", "main", "a")
            describe(answer) = get(answer, "value", get(answer, "errors", answer))
            evaluate(codes...) = [describe(ask_json(send, "evaluate", "a", code)) for code in codes]
            @test evaluate("document = Document(Cell(\"a\"), Cell(1))", "document.title", "document.size = 7", "document.size", "setproperty!(document, :size, 8)",
                           "getproperty(document, Symbol(\"size\"))", "document") == ["Document(Cell(\"a\"), Cell(1))", "\"a\"", "7", "7", "8", "8", "Document(Cell(\"a\"), Cell(8))"]
            @test only(only(evaluate("document.depth")))["message"] == "Document has no field depth, and its `getproperty` always throws for this name"
            # A new method and a new name reach the instance.
            send("set", "main"; input = "function Base.getproperty(document::Document, name::Symbol)\n    return string(getfield(document, name)[])\nend\n")
            @test ask_json(send, "update", "a")["code"] == 0 && evaluate("document.title", "document.size") == ["\"a\"", "\"8\""]
            send("rename", "main", "Document.size", "height")
            @test ask_json(send, "update", "a")["code"] == 0 && evaluate("document.height") == ["\"8\""]
            # An open use reads a plain field, until its struct gets an own method.
            @test evaluate("label = Any[Label(4)][1]", "label.size") == ["Label(4)", "4"]
            send("set", "main"; input = "function Base.getproperty(label::Label, name::Symbol)\n    return 5\nend\n")
            @test ask_json(send, "update", "a")["code"] == 0
            @test evaluate("label.size", "getproperty(Any[label][1], Symbol(\"none\"))") == ["5", "5"]
            send("stop", "a")
            @test first(send("set", "main"; input = """
                function find_size(arguments::Vector{String})::Int
                    document = Document(Cell("abc"), Cell(1))
                    document.height = arguments[1]
                    return ncodeunits(document.height::String) + ncodeunits(document.title::String) + ncodeunits(Any[document][1].title::String)
                end
                """)) == 0
            path = joinpath(folder, "find-size")
            @test first(send("build", "main", "find_size(Vector{String})", path)) == 0
            @test run(ignorestatus(`$path abcd`)).exitcode == 10
        end
    end
end

const BRACES_PROGRAM = """
    struct Card
        size::Int
    end
    struct Holder{T}
        value::T
    end
    function hide(value)::Any
        return value
    end
    """

@testset "an instance finds a field after an edit took away a struct that stood in braces" begin
    mktempdir() do folder
        with_new_server(folder) do send
            function evaluate(name, code)
                ask_json(send, "start", "main", name)
                return get(ask_json(send, "evaluate", name, code), "value", "no value")
            end
            @test first(send("set", "main"; input = BRACES_PROGRAM)) == 0
            @test evaluate("a", "hide(Holder{Card}(Card(1))).value.size") == "1"
            @test first(send("delete", "main", "Card")) == 0
            @test evaluate("b", "hide(Holder{Int}(2)).value") == "2"
            # This is another struct. The store still knows the type with the old one.
            @test first(send("set", "main"; input = "struct Card\n    size::Int\nend\n")) == 0
            @test evaluate("c", "hide(Holder{Card}(Card(3))).value.size") == "3"
        end
    end
end

# Structs whose own methods hand a name on: `Barrier` to a value of an open type, `Frame` to a `Label` in a function with the name as its argument, and `Wrapper` over a `Frame`. `Closed` hands no name on, and `Mixed` only
# each name but `size`.
const HANDED_NAME_PROGRAM = """
    abstract type Item end
    struct Label <: Item
        size::Int
        width::Int
    end
    struct Icon
        size::Int
    end
    struct Barrier <: Item
        inner::Any
        depth::Int
    end
    function Base.getproperty(barrier::Barrier, name::Symbol)
        if hasfield(Barrier, name)
            return getfield(barrier, name)
        end
        return getproperty(getfield(barrier, :inner), name)
    end
    function Base.propertynames(barrier::Barrier)
        names = Symbol[]
        for name in propertynames(getfield(barrier, :inner))
            push!(names, name)
        end
        return names
    end
    struct Frame
        label::Label
    end
    function find_value(label::Label, name::Symbol)
        return getproperty(label, name)
    end
    function Base.getproperty(frame::Frame, name::Symbol)::Any
        if name === :label
            return getfield(frame, :label)
        end
        return find_value(getfield(frame, :label), name)
    end
    struct Wrapper
        frame::Frame
    end
    function Base.getproperty(wrapper::Wrapper, name::Symbol)
        return getproperty(getfield(wrapper, :frame), name)
    end
    function Base.hasproperty(wrapper::Wrapper, name::Symbol)
        return hasproperty(getfield(getfield(wrapper, :frame), :label), name)
    end
    struct Closed
        label::Label
    end
    function Base.getproperty(closed::Closed, name::Symbol)
        return string("the name ", name)
    end
    struct Mixed
        label::Label
    end
    function Base.getproperty(mixed::Mixed, name::Symbol)
        if name === :size
            return 0
        end
        return getproperty(getfield(mixed, :label), name)
    end
    function get_barrier_size(barrier::Barrier)
        return barrier.size
    end
    function get_frame_size(frame::Frame)
        return frame.size
    end
    function get_wrapper_size(wrapper::Wrapper)
        return getproperty(wrapper, :size)
    end
    function get_closed_size(closed::Closed)
        return closed.size
    end
    function get_mixed_size(mixed::Mixed)
        return mixed.size
    end
    function get_mixed_width(mixed::Mixed)
        return mixed.width
    end
    function has_barrier_size(barrier::Barrier)
        return hasproperty(barrier, :size)
    end
    function has_wrapper_size(wrapper::Wrapper)
        return hasproperty(wrapper, :size)
    end
    # A `Frame` has no list of its own, so `hasproperty` finds only its field, and `hasfield` never asks an own method.
    function has_no_size(frame::Frame, barrier::Barrier)
        return hasproperty(frame, :size) || hasfield(typeof(barrier), :size) || isdefined(barrier, :size)
    end
    function test_sizes()
        label = Label(1, 2)
        return get_barrier_size(Barrier(label, 3)) + get_frame_size(Frame(label)) + get_wrapper_size(Wrapper(Frame(label))) == 3
    end
    """

@testset "the uses of a name that a struct hands on" begin
    with_both_servers() do ask
        ask("set"; input = HANDED_NAME_PROGRAM)
        find_slots(reference) = first.(find_listed_uses(ask("uses", reference), "open_uses"))
        @test find_slots("Label.size") == ["get_barrier_size(Barrier)", "get_frame_size(Frame)", "get_wrapper_size(Wrapper)", "has_barrier_size(Barrier)", "has_wrapper_size(Wrapper)"]
        # The open value in a `Barrier` can be an `Icon`, and the other structs have a `Label`.
        @test find_slots("Icon.size") == ["get_barrier_size(Barrier)", "has_barrier_size(Barrier)"]
        @test find_slots("Label.width") == ["get_mixed_width(Mixed)"]
        # A struct without this field can still say what the name means, and a `Barrier` can hold such a value too.
        @test find_slots("Closed.size") == ["get_barrier_size(Barrier)", "get_closed_size(Closed)", "has_barrier_size(Barrier)"]
        # The same methods with a type parameter hand the same names on, and a use whose object has a type parameter counts too.
        parameter_methods = """
            function Base.getproperty(barrier::T, name::Symbol) where {T<:Barrier}
                if hasfield(Barrier, name)
                    return getfield(barrier, name)
                end
                return getproperty(getfield(barrier, :inner), name)
            end
            function Base.getproperty(wrapper::T, name::Symbol) where {T<:Wrapper}
                return getproperty(getfield(wrapper, :frame), name)
            end
            function get_exact_size(value::T)::Any where {T<:Item}
                return value.size
            end
            """
        ask("delete", "getproperty(Barrier, Symbol)"), ask("delete", "getproperty(Wrapper, Symbol)")
        @test contains(ask("set"; input = parameter_methods), "\"errors\": []")
        @test find_slots("Label.size") == ["get_barrier_size(Barrier)", "get_frame_size(Frame)", "get_wrapper_size(Wrapper)", "has_barrier_size(Barrier)", "has_wrapper_size(Wrapper)", "get_exact_size(Item)"]
        @test find_slots("Icon.size") == ["get_barrier_size(Barrier)", "has_barrier_size(Barrier)", "get_exact_size(Item)"]
        @test find_slots("Label.width") == ["get_mixed_width(Mixed)"]
        ask("delete", "get_exact_size")
        answer = ask("rename", "Icon.size", "height")
        @test contains(answer, "\"open_uses\": [{\"field\": \"Icon.size\", \"definitions\": [{\"slot\": \"get_barrier_size(Barrier)\", \"lines\": [\"return barrier.size\"], \"tests\": 0}, ")
        # The text of each use still has the name from before, and the compiler finds the two uses whose struct it knows.
        answer = ask("rename", "Label.size", "height")
        @test contains(answer, "\"slot\": \"get_barrier_size(Barrier)\"") && contains(answer, "\"test\": \"test_sizes()\"")
        @test all(slot -> contains(answer, "\"slot\": \"$slot\""), ("get_frame_size(Frame)", "get_wrapper_size(Wrapper)"))
    end
end

# `hold` promises to change nothing, and only its exact code for a `Vector{Int}` breaks that. Only the code of an own `getproperty` for the name `parts` calls this exact code.
const CODE_ERROR_PROGRAM = """
    abstract type Item end
    abstract type View end
    struct Label <: Item
        size::Int
        parts::Vector{Int}
    end
    struct Sheet <: Item
        size::Int
        parts::Vector{Int}
    end
    function change(items::Vector{Int})
        push!(items, 1)
        return 1
    end
    function change(items::Any)
        return 2
    end
    function hold(items::T)::Int where {T}
        declares(!writes)
        return change(items)
    end
    function Base.getproperty(label::Label, name::Symbol)::Any
        return getfield(label, name)
    end
    function test_size()
        return Label(1, [1]).size == 1
    end
    """

const HOLDING_METHOD = "function Base.getproperty(sheet::Sheet, name::Symbol)::Any\n    return hold(getfield(sheet, name))\nend\n"
const DECLARING_METHOD = "function Base.getproperty(sheet::Sheet, name::Symbol)::Any\n    declares(!writes)\n    return change(getfield(sheet, name))\nend\n"
const KNOWN_USE = "function read_known(sheet::Sheet)\n    return sheet.parts\nend\nfunction test_known()\n    return read_known(Sheet(1, [1])) == 1\nend\n"
const OPEN_USE = "function read_open(item::Item)\n    return item.parts\nend\nfunction test_open()\n    return read_open(Sheet(1, [1])) == 1\nend\n"

@testset "an error that only the code of an own property for one name has is an error of the edit" begin
    find_errors(answer) = [(String(slot), String(message)) for (slot, message) in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"line\": 3, \"message\": \"([^\"]*)\"\}", answer)]
    find_blocked(answer) = [String(test[1]) for test in eachmatch(r"\{\"test\": \"(test_\w+)\(\)\", \"error_in\"", answer)]
    held = [("hold(Any)", "with T = Vector{Int}: change(Vector{Int}) can change items, and the method declares `!writes`")]
    declared = [("getproperty(Sheet, Symbol)", "with .parts of Sheet: change(Vector{Int}) can change sheet, and the method declares `!writes`")]
    with_both_servers() do ask
        # Each answer has the errors, the tests that can not run, and no fault of the server.
        function edit_and_check(errors, blocked, arguments...; input = nothing)
            answer = input === nothing ? ask(arguments...) : ask(arguments...; input)
            @test (find_errors(answer), find_blocked(answer), contains(answer, "fault in the server")) == (errors, blocked, false)
            return answer
        end
        edit_and_check([], [], "set"; input = CODE_ERROR_PROGRAM)
        # A known struct names the code.
        edit_and_check([], [], "set"; input = HOLDING_METHOD)
        edit_and_check(held, ["test_known"], "set"; input = KNOWN_USE)
        edit_and_check(declared, ["test_known"], "set"; input = DECLARING_METHOD)
        ask("delete", "test_known"), edit_and_check([], [], "delete", "read_known")
        # An open use selects it in the run. No call names it, and the use stays as it is when the own method comes later.
        ask("delete", "getproperty(Sheet, Symbol)")
        edit_and_check([], [], "set"; input = OPEN_USE)
        for (method, errors) in ((HOLDING_METHOD, held), (DECLARING_METHOD, declared))
            answer = edit_and_check(errors, ["test_open"], "set"; input = method)
            @test contains(answer, "\"blocked_count\": 2,") && find_blocked(ask("test")) == ["test_open"]
            @test contains(ask("explain", "test_open()"), "test_open() can not run, because $(only(first.(errors))) has an error")
        end
        edit_and_check([], [], "delete", "getproperty(Sheet, Symbol)")
        # A new struct below an abstract type brings the code to an own method that stays as it is.
        edit_and_check([], [], "set"; input = replace(HOLDING_METHOD, "sheet::Sheet" => "view::View", "(sheet," => "(view,") * replace(OPEN_USE, "Item" => "View", "_open" => "_view", r"function test(.|\n)*" => ""))
        edit_and_check(held, [], "set"; input = "struct Panel <: View\n    parts::Vector{Int}\nend\n")
        # The error goes away with the last use that can select the code.
        edit_and_check([], [], "delete", "read_view")
    end
end

# A struct with a type parameter and own methods for its properties, and a function that reads or writes a property of the open type `Table`.
const OPEN_TABLE = """
    mutable struct Table{T}
        rows::T
    end
    """

const TABLE_READS = """
    function Base.getproperty(table::Table, name::Symbol)
        return getfield(table, name)
    end
    function use_rows(table::Table)
        return table.rows
    end
    function test_rows()
        return use_rows(Table(1)) == 1
    end
    """

const TABLE_WRITES = """
    function Base.setproperty!(table::Table, name::Symbol, value)
        return setfield!(table, name, value)
    end
    function use_rows(table::Table)
        table.rows = 2
        return getfield(table, :rows)
    end
    function test_rows()
        return use_rows(Table(1)) == 2
    end
    """

"The messages of the errors of an answer, in the order of their texts."
find_messages(answer) = sort([String(message[1]) for message in eachmatch(r"\"message\": \"([^\"]*)\"", hide_numbers(answer))])

"Check the edits that take `Table` away in one server. `ask` sends a command for the branch `main` and returns the text of the answer."
function check_missing_table(ask)
    set_text(text) = ask("set", "--whole"; input = "# group main.gl\n\n" * text)
    missing_type = ["there is no function or struct Table", "there is no type Table", "there is no type Table"]
    for (uses, open_errors) in (TABLE_READS => ["Table has no method"],
                                TABLE_WRITES => ["Table has no method", "a value of Table can be no struct with a field rows"])
        edits = [() -> ask("delete", "Table") => fill("Tableₙ was deleted", 3), () -> set_text(uses) => missing_type,
                 () -> set_text("abstract type Table{T} end\n" * uses) => open_errors]
        for edit! in edits
            answer = set_text(OPEN_TABLE * uses)
            @test isempty(find_messages(answer)) && contains(answer, "\"passed\": 1")
            answer, messages = edit!()
            @test (find_messages(answer), contains(answer, "fault in the server")) == (messages, false)
        end
    end
end

@testset "a struct with a type parameter and own methods for its properties can go away" begin
    # The two rows of a name whose thing goes away and comes back stand in the order of their long numbers, which is another one in each server.
    with_server(server -> check_missing_table((command, arguments...; input = "") -> ask_server(server, command, "main", arguments...; input).text))
    with_new_server(send -> check_missing_table((command, arguments...; input = "") -> last(send(command, "main", arguments...; input))), mktempdir())
end

# A struct whose own property methods hand the name on to the struct of its first field, and a function that uses its second field.
const OUTER_LABEL = "mutable struct Outer\n    inner::Inner\n    label::Int\nend\n"

const LABEL_READS = """
    function Base.getproperty(outer::Outer, name::Symbol)
        if name === :size
            return getfield(getfield(outer, :inner), name)
        end
        return getfield(outer, name)
    end
    function use_label(outer::Outer)
        return outer.label
    end
    function test_label()
        return use_label(Outer(Inner(1), 2)) == 2
    end
    """

const LABEL_WRITES = """
    function Base.setproperty!(outer::Outer, name::Symbol, value)
        if name === :size
            return setfield!(getfield(outer, :inner), name, value)
        end
        return setfield!(outer, name, value)
    end
    function use_label(outer::Outer)
        outer.label = 3
        return getfield(outer, 2)
    end
    function test_label()
        return use_label(Outer(Inner(1), 2)) == 3
    end
    """

@testset "a field that an own method for the properties hands on can go away" begin
    lost_field = replace(OUTER_LABEL, "    label::Int\n" => "")
    new_name = replace(OUTER_LABEL, "label" => "title")
    lost_errors = ["Outer has 1 fields, it gets 2 values", "Outer has no field labelₙ"]
    for (uses, new, messages) in [(LABEL_READS, lost_field, [lost_errors; "the result of getproperty(Outer, Symbol) is Int, getfield gives Inner, so its type is Any; write `::Any` behind its arguments"]),
                                  (LABEL_READS, new_name, ["Outer has no field labelₙ"]),
                                  (LABEL_WRITES, lost_field, ["Outer has 1 fields, it gets 2 values", "Outer has no field 2", "Outer has no field labelₙ"]),
                                  (LABEL_WRITES, new_name, ["Outer has no field labelₙ"])]
        with_both_servers() do ask
            answer = ask("set"; input = "mutable struct Inner\n    size::Int\nend\n" * OUTER_LABEL * uses)
            @test isempty(find_messages(answer)) && contains(answer, "\"passed\": 1")
            @test find_messages(ask("set"; input = new)) == messages
        end
    end
end

# A struct type without its type parameters. The tests ask for the fields of `Case`, and no value of a test has a type with this name.
const OPEN_STRUCT_STORE_PROGRAM = """
    abstract type Shape end
    struct Ring <: Shape
        size::Int
    end
    struct Case{T<:Shape}
        content::T
        count::Int
    end
    struct Pack{T}
        value::T
    end
    function hide(type::Type)::Any
        return type
    end
    function list_types(type::Type)
        text = ""
        for name in fieldnames(type)
            text = string(text, name, " ", fieldtype(type, name), " ")
        end
        return text
    end
    function has_content(type::Type)
        return hasfield(type, :content)
    end
    function test_known()
        return hasfield(Case, :content) && fieldtype(Case, :content) === Shape && fieldcount(Case) == 2
    end
    function test_types()
        return list_types(hide(Case)) == "content Shape count Int64 "
    end
    function test_content()
        return has_content(hide(Case)) && !has_content(hide(Pack))
    end
    function test_pack()
        return list_types(hide(Pack)) == "value Any "
    end
    function show_types(arguments::Vector{String})::Int
        text = list_types(hide(Case))
        for name in arguments
            text = string(text, hasfield(hide(Case)::Type, Symbol(name)), " ")
        end
        println(text)
        return 0
    end
    """

@testset "an edit of a struct with type parameters runs the tests that asked for the fields of its name" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = OPEN_STRUCT_STORE_PROGRAM), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 4,")
        find_ran_count(answer) = parse(Int, match(r"\"ran_count\": (\d+)", answer)[1])
        change(text) = (answer = ask("set"; input = text); (find_ran_count(answer), find_broken_tests(ask("test"))))
        # The symbols beside `Case` are uses of the field.
        answer = ask("rename", "Case.content", "shape")
        @test (find_ran_count(answer), find_broken_tests(ask("test"))) == (2, ["test_content", "test_types"])
        @test contains(ask("show", "test_known"), "hasfield(Case, :shape) && fieldtype(Case, :shape) === Shape")
        @test contains(ask("uses", "Case.shape"), "hasfield(Case, :shape)")
        ask("rename", "Case.shape", "content")
        @test find_broken_tests(ask("test")) == []
        # The type of a field, the limit of a type parameter, and the number of the fields.
        @test change("struct Case{T<:Shape}\n    content::T\n    count::String\nend\n")[2] == ["test_types"]
        @test change("struct Case{T}\n    content::T\n    count::Int\nend\n")[2] == ["test_known", "test_types"]
        @test change("struct Case{T<:Shape}\n    content::T\nend\n")[2] == ["test_known", "test_types"]
        @test change("struct Case{T<:Shape}\n    content::T\n    count::Int\nend\n")[2] == []
        # A struct that the tests of `Case` do not ask for.
        @test change("struct Pack{T}\n    value::T\n    count::Int\nend\n") == (1, ["test_pack"])
        # The struct loses its type parameter.
        @test change("struct Case\n    content::Shape\n    count::Int\nend\n")[2] == ["test_pack"]
        # The use holds the number of a field that is gone.
        @test contains(ask("set"; input = "struct Case{T<:Shape}\n    count::Int\n    other::T\nend\n"), "Case has no field content")
    end
end

@testset "an instance and an executable find the fields of a struct type without its type parameters" begin
    mktempdir() do folder
        with_new_server(folder) do send
            @test first(send("set", "main"; input = OPEN_STRUCT_STORE_PROGRAM)) == 0
            ask_json(send, "start", "main", "a")
            describe(answer) = get(answer, "value", get(answer, "reason", get(answer, "errors", answer)))
            evaluate(codes...) = [describe(ask_json(send, "evaluate", "a", code)) for code in codes]
            @test evaluate("kept = hide(Case)", "list_types(kept)", "fieldnames(hide(kept)::Type)", "fieldtype(Case, :content)", "fieldcount(Pack)") ==
                  ["Case", "\"content Shape count Int64 \"", "(:content, :count)", "Shape", "1"]
            path = joinpath(folder, "show-types")
            @test first(send("build", "main", "show_types(Vector{String})", path)) == 0
            @test read(`$path content none`, String) == "content Shape count Int64 true false \n"
            send("rename", "main", "Case.content", "shape")
            send("set", "main"; input = "struct Case{T}\n    shape::T\n    count::Vector{T}\n    more::String\nend\n")
            @test ask_json(send, "update", "a")["code"] == 0
            @test evaluate("list_types(kept)", "fieldcount(hide(kept)::Type)", "hasfield(hide(kept)::Type, Symbol(\"content\"))") == ["\"shape Any count Vector more String \"", "3", "false"]
            @test first(send("build", "main", "show_types(Vector{String})", path)) == 0
            @test read(`$path content shape`, String) == "shape Any count Vector more String false true \n"
            send("stop", "a")
        end
    end
end
