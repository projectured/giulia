# The proof of the conditions and of the declarations `!outside_effect`, `same_result`, `!writes`, `writes`, `ends`, `!throws`,
# `throws` and `!makes`: random programs with conditions and declarations get random edits in the server in the language, and each test
# gives the outcome that the plans of the conditions and of the facts say, at the three safety levels.

load_helpers("NewServerUse", "NamedProgram", "RandomEdit", "SystemComparison")

const SAFETY_LEVELS = (2, 1, 0)
const OUTCOME_PATTERN = r"\"test\": \"([^\"]+)\", \"outcome\": \"(\w+)\"(?:, \"exception\": \"[^\"]*\")?(?:, \"reason\": \"((?:[^\"\\]|\\.)*)\")?"

# The part of each program that no edit changes. `read_parent` calls a C function without the pure declaration, so the compiler finds its effect.
# The call in `read_first` selects its method when the program runs, so the compiler can not say what it reaches: `read_first(1)` reaches the C
# function, `read_first(3)` prints, which only the declaration of a method forbids, and a call with another number does none of the two. The call in `change_first` selects its method too: `change_first(1, tally)` changes the
# field `total` of the tally, the number 2 changes the field `calls`, the number 3 changes the memory of the run, and each other number only
# reads. An edit gives `use_tally` a declaration of what it changes. `step_down` and `step_other` are a cycle of calls: a call with a step above
# 0 ends, and a call with another step and a number above 0 does not end. An edit gives `step_down` a measure or a depth, which is right for some calls
# and wrong for others, or none of the two. `step_loop` has a loop that always ends, and an edit gives the loop such a measure. The exception that leaves
# `throw_by` depends on its argument: there are three, and other numbers throw nothing. An edit gives `use_throws` a declaration of its exceptions, or a condition
# that the numbers 4 and 5 break. `catch_throws` takes each exception and no broken declaration, and it makes the call two times, so the second call also
# shows what the first exception left in the run. The call in `use_shape` selects its method when the program runs: `compute_area` makes a value for a
# `Grid` and none for a `Disk`. An edit gives `use_shape` the declaration that it makes no value.
const OUTSIDE_PROGRAM = """
    const LIBC = "libc.so.6"
    const Quiet = restrictions(!outside_effect, !writes)
    const Careful = restrictions(!throws, Quiet)
    abstract type Source end
    struct Fixed <: Source
        number::Int
    end
    struct Parent <: Source
        scale::Int
    end
    struct Shown <: Source
        number::Int
    end
    function read_source(source::Fixed)
        return source.number
    end
    function read_source(source::Parent)
        return read_parent() + source.scale
    end
    function read_source(source::Shown)
        println("read ", source.number)
        return source.number
    end
    function read_parent()
        return Int(ccall((:getppid, LIBC), Int32, ())) * 0
    end
    function read_first(kind::Int)
        sources = Source[]
        if kind == 1
            push!(sources, Parent(0))
        elseif kind == 3
            push!(sources, Shown(0))
        else
            push!(sources, Fixed(0))
        end
        return read_source(sources[1])
    end
    mutable struct Tally
        total::Int
        calls::Int
    end
    function change_tally!(source::Fixed, tally::Tally)
        if source.number == 1
            tally.total = tally.total + 1
        elseif source.number == 2
            tally.calls = tally.calls + 1
        elseif source.number == 3
            if objectid(tally) == objectid(source)
                return 0
            end
        end
        return tally.total + tally.calls
    end
    function change_tally!(source::Parent, tally::Tally)
        return tally.total
    end
    function change_tally!(source::Shown, tally::Tally)
        return tally.calls
    end
    function change_first(kind::Int, tally::Tally)
        sources = Source[]
        push!(sources, Fixed(kind))
        return change_tally!(sources[1], tally)
    end
    function use_tally(kind::Int, tally::Tally)
        return change_first(kind, tally)
    end
    function step_down(number::Int, step::Int)::Int
        declares(ends(measure = number))
        if number <= 0
            return 0
        end
        return step_other(number - step, step) + 1
    end
    function step_other(number::Int, step::Int)::Int
        if number <= 0
            return 0
        end
        return step_down(number - step, step) + 1
    end
    function step_loop(number::Int, step::Int)
        count = 0
        while number > 0 && count < 20
            declares(ends(measure = 20 - count))
            number = number - step
            count = count + 1
        end
        return count
    end
    struct Refused <: Exception
        kind::Int
    end
    function throw_by(kind::Int)
        numbers = [5]
        if kind == 1
            return numbers[kind + 1]
        elseif kind == 2
            throw(Refused(kind))
        elseif kind == 3
            return div(1, kind - 3)
        elseif kind >= 7
            return Int(parse(Int8, string(kind * 18)))
        end
        return kind
    end
    function use_throws(kind::Int)
        return throw_by(kind)
    end
    function catch_throws(kind::Int)
        sum = 0
        for number in 1:2
            try
                sum = sum + use_throws(kind)
            catch
                sum = sum + 1
            end
        end
        return sum
    end
    abstract type Shape end
    mutable struct Disk <: Shape
        size::Int
    end
    mutable struct Grid <: Shape
        size::Int
    end
    function compute_area(shape::Disk)::Int
        return shape.size
    end
    function compute_area(shape::Grid)::Int
        sizes = [shape.size]
        return sizes[1]
    end
    function use_shape(shape::Shape)::Int
        return compute_area(shape)
    end
    """
