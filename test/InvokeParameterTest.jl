# An `invoke` whose method has type parameters that only the run knows, such as `invoke(describe, Tuple{Any}, (value, 2))` for `describe(value::T) where {T}`: the written types select the method,
# and the types of the values give the type parameters. And an `invoke` and a `hasmethod` with a type as a value, as in `invoke(note, Tuple{Type{<:Box},Any}, type, 1)`. Each call is compared
# with stock Julia.

load_helpers("CallComparison", "CaseComparison", "CaseServer", "LanguageRun")

const INVOKED_METHODS = """
    function name_type(type::Any)::String
        return string(type)
    end
    function open_value(value)::Any
        return value
    end
    struct Box{T}
        value::T
    end
    function name_first(a::T, b) where {T}
        return string(name_type(T), " first")
    end
    function name_first(a::T, b::Int) where {T}
        return string(name_type(T), " second")
    end
    function invoke_run(x, y)
        return invoke(name_first, Tuple{Any,typeof(y)}, x, y)
    end
    function invoke_known(x, y::Int)
        return invoke(name_first, Tuple{typeof(x),Any}, x, y)
    end
    function describe(value::T) where {T}
        return name_type(T)
    end
    function use(value)
        return invoke(describe, Tuple{Any}, (value, 2))
    end
    function use_open(value)
        return invoke(describe, Tuple{Any}, value)
    end
    function take_box(box::Box{T}) where {T}
        return name_type(T)
    end
    function take_box(box::Box{Int})
        return "int"
    end
    function use_box(value)
        return invoke(take_box, Tuple{Box}, value)
    end
    function keep(value::T; other = 1) where {T}
        return string(name_type(T), other)
    end
    function use_keyword(value)
        return invoke(keep, Tuple{Any}, value; other = value)
    end
    function use_exact(value::Int)
        return invoke(describe, Tuple{Any}, value)
    end
    function name_parts(pair::Tuple{T,S}) where {T, S}
        return string(name_type(T), " ", name_type(S))
    end
    function use_parts(value)
        return invoke(name_parts, Tuple{Tuple{Any,Any}}, value)
    end
    function use_first(value)
        return invoke(name_parts, Tuple{Tuple{Any,Int}}, (value, 2))
    end
    function name_two(first::T, second::S) where {T, S<:Real}
        return string(name_type(T), " ", name_type(S))
    end
    function name_two(first::Int, second::Int)
        return "two numbers"
    end
    function use_two(first, second)
        return invoke(name_two, Tuple{Any,Real}, first, second)
    end
    function name_list(first::T, list::Vector{T}) where {T}
        return name_type(T)
    end
    function use_list(first, list)
        return invoke(name_list, Tuple{Any,Vector{Any}}, first, list)
    end
    function describe(value::Real)
        return "real"
    end
    function describe(value::T) where {T<:AbstractString}
        return string("text ", name_type(T))
    end
    function use_all(values)
        text = ""
        for value in values
            text = string(text, invoke(describe, Tuple{Any}, value), ";")
        end
        return text
    end
    function use_text(value)
        return invoke(describe, Tuple{AbstractString}, value)
    end
    function make_box(value::T) where {T}
        return Box{T}(value)
    end
    function use_made(value)
        return invoke(make_box, Tuple{Any}, value)
    end
    function name_named(options::T) where {T<:NamedTuple}
        return name_type(T)
    end
    function use_named(value)
        return invoke(name_named, Tuple{NamedTuple}, value)
    end
    function count_down(value::T, count::Int)::String where {T}
        if count == 0
            return name_type(T)
        end
        return invoke(count_down, Tuple{Any,Int}, value, count - 1)
    end
    function make_empty(value::T) where {T}
        return T[]
    end
    function use_empty(value)
        return invoke(make_empty, Tuple{Any}, value)
    end
    function use_union(first, second)
        return invoke(name_two, Tuple{Union{Int,String},Real}, first, second)
    end
    function name_beside(first::T, pair::S) where {T, S}
        return string(name_type(T), " beside ", name_type(S))
    end
    function name_beside(first::Int, pair::Tuple{T,S}) where {T, S}
        return string("a number beside ", name_type(T), " ", name_type(S))
    end
    function use_beside(first, value)
        return invoke(name_beside, Tuple{typeof(first),Tuple{Any,Any}}, first, (value, 2))
    end
    """

