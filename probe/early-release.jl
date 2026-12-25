# Compiles programs for the probe of the early release: step 1 of the plan plan/pending/a-part-of-a-program-runs-without-a-search.md, part 1.
#
# It needs the machine and the compiler with `probe/early-release.patch`. For each program it writes three files into the folder: `<name>.code` and
# `<name>.request`, which `early-release.sh` gives to the run process, and `<name>.slots` with the number and the name of each slot.
#
#   julia --project=<checkout with the patch> probe/early-release.jl <folder> <name of a program> ...
#
# With `plain` before the name of a program, as `plain:compiler`, its code has no hooks. `early-release-times.py` measures such a program.
include(joinpath(@__DIR__, "..", "test", "Setup.jl"))
load_helpers("LanguageRun")
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"))

include("early-release-programs.jl")

"""
Write what the run process needs for a call of a function into `<name>.code` and `<name>.request`. So the run needs no memory of this process, and another
seed or another limit needs no new compile.
"""
function write_request(folder, name, compiled, start, argument)
    script = joinpath(folder, "$name.save")
    write(script, "#!/bin/sh\ncat > '$(joinpath(folder, name)).request'\ncp \"\$2\" '$(joinpath(folder, name)).code'\n")
    chmod(script, 0o755)
    try
        run_calls(compiled, [start => argument]; time_limit = 6000.0, memory_limit = 2^34, runtime_path = script)
    catch exception
        exception isa EOFError || rethrow()      # the script gives no answer
    end
    rm(script)
end

const HOOK = r"^  call void %(?:x\d+|n)\(ptr %table, i64 \d+, ptr (?:null|%early), i64 [^\n]*\)\n|^  store volatile [^\n]* zeroinitializer, ptr %early\n"m
# Those of `open-arenas.patch`.
const ARENA_HOOK = r"^  call void %x\d+\(ptr %table, (?:ptr %?[\w.]+, i64 [^,\n]+, i64 \$?\d+, i64 \$?\d+, i64 \d+|i64 (?:%a2|0|-\d+), ptr %?[\w.]+)\)\n"m
make_plain_block(llvm_text) = make_stored_block(replace(llvm_text, HOOK => "", ARENA_HOOK => ""))

function main(folder, names)
    mkpath(folder)
    write(joinpath(folder, "runtime"), get_runtime_path())
    for group in names
        # `small+compiler` compiles the program of the first name one time, and writes its files for the input of each name.
        is_plain = startswith(group, "plain:")
        inputs = split(chopprefix(group, "plain:"), '+')
        text, _, _ = PROGRAMS[first(inputs)]()
        time = @elapsed compiled = compile_program(is_plain ? make_plain_block : make_stored_block, text, Dict{String,Int}())
        println("$group: compiled in ", round(time; digits = 1), " s, ", length(compiled.offsets), " slots")
        for input in inputs
            name = is_plain ? "plain:$input" : input
            input_text, start, argument = PROGRAMS[input]()
            input_text == text || error("$input is another program than $(first(inputs))")
            write_request(folder, name, compiled, start, argument)
            open(joinpath(folder, "$name.slots"), "w") do file
                foreach(((slot, number),) -> println(file, number, '\t', slot), sort!(collect(compiled.slot_numbers); by = last))
            end
        end
        flush(stdout)
    end
end

main(ARGS[1], ARGS[2:end])