const OUTSIDE_NAMES = ("LIBC", "Quiet", "Careful", "Source", "Fixed", "Parent", "Shown", "read_source", "read_parent", "read_first", "Tally", "change_tally!", "change_first",
                       "use_tally", "step_down", "step_other", "step_loop", "Refused", "throw_by", "use_throws", "catch_throws",
                       "Shape", "Disk", "Grid", "compute_area", "use_shape")
# What `use_tally` can declare about its changes. The compiler can not say what the method changes, so each declaration counts.
const TALLY_DECLARATIONS = ("", "    declares(!writes)\n", "    declares(!writes)\n", "    declares(writes(tally))\n",
                            "    declares(writes(Tally.total))\n", "    declares(writes(Tally.calls))\n")
# What `read_first` can declare about its effect and its result. The compiler can not say which method it calls, so each declaration counts.
const READ_DECLARATIONS = ("", "    declares(!outside_effect)\n", "    declares(!outside_effect)\n", "    declares(same_result)\n",
                           "    declares(same_result)\n", "    declares(outside_effect)\n")
# What `step_down` can declare about its end. Without a measure, the compiler can not say that the method ends, so a condition can not call it.
# The measure `number` gets smaller when the step is above 0, and it is below 0 when the step goes over the 0. The measure `number * step` is
# the same for each call when the step is 0. The measure `100 - number` gets larger when the step is above 0. The depth 2 is enough for each number up to 4
# when the step is 1, the depth 1 only for a number that `step_other` brings to 0, and no depth for a step that is not above 0.
const MEASURE_DECLARATIONS = ("", "", "    declares(ends(measure = number))\n", "    declares(ends(measure = number))\n",
                              "    declares(ends(measure = number + 2))\n", "    declares(ends(measure = number * step))\n",
                              "    declares(ends(measure = 100 - number))\n", "    declares(ends(depth = 1))\n", "    declares(ends(depth = 2))\n",
                              "    declares(ends(depth = 100))\n")
# What the loop of `step_loop` can declare. The measure `20 - count` is right for each call, and the others are as those of `step_down`.
const LOOP_DECLARATIONS = ("", "", "        declares(ends(measure = 20 - count))\n", "        declares(ends(measure = number))\n",
                           "        declares(ends(measure = number * step))\n", "        declares(ends(measure = 100 - number))\n",
                           "        declares(ends(measure = number - 2))\n")
# What `use_throws` can declare about its exceptions, with the conditions before it. A small method with a measure is one whose call the exception leaves.
const THROWS_DECLARATIONS = ("", "    declares(!throws)\n", "    declares(throws(BoundsError))\n", "    declares(throws(Refused, DivideError))\n",
                             "    declares(throws(OverflowError))\n",
                             "    declares(throws(Exception))\n", "    requires(kind != 4)\n    declares(!throws)\n",
                             "    provides(result -> result != 5)\n    declares(throws(DivideError))\n",
                             "    declares(ends(measure = kind))\n", "    declares(ends(measure = kind))\n    declares(throws(Refused))\n")
const THROWS_KINDS = (1, 2, 3, 4, 5, 6, 7, 8)
# What `use_shape` can declare about the values that it makes. The area of a `Grid` makes an array with one number, which has 56 bytes. A `provides` that the
# size 1 breaks ends the run before the check of the declaration, and the check of `!writes` takes no memory of the program.
const MAKES_DECLARATIONS = ("", "    declares(!makes)\n", "    declares(makes(bytes = 55))\n", "    declares(makes(bytes = 56))\n",
                            "    declares(makes(bytes = 28 * shape.size))\n", "    declares(!writes)\n    declares(!makes)\n",
                            "    provides(area -> area > 1)\n    declares(!makes)\n")
# What a method or a test can keep, and the restrictions of the set `Quiet`.
const RESTRICTION_WORDS = ("!outside_effect", "same_result", "!writes", "!throws", "ends", "exact_types", "!makes", "keeps_nothing", "fresh_result")
# The sets of the language, each with its words.
const LANGUAGE_SETS = Dict("condition" => ["!writes", "!outside_effect", "ends"], "test" => ["!outside_effect"])
const QUIET_RESTRICTIONS = ("!outside_effect, !writes", "!writes", "same_result", "!outside_effect, ends", "condition", "test, same_result")
# The arguments of a call of `step_down` or of `step_loop` that an edit adds.
const STEP_NUMBERS = (3, 3, 4, 5, 0, -1)
const STEP_SIZES = (1, 1, 1, 2, 0, -1)

"A test of each method that an edit gives another declaration, so each declaration is right for some tests and wrong for others from the first edit."
make_outside_tests(random) = """
    function test_read()
        return read_first($(rand(random, (1, 1, 2, 3, 3)))) >= 0
    end
    function test_tally()
        return use_tally($(rand(random, (1, 2, 3, 4))), Tally(0, 0)) >= 0
    end
    function test_step_down()
        return step_down($(rand(random, STEP_NUMBERS)), $(rand(random, STEP_SIZES))) >= 0
    end
    function test_step_loop()
        return step_loop($(rand(random, STEP_NUMBERS)), $(rand(random, STEP_SIZES))) >= 0
    end
    function test_throws()
        return catch_throws($(rand(random, THROWS_KINDS))) >= 0
    end
    function test_disk()
        return use_shape(Disk($(rand(random, 1:2)))) >= 0
    end
    function test_grid()
        return use_shape(Grid($(rand(random, 1:2)))) >= 0
    end
    """

