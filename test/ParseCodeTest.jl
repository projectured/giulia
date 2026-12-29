# `parse_code`, the parser of Giulia as a function for a program: the trees are those of the parser of Julia, and a program gets it from the branch `giulia-parser`.

load_helpers("LanguageText", "JuliaCode", "CodeTexts", "WrittenCode", "NewServerUse", "NewStoreUse")

parse_code_in_julia(text) = invokelatest(CompilerInJulia.parse_code, text)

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
