# Random changes between the random versions. After each one, the picture is that of a fresh executable of the version. A closure whose code changed gives what a fresh executable of its own
# version gives, and each other closure gives what one of the version of now gives.
#
#   julia --project probe/program-changes/random-changes.jl <folder> <count of the changes> <seed>
const FOLDER = ARGS[1]
include("versions.jl")
include("Harness.jl")
read_programs()
const TITLES = [("a", 1), ("title", 20), ("", 3)]
const SHAPE_COUNT = 3                                    # the third shape is of the struct `Triangle`, which some versions do not have
const CHANGE_COUNT = parse(Int, ARGS[2])
const RANDOM = Xoshiro(parse(Int, ARGS[3]))
const CHOICES = [version.choices for version in RANDOM_VERSIONS]

get_given(title) = (isempty(TITLES[title][1]) ? "-" : TITLES[title][1]) * " " * string(TITLES[title][2])
has_shape(version, shape) = shape < SHAPE_COUNT || CHOICES[version][:shapes] == 2
ask_all(probe, version) = (
    picture = ask_line(probe, "draw"),
    marks = (ask(probe, "marks"); ask_line(probe, "call 1")),
    boards = (ask(probe, "board"); [has_shape(version, shape) ? (ask(probe, "show $shape"); ask_line(probe, "call 2")) : "no method" for shape in 1:SHAPE_COUNT]),
    labels = [ask_line(probe, "label $(get_given(title))") for title in eachindex(TITLES)],
    works = [(ask(probe, "later $(get_given(title))"); ask_line(probe, "start $title")) for title in eachindex(TITLES)])
const EXPECTED = map(enumerate(RANDOM_VERSIONS)) do (index, version)
    probe = start_process(version.name)
    answers = ask_all(probe, index)
    check("the end of $(version.name)", stop_process(probe), 0)
    answers
end

# What the code of a closure depends on: `get_size` is small, so a closure that uses it has a copy of it. The code of `() -> MARKS` holds neither the type nor the value of the constant.
get_code(kind, choices) =
    kind == :label ? (choices[:label] == 2 ? (2, 0) : (choices[:label], choices[:size])) :
    kind == :marks ? choices[:mark_cell] :
    kind == :work ? choices[:size] : choices[kind]

# A closure that the program keeps. `given` is the number of its title, or the number of the cell that it calls.
struct Closure
    kind::Symbol
    code::Any
    given::Int
end

# The last version that had a code: a closure whose code the version of now does not have stays in it.
const LAST_WITH_CODE = Dict{Any,Int}()
note_version(version) = for kind in (:label, :marks, :outer, :board, :work)
    LAST_WITH_CODE[(kind, get_code(kind, CHOICES[version]))] = version
end
find_version(closure) = LAST_WITH_CODE[(closure.kind, closure.code)]

# A call stays in the version of its caller when this version has the code of the closure. Else it goes to the version of now, or to the last version that had the code.
function find_value(cells, index, shape, caller)
    cell = cells[index]
    version = cell.code == get_code(cell.kind, CHOICES[caller]) ? caller : find_version(cell)
    cell.kind == :label && return EXPECTED[version].labels[cell.given]
    cell.kind == :marks && return EXPECTED[version].marks
    cell.kind == :board && return EXPECTED[version].boards[shape]
    inner = find_value(cells, cell.given, shape, version)
    return inner == "no method" ? inner : CHOICES[version][:outer] == 1 ? "($inner)" : "<$inner>"
end
read_memory(probe) = parse(Int, split(read("/proc/$(getpid(probe.process))/statm", String))[2]) * 4096 / 1e6

