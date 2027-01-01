# The proof of `giulia test <branch> --again`: after each random edit of a program in the server in the language, a new run of each test gives
# the outcome that the store keeps, and it finds each kept outcome that the comparison changed in the store.

load_helpers("ConditionComparison", "NewServerUse", "StoreUse")

const CHANGE_PATTERN = r"\"test\": \"([^\"]+)\", \"before\": \"(\w+)\", \"now\": \"(\w+)\""

"The changes that an answer of `test --again` names: the outcome before and the one of now, for each test."
read_changes(answer) = Dict(found[1] => (found[2], found[3]) for found in eachmatch(CHANGE_PATTERN, answer))

"Call a function with the database of a store of the server in the language, which can run."
function with_database(action, folder)
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    try
        return action(database)
    finally
        Giulia.close_database!(database)
    end
end

"The rows of the kept results of a store: the run, the codes as digits, and the outcome."
read_result_rows(folder) = with_database(database -> [Tuple(row) for row in run_query!(database, "SELECT run, HEX(codes), outcome FROM results")], folder)

"Give some rows of the kept results an outcome."
function write_result_rows(folder, rows)
    with_database(folder) do database
        run_query!(database, "BEGIN IMMEDIATE")
        for (run, codes, outcome) in rows
            run_query!(database, "UPDATE results SET outcome = ? WHERE run = ? AND HEX(codes) = ?", outcome, run, codes)
        end
        run_query!(database, "COMMIT")
    end
end

# The program of a third branch, whose functions are values: `measure` with a method for each type of a figure or for some of them, and the prints of the language
# beside own methods. The code of `apply_value(measure, Disk(1))` is the same with and without `measure(Disk)`, so only the selections that a run keeps can say that an edit
# changes the outcome of a test.
const FIGURE_TYPES = ("Figure", "Disk", "Ring", "Tile")
const VALUE_FUNCTIONS = ("measure", "show", "print", "showerror")
make_value_method(name, type, body) =
    name == "measure" ? "function measure(figure::$type)\n return $body\nend\n" : "function Base.$name(io::IO, figure::$type)\n print(io, $body)\nend\n"
make_value_test(name, type) = "function test_$(name)_$type()\n return $(name == "measure" ? "apply_value(measure, $type(1)) == 1" : "write_value($name, $type(1)) == \"1\"")\nend\n"
const VALUE_TESTS = vec(["test_$(name)_$type()" for name in VALUE_FUNCTIONS, type in FIGURE_TYPES[2:end]])
const VALUE_PROGRAM = """
    abstract type Figure end
    struct Disk <: Figure
        size::Int
    end
    struct Ring <: Figure
        size::Int
    end
    struct Tile <: Figure
        size::Int
    end
    function apply_value(action, value)
        return action(value)
    end
    function write_value(action, value)
        io = IOBuffer()
        action(io, value)
        return String(Base.take!(io))
    end
    """ * join(make_value_method(name, type, 1) for name in VALUE_FUNCTIONS for type in ("Figure", "Disk")) *
        join(make_value_test(name, type) for name in VALUE_FUNCTIONS for type in FIGURE_TYPES[2:end])

# Functions of the third branch that get a tuple whose type only the run finds: the name, the written type of the value, the value, and the types of the methods that an edit
# adds or deletes. Each type takes each tuple that the written type allows, or none. A call goes to a function by its name, and to the function as a value.
const TUPLE_VALUES = [
    ("numbers", "Tuple{Vararg{Int}}", "(1, 2)", ["Tuple{Vararg{Int}}", "Tuple{Vararg{Real}}", "Tuple", "Union{Int,Tuple{Vararg{Int}}}", "Union{Nothing,Tuple}", "NamedTuple", "Int"]),
    ("words", "Tuple{Int,Vararg{String}}", "(1, \"a\")", ["Tuple{Int,Vararg{String}}", "Tuple{Int,Vararg}", "Tuple", "Union{Nothing,Tuple{Int,Vararg{String}}}", "NamedTuple"]),
    ("pair", "Union{Nothing,Tuple{Int,Int}}", "(1, 2)", ["Union{Nothing,Tuple{Int,Int}}", "Union{Nothing,Tuple{Int,Any}}", "Union{Nothing,Tuple}", "NamedTuple", "Int"]),
    ("named", "Union{Nothing,@NamedTuple{a::Int}}", "(a = 1,)", ["Union{Nothing,@NamedTuple{a::Int}}", "Union{Nothing,NamedTuple}", "Union{Nothing,Int,NamedTuple}", "Int"])]
