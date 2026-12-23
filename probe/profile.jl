# The probe of plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md, step 1. It needs the run process with `probe/profile.patch`, which `runtime/compile.sh` builds.
#
#   julia --project --startup-file=no probe/profile.jl <run process> <case> [<argument>...]
#
#   step [<function>...]     the walk after each instruction (measure 2), for functions of the language program of the tests; none = a program of this file
#   build <folder>           writes the programs of measure 1 into a folder, and compiles each block again with a line for each instruction (section 5.5)
#   shares <folder> [<factor>]   complete lists (measure 1), and the own shares against `perf` (measure 3), with more rounds
#   cost <folder> <old>      the processor time with a profile (measure 5), and the instructions without one against the run process `old` (measure 4)
using Giulia
const RUNTIME, CASE = ARGS[1], ARGS[2]
include(joinpath(dirname(@__DIR__), "test/Setup.jl"))
load_helpers("LanguageRun", "LanguageText", "MeasurePrograms")
foreach(name -> delete!(ENV, name), ["GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"])
const get_runtime_path = () -> get(task_local_storage(), :runtime, RUNTIME)

const FOLDER = mktempdir()

# Calls of small functions, a recursion, values of an open type, a text of the machine, a direct call of the C library, a search for free memory and an exception.
const STEP_PROGRAM = TEXT_FUNCTIONS * """
const PROBE_LIBRARY = "libc.so.6"
struct Leaf
    value::Int
end
struct Fork
    left::Union{Leaf,Fork}
    right::Union{Leaf,Fork}
end
function make_tree(depth::Int)::Union{Leaf,Fork}
    if depth == 0
        return Leaf(depth + 1)
    end
    return Fork(make_tree(depth - 1), make_tree(depth - 1))
end
function add_values(tree::Leaf)::Int
    return tree.value
end
function add_values(tree::Fork)::Int
    return add_values(tree.left) + add_values(tree.right)
end
function find_size(text::String)
    return ccall((:strlen, PROBE_LIBRARY), Int, (Ptr{UInt8},), text)
end
function check_number(number::Int)
    if rem(number, 3) == 0
        error("three")
    end
    return number
end
function run_steps(text::String)
    sum = 0
    for round in 1:3
        sum = sum + add_values(make_tree(4)) + find_size("some words")
        try
            sum = sum + check_number(round)
        catch exception
            sum = sum + 100
        end
        numbers = Int[]
        for number in 1:40
            push!(numbers, number * round)
        end
        sum = sum + length(numbers)
    end
    return make_number_text(sum)
end
"""

"Run each call in a process of its own, some of them at the same time. Return each call with the path of its report and its result."
function run_all(program, calls)
    return asyncmap(calls; ntasks = 6) do call
        path = tempname(FOLDER)
        runtime = joinpath(FOLDER, "$(basename(path)).sh")
        write(runtime, "#!/bin/sh\nGIULIA_STEP=$path exec $RUNTIME \"\$@\"\n")
        chmod(runtime, 0o755)
        return call, path, only(task_local_storage(() -> run_calls(program, [call]; time_limit = 40.0), :runtime, runtime))
    end
end

function run_steps()
    names = ARGS[3:end]
    program = compile_program(isempty(names) ? STEP_PROGRAM : LANGUAGE_PROGRAM)
    calls = isempty(names) ? [("run_steps", "")] : [(name, "") for name in (names == ["all"] ? unique(m[1] for m in eachmatch(r"^function (run_\w+)\(text::String\)"m, LANGUAGE_PROGRAM)) : names)]
    # For a look at a place: `objdump -D -b binary -m i386:x86-64 --start-address=<place> <file>`.
    haskey(ENV, "CODE_COPY") && cp(program.code_path, ENV["CODE_COPY"]; force = true)
    haskey(ENV, "CODE_COPY") && foreach(slot -> println(program.offsets[slot], " ", slot), sort!(collect(keys(program.offsets)); by = slot -> program.offsets[slot]))
    sums = Dict{String,Int}()
    for settings in ([], ["GIULIA_SEARCH_EACH" => "100", "GIULIA_MOVE_ALL" => "1"]), (call, path, result) in withenv(() -> run_all(program, calls), settings...)
        report = isfile(path) ? read(path, String) : "no report\n"
        words = split(report)
        counts = Dict(words[index] => parse(Int, words[index+1]) for index in 1:2:length(words) - 1 if tryparse(Int, words[index+1]) !== nothing)
        mergewith!(+, sums, counts)
        is_shown = length(calls) == 1 || get(counts, "wrong", 1) > 0 || get(counts, "unknown", 0) > 0 || result.outcome == Giulia.time_over
        is_shown && println(call[1], " ", isempty(settings) ? "" : "with searches ", result.outcome, " ", first(result.text, 60), ": ", strip(report))
    end
    println("all: ", join(("$name $(sums[name])" for name in ["instructions", "code", "machine", "complete", "unknown", "none", "wrong"] if haskey(sums, name)), ", "))
