# LLVM compiles the code of requests. What the compiler says about a request is in `RequestTest.gl`, and the folder `comparison` compares it with stock Julia.

load_helpers("LanguageRun")

using Giulia: compile_llvm_text, with_target_machine

const REQUEST_PROGRAM = """
    struct Point
        x::Int
        y::Int
    end
    mutable struct Table
        rows::Vector{Int}
        name::String
    end
    function make_table(count::Int)
        rows = Int[]
        for index in 1:count
            push!(rows, index)
        end
        return Table(rows, "t")
    end
    function sum_rows(table::Table)
        total = 0
        for row in table.rows
            total = total + row
        end
        return total
    end
    function Base.iterate(table::Table, state::Int = 1)
        if state > length(table.rows)
            return nothing
        end
        return (table.rows[state], state + 1)
    end
    function add_row!(table::Table, row::Int)
        push!(table.rows, row)
    end
    function split_total(total::Int)
        return (total, "t", Point(total, 1))
    end
    """

const REQUEST_VARIABLES = ["table" => "Table", "total" => "Int", "point" => "Point"]

"Compile the code of a request with LLVM, with the number 0 for the request and a number for each other slot."
function compile_request(program, request)
    text = Compiler.make_request_text(first.(REQUEST_VARIABLES), last.(REQUEST_VARIABLES), request)
    answer = Compiler.read_request_answer(program, get_answer(program, Compiler.ASK_REQUEST, text))
    isempty(answer.error_messages) || error("$request: ", join(answer.error_messages, '\n'))
    code = Compiler.read_code(program, answer.code)
    return with_target_machine(machine -> compile_llvm_text(Compiler.fill_slot_numbers(code.text, collect(0:length(code.slots)-1)), machine))
end

const REQUEST_CODES = ["sum_rows(table)", "total = sum_rows(table)", "total = total + 1", "x = 1\nx", "table.name = \"u\"", "point", "total = \"a\"",
                       "if total > 0\n    total = 2\nend", "for index in 1:3\n    last = index\nend", "add_row!(table, 5)", "if total > 0\n    return 1\nend\n2",
                       "total = point.x\npoint = Point(total, 2)\nflag = true\ntotal", "rows = table.rows\nrows[1]", "name = table.name\nname",
                       "total = 0\nfor row in table.rows\n    total = total + row\nend\ntotal", "for row in table\n    total = total + row\nend\ntotal", "flag = total > 3 && true\nflag", "table.rows",
                       "copy(table.rows)", "length(table.rows) + total", "Point(1, 2).y", "[point, point]", "Int[]", "table = make_table(2)\ntable.rows", "typeof(total)",
                       "x = nothing\nx", "\"\$total: \$(point.x)\"", "text = string(total, 'a')\n\"\$text\$text\"", "(point, 1)", "()", "name = :b\nNamedTuple{(name,)}((total,))", "NamedTuple()", "pair = (total, table)\npair[2].rows", "count, name = split_total(total)", "count, name = 1, \"a\"\nname",
                       "first, total, point = split_total(5)\npoint", "table.rows[total - 5], total = total, 2\ntotal", "total, table.rows[total] = 2, 7\ntotal",
                       "first, _ = table.rows\nfirst", "for (index, name) in [(1, \"a\")]\n    total = index\nend", "[(1, point), (2, point)]", "((1, total), \"a\")[1]",
                       "typeof((1, total))", "@label again\ntotal += 1\ntotal < 9 && @goto again\ntotal", "total > 9 && @goto done\nx = 5\n@label done\nx"]

# More requests for LLVM. Some of them end with a throw, and one gives a variable the type `Any`, so the comparison with Julia does not run them.
const OTHER_REQUEST_CODES = ["throw(total)", "x = total\nerror(\"no\")", "if total > 0\n    for index in 1:1\n        y = 5\n    end\nelse\n    y = 7\nend",
                             "total > 1 && @goto done\nx = 5\n@label done\nx",
                             "total > 1 && @goto done\nprint(total)\n@label done", "try\n    error(\"a\")\ncatch total\nend", "try\n    total = 2\ncatch exception\n    other = exception\nend"]

@testset "LLVM compiles the code of each request" begin
    program = ask_about(REQUEST_PROGRAM)
    for request in [REQUEST_CODES; OTHER_REQUEST_CODES]
        @test !isempty(compile_request(program, request))
    end
end
