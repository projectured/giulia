# What one read of a constant with a computed value costs in a loop, in instructions and in ns, beside the other forms of the same value: an argument, a scoped
# value, and a function that computes the value again at each use. The numbers are those of an executable at the safety level 1.
#
#   julia --project probe/constant-costs.jl

isdefined(@__MODULE__, :load_helpers) || include(joinpath(@__DIR__, "..", "test", "Setup.jl"))
load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "NewServerUse", "CommandCount")
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL"))

# The body of the loop of each function. Each one adds the same field of the same value, and `skip` keeps LLVM from a move of the read out of the loop.
const BODIES = ["nothing" => "total + index", "argument" => "total + color.red", "constant" => "total + WHITE.red", "number" => "total + SIZE", "scoped" => "total + SCOPED[]",
                "computed" => "total + make_color(255, 7).red", "table" => "total + length(TABLE[name])", "table argument" => "total + length(table[name])",
                "called" => "total + read_red(WHITE)", "called argument" => "total + read_red(color)"]

make_function(number, body) = """
    function sum_$number(count::Int, color::Color, table::Dict{Symbol,String}, name::Symbol)
        total = 0
        for index in 1:count
            total = $body
            skip(total)
        end
        return total
    end
    """

const LIBRARY_GROUPS = ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]
const PROGRAM = join(map(read_library_group, LIBRARY_GROUPS), "\n") * "\n" * TEXT_FUNCTIONS * """
    mutable struct Color
        red::Int
        green::Int
    end
    const SIZE = make_size(3)
    const WHITE = make_color(255, SIZE)
    const TABLE = Dict{Symbol,String}(:red => "a", :green => "bc", :blue => "def")
    const SCOPED = ScopedValue(1)
    @noinline function make_size(x::Int)
        return x + 4
    end
    function make_color(red::Int, green::Int)
        return Color(red, green)
    end
    @noinline function skip(x::Int)
        return nothing
    end
    @noinline function read_red(color::Color)
        return color.red
    end
    $(join(make_function(index, last(BODIES[index])) for index in eachindex(BODIES)))
    function run_one(arguments::Vector{String})::Int
        kind = parse(Int, arguments[1])
        count = parse(Int, arguments[2])
        color = make_color(1, 2)
        table = Dict{Symbol,String}(:red => "a", :green => "bc", :blue => "def")
        $(join("if kind == $index\n println(sum_$index(count, color, table, :green))\n end\n" for index in eachindex(BODIES)))
        return 0
    end
    """

build_counter()
mktempdir() do folder
    with_new_server(folder) do send
        code, answer = send("set", "main"; input = PROGRAM)
        contains(answer, "\"errors\": []") || error(answer)
        path = joinpath(folder, "constant-costs")
        code, answer = send("build", "main", "run_one(Vector{String})", path)
        code == 0 || error(answer)
        for (index, (name, _)) in enumerate(BODIES)
            few, many = (count_program_runs(rounds -> `$path $index $rounds`, rounds, 5; has_fixed_addresses = true) for rounds in (10_000, 5_010_000))
            println(rpad(name, 18), lpad(round((many.instructions - few.instructions) / 5_000_000; digits = 2), 8), " instructions", lpad(round((many.processor_ns - few.processor_ns) / 5_000_000; digits = 2), 8), " ns")
        end
    end
end
