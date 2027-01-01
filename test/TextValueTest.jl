# The type `Text` of Julia, a value whose print is its content, compared with stock Julia.

load_helpers("LibraryCalls")

const TEXT_VALUE_TEXT = """
    struct Plate
        width::Float64
    end

    function keep(value)::Any
        return value
    end

    """

const TEXT_VALUES = ["\"a\\nb\"", "'c'", "1.5", "[1, 2]", "nothing", ":name", "Plate(2.0)", "Text(\"in\")", "io -> print(io, \"x\", 1)"]
const TEXT_VALUE_BODIES = [
    (write_body(call) for value in TEXT_VALUES for call in ("string(Text($value))", "repr(Text($value))", "string(\"<\", keep(Text($value)), \">\")", "repr(Any[keep(Text($value)), 1])", "sprint(print, keep(Text($value)))"))...,
    (write_body(call) for call in ("Text(\"a\") isa Text", "keep(Text(1)) isa Text", "keep(\"a\") isa Text", "keep(Text(1)) isa Text{String}", "keep(Text(1)) isa Text{Int}",
                                   "string(typeof(keep(Text([1, 2]))))", "fieldnames(Text)", "repr([Text(\"a\"), Text(\"b\")])", "repr((Text(\"a\"), \"b\"))", "string(Text{Any}(1), typeof(Text{Any}(1)))",
                                   "sprint(show, Text([1.23456789]); context = :compact => true)"))...,
    (write_body("$one $sign $other") for (one, other) in (("Text(\"a\")", "Text(\"a\")"), ("Text(\"a\")", "Text(\"b\")"), ("Text(1)", "Text(1.0)"), ("Text([1])", "Text([1])"), ("Text(\"a\")", "\"a\""), ("Text{Any}(1)", "Text{Any}(1.0)"))
     for sign in ("==", "!=", "===") for (one, other) in ((one, other), ("keep($one)", "keep($other)")))...,
    (write_body(call) for call in ("isequal(Text(\"a\"), keep(Text(\"a\")))", "hash(Text(\"a\")) == hash(keep(Text(\"a\")))", "hash(Text(\"a\")) == hash(Text(\"b\"))", "hash(Text(\"a\")) == hash(\"a\")",
                                   "length(Set(Any[Text(\"a\"), Text(\"a\"), Text(\"b\")]))"))...,
    "shown = Text(\"a\")\nshown.content = \"b\"\nreturn repr((shown.content, string(shown)))", "shown = keep(Text(\"a\"))\nshown.content = \"b\"\nreturn repr((shown.content, string(shown)))",
    "io = IOBuffer()\nprint(io, Text(\"a\"), keep(Text([1])))\nprintln(io, Text(\"b\"))\nshow(io, keep(Text(\"c\")))\nreturn String(take!(io))"]

@testset "a `Text` of Julia" begin
    @test compare_bodies(CALL_LIBRARY, TEXT_VALUE_TEXT, TEXT_VALUE_BODIES) == []
end