make_tuple_method(name, type, body) = "function count_$name(parts::$type)\n return $body\nend\n"
const TUPLE_TESTS = [test for (name, _, _, _) in TUPLE_VALUES for test in ("test_$name()", "test_value_$name()")]
const TUPLE_PROGRAM = join("""
    function get_$name(value)::$written
        return value
    end
    $(make_tuple_method(name, "Any", 1))function test_$name()
        return count_$name(get_$name($value)) == 1
    end
    function test_value_$name()
        return apply_value(count_$name, get_$name($value)) == 1
    end
    """ for (name, written, value, _) in TUPLE_VALUES)

function make_tuple_edit(random)
    name, _, _, types = rand(random, TUPLE_VALUES)
    type = rand(random, types)
    rand(random) < 0.3 && return "", ["delete", "values", "count_$name($type)"]
    return make_tuple_method(name, rand(random) < 0.2 ? "Any" : type, rand(random, ("1", "1", "2", "error(\"no\")"))), ["set", "values"]
end

# Functions of the third branch that get a value of a type that the test makes: no text of the program names it before an edit adds a method for it. The name, the value, and the types
# of the methods that an edit adds or deletes.
const MADE_VALUES = [
    ("box", "wrap(get_open(2.5))", ["Box{Float64}", "Box{Int}", "Box{<:Real}", "Box{<:Union{Int,Float64}}", "Box", "Figure"]),
    ("list", "[wrap(get_open(2.5))]", ["Vector{Box{Float64}}", "Vector{Box{Int}}", "Vector{<:Box}", "Vector{<:Figure}", "AbstractVector{Box{Float64}}", "Vector"]),
    ("parts", "wrap((get_open(2.5), 1))", ["Box{Tuple{Float64,Int}}", "Box{Tuple{Int,Int}}", "Box{<:Tuple}", "Box{<:Tuple{Real,Int}}", "Box"]),
    ("names", "wrap((a = get_open(2.5),))", ["Box{@NamedTuple{a::Float64}}", "Box{@NamedTuple{b::Float64}}", "Box{<:NamedTuple}", "Box"]),
    ("nest", "wrap(wrap(get_open(\"a\")))", ["Box{Box{String}}", "Box{Box{Int}}", "Box{<:Box}", "Box{<:Figure}", "Box"]),
    ("places", "make_places(get_open(\"a\"))", ["Vector{Union{Nothing,Box{String}}}", "Vector{Box{String}}", "Vector", "AbstractVector"]),
    ("held", "hold(get_open([2.5]), get_open([2.5]))", ["Held{Float64}", "Held{Int}", "Held{<:Real}", "Held"])]
const MADE_TESTS = ["test_made_$name()" for (name, _, _) in MADE_VALUES]
make_box(start) = "struct Box{T}$start\n    value::T\nend\n"
make_holder(type) = "function Held{T}(value$type) where {T}\n    return Held{T}($(type == "" ? 1 : 2), T[])\nend\n"
const MADE_PROGRAM = make_box("") * """
    struct Held{T}
        size::Int
        items::Vector{T}
    end
    """ * make_holder("") * """
    function get_open(value)::Any
        return value
    end
    function wrap(value::T) where {T}
        return Box{T}(value)
    end
    function make_places(value::T) where {T}
        return Union{Nothing,Box{T}}[nothing]
    end
    function hold(items::Vector{T}, value) where {T}
        return Held{T}(value)
    end
    function get_size(value)
        return 1
    end
    function get_size(value::Held)
        return value.size
    end
    """ * join("""
    $(make_tuple_method(name, "Any", 1))function test_made_$name()
        value::Any = $value
        return count_$name(value) == get_size(value)
    end
    """ for (name, value, _) in MADE_VALUES)

