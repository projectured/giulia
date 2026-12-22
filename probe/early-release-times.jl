# Runs a program with other limits for the start of a search, without the hooks of the probe: the probe of step 1 of the plan
# plan/pending/a-part-of-a-program-runs-without-a-search.md, part 3. It needs `probe/early-release.patch`.
#
#   julia --project=<checkout with the patch> probe/early-release-times.jl <rounds> <name of a program> ...
include(joinpath(@__DIR__, "..", "test", "Setup.jl"))
load_helpers("LanguageRun")
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"))
include("early-release-programs.jl")

const HOOK = r"^  call void %(?:x\d+|n)\(ptr %table, i64 \d+, ptr (?:null|%early), i64 [^\n]*\)\n|^  store volatile [^\n]* zeroinitializer, ptr %early\n"m
make_block(llvm_text) = get!(() -> make_code_block(with_target_machine(machine -> compile_llvm_text(replace(llvm_text, HOOK => ""), machine))), CODE_BLOCKS, llvm_text)

const LIMITS = [256, 128, 64, 32, 16, 8]
get_median(values) = sort(values)[cld(length(values), 2)]

for name in ARGS[2:end]
    text, start, argument = PROGRAMS[name]()
    compiled = compile_program(text)
    rows = Dict(limit => Vector{Int}[] for limit in LIMITS)
    for _ in 1:parse(Int, ARGS[1]), limit in LIMITS
        report = tempname()
        (result,) = withenv("GIULIA_SEARCH_REPORT" => report, "GIULIA_SEARCH_SIZE" => string(limit << 20)) do
            run_calls(compiled, [start => argument]; time_limit = 600.0, memory_limit = 2^34)
        end
        result.outcome == Giulia.passed || error(result.text)
        push!(rows[limit], parse.(Int, split(read(report, String))))
    end
    println("$name: limit MB, CPU s (median, smallest, largest), searches, s in searches, longest search ms, largest memory MB")
    for limit in LIMITS
        columns = [getindex.(rows[limit], place) for place in 1:5]
        times = columns[1] ./ 1e9
        println(lpad(limit, 5), "  ", join(round.((get_median(times), minimum(times), maximum(times)); digits = 2), ' '), "  ", get_median(columns[2]), "  ",
                round(get_median(columns[3]) / 1e9; digits = 2), "  ", round(get_median(columns[4]) / 1e6; digits = 1), "  ", round(Int, get_median(columns[5]) / 1024))
    end
end
