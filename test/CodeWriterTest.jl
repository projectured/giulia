# `write_code_text`, the text of a `Code` for the compiler: `parse_code` of this text gives the same tree again, also for a tree with the short forms of the parser of Julia.

load_helpers("LanguageText", "JuliaCode", "CodeTexts", "WrittenCode")

# The file is no part of the compiler, but it uses its functions.
Base.include(CompilerInJulia, joinpath(dirname(@__DIR__), "parser/CodeWriter.gl"))

write_code_in_julia(code) = invokelatest(CompilerInJulia.write_code_text, code)

"Texts with a short form whose tree has a value that runs one time, or a `break` that ends more than one loop."
const ONE_TIME_TEXTS = ["a < f(x) < b", "a < b < f(x) < c", "a < f(x) < b < c < g(x) <= d", "f(x) < g(x) < h(x)", "a < b[1] == c != d.e", "(a < f(x) < b) && c", "c || a < f(x) < b", "a <: f(x) <: b", "a in f(x) in b", "a < f(b < g(x) < c) < d",
    "a < 1 + f(x) < b", "a < (b && c) < d", "f(a < g(x) < b; size = a < g(x) < b)", "x[f(1)] += 1", "x[f(1), 2, g(3)] *= a + b", "x[end] -= 1", "x[f(end)] += 1", "x.y[i] += 1", "f(x).y ÷= 2", "f(x).y[end] <<= 2", "x[a...] += 1", "x[f(a)...] |= 1",
    "f(x)[] += 1", "x[y[f(1)]] ^= 2", "x[Int(a < f(x) < b)] += g(a < f(x) < b)", "x[f(1)] = x[f(1)] + 1", "g() do\n x[f(1)] += 1\nend", ":(a < f(x) < b)", "quote\n x[f(1)] += 1\n a < f(x) < b\nend",
    "for i in a, j in b\n c && break\nend", "for i in a, j in b\n c(i, j)\nend", "for i in a, j in b, k in c\n if d\n  break\n else\n  continue\n end\nend", "for i in a\n for j in b, k in c\n  break\n end\nend", "for i in a, j in b\n for k in c\n  break\n end\nend",
    "for i in a, j in b\n for k in c\n  break\n end\n d && break\nend", "for i in a, j in b\n while c\n  break\n end\n try\n  break\n catch\n  d\n end\nend", "for i in a\n for j in b\n  break\n end\nend", "while a\n for i in b, j in c\n  break\n end\n break\nend",
    "for (a, b) in c, d in e\n break\nend",
    "x -> @inline begin\n y = x\n return y\nend", "x -> (g(y) = y;)", "a[(g(x) = x; g(1))]", "a[f((b; c))]", "(a, (b += 1))", "f((a.b += 1), (a[1] *= 2))", "f(begin\n g(x) = x\n g(1)\nend)", "a ? (return 1) : b", "a ? b : return 1", "for i in a\n c ? break : continue\nend", "x[a ? 1 : 2] += f(1)", "1 + (a ? b : c)", "let a = 1\n x[f(a)] += 1\nend", "(x -> let a = x\n a\nend, 1)", "f(x) = x ? 1 : 2", "f(x)::Int = g(x)",
    "function f(x)\n x\nend", "function f(x)\n return x\nend", "x -> begin\n g(y) = y + 1\n g(x)\nend", "let f(x) = x, g(y::T) = y\n f(g(1))\nend", "a < 0x1f < b", "a < UInt8(31) < b", "f(x) < 0xffffffffffffffff < g(x) < 0x0102 < b", "x[0x01] += f(1)", "x[UInt8(1), 0x01] += 1", "x[f(1), 0xff, 0x00000001] += 1", "a < 1:2:n < b", "1:2:3", "(1:2):3", "1:(:(2)):3", "\"\$(\"a\")b\"", "\"a\$(\"b\")\$c\""]

"Count the texts that `parse_code` reads, and print each one whose tree has a text with another tree."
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
        different += 1
        println("The text of the code has another tree:\n", text, "\nThe text:\n", written, "\n", repr(found))
    end
    return (; same, different)
end

"Count the texts whose tree of `Meta.parseall` gives the tree of `parse_code`, through the text of the writer."
function count_julia_trees(texts)
    same = refused = different = 0
    for text in texts
        code = find_code(text)
        code === nothing && continue
        tree = make_code_in_julia(drop_lines(Meta.parseall(text)))
        length(tree.args) == 1 && (tree = only(tree.args))
        written = try
            write_code_in_julia(tree)
        catch exception
            nameof(typeof(exception)) === :CodeException ? (refused += 1; continue) : rethrow()
        end
        is_same_code(make_expression(code), make_expression(parse_code_in_julia(written))) && (same += 1; continue)
        different += 1
        println("The text of the tree of Julia has another tree:\n", text, "\nThe text:\n", written)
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
    @testset "a tree that no text has is an error" begin
        # `parse_code` gives this tree for `((a += 1),)`, and `Meta.parse` gives it for `(a = a + 1,)`.
        @test startswith(find_code_refusal(Expr(:tuple, :(a = a + 1))), "a tuple has `a = a …`, which is a name or an update; write `(; a = …)` for the name")
        for head in (:comparison, :do, :elseif, :comment, :macro_call)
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
