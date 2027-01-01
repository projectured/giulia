# The methods of `Base.string` of a program, as the parser of Julia has one for its `Kind`. Stock Julia runs the same program.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const OWN_TEXT_TYPES = """
    struct Kind
        size::Int
    end
    function Base.string(kind::Kind)::String
        return "kind " * string(kind.size)
    end
    # Its own print is apart from its own text.
    struct Printed
        size::Int
    end
    function Base.string(printed::Printed)::String
        return "text " * string(printed.size)
    end
    function Base.print(io::IO, printed::Printed)
        return print(io, "print ", printed.size)
    end
    struct OnlyPrinted
        size::Int
    end
    function Base.print(io::IO, printed::OnlyPrinted)
        return print(io, "only ", printed.size)
    end
    abstract type Shape end
    struct Square <: Shape
        size::Int
    end
    struct Circle <: Shape
        size::Int
    end
    function Base.string(shape::Shape)::String
        return "a shape"
    end
    function Base.string(shape::Circle)::String
        return "a circle with \$(shape.size)"
    end
    struct Box{T}
        value::T
    end
    function Base.string(box::Box{T})::String where {T<:Integer}
        return "a box of \$T with \$(box.value)"
    end
    struct Plain
        size::Int
    end
    @noinline function hide(value)
        return Any[value][1]
    end
    function make_text(value)::String
        return "\$value"
    end
    function make_shape_text(shape::Shape)::String
        return string(shape)
    end
    function join_all(values...)::String
        return string(values...)
    end
    function print_all(values...)::String
        io = IOBuffer()
        print(io, values...)
        return String(take!(io))
    end
    """

"Values with an own text, with an own print, with both and with none of them."
const OWN_TEXT_VALUES = ["Kind(1)", "Printed(2)", "OnlyPrinted(3)", "Square(4)", "Circle(5)", "Box(6)", "Box(1.5)", "Box(true)", "Plain(7)", "3", "\"a\"", "nothing", "[Kind(1)]", "(Kind(1), 2)", "Kind"]

"The ways in which a program makes a text from a value."
const OWN_TEXT_WAYS = ["string(VALUE)", "\"\$(VALUE)\"", "make_text(VALUE)", "\"a\$(VALUE)\"", "string(VALUE, 1)", "string(\"\", VALUE)", "string(VALUE, VALUE)", "repr(VALUE)", "join_all(VALUE)", "join_all(VALUE, 1)", "print_all(VALUE)",
                       "join([VALUE, VALUE], \" \")", "string((VALUE,)...)", "join(map(string, [VALUE]))", "join(map(string, Any[VALUE, 2]), \" \")", "join([string(item) for item in Any[VALUE, 1]], \" \")", "sprint(print, VALUE)"]

const OWN_TEXT_BODIES = [
    [string("value = ", value, "\nhidden = hide(value)\nreturn join([", join([replace(way, "VALUE" => name) for way in OWN_TEXT_WAYS for name in ("value", "hidden")], ", "), "], \"\\n\")") for value in OWN_TEXT_VALUES];
    ["return make_shape_text($shape)" for shape in ("Square(1)", "Circle(1)")];
    ["return join([string(shape) for shape in Shape[Square(1), Circle(2)]])";
     "error(Kind(1))"; "error(hide(Kind(1)))"; "error(Kind(1), 2)"; "return repr(Symbol(Kind(1), 2))";
     "items = Union{Kind,Int,Nothing}[Kind(1), 2, nothing]\nreturn join([string(item) for item in items], \" \")"]]

@testset "string and a text with one value call an own method, and each other print does not" begin
    @test compare_bodies(CALL_LIBRARY, OWN_TEXT_TYPES, OWN_TEXT_BODIES) == []
end

"The code of the function in a slot for LLVM, and the slots whose numbers it has."
function make_text_code(text::String, slot::String)
    program = ask_about(text)
    @test find_errors(program) == []
    code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
    return code.text, program.names.texts[code.slots]
end

const TEXT_MAKERS = """
    struct Plain
        size::Int
    end
    struct Other
        size::Int
    end
    function make_plain_text(plain::Plain)::String
        return string(plain)
    end
    function make_number_text(number::Int)::String
        return "\$number"
    end
    function make_open_text(value)::String
        return string(value)
    end
    """

@testset "the code of a text selects a method only when the program has one that can take the value" begin
    own = "function Base.string(other::Other)::String\n    return \"other\"\nend\n"
    for (slot, can_be_other) in ("make_plain_text(Plain)" => false, "make_number_text(Int)" => false, "make_open_text(Any)" => true)
        plain_code, plain_slots = make_text_code(TEXT_MAKERS, slot)
        own_code, own_slots = make_text_code(TEXT_MAKERS * own, slot)
        @test !any(startswith("select "), plain_slots)
        @test ("select string(Any)" in own_slots) == can_be_other
        @test (plain_code == own_code) == !can_be_other
    end
end
