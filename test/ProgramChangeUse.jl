# Random edits and changes of a program that changes itself. Stock Julia runs the text of each version and gives the expected values.

load_helpers("ProgramEditUse")

const CHANGING_FILE = "test/ChangingProgram.gl"

"The parts of the small program that an edit changes, each one with its texts. The first text is that of the program. No version takes the struct `Triangle` away again."
const CHANGED_PARTS = [
    :colors => ["function make_colors()\n    return $value\nend" for value in ("[\"red\", \"green\"]", "[\"black\", \"white\", \"grey\"]", "[1, 22]")],
    :marks => ["function make_marks()\n    return $value\nend" for value in ("[\"mark\"]", "[\"other\", \"marks\"]", "[5, 6]")],
    :mark_cell => ["@noinline function make_mark_cell()\n    return Cell(() -> MARKS)\nend",
                   "@noinline function make_mark_cell()\n    name = string(\"mar\", \"ks\")\n    return Cell(() -> name == \"\" ? nothing : MARKS)\nend"],
    :scale => ["function get_scale()\n    return $value\nend" for value in ("2", "2.5", "7")],
    :title => ["function measure_title(title::String)\n    return $value\nend" for value in ("length(title)", "10 * length(title)", "1.5 * length(title)")],
    :square => ["function describe_shape(square::Square)\n    return string(\"$word \", square.side)\nend" for word in ("square", "SQUARE of")],
    :label => ["@noinline function make_label_cell(title::String, count::Int)\n    $text\nend"
               for text in ("return Cell(() -> string(title, \" \", measure_title(title) + count))", "return Cell(() -> string(title, \"+\", count))",
                            "mark = string(count, \"!\")\n    return Cell(() -> string(title, \" \", measure_title(title), \" \", mark))")],
    :outer => ["@noinline function make_outer_cell(cell::Cell)\n    return Cell(() -> string(\"$first\", cell.compute(), \"$last\"))\nend" for (first, last) in (("(", ")"), ("<", ">"))],
    :board => ["@noinline function make_board_cell(board::Board)\n    return Cell(() -> string(\"$word\", describe_any(board.shape)))\nend" for word in ("board ", "BOARD with ")],
    :work => ["@noinline function work_once(count::Int)\n    return count + $value\nend" for value in (1, 100)],
    :shapes => ["", """
        struct Triangle <: Shape
            sides::Vector{Int}
        end

        function describe_shape(triangle::Triangle)
            return string("triangle ", length(triangle.sides), " ", sum_sides(triangle.sides, 1))
        end

        function sum_sides(sides::Vector{Int}, first::Int)::Int
            return first > length(sides) ? 0 : sides[first] + sum_sides(sides, first + 1)
        end

        @noinline function make_shapes()
            return Any[Circle(3), Square(4), Triangle([3, 4, 5])]
        end"""]]
const PART_TEXTS = Dict(CHANGED_PARTS)

"Edits that no process can change to while a task waits in `hold_with_step`, each one with the edit that takes it back, and the start of the reason."
const REFUSED_EDITS = [
    ("function get_step()\n    return 1\nend", "function get_step()\n    return 0\nend", "the function hold_with_step(Gate) waits in the task "),
    ("mutable struct Square <: Shape\n    side::Int\nend", "struct Square <: Shape\n    side::Int\nend", "the struct Square has other fields")]

const TITLES = [("a", 1), ("title", 20), ("", 3)]
const SHAPE_COUNT = 3                                    # the third shape is of the struct `Triangle`

"A version of the program: its number in the store, the text that each part has, and what stock Julia gives for it."
struct ExpectedVersion
    number::Int
    choices::Dict{Symbol,Int}
    picture::String
    marks::String
    boards::Vector{String}
    labels::Vector{String}
    works::Vector{String}
end
has_shape(version, shape) = shape < SHAPE_COUNT || version.choices[:shapes] == 2

"The text of the first part of the small program, which versions change. Julia needs each function before the constants that call it."
function read_changed_text()
    text = first(split(read_project_file(CHANGING_FILE), r"\n# -+ functions that wait"))
    lines = split(text, '\n')
    return join(filter(!startswith("const "), lines), '\n'), join(filter(startswith("const "), lines), '\n')
end

