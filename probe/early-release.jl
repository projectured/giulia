# Follows sampled values of real runs, and writes when each one dies: the probe of step 1 of the plan
# plan/pending/a-part-of-a-program-runs-without-a-search.md, part 1.
#
# It needs the machine and the compiler with `probe/early-release.patch`. `runtime/Machine.c` of the patch describes the lines of a report. For each
# program it writes three files into the folder: `<name>.report`, `<name>.slots` with the number and the name of each slot, and `<name>.summaries`
# with what the summary of today says about each method.
#
#   julia --project=<checkout with the patch> probe/early-release.jl <folder> <bytes between two samples> <name of a program> ...
include(joinpath(@__DIR__, "..", "test", "Setup.jl"))
load_helpers("LanguageRun")
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"))

include("early-release-programs.jl")

"What the summary of a method says, as one line: whether it is known, the bits that the method changes, those of arrays, the result and what it holds."
function write_summaries(path, compiled)
    program = compiled.questions
    open(path, "w") do file
        for slot in keys(compiled.slot_numbers)
            endswith(slot, ')') && haskey(compiled.offsets, slot) || continue
            text = try get_answer(program, Compiler.ASK_SUMMARY, slot) catch; "" end
            text == "" && continue
            summary = Compiler.read_summary(text)
            copied = get_answer(program, Compiler.ASK_COPY, slot) != ""
            println(file, join((compiled.slot_numbers[slot], Int(summary.is_known), summary.changed, summary.array_changed, summary.given, summary.held, Int(copied), slot), '\t'))
        end
    end
end

function main(folder, bytes, names)
    for name in names
        text, start, argument = PROGRAMS[name]()
        time = @elapsed compiled = compile_program(text)
        println("$name: compiled in ", round(time; digits = 1), " s, ", length(compiled.offsets), " slots")
        report = joinpath(folder, "$name.report")
        time = @elapsed (result,) = withenv("GIULIA_EARLY_REPORT" => report, "GIULIA_EARLY_BYTES" => bytes) do
            run_calls(compiled, [start => argument]; time_limit = 6000.0, memory_limit = 2^34)
        end
        println("$name: ", result.outcome, ", ", length(result.text), " characters, ", round(time; digits = 1), " s ", first(result.outcome == Giulia.passed ? "" : result.text, 300))
        open(joinpath(folder, "$name.slots"), "w") do file
            foreach(((slot, number),) -> println(file, number, '\t', slot), sort!(collect(compiled.slot_numbers); by = last))
        end
        write_summaries(joinpath(folder, "$name.summaries"), compiled)
        flush(stdout)
    end
end

main(ARGS[1], ARGS[2], ARGS[3:end])
