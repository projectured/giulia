# A new store whose branch `main` takes the parser from the branch `giulia-parser`, for `ParseCodeTest.jl` and `ParserMergeTest.jl`.

load_helpers("NewServerUse", "NewStoreUse")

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
find_branch_program(send, branch) = parse(Int, match(Regex("\"$branch\", \"program\": (\\d+)"), last(send("branches")))[1])
