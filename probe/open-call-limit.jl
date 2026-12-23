# How many methods can direct code test before the run process is faster? It builds a program for each count of methods and measures the time and the
# instructions of one call: `mixed` calls the methods in a random order, and `one` calls the method that direct code tests last.
#
#   julia --project probe/open-call-limit.jl <label>
#
# Run it in two checkouts, one with direct calls and one without, or with another `DIRECT_CALL_LIMIT`.
const LABEL = only(ARGS)
empty!(ARGS)
push!(ARGS, "exact")
include(expression -> expression == :(exit(main(ARGS))) ? nothing : expression, joinpath(dirname(@__DIR__), "test", "run-measures.jl"))

const COUNTS = (1, 2, 4, 8, 12, 16, 24, 32)
const CALLS = 1000                           # the calls of one round

function make_program(count)
    types = join(("struct Part$index <: Part\n    size::Int\nend\n\nfunction measure(part::Part$index)::Int\n    return part.size * $(index + 2)\nend\n" for index in 1:count), "\n")
    makers = join(("    if index == $index\n        return Part$index(index)\n    end" for index in 1:count-1), "\n")
    return """
        abstract type Part end

        $types
        function make_part(index::Int)::Part
        $makers
            return Part$count(index)
        end

        function sum_parts(parts::Vector{Part})::Int
            total = 0
            for part in parts
                total = total + measure(part)
            end
            return total
        end

        function run_calls(arguments::Vector{String})::Int
            rounds = read_count(arguments[1])
            is_mixed = arguments[2] == "mixed"
            parts = Part[]
            number = 12345
            for step in 1:$CALLS
                number = rem(number * 1103515245 + 12345, 2147483648)
                if is_mixed
                    push!(parts, make_part(rem(div(number, 65536), $count) + 1))
                else
                    push!(parts, make_part($count))
                end
            end
            total = 0
            for round in 1:rounds
                total = rem(total + sum_parts(parts), 1000003)
            end
            return total - total
        end
        """
end

const READ_COUNT = """
    function read_count(text::String)::Int
        count = 0
        for index in 1:ncodeunits(text)
            count = count * 10 + Int(codeunit(text, index)) - 48
        end
        return count
    end
    """

build_counter()
folder = mktempdir()
server = start_new_server(folder; seed = 1)
try
    for count in COUNTS
        check_answer(send_command(folder, "branch", "p$count", "main"), "the branch")
        check_answer(send_command(folder, "set", "p$count"; input = READ_COUNT * make_program(count)), "the set")
        check_answer(send_command(folder, "build", "p$count", "run_calls(Vector{String})", joinpath(folder, "p$count")), "the build")
    end
finally
    kill(server, Base.SIGKILL)
    wait(server)
end
for order in ("mixed", "one"), count in COUNTS
    least = Dict(rounds => (Inf, Inf) for rounds in (4000, 8000))
    for _ in 1:3, rounds in keys(least)
        numbers = last(count_command(`$(joinpath(folder, "p$count")) $rounds $order`))
        least[rounds] = min.(least[rounds], (numbers["processor_ns"], numbers["instructions"]))
    end
    time, instructions = (least[8000] .- least[4000]) ./ 4000CALLS
    println(join((LABEL, order, count, round(time; digits = 2), round(instructions; digits = 1)), '\t'))
end
