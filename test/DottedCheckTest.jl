# What the check of a program says about a call with a dot: its errors and its result type, and the reason of a range that the language does not have yet. `DottedUseTest.jl` has the
# results beside stock Julia.

load_helpers("CallComparison", "InstanceUse", "DottedCalls")

@testset "a call with a dot and no list needs no library, and a wrong called value is an error" begin
    head = "struct State\n    position::Int\nend\nfunction make_state()\n    return State(1)\nend\n"
    for (call, type) in ("make_state().( == )" => "State", "make_state().(+, 1)" => "State", "make_state().()" => "State", "\"a\".(==)" => "String", "[1, 2].(1)" => "Vector{Int}")
        @test [message for (_, _, message) in find_errors(ask_about("$(head)function f()\n    return $call\nend\n"))] == ["a call needs a function, this value gives $type"]
    end
    @test find_errors(ask_about("$(head)function f()\n    return (x -> x + 1).(3)\nend\n")) == []
    # The name of a function or of a type stays in the call, and one without a meaning does too.
    for (call, message) in ("absent .- 1" => "there is no variable or constant absent", "(absent .- +position) .* 2" => "there is no variable or constant absent",
                            "make_state .+ 1" => "`+` needs two numbers, it gets Typeof {make_state} and Int", "position .+ make_state" => "`+` needs two numbers, it gets Int and Typeof {make_state}")
        @test [message for (_, _, message) in find_errors(ask_about("$DOTTED_LIBRARY\n$(head)function f(position::Int)\n    return $call\nend\n"))] == [message]
    end
end

@testset "the compiler knows the type of the result" begin
    program = ask_about("$DOTTED_LIBRARY\n" * """
        function add_lists(first::Vector{Int}, second::Vector{Int})
            return first .+ second
        end
        function add_floats(items::Vector{Int}, step::Float64)
            return items .+ step .* 2
        end
        function add_rows(grid::Matrix{Int}, rows::Vector{Float64})
            return grid .* rows
        end
        function add_parts(parts::Tuple{Int,Int}, step::Int)
            return parts .+ step
        end
        function add_numbers(first::Int, second::Float64)
            return first .+ second
        end
        function move_range(count::Int)
            return (1:count) .+ 1 .- 2
        end
        function count_letters(texts::Vector{String})
            return length.(texts)
        end
        function compare_items(items::Vector{Int})
            return items .== 1
        end
        function write_items(items::Vector{Float64}, others::Vector{Int})
            return items .= others .+ 1
        end
        function write_part(items::Vector{Int})
            return items[2:3] .= 0
        end
        """)
    @test find_errors(program) == []
    types = ["add_lists(Vector{Int}, Vector{Int})" => "Vector{Int}", "add_floats(Vector{Int}, Float64)" => "Vector{Float64}", "add_rows(Matrix{Int}, Vector{Float64})" => "Matrix{Float64}",
             "add_parts(Tuple{Int,Int}, Int)" => "Tuple{Int,Int}", "add_numbers(Int, Float64)" => "Float64", "move_range(Int)" => "UnitRange{Int}", "count_letters(Vector{String})" => "Vector{Int}",
             "compare_items(Vector{Int})" => "BitVector", "write_items(Vector{Float64}, Vector{Int})" => "Vector{Float64}", "write_part(Vector{Int})" => "SubArray{Int,Vector{Int},UnitRange{Int}}"]
    @test [slot => string(get_answer(program, Compiler.ASK_RESULT_TYPE, slot)) for (slot, _) in types] == types
end

@testset "a range that the language has not yet stops the run with its reason" begin
    program = compile_program("$DOTTED_LIBRARY\nfunction run_range(text::String)\n return string((1:length(text)) .* 2)\nend\nfunction run_sum(text::String)\n return string((1:2) .+ 0.5)\nend\n")
    for result in run_calls(program, ["run_range" => "abc", "run_sum" => "abc"])
        @test result.outcome == Giulia.stopped
        @test contains(result.text, "write `collect(range)` in the place of a range")
    end
end