"Whether a definition is one of the part that no edit changes."
is_fixed(definition) = definition.name in OUTSIDE_NAMES

"Whether an outcome is the reason of a run that a condition or a declaration ended, a call that selects no method, or a value without a field of the name."
is_stopped(outcome) = is_broken_condition(outcome) || is_broken_declaration(outcome) || is_missing_method(outcome) || is_missing_field(outcome)

"""
Make random edits of a program with conditions, declarations and sets of restrictions in two branches of the server in the language. After each edit, six
things must hold:

1. At each level, each test has the outcome that a server with an empty store gives at this level.
2. At level 2, each test has the outcome of stock Julia, and a run that a condition or a declaration ends ends there with the same reason.
3. A test that no condition, no declaration and no missing method ends at level 2 has the same outcome at the levels 1 and 0.
4. The text that `show` gives, sent back with `set --whole`, makes no new program.
5. One edit in ten is a pair: one branch changes the body of a method with a side statement, another one changes a side statement of the
   method, and the merge of the two has no conflict and has both changes.
6. A method that keeps its set never breaks it in a run: with a `declares` for each word of its `keeps` and of the set of its function, which the run checks,
   each test has the same outcome at level 2. A test that keeps `ends` ends.

Return what happened.
"""
function compare_conditions(random, edit_count)
    counts = Dict(name => 0 for name in (:different, :edits, :refused, :outcomes, :passed, :failed, :stopped, :declared, :test_declared, :result_declared, :print_declared,
                                        :writes_declared, :measure_declared, :depth_declared, :loop_declared, :throws_declared, :makes_declared, :no_end, :pairs, :levels_differ, :kept, :broken, :function_sets))
    folder, twin_folder = mktempdir(), mktempdir()
    process = start_new_server(folder; seed = 1)
    send(arguments...; input = "") = send_command(folder, arguments...; input)
    function check(is_equal, message)
        is_equal && return true
        counts[:different] += 1
        println("after edit $(counts[:edits]): $message")
        return false
    end
    try
        first(send("set", "main"; input = make_tested_program(random; condition_chance = 0.5) * "\n" * OUTSIDE_PROGRAM * make_outside_tests(random))) == 0 || error("the first program was refused")
        # The random part of the first program has no declaration and reaches no C function, so some edits of the declarations come first: one of each
        # method of the other part that an edit changes, and then random ones.
        for choice in [0.1; 0.2; 0.3; 0.4; 0.5; 0.6; rand(random, 8)]
            input, arguments = make_declaration_edit(random, "main", read_shown_program(last(send("show", "main"))), choice)
            arguments === nothing || send(arguments...; input)
        end
        # Some methods and tests keep a set from the first check on.
        for _ in 1:6
            input, arguments = make_restriction_edit(random, send, "main", read_shown_program(last(send("show", "main"))))
            arguments === nothing || send(arguments...; input)
        end
        for _ in 1:3
            input, arguments = make_function_set_edit(random, send, "main", read_shown_program(last(send("show", "main"))))
            arguments === nothing || send(arguments...; input)
        end
        send("branch", "other", "main")
        while counts[:edits] < edit_count && counts[:different] == 0
            branch = rand(random, ("main", "other"))
            program = read_shown_program(last(send("show", branch)))
            chance = rand(random)
            if chance < 0.1
                counts[:pairs] += check_pair!(random, send, branch, program, check) ? 1 : 0
            else
                input, arguments = chance < 0.2 ? make_function_set_edit(random, send, branch, program) : chance < 0.35 ? make_restriction_edit(random, send, branch, program) :
                                   make_condition_edit(random, branch, program)
                arguments === nothing && continue
                code, _ = send(arguments...; input)
                counts[:refused] += code != 0
            end
            counts[:edits] += 1
            check_branch!(counts, send, twin_folder, branch, check)
        end
    finally
        kill(process, Base.SIGKILL)
        wait(process)
        rm(folder; recursive = true, force = true)
        rm(twin_folder; recursive = true, force = true)
    end
    return counts
end

"The program of a text that `show` gives."
read_shown_program(text) = make_program(format_text(remove_group_lines(Giulia.remove_head(text))))

"""
The outcome of each test in an answer of `test`, as a text: `passed`, `failed`, `no end`, `crashed`, or the reason of a stop. A blocked test
has no outcome.
"""
function read_outcomes(answer, tests)
    problems = Dict(found[1] => found[3] === nothing ? found[2] : unescape_string(found[3]) for found in eachmatch(OUTCOME_PATTERN, answer))
    blocked = Set(found[1] for found in eachmatch(r"\"test\": \"([^\"]+)\", \"error_in\"", answer))
    outcome(test) = (text = get(problems, test, "passed"); text in ("stack_full", "time_over") ? "no end" : text)
    return Dict(test => outcome(test) for test in tests if !(test in blocked))
end

