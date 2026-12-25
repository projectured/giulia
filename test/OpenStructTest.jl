# A struct type without its type parameters as a value: `Box` for each `Box{T}`, an abstract type such as `AbstractBox`, and `Vector`. Each call is compared with stock Julia, with the type in the
# text and with the type as a value that only the run knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const OPEN_STRUCTS = """
    abstract type Item end
    abstract type AbstractBox{T} end
    abstract type AbstractPair{S,T} end
    struct Label <: Item
        size::Int
    end
    struct Box{T} <: AbstractBox{T}
        value::T
    end
    mutable struct Cell{T<:Item} <: Item
        value::T
        count::Int
    end
    struct Two{T,S} <: AbstractPair{S,T}
        first::T
        second::S
    end
    struct Fixed{K} <: AbstractBox{Int}
        size::Int
    end
    struct Kinds
        type::UnionAll
        any_type::Type
    end
    const Bin = Box
    function hide(value::Any)::Any
        return value
    end
    function pick(::DataType)
        return "data"
    end
    function pick(::UnionAll)
        return "a type for many"
    end
    function pick(::Type{Box})
        return "the box"
    end
    function name(::Type{<:AbstractBox})
        return "a box"
    end
    function name(::Type{<:AbstractPair})
        return "a pair"
    end
    function name(::Type{<:Item})
        return "an item"
    end
    function name(::Type)
        return "a type"
    end
    function get_kind(::Type{<:Cell})
        return Cell
    end
    function get_kind(::Type{Box{T}}) where {T}
        return Box
    end
    function get_kind(::Type)
        return Vector
    end
    function get_itself(::Type{T}) where {T}
        return T
    end
    function get_element(::Vector{T}) where {T}
        return T
    end
    function make_open_boxes(::T) where {T}
        return Box{<:T}[]
    end
    function show_itself(::Type{T}) where {T}
        return string(T <: AbstractBox, " ", nameof(T), isabstracttype(T))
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
        return string(type, " ", typeof(type), " ", nameof(type), isabstracttype(type), isconcretetype(type), isstructtype(type), ismutabletype(type), isbitstype(type))
    end
    function compare(type::Type, other::Type)
        return string(type === other, type == other, type <: other, other <: type)
    end
    function compare_boxes(type::Type)
        return string(type === Box, type <: Box, type <: AbstractBox, type <: Item, Box <: type, Box{Int} <: type, Cell{Label} <: type, type === Vector, Vector{Int} <: type)
    end
    function test_value(value, type::Type)
        return typeof(value) <: type
    end
    function count_types(types::Vector{UnionAll})
        found = 0
        for type in types
            if type === Box
                found = found + 1
            end
        end
        return string(found, length(types))
    end
    """

const OPEN_STRUCT_NAMES = ["Box", "AbstractBox", "AbstractPair", "Cell", "Two", "Fixed", "Vector", "NamedTuple", "Bin", "Label", "Box{Int}", "Item"]

@testset "a struct type without its type parameters is a value" begin
    questions = ["pick(#)", "name(#)", "typeof(#)", "string(#)", "ask(#)", "compare_boxes(#)", "# isa DataType", "# isa UnionAll", "# isa Type", "ismutable(#)", "isbits(#)",
                 "Any[#, 1]", "Type[#, Int]", "(#, 1)", "hash(#) == hash(hide(#))", "# === hide(#)", "test_value(Box(1), #)", "test_value([1], #)",
                 "test_value(Cell(Label(1), 2), #)", "test_value(Two(1, \"a\"), #)"]
    calls = [replace(question, "#" => value) for question in questions for name in OPEN_STRUCT_NAMES for value in (name, "hide($name)")]
    append!(calls, ["$question($value)" for question in ("nameof", "isabstracttype", "isconcretetype", "isstructtype", "ismutabletype", "isbitstype") for name in OPEN_STRUCT_NAMES
                    for value in (name, "hide($name)::Type")])
    append!(calls, ["catch_call(() -> take_data(hide($name)))" for name in OPEN_STRUCT_NAMES])
    append!(calls, ["compare($name, $other)" for name in OPEN_STRUCT_NAMES for other in OPEN_STRUCT_NAMES])
    append!(calls, ["get_kind(Cell{Label})", "get_kind(Cell)", "get_kind(hide(Cell))", "get_kind(typeof(Box(1)))", "get_kind(hide(Box{String}))", "get_kind(Box)", "get_kind(Int)",
                    "get_kind(Cell{Label}) === Cell", "count_types([Box, Cell])", "count_types(UnionAll[Box, hide(Box), Vector])", "typeof([Box])", "typeof(Type[Box, Int])",
                    "Kinds(Box, Cell)", "Kinds(hide(Cell), hide(Int)).type === Cell", "catch_call(() -> Kinds(hide(Int), Int))", "catch_call(() -> DataType[hide(Box)])",
                    "hasfield(AbstractBox, :value)", "hasfield(hide(AbstractBox)::Type, :value)", "catch_call(() -> fieldcount(hide(AbstractBox)::Type))",
                    "supertype(Cell)", "supertype(Fixed)", "supertype(AbstractBox)",
                    "supertype(hide(Cell)::Type)", "supertype(hide(Fixed)::Type)", "supertype(hide(AbstractPair)::Type)",
                    "get_itself(Box)", "get_itself(Vector)", "get_itself(hide(Box{Int}))", "get_itself(hide(Label))",
                    "show_itself(Box)", "show_itself(hide(Box))", "show_itself(hide(AbstractPair))", "show_itself(hide(Vector))", "show_itself(hide(Box{Int}))",
                    "subtypes(Item)", "subtypes(AbstractBox)", "subtypes(hide(Item)::Type)", "typeof(subtypes(Item)[1])", "typeof(subtypes(AbstractBox))"])
    @test find_call_differences(OPEN_STRUCTS, ["string($call)" for call in calls]) == []
end

@testset "the text names a struct type without its type parameters where the language has no answer" begin
    refusals = ["return fieldnames(Box)" => "`fieldnames` takes no Box without a type for each type parameter yet",
                "return hasfield(Cell, :count)" => "`hasfield` takes no Cell without a type for each type parameter yet",
                "return fieldcount(Two)" => "`fieldcount` takes no Two without a type for each type parameter yet",
                "return fieldtype(Box, :value)" => "`fieldtype` takes no Box without a type for each type parameter yet",
                "return supertype(Vector)" => "`supertype` takes no Vector, because the type above it in Julia is a `DenseVector`, which is no value in the language",
                "return supertype(Two)" => "`supertype` takes no Two, because the type above it in Julia is AbstractPair with the type parameters of Two, which is no value in the language",
                "return Two{Int}" => "the type Two{Int} as a value" * Compiler.NOT_CHECKED_YET,
                "return Box{<:Item}" => "the type Box{<:Item} as a value" * Compiler.NOT_CHECKED_YET,
                "return supertype(Box)" => "`supertype` takes no Box, because the type above it in Julia is AbstractBox with the type parameters of Box, which is no value in the language",
                "return [Box, Int]" => "this array needs UnionAll, Int gives DataType",
                "return DataType[Box]" => "this array needs DataType, Box gives UnionAll"]
    found = [body => [last(error) for error in find_errors(ask_about("$(OPEN_STRUCTS)function run(text::String)\n$body\nend\n"))] for (body, _) in refusals]
    @test found == [body => [message] for (body, message) in refusals]
end

@testset "the run ends where the language has no answer for a struct type without its type parameters" begin
    ends = ["fieldnames(hide(Box)::Type)" => "the language does not find the fields of Box, which leaves a type parameter open",
            "fieldcount(hide(Cell)::Type)" => "the language does not find the fields of Cell, which leaves a type parameter open",
            "hasfield(hide(Box)::Type, :value)" => "the language does not find the fields of Box, which leaves a type parameter open",
            "get_itself(hide(Box))" => "a type parameter that only the run knows stands for Box, which has the type `UnionAll`, and its use as a value is not in the language yet",
            # The run makes this type, because no text names it.
            "get_element(make_open_boxes(hide(Label(1))))" => "a type parameter that only the run knows stands for Box{<:Label}, which has the type `UnionAll`, and its use as a value is not in the language yet",
            "supertype(hide(Vector)::Type)" => "`supertype` takes no Vector, because the type above it in Julia is a `DenseVector`, which is no value in the language",
            "supertype(hide(Two)::Type)" => "`supertype` takes no Two, because the type above it in Julia is AbstractPair with the type parameters of Two, which is no value in the language"]
    text, runs = make_call_program(OPEN_STRUCTS, ["string($(first(pair)))" for pair in ends])
    results = run_calls(compile_program(text), runs)
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
end
