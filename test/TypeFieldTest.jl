# `Type`, the abstract type of each type as a value: a place with this type holds the type of a value, as the field `cell_type::Type` of an exception of the
# projectured editor does. Each run is compared with stock Julia.

load_helpers("LanguageRun", "LanguageText")

const TYPE_FIELD_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    struct Cell <: Item
        value::Int
    end
    struct Box{T}
        value::T
    end
    struct ForeignWrite <: Exception
        name::Symbol
        cell_type::Type
    end
    mutable struct Sheet
        kind::Type
        other::Union{Nothing,Type}
    end
    function Base.showerror(io::IO, exception::ForeignWrite)
        print(io, "ForeignWrite: the task ", exception.name, " wrote a ", exception.cell_type, " that the print of an editor reads.")
    end
    function Base.:(==)(write::ForeignWrite, type::Type)
        return write.cell_type == type
    end
    @noinline function hide(value)
        return value
    end
    @noinline function get_type(value)::Type
        return typeof(value)
    end
    function pick(value::Type)
        return "type "
    end
    function pick(value::DataType)
        return "data type "
    end
    function pick(value::Union{Nothing,Type})
        return "maybe "
    end
    function pick(value)
        return "value "
    end
    function pick_plain(value::Type)
        return string("type ", value)
    end
    function choose_type(; kind::Type = Int, other::Union{Nothing,Type} = nothing)
        return string(kind, " ", other, " ")
    end
    function show_kind(value::T) where {T<:Type}
        return string(value, " ", T, " ")
    end
    function show_box(box::Box{<:Type})
        return string(box, " ", box.value, " ")
    end
    function run_field(text::String)::String
        write = ForeignWrite(:first, typeof(Cell(1)))
        other = ForeignWrite(:second, typeof(hide("a")))
        return string(write.cell_type, " ", write.cell_type === Cell, " ", write.cell_type == Cell, " ", write.cell_type != Int, " ", write.cell_type === other.cell_type, " ",
                      write.cell_type == other.cell_type, " ", other.cell_type === get_type("b"), " ", write, " ", write == Cell, " ", write == get_type(1))
    end
    function run_exception(text::String)::String
        writes = ForeignWrite[]
        push!(writes, ForeignWrite(:first, typeof(Cell(1))))
        try
            throw(writes[1])
        catch exception
            buffer = IOBuffer()
            showerror(buffer, exception)
            return string(String(copy(Base.take!(buffer))), " ", exception.cell_type)
        end
    end
    function run_change(text::String)::String
        sheet = Sheet(Int, nothing)
        before = string(sheet)
        sheet.kind = Cell
        sheet.other = get_type("a")
        other = sheet.other
        setfield!(hide(sheet), hide(:kind)::Symbol, hide(Item))
        return string(before, " ", sheet, " ", other isa Type, " ", sheet.kind === other)
    end
    function run_test(text::String)::String
        found = hide(Cell)
        count = 0
        if found isa Type
            count = fieldcount(found)
        end
        return string(hide(Int) isa Type, hide(1) isa Type, hide(Item) isa DataType, hide(Cell) isa Union{Nothing,Type}, Int isa Type, get_type(1) isa DataType, hide(Cell)::Type, count)
    end
    function run_methods(text::String)::String
        return string(pick(Int), pick(hide(Int)), pick(get_type(1)), pick(nothing), pick(hide(nothing)), pick(hide(5)), pick_plain(Cell), pick_plain(hide(Cell)),
                      hasmethod(pick_plain, Tuple{Type}), hasmethod(pick_plain, Tuple{DataType}), hasmethod(pick_plain, Tuple{Int}), invoke(pick, Tuple{Type}, Int))
    end
    function run_keywords(text::String)::String
        return string(choose_type(), choose_type(kind = Cell), choose_type(other = get_type("a")))
    end
    function run_parameters(text::String)::String
        return string(show_kind(Int), show_box(Box{DataType}(Int)), show_box(Box{Type}(Cell)), Box{Type}(Cell) isa Box{Type}, hide(Box{DataType}(Int)) isa Box{Type})
    end
    function run_array(text::String)::String
        types = Type[Int, Cell, Item]
        push!(types, String)
        joined = ""
        for type in types
            joined = string(joined, type, ",")
        end
        others = Vector{Type}(undef, 2)
        others[1] = Int
        others[2] = get_type(Cell(1))
        return string(joined, length(types), types[2] === Cell, types, " ", others == Type[Int, Cell], others == Type[Cell, Int], DataType[Int, Cell] == others)
    end
    function run_variable(text::String)::String
        found = get_type(1)
        if ncodeunits(text) == 0
            found = Cell
        end
        test = other -> other === found
        return string(found, test(Cell), test(get_type(1)))
    end
    function run_questions(text::String)::String
        write = ForeignWrite(:first, typeof(hide(Cell(1))))
        return string(fieldnames(write.cell_type), fieldcount(write.cell_type), hasfield(write.cell_type, :value), hasfield(write.cell_type, hide(:other)::Symbol), fieldtype(write.cell_type, :value),
                      isdefined(write, :cell_type), isdefined(hide(write), hide(:cell_type)::Symbol))
    end
    function run_wrong_field(text::String)::String
        return string(Sheet(hide(3), nothing))
    end
    function run_wrong_write(text::String)::String
        sheet = Sheet(Int, nothing)
        sheet.other = hide(3)
        return string(sheet)
    end
    function run_wrong_element(text::String)::String
        types = Type[Int]
        types[1] = hide("a")
        return string(types)
    end
    function run_wrong_result(text::String)::String
        return string(find_type(Int), find_type(1))
    end
    function find_type(value)::Type
        return value
    end
    function run_wrong_test(text::String)::String
        return string(hide(1)::Type)
    end
    function run_wrong_keyword(text::String)::String
        return choose_type(kind = hide(3))
    end
    function run_wrong_call(text::String)::String
        return pick_plain(hide(5))
    end
