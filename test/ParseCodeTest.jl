# `parse_code` and `parse_written_code`, the parser of Giulia as functions for a program: the trees are those of the parser of Julia, and a program gets them from the branch `giulia-parser`.

load_helpers("LanguageText", "JuliaCode", "RandomMacro", "NewServerUse", "NewStoreUse")

# The files are no part of the compiler, but they use its functions.
foreach(name -> Base.include(CompilerInJulia, joinpath(dirname(@__DIR__), "parser", name)), ("Code.gl", "WrittenCode.gl"))
parse_code_in_julia(text) = invokelatest(CompilerInJulia.parse_code, text)
parse_written_code_in_julia(text) = invokelatest(CompilerInJulia.parse_written_code, text)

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

"A text with up to five statements, with comments between some of them."
make_random_statements(random) = join(string(make_random_code_text(random), rand(random, ("\n", "\n\n", "; ", " ;\n", " # c1\n", "\n# c2\n", "\n#= c3\n c4 =#\n"))) for _ in 1:rand(random, 1:5))

const STATEMENT_TEXTS = ["a\nb", "a; b", "a; b\nc; d", ";a", "# c1\na # c2\n\n# c3\nb\n# c4", "f(x) = x\nf(1)", "const LIMIT = 1\nmacro m(a)\n return a\nend\nf(x) = @m x\nmacro n end", "a = 1\nb = () -> a\na = 2",
    "a < f(x) < b\nmacro m(a)\n return 1 < g(a) < 2\nend\nc < h(x) < d", "begin\n a\nend\nbegin\n b\nend", "struct Point\n x::Int\nend; Point(1)", "f(x) =\n x\n\ng(y) = f(\n y)\n"]

"Texts with a written form that the tree of the parser does not have."
const WRITTEN_TEXTS = ["f(x) = x", "f(x)::Int = x", "function f(x) x end", "begin\n f(x) = x\n function g(y) y end\nend", "x -> x", "(x) -> x", "(x,) -> x", "((x, y)) -> x", "((x, y),) -> x",
    "(x::Int) -> x", "(x = 1) -> x", "(x = 1,) -> x", "(x; size) -> x", "(x; size::Int = 2) -> x", "(x, ; size) -> x", "(x = 1, ; size...) -> x", "(x, ; a, b) -> x", "(x; a...) -> x",
    "(x; a = 1, b) -> x", "(; a = 1) -> x", "function (x = 1; size = 2) x end", "map(v) do x\n x\nend", "f() do\n 1\nend", "f(a; b = 1) do (x, y), z\n 1\nend", "f(1)(2) do x::Int\n x\nend",
    "if a\n b\nelseif c\n d\nelseif e\nelse\n f\nend", "if a\n b\nelse\nend", "if a b else end", "if a\nend", "a + b + c", "a + (b + c)", "(a + b) + c", "a + #= c =# b #= d =# + c", "-a + b",
    "+(a, b) + c", "(+)(a, b) + c", "2x * y * z", "a * 2x", "@inline(a + b + c)", "@inbounds (a + b) + c", "@inbounds(a + b) + c", "@inline(f(a)) + b + c", "x += 1", "x[f(1)] -= 2", "x[end] *= 2",
    "f(x).size ÷= 2", "a < b < c", "a ≤ f(x) != c ≠ d", "a <= b", "a ≥ b", "<=(a, b)", "a isa B == c", "for i in a, j = b\n break\nend", "for (a, b) in c, d in e\n f\nend",
    "for i = 1:3\n for j in 1:2\n  c\n end\nend", "a; b\nc", ";a", "a;;b;", "a; # c\n;\nb", "(a\n); b", "", "# c", "f(; size)", "f(; size, b = 1)", "f(a, b = 1; c = 2)", "(size = 1,)",
    "(; size = 1)", "(; size, a.b)", "(; a..., b = 1)", ":(1)", ":( (1 ) )", ":(1 #= a =#)", ":(#= a =# ( # b \n 1) # c\n)", "a = # b\n 1", ":(#= a =# b, 1)", ":((1), 2)", "1:(2)", "1:(:(2)):3",
    ":(0x1f)", "0x1f", "0xffff", "0xffffffff", "0xffffffffffffffff", "0b101", "0o17", "\"\$(\"a\")b\$c\"", ":(\"a\$b\")", "`ls \$(name) \$a`", "`a\\`b  c`", "\"a\"\nf(x) = 1",
    "\"\"\"\n a\n\"\"\"\n@inline function f(x) x end", "\"a\"\nconst A = 1", "\"a\"\n\nf(x) = 1", "\"a\"; f(x)", "\"a\"\nfunction f end",
    "\"a\"\nstruct A{T<:Any,S} <: B\n \"b\"\n x::Int\n\n \"c\"\n A(x) = new(x)\nend", "\"a\"\nmacro m(a) return a end", "@inline f(x) = 1", "Base.@propagate_inbounds f(x) = 1", "@noinline f(x) = 1",
    "@inbounds a[1]", "f(@nospecialize(x), @nospecialize(y::Int)) = 1", "f(@nospecialize x) = 1", "@inbounds @simd ivdep for i in 1:2\n a\nend", "@inbounds return a[1]", "f(x::T) where {T<:Any} = 1",
    "f(x::T) where T where {S<:A, R} = 1", "function Base.:(÷)(a::A, b) end", "function Base.div(a::A, b) end", "Base.:%(a::A, b) = 1", "@async begin\n a\nend", "@async f(x)", "@async(f(x))",
    "function f(x)\n requires(x > 0, 1)\n provides(r -> r > x, 2)\nend", "function f(x)\n requires(x > 0)\n provides((r,) -> r > x)\nend", "precompile(f, (Int,))", "precompile(f, ())",
    "precompile(A{Int}, (Vector{A{Int}}, Int))\nf(x) = x", "maintains(A, a -> a.x > 0)", "maintains(A{Int}, (a) -> a.x > 0 && a.y)", "maintains(A, (a,) -> a.x > 0); b",
    "maintains( A #= b =#, # c\n ((a)) -> a.x > 0)", "keeps(f, Algorithm)", "keeps(f, no_outside_effect, Algorithm)", "const Algorithm = restrictions(no_outside_effect, exact_types)",
    "function f(x)\n declares(ends)\n keeps(Algorithm)\n x\nend"]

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
    @test compare_codes(parse_code_in_julia, STATEMENT_TEXTS) == (; same = length(STATEMENT_TEXTS), rejected = 0, wrong = 0, different = 0)
    @test compare_codes(parse_code_in_julia, ["a\nb c", "a\nend", "end\na", "a; f(", "\"text\"\na = 1"]) == (; same = 0, rejected = 1, wrong = 4, different = 0)
    result = compare_codes(parse_code_in_julia, [make_random_statements(random) for _ in 1:200])
    @test result.different == 0 && result.same > 50
