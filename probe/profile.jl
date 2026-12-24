# The measures of plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md that need a clock or many instructions.
#
#   julia --project --startup-file=no probe/profile.jl <run process> <case> [<argument>...]
#
#   step [<function>...]     the list after each instruction (measure 2), for functions of the language program of the tests; none = all of them
#   build <folder>           writes the programs of measure 1 into a folder, for the other cases
#   shares <folder> [longer] complete lists (measure 1), and the own shares against `perf` (measure 3) in the same run; `longer` has five times the rounds
#   cost <folder> <old>      the processor time with a profile (measure 5), and the instructions without one against the run process `old` (measure 4)
using Giulia
const RUNTIME, CASE = ARGS[1], ARGS[2]
include(joinpath(dirname(@__DIR__), "test/Setup.jl"))
load_helpers("LanguageRun", "LanguageText", "MeasurePrograms", "StepProcess")
foreach(name -> delete!(ENV, name), ["GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"])

const FOLDER = mktempdir()

"Run each call in a process of its own, some of them at the same time. Return each call with the path of its report and its result."
function run_all(program, calls, step_path)
    return asyncmap(calls; ntasks = 6) do call
        path = tempname(FOLDER)
        runtime = "$path.sh"
        write(runtime, "#!/bin/sh\nSTEP_REPORT=$path exec $step_path \"\$@\"\n")
        chmod(runtime, 0o755)
        return call, path, only(run_calls(program, [call]; time_limit = 40.0, runtime_path = runtime))
    end
end

function run_steps()
    step_path = build_step_process(FOLDER)
    names = length(ARGS) > 2 ? ARGS[3:end] : unique(found[1] for found in eachmatch(r"^function (run_\w+)\(text::String\)"m, LANGUAGE_PROGRAM))
    program = compile_program(LANGUAGE_PROGRAM)
    # For a look at a place: `objdump -D -b binary -m i386:x86-64 --start-address=<place> <file>`.
    haskey(ENV, "CODE_COPY") && cp(program.code_path, ENV["CODE_COPY"]; force = true)
    sums = zeros(Int, 5)
    for settings in ([], ["GIULIA_SEARCH_EACH" => "100", "GIULIA_MOVE_ALL" => "1"])
        for (call, path, result) in withenv(() -> run_all(program, [(name, "") for name in names], step_path), settings...)
            has_report = isfile(path)
            counts = has_report ? read_step_report(path) : (; stop_count = 0, right = 0, unknown = 0, outside = 0, wrong = 0)
            sums .+= values(counts)
            is_shown = length(names) == 1 || !has_report || counts.wrong > 0 || counts.unknown > 0 || result.outcome == Giulia.time_over
            is_shown && println(call[1], isempty(settings) ? " " : " with searches ", result.outcome, " ", first(result.text, 60), ": ", has_report ? counts : "no report")
        end
    end
    println("all: ", join(("$name $sum" for (name, sum) in zip(("stops", "right", "unknown", "outside", "wrong"), sums)), ", "))
end

# ------------------------------------------------------------------------------------------------------------------------------ build

const PROGRAMS = ["Shapes.gl" => 700000, "TextWork.gl" => 60000, "BinaryTree.gl" => 9000, "CompilerRounds.gl" => 9]
const FACTORS = ["short" => 0.1, "long" => 1, "longer" => 5]
get_name(file) = splitext(file)[1]

