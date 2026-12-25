# A union as a value: `Union{Nothing,Int}` has the type `Union`. Each call is compared with stock Julia, with the union in the text and with the union as a value that only the run knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const UNION_VALUES = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Box{T}
        value::T
    end
    mutable struct Sheet
        label::Union{Nothing,Label}
        size::Int
    end
    struct Kinds
        type::Union
        any_type::Type
    end
    const Maybe = Union{Nothing,Int}
    function hide(value::Any)::Any
        return value
    end
    function pick(::DataType)
        return "data"
    end
    function pick(::Union)
        return "a union"
    end
    function pick(::UnionAll)
        return "a type for many"
    end
    function pick(::Type{Union{Nothing,Item}})
        return "nothing or an item"
    end
    function name(::Type{<:Union{Nothing,Int}})
        return "nothing or a number"
    end
    function name(::Type{<:Item})
        return "an item"
    end
    function name(::Type)
        return "a type"
    end
    function get_itself(::Type{T}) where {T}
        return T
    end
    function show_itself(::Type{T}) where {T}
        return string(T <: Union{Nothing,Int}, " ", Nothing <: T, isabstracttype(T))
    end
    function get_maybe(::Type{T}) where {T}
        return Union{Nothing,T}
    end
    function add_item(::Type{T}) where {T}
        return Union{Item,T}
    end
    function describe_maybe(::Type{T}) where {T}
        type = Union{Nothing,T}
        return string(type, typeof(type), type === Maybe, type <: Maybe, Int <: Union{Nothing,T}, pick(Union{Nothing,T}))
    end
    # The constructors of the documents of the editor check each field against its declared type in this way.
    function fits_field(value::T, name::Symbol, ::Type{D}) where {T,D}
        if T <: D
            return string(name, " fits")
        end
        return string(name, " does not fit")
    end
    function check_field(value, type::Type{T}) where {T}
        return value isa T
    end
    function take_data(type::DataType)
        return "data"
    end
    function catch_call(run)
        try
            return run()
        catch exception
            return string(typeof(exception))
        end
    end
    function ask(type::Type)
        return string(type, " ", typeof(type), " ", isabstracttype(type), isconcretetype(type), isstructtype(type), ismutabletype(type), isbitstype(type))
    end
    function compare(type::Type, other::Type)
        return string(type === other, type == other, type <: other, other <: type)
    end
    function test_value(value, type::Type)
        return typeof(value) <: type
    end
    function count_types(types::Vector{Union})
        found = 0
        for type in types
            if type === Maybe
                found = found + 1
            end
        end
        return string(found, length(types))
    end
    function get_type(is_open::Bool)::Type
        if is_open
            return Union{Nothing,Int}
        end
        return Int
    end
    """

const UNION_NAMES = ["Union{Nothing,Int}", "Union{Int,Nothing}", "Maybe", "Union{Int,String}", "Union{String,Int}", "Union{Nothing,Item}", "Union{Label,Sheet,Nothing}", "Union{Box,Nothing}", "Union{Box{Int},String}",
                     "Union{Nothing,Vector{Int}}", "Union{Symbol,DataType}", "Union{Int}", "Union", "Int", "Label", "Nothing", "Box"]

@testset "a union is a value" begin
    questions = ["pick(#)", "name(#)", "typeof(#)", "string(#)", "ask(#)", "# isa DataType", "# isa UnionAll", "# isa Union", "# isa Type", "ismutable(#)", "isbits(#)", "Any[#, 1]", "Type[#, Int]",
                 "(#, 1)", "hash(#) == hash(hide(#))", "# === hide(#)", "test_value(1, #)", "test_value(nothing, #)", "test_value(Label(1), #)", "test_value([1], #)", "test_value(Box(1), #)",
                 "check_field(1, #)", "check_field(nothing, #)", "check_field(Label(1), #)", "get_itself(#)", "show_itself(#)", "get_maybe(#)", "typeof(get_maybe(#))", "describe_maybe(#)",
                 "fits_field(1, :size, #)", "fits_field(hide(nothing), :label, #)", "fits_field(hide(Label(1)), :label, #)"]
    is_refused(question, value) = startswith(value, "hide") && (question == "get_itself(#)" || startswith(question, "fits_field")) && !(value in ["hide(Int)", "hide(Label)", "hide(Nothing)", "hide(Union{Int})", "hide(Union)"])
    calls = [replace(question, "#" => value) for question in questions for name in UNION_NAMES for value in (name, "hide($name)") if !is_refused(question, value)]
    append!(calls, ["$question($value)" for question in ("isabstracttype", "isconcretetype", "isstructtype", "ismutabletype", "isbitstype") for name in UNION_NAMES for value in (name, "hide($name)::Type")])
    append!(calls, ["catch_call(() -> take_data(hide($name)))" for name in UNION_NAMES])
    append!(calls, ["compare($name, $other)" for name in UNION_NAMES for other in UNION_NAMES])
    append!(calls, ["count_types([Maybe, Union{Int,String}])", "count_types(Union[Maybe, hide(Maybe), Union{Int,String}])", "typeof([Maybe])", "typeof(Type[Maybe, Int])",
                    "Kinds(Maybe, Maybe)", "Kinds(hide(Maybe), hide(Int)).type === Maybe", "catch_call(() -> Kinds(hide(Int), Int))", "catch_call(() -> DataType[hide(Maybe)])",
                    "fieldtype(Sheet, :label)", "fieldtype(hide(Sheet)::Type, :label)", "typeof(fieldtype(Sheet, :label))", "typeof(fieldtype(hide(Sheet)::Type, :label))",
                    "hasfield(Maybe, :value)", "hasfield(hide(Maybe)::Type, :value)", "catch_call(() -> fieldcount(hide(Maybe)::Type))", "get_type(true)", "get_type(false)", "typeof(get_type(true))",
                    "Union <: Type", "Union <: DataType", "typeof(Union)", "Maybe <: Union{Nothing,Integer}", "Int <: Maybe", "typeof(Box(Maybe))", "typeof((Maybe, 1))", "Box{Union}(Maybe)"])
    @test find_call_differences(UNION_VALUES, ["string($call)" for call in calls]) == []
end

@testset "the text names a union where the language has no answer" begin
    refusals = ["return nameof(Union{Int,String})" => "`nameof` takes no union, as in Julia",
                "return supertype(Union{Int,String})" => "`supertype` takes no union, as in Julia",
                "return supertype(Union)" => "`supertype` takes no Union, because the type above it in Julia is `Type`, which is no value in the language",
                "return Union{Int,Box{<:Item}}" => "the type Union{Box{<:Item},Int} as a value" * Compiler.NOT_CHECKED_YET,
                "return Union{Label,Item}" => "write Item in place of Union{Item,Label} as a value, because Label is below Item",
                "return Tuple{Union{Item,Label},Int}" => "write Item in place of Union{Item,Label} in braces, because Label is below Item",
                "return Union{Int,Integer}" => "write Integer in place of Union{Int,Integer} as a value, because Int is below Integer",
                "return [Union{Int,String}, Int]" => "this array needs Union, Int gives DataType",
                "return DataType[Union{Int,String}]" => "this array needs DataType, Union{Int,String} gives Union"]
    found = [body => [last(error) for error in find_errors(ask_about("$(UNION_VALUES)function run(text::String)\n$body\nend\n"))] for (body, _) in refusals]
    @test found == [body => [message] for (body, message) in refusals]
    read_text = Compiler.read_definitions("function run(text::String)\n    Union = 3\n    return 1\nend\n", Compiler.make_program().names)
    @test read_text.error_messages == ["`Union` is a part of a type, so it can not be a variable"]
end

@testset "the run ends where the language has no answer for a union" begin
    ends = ["nameof(hide(Maybe)::Type)" => "`nameof` takes no union, as in Julia",
            "supertype(hide(Maybe)::Type)" => "`supertype` takes no union, as in Julia",
            "supertype(hide(Union)::Type)" => "`supertype` takes no Union, because the type above it in Julia is `Type`, which is no value in the language",
            "add_item(hide(Label))" => "the type Union{Item, Label}, where Julia leaves out a type that is below another one, is not in the language yet",
            "get_itself(hide(Maybe))" => "a type parameter that only the run knows stands for Union{Nothing, Int64}, which has the type `Union`, and its use as a value is not in the language yet"]
    text, runs = make_call_program(UNION_VALUES, ["string($(first(pair)))" for pair in ends])
    results = run_calls(compile_program(text), runs)
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
end

# Julia leaves out a member of a union that is below another member. This changes no answer of `isa` and no type of a field, and it changes a value and the braces of a type.
const SHORTENED_UNIONS = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Box{T}
        value::T
    end
    struct Holder{T}
        item::Union{Item,T}
    end
    function hide(value::Any)::Any
        return value
    end
    function is_item_or(value, ::Type{T}) where {T}
        return value isa Union{Item,T}
    end
    function is_one_or_many(value, first::T) where {T}
        return value isa Union{Tuple{Vararg{T}},Union{Nothing,Tuple{T}}}
    end
    function is_below(::Type{S}, ::Type{T}) where {S,T}
        return S <: Union{Item,T}
    end
    function hold(item, ::Type{T}) where {T}
        return Holder{T}(item)
    end
    function choose(::Type{Item})
        return "an item"
    end
    function choose(::Type)
        return "a type"
    end
    function choose_item_or(::Type{T}) where {T}
        return choose(Union{Item,T})
    end
    function compare_item_or(::Type{T}) where {T}
        return Union{Item,T} === Item
    end
    function put_into_box(item, ::Type{T}) where {T}
        return Box{Union{Item,T}}(item)
    end
    function put_into_tuple_box(item, ::Type{T}) where {T}
        return Box{Tuple{Union{Item,T},Int}}((item, 1))
    end
    function get_pair_type(::Type{T}) where {T}
        return Tuple{Union{Item,T},Int}
    end
    function is_pair(value, ::Type{T}) where {T}
        return value isa Tuple{Union{Item,T},Int}
    end
    function is_pair_type(::Type{S}, ::Type{T}) where {S,T}
        return S <: Tuple{Union{Item,T},Int}
    end
    function list_items(::Type{T}) where {T}
        return Union{Item,T}[]
    end
    """

