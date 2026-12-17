# Compares the new reader with the parser of Julia.

include("JuliaReader.jl")

# The new reader knows more rules than the syntax. These are parts of the messages of these rules.
const LANGUAGE_RULES = r"before it has a value|can never run|two times|ends without|is a variable here|needs (a|one|two|\d) value|`0 - value`|no loop is around|gives no value|no definition|nothing uses this value|can not be a name|Julia uses it|is a (type|function) of the language|there are two|number of values|C takes and gives|empties the array"
# It also rejects some forms on purpose: a name with other letters than those of ASCII, a text with other signs after `\\`, `const`
# before a new line, a name in parentheses after `for`, and a bracket after the head of a construct in the same line.
const FORM_RULES = r"a name holds only the letters|a text has the form|write a loop as|write a constant as|missing before this bracket|missing after this text"
# `in`, `isa` and `where` are no names, a keyword is no type, a name after a `.` has no `:` and stands after one new line at most, and
# a product has its `*`.
const STRICTER_TEXTS = r"\b(in|isa|where)\b|::\s*(break|return|continue|function)\b|\.\s*(:|\n\s*\n)|\d[a-zA-Z_(]|([)\]}]|true|false)[\w(]"

is_stricter(text, messages) = occursin(STRICTER_TEXTS, text) || any(message -> occursin(LANGUAGE_RULES, message) || occursin(FORM_RULES, message), messages)
find_messages(text) = NewCompiler.read_definitions(text, NewCompiler.make_names()).error_messages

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

# Each piece comes into the place of the `|` in each text.
const PIECES = [
    " if x < 1", "else", " else", "if", "elseif x", "end", " end", "\n\n", " -1", "-1", " - 1", "- 1", "*1", "* 1", " *1", "<1", "< 1",
    "== 1", "(1)", " (1)", "((1))", "()", " ()", ",", " ,", ", x", "true", " true", "true.x", "x.y", " x.y", ".y.z", ". y", " . y", ".1",
    "1.", " 1.x", "_", "__", " f(x)", "f(x)", "f (x)", "\n + 1", " +\n 1", "=x", "==x", "= = x", "\n\n.y", "#=c=#", "#=c=#(1)",
    " #=c=# (1)", "#=c=#.y", "::", "::Bool", ":: Bool", "\n::Bool", "1_0", "0x1", "1e1", "1 2", "\r\n", "\t", ";", ";;", " ;", "\\", "é",
    "@", "@ m", "(y = 1)", " (y = 1)", "[y = 1]", " [1]", "{1}", ".x", " .x", "' ", " '", "\"a\"", " \"a\"", "::Int(y = 1)",
    "::Int (y = 1)", "::Int[1]", "::Int{1}", "::Int.x", "::Int'", "::Int\"a\"", "y = 1", " y = 1", "::Int y = 1", "+ 1", " + 1",
    "::Int + 1", "1", " 1; y = 1", ";y = 1", ", y = 1", " where y", ":y", "-> 1", " = 1", "::Int = 1", "::Int::Int", "...", "::Int...",
    "!", "[1]", "[]", "[1, 2]", "[1,]", "[\n1\n]", "[x -1]", "[x - 1]", "[x\n-1]", "[x - \n1]", "[x]x", "[x](1)", "[end]", "[x; x]", "[x x]", "[x for x in x]",
    " [x]", "[x].y", "[x][1]", "[(x -1)]", "[f(x -1)]", "[x ,\n x\n, x]", "\"a\"f(1)", "\"a\" f(1)", "{Int}", "{Int}[]", "{Int,}", "{Int, Int}", "{ Int }",
    "{Vector{Int}}", "for y in x\nend", "for y in 1:x end", "for y = 1:x end", "for (y) in x end", "for y in x, z in x end", "for y in 1:2:3 end",
    "for y in x (z) end", "for y in x f(y) end", "for\ny in\nx\nend", "for y\nin x end", "for y in (1:x) end", "for y in x if true end end",
    "while x\nend", "while x; end", "while\nx\nend", "while x f(x) end", "while x (f(x)) end", "while true break end", "while true x = 1 end", "while end",
    "break", "continue", " break", "&& x", "|| x", " && x || x", "&x", " &x", " & x", "| x", "! x", "!(x)", "!(x, x)", "!x == x", "&(x, x)", "&&(x, x)",
    " != x", " <= x", " < x < x", "<< x", ">>> x", ">> x", " % x", "\"\"", "\"a\\\"\\\\\"", "\"a\\x41\"", "\"a\nb\"", "\"a\rb\"", "\"a\\\n b\"", "\"\$x\"", "\"\"\"\"\"\"",
    "\"é…\"", "\"\xff\"", "\"\u202e\"", "\"\0\"", "const A = 1", "const A = -1", "const A = - 1", "const A = \"a\"", "const A = B", "const A::Int = 1", "const A, B = 1",
    "const A = B = 1", "const\nA = 1", "const (A) = 1", "mutable struct B x::Int end", "mutable\nstruct B end", "mutable", "struct B const x::Int end",
    "ccall((:f, L), Int, (Int,), x)", "ccall((:f, L), Int, (Int), x)", "ccall((:f, L), Cvoid, ())", "ccall((:f, L), Cvoid, (),)", "ccall((:f, \"L\"), Int, ())",
    "ccall(:f, Int, ())", "ccall((:f, L,), Int, (Ptr{UInt8}, Int,), x, x,)", "ccall((: f, L), Int, ())", "ccall((f, L), Int, ())", "ccall((:f, L), Int)",
    "ccall((:f, L), Int, (Int,), x...)", "ccall((:f, L), (Int,), (Int,), x)", "ccall((:f, L), Int, (Int,), x; y)", "ccall((:f, L), Int, (Int,), x) + 1",
    "ccall", " push!(x, 1)", "error(\"a\")", "String(copy(x))", "String(x)", "Int(x)", "Vector{Int}(x)", "xor(x, x)", "length(x)", "copy", "@m", "::Int@m", "#c\n", "y", "\$x", "::Int\$x", "::Int!", "!x", "\\x", "'x'", "`a`", "\n(y = 1)", "::Int\n(y = 1)", "::Int\n.x"]