"The outcomes of the tests of a branch at each level, after the checks of the six things."
function check_branch!(counts, send, twin_folder, branch, check)
    text = last(send("show", branch))
    program = read_shown_program(text)
    tests = sort!([slot for slot in keys(program.definitions) if Giulia.is_test(program, slot)])
    outcomes = Dict(level => read_outcomes(last(send("test", branch, "--all", "--safety", string(level))), tests) for level in SAFETY_LEVELS)
    # 1. A server with an empty store at each level. A text with the number of a thing needs the store that has the thing.
    if !occursin(r"[₀-₉]", text)
        for level in SAFETY_LEVELS
            new_outcomes = compute_empty_store_outcomes(twin_folder, text, level, tests)
            check(new_outcomes == outcomes[level], "at level $level, the kept outcomes $(outcomes[level]) differ from those of an empty store $new_outcomes, for\n$text")
        end
    end
    # 2. Stock Julia at level 2.
    julia_outcomes = run_condition_tests_in_julia(program, keys(outcomes[2]))
    compared(outcomes) = Dict(test => make_compared_form(outcome) for (test, outcome) in outcomes)
    check(compared(julia_outcomes) == compared(outcomes[2]), "at level 2, the outcomes $(outcomes[2]) differ from those of stock Julia $julia_outcomes, for\n$text")
    # 3. The levels 1 and 0, for each test that no condition and no declaration ends at level 2.
    for level in (1, 0), (test, outcome) in outcomes[2]
        # A call in a condition can select no method, and a value in it can have no field of a name. Then the condition ends the test.
        is_stopped(outcome) && continue
        check(outcomes[level][test] == outcome, "at level $level, $test gives $(outcomes[level][test]), and at level 2 $outcome, for\n$text")
    end
    counts[:levels_differ] += count(((test, outcome),) -> outcomes[0][test] != outcome, outcomes[2])
    # 4. The text of `show` makes no new program.
    number = match(r"^# program (\d+)", text)[1]
    send("set", branch, "--whole"; input = text)
    again = match(r"^# program (\d+)", last(send("show", branch)))[1]
    check(again == number, "the text of `show` made the program $again from $number:\n$text")
    # 6. A run with a check for each word of each set, in a server with an empty store.
    kept, broken = count_sets(program)
    counts[:kept] += kept
    counts[:broken] += broken
    counts[:function_sets] += count(startswith("keeps "), keys(program.definitions))
    if kept > 0 && !occursin(r"[₀-₉]", text)
        checked_outcomes = compute_empty_store_outcomes(twin_folder, declare_restrictions(text), 2, tests)
        for (test, outcome) in outcomes[2]
            check(get(checked_outcomes, test, "blocked") == outcome, "with a check of each word of the sets, $test gives $(get(checked_outcomes, test, "blocked")), and " *
                  "without it $outcome, for\n$(declare_restrictions(text))")
            check(outcome != "no end" || !("ends" in list_kept_words(program, program.definitions[test])), "$test keeps `ends` and does not end, for\n$text")
        end
    end
    counts[:outcomes] += length(outcomes[2])
    # The run of a test ends at the declaration of a method, or at the one that the test has without a statement. A print has a count of its own, and so have
    # a declaration of what a method changes, a measure of a method, a depth of a method, a measure of a loop, a declaration of the exceptions and one of the made values.
    count_declaration(outcome) = endswith(outcome, "called the function `println`") ? :print_declared : startswith(outcome, "the test `") ? :test_declared : is_broken_result(outcome) ? :result_declared : is_broken_writes(outcome) ? :writes_declared :
                                 is_broken_measure(outcome) ? :measure_declared : is_broken_depth(outcome) ? :depth_declared : is_broken_loop(outcome) ? :loop_declared :
                                 is_broken_throws(outcome) ? :throws_declared : is_broken_makes(outcome) ? :makes_declared : :declared
    count_outcome(outcome) = is_broken_condition(outcome) || is_missing_method(outcome) || is_missing_field(outcome) ? :stopped :
                             is_broken_declaration(outcome) ? count_declaration(outcome) : outcome == "no end" ? :no_end : Symbol(outcome)
    foreach(outcome -> counts[count_outcome(outcome)] += 1, values(outcomes[2]))
end

"The words of a `keeps` or of a set in a text, with those of the sets of a program that it names. The line of a function has the name of the function first."
function list_restrictions(program, text)
    found = match(r"(?:\bconst \w+ = restrictions|^ +keeps|^keeps)\((.*)\)"m, text)
    found === nothing && return String[]
    names = split(found[1], ", ")[(startswith(found.match, "keeps") ? 2 : 1):end]
    list_words(name) = name in RESTRICTION_WORDS ? [String(name)] : get(() -> list_restrictions(program, program.definitions[name].text), LANGUAGE_SETS, name)
    return unique(reduce(vcat, list_words.(names)))
end

"The words of the set of a function, or none."
list_function_words(program, name) = (slot = "keeps $name"; haskey(program.definitions, slot) ? list_restrictions(program, program.definitions[slot].text) : String[])

"The words that a method keeps: those of its own `keeps` and those of its function."
list_kept_words(program, definition) = union(list_restrictions(program, definition.text), list_function_words(program, definition.name))

"How many methods and tests of a program keep their set, and how many break it."
function count_sets(program)
    checks = check_program(program)
    slots = [slot for (slot, definition) in program.definitions if definition isa FunctionDefinition && !isempty(list_kept_words(program, definition))]
    broken = count(slot -> any(error -> is_broken_set(error.message), checks[slot].errors), slots)
    return count(slot -> is_valid(checks[slot]), slots), broken
end