"""
Write the code file, the names of the slots, and the requests of a program into the folder: for each factor of the rounds, one of `run-functions` and one of `run-profile`
for a single run.
"""
function build_program(folder, file, rounds)
    measure = only(filter(program -> program.file == file, MEASURE_PROGRAMS))
    path = joinpath(folder, get_name(file))
    arguments = "text"
    if measure.is_compiler
        write(joinpath(folder, "compiler.gl"), CompilerInJulia.SOURCE)
        arguments = "text, \"$(joinpath(folder, "compiler.gl"))\""
    end
    starts = join(("function profile_$name()\n    return run_rounds(\"$(max(1, round(Int, rounds * factor)))\")\nend\n" for (name, factor) in FACTORS))
    program = compile_program("$(make_measure_text(measure))\nfunction run_rounds(text::String)\n    $(measure.start)([$arguments])\n    return \"\"\nend\n$starts")
    caller_offset = open(file -> append_block!(file, get_answer(program.questions, Compiler.ASK_CALLER, "String")), program.code_path, "a")
    entries = Int[]
    for (slot, offset) in program.offsets
        push!(entries, get!(() -> length(program.slot_numbers) + 1, program.slot_numbers, slot), offset)
    end
    counts = [length(program.slot_numbers), length(program.offsets)]
    for (name, factor) in FACTORS
        argument = string(max(1, round(Int, rounds * factor)))
        write("$path.$name.run", Int64[counts; 1; program.caller_offset; 300_000_000; 2^32; program.slot_numbers[TEXT_SLOT]; 0; entries; 0; program.slot_numbers["run_rounds(String)"]; ncodeunits(argument)], argument)
        write("$path.$name.profile", Int64[counts; program.slot_numbers["profile_$name()"]; caller_offset; 300_000_000; 1; entries; 0])
    end
    cp(program.code_path, "$path.code"; force = true)
    open("$path.slots", "w") do output
        println(output, "0 ", caller_offset, " (the start)")
        println(output, "0 ", program.caller_offset, " (the start with a text)")
        foreach(((slot, offset),) -> println(output, program.slot_numbers[slot], " ", offset, " ", slot), program.offsets)
    end
end

function build_programs(folder)
    mkpath(folder)
    for (file, rounds) in PROGRAMS
        println(file, ": ", round(@elapsed(build_program(folder, file, rounds)); digits = 1), " s")
    end
end

# ------------------------------------------------------------------------------------------------------------------------------ shares

"The names and the places of the blocks of a program, sorted by the places."
function read_blocks(path)
    rows = [split(line, ' '; limit = 3) for line in eachline("$path.slots")]
    return sort!([(parse(Int, offset), parse(Int, number), String(name)) for (number, offset, name) in rows])
end

function run_program(path, rounds; before = ``, runtime = RUNTIME)
    answer = read(pipeline(`$before $runtime run-functions $path.code`; stdin = "$path.$rounds.run", stderr = devnull))
    reinterpret(Int64, answer[1:16]) == [0, 0] || error("$path ended with $(reinterpret(Int64, answer[1:16]))")
end

"A profile of one run: the count of the samples, the time in the code, the machine, the search and C functions, that without a list, and the time of each slot whose code ran."
function run_profile(path, rounds; before = ``)
    numbers = reinterpret(Int64, read(pipeline(`$before $RUNTIME run-profile $path.code /`; stdin = "$path.$rounds.profile", stderr = devnull)))
    numbers[1:2] == [0, 0] && numbers[7] == 1 || error("$path ended with $(numbers[1:7])")
    own, place = Dict{Int,Int}(), 18
    for _ in 1:numbers[16]
        time, count, slot, call = numbers[place:place+3]
        # The innermost call has no number when the run was in the code of its function.
        call == 0 && (own[slot] = get(own, slot, 0) + time)
        place += 2 + 2count
    end
    place == length(numbers) + 1 || error("the answer has another form")
    return (; sample_count = numbers[8], part_times = numbers[11:14], unknown_time = numbers[15], own)
end

"""
The share of each block among the samples of `perf`, by the number of its slot, and the number of the samples. A sample in the system, such as in the work for a new
page of memory, counts for the place in the program that made this work, as in a profile.
"""
function read_perf_shares(path, blocks)
    counts, total, start, size = Dict{Int,Int}(), 0, 0, 0
    for line in eachline(pipeline(`perf script -i $path.perf --show-mmap-events -F ip,uregs`; stderr = devnull))
        map = match(r"\[0x([0-9a-f]+)\(0x([0-9a-f]+)\) @ 0 .*\.code$", line)
        map === nothing || ((start, size) = parse.(Int, map.captures; base = 16))
        found = match(r" IP:0x([0-9a-f]+)", line)
        found === nothing && continue
        total += 1
        offset = parse(Int, found[1]; base = 16) - start
        index = 0 <= offset < size ? searchsortedlast(first.(blocks), offset) : 0
        index > 0 && (counts[blocks[index][2]] = get(counts, blocks[index][2], 0) + 1)
    end
    return Dict(slot => count / total for (slot, count) in counts), total
