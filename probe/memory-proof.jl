# The probe of part 5 of step 2 of plan/pending/the-program-gets-its-memory-back.md: point 5 of the proof of section 12, the count of the searches
# of points 1 to 3, and measures 1 and 9. It needs probe/search-report.patch, which makes the run process write a line after each search and one
# at the end of each call.
#
#   git apply probe/search-report.patch
#   julia --project probe/memory-proof.jl proof 50       the programs of 50 rounds of the comparison `memory`, with the seeds 1000 to 1049
#   julia --project probe/memory-proof.jl measures 19    measures 1 and 9, with a tree of depth 19 and the normal start
#   git apply -R probe/search-report.patch

include(joinpath(@__DIR__, "..", "test", "Setup.jl"))
load_helpers("LanguageComparison")

"Run the calls, and give their results with the lines of the patch for each call."
function run_with_lines(program, calls; time_limit, memory_limit = 2^30)
    path = tempname()
    results = open(file -> redirect_stderr(() -> run_calls(program, calls; time_limit, memory_limit), file), path, "w")
    lines = readlines(path)
    rm(path)
    ends = findall(startswith("end of call: "), lines)
    length(ends) == length(calls) || error("$(length(calls)) calls and $(length(ends)) ends in:\n$(join(lines, '\n'))")
    starts = [1; ends[1:end-1] .+ 1]
    return results, [filter(startswith("search: "), lines[start:stop]) for (start, stop) in zip(starts, ends)]
end

"""
Point 5 of the proof: two runs of each call in a setting that searches have the same searches. A line says after how many values the search
started, and how many values and bytes stayed alive. Also count the searches in each setting of `MEMORY_SETTINGS`.
"""
function prove_same_searches(round_count)
    searches = Dict(name => 0 for (name, _) in MEMORY_SETTINGS)
    counts = Dict(:calls => 0, :compared => 0, :different => 0)
    for seed in 1000:999+round_count
        random = MersenneTwister(seed)
        for _ in 1:20
            prove_same_searches!(random, seed, searches, counts)
        end
    end
    println("calls $(counts[:calls]), compared $(counts[:compared]), different $(counts[:different])")
    println("searches: ", join(("$name $(searches[name])" for (name, _) in MEMORY_SETTINGS), ", "))
end

"One random program: its calls in each setting, and in each setting that searches one more time."
function prove_same_searches!(random, seed, searches, counts)
    text, runs = make_language_program(random)
    program_calls = [run => argument for run in runs for argument in ("", "héllo")]
    program = compile_program(TEXT_FUNCTIONS * text)
    runs_of_settings = [withenv(() -> run_with_lines(program, program_calls; time_limit = 0.02), settings...) for (_, settings) in MEMORY_SETTINGS]
    for ((name, _), (_, lines)) in zip(MEMORY_SETTINGS, runs_of_settings)
        searches[name] += sum(length, lines)
    end
    for setting in (2, 3)
        first_results, first_lines = runs_of_settings[setting]
        second_results, second_lines = withenv(() -> run_with_lines(program, program_calls; time_limit = 0.02), last(MEMORY_SETTINGS[setting])...)
        for index in eachindex(program_calls)
            counts[:calls] += 1
            (has_reached_limit(first_results[index]) || has_reached_limit(second_results[index])) && continue
            counts[:compared] += 1
            first_lines[index] == second_lines[index] && continue
            counts[:different] += 1
            println("seed $seed, call $(program_calls[index]), $(first(MEMORY_SETTINGS[setting])): the searches differ\n",
                    join(first_lines[index], '\n'), "\nand\n", join(second_lines[index], '\n'), "\nin the program:\n$text\n")
        end
    end
end