"Run the text of a version in stock Julia."
function make_expected_version(number, choices)
    room = Module()
    Core.eval(room, :(using Base.ScopedValues; join_texts(texts, separator) = join(texts, separator)))
    functions, constants = read_changed_text()
    for text in [functions; [texts[choices[name]] for (name, texts) in CHANGED_PARTS if choices[name] != 1]; constants]
        Base.include_string(room, text)
    end
    ask(code) = string(Core.eval(room, code))
    boards = [shape < SHAPE_COUNT || choices[:shapes] == 2 ? ask(:(make_board_cell(Board(make_shapes()[$shape])).compute())) : "no method" for shape in 1:SHAPE_COUNT]
    return ExpectedVersion(number, choices, ask(:(draw_picture())), ask(:(make_mark_cell().compute())), boards, [ask(:(make_label_cell($title, $count).compute())) for (title, count) in TITLES],
                           [ask(:(fetch(schedule(make_work($title, $count))))) for (title, count) in TITLES])
end

"A closure that the program keeps, with what its code depends on. `given` is the number of its title, or the number of the cell that it calls."
struct KeptClosure
    kind::Symbol
    code::Any
    given::Int
end

"""
What the code of a closure depends on. `measure_title` is small, so a closure that uses it has a copy of it. The code of `() -> MARKS` holds neither the type nor the value of the constant.
"""
get_closure_code(kind, choices) = kind == :label ? (choices[:label] == 2 ? (2, 0) : (choices[:label], choices[:title])) :
                                  kind == :marks ? choices[:mark_cell] :
                                  kind == :work ? choices[:title] : choices[kind]

"""
The program under test and what the test knows about it. `with_code` has the last version that had a code: a closure whose code the version of now does not have stays in it.
"""
mutable struct ChangingProcess
    process::Base.Process
    versions::Vector{ExpectedVersion}
    now::ExpectedVersion
    with_code::Dict{Any,ExpectedVersion}
    cells::Vector{KeptClosure}
    works::Vector{KeptClosure}
    is_started::Vector{Bool}
    shape::Int
    counts::Dict{String,Int}
    show_fault::Any
end

"Send a command, and return the answer."
function ask_process(changing, command)
    write(changing.process, command, '\x04')
    flush(changing.process)
    return chop(with_time_limit(() -> readuntil(changing.process, '\x04'; keep = true), changing.process, 60))
end

function expect_answer(changing, name, command, expected)
    answer = ask_process(changing, command)
    answer == expected && return
    changing.counts["different"] += 1
    changing.show_fault("$name in the version $(changing.now.number)\nfound: $answer\nexpected: $expected")
end

function note_version!(changing, version)
    changing.now = version
    for kind in (:label, :marks, :outer, :board, :work)
        changing.with_code[(kind, get_closure_code(kind, version.choices))] = version
    end
end

"A call stays in the version of its caller when this version has the code of the closure. Else it goes to the version of now, or to the last version that had the code."
find_closure_version(changing, closure, caller) =
    closure.code == get_closure_code(closure.kind, caller.choices) ? caller : changing.with_code[(closure.kind, closure.code)]

function find_closure_value(changing, index, caller)
    cell = changing.cells[index]
    version = find_closure_version(changing, cell, caller)
    cell.kind == :label && return version.labels[cell.given]
    cell.kind == :marks && return version.marks
    cell.kind == :board && return version.boards[changing.shape]
    inner = find_closure_value(changing, cell.given, version)
    return inner == "no method" ? inner : version.choices[:outer] == 1 ? "($inner)" : "<$inner>"
end

"Give the program an edit, and return the number of the new version."
function make_edited_version(changing, text)
    answer = ask_process(changing, "edit\n$text")
    number = tryparse(Int, answer)
    number === nothing && error("the edit gives $answer for\n$text")
    return number
end

"Give the program a random edit, and return its version."
function make_random_version!(changing, random)
    choices = copy(last(changing.versions).choices)
    for name in rand(random, first.(CHANGED_PARTS), rand(random, 1:4))
        name == :shapes && choices[name] == 2 || (choices[name] = rand(random, eachindex(PART_TEXTS[name])))
    end
    choices == last(changing.versions).choices && return last(changing.versions)
    text = join((texts[choices[name]] for (name, texts) in CHANGED_PARTS), "\n\n")
    push!(changing.versions, make_expected_version(make_edited_version(changing, text), choices))
    changing.counts["versions"] += 1
    return last(changing.versions)
end

"Make an edit to which the program can not change now, and take the edit back."
function check_refused_edit!(changing, random)
    text, old_text, reason = rand(random, REFUSED_EDITS)
    answer = ask_process(changing, "change $(make_edited_version(changing, text))")
    startswith(answer, reason) || (changing.counts["different"] += 1; changing.show_fault("the refused change gives $answer and not $reason"))
    make_edited_version(changing, old_text)
    changing.counts["refused"] += 1
