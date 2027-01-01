# `write_code_text`, the text of a `Code` for the compiler: `parse_code` of this text gives the same tree again. `convert_julia_code`, the code of the language for a tree of the parser of Julia.

load_helpers("LanguageText", "JuliaCode", "CodeTexts", "WrittenCode")

# The files are no part of the compiler, but they use its functions.
foreach(name -> Base.include(CompilerInJulia, joinpath(dirname(@__DIR__), "parser", name)), ("CodeWriter.gl", "JuliaCode.gl"))

write_code_in_julia(code) = invokelatest(CompilerInJulia.write_code_text, code)
convert_in_julia(code) = invokelatest(CompilerInJulia.convert_julia_code, code)

"The tree of Julia for a text as a `Code` without lines."
function read_julia_tree(text)
    tree = make_code_in_julia(drop_lines(Meta.parseall(text)))
    return length(tree.args) == 1 ? only(tree.args) : tree
end

"Texts with a short form whose tree has a value that runs one time, or a `break` that ends more than one loop."
const ONE_TIME_TEXTS = ["a < f(x) < b", "a < b < f(x) < c", "a < f(x) < b < c < g(x) <= d", "f(x) < g(x) < h(x)", "a < b[1] == c != d.e", "(a < f(x) < b) && c", "c || a < f(x) < b", "a <: f(x) <: b", "a in f(x) in b", "a < f(b < g(x) < c) < d",
    "a < 1 + f(x) < b", "a < (b && c) < d", "f(a < g(x) < b; size = a < g(x) < b)", "x[f(1)] += 1", "x[f(1), 2, g(3)] *= a + b", "x[end] -= 1", "x[f(end)] += 1", "x.y[i] += 1", "f(x).y ÷= 2", "f(x).y[end] <<= 2", "x[a...] += 1", "x[f(a)...] |= 1",
    "f(x)[] += 1", "x[y[f(1)]] ^= 2", "x[Int(a < f(x) < b)] += g(a < f(x) < b)", "x[f(1)] = x[f(1)] + 1", "g() do\n x[f(1)] += 1\nend", ":(a < f(x) < b)", "quote\n x[f(1)] += 1\n a < f(x) < b\nend",
    "for i in a, j in b\n c && break\nend", "for i in a, j in b\n c(i, j)\nend", "for i in a, j in b, k in c\n if d\n  break\n else\n  continue\n end\nend", "for i in a\n for j in b, k in c\n  break\n end\nend", "for i in a, j in b\n for k in c\n  break\n end\nend",
    "for i in a, j in b\n for k in c\n  break\n end\n d && break\nend", "for i in a, j in b\n while c\n  break\n end\n try\n  break\n catch\n  d\n end\nend", "for i in a\n for j in b\n  break\n end\nend", "while a\n for i in b, j in c\n  break\n end\n break\nend",
    "for (a, b) in c, d in e\n break\nend",
    "x -> @inline begin\n y = x\n return y\nend", "x -> (g(y) = y;)", "a[(g(x) = x; g(1))]", "a[f((b; c))]", "(a, (b += 1))", "f((a.b += 1), (a[1] *= 2))", "begin\n @label a\n b && @goto a\n c || @goto a\nend", "x -> begin\n if x\n  @goto a\n end\n @label a\n return x\nend", "quote\n @label a\n @goto a\nend",
    "a ? (@goto b) : c", "begin\n (a; @goto b)\n @label b\nend", "@m @label a", "@isdefined(a) && f(@isdefined(b))", "@m begin\n @label a\n b && @goto a\nend", "f(begin\n g(x) = x\n g(1)\nend)", "a ? (return 1) : b", "a ? b : return 1", "for i in a\n c ? break : continue\nend", "x[a ? 1 : 2] += f(1)", "1 + (a ? b : c)", "let a = 1\n x[f(a)] += 1\nend", "(x -> let a = x\n a\nend, 1)", "f(x) = x ? 1 : 2", "f(x)::Int = g(x)",
    "function f(x)\n x\nend", "function f(x)\n return x\nend", "x -> begin\n g(y) = y + 1\n g(x)\nend", "let f(x) = x, g(y::T) = y\n f(g(1))\nend", "a < 0x1f < b", "a < UInt8(31) < b", "f(x) < 0xffffffffffffffff < g(x) < 0x0102 < b", "x[0x01] += f(1)", "x[UInt8(1), 0x01] += 1", "x[f(1), 0xff, 0x00000001] += 1", "a < 1:2:n < b", "1:2:3", "(1:2):3", "1:(:(2)):3", "\"\$(\"a\")b\"", "\"a\$(\"b\")\$c\""]