"""
The text of a program whose methods have no `keeps`, and a `declares` for each word that a method keeps and that the run checks at level 2: each word but `ends`, which
needs a measure, and `exact_types`, `keeps_nothing` and `fresh_result`, which no method declares. A word whose fact the method declares already stays away, and so does `same_result` in a method that declares
`outside_effect`: the checker refuses both words together, and a method whose body has no effect can keep `same_result` beside this declaration. The line of a function stays, because a condition with a call that
selects its method is valid only with the set of the function.
"""
function declare_restrictions(text)
    program = read_shown_program(text)
    get_fact(word) = word == "outside_effect" ? "!outside_effect" : word == "writes" ? "!writes" : word == "throws" ? "!throws" : word
    function declare_words(definition)
        name = match(r"^function ([\w!]+)\(", definition)
        name === nothing && return definition
        head, side_statements, body = split_conditions(definition)
        facts = [fact.word for fact in Giulia.list_declared_facts(Meta.parse.(side_statements))]
        declared = get_fact.(facts)
        "outside_effect" in facts && push!(declared, "same_result")
        words = union(list_restrictions(program, definition), list_function_words(program, name[1]))
        filter!(statement -> get_side_order(statement) < 4, side_statements)
        return join([head; side_statements; ["    declares($word)" for word in words if !(word in ("ends", "exact_types", "keeps_nothing", "fresh_result")) && !(word in declared)]; body], '\n')
    end
    # An empty line is between two definitions, and none is in one.
    return join((declare_words(String(definition)) for definition in split(text, "\n\n")), "\n\n")
end

"""
An outcome with each text in backquotes in the form that Julia prints after it parses it. Stock Julia prints `100 * a` as `100a`, the language
prints `100 * a`, and both texts parse to the same expression. The members of a union have an order of their own in each system. A call that no method fits, or two without a winner, has the outcome `no method`.
"""
make_compared_form(outcome) = is_missing_method(outcome) ? "no method" : is_missing_field(outcome) ? "no field" : replace(sort_selection_names(outcome), r"`[^`]*`" => part -> "`$(Meta.parse(chop(part; head = 1, tail = 1); raise = false))`")

"Whether an outcome is that of a value without a field, or of a call that selects no method. In a condition, the reason also names the condition."
is_missing_field(outcome) = occursin(r"^(no field|a value of .* has no field .*)$"s, outcome)
is_missing_method(outcome) = occursin(r"^(no method|no method fits the call .*|the call .* fits .* accepts fewer types.*|the language does not know which method Julia takes: .*)$"s, outcome)

"The outcomes of the tests of a program in a new server with an empty store, at a level."
function compute_empty_store_outcomes(folder, text, level, tests)
    foreach(name -> rm(joinpath(folder, name); recursive = true), readdir(folder))
    process = start_new_server(folder; seed = 1)
    try
        code, answer = send_command(folder, "set", "main"; input = text)
        code == 0 || error("the server refused the program: $answer\n$text")
        return read_outcomes(last(send_command(folder, "test", "main", "--all", "--safety", string(level))), tests)
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

"The outcome of some tests in stock Julia, as `read_outcomes` gives them. A test that calls too deep or too often has the outcome `no end`."
function run_condition_tests_in_julia(program, tests)
    call_count, stack_address = Ref(0), get_stack_address()
    # Stock Julia does not check the declarations `!makes` and `makes`. A test that calls `use_shape` does nothing after it, so the test ends as the method ends.
    is_made, declaration = Ref(false), match(r"declares\((!makes|makes\(bytes = (.*)\))\)\n", program.definitions["use_shape(Shape)"].text)
    function find_made_fault(test)
        (is_made[] && declaration !== nothing) || return nothing
        declaration[2] === nothing && return "`use_shape(Shape)` declares `!makes`, and its run made a value"
        size = match(r"Grid\((\d+)\)", program.definitions[test].text)[1]
        limit = Meta.parse(replace(declaration[2], "shape.size" => size))
        return (limit isa Int ? limit : *(limit.args[2:end]...)) < 56 ? "`use_shape(Shape)` declares `makes`, and its run made more bytes than `$(declaration[2])`" : nothing
    end
    function start_call(slot)
        call_count[] += 1
        slot == "compute_area(Grid)" && (is_made[] = true)
        (call_count[] > MAXIMUM_CALL_COUNT || stack_address - get_stack_address() > MAXIMUM_STACK_SIZE) && throw(NoEndException())
        return nothing
    end
    julia_module = load_in_julia(make_julia_program(program, check_program(program)); is_interpreted = true, start_call)
    function run_test(test)
        call_count[], is_made[] = 0, false
        try
            is_passed = Base.invokelatest(() -> getglobal(julia_module, Symbol(program.definitions[test].name))())
            fault = find_made_fault(test)
            fault === nothing || return fault
            return is_passed ? "passed" : "failed"
        catch exception
            exception isa NoEndException && return "no end"
            exception isa MethodError && return "no method"
            exception isa FieldError && return "no field"
            exception isa Union{ConditionError,DeclarationError} && return exception.reason
            rethrow()
        end
    end
    return Dict(test => run_test(test) for test in tests)
end

# The edits.

