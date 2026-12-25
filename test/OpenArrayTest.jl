# The array `[value]` with a value whose type only the run knows, in the code of a method without type parameters. Each program is compared with stock Julia.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText", "NewServerUse")

const OPEN_ARRAY_TYPES = ["Int", "Float64", "UInt8", "String", "Nothing", "Symbol", "Char", "Bool", "Label", "Tag", "DataType", "Any", "Item", "Vector{Int}", "Vector{Any}", "Tuple{Int,String}",
                          "Tuple{Int,Int}", "@NamedTuple{a::Int,b::String}", "Tuple{}"]

const OPEN_ARRAY_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    mutable struct Tag <: Item
        text::String
    end
    struct Wrapper
        content::Any
    end
    struct Holder
        items::Vector
    end
    @noinline function hide(value)
        return value
    end
    function name_type(value::Any)::String
    $(join("    if typeof(value) === Vector{$type}\n        return \"$type\"\n    end\n" for type in OPEN_ARRAY_TYPES))
        return "another type"
    end
    function choose(values::Vector{Int})
        return "whole numbers"
    end
    function choose(values::Vector{<:Item})
        return "items"
    end
    function choose(values::Vector)
        return "an array"
    end
    function choose(value)
        return "a value"
    end
    function get_children(wrapper::Wrapper)
        return [wrapper.content]
    end
    function make_item(count::Int)::Item
        if count > 1
            return Tag("tag")
        end
        return Label(count)
    end
    function find_name(count::Int)::Union{Nothing,String}
        if count > 1
            return nothing
        end
        return "name"
    end
    function note!(calls::Vector{Int}, number::Int)::Any
        push!(calls, number)
        return number
    end
    function make_each(make::F, values::Vector{Any})::Vector{Any} where {F}
        made = Any[]
        for value in values
            push!(made, make(value))
        end
        return made
    end
    function make_one(value)
        return [value]
    end
    function make_values(text::String)
        return Any[1, 2.5, UInt8(3), text, nothing, :name, 'c', true, Label(2), Tag(text), Int, [1, 2], Any[1, text], (1, text), (1, 2), (a = 1, b = text), ()]
    end

    function run_types(text::String)
        names = String[]
        for value in make_values(text)
            children = get_children(Wrapper(value))
            push!(names, string(name_type(children), " ", length(children), " ", children[1] === value, " ", choose(children)))
        end
        return join_texts(names, ", ")
    end
    function run_two(text::String)
        names = String[]
        for value in make_values(text)
            push!(names, string(name_type([value, value]), " ", name_type([[value]]), " ", name_type([(value, 1)])))
        end
        return join_texts(names, ", ")
    end
    # Julia changes numbers of different types to one type.
    function run_numbers(text::String)
        numbers = Any[1, 2.5, UInt8(3), true]
        names = String[]
        for value in numbers
            for other in numbers
                values = [value, other]
                push!(names, string(name_type(values), " ", values[1], " ", values[2], " ", name_type([1, value]), " ", name_type([value, 2.5, other])))
            end
        end
        return join_texts(names, ", ")
    end
    function run_limits(text::String)
        names = String[]
        for count in 1:2
            item = make_item(count)
            name = find_name(count)
            push!(names, string(name_type([item]), " ", name_type([item, item]), " ", name_type([name]), " ", choose([item]), " ", choose([name])))
        end
        return join_texts(names, ", ")
    end
    function run_changes(text::String)
        values = [hide(1)]
        push!(values, 2)
        push!(values, hide(3))
        values[1] = 5
        texts = [hide(text)]
        failed = false
        try
            push!(texts, 1)
        catch exception
            failed = exception isa MethodError
        end
        total = 0
        for value in values
            total = total * 10 + value
        end
        other = copy(values)
        push!(other, 1)
        return string(total, " ", failed, " ", length(texts), " ", values == [5, 2, 3], " ", length(values), length(other), " ", pop!(other), " ", values[end])
    end
    function run_uses(text::String)
        held = Holder([hide(text)])
        add = value -> [value, value]
        counts = make_each(value -> [value], Any[1, text])
        list = Any[]
        push!(list, [hide(2)])
        return string(name_type(held.items), " ", name_type(add(1)), " ", name_type(add(text)), " ", name_type(counts[1]), " ", name_type(counts[2]), " ", name_type(list[1]), " ", make_one(text)[1])
    end
    function run_order(text::String)
        calls = Int[]
        values = [note!(calls, 1), note!(calls, 2), note!(calls, 3)]
        return string(name_type(values), " ", calls == [1, 2, 3], " ", values == calls, " ", values === calls)
    end
    function run_tag(text::String)
        tag = Tag(text)
        tags = [hide(tag)]
        tag.text = "changed"
        return string(tags[1].text, " ", tags[1] === tag, " ", [hide(tag)] === tags, " ", [hide(tag)] == tags)
    end
    function run_closure(text::String)
        actions = [hide(() -> ncodeunits(text))]
        return string(length(actions), " ", actions[1]())
    end
    """

const OPEN_ARRAY_CALLS = [name => argument for name in ("run_types", "run_two", "run_numbers", "run_limits", "run_changes", "run_uses", "run_order", "run_tag", "run_closure") for argument in ("", "ab")]

@testset "an array has the type of a value whose type only the run knows" begin
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(OPEN_ARRAY_PROGRAM, OPEN_ARRAY_CALLS; settings...) == []
    end
end

@testset "an array of a value of an open type makes and keeps only what its summary says" begin
    program = ask_about(OPEN_ARRAY_PROGRAM)
    check = start_kept_check!(slot -> Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)), (slot, result) -> list_result_objects(program, slot, result))
    declared_text, _, _ = declare_made_bytes(program, OPEN_ARRAY_PROGRAM)
    @test find_differences(declared_text, OPEN_ARRAY_CALLS; safety_level = 2, change = add_kept_check) == []
    @test unique(check.faults) == []
    @test find_memory_differences(program) == []
end

@testset "the messages and the stop of an array with a value of an open type" begin
    find_messages(head, statement) = find_errors(ask_about("function $head\n    $statement\nend\n"))
    @test find_messages("use(x)", "return [x]") == [] && find_messages("use(x)", "return [x, 1]") == [] && find_messages("use(x::T, y) where {T}", "return [x, y]") == []
    @test find_messages("use(x)", "return [x, 1 + \"a\"]") == [("use(Any)", 2, "`+` needs two numbers, it gets Int and String")]
    text, runs = make_call_program("function count(x)\n    return length([x, \"a\"])\nend\nfunction hide(x)::Any\n    return x\nend\n", ["string(count(hide(\"b\")))", "string(count(hide(1)))"])
    same, different = run_calls(compile_program(text), runs)
    @test same.outcome == Giulia.passed
    @test (different.outcome, different.text) == (Giulia.stopped, "an array of values with different types, whose types only the run knows, is not in the language yet")
end

# The program of an instance can change, so a run there makes no type of its own.
@testset "an array with a value of an open type in an instance" begin
    with_new_server(mktempdir()) do send
        text = """
            struct Wrapper
                content::Any
            end
            function count_children(wrapper::Wrapper)
                return length([wrapper.content])
            end
            function make_numbers()
                return [1, 2]
            end
            function main()
                return nothing
            end
            """
        ask(call) = last(send("evaluate", "work", call))
        @test first(send("set", "main"; input = text)) == 0
        @test first(send("start", "main", "work")) == 0
        # The run knows a type of the program from the first run of a code that names it.
        @test contains(ask("length(make_numbers())"), "\"2\"") && contains(ask("count_children(Wrapper(1))"), "\"1\"")
        @test contains(ask("count_children(Wrapper('a'))"), "a type that no text of the program names, in a run whose program can change, is not in the language yet")
        @test first(send("set", "main"; input = "function make_letters()\n    return ['a']\nend\n")) == 0
        @test first(send("update", "work")) == 0
        @test contains(ask("length(make_letters())"), "\"1\"") && contains(ask("count_children(Wrapper('a'))"), "\"1\"")
    end
end
