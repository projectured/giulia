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

@testset "requests" begin
    program = ask_about(REQUEST_PROGRAM)

    @testset "the value and the variables" begin
        answer = ask_request(program, "sum_rows(table)")
        @test (answer.arguments, answer.value, answer.results) == (["table"], "Int", [])
        answer = ask_request(program, "total = sum_rows(table)")
        @test (answer.arguments, answer.value, answer.results) == (["table"], "Int", ["total" => "Int"])
        answer = ask_request(program, "total = total + 1")
        @test (answer.arguments, answer.value, answer.results) == (["total"], "Int", ["total" => "Int"])
        answer = ask_request(program, "x = 1\nx")
        @test (answer.arguments, answer.value, answer.results) == ([], "Int", ["x" => "Int"])
        answer = ask_request(program, "table.name = \"u\"")
        @test (answer.arguments, answer.value, answer.results) == (["table"], "String", [])
        answer = ask_request(program, "point")
        @test (answer.arguments, answer.value, answer.results) == (["point"], "Point", [])
    end

    @testset "a first assignment at the top level gives a variable another type" begin
        answer = ask_request(program, "total = \"a\"")
        @test (answer.arguments, answer.value, answer.results) == ([], "String", ["total" => "String"])
        @test ask_request(program, "if total > 0\n    total = \"a\"\nend") == [(2, "total is Int, the value gives String")]
    end

    @testset "a value that is taken apart gives a variable each part, and the request gives the whole value" begin
        answer = ask_request(program, "count, name = split_total(total)")
        @test (answer.arguments, answer.value, answer.results) == (["total"], "Tuple{Int,String,Point}", ["count" => "Int", "name" => "String"])
        # The variables get their values from the left to the right, and a place that is no variable reads its variables at its turn.
        answer = ask_request(program, "table.rows[total], total = 2, 3")
        @test (answer.arguments, answer.value, answer.results) == (["table", "total"], "Tuple{Int,Int}", ["total" => "Int"])
        @test ask_request(program, "table.rows[total], total = 2, \"a\"") == [(1, "total is Int, the value gives String")]
        answer = ask_request(program, "total, table.rows[total] = 2, 7")
        @test (answer.arguments, answer.value, answer.results) == (["table"], "Tuple{Int,Int}", ["total" => "Int"])
        # Another right side gives an element its value after the last part.
        answer = ask_request(program, "table.rows[total], total = (6, 7, 8)")
        @test (answer.arguments, answer.value, answer.results) == (["table", "total"], "Tuple{Int,Int,Int}", ["total" => "Int"])
        answer = ask_request(program, "table.rows[total], total = table.rows")
        @test (answer.arguments, answer.value, answer.results) == (["table"], "Vector{Int}", ["total" => "Int"])
    end

    @testset "a statement without a value gives the request none" begin
        answer = ask_request(program, "if total > 0\n    total = 2\nend")
        @test (answer.arguments, answer.value, answer.results) == (["total"], nothing, ["total" => "Int"])
        answer = ask_request(program, "for index in 1:3\n    last = index\nend")
        @test (answer.arguments, answer.value, answer.results) == ([], nothing, [])
        answer = ask_request(program, "add_row!(table, 5)")
        @test (answer.arguments, answer.value, answer.results) == (["table"], nothing, [])
        # The request ends with a throw.
        answer = ask_request(program, "throw(total)")
        @test (answer.arguments, answer.value, answer.results) == (["total"], nothing, [])
        @test !isempty(compile_request_code(program, answer.code))
        # Each path ends with `error`.
        answer = ask_request(program, "x = total\nerror(\"no\")")
        @test (answer.arguments, answer.value, answer.results) == (["total"], nothing, ["x" => "Int"])
        @test !isempty(compile_request_code(program, answer.code))
    end

    @testset "a variable that the request assigns outside its loops belongs to the request, as in the REPL of Julia" begin
        answer = ask_request(program, "if total > 0\n    for index in 1:1\n        y = 5\n    end\nelse\n    y = 7\nend")
        @test (answer.arguments, answer.value, answer.results) == (["total"], nothing, ["y" => "Int"])
        @test !isempty(compile_request_code(program, answer.code))
    end

    @testset "a `catch` with the name of a variable of the instance gives this variable the exception, as in the REPL of Julia" begin
        answer = ask_request(program, "try\n    error(\"a\")\ncatch total\nend")
        @test (answer.arguments, answer.value, answer.results) == (["total"], nothing, ["total" => "Any"])
        @test !isempty(compile_request_code(program, answer.code))
        answer = ask_request(program, "try\n    total = 2\ncatch exception\n    other = exception\nend")
        @test (answer.arguments, answer.value, answer.results) == (["total"], nothing, ["total" => "Int"])
        @test !isempty(compile_request_code(program, answer.code))
    end

    @testset "a return ends the request with its value" begin
        answer = ask_request(program, "if total > 0\n    return 1\nend\n2")
        @test (answer.arguments, answer.value) == (["total"], "Int")
        @test ask_request(program, "if total > 0\n    return 1\nend\n\"a\"") ==
              [(4, "the request gives Int on one path and String on another, and a value has one type")]
    end

    @testset "errors" begin
        @test ask_request(program, "x + 1") == [(1, "there is no variable or constant x")]
        @test ask_request(program, "return 5\ntotal") == [(2, "`total`: this can never run, because no path before it continues")]
        @test ask_request(program, "end") == [(1, "`end` has no start")]
        @test ask_request(program, "") == [(1, "the request holds no code")]
        @test ask_request(program, "total\n1") == [(1, "`total`: nothing uses this value; write `return` before it, or give it to a variable")]
    end

    @testset "the layout of the blocks" begin
        answer = ask_request(program, "total = point.x\npoint = Point(total, 2)\nflag = true\ntotal")
        @test answer.arguments == ["point"]
        layout = answer.layout
        @test (layout.argument_offsets, layout.argument_sizes, layout.argument_size) == ([0], [16], 16)
        @test answer.results == ["point" => "Point", "total" => "Int", "flag" => "Bool"]
        @test (layout.value_size, layout.flag_offsets, layout.result_offsets, layout.result_sizes, layout.result_size) ==
              (8, [8, 9, 10], [16, 32, 40], [16, 8, 1], 41)
        # A tuple has the memory of a struct with the same types.
        layout = ask_request(program, "pair = (true, total, UInt8(1), ())").layout
        @test (layout.value_size, layout.result_offsets, layout.result_sizes) == (24, [32], [24])
    end

    @testset "the code of a request reaches the slot of the type of its value, whose description the print reads" begin
        for (code, type) in ("point" => "Point", "table" => "Table", "typeof(total)" => "DataType", "x = nothing\nx" => "Nothing",
                             "values = Any[]\npush!(values, point)\nvalues[1]" => "Any")
            answer = ask_request(program, code)
            @test (code, answer.value) == (code, type)
            @test (code, "type $type" in [program.names.texts[slot] for slot in Compiler.read_code(program, answer.code).slots]) == (code, true)
        end
        @test ask_request(program, "x = nothing\n1").results == ["x" => "Nothing"]
    end

    @testset "LLVM compiles the code of each request" begin
        for code in REQUEST_CODES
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