@testset "a union with a type below another one" begin
    calls = ["$question(hide($value), hide($type))" for question in ("is_item_or", "hold") for value in ("Label(1)",) for type in ("Label", "Item", "Int", "Nothing")]
    append!(calls, ["is_item_or(hide($value), hide($type))" for value in ("1", "nothing", "\"a\"") for type in ("Label", "Int")])
    append!(calls, ["is_one_or_many(hide($value), hide($first))" for value in ("nothing", "()", "(1,)", "(1, 2)", "(1, \"a\")", "([1],)", "1") for first in ("1", "[1]", "\"a\"")])
    append!(calls, ["is_below(hide($type), hide($other))" for type in ("Label", "Item", "Int") for other in ("Label", "Int")])
    append!(calls, ["$question(hide(Int))" for question in ("choose_item_or", "compare_item_or", "list_items", "get_pair_type")])
    append!(calls, ["is_pair(hide($value), hide($type))" for value in ("(Label(1), 1)", "(1, 1)", "1") for type in ("Label", "Int")])
    append!(calls, ["is_pair_type(hide($type), hide($other))" for type in ("Tuple{Label,Int}", "Tuple{Int,Int}", "Int") for other in ("Label", "Int")])
    append!(calls, ["(Label(1), 1) isa Tuple{Union{Item,Label},Int}", "Tuple{Label,Int} <: Tuple{Union{Item,Label},Int}"])
    append!(calls, ["$question(hide(Label(1)), hide(Int))" for question in ("put_into_box", "put_into_tuple_box")])
    @test find_call_differences(SHORTENED_UNIONS, ["string($call)" for call in calls]) == []
    ends = ["choose_item_or(hide(Label))", "compare_item_or(hide(Label))", "list_items(hide(Label))", "get_pair_type(hide(Label))", "put_into_box(hide(Label(1)), hide(Label))", "put_into_tuple_box(hide(Label(1)), hide(Label))"]
    text, runs = make_call_program(SHORTENED_UNIONS, ["string($call)" for call in ends])
    results = run_calls(compile_program(text), runs)
    @test [call => result.text for (call, result) in zip(ends, results)] ==
          [call => "the type Union{Item, Label}, where Julia leaves out a type that is below another one, is not in the language yet" for call in ends]
    @test all(result -> result.outcome == Giulia.stopped, results)
end