const MEASURED_PROGRAM = TEXT_FUNCTIONS * """
    const LIBC = "libc.so.6"
    # The example of section 3: 80 million values of 32 bytes, and each 100th stays alive.
    mutable struct Three
        first::Int
        second::Int
        third::Int
    end
    function keep_each_hundredth(text::String)
        kept = Three[]
        for index in 1:80000000
            value = Three(index, index + 1, index + 2)
            if rem(index, 100) == 0
                push!(kept, value)
            end
        end
        GC.gc()
        sum = 0
        for value in kept
            sum = sum + value.first
        end
        return make_number_text(sum)
    end
    # A tree with two children for each value, a text, and an array.
    mutable struct Node
        value::Int
        label::String
        children::Vector{Node}
    end
    function make_tree(depth::Int, value::Int)::Node
        children = Node[]
        if depth > 0
            push!(children, make_tree(depth - 1, 2 * value))
            push!(children, make_tree(depth - 1, 2 * value + 1))
        end
        return Node(value, make_number_text(value), children)
    end
    function sum_tree(node::Node)::Int
        sum = node.value
        for child in node.children
            sum = sum + sum_tree(child)
        end
        return sum
    end
    # The bytes of a small file of the system, and zeros after them.
    function read_small_file(path::String)
        name = UInt8[]
        for index in 1:ncodeunits(path)
            push!(name, codeunit(path, index))
        end
        push!(name, UInt8(0))
        bytes = UInt8[]
        for index in 1:4096
            push!(bytes, UInt8(0))
        end
        file = ccall((:open, LIBC), Int32, (Ptr{UInt8}, Int32), name, Int32(0))
        ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, 4095)
        ccall((:close, LIBC), Int32, (Int32,), file)
        return bytes
    end
    function has_text_at(bytes::Vector{UInt8}, index::Int, text::String)
        for offset in 1:ncodeunits(text)
            if bytes[index + offset - 1] != codeunit(text, offset)
                return false
            end
        end
        return true
    end
    # The memory that only this process has, in kB: the line `Private_Dirty:` of `/proc/self/smaps_rollup`.
    function read_private_memory()
        bytes = read_small_file("/proc/self/smaps_rollup")
        name = "Private_Dirty:"
        index = 1
        while !has_text_at(bytes, index, name)
            index = index + 1
        end
        place = index + ncodeunits(name)
        while bytes[place] == UInt8(32)
            place = place + 1
        end
        number = 0
        while bytes[place] >= UInt8(48) && bytes[place] <= UInt8(57)
            number = 10 * number + Int(bytes[place] - UInt8(48))
            place = place + 1
        end
        return number
    end
    # Measure 9: a copy of the process shares the tree with it, and searches. The copy gives the memory of its own that the search added, in kB.
    function search_in_copy(text::String)
        depth = 0
        for index in 1:ncodeunits(text)
            depth = 10 * depth + Int(codeunit(text, index) - UInt8(48))
        end
        tree = make_tree(depth, 1)
        GC.gc()
        ends = [Int32(0), Int32(0)]
        ccall((:pipe, LIBC), Int32, (Ptr{UInt8},), ends)
        process = ccall((:fork, LIBC), Int32, ())
        if process == Int32(0)
            before = read_private_memory()
            GC.gc()
            answer = [read_private_memory() - before, sum_tree(tree)]
            ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), ends[2], answer, 16)
            ccall((:_exit, LIBC), Cvoid, (Int32,), Int32(0))
        end
        answer = [0, 0]
        ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), ends[1], answer, 16)
        status = [Int32(0)]
        ccall((:waitpid, LIBC), Int32, (Int32, Ptr{UInt8}, Int32), process, status, Int32(0))
        return join_texts([make_number_text(answer[1]), make_number_text(answer[2]), make_number_text(sum_tree(tree))], ",")
    end
    """

"Measures 1 and 9 with a setting of `MEMORY_SETTINGS`, the normal start if none is given."
function measure_memory(depth, setting)
    program = compile_program(MEASURED_PROGRAM)
    println(setting, ":")
    withenv(Dict(MEMORY_SETTINGS)[setting]...) do
        seconds = @elapsed (results, lines) = run_with_lines(program, ["keep_each_hundredth" => ""]; time_limit = 600.0, memory_limit = 2^31)
        println("measure 1: ", only(results).outcome, " ", only(results).text, ", expected ", sum(100:100:80_000_000), ", ",
                round(seconds; digits = 1), " s, ", length(only(lines)), " searches; the last one: ", last(only(lines)))
        (results, lines) = run_with_lines(program, ["search_in_copy" => string(depth)]; time_limit = 600.0, memory_limit = 2^31)
        println("measure 9: ", only(results).outcome, " ", only(results).text, " (kB of its own, the sum in the copy, the sum), expected sum ",
                sum(1:2^(depth + 1) - 1), "; the searches: ", join(only(lines), "; "))
    end
end

if get(ARGS, 1, "") == "proof"
    prove_same_searches(parse(Int, ARGS[2]))
elseif get(ARGS, 1, "") == "measures"
    measure_memory(parse(Int, get(ARGS, 2, "19")), get(ARGS, 3, "normal start"))
end