end

function compare_shares(folder, rounds)
    lines = asyncmap(PROGRAMS) do (file, _)
        path = joinpath(folder, get_name(file))
        profile = run_profile(path, rounds; before = `perf record -q -F 1000 -e cpu-clock --user-regs=ip -o $path.perf`)
        blocks = read_blocks(path)
        names = Dict(number => name for (_, number, name) in blocks)
        perf_shares, perf_total = read_perf_shares(path, blocks)
        total = sum(profile.part_times) + profile.unknown_time
        show_share(share) = string(round(100share; digits = 1), " %")
        output = IOBuffer()
        println(output, file, ": ", profile.sample_count, " samples, ", perf_total, " of perf; complete ", string(round(100 * (1 - profile.unknown_time / total); digits = 3), " %"),
                "; code, machine, search, C: ", join((show_share(time / total) for time in profile.part_times), ", "))
        for slot in sort!(collect(union(keys(profile.own), keys(perf_shares))); by = slot -> -get(perf_shares, slot, 0.0))
            ours, theirs = get(profile.own, slot, 0) / total, get(perf_shares, slot, 0.0)
            max(ours, theirs) > 0.05 && println(output, "    ", show_share(ours), " and ", show_share(theirs), " of perf, difference ", round(100abs(ours - theirs); digits = 1), ": ", first(names[slot], 110))
        end
        String(take!(output))
    end
    foreach(print, lines)
end

# ------------------------------------------------------------------------------------------------------------------------------ cost

"The processor time of all child processes that ended, in seconds."
function get_child_time()
    usage = zeros(Int64, 18)
    @ccall getrusage((-1)::Cint, usage::Ptr{Int64})::Cint
    return usage[1] + usage[3] + (usage[2] + usage[4]) / 1e6
end

function count_instructions(path, rounds, runtime)
    run_program(path, rounds; runtime, before = `perf stat -x, -e instructions:u -o $path.count`)
    return parse(Int, split(only(filter(contains("instructions"), readlines("$path.count"))), ',')[1])
end

function measure_costs(folder, old_runtime; pair_count = 21)
    for (file, _) in PROGRAMS
        path = joinpath(folder, get_name(file))
        times = Dict(true => Float64[], false => Float64[])
        for pair in 1:pair_count, is_profiled in (isodd(pair) ? (true, false) : (false, true))
            start = get_child_time()
            is_profiled ? run_profile(path, "short") : run_program(path, "short")
            push!(times[is_profiled], get_child_time() - start)
        end
        middle(values) = sort(values)[(end+1)÷2]
        # The half of the runs in the middle, which shows the noise of the machine.
        show_spread(values) = (sorted = sort(values); string(round(Int, 1000sorted[(end+3)÷4]), " to ", round(Int, 1000sorted[(3end+3)÷4])))
        new, old = count_instructions(path, "short", RUNTIME), count_instructions(path, "short", old_runtime)
        println(file, ": processor time ", round(Int, 1000middle(times[false])), " ms (", show_spread(times[false]), "), with a profile ", round(Int, 1000middle(times[true])), " ms (", show_spread(times[true]), "): ", round(100 * (middle(times[true]) / middle(times[false]) - 1); digits = 2),
                " % more (smallest: ", round(100 * (minimum(times[true]) / minimum(times[false]) - 1); digits = 2), " %); instructions without a profile ", round(100 * (new / old - 1); digits = 4), " % more")
    end
end

CASE == "step" && run_steps()
CASE == "build" && build_programs(ARGS[3])
CASE == "shares" && compare_shares(ARGS[3], get(ARGS, 4, "long"))
CASE == "cost" && measure_costs(ARGS[3], ARGS[4])
