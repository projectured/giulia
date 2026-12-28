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
    function call_value(called, value)
        return called(value)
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
                    "get_itself(Box)", "get_itself(Vector)", "get_itself(hide(Box))", "get_itself(hide(Vector))", "get_itself(hide(Box{Int}))", "get_itself(hide(Label))",
                    # The run makes the type `Box{<:Label}`, because no text names it.
                    "get_element(make_open_boxes(hide(Label(1))))",
                    "show_itself(Box)", "show_itself(hide(Box))", "show_itself(hide(AbstractPair))", "show_itself(hide(Vector))", "show_itself(hide(Box{Int}))",
                    "subtypes(Item)", "subtypes(AbstractBox)", "subtypes(hide(Item)::Type)", "typeof(subtypes(Item)[1])", "typeof(subtypes(AbstractBox))"])
    @test find_call_differences(OPEN_STRUCTS, ["string($call)" for call in calls]) == []
end

# The generic code of the editor makes and copies its cells in this way: a type parameter `K` stands for the name of a cell type, and a call selects the method that makes such a cell.
const CELL_KINDS = """
    abstract type AbstractCell{T} end
    mutable struct ReactiveCell{T} <: AbstractCell{T}
        value::T
    end
    mutable struct MutableCell{T} <: AbstractCell{T}
        value::T
    end
    function make_cell(::Type{ReactiveCell}, value)
        return ReactiveCell{Any}(value)
    end
    function make_cell(::Type{MutableCell}, value::T) where {T}
        return MutableCell{T}(value)
    end
    function make_typed_cell(::Type{ReactiveCell}, ::Type{T}, value) where {T}
        return ReactiveCell{T}(value)
    end
    function make_typed_cell(::Type{MutableCell}, ::Type{T}, value) where {T}
        return MutableCell{T}(value)
    end
    function wrap(::Type{K}, value) where {K<:AbstractCell}
        return make_cell(K, value)
    end
    function copy_cell(K::Type{<:AbstractCell}, cell::AbstractCell)
        return make_cell(K, cell.value)
    end
    function copy_items(::Type{K}, items::Vector{T}) where {K<:AbstractCell,T}
        return (make_typed_cell(K, Vector, items), make_typed_cell(K, Union{Nothing,Int}, nothing))
    end
    function copy_same(cell::AbstractCell)
        return make_cell(get_type_without_braces(typeof(cell)), cell.value)
    end
    function find_kind(::Type{T}) where {T}
        return get_type_without_braces(T)
    end
    function describe_kind(::Type{T}) where {T}
        return string(T isa DataType, T isa UnionAll, T isa DataType && isconcretetype(T))
    end
    """