end

# ------------------------------------------------------------------------------------------------------------------------------ build

const PROGRAMS = ["Shapes.gl" => 700000, "TextWork.gl" => 60000, "BinaryTree.gl" => 9000, "CompilerRounds.gl" => 9]
get_name(file) = splitext(file)[1]

"Write the code file, the request without its last text, the names of the slots and the texts of a program into the folder."
function build_program(folder, file)
    measure = only(filter(program -> program.file == file, MEASURE_PROGRAMS))
    path = joinpath(folder, get_name(file))
    arguments = "text"
    if measure.is_compiler
        write(joinpath(folder, "compiler.gl"), CompilerInJulia.SOURCE)
        arguments = "text, \"$(joinpath(folder, "compiler.gl"))\""
    end
    program = compile_program("$(make_measure_text(measure))\nfunction profile_program(text::String)\n    $(measure.start)([$arguments])\n    return \"\"\nend\n")
    entries = Int[]
    for (slot, offset) in program.offsets
        push!(entries, get!(() -> length(program.slot_numbers) + 1, program.slot_numbers, slot), offset)
    end
    header = [length(program.slot_numbers), length(program.offsets), 1, program.caller_offset, 300_000_000, 2^32, program.slot_numbers[TEXT_SLOT]]
    write("$path.request", Int64[header; entries; 0; program.slot_numbers["profile_program(String)"]])
    cp(program.code_path, "$path.code"; force = true)
    open("$path.slots", "w") do output
        println(output, "0 ", program.caller_offset, " (the start)")
        foreach(((slot, offset),) -> println(output, program.slot_numbers[slot], " ", offset, " ", slot), program.offsets)
    end
end

"""
The two functions of `src/Llvm.jl` that give lines to the calls, changed: each instruction gets a line, and an instruction that is no call keeps it to the end.
Only the bytes of the code are compared, so the table of the calls is not used.
"""
function give_lines_to_instructions!()
    text = read(joinpath(dirname(@__DIR__), "src/Llvm.jl"), String)
    changes = ["                @ccall(libllvm.LLVMIsACallInst(instruction::Ptr{Cvoid})::Ptr{Cvoid}) == C_NULL && return\n                count += 1\n" =>
               "                count += 1\n                scope == C_NULL || set_line!(context, instruction, count, scope)\n                @ccall(libllvm.LLVMIsACallInst(instruction::Ptr{Cvoid})::Ptr{Cvoid}) == C_NULL && return\n",
               "@ccall libllvm.LLVMInstructionSetDebugLoc(instruction::Ptr{Cvoid}, C_NULL::Ptr{Cvoid})::Cvoid\n            else" =>
               "set_line!(context, instruction, add_chain!(chains, place, current == main_function), scope)\n            else"]
    for change in changes
        count(first(change), text) == 1 || error("`src/Llvm.jl` has another text")
        text = replace(text, change)
    end
    for expression in Meta.parseall(text).args
        definition = expression isa Expr && expression.head == :macrocall ? last(expression.args) : expression
        definition isa Expr && definition.head == :function && definition.args[1].args[1] in (:number_calls!, :number_chains!) && Core.eval(Giulia, definition)
    end
end

