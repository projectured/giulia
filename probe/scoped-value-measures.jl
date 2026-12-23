# Measure 7 of section 12 of plan/pending/the-program-gets-its-memory-back.md: the read of a scoped value, with the value of a `with` and with its
# first value. It also shows the entry and the exit of a `with`. Giulia runs each loop in a run process with the normal start, and stock Julia runs
# the same functions.
#
#   julia --startup-file=no --project probe/scoped-value-measures.jl
#
# Each time is for one read or one `with`: the difference of two loops, one with it and one without it. Each loop calls a function that is too large
# for a copy, so no read moves out of its loop. Each number is the least of 7 rounds.
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
foreach(name -> delete!(ENV, name), ("GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY"))
load_helpers("LanguageRun", "LanguageText")

const PROBE_PROGRAM = """
    const DEPTH = ScopedValue(2)
    const CHOICE = ScopedValue{Union{Int, Nothing}}(nothing)

    function read_count(text::String)
        count = 0
        for index in 1:ncodeunits(text)
            count = count * 10 + Int(codeunit(text, index)) - 48
        end
        return count
    end

    function compute_with_read(index::Int, value::Int)
        return (index + 1) * 3 + (index + 2) * 5 + (index + 3) * 7 + (index + 4) * 9 + DEPTH[]
    end

    function compute_without_read(index::Int, value::Int)
        return (index + 1) * 3 + (index + 2) * 5 + (index + 3) * 7 + (index + 4) * 9 + value
    end

    function sum_reads(count::Int)
        total = 0
        for index in 1:count
            total = total + compute_with_read(index, 2)
        end
        return total
    end

    function sum_no_reads(count::Int)
        total = 0
        for index in 1:count
            total = total + compute_without_read(index, 2)
        end
        return total
    end

    function sum_withs(count::Int)
        total = 0
        for index in 1:count
            total = total + with(() -> compute_without_read(index, 2), DEPTH => index)
        end
        return total
    end

    function sum_closures(count::Int)
        total = 0
        for index in 1:count
            action = () -> compute_without_read(index, 2)
            total = total + action()
        end
        return total
    end

    function read_first(text::String)
        return make_number_text(sum_reads(read_count(text)))
    end

    function read_inside(text::String)
        count = read_count(text)
        return make_number_text(with(() -> sum_reads(count), DEPTH => 2))
    end

    function read_nothing(text::String)
        return make_number_text(sum_no_reads(read_count(text)))
    end

    function enter_with(text::String)
        return make_number_text(sum_withs(read_count(text)))
    end

    function enter_closure(text::String)
        return make_number_text(sum_closures(read_count(text)))
    end
    """

const program = compile_program(TEXT_FUNCTIONS * PROBE_PROGRAM)

"The time of one round of a loop of the program, in ns, from runs with `count` and `2 count` rounds."
function measure_giulia(name, count)
    run_once(rounds) = @elapsed begin
        (result,) = run_calls(program, [name => string(rounds)]; time_limit = 60.0)
        result.outcome == Giulia.passed || error("$name: $(result.outcome) $(result.text)")
    end
    run_once(count)
    return 1e9 * minimum(_ -> (run_once(2count) - run_once(count)) / count, 1:7)
end

const julia_module = define_in_julia(TEXT_FUNCTIONS * PROBE_PROGRAM)
const julia_call = (name, count) -> Base.invokelatest(getglobal(julia_module, Symbol(name)), string(count))

"The same in stock Julia."
function measure_julia(name, count)
    julia_call(name, count)
    return 1e9 * minimum(_ -> (@elapsed(julia_call(name, 2count)) - @elapsed(julia_call(name, count))) / count, 1:7)
end

for (text, name, base, count) in (("the read of a scoped value in a `with`", "read_inside", "read_nothing", 50_000_000), ("the read of its first value", "read_first", "read_nothing", 50_000_000),
                                  ("the entry and the exit of a `with`", "enter_with", "enter_closure", 5_000_000))
    giulia = measure_giulia(name, count) - measure_giulia(base, count)
    julia = measure_julia(name, count ÷ 10) - measure_julia(base, count ÷ 10)
    println("measure 7, $text: Giulia ", round(giulia; digits = 2), " ns, Julia ", round(julia; digits = 2), " ns")
end
