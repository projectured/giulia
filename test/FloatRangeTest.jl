# The ranges with items of the type `Float64`: `start:step:stop`, `start:stop` and each form of `range`. Stock Julia makes the same ranges, and the comparison is by the bits of the fields, of the items and of the
# sum. The numbers are random, and the hard cases stand in a table.

using Random

load_helpers("LibraryCalls")

const FLOAT_RANGE_LIBRARY = CALL_LIBRARY * read_groups("trigonometry.gl", "floatrange.gl")

# Each number comes as its bits, so no text of a number changes it. The sign of a `NaN` depends on the order of the operands in the machine code, so it does not count.
const FLOAT_RANGE_TEXT = """
    function get_bits(number::Float64)::String
        if isnan(number)
            return "NaN"
        end
        return string(reinterpret(Int, number))
    end
    function get_bits(number::TwicePrecision{Float64})::String
        return string(get_bits(number.hi), "+", get_bits(number.lo))
    end
    # One number from all items, which changes with each bit and with their order.
    function mix_items(items::I)::Int where {I}
        total = 0
        for item in items
            total = total * 31
            if !isnan(item::Float64)
                total = total + reinterpret(Int, item::Float64)
            end
        end
        return total
    end
    # Julia writes the name of `Base.TwicePrecision` with its module.
    function describe_fields(items::I)::String where {I<:StepRangeLen}
        return string(replace(string(typeof(items)), "Base." => ""), " ", get_bits(items.ref), " ", get_bits(items.step), " ", items.len, " ", items.offset)
    end
    function describe_range(items::I)::String where {I<:StepRangeLen}
        count = min(length(items), 300)
        text = string(describe_fields(items), "|", describe_fields(reverse(items)), "|", get_bits(first(items)), " ", get_bits(last(items)), " ", get_bits(step(items)), " ", get_bits(sum(items)), "|", items)
        text = string(text, "|", mix_items(items[1:count]), " ", describe_fields(items[1:count]))
        if count > 4
            text = string(text, "|", describe_fields(items[2:3:count]), "|", describe_fields(items[count:-2:1]), "|", describe_fields(items[3:2]), "|", items[2] in items, items[count] in items)
        end
        return text
    end
    function describe_range(items::I)::String where {I}
        return string(typeof(items), " ", items)
    end
    function describe_call(make::Function)::String
        try
            return describe_range(make())
        catch exception
            return string("throws ", sprint(showerror, exception))
        end
    end
    # The two numbers and the count of a call.
    function read_numbers(text::String)
        parts = split(text, " ")
        return (reinterpret(Float64, parse(Int, String(parts[1]))), reinterpret(Float64, parse(Int, String(parts[2]))), parse(Int, String(parts[3])))
    end
    function run_steps(text::String)::String
        (start, step, count) = read_numbers(text)
        return describe_call(() -> start:step:(start + count * step))
    end
    function run_steps_to_stop(text::String)::String
        (start, stop, count) = read_numbers(text)
        return describe_call(() -> start:((stop - start) / count):stop)
    end
    function run_steps_to_number(text::String)::String
        parts = split(text, " ")
        (start, step, stop) = (reinterpret(Float64, parse(Int, String(parts[1]))), reinterpret(Float64, parse(Int, String(parts[2]))), reinterpret(Float64, parse(Int, String(parts[3]))))
        return describe_call(() -> start:step:stop)
    end
    function run_units(text::String)::String
        (start, stop, count) = read_numbers(text)
        return describe_call(() -> start:(start + count))
    end
    function run_way(text::String)::String
        (start, stop, count) = read_numbers(text)
        return describe_call(() -> range(start, stop; length = count))
    end
    function run_counted(text::String)::String
        (start, step, count) = read_numbers(text)
        return string(describe_call(() -> range(start; step, length = count)), describe_call(() -> range(; stop = start, step, length = count)))
    end
    function run_counted_units(text::String)::String
        (start, stop, count) = read_numbers(text)
        return string(describe_call(() -> range(start; length = count)), describe_call(() -> range(; stop, length = count)))
    end
    function run_whole_way(text::String)::String
        parts = split(text, " ")
        (start, stop, count) = (parse(Int, String(parts[1])), parse(Int, String(parts[2])), parse(Int, String(parts[3])))
        return describe_call(() -> range(start, stop; length = count))
    end
    function run_line(line::String)::String
        parts = split(line, ":")
        (name, numbers) = (String(parts[1]), String(parts[2]))
        if name == "run_steps"
            return run_steps(numbers)
        elseif name == "run_steps_to_stop"
            return run_steps_to_stop(numbers)
        elseif name == "run_steps_to_number"
            return run_steps_to_number(numbers)
        elseif name == "run_units"
            return run_units(numbers)
        elseif name == "run_way"
            return run_way(numbers)
        elseif name == "run_counted"
            return run_counted(numbers)
        elseif name == "run_counted_units"
            return run_counted_units(numbers)
        end
        return run_whole_way(numbers)
    end
    # Many ranges in one call, because each call is a process of its own.
    function run_lines(text::String)::String
        lines = String[]
        for line in split(text, "\\n")
            push!(lines, run_line(String(line)))
        end
        return join(lines, "\\n")
    end
    """