"Compile each block again, and count those with the same bytes of code."
function compare_lines(texts)
    is_same = zeros(Bool, length(texts))
    sizes = zeros(Int, length(texts))
    table_sizes = fill(0 => 0, length(texts))
    next = Threads.Atomic{Int}(1)
    Threads.@threads for _ in 1:Threads.nthreads()
        with_target_machine() do machine
            while (index = Threads.atomic_add!(next, 1)) <= length(texts)
                get_code(block) = block[9:8+only(reinterpret(Int, block[1:8]))]
                old, new = CODE_BLOCKS[texts[index]], Base.invokelatest(compile_stored_block, texts[index], machine)
                sizes[index] = length(get_code(old))
                is_same[index] = get_code(new) == get_code(old)
                # The table has a row for each line, so its size shows that the instructions have lines.
                table_sizes[index] = (length(old) - 8 - sizes[index]) => (length(new) - 8 - length(get_code(new)))
            end
        end
    end
    return is_same, sizes, table_sizes
end

function build_programs(folder)
    mkpath(folder)
    known = Set{String}()
    texts = Pair{String,Vector{String}}[]
    for (file, _) in PROGRAMS
        seconds = @elapsed build_program(folder, file)
        push!(texts, file => filter(text -> !(text in known), collect(keys(CODE_BLOCKS))))
        union!(known, last(last(texts)))
        println(file, ": ", length(last(last(texts))), " new blocks, ", round(seconds; digits = 1), " s")
    end
    give_lines_to_instructions!()
    for (file, program_texts) in texts
        seconds = @elapsed (is_same, sizes, table_sizes) = compare_lines(program_texts)
        has_code = [occursin(r"^define "m, text) for text in program_texts]
        println(file, ": ", count(is_same .& has_code), " of ", count(has_code), " functions have the same code with a line for each instruction (", round(seconds; digits = 1), " s; tables of ", sum(first, table_sizes), " and ", sum(last, table_sizes), " bytes); the others: ",
                join(("$(match(r"@(\S+?)\(", text)[1]) with $size bytes" for (text, same, code, size) in zip(program_texts, is_same, has_code, sizes) if code && !same), ", ")[1:min(end, 600)])
    end
end

# ------------------------------------------------------------------------------------------------------------------------------ shares

"The names and the places of the blocks of a program, sorted by the places."
function read_blocks(path)
    rows = [split(line, ' '; limit = 3) for line in eachline("$path.slots")]
    return sort!([(parse(Int, offset), parse(Int, number), String(name)) for (number, offset, name) in rows])
end

function make_input(path, rounds)
    return IOBuffer([read("$path.request"); reinterpret(UInt8, [ncodeunits(string(rounds))]); codeunits(string(rounds))])
end

function run_program(path, rounds; before = ``, runtime = RUNTIME, settings...)
    command = addenv(`$before $runtime run-functions $path.code`, (string(name) => value for (name, value) in settings)...)
    answer = read(pipeline(command; stdin = make_input(path, rounds), stderr = devnull))
    reinterpret(Int64, answer[1:16]) == [0, 0] || error("$path ended with $(reinterpret(Int64, answer[1:16]))")
end

struct Sample
    part::Int
    is_complete::Bool
    slot::Int
    place::Int
    calls::Vector{Tuple{Int,Int}}
end

function read_samples(path)
    numbers = reinterpret(Int64, read(path))
    samples, place = Sample[], 1
    while place < length(numbers)
        part, is_complete, slot, offset, count = numbers[place:place+4]
        push!(samples, Sample(part, is_complete == 1, slot, offset, [(numbers[place+3+2index], numbers[place+4+2index]) for index in 1:count]))
        place += 5 + 2count
    end
    return samples
end

"The share of each block among the samples of `perf`, by the number of its slot, and the number of the samples."
function read_perf_shares(path, blocks)
    counts, total = Dict{Int,Int}(), 0
    for line in eachline(pipeline(`perf script -i $path.perf -F ip,sym,dso,dsoff`; stderr = devnull))
        total += 1
        found = match(r"\.code\+0x([0-9a-f]+)", line)
        found === nothing && continue
        index = searchsortedlast(first.(blocks), parse(Int, found[1]; base = 16))
        index > 0 && (counts[blocks[index][2]] = get(counts, blocks[index][2], 0) + 1)
    end
    return Dict(slot => count / total for (slot, count) in counts), total
end

function compare_shares(folder, factor)
    lines = asyncmap(PROGRAMS) do (file, rounds)
        rounds *= factor
        path = joinpath(folder, get_name(file))
        rm("$path.samples"; force = true)
        @sync begin
            @async run_program(path, rounds; GIULIA_PROFILE = "$path.samples")
            @async run_program(path, rounds; before = `perf record -q -F 1000 -e cpu-clock:u -o $path.perf`)
        end
        blocks, samples = read_blocks(path), read_samples("$path.samples")
        names = Dict(number => name for (_, number, name) in blocks)
        perf_shares, perf_total = read_perf_shares(path, blocks)
        own = Dict{Int,Int}()
        foreach(sample -> sample.part == 1 && (own[sample.slot] = get(own, sample.slot, 0) + 1), samples)
        show_share(share) = string(round(100share; digits = 1), " %")
        output = IOBuffer()
        println(output, file, ": ", length(samples), " samples, ", perf_total, " of perf; complete ", show_share(count(sample -> sample.is_complete, samples) / length(samples)), "; code, machine, search, C: ",
                join((show_share(count(sample -> sample.part == part, samples) / length(samples)) for part in 1:4), ", "))
        for slot in sort!(collect(union(keys(own), keys(perf_shares))); by = slot -> -get(perf_shares, slot, 0.0))
            ours, theirs = get(own, slot, 0) / length(samples), get(perf_shares, slot, 0.0)
            max(ours, theirs) > 0.05 && println(output, "    ", show_share(ours), " and ", show_share(theirs), " of perf, difference ", round(100abs(ours - theirs); digits = 1), ": ", first(names[slot], 110))
        end
        incomplete = filter(sample -> !sample.is_complete, samples)
        places = Dict{Tuple{Int,String,Int},Int}()
        foreach(sample -> (key = (sample.part, get(names, sample.slot, "no block"), sample.place); places[key] = get(places, key, 0) + 1), incomplete)
        for (key, count) in first(sort!(collect(places); by = last, rev = true), 5)
            println(output, "    without a complete list: ", count, " samples in part ", key[1], ", ", key[2], " at ", key[3])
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
    for (file, rounds) in PROGRAMS
        path = joinpath(folder, get_name(file))
        short = max(1, rounds ÷ 10)
        times = Dict(true => Float64[], false => Float64[])
        for pair in 1:pair_count, is_profiled in (isodd(pair) ? (true, false) : (false, true))
            rm("$path.samples"; force = true)
            start = get_child_time()
            is_profiled ? run_program(path, short; GIULIA_PROFILE = "$path.samples") : run_program(path, short)
            push!(times[is_profiled], get_child_time() - start)
        end
        middle(values) = sort(values)[(end+1)÷2]
        # The half of the runs in the middle, which shows the noise of the machine.
        show_spread(values) = (sorted = sort(values); string(round(Int, 1000sorted[(end+3)÷4]), " to ", round(Int, 1000sorted[(3end+3)÷4])))
        new, old = count_instructions(path, short, RUNTIME), count_instructions(path, short, old_runtime)
        println(file, ": processor time ", round(Int, 1000middle(times[false])), " ms (", show_spread(times[false]), "), with a profile ", round(Int, 1000middle(times[true])), " ms (", show_spread(times[true]), "): ", round(100 * (middle(times[true]) / middle(times[false]) - 1); digits = 2),
                " % more (smallest: ", round(100 * (minimum(times[true]) / minimum(times[false]) - 1); digits = 2), " %); instructions without a profile ", round(100 * (new / old - 1); digits = 4), " % more")
    end
end

CASE == "step" && run_steps()
CASE == "build" && build_programs(ARGS[3])
CASE == "shares" && compare_shares(ARGS[3], parse(Int, get(ARGS, 4, "1")))
CASE == "cost" && measure_costs(ARGS[3], ARGS[4])