global now, count, steps, shape = 1, 0, 0, 1
note_version(now)
probe = start_process("first")
ask(probe, "show 1")
cells, works = Closure[], Closure[]
is_started = Bool[]
seen = Set{Int}()
times, entries, memory = Vector{Int}[], Int[], Pair{Int,Any}[]
kinds = Dict{Any,Int}()                                  # the calls of old and new closures, for each kind
started = time()
for step in 1:CHANGE_COUNT
    global now, steps = rand(RANDOM, 1:length(RANDOM_VERSIONS)), step
    global count, shape
    choices, name = CHOICES[now], RANDOM_VERSIONS[now].name
    if rand(RANDOM) < 0.1
        refused = rand(RANDOM, ["step", "field"])
        check("the refusal before the change $step", first(ask_line(probe, "change $(PROGRAMS[refused])"), 8), "refused:")
    end
    answer = ask_line(probe, "change $(PROGRAMS[name])")
    startswith(answer, "changed to") || (check("the change $step to $name", answer, "changed to"); break)
    note_version(now)
    if get(ENV, "PROBE_CHECK", "yes") == "yes" && (!(now in seen) || rand(RANDOM) < 0.1)
        check("the codes after the change $step to $name", ask_line(probe, "check"), "codes right") || break
        push!(seen, now)
    end
    push!(times, parse.(Int, split(ask_line(probe, "times"))[2:end]))
    push!(entries, parse(Int, last(split(answer))))
    check("the picture after the change $step to $name", ask_line(probe, "draw"), EXPECTED[now].picture)
    count += choices[:work] == 1 ? 1 : 100
    check("the tick after the change $step", ask_line(probe, "tick"), "count $count")
    if rand(RANDOM) < 0.3
        shape = rand(RANDOM, filter(index -> has_shape(now, index), 1:SHAPE_COUNT))
        ask(probe, "show $shape")
    end
    if length(cells) < 100 && rand(RANDOM) < 0.4
        kind = rand(RANDOM, isempty(cells) ? [:label, :marks, :board] : [:label, :marks, :board, :outer, :outer])
        given = kind == :label ? rand(RANDOM, 1:length(TITLES)) : kind == :outer ? rand(RANDOM, 1:length(cells)) : 0
        ask(probe, kind == :label ? "keep $(get_given(given))" : kind == :outer ? "outer $given" : string(kind))
        push!(cells, Closure(kind, get_code(kind, choices), given))
    end
    if rand(RANDOM) < 0.3
        given = rand(RANDOM, 1:length(TITLES))
        ask(probe, "later $(get_given(given))")
        push!(works, Closure(:work, get_code(:work, choices), given))
        push!(is_started, false)
    end
    for index in (isempty(cells) ? Int[] : rand(RANDOM, 1:length(cells), 4))
        expected = find_value(cells, index, shape, now)
        is_old = cells[index].code != get_code(cells[index].kind, choices)
        key = (cells[index].kind, is_old ? "old" : "new", expected == "no method" ? "no method" : "value")
        kinds[key] = get(kinds, key, 0) + 1
        check("the $(cells[index].kind) $index after the change $step, from $(RANDOM_VERSIONS[find_version(cells[index])].name)", ask_line(probe, "call $index"), expected)
    end
    marks = findall(cell -> cell.kind == :marks, cells)
    if !isempty(marks)
        # Two closures give one object when their versions have the same constant.
        first_place, second_place = rand(RANDOM, marks, 2)
        get_choice(place) = CHOICES[find_version(cells[place])][:marks]
        check("the constants of the cells $first_place and $second_place after the change $step", ask_line(probe, "same $first_place $second_place"), string(get_choice(first_place) == get_choice(second_place)))
    end
    waiting = findall(!, is_started)
    if !isempty(waiting) && rand(RANDOM) < 0.3
        index = rand(RANDOM, waiting)
        version = find_version(works[index])
        key = (:work, works[index].code != get_code(:work, choices) ? "old" : "new", "value")
        kinds[key] = get(kinds, key, 0) + 1
        check("the task $index after the change $step, from $(RANDOM_VERSIONS[version].name)", ask_line(probe, "start $index"), EXPECTED[version].works[works[index].given])
        is_started[index] = true
    end
    step in (CHANGE_COUNT ÷ 10, CHANGE_COUNT ÷ 2, CHANGE_COUNT) && push!(memory, step => (ask_line(probe, "memory"), round(read_memory(probe); digits = 1)))
    isempty(FAULTS) || break
end
println(steps, " changes between ", length(RANDOM_VERSIONS), " versions in ", round(time() - started; digits = 1), " s, ", length(cells), " kept cells, ", length(works), " tasks")
for (key, number) in sort!(collect(kinds); by = string)
    println("  calls of ", join(key, ", "), ": ", number)
end
get_middle(values) = sort(values)[(end + 1) ÷ 2]
for (index, name) in enumerate(["the version", "the comparison of the lists", "the program stands still"])
    values = [change[index] / 1e6 for change in times]
    println(name, ": median ", round(get_middle(values); digits = 3), " ms, largest ", round(maximum(values); digits = 3), " ms")
end
println("the changed entries of the table: median ", get_middle(entries), ", largest ", maximum(entries))
for (step, (text, size)) in memory
    println("after ", step, " changes: ", text, ", memory of the process ", size, " MB")
end
println("the end: ", stop_process(probe))
println(isempty(FAULTS) ? "no fault" : "$(length(FAULTS)) faults")
exit(isempty(FAULTS) ? 0 : 1)
