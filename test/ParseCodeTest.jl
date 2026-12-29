# `parse_code`, the parser of Giulia as a function for a program: its trees are those of the parser of Julia, and a program gets it from the branch `giulia-parser`.

load_helpers("LanguageText", "JuliaCode", "RandomMacro", "NewServerUse", "NewStoreUse")

# The files are no part of the compiler, but they use its functions.
foreach(name -> Base.include(CompilerInJulia, joinpath(dirname(@__DIR__), "parser", name)), ("Code.gl", "CodeWriter.gl"))
parse_code_in_julia(text) = invokelatest(CompilerInJulia.parse_code, text)
write_code_in_julia(code) = invokelatest(CompilerInJulia.write_code_text, code)

"Texts with the forms of the language."
const CODE_TEXTS = ["limit", "12", "1.5f0", "'a'", "'é'", "\"a \$b c\"", "\"\"\"\n  a\n  b\"\"\"", "nothing", ":size", "point.x", "a.b.c", "list[1]", "list[end]", "Int[1, 2]", "[1, 2]", "a:b", "-a", "!a",
    "a + b + c", "a * b * c", "a + b - c", "a && b || c", "a < b", "a === nothing", "x isa Int", "f()", "f(a, b...)", "(+)(a..., 1, 2)", "f(a; b = 1, c)", "(; a.b)", "f(; a...)", "(a, b)", "(a,)", "(; a, b = 1)", "(a = 1, b = 2)",
    "x -> x + 1", "(x,) -> x", "(x, y::Int) -> x", "() -> 1", "function (x)\n return x\nend", "map(list) do x\n g(x)\nend", "f(a; b = 1) do\n 1\nend", "a = 1", "a::Int = 1", "a.b = 1", "a[1] = 2", "(a, b) = c", "f(x) = x + 1",
    "if a\n b\nend", "if a\n b\nelse\n c\nend", "if a\n b\nelseif c\n d\nelse\n e\nend", "if a\n b\nelse\nend", "while a\n break\nend", "for a in b\n continue\nend", "for (a, b) in c\n d()\nend",
    "try\n a()\ncatch b\n rethrow()\nfinally\n c()\nend", "return", "return a", "begin\n a\n\n b\nend", "@async f(x)", "@m a b", "@m(a, b)", "@m begin\n struct A end\nend", ":(a + \$b)", "quote\n \$a\n \$(f(b)...)\nend",
    "const LIMIT = 100", "const DEPTH = ScopedValue{Int}(0)", "const DEPTH = ScopedValue(f(x))", "const NAMES = list_names(1)", "const LIMIT::Int = 100", "const LIMIT::Union{Nothing,Int} = f(x)", "struct Point end", "struct Point{T} <: Shape\n x::T\n y\nend", "mutable struct Point{T<:Any}\n x::Int\nend", "abstract type Shape{T} <: Any end", "function wrap end",
    "function wrap(x::T, y = 1; z::Int = 2)::Int where {T<:Shape,S}\n return x\nend", "function Base.length(x::A)\n return 1\nend", "function (x::A)(y)\n return y\nend", "@noinline function f(x)\n return x\nend",
    "macro m(a, b...)\n return :(\$a)\nend", "Vector{Int}(undef, 3)", "ccall((:f, LIBC), Int, (Int,), 1)",
    "(x; size) -> x", "(x; size::Int = 2) -> x", "(x, y = 1; size = 2, options...) -> x", "(; size = 2) -> size", "function (x; size = 2)\n return x\nend", "f(1)(2; b = 3, c...)", "point.draw(x; size = 2)", "x::typeof(f)", "function g(x::Vector{typeof(+)})\n return x\nend",
    "[f(x) for x in items]", "Int[x for x in items if x > 1]", "[a + b for (a, b) in items]", "[x + y + z for x in a for y in b if y > 1 for z in c]", "@m [f(x) for x in items if x > 1] b",
    ":([\$f(x) for x in \$items])", "[begin\n y = x\n y\nend for x in items if f(begin\n z = x\n z\nend)]", "@m(for x in items\n [y for y in x]\nend, 1)"]

"The text of each definition of a program, with the comment above it."
function split_expressions(program)
    texts, place = String[], 1
    while true
        expression, next = Meta.parse(program, place)
        expression === nothing && return texts
        push!(texts, program[place:prevind(program, next)])
        place = next
    end
end

make_random_code_text(random) = rand(random, [place -> make_macro_value(place, 3), place -> make_macro_statement(place, 3), place -> make_macro_definition(place, 3)])(MacroPlace(random, true, false, true))

@testset "parse_code gives the tree of the parser of Julia" begin
    @test compare_codes(parse_code_in_julia, CODE_TEXTS) == (; same = length(CODE_TEXTS), rejected = 0, wrong = 0, different = 0)
    # A text that is not in the language is an error, also when Julia can read it.
    @test compare_codes(parse_code_in_julia, ["f(; a.b)", "mutable struct Point\n const x::Int\nend", "a b", "f(", ""]) == (; same = 0, rejected = 3, wrong = 2, different = 0)
    @testset "the definitions of $name" for (name, program) in ("closures" => CLOSURE_PROGRAM, "tuples" => TUPLE_PROGRAM, "tuples with names" => NAMED_TUPLE_PROGRAM, "calls with a list" => LIST_CALL_PROGRAM,
                                                               "type parameters" => TYPE_PARAMETER_PROGRAM, "tasks" => TASK_PROGRAM, "macros" => MACRO_PROGRAM, "commands" => COMMAND_PROGRAM)
        definitions = split_expressions(program)
        @test compare_codes(parse_code_in_julia, definitions) == (; same = length(definitions), rejected = 0, wrong = 0, different = 0)
    end
    random = MersenneTwister(16)
    result = compare_codes(parse_code_in_julia, [make_random_code_text(random) for _ in 1:600])
    @test result.different == 0 && result.same > 300
