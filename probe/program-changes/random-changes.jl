# Random changes between the random versions. After each one, the picture is that of a fresh executable of the version. A closure whose code changed gives what a fresh executable of its own
# version gives, and each other closure gives what one of the version of now gives.
#
#   julia --project probe/program-changes/random-changes.jl <folder> <count of the changes> <seed>
const FOLDER = ARGS[1]
include("versions.jl")
include("Harness.jl")
read_programs()
const TITLES = [("a", 1), ("title", 20), ("", 3)]
const CHANGE_COUNT = parse(Int, ARGS[2])
const RANDOM = Xoshiro(parse(Int, ARGS[3]))

ask_all(probe) = (picture = ask_line(probe, "draw"), labels = [ask_line(probe, "label $(isempty(title) ? "-" : title) $count") for (title, count) in TITLES],
                  works = [begin ask(probe, "later $(isempty(title) ? "-" : title) $count"); ask_line(probe, "start $index") end for (index, (title, count)) in enumerate(TITLES)])
const EXPECTED = map(RANDOM_VERSIONS) do version
    probe = start_process(version.name)
    answers = ask_all(probe)
    check("the end of $(version.name)", stop_process(probe), 0)
    answers
end

# The code of a closure: `get_size` is small, so the closure has a copy of it.
get_label_code(choices) = choices[:label] == 2 ? (2, 0) : (choices[:label], choices[:size])
get_work_code(choices) = choices[:size]

mutable struct Closure
    code::Any
    title::Int
end

const last_with_label, last_with_work = Dict{Any,Int}(), Dict{Any,Int}()
global now, count, steps = 1, 0, 0
note_version() = (last_with_label[get_label_code(RANDOM_VERSIONS[now].choices)] = now; last_with_work[get_work_code(RANDOM_VERSIONS[now].choices)] = now)
note_version()
probe = start_process("first")
cells, works = Closure[], Closure[]
times, counts = Vector{Int}[], Int[]
get_given(title) = (isempty(TITLES[title][1]) ? "-" : TITLES[title][1]) * " " * string(TITLES[title][2])
started = time()
for step in 1:CHANGE_COUNT
    global now, count, steps = rand(RANDOM, 1:length(RANDOM_VERSIONS)), count, step
    answer = ask_line(probe, "change $(PROGRAMS[RANDOM_VERSIONS[now].name])")
    startswith(answer, "changed to") || check("the change $step to $(RANDOM_VERSIONS[now].name)", answer, "changed to")
    note_version()
    push!(times, parse.(Int, split(ask_line(probe, "times"))[2:end]))
    expected = EXPECTED[now]
    check("the picture after the change $step to $(RANDOM_VERSIONS[now].name)", ask_line(probe, "draw"), expected.picture)
    count += RANDOM_VERSIONS[now].choices[:work] == 1 ? 1 : 100
    check("the tick after the change $step", ask_line(probe, "tick"), "count $count")
    if length(cells) < 60 && rand(RANDOM) < 0.3
        title = rand(RANDOM, 1:length(TITLES))
        ask(probe, "keep $(get_given(title))")
        push!(cells, Closure(get_label_code(RANDOM_VERSIONS[now].choices), title))
    end
    if rand(RANDOM) < 0.3
        title = rand(RANDOM, 1:length(TITLES))
        ask(probe, "later $(get_given(title))")
        push!(works, Closure(get_work_code(RANDOM_VERSIONS[now].choices), title))
    end
    for index in rand(RANDOM, 1:max(1, length(cells)), 3)
        index > length(cells) && continue
        version = last_with_label[cells[index].code]
        check("the cell $index after the change $step, from $(RANDOM_VERSIONS[version].name)", ask_line(probe, "call $index"), EXPECTED[version].labels[cells[index].title])
    end
    waiting = findall(work -> work.title != 0, works)
    if !isempty(waiting) && rand(RANDOM) < 0.3
        index = rand(RANDOM, waiting)
        version = last_with_work[works[index].code]
        check("the task $index after the change $step, from $(RANDOM_VERSIONS[version].name)", ask_line(probe, "start $index"), EXPECTED[version].works[works[index].title])
        works[index].title = 0
    end
    length(FAULTS) > 5 && break
end
println(steps, " changes between ", length(RANDOM_VERSIONS), " versions in ", round(time() - started; digits = 1), " s, ", length(cells), " kept cells, ", length(works), " tasks")
for (index, name) in enumerate(["the read of the lists", "the comparison of the structs", "the code and the lists", "the program stands still"])
    values = sort!([change[index] for change in times]) ./ 1e6
    println(name, ": median ", round(values[(end + 1) ÷ 2]; digits = 3), " ms, largest ", round(values[end]; digits = 3), " ms")
end
println(ask_line(probe, "memory"))
println("the end: ", stop_process(probe))
println(isempty(FAULTS) ? "no fault" : "$(length(FAULTS)) faults")
exit(isempty(FAULTS) ? 0 : 1)
