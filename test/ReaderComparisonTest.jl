# Compares the new reader with the parser of Julia.

load_helpers("Example", "JuliaReader", "LanguageText", "RandomEdit", "RandomProgram")

# The new reader knows more rules than the syntax. These are parts of the messages of these rules.
const LANGUAGE_RULES = r"before it has a value|can never run|two times|ends without|is a variable here|needs (a|one|two|\d) value|`0 - value`|no loop is around|gives no value|no definition|nothing uses this value|can not be a name|Julia uses it|is a (type|function) of the language|there are two|number of values|C takes and gives|empties the array"
# It also rejects some forms on purpose: a name with other letters than those of ASCII, a text with other signs after `\\`, `const`
# before a new line, a name in parentheses after `for`, and a bracket after the head of a construct in the same line.
const FORM_RULES = r"a name holds only the letters|a text has the form|write a loop as|write a constant as|missing before this bracket|missing after this text"
# `in`, `isa` and `where` are no names, a keyword is no type, a name after a `.` has no `:` and stands after one new line at most, and
# a product has its `*`.
const STRICTER_TEXTS = r"\b(in|isa|where)\b|::\s*(break|return|continue|function)\b|\.\s*(:|\n\s*\n)|\d[a-zA-Z_(]|([)\]}]|true|false)[\w(]"

is_stricter(text, messages) = occursin(STRICTER_TEXTS, text) || any(message -> occursin(LANGUAGE_RULES, message) || occursin(FORM_RULES, message), messages)
find_messages(text) = Compiler.read_definitions(text, Compiler.make_names()).error_messages

"""
Read texts with the new reader and with the parser of Julia. Return how many texts both accept with equal trees, both reject, only the
new reader rejects because of a rule of the language, and how many differ.
"""
function compare_readers(texts)
    accepted = rejected = stricter = different = 0
    for text in texts
        expected, result = JuliaReader.describe_definitions(text), describe_definitions(text)
        if expected === nothing && result === nothing
            rejected += 1
        elseif expected !== nothing && expected == result
            accepted += 1
        elseif expected !== nothing && result === nothing && is_stricter(text, find_messages(text))
            stricter += 1
        else
            different += 1
            println("The readers differ:\n$text\nthe parser of Julia: $expected\nthe new reader: $result\n$(join(find_messages(text), '\n'))\n")
        end
    end
    return (; accepted, rejected, stricter, different)
end

# Tokens from the whole syntax of Julia.
const JULIA_TOKENS = [
    EXTRA_TOKENS; "[ ] { } ; : && || ! -> => \" ' 0x1 1.5 2_0 1__2 007 # #= =# for while begin do in isa where @m \$ ? += ... .. .+ -- % / ^ <= != === mutable" |> split;
    "abstract type const _ ` \\ | ~ let try module quote global <: |> & a! a!=b 1e5 2f 3x \"a\" 'c' break import macro .x ::Int ÷ é .= () [1] // << > :a (x,)" |> split;
    "\n# c\n"; "\r"; "\t"; "end end"; "9223372036854775808"; "-9223372036854775808"; "- 1"; "x ? 1 : 2";
    "for x in" ; "while x"; "for i in 1:2"; "break"; "continue"; "\"\""; "\"\\n\""; "\"\\\$\\\\\""; "\"a\$b\""; "\"\"\"a\"\"\""; "\"é\\x\""; "'a'"; "x[1]"; "x[1] ="; "x.y ="; "Int[]";
    "Vector{Int}[]"; "[1, 2]"; "[x -1]"; "[x - 1]"; "Vector{"; "Ptr{UInt8}"; "const x ="; "mutable struct"; "xor"; "push!(x, 1)"; "error(\"a\")";
    ">>>"; "<<"; ">>"; "!="; "!x"; "x:y"; "ccall((:f, L), Int, (Int,), 1)"; "(:f, L)"; "(Int,)"; "end"; "function f()"; "return"]

@testset "the reader agrees with the parser of Julia" begin
    definitions = read_compiler_definitions()
    @test length(definitions) > 400
    @test compare_readers(definitions) == (; accepted = length(definitions), rejected = 0, stricter = 0, different = 0)
    result = compare_readers(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test result.different == 0
    @test result.accepted > 400
    @test result.rejected > 3000
    random = MersenneTwister(11)
    count = parse(Int, get(ENV, "GIULIA_READER_TEXTS", "1000"))
    programs = [make_random_program(random) for _ in 1:count]
    @test compare_readers(programs) == (; accepted = count, rejected = 0, stricter = 0, different = 0)
    long_definitions = filter(text -> ncodeunits(text) > 200 && !startswith(text, "const"), definitions)
    sources = [split_tokens(text) for text in [split(EXAMPLE, "\n\n"); long_definitions]]
    result = compare_readers(mutate(random, rand(random, sources); extra_tokens = JULIA_TOKENS) for _ in 1:(10 * count))
    @test result.different == 0
    @test result.accepted > count ÷ 2
    @test result.rejected > 2 * count
end
