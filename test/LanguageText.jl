# The texts that use the whole language: programs, the definitions of the compiler, and pieces of text for each place of a definition.

const TEXT_FUNCTIONS = read(joinpath(CompilerInJulia.FOLDER, "Text.gl"), String)
const LANGUAGE_PROGRAM = TEXT_FUNCTIONS * read(joinpath(@__DIR__, "LanguageProgram.gl"), String)

# The server finds the library by its name, so a program names one that each machine has.
const C_PROGRAM = """
    const LIBC = "libc.so.6"
    const LIBC_abs_is_pure = true
    const LIBC_getppid_is_pure = false
    function get_absolute(x::Int32)
        return ccall((:abs, LIBC), Int32, (Int32,), x)
    end
    function get_parent()
        return ccall((:getppid, LIBC), Int32, ())
    end
    function test_absolute()
        return get_absolute(Int32(0 - 5)) == Int32(5)
    end
    function test_parent()
        declares(outside_effect)
        return get_parent() != Int32(0)
    end
    """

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
    "ccall", " push!(x, 1)", "error(\"a\")", "String(copy(x))", "String(x)", "Int(x)", "Vector{Int}(x)", "xor(x, x)", "length(x)", "copy", "@m", "::Int@m", "#c\n", "y", "\$x", "::Int\$x", "::Int!", "!x", "\\x", "'x'", "`a`", "\n(y = 1)", "::Int\n(y = 1)", "::Int\n.x",
    "^2", " ^ 2", "^-2", " ^ -2", "^ -x", "^2^3", "^-2^2", " -2^2", "-2^2", "-x^2", "- x ^ 2", "-(x)^2", "(-2)^2", "!x^2", "^ 1.5", "-1.5^2", "+2^2",
    "^(-2)", "^-(2)", "^+2", " ^\n2", "^ x ^ y", "1.5", "-1.5e3", "1.5f0", ".5", "1e", "1.5e", "1e1_0", "0x1p3", "1e309",
    "'a'", " 'a'", "'\\n'", "'\\''", "'''", "''", "'ab'", "'é'", "'😀'", "'\\x41'", "'\\0'", "'\$'", "'\\\$'", "'\"'", "'\\\"'", "'\t'", "'\\\\'",
    "'a'x", "'a''", "'a'.x", "'a'[1]", "'a'(1)", " 'a' < 'b'", "== 'a'", "'a'end", "Char(x)", "x[1]", "for c in \"ab\" end", "'\xff'",
    ":a", " :a", ":push!", ":end", ":true", ":+", ":(a)", ":1", ":\"a\"", ": a", ":a.b", ":a[1]", ":a :b", ":a:b", "::a", ":a == :b", " ? :a : :b",
    "[:a, :b]", "Symbol(x)", "Symbol(\"a b\")", ":π", ":a'", ":a(1)", ":.", ":.+", ":...", ":&&", ":=", ":-", "[:]", "f(:)",
    ", y::Int = 2", ", y = 2", "; y::Int = 12", "; y = 1", "; y", ";", "; y::Int", " = 1", ", y = 2, z::Int", "; a, b = 1", "; y = x, z = y", " size = 2",
    "; size = 2", "; size", "size = 2,", "; size::Int = 2", "; a.b", "; size = 2; color = 3", "; size = 2, size = 3", " push!(x; a = 1)", "f(x; a = 1)"]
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
        text = read(joinpath(CompilerInJulia.FOLDER, file * ".gl"), String)
        reading = Compiler.read_definitions(text, Compiler.make_names())
        append!(texts, (Compiler.get_read_definition_text(reading, index) for index in eachindex(reading.definitions)))
    end
    return texts
end