"""
The first line of a method, the text of each of its side statements, and the lines of the rest of its body. A side statement is a condition, a
declaration or a `keeps`. A long condition can have more than one line, so a side statement ends where its brackets close.
"""
function split_conditions(text)
    lines = split(text, '\n')
    conditions, index = String[], 2
    while index <= length(lines) && occursin(r"^ +(requires|provides|declares|keeps)\(", lines[index])
        condition, depth = "", 0
        while true
            line = lines[index]
            condition = isempty(condition) ? String(line) : string(condition, "\n", line)
            depth += count(==('('), line) - count(==(')'), line)
            index += 1
            depth <= 0 && break
        end
        push!(conditions, condition)
    end
    return lines[1], conditions, lines[index:end]
end

"A random function of a program with a result, and its text. `has_condition` asks for one with a side statement, and `is_test_usable` takes a test too."
function choose_method(random, program; has_condition = false, is_test_usable = false)
    slots = sort!([slot for (slot, definition) in program.definitions if definition isa FunctionDefinition && !is_fixed(definition) &&
                   (is_test_usable || !Giulia.is_test(program, slot)) && (!has_condition || !isempty(split_conditions(definition.text)[2]))])
    isempty(slots) && return nothing
    slot = rand(random, slots)
    return slot, program.definitions[slot].text
end

"""
The text of a method with a new body, which keeps the signature and the side statements. The body calls only the functions that do not reach
the method, so each call ends.
"""
function make_new_body(random, program, slot, text)
    checks = check_program(program)
    is_valid(checks[slot]) || return nothing
    definition = program.definitions[slot]
    # The checks also have the types that a condition makes the checker add, such as `String` for its reason.
    usable = filter(((other, check),) -> other != slot && haskey(program.definitions, other) && check isa FunctionCheck && is_valid(check) &&
                                         !Giulia.is_test(program, other) && !is_fixed(program.definitions[other]) &&
                                         !(slot in find_reached_slots(checks, [other])), checks)
    functions = [RandomFunction(program.definitions[other].name, [argument.type for argument in program.definitions[other].arguments], check.result_type)
                 for (other, check) in sort!(collect(usable); by = first)]
    generator = make_program_generator(random, filter(((_, other),) -> !is_fixed(other), program.definitions), functions)
    types = [argument.type for argument in definition.arguments]
    new_text = make_function(generator, definition.name, types, checks[slot].result_type)
    head, conditions, _ = split_conditions(text)
    _, _, body = split_conditions(new_text)
    # The arguments of the new body have the names `a1`, `a2`, ..., as those of the old method can have others after an edit.
    return join([replace(head, r"\(.*\)" => "(" * join(("a$index::$type" for (index, type) in enumerate(types)), ", ") * ")"); conditions; body], '\n')
end

"The place of a side statement in the order of the language: each `requires`, then each `provides`, then each `declares`, then the `keeps`."
get_side_order(statement) = occursin("requires(", statement) ? 1 : occursin("provides(", statement) ? 2 : occursin(r"^ +keeps\(", statement) ? 4 : 3

"The text of a method with one condition more, one side statement less, or another level of one condition."
function change_condition(random, program, slot, text)
    head, conditions, body = split_conditions(text)
    definition = program.definitions[slot]
    choice = rand(random)
    with_level = findall(statement -> get_side_order(statement) < 3, conditions)
    if choice < 0.35 || isempty(conditions)
        checks = check_program(program)
        variables = Dict(argument.name => argument.type for argument in definition.arguments)
        result_type = something(get(checks, slot, nothing) isa FunctionCheck ? checks[slot].result_type : nothing, "Int")
        generator = ProgramGenerator(random, [], [], 0)
        added = ""
        while isempty(added)
            added = make_conditions(generator, variables, result_type, 0.7)
        end
        conditions = [conditions; split(chomp(added), '\n')]
        sort!(conditions; by = get_side_order)
    elseif choice < 0.7 || isempty(with_level)
        deleteat!(conditions, rand(random, eachindex(conditions)))
    else
        index = rand(random, with_level)
        line = replace(conditions[index], r", [12]\)$" => ")")
        conditions[index] = string(line[1:end-1], ", ", rand(random, 1:2), ")")
    end
    return join([head; conditions; body], '\n')
end

"Give all declarations of a method one line, as `declares(!writes, throws(Refused))`."
function join_declarations!(side_statements)
    facts = [match(r"^ +declares\((.*)\)$"s, statement)[1] for statement in side_statements if get_side_order(statement) == 3]
    filter!(statement -> get_side_order(statement) != 3, side_statements)
    isempty(facts) || push!(side_statements, "    declares($(join(facts, ", ")))")
    return side_statements
end