# The methods that take a type as a value, as the copy of a list in the editor has them for each kind of cell.
const TYPE_INVOKES = """
    struct Label
        size::Int
    end
    abstract type AbstractKind{T} end
    struct FirstKind{T} <: AbstractKind{T}
        value::T
    end
    struct SecondKind{T} <: AbstractKind{T}
        value::T
    end
    function name_type(type::Any)::String
        return string(type)
    end
    function hide(value)::Any
        return value
    end
    function copy_node(kind::Type{<:AbstractKind}, node::Any, depth::Int)
        return string("kinds ", kind, " ", node, " ", depth)
    end
    function copy_node(kind::Type{FirstKind}, node::Int, depth::Int)
        return string("first ", invoke(copy_node, Tuple{Type{<:AbstractKind},Any,Int}, kind, node, depth + 1))
    end
    function copy_node(kind::Type, node::Any, depth::Int)
        return string("type ", kind, " ", node, " ", depth)
    end
    function ask_kinds(kind, node)
        return invoke(copy_node, Tuple{Type{<:AbstractKind},Any,Int}, kind, node, 1)
    end
    function ask_first(kind, node)
        return invoke(copy_node, Tuple{Type{FirstKind},Int,Int}, kind, node, 1)
    end
    function ask_type(kind, node)
        return invoke(copy_node, Tuple{Type,Any,Int}, kind, node, 1)
    end
    function ask_exact(kind::Type{<:AbstractKind}, node)
        return invoke(copy_node, Tuple{Type{<:AbstractKind},Any,Int}, kind, node, 1)
    end
    function give(::Type{T}, value::Any) where {T}
        return string("T ", name_type(T), " ", value)
    end
    function give(::Type{T}, value::Int) where {T<:AbstractKind}
        return string("kind ", name_type(T), " ", value)
    end
    function give(::Type{Label}, value::Int)
        return string("label ", value)
    end
    function ask_give(kind, value)
        return invoke(give, Tuple{Type{<:AbstractKind},Any}, kind, value)
    end
    function ask_give_label(kind, value)
        return invoke(give, Tuple{Type{Label},Any}, kind, value)
    end
    function ask_give_of(::Type{T}, value) where {T}
        return invoke(give, Tuple{Type{T},Any}, T, value)
    end
    function ask_give_run(kind, value)
        return invoke(give, Tuple{Type{FirstKind},typeof(value)}, kind, value)
    end
    function has_give(value)
        return hasmethod(give, Tuple{Type{Label},typeof(value)})
    end
    function has_give_of(::Type{T}, value) where {T}
        return hasmethod(give, Tuple{Type{T},typeof(value)})
    end
    function take_kind(::Type{<:AbstractKind})
        return 1
    end
    function take_label(::Type{Label})
        return 1
    end
    function take_data(::DataType)
        return 1
    end
    function take_data(::Int)
        return 2
    end
    function has_kind(::Type{T}) where {T}
        return hasmethod(take_kind, Tuple{Type{T}})
    end
    function has_data(::Type{T}) where {T}
        return hasmethod(take_data, Tuple{Type{T}})
    end
    function catch_name(run)
        try
            return run()
        catch exception
            return string(nameof(typeof(exception)))
        end
    end
    """