const PLACES = [
    "function f(x::Int)|\n return x\nend", "function f(x::Int)\n if x < 1|\n  return 1\n end\n return x\nend",
    "function f(x::Int)\n if x < 1\n  return 1\n else|\n  return 2\n end\n return x\nend", "function f(x::Int)\n y = x|\n return x\nend",
    "function f(x::Int)\n if true\n return x\n end|\n return x\nend", "function f(x::Int)\n y = f(x)|\n return x\nend",
    "function f(x::Int)\n y = (x)|\n return x\nend", "function f(x::Int|)\n return x\nend", "function f|(x::Int)\n return x\nend",
    "function f(x::Int)\n y = x +|\n return x\nend", "struct A|\n x::Int\nend", "struct A\n x::Int|\nend", "struct A\n x|::Int\nend",
    "function f(x::Int)\n return x|\nend", "function f(x::Int)\n return|\nend", "function f(x::Int)\n return x\nend|",
    "function f(x::Int)\n y = x.|\n return x\nend", "function f(x::Int)\n y| = x\n return x\nend",
    "function f(x::Int)\n y = -|\n return x\nend", "function f(x::Int)\n y = f(x,|)\n return x\nend",
    "function f(x::Int)\n y = f(| x)\n return x\nend", "function f(x::Vector{Int})\n x[|1] = 1\nend", "function f(x::Vector{Int})\n x[1|] = 1\nend",
    "function f(x::Vector{Int})\n y = [x|]\nend", "function f(x::Vector{Int})\n y = [|x]\nend", "function f(x::Vector{Int})\n y = [x,|]\nend",
    "function f(x::Vector{Int})\n |\nend", "function f(x::Vector{Int})\n for y in x|\n  f(y)\n end\nend", "function f(x::Int)\n while x|\n  f(x)\n end\nend",
    "function f(x::Vector|)\nend", "function f(x::Int)\n return |\nend", "|", "function f(x::Int)\n x = Vector|\nend", "function f(x::Int)\n x.y| = 1\nend",
    "function f(x::Int)\n x = g(x, |)\nend"]

"The text of each definition of the compiler."
function read_compiler_definitions()
    texts = String[]
    for file in CompilerInJulia.FILES
        text = read(joinpath(CompilerInJulia.FOLDER, file * ".jl"), String)
        reading = NewCompiler.read_definitions(text, NewCompiler.make_names())
        append!(texts, (String(codeunits(text)[definition.first:definition.last]) for definition in reading.definitions))
    end
    return texts
end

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
    append!(empty!(EXTRA_TOKENS), JULIA_TOKENS)
    result = compare_readers(mutate(random, rand(random, sources)) for _ in 1:(10 * count))
    @test result.different == 0
    @test result.accepted > count ÷ 2
    @test result.rejected > 2 * count
end