write_numbers(first, second, count) = string(reinterpret(Int, Float64(first)), " ", reinterpret(Int, Float64(second)), " ", count)

"A number of a random kind: a small quotient, a decimal number, a number with random bits, or a whole number."
function make_random_number(random)
    kind = rand(random, 1:6)
    kind == 1 && return rand(random, -50:50) / rand(random, 1:12)
    kind == 2 && return round(rand(random) * 100 - 50; digits = rand(random, 0:4))
    kind == 3 && return (rand(random) - 0.5) * exp2(rand(random, -30:30))
    kind == 4 && return Float64(rand(random, -1000:1000))
    kind == 5 && return ldexp(rand(random) - 0.5, rand(random, -1000:1000))
    return rand(random, -10:10) * 0.1
end

const FLOAT_RANGE_RUNS = ["run_steps", "run_steps_to_stop", "run_units", "run_way", "run_counted", "run_counted_units"]
const HARD_NUMBERS = [0.0, -0.0, 0.1, 0.3, 1.0, -1.0, 2.5, 1 / 3, 1e-300, 5e-324, 1e300, floatmax(Float64), -floatmax(Float64), Inf, NaN, nextfloat(1.0), 2.0^53, 2.0^63, 16777217.0]
const HARD_COUNTS = [-1, 0, 1, 2, 3, 10, 1000]
const HARD_WHOLE_NUMBERS = [0, 1, -1, 7, 3000, 2^53 + 1, 10^15, -10^18, typemax(Int), typemin(Int), typemin(Int) + 1]
# The name of a function and its numbers.
const FLOAT_RANGE_LINES = let random = MersenneTwister(293)
    [[string("run_steps_to_number:", write_numbers(start, step, reinterpret(Int, stop))) for (start, step, stop) in ((0.1, 0.1, 0.3), (0.1, 0.05, 1.0), (0.1, 0.1, 3.0), (0.0, 0.5, 5.0), (0.0, 1.0, 10.0), (1.0, 0.0, 3.0),
        (3.0, -0.1, 0.5), (1.0, 0.1, 0.0), (0.0, 1e-9, 1e-6), (0.0, 1e300, 1e308), (-1.0, 1 / 3, 1.0), (NaN, 1.0, 2.0), (0.0, NaN, 2.0), (0.0, 1.0, NaN), (0.0, 1.0, Inf), (-Inf, 1.0, 0.0), (0.0, Inf, 1.0))];
     [string(name, ":", write_numbers(first, second, count)) for name in FLOAT_RANGE_RUNS for first in HARD_NUMBERS for second in HARD_NUMBERS for count in rand(random, HARD_COUNTS, 2)];
     ["run_whole_way:$first $second $count" for first in HARD_WHOLE_NUMBERS for second in HARD_WHOLE_NUMBERS for count in rand(random, [HARD_COUNTS; 2^40], 3)];
     [string(name, ":", write_numbers(make_random_number(random), make_random_number(random), rand(random, (rand(random, 2:20), rand(random, 2:5000))))) for name in FLOAT_RANGE_RUNS for _ in 1:400];
     [string("run_whole_way:", rand(random, -10^9:10^9) >> rand(random, 0:30), " ", rand(random, Int) >> rand(random, 0:60), " ", rand(random, 2:100_000)) for _ in 1:400]]
end

"The ranges of a call that differ, each with the text of stock Julia and the text of Giulia."
function find_lines(text, wanted, found)
    (lines, wanted_lines, found_lines) = split.((text, wanted, found), "\n")
    length(lines) == length(wanted_lines) == length(found_lines) || return [(first(lines), first(wanted, 500), first(found, 500))]
    return [(line, one, other) for (line, one, other) in zip(lines, wanted_lines, found_lines) if one != other]
end

@testset "each range has the bits of stock Julia" begin
    calls = ["run_lines" => join(lines, "\n") for lines in Iterators.partition(FLOAT_RANGE_LINES, 100)]
    results = run_calls(compile_program(FLOAT_RANGE_LIBRARY * "\n" * FLOAT_RANGE_TEXT), calls)
    @test all(result -> result.outcome == Giulia.passed, results)
    stock_program = define_in_julia("using Base: TwicePrecision\n" * FLOAT_RANGE_TEXT)
    @test reduce(vcat, [find_lines(call.second, run_in_julia(stock_program, call...)[2], result.text) for (call, result) in zip(calls, results)]) == []
end
