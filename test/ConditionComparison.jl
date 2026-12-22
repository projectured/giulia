# The proof of the conditions: random programs with conditions get random edits in the server in the language, and each test gives the outcome
# that the plan of the conditions says, at the three safety levels.

load_helpers("NewServerUse", "NamedProgram", "RandomEdit", "SystemComparison")

const SAFETY_LEVELS = (2, 1, 0)
const OUTCOME_PATTERN = r"\"test\": \"([^\"]+)\", \"outcome\": \"(\w+)\"(?:, \"reason\": \"((?:[^\"\\]|\\.)*)\")?"

"""
Make random edits of a program with conditions in two branches of the server in the language. After each edit, five things must hold:

1. At each level, each test has the outcome that a server with an empty store gives at this level.
2. At level 2, each test has the outcome of stock Julia, and a run that a condition ends ends there at the same condition.
3. A test that no condition and no missing method ends at level 2 has the same outcome at the levels 1 and 0.
4. The text that `show` gives, sent back with `set --whole`, makes no new program.
5. One edit in ten is a pair: one branch changes the body of a method with a condition, another one changes a condition of the method, and the
   merge of the two has no conflict and has both changes.

Return what happened.
"""
function compare_conditions(random, edit_count)
    counts = Dict(name => 0 for name in (:different, :edits, :refused, :outcomes, :passed, :failed, :stopped, :no_end, :pairs, :levels_differ))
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
        first(send("set", "main"; input = make_tested_program(random; condition_chance = 0.5))) == 0 || error("the first program was refused")
        send("branch", "other", "main")
        while counts[:edits] < edit_count && counts[:different] == 0
            branch = rand(random, ("main", "other"))
            program = read_shown_program(last(send("show", branch)))
            if rand(random) < 0.1
                counts[:pairs] += check_pair!(random, send, branch, program, check) ? 1 : 0
            else
                input, arguments = make_condition_edit(random, branch, program)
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

"The outcomes of the tests of a branch at each level, after the checks of the five things."
function check_branch!(counts, send, twin_folder, branch, check)
    text = last(send("show", branch))
    program = read_shown_program(text)
    tests = sort!([slot for slot in keys(program.definitions) if Giulia.is_test(program, slot)])
    outcomes = Dict(level => read_outcomes(last(send("test", branch, "--safety", string(level))), tests) for level in SAFETY_LEVELS)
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
    # 3. The levels 1 and 0, for each test that no condition ends at level 2.
    for level in (1, 0), (test, outcome) in outcomes[2]
        # A call in a condition can select no method, and then the condition ends the test.
        (is_broken_condition(outcome) || is_missing_method(outcome)) && continue
        check(outcomes[level][test] == outcome, "at level $level, $test gives $(outcomes[level][test]), and at level 2 $outcome, for\n$text")
    end
    counts[:levels_differ] += count(((test, outcome),) -> outcomes[0][test] != outcome, outcomes[2])
    # 4. The text of `show` makes no new program.
    number = match(r"^# program (\d+)", text)[1]
    send("set", branch, "--whole"; input = text)
    again = match(r"^# program (\d+)", last(send("show", branch)))[1]
    check(again == number, "the text of `show` made the program $again from $number:\n$text")
    counts[:outcomes] += length(outcomes[2])
    foreach(outcome -> counts[is_broken_condition(outcome) || is_missing_method(outcome) ? :stopped : outcome == "no end" ? :no_end : Symbol(outcome)] += 1, values(outcomes[2]))
end

"""
An outcome with each text in backquotes in the form that Julia prints after it parses it. Stock Julia prints `100 * a` as `100a`, the language
prints `100 * a`, and both texts parse to the same expression. The members of a union have an order of their own in each system. A call that no method fits, or two without a winner, has the outcome `no method`.
"""
make_compared_form(outcome) = is_missing_method(outcome) ? "no method" : replace(sort_selection_names(outcome), r"`[^`]*`" => part -> "`$(Meta.parse(chop(part; head = 1, tail = 1); raise = false))`")

"Whether an outcome is that of a call that selects no method. In a condition, the reason also names the condition."
is_missing_method(outcome) = occursin(r"^(no method|no method fits the call .*|the call .* fits .* accepts fewer types.*)$"s, outcome)

"The outcomes of the tests of a program in a new server with an empty store, at a level."
function compute_empty_store_outcomes(folder, text, level, tests)
    foreach(name -> rm(joinpath(folder, name); recursive = true), readdir(folder))
    process = start_new_server(folder; seed = 1)
    try
        send_command(folder, "set", "main"; input = text)
        return read_outcomes(last(send_command(folder, "test", "main", "--safety", string(level))), tests)
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