"An edit of a method that takes a made type, of the struct of these types, or of a constructor that gets the types in its braces from the run."
function make_made_edit(random)
    chance = rand(random)
    chance < 0.1 && return make_box(rand(random, ("", " <: Figure"))), ["set", "values"]
    if chance < 0.25
        type = rand(random, ("::Vector{T}", "::Vector{Int}", "::Vector"))
        rand(random) < 0.4 && return "", ["delete", "values", "Held{T}($(type[3:end])) where {T}"]
        return make_holder(type), ["set", "values"]
    end
    name, _, types = rand(random, MADE_VALUES)
    type = rand(random, types)
    rand(random) < 0.3 && return "", ["delete", "values", "count_$name($type)"]
    return make_tuple_method(name, rand(random) < 0.2 ? "Any" : type, rand(random, ("1", "1", "2", "error(\"no\")"))), ["set", "values"]
end

"An edit of the third branch: a new or another method for a type of a figure, which gives a number, throws or has an error, or a deleted method."
function make_value_edit(random)
    name, type = rand(random, VALUE_FUNCTIONS), rand(random, FIGURE_TYPES)
    rand(random) < 0.3 && return "", ["delete", "values", "$name($(name == "measure" ? "" : "IO, ")$type)"]
    body = rand(random, ("1", "1", "2", "figure.size", "error(\"no\")", "figure.width"))
    return make_value_method(name, type, body), ["set", "values"]
end

"""
Make random edits of a program with conditions, declarations and calls of C in two branches of the server in the language, and of a program whose functions are values
in a third one. After each edit, at a random safety level, four things must hold:

1. `test --again` runs each test that can run, names no change, and gives each test the outcome of `test`, with the same reason. `test --again-outside` runs as many tests as
   the answer of `test` counts in `can_be_old_count`.
2. After some kept outcomes in the store became wrong, `test --again` names exactly the tests for which `test` gave a wrong outcome, with this one
   and the right one. With the names of some tests, it runs these tests and no other one.
3. After it, `test` gives the right outcome of each test that ran again.
4. With no wrong row left, `test` gives each test the outcome that it had.

One edit in ten also deletes the old code of the store, so the tests that run again need a compile. An edit that makes tests without an end goes back.
Return what happened.
"""
function compare_again(random, edit_count)
    counts = Dict(name => 0 for name in (:different, :edits, :value_edits, :taken_back, :outcomes, :kept, :wrong, :found, :collected))
    folder = mktempdir()
    process = start_new_server(folder; seed = 1)
    send(arguments...; input = "") = send_command(folder, arguments...; input)
    function check(is_equal, message)
        is_equal && return
        counts[:different] += 1
        println("after edit $(counts[:edits]): $message")
    end
    try
        first(send("set", "main"; input = make_tested_program(random; condition_chance = 0.3) * "\n" * OUTSIDE_PROGRAM)) == 0 || error("the first program was refused")
        send("branch", "other", "main")
        send("branch", "values", "main")
        first(send("set", "values", "--whole"; input = "# group main.gl\n" * VALUE_PROGRAM * TUPLE_PROGRAM * MADE_PROGRAM)) == 0 || error("the program with the values was refused")
        while counts[:edits] < edit_count && counts[:different] == 0
            if rand(random) < 0.4
                input, arguments = rand(random, (make_value_edit, make_tuple_edit, make_made_edit))(random)
                send(arguments...; input)
                counts[:edits] += 1
                counts[:value_edits] += 1
                check_new_run!(counts, random, folder, send, "values", [VALUE_TESTS; TUPLE_TESTS; MADE_TESTS], check)
                continue
            end
            branch = rand(random, ("main", "other"))
            input, arguments = make_condition_edit(random, branch, read_shown_program(last(send("show", branch))))
            arguments === nothing && continue
            before = last(send("show", branch))
            if has_endless_tests(last(send(arguments..., "--all"; input)))
                send("set", branch, "--whole"; input = before)
                counts[:taken_back] += 1
            end
            counts[:edits] += 1
            if rand(random) < 0.1
                send("collect")
                counts[:collected] += 1
            end
            program = read_shown_program(last(send("show", branch)))
            tests = sort!([slot for slot in keys(program.definitions) if Giulia.is_test(program, slot)])
            check_new_run!(counts, random, folder, send, branch, tests, check)
        end
        missed = list_missing_readers(folder)
        check(isempty(missed), "$(length(missed)) reads of states have no row in `readers`")
    finally
        kill(process, Base.SIGKILL)
        wait(process)
        rm(folder; recursive = true, force = true)
    end
    return counts
