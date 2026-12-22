# Measures 5 and 6 of section 12 of plan/pending/the-program-gets-its-memory-back.md: a throw that a `catch` 10 calls up takes, and the entry
# and the exit of a `try`. Giulia runs each loop in a run process with the normal start, and stock Julia runs the same functions.
#
#   julia --startup-file=no --project probe/exception-measures.jl
#
# Each time is for one call. A run of Giulia has a fixed cost, so the time of a call is the difference of a run with 2 n calls and a run with n
# calls, divided by n. Each number is the least of 7 rounds.
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
foreach(name -> delete!(ENV, name), ("GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY"))
load_helpers("LanguageRun", "LanguageText")

const PROBE_PROGRAM = """
    struct ProbeException <: Exception
        depth::Int
    end

    function read_count(text::String)
        count = 0
        for index in 1:ncodeunits(text)
            count = count * 10 + Int(codeunit(text, index)) - 48
        end
        return count
    end

    function call_deep(depth::Int, exception::ProbeException)::Int
        if depth == 0
            if exception.depth > 0
                throw(exception)
            end
            return 1
        end
        # LLVM makes a loop from a function that adds to its own result, and then no call waits.
        return 0 - call_deep(depth - 1, exception)
    end

    function call_in_try(depth::Int, exception::ProbeException)::Int
        try
            return call_deep(depth, exception)
        catch
            return 0
        end
    end

    function throw_deep(text::String)
        exception = ProbeException(1)
        total = 0
        for index in 1:read_count(text)
            total = total + call_in_try(10, exception)
        end
        return make_number_text(total)
    end

    function enter_try(text::String)
        exception = ProbeException(0)
        total = 0
        for index in 1:read_count(text)
            total = total + call_in_try(1, exception)
        end
        return make_number_text(total)
    end

    function enter_no_try(text::String)
        exception = ProbeException(0)
        total = 0
        for index in 1:read_count(text)
            total = total + call_deep(1, exception)
        end
        return make_number_text(total)
    end
    """

const program = compile_program(TEXT_FUNCTIONS * PROBE_PROGRAM)

"The time of one call of a function of the program, in ns, from runs with `count` and `2 count` calls."
function measure_giulia(name, count)
    run_once(calls) = @elapsed begin
        (result,) = run_calls(program, [name => string(calls)]; time_limit = 60.0)
        result.outcome == Giulia.passed || error("$name: $(result.outcome) $(result.text)")
    end
    run_once(count)
    least = minimum(1:7) do _
        (run_once(2count) - run_once(count)) / count
    end
    return round(1e9 * least; digits = 2)
end

const julia_module = define_in_julia(TEXT_FUNCTIONS * PROBE_PROGRAM)
const julia_call = (name, count) -> Base.invokelatest(getglobal(julia_module, Symbol(name)), string(count))

"The same in stock Julia."
function measure_julia(name, count)
    julia_call(name, count)
    least = minimum(1:7) do _
        (@elapsed(julia_call(name, 2count)) - @elapsed(julia_call(name, count))) / count
    end
    return round(1e9 * least; digits = 2)
end

throw_count, try_count = 100_000, 10_000_000
println("measure 5, a throw that a `catch` 10 calls up takes: Giulia ", measure_giulia("throw_deep", throw_count), " ns, Julia ",
        measure_julia("throw_deep", throw_count), " ns")
giulia_try = measure_giulia("enter_try", try_count) - measure_giulia("enter_no_try", try_count)
julia_try = measure_julia("enter_try", try_count) - measure_julia("enter_no_try", try_count)
println("measure 6, the entry and the exit of a `try`: Giulia ", round(giulia_try; digits = 2), " ns, Julia ", round(julia_try; digits = 2), " ns")