"The outcome of some tests in stock Julia, as `read_outcomes` gives them. A test that calls too deep or too often has the outcome `no end`."
function run_condition_tests_in_julia(program, tests)
    call_count, stack_address = Ref(0), get_stack_address()
    function start_call(slot)
        call_count[] += 1
        (call_count[] > MAXIMUM_CALL_COUNT || stack_address - get_stack_address() > MAXIMUM_STACK_SIZE) && throw(NoEndException())
        return nothing
    end
    julia_module = load_in_julia(make_julia_program(program, check_program(program)); is_interpreted = true, start_call)
    function run_test(test)
        call_count[] = 0
        try
            return Base.invokelatest(() -> getglobal(julia_module, Symbol(program.definitions[test].name))()) ? "passed" : "failed"
        catch exception
            exception isa NoEndException && return "no end"
            exception isa MethodError && return "no method"
            exception isa ErrorException && is_broken_condition(exception.msg) || rethrow()
            return exception.msg
        end
    end
    return Dict(test => run_test(test) for test in tests)
end

# The edits.

"""
The first line of a method, the text of each of its conditions, and the lines of the rest of its body. A long condition can have more than one line,
so a condition ends where its brackets close.
"""
function split_conditions(text)
    lines = split(text, '\n')
    conditions, index = String[], 2
    while index <= length(lines) && occursin(r"^ +(requires|provides)\(", lines[index])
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

"A random function of a program with a result, and its text."
function choose_method(random, program; has_condition = false)
    slots = sort!([slot for (slot, definition) in program.definitions if definition isa FunctionDefinition && !Giulia.is_test(program, slot) &&
                   (!has_condition || !isempty(split_conditions(definition.text)[2]))])
    isempty(slots) && return nothing
    slot = rand(random, slots)
    return slot, program.definitions[slot].text
end

"""
The text of a method with a new body, which keeps the signature and the conditions. The body calls only the functions that do not reach the
method, so each call ends.
"""
function make_new_body(random, program, slot, text)
    checks = check_program(program)
    is_valid(checks[slot]) || return nothing
    definition = program.definitions[slot]
    # The checks also have the types that a condition makes the checker add, such as `String` for its reason.
    usable = filter(((other, check),) -> other != slot && haskey(program.definitions, other) && check isa FunctionCheck && is_valid(check) &&
                                         !Giulia.is_test(program, other) &&
                                         !(slot in find_reached_slots(checks, [other])), checks)
    functions = [RandomFunction(program.definitions[other].name, [argument.type for argument in program.definitions[other].arguments], check.result_type)
                 for (other, check) in sort!(collect(usable); by = first)]
    generator = make_program_generator(random, program.definitions, functions)
    types = [argument.type for argument in definition.arguments]
    new_text = make_function(generator, definition.name, types, checks[slot].result_type)
    head, conditions, _ = split_conditions(text)
    _, _, body = split_conditions(new_text)
    # The arguments of the new body have the names `a1`, `a2`, ..., as those of the old method can have others after an edit.
    return join([replace(head, r"\(.*\)" => "(" * join(("a$index::$type" for (index, type) in enumerate(types)), ", ") * ")"); conditions; body], '\n')
end

"The text of a method with one condition more, one less, or another level of one."
function change_condition(random, program, slot, text)
    head, conditions, body = split_conditions(text)
    definition = program.definitions[slot]
    choice = rand(random)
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
        sort!(conditions; by = line -> !occursin("requires(", line))
    elseif choice < 0.7
        deleteat!(conditions, rand(random, eachindex(conditions)))
    else
        index = rand(random, eachindex(conditions))
        line = replace(conditions[index], r", [12]\)$" => ")")
        conditions[index] = string(line[1:end-1], ", ", rand(random, 1:2), ")")
    end
    return join([head; conditions; body], '\n')
end

"The input and the arguments of a random edit of a branch, or `nothing` for the arguments."
function make_condition_edit(random, branch, program)
    choice = rand(random)
    if choice < 0.3
        found = choose_method(random, program)
        found === nothing && return "", nothing
        text = make_new_body(random, program, found...)
        return something(text, ""), text === nothing ? nothing : ["set", branch]
    elseif choice < 0.55
        found = choose_method(random, program)
        found === nothing && return "", nothing
        return change_condition(random, program, found...), ["set", branch]
    elseif choice < 0.75
        slot = get_random_key(random, program.definitions)
        return make_edit(random, program.definitions[slot]), ["set", branch]
    elseif choice < 0.85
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
    elseif choice < 0.9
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
Property 5: two branches from a branch with a program, one with a new body of a method with a condition and one with a changed condition of it.
The merge of the second into the first has no conflict, and has both. Return whether the pair was made.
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