end

"Check the four things for the program that a branch has now, whose tests are `tests`."
function check_new_run!(counts, random, folder, send, branch, tests, check)
    text = last(send("show", branch))
    level = ("--safety", string(rand(random, SAFETY_LEVELS)))
    ask_test(words...) = last(send("test", branch, words..., "--all", level...))
    outcomes = read_outcomes(ask_test(), tests)
    kept_answer = ask_test()
    not_kept = read_list(kept_answer, "ran")
    old_count = match(r"\"can_be_old_count\": (\d+)", kept_answer)
    old_answer = ask_test("--again-outside")
    check(length(read_list(old_answer, "ran")) == (old_count === nothing ? 0 : parse(Int, old_count[1])), "at $level, `--again-outside` ran other tests than those of $kept_answer:\n$old_answer\n$text")
    counts[:outcomes] += length(outcomes)
    counts[:kept] += length(outcomes) - length(not_kept)
    # 1. A new run of each test.
    answer = ask_test("--again")
    check(read_outcomes(answer, tests) == outcomes, "at $level, the outcomes $outcomes differ from those of a new run:\n$answer\n$text")
    get_problems(answer) = replace(answer[findfirst("\"problems\": ", answer)[1]:findfirst("\"blocked\": ", answer)[1]-1], "\"can_be_old\": true, " => "")
    check(get_problems(answer) == get_problems(kept_answer), "at $level, a kept result has another reason than the new one:\n$answer\n$kept_answer\n$text")
    check(isempty(read_changes(answer)) && contains(answer, "\"changed\": []"), "at $level, a new run names a change:\n$answer\n$text")
    check(read_list(answer, "ran") == Set(keys(outcomes)), "at $level, a new run ran other tests than $(keys(outcomes)):\n$answer\n$text")
    # 2. Some kept outcomes are wrong: 0 is `passed`, and 1 is `failed`.
    rows = [row for row in read_result_rows(folder) if rand(random) < 0.5]
    write_result_rows(folder, [(run, codes, Int(outcome == 0)) for (run, codes, outcome) in rows])
    wrong = Dict(test => outcome for (test, outcome) in read_outcomes(ask_test(), tests) if outcome != outcomes[test])
    named = rand(random, Bool) || isempty(tests) ? tests : [test for test in tests if rand(random) < 0.5]
    is_named = named != tests && !isempty(named)
    named = is_named ? named : tests
    answer = ask_test("--again", (is_named ? named : ())...)
    # A change has the word `stopped` for a stopped test, and not the reason.
    get_word(outcome) = outcome in ("passed", "failed", "crashed") ? outcome : "stopped"
    expected = Dict(test => (get_word(outcome), get_word(outcomes[test])) for (test, outcome) in wrong if test in named)
    check(read_changes(answer) == expected, "at $level, a new run of $named names other changes than $expected:\n$answer\n$text")
    check(read_list(answer, "ran") == intersect(Set(named), keys(outcomes)), "at $level, a new run of $named ran other tests:\n$answer\n$text")
    counts[:wrong] += length(wrong)
    counts[:found] += length(expected)
    # 3. The new outcomes took the place of the wrong ones, and only the tests that did not run again are still wrong.
    after = read_outcomes(ask_test(), tests)
    still_wrong = Dict(test => outcome for (test, outcome) in after if outcome != outcomes[test])
    check(still_wrong == filter(((test, _),) -> !(test in named), wrong), "at $level, after a new run of $named, the wrong outcomes are $still_wrong, and before it $wrong:\n$text")
    # 4. The other rows get their outcome back, also those of other programs.
    write_result_rows(folder, rows)
    check(read_outcomes(ask_test(), tests) == outcomes, "at $level, the outcomes with the old rows are not $outcomes:\n$text")
end