# The language says that a method with `::DataType` takes a `Type{Label}`, and stock Julia says that no method does. So no call of this list asks it. The general code of an `invoke` with a
# type parameter stops the run, so each call of `ask_give_of` gives it a type and a value that the compiler knows.
const TYPE_INVOKE_CALLS = [
    ["catch_name(() -> $ask($kind, $node))" for ask in ("ask_kinds", "ask_first", "ask_type", "ask_give", "ask_give_label", "ask_give_run")
     for kind in ("FirstKind", "FirstKind{Int}", "hide(FirstKind)", "hide(SecondKind)", "hide(SecondKind{Int})", "Label", "hide(Label)", "hide(Union{Int,String})", "hide(1)", "hide(\"abc\")", "hide(nothing)")
     for node in ("1", "hide(1)", "hide(\"a\")")];
    ["$ask($kind, $node)" for ask in ("ask_exact", "has_give_of") for kind in ("FirstKind", "SecondKind{Int}", "hide(FirstKind)", "hide(SecondKind{Int})") for node in ("1", "hide(\"a\")")];
    ["ask_give_of($kind, $node)" for kind in ("FirstKind", "SecondKind{Int}", "Label", "Vector") for node in ("1", "\"a\"")];
    ["has_give_of($kind, $node)" for kind in ("Label", "Vector", "hide(Label)", "hide(Vector)", "hide(Type)", "hide(Union{Int,String})") for node in ("1", "hide(\"a\")")];
    ["has_kind($kind)" for kind in ("FirstKind", "Label", "hide(Label)", "hide(FirstKind)", "hide(FirstKind{Int})", "hide(AbstractKind)", "hide(Type)")];
    ["has_data($kind)" for kind in ("FirstKind", "hide(FirstKind)", "hide(AbstractKind)", "hide(Type)")];
    ["has_give($node)" for node in ("1", "hide(1)", "hide(\"a\")")];
    ["hasmethod($name, Tuple{$type})" for name in ("take_kind", "take_label", "take_data")
     for type in ("Type{FirstKind}", "Type{FirstKind{Int}}", "Type{<:AbstractKind}", "Type{<:FirstKind}", "Type{Label}", "Type{<:Label}", "Type", "DataType") if name != "take_data" || !(type in ("Type{FirstKind{Int}}", "Type{Label}"))];
    ["hasmethod(copy_node, Tuple{Type{<:Label},Any,Int})", "invoke(give, Tuple{Type{Label},Any}, Label, 1)", "invoke(give, Tuple{Type{<:Any},Any}, Label, 1)", "copy_node(FirstKind, 1, 1)", "copy_node(hide(FirstKind), 1, 1)",
     "invoke(copy_node, Tuple{Type{<:AbstractKind{Int}},Any,Int}, hide(FirstKind{Int}), 1, 1)"]]

@testset "an `invoke` and a `hasmethod` with a type as a value" begin
    @test find_call_differences(TYPE_INVOKES, ["string($call)" for call in TYPE_INVOKE_CALLS]) == []
end

@testset "a type in the `Tuple` of an `invoke` or a `hasmethod` that the language refuses" begin
    limit(user) = "$user with typeof of a value of an open type takes no Type{<:AbstractKind} at another place, because the run compares one type there; write one type, as in `Type{Label}`"
    refusals = ["return invoke(copy_node, Tuple{Type{<:AbstractKind},typeof(value),Int}, FirstKind, value, 1)" => [limit("an invoke")],
                "return hasmethod(copy_node, Tuple{Type{<:AbstractKind},typeof(value),Int})" => [limit("a hasmethod")],
                "return invoke(give, Tuple{Type{Label},Any}, FirstKind, value)" => ["the `invoke` needs Type{Label} here, FirstKind gives Type{FirstKind}"],
                "return invoke(give, Tuple{Type{<:AbstractKind},Any}, 1, value)" => ["the `invoke` needs Type{<:AbstractKind} here, the value gives Int"]]
    found = [body => [last(error) for error in find_errors(ask_about("$(TYPE_INVOKES)function run(value)\n$body\nend\n"))] for (body, _) in refusals]
    @test found == refusals
end
const INVOKES = ["invoke_run(1, 2)", "invoke_run(1, 2.5)", "invoke_run(open_value(\"a\"), open_value(2))", "invoke_known(1, 2)", "invoke_known(open_value(\"a\"), 2)", "use(1)",
                 "use(open_value(1))", "use_open(1)", "use_open(open_value((1, 2)))", "use_box(Box(1))", "use_box(Box(\"a\"))", "use_box(1)", "use_keyword(1)",
                 "use_keyword(open_value(1.5))", "use_exact(1)", "use_parts((1, \"a\"))", "use_parts(open_value((1, open_value(2.5))))", "use_parts((1, 2, 3))", "use_parts(1)",
                 "use_first(1)", "use_first(\"a\")", "use_two(1, 2)", "use_two(\"a\", 2.5)", "use_two((1, \"a\"), 2)", "use_two(1, \"a\")", "use_list(1, Any[1])",
                 "use_all(Any[1, \"a\", 2.5, 1, :a, nothing, (1, 2), (1, \"b\"), Box(1), Box(\"a\"), Int, (a = 1,), (a = \"a\",), Real[1], open_value])", "use_text(\"a\")",
                 "use_text(1)", "use_made(1)", "use_made((1, \"a\"))", "use_made(open_value(Box(2)))", "use_named((a = 1, b = \"a\"))", "use_named((1, 2))",
                 "count_down(open_value(1), 3)", "count_down((1, open_value(\"a\")), 2)", "use_empty(1)", "use_empty((1, \"a\"))",
                 "string(use_open(1), use_open(\"a\"), use_open(1), use_open(\"b\"))",
                 "use_union(1, 2)", "use_union(open_value(\"a\"), 2.5)", "use_union(1.5, 2)", "use_beside(1, \"a\")", "use_beside(open_value(\"a\"), open_value(2.5))"]