"""
The text of a method or of a test with other declarations, or with one call more at the start of its body. The call `read_first(1)` reaches a C
function, and the compiler can not say so; `read_first(3)` prints, and the compiler can not say so either; `read_first(2)` does none of the two; and the
compiler finds the effect of `read_parent()` and of a `println`. A call of
`use_tally` changes a field of its tally, asks for the number of its tally, which changes the memory of the run and is another result each time, or only
reads, and the compiler can not say which. A call of `step_down`
ends or not, and the measure or the depth of `step_down` is right for it or not. A call of `step_loop` ends, and the measure of its loop is right for it or
not. A call of `catch_throws` ends the run or not, as `use_throws` declares its exception or not. A method can get one of these three calls in a `requires` too.
"""
function change_declaration(random, text; can_require = false)
    head, side_statements, body = split_conditions(text)
    choice = rand(random)
    step_call = rand(random) < 0.35 ? "catch_throws($(rand(random, THROWS_KINDS)))" :
                "$(rand(random, ("step_down", "step_loop")))($(rand(random, STEP_NUMBERS)), $(rand(random, STEP_SIZES)))"
    if choice < 0.42
        filter!(statement -> get_side_order(statement) != 3, side_statements)
        word = rand(random, ("!outside_effect", "same_result", "outside_effect", ""))
        isempty(word) || push!(side_statements, "    declares($word)")
        rand(random) < 0.3 && push!(side_statements, "    declares(!writes)")
        rand(random) < 0.3 && push!(side_statements, "    declares($(rand(random, ("!throws", "throws(Refused)", "throws(ConditionError)"))))")
        rand(random) < 0.5 && join_declarations!(side_statements)
        sort!(side_statements; by = get_side_order)
    elseif choice < 0.67
        body = ["    " * rand(random, ("read_first(1)", "read_first(1)", "read_first(1)", "read_first(2)", "read_first(3)", "read_first(3)", "read_parent()", "println(\"seen\")")); body]
    elseif choice < 0.81
        body = ["    use_tally($(rand(random, (1, 2, 3, 3, 4))), Tally(0, 0))"; body]
    elseif choice < 0.93 || !can_require
        body = ["    $step_call"; body]
    else
        push!(side_statements, "    requires($step_call >= 0)")
        sort!(side_statements; by = get_side_order)
    end
    return join([head; side_statements; body], '\n')
end

"""
The input and the arguments of a random edit of a declaration in a branch, or `nothing` for the arguments. One edit in six gives `use_tally`
another declaration of what it changes, one in ten gives `read_first` another one of its effect, and two in ten give `step_down` or the loop of
`step_loop` another measure, one in ten gives `use_throws` another declaration of its exceptions, and one in twelve gives `use_shape` another one of the values
that it makes. Of the others, two in three
are of a method. `choice` is the random number from 0 to 1 that selects the kind of the edit.
"""
function make_declaration_edit(random, branch, program, choice = rand(random))
    if choice < 0.17
        return "function use_tally(kind::Int, tally::Tally)\n$(rand(random, TALLY_DECLARATIONS))    return change_first(kind, tally)\nend", ["set", branch]
    elseif choice < 0.27
        return "function read_first(kind::Int)\n$(rand(random, READ_DECLARATIONS))    sources = Source[]\n    if kind == 1\n        push!(sources, Parent(0))\n" *
               "    elseif kind == 3\n        push!(sources, Shown(0))\n    else\n        push!(sources, Fixed(0))\n    end\n    return read_source(sources[1])\nend", ["set", branch]
    elseif choice < 0.37
        return "function step_down(number::Int, step::Int)::Int\n$(rand(random, MEASURE_DECLARATIONS))    if number <= 0\n        return 0\n" *
               "    end\n    return step_other(number - step, step) + 1\nend", ["set", branch]
    elseif choice < 0.47
        return "function step_loop(number::Int, step::Int)\n    count = 0\n    while number > 0 && count < 20\n$(rand(random, LOOP_DECLARATIONS))" *
               "        number = number - step\n        count = count + 1\n    end\n    return count\nend", ["set", branch]
    elseif choice < 0.57
        return "function use_throws(kind::Int)\n$(rand(random, THROWS_DECLARATIONS))    return throw_by(kind)\nend", ["set", branch]
    elseif choice < 0.65
        return "function use_shape(shape::Shape)::Int\n$(rand(random, MAKES_DECLARATIONS))    return compute_area(shape)\nend", ["set", branch]
    end
    found = choose_method(random, program; is_test_usable = rand(random) < 0.33)
    found === nothing && return "", nothing
    return change_declaration(random, last(found); can_require = !Giulia.is_test(program, first(found))), ["set", branch]
end

"The words whose facts are a yes in an answer of `explain --facts`. The type is written, because `intersect` of Julia 1.14.0-rc1 can fail for lists of different types."
list_shown_words(answer) = String[found[1] for found in eachmatch(r"\"(!?\w+)\": \{\"value\": \"yes\"\}", answer)]

"Some of the words that the compiler shows and of the sets of the language with such words only, or with a chance one random word or set of the language."
function choose_restrictions(random, shown, random_chance)
    rand(random) < random_chance && return [rand(random, [RESTRICTION_WORDS...; sort!(collect(keys(LANGUAGE_SETS)))])]
    sets = [name for name in sort!(collect(keys(LANGUAGE_SETS))) if issubset(LANGUAGE_SETS[name], shown)]
    return shuffle(random, [shown; sets])[1:min(end, rand(random, 1:3))]
end

"""
The input and the arguments of an edit of a `keeps` in a branch, or `nothing` for the arguments. One edit in eight gives the set `Quiet` other restrictions.
Each other one gives a method or a test another `keeps`, or takes it away. Most of the words are facts that the compiler shows, so most methods keep their
set until an edit of the method or of what it calls breaks it.
"""
function make_restriction_edit(random, send, branch, program)
    rand(random) < 0.12 && return "const Quiet = restrictions($(rand(random, QUIET_RESTRICTIONS)))", ["set", branch]
    found = choose_method(random, program; is_test_usable = true)
    found === nothing && return "", nothing
    slot, text = found
    head, side_statements, body = split_conditions(text)
    had_set = any(==(4), get_side_order.(side_statements))
    filter!(statement -> get_side_order(statement) < 4, side_statements)
    if !had_set || rand(random) < 0.6
        code, answer = send("explain", branch, slot, "--facts")
        words = choose_restrictions(random, code != 0 ? String[] : list_shown_words(answer), 0.15)
        rand(random) < 0.25 && push!(words, rand(random, ("Quiet", "Careful")))
        isempty(words) || push!(side_statements, "    keeps($(join(words, ", ")))")
    end
    return join([head; side_statements; body], '\n'), ["set", branch]