"""
Count the texts that `parse_code` reads, and print each one whose tree has a text with another tree. A text with a definition in the call of a macro does not count when it stands in a
function with a name: the reader takes it in `f(x) = …` and refuses it in `function f(x)`, which is the form of the writer.
"""
function count_written_codes(texts)
    same = different = 0
    for text in texts
        code = try
            parse_code_in_julia(text)
        catch exception
            nameof(typeof(exception)) === :CodeException ? continue : rethrow()
        end
        written = write_code_in_julia(code)
        found = try
            parse_code_in_julia(written)
        catch exception
            nameof(typeof(exception)) === :CodeException ? exception : rethrow()
        end
        is_same_code(make_expression(code), make_expression(found)) && (same += 1; continue)
        found isa Exception && endswith(found.message, CompilerInJulia.DEFINITION_IN_CALL_FORM) && continue
        different += 1
        println("The text of the code has another tree:\n", text, "\nThe text:\n", written, "\n", repr(found))
    end
    return (; same, different)
end

"""
A tree without the `return` before each last value of a function and of a task. In Julia, a block of lines gives its last value without a `return`, so `convert_julia_code` puts one there, and `parse_code` of the same text has none.
"""
drop_last_returns(value) = value

const TASK_NAMES = (Symbol("@async"), Symbol("@spawn"), Expr(:., :Threads, Expr(:quote, Symbol("@spawn"))))

function drop_last_returns(code::Expr)
    args = map(drop_last_returns, code.args)
    (code.head in (:->, :function, :macro) && length(args) == 2 || code.head === :macrocall && args[1] in TASK_NAMES) && (args[end] = drop_last_return(args[end]))
    return Expr(code.head, args...)
end

drop_last_return(value) = value

function drop_last_return(statement::Expr)
    (; head, args) = statement
    head === :return && args[1] !== nothing && return drop_last_return(args[1])
    head === :block && !isempty(args) || return Expr(head, [is_path(head, index) ? drop_last_return(part) : part for (index, part) in enumerate(args)]...)
    last_part = drop_last_return(args[end])
    return length(args) == 1 && Meta.isexpr(last_part, :block) ? last_part : Expr(:block, args[1:end-1]..., last_part)
end

is_path(head, index) = head === :if && index > 1 || head === :let && index == 2 || head === :try && index in (1, 3)

"Count the texts for which `convert_julia_code` gives the tree of `parse_code` from the tree of `Meta.parseall`."
function count_julia_trees(texts)
    same = refused = different = 0
    for text in texts
        code = find_code(text)
        code === nothing && continue
        tree = read_julia_tree(text)
        converted = try
            convert_in_julia(tree)
        catch exception
            nameof(typeof(exception)) === :CodeException ? (refused += 1; continue) : rethrow()
        end
        is_same_code(drop_last_returns(make_expression(code)), drop_last_returns(make_expression(converted))) && (same += 1; continue)
        different += 1
        println("The tree of Julia has another code:\n", text, "\nIts code:\n", write_code_in_julia(converted))
    end
    return (; same, refused, different)
end

"The code of a text, or `nothing` for a text that is not in the language."
find_code(text) = try
    parse_code_in_julia(text)
catch exception
    nameof(typeof(exception)) === :CodeException ? nothing : rethrow()
end

make_code_in_julia(tree) = tree isa Expr ? invokelatest(CompilerInJulia.Code, tree.head, Any[make_code_in_julia(part) for part in tree.args]) : tree

"The message of the error for a tree that has no text."
function find_code_refusal(tree)
    try
        return "no error, but the text " * write_code_in_julia(make_code_in_julia(tree))
    catch exception
        nameof(typeof(exception)) === :CodeException ? exception.message : rethrow()
    end
end