end

@testset "parse_written_code gives the tree of Meta.parseall" begin
    for texts in (CODE_TEXTS, STATEMENT_TEXTS, WRITTEN_TEXTS)
        @test compare_codes(parse_written_code_in_julia, texts, read_written_code_in_julia) == (; same = length(texts), rejected = 0, wrong = 0, different = 0)
    end
    @test compare_codes(parse_written_code_in_julia, ["\"a\"\nf(x)", "\"a\"\n2b", "a b", "f(", "using A", "\"a\"\nmaintains(A, a -> a.x > 0)"], read_written_code_in_julia) == (; same = 0, rejected = 4, wrong = 2, different = 0)
    random = MersenneTwister(17)
    result = compare_codes(parse_written_code_in_julia, [make_random_statements(random) for _ in 1:600], read_written_code_in_julia)
    @test result.different == 0 && result.same > 300
end

const MERGE_OF_PARSER = ("merge", "giulia-parser", "main", "--only", "parse_code", "--with-used")
const PRINT_CODE = "function print_code(arguments::Vector{String})::Int\n    println(parse_code(arguments[1]))\n    return 0\nend"

"The text that a program prints for a `Code`, from an `Expr` with the same parts."
repr_code(code) = code isa Expr ? string("Code(", repr(code.head), ", Any[", join(map(repr_code, code.args), ", "), "])") : repr(code)

"Call a function with a new store, whose branch `main` has a program. The function also gets the answer to the edit that sets the program."
with_program(action, program; seed = 1) = mktempdir() do folder
    with_new_server(folder; seed) do send
        action(send, folder, last(send("set", "main"; input = program)))
    end
end

"The long numbers of the things of the first program of the branch `giulia-parser`, with their names and their other parts, but without the small numbers."
read_parser_things(send, folder) = filter(row -> row[2] != Giulia.PART_SHORT_NUMBER, read_new_parts(folder, find_branch_program(send, "giulia-parser")))
find_branch_program(send, branch) = parse(Int, match(Regex("\"$branch\", \"program\": (\\d+)"), last(send("branches")))[1])

@testset "a program takes the parser from the branch giulia-parser" begin
    @testset "the error for a program without parse_code names the command, which makes the branch" begin
        with_program(PRINT_CODE) do send, folder, answer
            @test contains(answer, "there is no function or struct parse_code; `giulia merge giulia-parser <branch> --only parse_code --with-used` brings it into a branch")
            code, answer = send(MERGE_OF_PARSER...)
            @test code == 0 && contains(answer, "\"errors\": []") && contains(answer, "\"blocked_count\": 0")
            path = joinpath(folder, "print-code")
            @test first(send("build", "main", "print_code(Vector{String})", path)) == 0
            @test read(`$path "limit + 1"`, String) == "Code(:call, Any[:+, :limit, 1])\n"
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

    @testset "a program gets parse_written_code in the same way" begin
        with_program(replace(PRINT_CODE, "parse_code" => "parse_written_code")) do send, folder, answer
            @test contains(answer, "there is no function or struct parse_written_code; `giulia merge giulia-parser <branch> --only parse_written_code --with-used` brings it into a branch")
            code, answer = send("merge", "giulia-parser", "main", "--only", "parse_written_code", "--with-used")
            @test code == 0 && contains(answer, "\"errors\": []") && contains(answer, "\"blocked_count\": 0")
            path = joinpath(folder, "print-code")
            @test first(send("build", "main", "print_code(Vector{String})", path)) == 0
            texts = ["f(x) = x", "x += 1; a < b < c", "\"a\"\nf(x) where {T<:Any} = map(x) do y\n y\nend", "@inbounds a[1] + 0x1f + `ls \$b`"]
            for text in texts
                @test read(`$path $text`, String) == string(repr_code(something(read_written_code_in_julia(text))), "\n")
            end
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