end

get_given_words(given) = (isempty(TITLES[given][1]) ? "-" : TITLES[given][1]) * " " * string(TITLES[given][2])

"Let the program keep a new closure, or a task that starts later."
function keep_random_closure!(changing, random)
    kind = rand(random, isempty(changing.cells) ? [:label, :marks, :board, :work] : [:label, :marks, :board, :outer, :outer, :work])
    given = kind in (:label, :work) ? rand(random, eachindex(TITLES)) : kind == :outer ? rand(random, eachindex(changing.cells)) : 0
    ask_process(changing, "keep $kind " * (kind in (:label, :work) ? get_given_words(given) : string(given)))
    closure = KeptClosure(kind, get_closure_code(kind, changing.now.choices), given)
    kind == :work || return push!(changing.cells, closure)
    push!(changing.works, closure)
    push!(changing.is_started, false)
end

"Call some of the kept closures, compare two constants, and start a task."
function check_kept_closures!(changing, random)
    is_old(closure) = closure.code != get_closure_code(closure.kind, changing.now.choices)
    for index in (isempty(changing.cells) ? Int[] : rand(random, eachindex(changing.cells), 4))
        changing.counts[is_old(changing.cells[index]) ? "old" : "new"] += 1
        expect_answer(changing, "the $(changing.cells[index].kind) $index", "call $index", find_closure_value(changing, index, changing.now))
    end
    marks = findall(cell -> cell.kind == :marks, changing.cells)
    if !isempty(marks)
        # Two closures give one object when their versions have the same constant.
        first_place, second_place = rand(random, marks, 2)
        get_choice(place) = find_closure_version(changing, changing.cells[place], changing.now).choices[:marks]
        is_same = get_choice(first_place) == get_choice(second_place)
        expect_answer(changing, "the constants of $first_place and $second_place", "same $first_place $second_place", string(is_same))
    end
    waiting = findall(!, changing.is_started)
    if !isempty(waiting) && rand(random) < 0.3
        index = rand(random, waiting)
        expect_answer(changing, "the task $index", "start $index", find_closure_version(changing, changing.works[index], changing.now).works[changing.works[index].given])
        changing.is_started[index] = true
    end
end

"""
Let a program make `count` random changes: to a version that it makes with a new edit, or back to one that it knows. After each change, its picture is that of stock Julia for the text of the version. A
closure whose code changed gives the value of its own version, and each other one that of the version of now. Return the counts.
"""
function compare_program_changes(random, count; show_fault = println)
    mktempdir() do folder
        path = joinpath(folder, "changes")
        build_from_prepared_store(joinpath(folder, "store"), path; branch = "prepared-tests", program = read_project_file(CHANGING_FILE), start = "answer_changes()")
        process = open(addenv(`$path`, "GIULIA_SEARCH_EACH" => string(rand(random, (100, 10_000, 1_000_000)))), "r+")
        counts = Dict(name => 0 for name in ("versions", "refused", "old", "new", "different"))
        start = make_expected_version(0, Dict(name => 1 for (name, _) in CHANGED_PARTS))
        changing = ChangingProcess(process, [start], start, Dict(), [], [], [], 1, counts, show_fault)
        first_version = make_expected_version(parse(Int, ask_process(changing, "first")), start.choices)
        changing.versions[1] = first_version
        note_version!(changing, first_version)
        for step in 1:count
            version = rand(random) < 0.2 && length(changing.versions) < 60 ? make_random_version!(changing, random) : rand(random, changing.versions)
            rand(random) < 0.05 && check_refused_edit!(changing, random)
            expect_answer(changing, "the change $step to $(version.number)", "change $(version.number)", "")
            note_version!(changing, version)
            rand(random) < 0.2 && expect_answer(changing, "the codes after the change $step", "check", "")
            expect_answer(changing, "the picture after the change $step", "draw", version.picture)
            if rand(random) < 0.3
                changing.shape = rand(random, filter(shape -> has_shape(version, shape), 1:SHAPE_COUNT))
                ask_process(changing, "show $(changing.shape)")
            end
            length(changing.cells) < 100 && rand(random) < 0.6 && keep_random_closure!(changing, random)
            check_kept_closures!(changing, random)
            counts["different"] > 3 && break
        end
        close(process.in)
        wait(process)
        process.exitcode == 0 || (counts["different"] += 1; show_fault("the program ended with the exit code $(process.exitcode)"))
        return (; changes = count, versions = counts["versions"], refused = counts["refused"], old_closures = counts["old"], new_closures = counts["new"], different = counts["different"])
    end
end