@testset "a type parameter that stands for a name of cells selects a method, and `get_type_without_braces` gives this name" begin
    kinds = [kind for name in ("ReactiveCell", "MutableCell") for kind in (name, "hide($name)")]
    values = [value for text in ("1", "\"a\"", "nothing") for value in (text, "hide($text)")]
    calls = ["$call($kind, $value)" for kind in kinds for (call, items) in ("wrap" => values, "copy_cell" => ["MutableCell(1)", "hide(ReactiveCell{Any}(1))"], "copy_items" => ["[1, 2]", "hide(Any[1, \"a\"])"])
             for value in items]
    append!(calls, ["copy_same($cell)" for name in ("MutableCell(1)", "ReactiveCell(1)", "MutableCell{Any}(1)", "ReactiveCell{Any}(\"a\")") for cell in (name, "hide($name)")])
    types = [filter(!=("NamedTuple"), OPEN_STRUCT_NAMES); "Two{Int,String}"; "Fixed{Vector{Box{Int}}}"; "ReactiveCell{Int}"; "Vector{Int}"; "Any"; "Int"; "Bool"; "String"; "Symbol"; "Nothing"; "DataType"; "UnionAll"; "Number";
             "ErrorException"; "typeof(hide)"]
    append!(calls, ["$call($type)" for name in types for type in (name, "hide($name)") for call in ("find_kind", "describe_kind")])
    tuple_types = ["Tuple{Int,Int}", "Tuple{}", "Tuple", "@NamedTuple{a::Int}", "@NamedTuple{}", "NamedTuple", "Tuple{Int,Any}", "@NamedTuple{a}", "typeof((1, \"a\"))", "typeof(hide((1, \"a\")))", "typeof(hide((a = 1,)))"]
    append!(calls, ["$(replace(call, "#" => type))" for name in [types; tuple_types] for type in (name, "hide($name)::Type") for call in ("get_type_without_braces(#)", "typeof(get_type_without_braces(#)) === UnionAll")])
    @test find_call_differences(OPEN_STRUCTS * CELL_KINDS, ["string($call)" for call in calls]) == []
end

# `Type` and `Val` stand for other types too, so their type is `UnionAll`. In a text they are no values yet, and only a run gets them from the braces of a value.
const HELD_TYPES = """
    function ask_held(::Fixed{K}) where {K}
        return string(hide(K), " ", K isa DataType, K isa UnionAll, K isa Type, " ", nameof(K), isabstracttype(K), isconcretetype(K), isstructtype(K), ismutabletype(K), isbitstype(K))
    end
    function compare_held(::Fixed{K}) where {K}
        return string(K <: Type, Int <: K, K <: Any, K === Int, K === hide(K), typeof(hide(K)), " ", pick(K), " ", name(K), " ", Any[hide(K), 1])
    end
    function get_above(::Fixed{K}) where {K}
        return supertype(K)
    end
    function strip_held(::Fixed{K}) where {K}
        return get_type_without_braces(K) === K
    end
    """

@testset "a type parameter that stands for `Type` or for `Val`" begin
    calls = ["$call(hide(Fixed{$type}(1)))" for type in ("Type", "Val", "Any", "Int", "Label") for call in ("ask_held", "compare_held")]
    append!(calls, ["$call(hide(Fixed{$type}(1)))" for type in ("Any", "Label") for call in ("get_above", "strip_held")])
    @test find_call_differences(OPEN_STRUCTS * HELD_TYPES, ["string($call)" for call in calls]) == []
    ends = ["get_above(hide(Fixed{Type}(1)))" => "`supertype` takes no Type, because the type above it in Julia is `Core.AnyType`, which is no value in the language",
            "strip_held(hide(Fixed{Type}(1)))" => "`get_type_without_braces` takes no Type yet", "strip_held(hide(Fixed{Val}(1)))" => "`get_type_without_braces` takes no Val yet"]
    text, runs = make_call_program(OPEN_STRUCTS * HELD_TYPES, ["string($call)" for (call, _) in ends])
    @test [result.text for result in run_calls(compile_program(text), runs)] == [message for (_, message) in ends]
end

@testset "the text names a struct type without its type parameters where the language has no answer" begin
    refusals = ["return supertype(Vector)" => "`supertype` takes no Vector, because the type above it in Julia is a `DenseVector`, which is no value in the language",
                "return supertype(Two)" => "`supertype` takes no Two, because the type above it in Julia is AbstractPair with the type parameters of Two, which is no value in the language",
                "return Box{<:Item}" => "the type Box{<:Item} as a value" * Compiler.NOT_CHECKED_YET,
                "return supertype(Box)" => "`supertype` takes no Box, because the type above it in Julia is AbstractBox with the type parameters of Box, which is no value in the language",
                "return get_type_without_braces(Ptr{Int})" => "`get_type_without_braces` takes no Ptr{Int} yet",
                "return get_type_without_braces(Union{Int,String})" => "`get_type_without_braces` takes no union, as in Julia",
                "return get_type_without_braces(1)" => "`get_type_without_braces` needs a type, the value gives Int",
                "return [Box, Int]" => "this array needs UnionAll, Int gives DataType",
                "return DataType[Box]" => "this array needs DataType, Box gives UnionAll"]
    found = [body => [last(error) for error in find_errors(ask_about("$(OPEN_STRUCTS)function run(text::String)\n$body\nend\n"))] for (body, _) in refusals]
    @test found == [body => [message] for (body, message) in refusals]
end

@testset "the run ends where the language has no answer for a struct type without its type parameters" begin
    ends = ["get_type_without_braces(hide(Tuple{Vararg{Int}})::Type)" => "`get_type_without_braces` takes no Tuple{Vararg{Int64}} yet",
            "get_type_without_braces(hide(Ptr{Int})::Type)" => "`get_type_without_braces` takes no Ptr{Int64} yet",
            "get_type_without_braces(hide(Union{Int,String})::Type)" => "`get_type_without_braces` takes no union, as in Julia",
            # No `catch` takes this end, because Julia makes the struct.
            "catch_call(() -> call_value(Label, 1))" => "Giulia has no call of a type that only the run knows yet, and Julia has one",
            "catch_call(() -> call_value(hide(Box), 1))" => "Giulia has no call of a type that only the run knows yet, and Julia has one",
            "supertype(hide(Vector)::Type)" => "`supertype` takes no Vector, because the type above it in Julia is a `DenseVector`, which is no value in the language",
            "supertype(hide(Two)::Type)" => "`supertype` takes no Two, because the type above it in Julia is AbstractPair with the type parameters of Two, which is no value in the language"]
    text, runs = make_call_program(OPEN_STRUCTS, ["string($(first(pair)))" for pair in ends])
    results = run_calls(compile_program(text), runs)
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
end

# The fields of a struct type without its type parameters. An open type parameter stands for its limit in the type of a field.
const FIELD_FORMS = """
    abstract type AbstractCell{T} end
    struct Cell2{T} <: AbstractCell{T}
        value::T
    end
    struct Row{S,T<:Vector{S}}
        first::S
        rest::T
    end
    struct Line{T,R<:Vector{T}}
        first::T
        rest::R
    end
    struct Couple{S,T}
        first::S
        second::T
    end
    struct CellList{T,C<:AbstractCell}
        items::Vector{C}
        size::Int
    end
    struct Empty{T}
    end
    mutable struct Forms{T,V,A<:Item,C<:AbstractCell,D<:AbstractCell{T},E<:Union{Nothing,Int}}
        any::T
        limit::A
        cell::C
        limited::D
        number::Int
        maybe_number::E
        list::Vector{T}
        named::Cell2{T}
        half::Couple{Int,T}
        cells::CellList{Int,C}
        exact::Vector{Item}
        union::Union{Nothing,String}
        unrelated::Couple
        partial::Couple{Int}
        tuple::Tuple{Int,Any}
    end
    mutable struct Hidden{T,V,A<:Item}
        other_list::Vector{V}
        limited_list::Vector{A}
        pair::Couple{T,V}
        same::Couple{V,V}
        other_half::Couple{T,Int}
        maybe::Union{Nothing,T}
        tuple::Tuple{T,Int}
        nested::Vector{Vector{T}}
        limited_cell::Cell2{A}
    end
    struct Turned{T,S}
        pair::Couple{S,T}
    end
    struct Holder{T}
        row::Row{T}
        type::T
    end
    function list_types(type::Type)
        found = \"\"
        for name in fieldnames(type)
            found = string(found, name, " ", fieldtype(type, name), " ", typeof(fieldtype(type, name)), "; ")
        end
        return string(found, fieldcount(type))
    end
    function ask_field(type::Type, name::Symbol)
        return string(hasfield(type, name), " ", catch_call(() -> string(fieldtype(type, name))), " ", catch_call(() -> string(fieldtype(type, name) === hide(fieldtype(type, name)))))
    end
    function list_own(::Type{T}) where {T}
        found = string(fieldcount(T), hasfield(T, :value), hasfield(T, :none))
        for name in fieldnames(T)
            found = string(found, " ", name, " ", fieldtype(T, name) === Any)
        end
        return found
    end
    function make_vector_type(::T) where {T}
        return Vector{T}
    end
    function count_made(::T) where {T}
        return string(fieldcount(Vector{T}), hasfield(Vector{T}, :size), hasfield(Vector{T}, :none), fieldcount(Vector{Cell2{T}}), fieldnames(Couple{T,Int}), fieldtype(Couple{T,Int}, :first))
    end
    function get_part(::Vector{T}) where {T}
        return T
    end
    function make_open_couples(::T) where {T}
        return Couple{T}[]
    end
    """

@testset "the fields of a struct type without its type parameters" begin
    program = OPEN_STRUCTS * FIELD_FORMS
    names = ["Box", "Cell", "Two", "Fixed", "Cell2", "Row", "Line", "Couple", "Couple{Int}", "CellList", "CellList{Int}", "Empty", "Forms", "Hidden", "Turned", "Box{Int}", "Label"]
    calls = [replace(question, "#" => value) for name in names for value in (name, "hide($name)::Type") for question in ("fieldnames(#)", "fieldcount(#)", "hasfield(#, :value)", "hasfield(#, :none)")]
    append!(calls, ["list_types($value)" for name in ("Box", "Cell", "Two", "Fixed", "Cell2", "Line", "Couple", "Couple{Int}", "Empty", "Forms", "Box{Int}") for value in (name, "hide($name)")])
    append!(calls, ["ask_field($value, :$field)" for (name, field) in ("Box" => "value", "Box" => "none", "Forms" => "cells", "Forms" => "half", "Line" => "rest", "Label" => "size", "AbstractBox" => "value")
                    for value in (name, "hide($name)")])
    append!(calls, ["list_own($name)" for name in ("Box", "Cell", "Couple{Int}", "Box{Int}")])
    forms = ["any", "limit", "cell", "limited", "number", "maybe_number", "list", "named", "half", "cells", "exact", "union", "unrelated", "partial", "tuple"]
    append!(calls, ["fieldtype(Forms, :$field)" for field in forms], ["typeof(fieldtype(Forms, :$field))" for field in forms], ["fieldtype(hide(Forms)::Type, :$field)" for field in forms])
    append!(calls, ["fieldtype(Forms, :list) === Vector", "fieldtype(Forms, :named) === Cell2", "fieldtype(hide(Forms)::Type, :half) === hide(Couple{Int})", "fieldtype(Forms, :cells) === CellList{Int}",
                    "Box{Int}(1).value isa fieldtype(Box, :value)", "Label(1) isa fieldtype(hide(Cell)::Type, :value)", "1 isa fieldtype(hide(Cell)::Type, :value)"])
    append!(calls, ["count_made(1)", "count_made(\"a\")"])
    append!(calls, ["fieldcount(Vector)", "fieldcount(hide(Vector)::Type)", "hasfield(Vector, :size)", "hasfield(hide(Vector)::Type, :size)", "hasfield(hide(Vector)::Type, :none)", "hasfield(Vector, :none)",
                    "fieldcount(make_vector_type(hide(Label(1)))::Type)", "hasfield(make_vector_type(hide(Label(1)))::Type, :ref)", "catch_call(() -> fieldtype(hide(Box)::Type, :none))",
                    "catch_call(() -> fieldnames(hide(NamedTuple)::Type))", "catch_call(() -> fieldcount(hide(Tuple)::Type))",
                    # The run makes the type `Couple{Label}`, because no text names it.
                    "fieldnames(get_part(make_open_couples(hide(Label(1))))::Type)", "fieldcount(get_part(make_open_couples(hide(Label(1))))::Type)",
                    "hasfield(get_part(make_open_couples(hide(Label(1))))::Type, :second)", "hasfield(get_part(make_open_couples(hide(Label(1))))::Type, :none)"])
    @test find_call_differences(program, ["string($call)" for call in calls]) == []
end

@testset "the type of a field that has a `where` in Julia is no value yet" begin
    program = OPEN_STRUCTS * FIELD_FORMS
    fields = ["Hidden" => name for name in ("other_list", "limited_list", "pair", "same", "other_half", "maybe", "tuple", "nested", "limited_cell")]
    push!(fields, "Turned" => "pair", "Holder" => "row", "Row" => "rest", "CellList" => "items")
    found = [last(error) for (type, field) in fields for error in find_errors(ask_about("$(program)function run(text::String)\nreturn fieldtype($type, :$field)\nend\n"))]
    @test found == ["the type of the field $field of $type has a `where` in Julia" * Compiler.NOT_CHECKED_YET for (type, field) in fields]
    ends = ["fieldtype(hide($type)::Type, :$field)" => "the type of the field $field of $type has a `where` in Julia, and it is no value in the language yet" for (type, field) in fields]
    push!(ends, "fieldtype(get_part(make_open_couples(hide(Label(1))))::Type, :second)" =>
          "the language does not find the type of the field second of Couple{Label}, which leaves a type parameter open, because no text of the program names this type",
          "fieldnames(hide(Vector)::Type)" => "the language does not have all fields of Vector", "fieldtype(hide(Vector)::Type, :size)" => "the language does not have the field size of Vector")
    text, runs = make_call_program(program, ["string($(first(pair)))" for pair in ends])
    results = run_calls(compile_program(text), runs)
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
end

# A type with only its first types in braces, such as `CellList{Int}` for a `CellList{T,C}`. The documents of the editor check their fields against such types.
const PARTIAL_TYPES = """
    abstract type Item end
    abstract type AbstractCell{T} end
    abstract type AbstractList{T} end
    abstract type AbstractPair{S,T} end
    struct Label <: Item
        size::Int
    end
    struct PlainCell{T} <: AbstractCell{T}
        value::T
    end
    struct CellList{T, C<:AbstractCell} <: AbstractList{T}
        items::Vector{C}
    end
    mutable struct Three{A, B<:Item, C} <: AbstractPair{A,C}
        first::A
        second::B
        third::C
    end
    struct Holder
        list::CellList{Int}
        other::Union{Nothing,CellList{Int}}
        type::Type
        open_type::UnionAll
    end
    function hide(value::Any)::Any
        return value
    end
    function make_list(value::T) where {T}
        return CellList{T,PlainCell{T}}([PlainCell{T}(value)])
    end
    function make_three()
        return Three{Int,Label,String}(1, Label(2), "a")
    end
    function check_type(value, type::Type)::Bool
        return value isa type
    end
    function pick(::DataType)
        return "data"
    end
    function pick(::UnionAll)
        return "a type for many"
    end
    function pick(::Type{CellList})
        return "each list"
    end
    function pick(::Type{CellList{Int}})
        return "a list of Int"
    end
    function name(::Type{<:CellList{String}})
        return "texts"
    end
    function name(::Type{<:CellList})
        return "a list"
    end
    function name(::Type{<:AbstractPair{Int}})
        return "a pair with Int"
    end
    function name(::Type{CellList{T,C}}) where {T,C}
        return string("exact ", T)
    end
    function name(::Type)
        return "a type"
    end
    function get_itself(::Type{T}) where {T}
        return T
    end
    function make_partial(::Type{T}) where {T}
        return CellList{T}
    end
    function make_partial_union(::Type{T}) where {T}
        return Union{Nothing,CellList{T}}
    end
    function make_partial_three(::T) where {T}
        return Three{T}
    end
    function ask(type::Type)
        return string(type, " ", typeof(type), " ", nameof(type), isabstracttype(type), isconcretetype(type), isstructtype(type), ismutabletype(type), isbitstype(type), get_type_without_braces(type))
    end
    function compare(type::Type, other::Type)
        return string(type === other, type == other, type <: other, other <: type, hash(type) == hash(other), objectid(type) == objectid(other))
    end
    function catch_call(run)
        try
            return run()
        catch exception
            return string(typeof(exception))
        end
    end
    """

const PARTIAL_NAMES = ["CellList{Int}", "CellList{String}", "CellList", "CellList{Int,PlainCell{Int}}", "AbstractPair{Int}", "Three{Int}", "Three{Int,Label}", "CellList{CellList{Int}}", "Union{Nothing,CellList{Int}}",
                       "Vector{CellList{Int}}"]

@testset "a type with only its first types in braces is a value" begin
    questions = ["typeof(#)", "string(#)", "get_itself(#)", "# isa DataType", "# isa UnionAll", "# isa Union", "Any[#, 1]", "(#, 1)", "check_type(make_list(1), #)", "check_type(make_list(\"a\"), #)",
                 "check_type(make_three(), #)", "check_type(nothing, #)"]
    calls = [replace(question, "#" => value) for question in questions for name in PARTIAL_NAMES for value in (name, "hide($name)::Type")]
    for name in PARTIAL_NAMES, value in (name, "hide($name)::Type")
        append!(calls, ["compare($value, $other)" for other in PARTIAL_NAMES])
        startswith(name, "Union") || push!(calls, "ask($value)")
        # Two methods fit a list with all its types, and the language refuses this call.
        name == "CellList{Int,PlainCell{Int}}" || push!(calls, "name($value)")
        startswith(name, "Union") || push!(calls, "pick($value)")
    end
    append!(calls, ["supertype($value)" for name in ("CellList{Int}", "AbstractPair{Int}", "CellList{CellList{Int}}") for value in (name, "hide($name)::Type")])
    append!(calls, ["$call($value)" for call in ("make_partial", "make_partial_union") for value in ("Int", "hide(Int)", "hide(Label)")])
    append!(calls, ["make_partial(hide(Int)) === CellList{Int}", "make_partial_union(hide(Int)) === Union{Nothing,CellList{Int}}", "make_partial_three(hide(1))", "make_partial_three(hide(Label(1)))",
                    "pick(make_partial(hide(Int)))", "name(make_partial(hide(String)))", "check_type(make_list(1), make_partial(hide(Int)))", "check_type(make_list(1), make_partial(hide(Label)))",
                    "check_type(make_list(Label(1)), make_partial(hide(Label)))", "ask(make_partial(hide(Label)))", "supertype(make_partial(hide(Label)))", "make_partial(hide(Label)) <: CellList",
                    "fieldtype(Holder, :list)", "fieldtype(Holder, :other)", "fieldtype(hide(Holder)::Type, :list)", "fieldtype(hide(Holder)::Type, :other)", "fieldtype(Holder, :list) === CellList{Int}",
                    "Holder(make_list(1), nothing, CellList{Int}, CellList{Int})", "Holder(make_list(1), make_list(2), hide(CellList{Int}), hide(CellList{Int})).open_type === CellList{Int}",
                    "catch_call(() -> DataType[hide(CellList{Int})])", "typeof([CellList{Int}, CellList])"])
    @test find_call_differences(PARTIAL_TYPES, ["string($call)" for call in calls]) == []
end

@testset "a type with a limit in its braces, or with a limit that names a type of the braces, is no value" begin
    definitions = "struct Row{S,T<:Vector{S}}\n    items::T\nend\n"
    refusals = ["return CellList{Int,<:AbstractCell}" => "the type CellList{Int,<:AbstractCell} as a value" * Compiler.NOT_CHECKED_YET, "return Row{Int}" => "the type Row{Int} as a value" * Compiler.NOT_CHECKED_YET,
                "return Union{Nothing,Row{Int}}" => "the type Union{Nothing,Row{Int}} as a value" * Compiler.NOT_CHECKED_YET,
                "return supertype(Three{Int})" => "`supertype` takes no Three{Int}, because the type above it in Julia is AbstractPair{Int} with the type parameters of Three{Int}, which is no value in the language"]
    found = [body => [last(error) for error in find_errors(ask_about("$(PARTIAL_TYPES)$(definitions)function run(text::String)\n$body\nend\n"))] for (body, _) in refusals]
    @test found == [body => [message] for (body, message) in refusals]
    ends = ["supertype(hide(Three{Int})::Type)" => "`supertype` takes no Three{Int64}, because the type above it in Julia is AbstractPair{Int64} with the type parameters of Three{Int64}, which is no value in the language",
            "get_type_without_braces(hide(AbstractVector{Int})::Type)" => "`get_type_without_braces` takes no AbstractVector{Int64} yet"]
    text, runs = make_call_program(PARTIAL_TYPES, ["string($(first(pair)))" for pair in ends])
    @test [result.text for result in run_calls(compile_program(text), runs)] == last.(ends)
end