end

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
    @test count_written_codes(CODE_TEXTS) == (; same = length(CODE_TEXTS), different = 0)
    for program in (CLOSURE_PROGRAM, TUPLE_PROGRAM, NAMED_TUPLE_PROGRAM, LIST_CALL_PROGRAM, TYPE_PARAMETER_PROGRAM, TASK_PROGRAM, MACRO_PROGRAM, COMMAND_PROGRAM)
        definitions = split_expressions(program)
        @test count_written_codes(definitions) == (; same = length(definitions), different = 0)
    end
    random = MersenneTwister(17)
    result = count_written_codes(make_random_code_text(random) for _ in 1:6000)
    @test result.different == 0 && result.same > 5900
    @testset "a tree that no text has is an error" begin
        # The heads of the tree that keeps the form of the text.
        for head in (:comparison, :+=, :do, :elseif, :macro_call)
            @test find_code_refusal(Expr(head, :a, :b)) == "a `Code` with the head `$head` and 2 parts is no code of the language; `parse_code` gives the code of a text"
        end
        @test find_code_refusal(Symbol("if")) == "`if` is no name"
        @test find_code_refusal(Expr(:call, Symbol("a b"), 1)) == "`a b` is no name"
        @test find_code_refusal(Expr(:(=), Symbol("a = 1; b"), 2)) == "`a = 1; b` is no name"
        @test find_code_refusal(Expr(:macrocall, Symbol("@a b"), 2)) == "`@a b` is no name of a macro"
        @test find_code_refusal(Expr(:call, :+, 1, [1, 2])) == "a value of the type Vector{Int64} has no text in the language; give it to the code as a value with a name"
        @test find_code_refusal(Expr(:while, :a, :b)) == "a `Code` has no block where a statement needs one"
        @test write_code_in_julia(make_code_in_julia(Expr(:call, :-, -1, -2.5))) == "(-1) - (-2.5)"
        @test write_code_in_julia(make_code_in_julia(Expr(:call, :f, "a \$b \"c\""))) == "f(\"a \\\$b \\\"c\\\"\")"
    end
end

const MERGE_OF_PARSER = ("merge", "giulia-parser", "main", "--only", "parse_code", "--with-used")
const PRINT_CODE = "function print_code(arguments::Vector{String})::Int\n    println(parse_code(arguments[1]))\n    return 0\nend"

"Call a function with a new store, whose branch `main` has a program. The function also gets the answer to the edit that sets the program."
with_program(action, program; seed = 1) = mktempdir() do folder
    with_new_server(folder; seed) do send
        action(send, folder, last(send("set", "main"; input = program)))
    end
end

"The long numbers of the things of the first program of the branch `giulia-parser`, with their names and their other parts, but without the small numbers."
read_parser_things(send, folder) = filter(row -> row[2] != Giulia.PART_SHORT_NUMBER, read_new_parts(folder, find_branch_program(send, "giulia-parser")))

@testset "a program takes the parser from the branch giulia-parser" begin
    @testset "the error for a program without parse_code names the command, which makes the branch" begin
        with_program(PRINT_CODE) do send, folder, answer
            @test contains(answer, "there is no function or struct parse_code; `giulia merge giulia-parser <branch> --only parse_code --with-used` brings it into a branch")
            code, answer = send(MERGE_OF_PARSER...)
            @test code == 0 && contains(answer, "\"errors\": []") && contains(answer, "\"blocked_count\": 0")
            path = joinpath(folder, "print-code")
            @test first(send("build", "main", "print_code(Vector{String})", path)) == 0
            @test read(`$path "limit + 1"`, String) == "Code(:call, Any[:+, :limit, 1])\n"
            # `RunCodeTest` checks the same number in the branch `giulia-compiler`. So a program can take things from both branches.
            @test read_struct_number(folder, find_branch_program(send, "giulia-parser"), "Code") == "~mpczwxw0sc"
            # A second merge gives the branch no new program, and a new branch has the same things. So neither of them brings anything.
            number, things = find_branch_program(send, "giulia-parser"), read_parser_things(send, folder)
            code, answer = send(MERGE_OF_PARSER...)
            @test code == 0 && !contains(answer, "\"change\"") && find_branch_program(send, "giulia-parser") == number
            @test first(send("delete-branch", "giulia-parser")) == 0
            code, answer = send(MERGE_OF_PARSER...)
            @test code == 0 && !contains(answer, "\"change\"") && contains(answer, "\"errors\": []")
            @test read_parser_things(send, folder) == things
        end
    end

    @testset "two stores get the same things" begin
        things = map((1, 2)) do seed
            with_program("const LIMIT = $seed"; seed) do send, folder, _
                @test first(send(MERGE_OF_PARSER...)) == 0
                return read_parser_things(send, folder)
            end
        end
        @test length(things[1]) > 1000 && things[1] == things[2]
    end

    @testset "an executable that does not call the parser does not get larger" begin
        with_program(replace(PRINT_CODE, r"parse_code\((.*?\])\)" => s"\1")) do send, folder, _
            paths = joinpath.(folder, ("first", "second"))
            @test first(send("build", "main", "print_code(Vector{String})", paths[1])) == 0
            @test first(send(MERGE_OF_PARSER...)) == 0
            @test first(send("build", "main", "print_code(Vector{String})", paths[2])) == 0
            @test filesize(paths[1]) == filesize(paths[2])
        end
    end
end