@testset "the values of an `invoke` give the type parameters of its method" begin
    names = ["run_$index" for index in eachindex(INVOKES)]
    # The start function of an executable, which prints the text of each call.
    start = "function print_all(arguments::Vector{String})\n" * join("    println($name(\"a\"))\n" for name in names) * "end\n"
    text = INVOKED_METHODS * make_text_functions(["repr($call)" for call in INVOKES]) * start
    with_library_case("InvokedParameters") do send, folder
        result = compare_case(send, text, names)
        @test isempty(result.errors)
        @test [(INVOKES[parse(Int, chopprefix(name, "run_"))], expected, found) for (name, expected, found) in result.differences] == []
        path = joinpath(folder, "print_all")
        @test first(send("build", "main", "print_all(Vector{String})", path; limit = 120)) == 0
        program_module = define_in_julia(text)
        @test readlines(ignorestatus(`$path`)) == [run_in_julia(program_module, name, "a")[2] for name in names]
    end
end

# The functions with an `invoke` stay the same in each program, and the methods that it selects change. So an edit changes whether the compiler knows the method, and whether the method has
# type parameters.
const INVOKING_FUNCTIONS = """
    # group main.gl
    function name_type(type::Any)::String
        return string(type)
    end
    function hide(value)::Any
        return value
    end
    struct Box{T}
        value::T
    end
    function ask_any(value)
        return invoke(pick, Tuple{Any}, value)
    end
    function ask_box(value)
        return invoke(pick, Tuple{Box}, value)
    end
    function ask_pair(value)
        return invoke(pick, Tuple{Tuple{Any,Int}}, value)
    end
    function ask_two(first, second)
        return invoke(join_two, Tuple{Any,Int}, first, second)
    end
    function ask_type(first, second)
        return invoke(join_two, Tuple{Any,typeof(second)}, first, second)
    end
    function note_number(type, value)
        return invoke(note, Tuple{Type{Int},Any}, type, value)
    end
    function note_box(type, value)
        return invoke(note, Tuple{Type{<:Box},Any}, type, value)
    end
    function note_of(::Type{T}, value) where {T}
        return string(hasmethod(note, Tuple{Type{T},typeof(value)}), " ", invoke(note, Tuple{Type{T},Any}, T, value))
    end
    """
const PICKED_METHODS = [
    """
    function pick(value)
        return "each"
    end
    function join_two(first, second)
        return "two"
    end
    function note(type::Type, value)
        return "a type"
    end
    """,
    """
    function pick(value::T) where {T}
        return string("each ", name_type(T))
    end
    function join_two(first::T, second) where {T}
        return string("first ", name_type(T))
    end
    function note(type::Type, value)
        return "a type"
    end
    function note(::Type{Int}, value)
        return "a number"
    end
    """,
    """
    function pick(value::T) where {T}
        return string("each ", name_type(T))
    end
    function pick(box::Box{T}) where {T}
        return string("box ", name_type(T))
    end
    function join_two(first::T, second::S) where {T, S}
        return string("both ", name_type(T), " ", name_type(S))
    end
    function join_two(first::T, second::Int) where {T}
        return string("number ", name_type(T))
    end
    function note(type, value)
        return "each"
    end
    function note(::Type{T}, value) where {T<:Box}
        return string("a box ", name_type(T))
    end
    """,
    """
    function pick(value)
        return "each"
    end
    function pick(box::Box)
        return "box"
    end
    function pick(pair::Tuple{T,S}) where {T, S}
        return string("pair ", name_type(T), " ", name_type(S))
    end
    function join_two(first, second::Int)
        return "number"
    end
    function join_two(first::T, second::T) where {T}
        return string("same ", name_type(T))
    end
    function note(::Type{T}, value) where {T}
        return string("one ", name_type(T))
    end
    function note(::Type{<:Box}, value::Int)
        return "a box with a number"
    end
    """,
    """
    function pick(value::T) where {T}
        return string("each ", name_type(T))
    end
    function pick(pair::Tuple{T,Int}) where {T}
        return string("pair ", name_type(T))
    end
    function pick(pair::Tuple{Int,Int})
        return "numbers"
    end
    function join_two(first::T, second::S) where {T, S<:Real}
        return string("real ", name_type(T), " ", name_type(S))
    end
    function join_two(first::T, second) where {T<:Tuple}
        return string("tuple ", name_type(T))
    end
    function note(type, value)
        return "each"
    end
    """]
