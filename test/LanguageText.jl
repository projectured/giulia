# The texts that use the whole language: programs, the definitions of the compiler, and pieces of text for each place of a definition.

const TEXT_FUNCTIONS = read(joinpath(CompilerInJulia.FOLDER, "Text.gl"), String)
const LANGUAGE_PROGRAM = TEXT_FUNCTIONS * read(joinpath(@__DIR__, "LanguageProgram.gl"), String)

# Each form of a closure, of a local function, of the call of a value, and of the type of a value.
const CLOSURE_PROGRAM = """
    # Sum the places of the boxes.
    function sum_places(boxes::Vector{Box}, limit::Int, show!)::Int
        total = 0
        count = 0                                # the boxes that count
        # A local function with one value, and one with a block.
        is_wide(box) = box.size > limit
        function add!(size::Int)::Int            # adds one
            total = total + size
            size > limit || return 0
            return add!(size - limit)
        end
        each(boxes) do box                       # each box
            # only the wide ones
            is_wide(box)::Bool || return
            add!(box.size)
            show!(box.name)
        end
        each(() -> (count = count + 1), boxes)
        each(box -> is_wide(box) && push!(boxes, box), boxes)
        sizes = map(boxes, function (box::Box, scale::Int)
            size = box.size * scale
            return size
        end)
        return total + count
    end

    function make_tools(limit, tools::Vector{Tool})
        tools[1].show(limit)(2)
        tools[1].width::Int > (limit - 1)::Int && tools[1].show(limit)
        choose = (a, b::Int) -> a -> b -> a + b + limit
        if any(tools) do tool
            size = tool.width
            return size > limit && !tool.is_open(size)::Bool
        end
            return [() -> nothing, choose(1, 2), x -> x, (::Int, x) -> x]
        end
        return call(limit; on_click = (x::Int) -> x, on_key = function (key, count)
            # The keys come one by one.
            for index in 1:count
                push!(key, index)
            end
            return map(key) do
                return try_all(key)
                # the last one
            end
        end, name = :tools)
    end
    """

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
    "; size = 2", "; size", "size = 2,", "; size::Int = 2", "; a.b", "; size = 2; color = 3", "; size = 2, size = 3", " push!(x; a = 1)", "f(x; a = 1)",
    "x -> x", " -> x", "(x) -> x", "(x, y::Int) -> x", "() -> 1", "() -> begin end", "x -> begin f(x) end", "x -> begin\n y = x\n return y\nend", "::Int -> 1", "x::Int -> x", "(x)::Int -> x", "((x)) -> x", "((x, y)) -> x", "(x,) -> x",
    "(x; y) -> x", "(; y) -> x", "(x = 1) -> x", "(x...) -> x", "x -> y = 1", "x -> y -> x", "x -> x, y", "x -> (x; y)", "x ->\n x", "(x)\n-> x", "x -> return", "x -> return x", "x -> x || return 1", "x -> push!(x, 1)", "x -> x && push!(x, 1)",
    "x -> if x return 1 end", "x -> for y in x f(y) end", "x -> while x end", "x -> try f(x) catch end", "-x -> x", "!x -> x", "x.y -> x", "f(x) -> x", "x + y -> y", "x -> x + 1", "(x -> x)(1)", "(x -> x).y", "[x -> x]", "[x -> begin f(x) end]",
    "x[y -> begin f(y) end]", "x[y -> y]", "x -> x::Int", "x -> x where T", "x --> y", "x[begin]", "[begin f(x) end]", "x[f(end)]", "f(return, 1)", "f(x -> return, 1)",
    " do y\n f(y)\nend", " do\nend", " do; end", " do y f(y) end", " do y, z::Int\n return y\nend", " do y,\n z\n return y\nend", " do (y, z)\n return y\nend", " do y...\n return y\nend", " do y = 1\nend", "\ndo y\nend", " do y\nend.z", " do y\nend(1)",
    " do y\nend + 1", " do y\nend[1]", " do y\nend do z\nend", " f(x) do y f(y) end", "f(x; a = 1) do y f(y) end", "(f(x)) do y\nend", "x.f(1) do y f(y) end", "f(1)(2) do y f(y) end", "x[1] do y\nend", "[f(x) do y f(y) end]", "f(f(x)\ndo y\nend)",
    "function (y)\n return y\nend", " function (y) f(y) end", "function(y) end", "function (y)::Int return y end", "function () end", "function g(y) f(y) end", "function g(y)::Int\n return y\nend", "function (g)(y) f(y) end", "function (y) (y) end", "function (y)\n (y).z = 1\nend",
    "function (g(y)) f(y) end", "function g end", "function (y) f(y) end(1)", "function (y) f(y) end.z", "function (y) f(y) end + 1", "function (y; z) f(y) end", "function (y) where T f(y) end", "function\n(y) f(y) end", "f(function (y)\n f(y)\nend, 2)",
    "g(y) = y", "g(y)::Int = y", "g(y) = begin f(y) end", "g(y) = begin\n f(y)\n return y\nend", "g(y) = h(z) = y", "g(y) = (z = y)", "g(y, z = 1) = y", "g(y...) = y", "g(y) = y; g(z, y) = y", "g(y) = g(y)", "g = y -> g(y)", "x(y) = y", "(g(y) = y)", "g(y) += 1", "x.g(y) = y",
    "x(1)", "x.f(1)", " x.f(1)", "f(1)(2)", "x[1](2)", "(x)(1)", "(5)(x)", "(true)(1)", "(\"a\")(1)", "(:a)(1)", "('a')(1)", "[1](2)", "Int[](1)", "(x + 1)(2)", "x.f(a = 1)", "x.f(; a = 1)", "x.f(x...)", "x(y; a = 1)",
    "::Int::Int", "(x)::Int", "f(x)::Int", " f(x)::Int", "-1::Int", "- 1::Int", "-x::Int", "!x::Bool", "1::Int", "1.5::Float64", "\"a\"::String", ":a::Symbol", "'a'::Char", "x::Int ^ 2", "2 ^ x::Int", "x::Int.y", "(x::Int).y", "x.y::Int", "x[1]::Int", "[x::Int]", "(x + 1)::Int",
    "x[]", "x[1, 2]", "x[1, 2] = 3", "x[] = 3", "f(x)[]", "x[1][]", "Int[] = 1", "x[1; 2]", "x[1, y = 2]", "x[1, 2,]", "getindex(x, 1)", "setindex!(x, 1, 2)", "isless(x, x)",
    " Base.length", " Base.:(==)", " Base.:+", " Base.:length", " Base.:(length)", " Base.:!", " Base.sin", " Base.Int", " Base.error", " Main.length", " Base.length.x", " Base . length", " Base.:(===)", " Base.:(", " Base.:",
    "x::Vector{Int}[1]", "x::f(x)", "f(x)::Int = 1", "x.y::Int = 1", "x::(Int) -> x", "x::Int < 2", "x::Int:3",
    "[end - 1]", "[x[end] + end]", "[end][end]", "[end].y", "[end](1)", "[end]end", "[y -> end]", "[end end]", "(end)", "[(end)]", "[f(end - 1, end)]", "[:end]", "[\nend\n]",
    "[1:2]", "Int[1, 2]", "Int[1]", "Int[1,]", "Int[1; 2]", "Int[a = 1]", "Int[end]", "Cint[x, x]", "Vector{Int}[[x], [x]]", "Vector{Int}[]", "Union{Int,Nothing}[x, x]", "Ptr{UInt8}[C_NULL]",
    "f(x)[1, 2]", "x.y[1, 2]", "[1][1, 2]", "Vector{Int}(undef, 3)", "Vector{Int}(undef, 3).x", "Vector{Int}(undef)", "Vector{Int}(3, undef)", "Vector{Int}(undef, 3, 4)",
    "Vector{Int}(undef, n = 3)", "Vector{Int}(undef; n = 3)", "Vector{Int}()", "Vector(undef, 3)", "Vector{Int} (undef, 3)", "undef", "f(undef)",
    "for y in 1:2:3:4 end", "for y in (1:2:3) end", "for y in x[end]:-1:1 end", "for y = x:x:x end", "for y in 1:(2:3) end", "for y in (1:2):3 end", "for y in 1:2:\n3 end",
    "\"\"\"a\"\"\"", "\"\"\"\n a\n  b\n \"\"\"", "\"\"\"\n a\n  b\"\"\"", "\"\"\"a \"b\" \\\"c\\\"\"\"\"", "\"\"\"\$x\"\"\"", "\"\"\"\n\"\"\"", "\"\"\"\"a\"\"\"", "\"\"\"a\\\nb\"\"\"", "\"\"\"a\"\"\"b",
    "\"\\x4\"", "\"\\x\"", "\"\\xg\"", "\"\\xff\"", "\"\\x414\"", "\"\\u00e9\"", "\"\\ue9 e\"", "\"\\U1F600\"", "\"\\U110000\"", "\"\\ud800\"", "\"\\x00\"", "\"\\u0\"", "\"\\x1b[0m\"", "\"\\e\"", "\"\\101\"",
    "'\\u41'", "'\\u00e9'", "'\\U1F600'", "'\\xff'", "'\\x00'", "'\\x4'", "'\\x414'", "'\\x41b'", "'\\ud800'", "'\\xc3\\xa9'", "'\\u'"]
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
    "function f(x::Int)\n x = g(x, |)\nend", "function|(x::State, y::State)\n return x\nend"]