end

"""
The input and the arguments of an edit of the line of a function in a branch, or `nothing` for the arguments. The function is `change_tally!`, whose calls select
their method, or one with a random method or test. The line gets another set, or the set goes away. Most of the words are facts of each method.
"""
function make_function_set_edit(random, send, branch, program)
    found = choose_method(random, program; is_test_usable = true)
    name = found === nothing || rand(random) < 0.4 ? "change_tally!" : program.definitions[first(found)].name
    # An own method of a function of the language, and a constructor of a struct, have no line of a function.
    (occursin(r"^[\w!]+$", name) && !haskey(program.definitions, name)) || return "", nothing
    haskey(program.definitions, "keeps $name") && rand(random) < 0.3 && return "function $name end", ["set", branch]
    code, answer = send("explain", branch, name, "--facts")
    shown = code != 0 ? String[] : intersect((list_shown_words(facts) for facts in split(answer, "\"facts\": ")[2:end])...)
    words = choose_restrictions(random, shown, isempty(shown) ? 1.0 : 0.1)
    rand(random) < 0.2 && push!(words, "Quiet")
    return "keeps($name, $(join(words, ", ")))", ["set", branch]
end

"The input and the arguments of a random edit of a branch, or `nothing` for the arguments."
function make_condition_edit(random, branch, program)
    choice = rand(random)
    if choice < 0.25
        found = choose_method(random, program)
        found === nothing && return "", nothing
        text = make_new_body(random, program, found...)
        return something(text, ""), text === nothing ? nothing : ["set", branch]
    elseif choice < 0.45
        found = choose_method(random, program)
        found === nothing && return "", nothing
        return change_condition(random, program, found...), ["set", branch]
    elseif choice < 0.65
        return make_declaration_edit(random, branch, program)
    elseif choice < 0.78
        slots = sort!([slot for (slot, definition) in program.definitions if !is_fixed(definition)])
        isempty(slots) && return "", nothing
        return make_edit(random, program.definitions[rand(random, slots)]), ["set", branch]
    elseif choice < 0.87
        # A new test of a function.
        found = choose_method(random, program)
        found === nothing && return "", nothing
        checks = check_program(program)
        valid = remove_errors(program, checks)
        haskey(valid.definitions, first(found)) || return "", nothing
        type = checks[first(found)].result_type
        test = try
            make_test(random, valid, load_in_julia(valid; is_interpreted = true), "test_$(rand(random, 100:999))", first(found), type)
        catch exception
            # A function can call one that an edit deleted or renamed. The language stops such a call when it runs, as Julia does, so the
            # edit makes no test of it.
            exception isa UndefVarError || exception isa MethodError || rethrow()
            nothing
        end
        return something(test, ""), test === nothing ? nothing : ["set", branch]
    elseif choice < 0.91
        found = choose_method(random, program)
        found === nothing && return "", nothing
        return "", ["rename", branch, program.definitions[first(found)].name, "r$(rand(random, 1:9999))"]
    elseif choice < 0.95
        found = choose_method(random, program)
        found === nothing && return "", nothing
        return "", ["delete", branch, first(found)]
    end
    return "", ["merge", branch == "main" ? "other" : "main", branch]
end

"""
Property 5: two branches from a branch with a program, one with a new body of a method with a side statement and one with a changed side statement
of it. The merge of the second into the first has no conflict, and has both. Return whether the pair was made.
"""
function check_pair!(random, send, branch, program, check)
    found = choose_method(random, program; has_condition = true)
    found === nothing && return false
    slot, text = found
    body_text = make_new_body(random, program, slot, text)
    body_text === nothing && return false
    condition_text = change_condition(random, program, slot, text)
    foreach(branch -> send("delete-branch", branch), ("pair-body", "pair-condition"))
    send("branch", "pair-body", branch)
    send("branch", "pair-condition", branch)
    first(send("set", "pair-body"; input = body_text)) == 0 || return false
    first(send("set", "pair-condition"; input = condition_text)) == 0 || return false
    # The printer of the server can write a text in another form, so the texts to compare come from `show`, which gives the method in the field `text`.
    show_method(pair_branch) = unescape_string(match(r"\"text\": \"((?:[^\"\\]|\\.)*)\"", last(send("show", pair_branch, slot)))[1])
    _, _, body = split_conditions(show_method("pair-body"))
    _, conditions, _ = split_conditions(show_method("pair-condition"))
    code, answer = send("merge", "pair-condition", "pair-body")
    check(code == 0, "the merge of a new body and a new condition of $slot has a conflict: $answer\nmethod:\n$text\nbody:\n$body_text\n" *
                     "condition:\n$condition_text") || return true
    merged = split_conditions(show_method("pair-body"))
    check((merged[2], merged[3]) == (conditions, body), "the merge of $slot gives\n$(join(merged[2], '\n'))\n$(join(merged[3], '\n'))\nand not\n" *
          "$(join(conditions, '\n'))\n$(join(body, '\n'))")
    return true
end