const PICKS = ["ask_any(1)", "ask_any(hide((1, \"a\")))", "ask_any(Box(1))", "ask_box(Box(1))", "ask_box(hide(Box(\"a\")))", "ask_box(1)", "ask_pair((1, 2))", "ask_pair(hide((\"a\", 2)))", "ask_pair((1, \"a\"))",
               "ask_two(1, 2)", "ask_two(hide(\"a\"), hide(2))", "ask_two((1, \"a\"), 2)", "ask_two(1, \"a\")", "ask_type(1, 2)", "ask_type(hide(\"a\"), hide(2))", "ask_type(hide((1, 2)), 2.5)", "ask_type(1, \"a\")",
               "note_number(Int, 1)", "note_number(hide(Int), hide(\"a\"))", "note_number(hide(Box), 1)", "note_number(hide(1), 1)", "note_box(Box, 1)", "note_box(hide(Box{Int}), 1)", "note_box(hide(Int), 1)",
               "note_of(Int, 1)", "note_of(Box, 1)", "note_of(Box{Int}, \"a\")"]

# The numbers of `hash` are not those of Julia, so each call compares two of them.
const HASH_METHODS = """
    function hide(value)::Any
        return value
    end
    struct Data
        value::Any
    end
    function Base.:(==)(first::Data, second::Data)::Bool
        return first.value === second.value
    end
    Base.hash(data::Data, seed::UInt64) = invoke(hash, Tuple{Any,UInt64}, data.value, seed)
    struct Name
        text::String
    end
    function Base.:(==)(first::Name, second::Name)::Bool
        return first.text == second.text
    end
    mutable struct Counter
        value::Int
    end
    hash_each(value, seed) = invoke(hash, Tuple{Any,UInt64}, value, seed)
    function hash_same(counter::Counter)
        first = hash_each(counter, UInt64(1))
        counter.value = counter.value + 1
        return first == hash_each(counter, UInt64(1))
    end
    """
const HASH_CALLS = ["hash(Data(1)) == hash(Data(1))", "hash(Data(1)) == hash(Data(1.0))", "hash(Data(\"a\")) == hash(Data(\"a\"))", "hash(Data(1), UInt64(3)) == hash_each(1, UInt64(3))",
                    "hash(Data(1), UInt64(3)) == hash(Data(1), UInt64(4))", "hash_each(1, UInt64(3)) == hash(1, UInt64(3))", "hash_each(hide(\"a\"), UInt64(3)) == hash(objectid(\"a\"), UInt64(3))",
                    "hash_each(Name(\"a\"), UInt64(3)) == hash_each(hide(Name(\"a\")), UInt64(3))", "hash_each(Name(\"a\"), UInt64(3)) == hash_each(Name(\"b\"), UInt64(3))",
                    "hash_same(Counter(1))", "hash_each(Counter(1), UInt64(1)) == hash_each(Counter(1), UInt64(1))", "hash_each(Data, UInt64(1)) == hash_each(hide(Data), UInt64(1))"]

@testset "an `invoke` of the method of `hash` for each value" begin
    @test find_call_differences(HASH_METHODS, ["string($call)" for call in HASH_CALLS]) == []
    for (body, message) in ["return invoke(hash, Tuple{Int,UInt64}, 1, seed)" => "a function as a value is not in the language", "return invoke(hash, Tuple{Any,UInt64}, 1)" => "a function as a value is not in the language"]
        reading = Compiler.read_definitions("function run(seed::UInt64)\n$body\nend\n", Compiler.make_program().names)
        @test contains(only(reading.error_messages), message)
    end
end

# Each pair of two programs comes one time, the first directly before the second.
@testset "an edit of the methods of an `invoke`" begin
    calls = make_text_functions(PICKS)
    with_case("EditedInvokes") do send, _
        for version in [1, 2, 1, 3, 1, 4, 1, 5, 2, 3, 2, 4, 2, 5, 3, 4, 3, 5, 4, 5, 1]
            result = compare_case(send, INVOKING_FUNCTIONS * PICKED_METHODS[version] * calls, ["run_$index" for index in eachindex(PICKS)]; options = ["--whole", "--all"])
            @test isempty(result.errors)
            @test [(version, PICKS[parse(Int, chopprefix(name, "run_"))], expected, found) for (name, expected, found) in result.differences] == []
        end
    end
end
