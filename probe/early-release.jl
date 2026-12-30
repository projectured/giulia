# Compiles programs for the probe of the early release: step 1 of the plan plan/pending/a-part-of-a-program-runs-without-a-search.md, part 1.
#
# It needs the machine and the compiler with `probe/early-release.patch`. For each program it writes three files into the folder: `<name>.code` and
# `<name>.request`, which `early-release.sh` gives to the run process, and `<name>.slots` with the number and the name of each slot.
#
#   julia --project=<checkout with the patch> probe/early-release.jl <folder> <name of a program> ...
#
# With `plain` before the name of a program, as `plain:compiler`, its code has no hooks. `early-release-times.py` measures such a program. With `checked` before the name, the code
# has the check of an open arena at each write of a reference, and no other hook: it compares the address of the object with the start of a block, which is 0 in the run. With `taken`, each check
# calls the hook, so `<name>.arenas` counts the writes that reach a check.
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
const ARENA_HOOK = r"^  call void %x\d+\(ptr %table, (?:ptr %?[\w.]+, i64 [^,\n]+, i64 (?:\$?\d+|%\w+), i64 \$?\d+, i64 \d+|i64 (?:%a2|0|-\d+), ptr %?[\w.]+)\)\n"m
make_plain_block(llvm_text) = make_stored_block(replace(llvm_text, HOOK => "", ARENA_HOOK => ""))

const ARENA_WRITE = r"^  call void %x\d+\(ptr %table, ptr (%?[\w.]+), i64 ([^,]+), i64 (?:\$?\d+|%\w+), i64 \$?\d+, i64 \d+\)$"
const EMPTY_ENTRY = 146                     # the place of an entry of `Machine` that is always `NULL`
const CHECK_COUNTS = [0, 0]                 # the writes with a check, and all writes

"Whether the write before a hook can put a reference into the object. A store of a type without a pointer can not, nor can a change of the number of the elements."
function holds_reference(lines, index)
    index == "0" && return false
    stored = findlast(startswith("  store "), lines)
    return stored === nothing || length(lines) - stored > 6 || occursin(r"ptr|%", match(r"^  store (?:volatile )?(\{.*?\}|\[.*?\]|<.*?>|\S+) ", lines[stored])[1])
end

"Puts the check of an open arena at the place of each hook after a write. The code of a block then has more parts, so a `phi` gets the name of the last one."
function add_arena_checks(llvm_text, comparison)
    lines, label, last_parts = String[], "", Dict{String, String}()
    for line in split(replace(llvm_text, HOOK => ""), '\n')
        startswith(line, "define ") && (label = "")
        name = match(r"^([\w.]+):", line)
        name === nothing || (label = String(name[1]))
        write = match(ARENA_WRITE, line)
        if write === nothing
            occursin(ARENA_HOOK, line * "\n") || push!(lines, line)
            continue
        end
        address = splice!(lines, length(lines)-2:length(lines))
        occursin("i64 170", address[2]) || error("the lines before a hook changed")
        CHECK_COUNTS[2] += 1
        holds_reference(lines, write[2]) || continue
        CHECK_COUNTS[1] += 1
        number = CHECK_COUNTS[1]
        append!(lines, ["  %arena_machine$number = load ptr, ptr %table", "  %arena_place$number = getelementptr ptr, ptr %arena_machine$number, i64 $EMPTY_ENTRY",
            "  %arena_start$number = load ptr, ptr %arena_place$number", "  %arena_old$number = icmp $comparison ptr $(write[1]), %arena_start$number",
            "  br i1 %arena_old$number, label %arena_note$number, label %arena_next$number", "arena_note$number:"])
        append!(lines, address)
        append!(lines, [line * " cold", "  br label %arena_next$number", "arena_next$number:"])
        last_parts[label] = "arena_next$number"
    end
    rename(place) = (name = match(r"%([\w.]+) \]", place)[1]; "%$(get(last_parts, name, name)) ]")
    return join([occursin(r"^  %\S+ = phi ", line) ? replace(line, r"%[\w.]+ \]" => rename) : line for line in lines], '\n')
end
make_checked_block(llvm_text, comparison) = make_stored_block(join([add_arena_checks(part, comparison) for part in split(llvm_text, r"(?<=\n\}\n)")], ""))
const BLOCK_MAKERS = Dict("" => make_stored_block, "plain:" => make_plain_block, "checked:" => text -> make_checked_block(text, "ult"), "taken:" => text -> make_checked_block(text, "uge"))

function main(folder, names)
    mkpath(folder)
    write(joinpath(folder, "runtime"), get_runtime_path())
    for group in names
        # `small+compiler` compiles the program of the first name one time, and writes its files for the input of each name.
        kind = match(r"^(?:plain:|checked:|taken:)?", group).match
        inputs = split(chopprefix(group, kind), '+')
        text, _, _ = PROGRAMS[first(inputs)]()
        time = @elapsed compiled = compile_program(BLOCK_MAKERS[kind], text, Dict{String,Int}())
        println("$group: compiled in ", round(time; digits = 1), " s, ", length(compiled.offsets), " slots")
        CHECK_COUNTS[2] > 0 && println("   ", CHECK_COUNTS[1], " of ", CHECK_COUNTS[2], " places of a write have a check")
        for input in inputs
            name = "$kind$input"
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