@testset "the text of a code gives the same tree" begin
    for texts in (CODE_TEXTS, STATEMENT_TEXTS, ONE_TIME_TEXTS)
        @test count_written_codes(texts) == (; same = length(texts), different = 0)
    end
    @test count_written_codes(WRITTEN_TEXTS).different == 0
    for program in (CLOSURE_PROGRAM, TUPLE_PROGRAM, NAMED_TUPLE_PROGRAM, LIST_CALL_PROGRAM, TYPE_PARAMETER_PROGRAM, TASK_PROGRAM, MACRO_PROGRAM, COMMAND_PROGRAM)
        definitions = split_expressions(program)
        @test count_written_codes(definitions) == (; same = length(definitions), different = 0)
    end
    random = MersenneTwister(17)
    result = count_written_codes(make_random_code_text(random) for _ in 1:5000)
    @test result.different == 0 && result.same > 4900
    @testset "the text of a tree of the parser of Julia has the tree of the language" begin
        @test count_julia_trees(WRITTEN_TEXTS).different == 0
        @test count_julia_trees([CODE_TEXTS; STATEMENT_TEXTS; ONE_TIME_TEXTS]) == (; same = length(CODE_TEXTS) + length(STATEMENT_TEXTS) + length(ONE_TIME_TEXTS), refused = 0, different = 0)
        result = count_julia_trees([make_random_code_text(random) for _ in 1:200])
        @test result.different == 0 && result.same > 150
    end
    @testset "a function gives the value of its last statement only in a tree of Julia" begin
        # The right text has the code of the language for the tree of the left one.
        for (text, code) in ("x -> x" => "x -> x", "x -> begin\n x\nend" => "x -> x", "x -> (y = x; y)" => "x -> begin\n y = x\n return y\nend", "x -> begin\n y = x\n f(y)\nend" => "x -> begin\n y = x\n return f(y)\nend",
                             "map(a) do x\n f(x)\nend" => "map(a) do x\n return f(x)\nend", "function (x)\n x\nend" => "x -> x", "function f(x)\n x\nend" => "f(x) = x", "f(x) = begin\n g(x)\n x\nend" => "function f(x)\n g(x)\n return x\nend",
                             "x -> if x\n a\nelseif b\n c\nelse\n f(d)\nend" => "x -> if x\n return a\nelseif b\n return c\nelse\n return f(d)\nend", "x -> let y = x\n y\nend" => "x -> let y = x\n return y\nend",
                             "x -> try\n f(x)\ncatch\n 0\nend" => "x -> try\n return f(x)\ncatch\n return 0\nend", "x -> println(x)" => "x -> println(x)", "x -> for y in x\n f(y)\nend" => "x -> for y in x\n f(y)\nend",
                             "@async begin\n y = x\n f(y)\nend" => "@async begin\n y = x\n return f(y)\nend", "@async f(x)" => "@async f(x)", "@async (y = x; y)" => "@async begin\n y = x\n return y\nend",
                             "@async if x\n a\nelse\n b\nend" => "@async if x\n return a\nelse\n return b\nend", "@async for y in x\n f(y)\nend" => "@async for y in x\n f(y)\nend", "@async begin\n println(x)\nend" => "@async begin\n println(x)\nend",
                             "x -> x && return 1" => "x -> x && return 1", "x -> return x" => "x -> x", "let f(x) = (y = x; y)\n f(1)\nend" => "let f(x) = begin\n y = x\n return y\nend\n f(1)\nend",
                             "(a = a + 1,)" => "(; a = a + 1)", "((a += 1),)" => "((a += 1),)", "f(x, y) = g(x)" => "f(x, y) = g(x)", "(x, y) -> g(x)" => "(x, y) -> g(x)")
            @test (text, make_expression(convert_in_julia(read_julia_tree(text)))) == (text, make_expression(parse_code_in_julia(code)))
        end
        # The writer knows only the language. There, the block of a closure without a `return` gives no value.
        @test find_code_refusal(drop_lines(Meta.parse("x -> x"))) == "a `Code` with the head `->` and 2 parts is no code of the language; `parse_code` gives the code of a text"
        @test write_code_in_julia(read_julia_tree("(x, y) -> g(x)")) == "function (x, y)\ng(x)\nend"
    end
    @testset "a tree that no text has is an error" begin
        for head in (:comparison, :do, :elseif, :comment, :macro_call, :+=)
            @test find_code_refusal(Expr(head, :a, :b)) == "a `Code` with the head `$head` and 2 parts is no code of the language; `parse_code` gives the code of a text"
        end
        @test find_code_refusal(Symbol("if")) == "`if` is no name"
        @test find_code_refusal(Expr(:call, Symbol("a b"), 1)) == "`a b` is no name"
        @test find_code_refusal(Expr(:(=), Symbol("a = 1; b"), 2)) == "`a = 1; b` is no name"
        @test find_code_refusal(Expr(:macrocall, Symbol("@a b"), 2)) == "`@a b` is no name of a macro"
        @test find_code_refusal(Expr(:call, :+, 1, [1, 2])) == "a value of the type Vector{Int64} has no text in the language; give it to the code as a value with a name"
        @test find_code_refusal(Expr(:while, :a, :b)) == "a `Code` has no block where a statement needs one"
        # A value that runs one time has a text only in a chain of comparisons and in an update.
        first_use, second_use = Expr(:kept, 1, Expr(:call, :f, :x)), Expr(:kept, 1)
        for tree in (Expr(:call, :g, first_use, second_use), Expr(:&&, Expr(:call, :+, :a, first_use), Expr(:call, :<, second_use, :b)), Expr(:(=), Expr(:ref, :x, second_use), Expr(:call, :<, Expr(:ref, :x, first_use), 1)))
            @test startswith(find_code_refusal(tree), "a `Code` with the head `kept` and ")
        end
        @test startswith(find_code_refusal(Expr(:&&, Expr(:call, :<, :a, first_use), Expr(:call, :<, Expr(:kept, 2), :b))), "a `Code` with the head `&&` and 2 parts is no code")
        @test find_code_refusal(Expr(:while, :a, Expr(:block, Expr(:break, 2)))) == "a `break` ends 2 loops here, and the language has no text for it"
        @test write_code_in_julia(make_code_in_julia(Expr(:call, :-, -1, -2.5))) == "(-1) - (-2.5)"
        @test write_code_in_julia(make_code_in_julia(Expr(:call, :f, "a \$b \"c\""))) == "f(\"a \\\$b \\\"c\\\"\")"
    end
end