# The parts of a text in quotes: letters, spaces and new lines, the signs after `\` that the language knows, and some that it does not know.
const TEXT_PARTS = ["a", "word", "é", "😀", " ", "  ", "    ", "\t", "\n", "\n", "\n    ", "\n        ", "\n\t", "\n\n", "\\n", "\\t", "\\r", "\\\\", "\\\"", "\\\$",
                    "\"", "\"\"", "'", "\\x41", "\\x9", "\\xff", "\\xc3\\xa9", "\\x7f", "\\u00e9", "\\u20ac", "\\u202e", "\\U1F600", "#", "end"]
const REFUSED_TEXT_PARTS = ["\\e", "\\0", "\\101", "\\x", "\\u", "\\ud800", "\\U110000", "\\\n", "\$a", "\\'", "\\x00"]

"A text in one or in three quotes, or a character, with random parts. The language refuses some of them, and Julia too."
function make_random_literal(random)
    # A new line in a character is a form that only Julia takes.
    rand(random) < 0.15 && return "'$(rand(random, filter(!contains('\n'), TEXT_PARTS)))'"
    quotes = rand(random) < 0.7 ? "\"\"\"" : "\""
    parts = [rand(random) < 0.02 ? rand(random, REFUSED_TEXT_PARTS) : rand(random, TEXT_PARTS) for _ in 1:rand(random, 0:12)]
    return quotes * join(parts) * quotes
end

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