"""

const TYPE_FIELD_CALLS = ["run_field", "run_exception", "run_change", "run_test", "run_methods", "run_keywords", "run_parameters", "run_array", "run_variable", "run_questions",
                          "run_wrong_field", "run_wrong_write", "run_wrong_element", "run_wrong_result", "run_wrong_test", "run_wrong_keyword", "run_wrong_call"]

@testset "a place of the type Type holds a type as a value" begin
    calls = [name => "" for name in TYPE_FIELD_CALLS]
    program = compile_program(TYPE_FIELD_PROGRAM)
    @test find_differences(program, TYPE_FIELD_PROGRAM, calls) == []
    results = run_calls(program, calls)
    @test [name for (name, result) in zip(TYPE_FIELD_CALLS, results) if (result.outcome == Giulia.passed) == startswith(name, "run_wrong")] == []
    @test results[1].text == "Cell true true true false false true ForeignWrite(:first, Cell) true false"
    @test results[2].text == "ForeignWrite: the task first wrote a Cell that the print of an editor reads. Cell"
end

# The errors of a program with the definitions of a text after a struct with a field of the type `Type`.
function find_type_errors(text::String)
    text = "struct Slip\n    kind::Type\nend\nfunction hide(value)\n    return value\nend\n$text\n"
    messages = Compiler.read_definitions(text, Compiler.make_program().names).error_messages
    return isempty(messages) ? [message for (_, _, message) in find_errors(ask_about(text))] : messages
end

const NOT_A_VALUE_YET = " is not in the language yet: step 4 of plan/pending/a-call-selects-its-method-when-the-program-runs.md gives it"

# In Julia, `Type` is no `DataType`, so the language has no value for it, as for `Vector`. `Type{Int}` selects a method by the type, and it is the type of no field and of no element.
const WRONG_TYPE_USES = [
    "function f()\n    return hide(Type)\nend" => "the type Type as a value$NOT_A_VALUE_YET",
    "function f()\n    return Slip(Type)\nend" => "the type Type as a value$NOT_A_VALUE_YET",
    "function f()\n    return fieldtype(Slip, :kind)\nend" => "the field kind of Slip has the type Type, and the type Type as a value$NOT_A_VALUE_YET",
    "function f()::Type{Int}\n    return Int\nend" => "the type Type{Int}$NOT_A_VALUE_YET",
    "struct Other\n    kinds::Vector{Type{Int}}\nend" => "the type Type{Int}$NOT_A_VALUE_YET",
    "function f()\n    return Slip(3)\nend" => "field kind needs Type, the value gives Int",
    "struct Other <: Type\nend" => "Type is no abstract type, so it can not be a supertype",
    "function f()\n    return Type(1)\nend" => "`Type(1)`: this is not in the language",
    "function Base.show(io::IO, kind::Type)\n    print(io, 1)\nend" => "the second argument of a method of `Base.show` needs a struct or an abstract type of the program, so that each value of the language has one print"]

@testset "the checker of the type Type" begin
    @test [text => found for (text, expected) in WRONG_TYPE_USES for found in [find_type_errors(text)] if found != [expected]] == []
end

@testset "the run stops for the type of a field that is no value" begin
    text = "struct Slip\n    kind::Type\nend\nfunction hide(value)\n    return value\nend\nfunction find_kind(text::String)::String\n    return string(fieldtype(typeof(hide(Slip(Int))), :kind))\nend\n"
    @test only(run_calls(compile_program(text), ["find_kind" => ""])).text == "the field kind of Slip has a union or `Type` as its type, which is no value in the language"
end
