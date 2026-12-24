# The answers of the compiler about requests: the variables that a request gets and gives back, its value, its errors, and its code.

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

"What the compiler says about a request: the errors as `(line, message)`, or the parts of the answer by their names."
function ask_request(program, code; variables = REQUEST_VARIABLES)
    text = Compiler.make_request_text(first.(variables), last.(variables), code)
    answer = Compiler.read_request_answer(program, get_answer(program, Compiler.ASK_REQUEST, text))
    isempty(answer.error_lines) || return collect(zip(answer.error_lines, answer.error_messages))
    names = program.names.texts
    return (arguments = [first(variables[index]) for index in answer.arguments],
            value = answer.value_type == 0 ? nothing : names[answer.value_type],
            results = [names[name] => names[type] for (name, type) in zip(answer.result_names, answer.result_types)],
            layout = answer.layout, code = answer.code)
end

"Compile the code of a request with LLVM, with the number 0 for the request and a number for each other slot."
function compile_request_code(program, code_answer)
    code = Compiler.read_code(program, code_answer)
    return with_target_machine(machine -> compile_llvm_text(Compiler.fill_slot_numbers(code.text, collect(0:length(code.slots)-1)), machine))
end

"The name of a type of Julia in the language."
function get_language_name(type)
    type === Int && return "Int"
    type <: Vector && return "Vector{$(get_language_name(eltype(type)))}"
    type <: Tuple && return "Tuple{$(join(map(get_language_name, fieldtypes(type)), ","))}"
    return string(nameof(type))
end

"""
Run a request as a function in stock Julia, with the variables of the instance as its arguments. Return the type of its value, and the type of
each variable at its end. `new_names` are the other variables that the request gives back: a `try` block has its own scope, so they are local to
the function.
"""
function run_request_in_julia(program_module, code, values, new_names)
    names = join(first.(values), ", ")
    declaration = isempty(new_names) ? "" : "local " * join(new_names, ", ")
    definition = "function request(locals, $names)\n$declaration\ntry\nreturn begin\n$code\nend\nfinally\nlocals[] = Base.@locals\nend\nend"
    Core.eval(program_module, Meta.parse(definition))
    locals = Ref{Any}()
    value = Base.invokelatest(Base.invokelatest(getglobal, program_module, :request), locals, last.(values)...)
    return get_language_name(typeof(value)), Dict(string(name) => get_language_name(typeof(variable)) for (name, variable) in locals[] if name != :locals)
end

const REQUEST_CODES = ["sum_rows(table)", "total = sum_rows(table)", "total = total + 1", "x = 1\nx", "table.name = \"u\"", "point", "total = \"a\"",
                       "if total > 0\n    total = 2\nend", "for index in 1:3\n    last = index\nend", "add_row!(table, 5)", "if total > 0\n    return 1\nend\n2",
                       "total = point.x\npoint = Point(total, 2)\nflag = true\ntotal", "rows = table.rows\nrows[1]", "name = table.name\nname",
                       "total = 0\nfor row in table.rows\n    total = total + row\nend\ntotal", "for row in table\n    total = total + row\nend\ntotal", "flag = total > 3 && true\nflag", "table.rows",
                       "copy(table.rows)", "length(table.rows) + total", "Point(1, 2).y", "[point, point]", "Int[]", "table = make_table(2)\ntable.rows", "typeof(total)",
                       "x = nothing\nx", "\"\$total: \$(point.x)\"", "text = string(total, 'a')\n\"\$text\$text\"", "(point, 1)", "()", "pair = (total, table)\npair[2].rows", "count, name = split_total(total)", "count, name = 1, \"a\"\nname",
                       "first, total, point = split_total(5)\npoint", "table.rows[total - 5], total = total, 2\ntotal", "total, table.rows[total] = 2, 7\ntotal",
                       "first, _ = table.rows\nfirst", "for (index, name) in [(1, \"a\")]\n    total = index\nend", "[(1, point), (2, point)]", "((1, total), \"a\")[1]",
                       "typeof((1, total))"]

# More requests for LLVM. Some of them end with a throw, and one gives a variable the type `Any`, so the comparison with Julia does not run them.
const OTHER_REQUEST_CODES = ["throw(total)", "x = total\nerror(\"no\")", "if total > 0\n    for index in 1:1\n        y = 5\n    end\nelse\n    y = 7\nend",
                             "try\n    error(\"a\")\ncatch total\nend", "try\n    total = 2\ncatch exception\n    other = exception\nend"]

@testset "requests" begin
    program = ask_about(REQUEST_PROGRAM)

    @testset "LLVM compiles the code of each request" begin
        for code in [REQUEST_CODES; OTHER_REQUEST_CODES]
            @test !isempty(compile_request_code(program, ask_request(program, code).code))
        end
    end

    @testset "the types are those of Julia, which runs each request as a function" begin
        program_module = define_in_julia(REQUEST_PROGRAM)
        for code in REQUEST_CODES
            values = ["table" => program_module.make_table(3), "total" => 6, "point" => program_module.Point(1, 2)]
            answer = ask_request(program, code)
            new_names = filter(name -> !(name in first.(values)), first.(answer.results))
            value_type, variable_types = run_request_in_julia(program_module, code, values, new_names)
            answer.value === nothing || @test (code, answer.value) == (code, value_type)
            for (name, type) in answer.results
                @test (code, name, type) == (code, name, variable_types[name])
            end
        end
    end
end
