# The random comparison of the questions: after edits of a program and of the compiler itself, each kept answer is the one of an empty program.

load_helpers("LanguageRun", "LanguageText", "OpenStep", "RandomEdit", "RandomLanguageProgram")

# The compiler as a program, the place of the machine code of its functions by their texts for LLVM, and for each function the number of
# the answer that its machine code comes from.
const PART_CODES = Dict{String,Ptr{UInt8}}()
const PART_ANSWERS = zeros(Int, length(Compiler.PART_NAMES))
find_part(name) = findfirst(==(name), Compiler.PART_NAMES)

"Give each function of the compiler whose code has another answer now to `action`: its number and its text for LLVM."
function update_parts!(action, program = COMPILER_PROGRAM)
    for (index, slot) in enumerate(Compiler.PART_NAMES)
        name = Compiler.get_number!(program.names, slot)
        number = Compiler.get_question!(program, Compiler.ASK_CODE, name)
        Compiler.find_answer!(program, number)
        (; answer) = program.questions[number]
        answer == PART_ANSWERS[index] && continue
        PART_ANSWERS[index] = answer
        action(index, Giulia.compute_llvm_text(Compiler, program, name, Compiler.SLOT_NUMBERS))
    end
end

"The compiler as a program with the code of each function."
function make_compiler_program()
    program = ask_about_large(CompilerInJulia.SOURCE)
    update_parts!((index, text) -> PART_CODES[text] = Compiler.get_part_code(index), program)
    return move_program!(program)
end
const COMPILER_PROGRAM = make_compiler_program()

"Give a function of a program another text."
function set_function_text!(program, name, text)
    Compiler.set_definition!(program, Compiler.get_number!(program.names, name), text)
    Compiler.update_program!(program)
end

"""
Give a function of the compiler another text, and say it to the questions about a program. The compiler that runs compiles this text. The
function gets new machine code, and so does each function that has a copy of it.
"""
function change_compiler!(questions, name, text)
    set_function_text!(COMPILER_PROGRAM, name, text)
    update_parts!() do index, llvm_text
        Compiler.set_part_code!(index, get!(() -> only(Compiler.map_code([make_block(llvm_text)])), PART_CODES, llvm_text))
    end
    (; program) = questions
    version = Compiler.PART_VERSIONS[find_part(name)] = Compiler.compute_part_version(text)
    Compiler.set_input!(program, Compiler.ASK_COMPILER_PART, Compiler.get_number!(program.names, name), version)
end

get_part_text(name) = Compiler.PART_TEXTS[find_part(name)]

"Change a text at one place or more."
function replace_text(text, change)
    occursin(first(change), text) || error("the text does not hold $(first(change))")
    return replace(text, change)
end

get_name(program, question) = program.names.texts[question.name]

# Functions of the compiler with another text. Each one gives another answer.
const COMPILER_CHANGES = [
    "write_less!(LlvmWriter, Node)" => ("lt " => "lt  "),
    "write_plus!(LlvmWriter, Node)" => ("add " => "add  "),
    "write_if!(LlvmWriter, Node)" => ("then" => "yes"),
    "find_equality_type!(FunctionChecker, Node, Int, Int)" => ("it gets" => "but it gets"),
    "add_missing_function!(FunctionChecker, Node, Int)" => ("there is no" => "the program has no"),
    "set_fields_type!(Layout, Vector{String})" => ("\"{ \"" => "\"{  \""),
    "compute_copy(Program, Int)" => ("limit + 1" => "limit + 9"),
    "write_stop_helper()" => ("define " => "define  ")]
const IS_CHANGED = fill(false, length(COMPILER_CHANGES))

"Switch a function of `COMPILER_CHANGES` to its other text."
function switch_compiler!(questions, index)
    name, change = COMPILER_CHANGES[index]
    IS_CHANGED[index] = !IS_CHANGED[index]
    change_compiler!(questions, name, IS_CHANGED[index] ? replace_text(get_part_text(name), change) : get_part_text(name))
end

"The kind and the name of a question."
describe_question(program, number) = (question = program.questions[number]; (question.kind, get_name(program, question)))

"""
The questions of the circle of a question, or none when its answer is in no circle. The first question of a circle reads the others, and each other one reads the first, and each of them can be the
first. So a read is in the same circle when it reads the question too, or when one of its reads in a circle does.
"""
function find_circle(program, number)
    is_in_circle(number) = program.questions[number].is_in_circle
    find_reads(number) = filter(is_in_circle, program.questions[number].reads[1:2:end])
    comes_back(read, number) = number in find_reads(read) || any(other -> number in find_reads(other), find_reads(read))
    circle = is_in_circle(number) ? [number] : Int[]
    for member in circle
        append!(circle, unique(filter(read -> !(read in circle) && comes_back(read, member), find_reads(member))))
    end
    return circle
end

"""
The answer to each question that the definitions of a program and their code need, and the summary and each fact of each function, with the
questions that it read. The code needs that of each slot that it calls, and the compiler makes some of them, such as `select f(T)`. The numbers of the
sets of compiler functions are different in each program, so such a set has the names of its functions. The reads inside a circle depend on the order of the questions
(`connect_circle!`), so an answer in a circle has the members of its circle in their place.
"""
function collect_answers(questions)
    (; program) = questions
    answers = Dict()
    function describe_read(number)
        kind, name = describe_question(program, number)
        kind == Compiler.ASK_COMPILER_PARTS || return kind, name
        return kind, join(sort!([program.names.texts[parse(Int, part)] for part in split(name, '\n'; keepempty = false)]), '\n')
    end
    get_number(kind, slot) = Compiler.get_question!(program, kind, Compiler.get_number!(program.names, slot))
    waiting = [get_number(Giulia.find_answer_kind(questions, slot)...) for slot in keys(questions.known.definitions)]
    append!(waiting, (get_number(kind, slot) for slot in keys(questions.known.definitions) if endswith(slot, ')') for kind in (Compiler.ASK_CODE, Compiler.ASK_SUMMARY, Compiler.ASK_READS_ONLY, Compiler.ASK_NO_OUTSIDE_EFFECT, Compiler.ASK_ENDS, Compiler.ASK_SAME_RESULT, Compiler.ASK_THROWS_NOTHING, Compiler.ASK_EXACT_TYPES, Compiler.ASK_MAKES_NOTHING, Compiler.ASK_KEEPS_NOTHING, Compiler.ASK_FRESH_RESULT)))
    foreach(number -> Compiler.find_answer!(program, number), waiting)
    while !isempty(waiting)
        number = pop!(waiting)
        question = program.questions[number]
        key = describe_read(number)
        haskey(answers, key) && continue
        reads = question.reads[1:2:end]
        answer = question.kind == Compiler.ASK_COMPILER_PARTS ? "" : program.answers.texts[question.answer]
        is_current = Compiler.get_question_state(program, number) == Compiler.STATE_VALID && (question.is_in_circle || all(program.questions[question.reads[index]].answer == question.reads[index + 1] for index in 1:2:length(question.reads)))
        circle = find_circle(program, number)
        answers[key] = (answer, is_current, question.is_in_circle, Set(map(describe_read, setdiff(reads, circle))), Set(map(describe_read, circle)))
        append!(waiting, reads)
        question.kind in (Compiler.ASK_CODE, Compiler.ASK_DIRECT_CODE) || continue
        for slot in Compiler.read_code(program, answer).slots
            Giulia.is_c_slot(program.names.texts[slot]) && continue
            for kind in (startswith(program.names.texts[slot], "select ") ? (Compiler.ASK_CODE, Compiler.ASK_DIRECT_CODE) : (Compiler.ASK_CODE,))
                called = Compiler.get_question!(program, kind, slot)
                Compiler.find_answer!(program, called)
                push!(waiting, called)
            end
        end
    end
    return answers
end

"""
The cycles of calls of a program, the value of each fact of each of its functions, the fields that each function can change, and for each function
whether the measure of a loop is the cause of its end.
"""
function read_facts(questions)
    (; program) = questions
    slots = [slot for slot in keys(questions.known.definitions) if endswith(slot, ')')]
    read_values(kind) = [Compiler.read_fact_value(get_answer(program, kind, slot)) for slot in slots]
    return (; cycles = get_answer(program, Compiler.ASK_CYCLES, "module"), reads_only = read_values(Compiler.ASK_READS_ONLY),
            no_outside_effect = read_values(Compiler.ASK_NO_OUTSIDE_EFFECT), ends = read_values(Compiler.ASK_ENDS),
            same_result = read_values(Compiler.ASK_SAME_RESULT), throws_nothing = read_values(Compiler.ASK_THROWS_NOTHING),
            makes_nothing = read_values(Compiler.ASK_MAKES_NOTHING), keeps_nothing = read_values(Compiler.ASK_KEEPS_NOTHING),
            fresh_result = read_values(Compiler.ASK_FRESH_RESULT),
            fields = [Compiler.read_fact_fields(get_answer(program, Compiler.ASK_READS_ONLY, slot)) for slot in slots],
            by_loop = [ends_by_loop(program, slot) for slot in slots])
end

"""
Whether the two values of a function are against the order of the two facts: a function that gives the same result each time has no effect outside of
the program. A function that only prints has the same no in both facts.
"""
function is_unordered((no_outside_effect, same_result))
    is_yes(value) = value in (Compiler.FACT_YES, Compiler.FACT_DECLARED_YES)
    is_no(value) = value in (Compiler.FACT_NO, Compiler.FACT_DECLARED_NO, Compiler.FACT_ONLY_PRINTS)
    return is_yes(same_result) && !is_yes(no_outside_effect) || is_no(no_outside_effect) && !is_no(same_result)
end

"""
The depth of the calls of some functions, which walks through the calls find, or 0 when it is not known. A function in no cycle of calls has 1 more than the
largest depth of the functions that it calls. In a cycle, each function with a declared depth waits as often as the depth says, and before and after each of these
calls the others wait on the longest way that comes to none of these functions.
"""
function walk_call_depths(program, slots)
    calls, declared, unknown, depths = Dict{String,Vector{String}}(), Dict{String,Int}(), Set{String}(), Dict{String,Int}()
    function read_calls(slot)
        return get!(calls, slot) do
            facts = Compiler.read_local_facts(program, get_answer(program, Compiler.ASK_LOCAL_FACTS, slot))
            facts.is_known || push!(unknown, slot)
            found = match(r"\bdeclares\(ends\(depth = (\d+)\)\)", get_answer(program, Compiler.ASK_SOURCE, slot))
            declared[slot] = found === nothing ? 0 : parse(Int, found[1])
            called = unique(program.names.texts[facts.slots[step]] for step in eachindex(facts.kinds) if Compiler.is_call_step(facts.kinds[step]))
            return filter(name -> !startswith(name, Compiler.FIRST_SLOT_START), called)
        end
    end
    function find_reached(slot, reached = Set{String}())
        foreach(name -> name in reached || find_reached(name, push!(reached, name)), read_calls(slot))
        return reached
    end
    "The longest way from a function through those without a declared depth in a cycle, or a number that is too large when the way comes back."
    walk_way(slot, cycle, way) = slot in way ? 10^9 : declared[slot] > 0 ? 0 : 1 + maximum((walk_way(name, cycle, [way; slot]) for name in read_calls(slot) if name in cycle); init = 0)
    function walk(slot)
        return get!(depths, slot) do
            cycle = filter(name -> slot in find_reached(name), find_reached(slot))
            members = isempty(cycle) ? [slot] : collect(cycle)
            outside = [walk(name) for member in members for name in read_calls(member) if !(name in members)]
            limit = sum(member -> declared[member], members)
            longest = maximum(member -> walk_way(member, cycle, String[]), members)
            waiting = isempty(cycle) ? 1 : limit + limit * longest + walk_way(slot, cycle, String[])
            return any(in(unknown), members) || 0 in outside || waiting >= 10^9 ? 0 : waiting + maximum(outside; init = 0)
        end
    end
    return map(walk, slots)
end

"""
The most bytes that a call of some functions makes, which walks through the calls find, or `nothing` when they are not known. A walk that comes back to a function without a
declared number finds none for it. A function whose set has `!makes` makes nothing for its callers, also when it breaks the set.
"""
function walk_made_bytes(program, slots)
    calls, declared, own, bytes = Dict{String,Vector{Tuple{String,Bool}}}(), Dict{String,Int}(), Dict{String,Union{Int,Nothing}}(), Dict{String,Union{Int,Nothing}}()
    kept, reached = Dict{String,Bool}(), Dict{String,Set{String}}()
    function read_calls(slot)
        return get!(calls, slot) do
            is_yes = Compiler.read_fact_value(get_answer(program, Compiler.ASK_MAKES_NOTHING, slot)) in (Compiler.FACT_YES, Compiler.FACT_DECLARED_YES)
            facts = Compiler.read_local_facts(program, get_answer(program, Compiler.ASK_LOCAL_FACTS, slot))
            found = match(r"\bdeclares\(makes\(bytes = (\d+)\)\)", get_answer(program, Compiler.ASK_SOURCE, slot))
            declared[slot] = found === nothing || is_yes || !facts.is_known ? 0 : parse(Int, found[1])
            own[slot] = is_yes ? 0 : facts.is_known && facts.unknown_make == 0 ? facts.made_bytes : nothing
            is_yes && return Tuple{String,Bool}[]
            return [(program.names.texts[facts.slots[step]], facts.sources[step] & Compiler.STEP_REPEATS != 0) for step in eachindex(facts.kinds)
                    if Compiler.is_call_step(facts.kinds[step]) && !(facts.kinds[step] == Compiler.STEP_CALL && facts.sources[step] & Compiler.CALL_LEAVES != 0)]
        end
    end
    keeps_it(slot) = get!(() -> Compiler.has_fact(Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)).kept, Compiler.FACT_MAKES_NOTHING), kept, slot)
    add_reached!(names, slot) = (foreach(((name, _),) -> name in names || add_reached!(push!(names, name), name), read_calls(slot)); names)
    find_reached(slot) = get!(() -> add_reached!(Set{String}(), slot), reached, slot)
    function walk(slot, path = String[])
        haskey(bytes, slot) && return bytes[slot]
        slot in path && return nothing
        is_cut = slot in find_reached(slot) && declared[slot] > 0
        found = is_cut ? declared[slot] : compute_sum(slot, [path; slot])
        found = declared[slot] > 0 && (found === nothing || found > declared[slot]) ? declared[slot] : found
        # A walk that ends because it came back says nothing about a function on its path that declares a number.
        isempty(path) && (bytes[slot] = found)
        return found
    end
    function compute_sum(slot, path)
        read_calls(slot)
        sum = own[slot]
        for (name, is_repeated) in read_calls(slot)
            sum === nothing && return nothing
            called = keeps_it(name) ? 0 : walk(name, path)
            sum = called === nothing || is_repeated && called != 0 ? nothing : sum + called
        end
        return sum
    end
    return map(walk, slots)
end

"Whether a function ends by the declaration, with a loop as the cause."
function ends_by_loop(program, slot)
    summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    summary.values[Compiler.FACT_ENDS] == Compiler.FACT_DECLARED_YES || return false
    facts = Compiler.read_local_facts(program, get_answer(program, Compiler.ASK_LOCAL_FACTS, slot))
    return facts.kinds[summary.causes[Compiler.FACT_ENDS]] == Compiler.STEP_WHILE
end

"""
Whether a function keeps its set, `:kept`, `:broken`, or `nothing` for a function without a `keeps` and for one with another error, and whether the
rule agrees with the facts: a word of the set holds when its fact is a yes that rests on no promise.
"""
function check_set(program, slot)
    summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    messages = [message for (_, message) in get_function_errors(program, slot)]
    broken = filter(is_broken_set, messages)
    (summary.kept == 0 || length(broken) < length(messages)) && return nothing, true
    has_answer(kind) = isempty(Compiler.read_function_answer(program, get_answer(program, kind, slot)).obstacles)
    has_answer(Compiler.ASK_FUNCTION) || return nothing, true
    expected = count(fact -> Compiler.has_fact(summary.kept, fact) && (summary.values[fact] != Compiler.FACT_YES || summary.promises[fact] != 0),
                     1:Compiler.FACT_COUNT)
    return isempty(broken) ? :kept : :broken, length(broken) == expected
end

"""
Whether a function has a call that selects its method and whose function has a set, and whether each method that the call can select has the facts of the
set. A method with an error, or one that needs such a method, can not run.
"""
function check_selected_facts(program, slot)
    has_facts, is_right = false, true
    for called in Compiler.read_called_texts(get_answer(program, Compiler.ASK_BODY, slot))
        number = Compiler.get_number!(program.names, called)
        facts = Compiler.find_selected_facts(program, number)
        facts == 0 && continue
        has_facts = true
        for method in Compiler.find_possible_methods(program, Compiler.get_inner_slot(program.names, number))
            name = program.names.texts[method]
            get_answer(program, Compiler.ASK_CODE, name) == "" && continue
            summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, name))
            is_right &= all(fact -> !Compiler.has_fact(facts, fact) || summary.values[fact] == Compiler.FACT_YES && summary.promises[fact] == 0, 1:Compiler.FACT_COUNT)
        end
    end
    return has_facts, is_right
end

"The errors of a function: the node and the message of each one."
function get_function_errors(program, slot)
    answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot))
    return collect(zip(answer.error_nodes, answer.error_messages))
end

"""
Whether a function has a step that can break the condition of the tally, and whether the steps agree with the texts: a function that assigns a field which the
condition reads has such a step, and so has one that changes the array of the tally when the condition reads it. Without a condition, no function has one.
"""
function check_break_steps(questions, slot)
    (; program, known) = questions
    parts = Compiler.list_break_parts(program, Compiler.get_number!(program.names, slot))
    condition = haskey(known.definitions, "maintains(Tally)") ? known.definitions["maintains(Tally)"].text : ""
    condition == "" && return false, isempty(parts)
    text = known.definitions[slot].text
    # A function with an error, and one that uses a definition with an error, have no steps.
    answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_BODY, slot))
    has_check = isempty(answer.error_messages) && isempty(answer.obstacles) && startswith(slot, r"r\d")
    reads(field) = occursin("tally.$field", condition)
    assigned = any(field -> reads(field) && occursin("tally.$field = ", text), ("total", "calls", "last"))
    changed = reads("last") && any(change -> occursin(change, text), ("push!(tally.last", "last[1] = "))
    return !isempty(parts), !has_check || !isempty(parts) || !(assigned || changed)
end

const COPY_LIMITS = ("", "0", "8", "60")
const RING_SIZE = 5
const PLAIN_SIZE = 3

# A value of an open type for the functions of the ring. A call with it selects its method when the program runs, so the compiler can not say
# which effect the call has. The call with a `Source` makes a box for it, and the call with a `Counter` makes no value, because a counter is mutable.
# Each function of the ring gets a `Tally`, and can change its fields. `reset_open!` changes them by their names, so an edit of the condition of the tally
# changes its steps too.
const OPEN_PROGRAM = """
    abstract type Source end
    struct Fixed <: Source
        number::Int
    end
    struct Scaled <: Source
        scale::Int
    end
    abstract type Counter end
    mutable struct Upward <: Counter
        step::Int
    end
    mutable struct Downward <: Counter
        step::Int
    end
    mutable struct Tally
        total::Int
        calls::Int
        last::Vector{Int}
        counter::Counter
    end
    struct Refused <: Exception
        count::Int
    end
    function read_source(source::Fixed)
        return source.number
    end
    function read_source(source::Scaled)
        return source.scale
    end
    function read_step(counter::Upward)::Int
        return counter.step
    end
    function read_step(counter::Downward)::Int
        return 0 - counter.step
    end
    function is_small(values::Vector{Int}, limit::Int)
        return length(values) <= limit
    end
    function start_tally(total::Int)
        return Tally(total, 0, Int[], Upward(1))
    end
    function reset_open!(value::Any)
        value.calls = 0
        push!(value.last, value.total)
        return is_small(value.last, 3)
    end
    """

"""
A condition of the tally. It reads some fields, so an edit of it changes which functions of the ring can break it. It can have an error, and it can call a method
that makes a tally, which is a circle.
"""
function make_tally_condition(random)
    parts = shuffle(random, ["tally.total >= 0", "tally.calls < 100", "length(tally.last) >= tally.calls", "is_small(tally.last, 9)"])[1:rand(random, 1:2)]
    chance = rand(random)
    chance < 0.1 && push!(parts, "tally.missing > 0")
    chance > 0.9 && push!(parts, "start_tally(tally.total).calls == 0")
    return "maintains(Tally, tally -> $(join(parts, " && ")))"
end

"""
A function of the ring `r1` to `r5` with a random body: it calls up to two functions of the ring, and it can change its arguments, an array and
the fields of a struct, and have an effect outside of the program. An edit of such a function makes, changes and breaks cycles of calls of
functions without an error, so a fact of a cycle is also a yes or a no. The function can make a call that selects its method when the program
runs. It can ask for the number of its array, which is another one in each run. It can declare that it has an effect outside of the program, that
it has none, or that it gives the same result each time, and it can declare what it changes: nothing, or some of its arguments and of the fields. So a declaration counts in some functions, is not needed in others, and is an error against what the compiler
finds. The function can have a loop: a `for` over its array, with a body that changes the array or not, or a `while` with a measure or without
one. So a function in no cycle of calls ends, ends by the measure of its loop, or is not known to end. The function can declare that it ends, with
a measure or a depth, so these declarations cut a cycle of calls or not, and the declaration counts, is not needed, or does not show that the function ends. And it
can have a `requires` that calls a plain function. The function can throw exceptions of the language or one of the program, it can take, throw again or let through
those of its calls with a `try`, and it can declare that it throws nothing or which types it throws. It can keep words and sets of restrictions, so
it breaks some of them by its own steps, by a call or by a promise. It can make values, let the tally keep the array, and declare that it makes no value.
It can change the array of the tally, so it can break the condition of the tally in three ways.
"""
function make_ring_definition(random, name)
    # A quiet function calls no other one and makes no value itself, so most often only its declaration says that it makes none.
    is_quiet = rand(random) < 0.2
    callees = ["r$(rand(random, 1:RING_SIZE))" for _ in 1:rand(random, 0:2) if !is_quiet]
    write = !is_quiet && rand(random) < 0.3 ? " push!(values, count)\n" : ""
    field = rand(random, ("total", "calls", "last"))
    field_write = rand(random) < 0.3 ? " tally.$field = $(field == "last" ? "values" : "count")\n" : ""
    chance = rand(random)
    # A change of an array of the tally, which can break the condition of the tally: its own step, one through a variable, or a call of a function of the ring.
    part_write = rand(random) >= 0.25 ? "" :
                 rand(random, (" push!(tally.last, count)\n", " last = tally.last\n last[1] = count\n", is_quiet ? "" : " r$(rand(random, 1:RING_SIZE))(tally.last, tally, 0)\n"))
    effect = chance < 0.2 ? " get_parent()\n" : chance < 0.35 ? " objectid(values)\n" : ""
    chance = rand(random)
    declaration = chance < 0.17 ? " declares(same_result)\n" : chance < 0.25 ? " declares(!outside_effect)\n" : chance < 0.4 ? " declares(outside_effect)\n" : ""
    chance = rand(random)
    places = shuffle(random, ["values", "tally", "Tally.total", "Tally.calls", "Tally.last"])[1:rand(random, 1:3)]
    # Most declarations have what the function itself changes, so only some of them are an error against it.
    if rand(random) < 0.7
        isempty(write) || push!(places, "values")
        isempty(field_write) || push!(places, "Tally.$field")
        isempty(part_write) || push!(places, "tally")
        unique!(places)
    end
    writes = chance < 0.15 ? " declares(!writes)\n" : chance < 0.4 ? " declares(writes($(join(places, ", "))))\n" : ""
    # A declaration of an effect or of the writes counts only when the compiler can not say it, which is after such a call.
    selection = !is_quiet && rand(random) >= (isempty(declaration * writes) ? 0.25 : 0.6) ? "" :
                is_quiet || rand(random) < 0.5 ? " count = count + read_step(tally.counter)\n" :
                " sources = Source[]\n push!(sources, Fixed(count))\n count = count + read_source(sources[1])\n"
    # Most functions that make a value do not declare that they make none, because this is an error.
    makes = rand(random) < (!isempty(write) || occursin("Source[]", selection) ? 0.05 : isempty(selection) ? 0.3 : 0.7) ? " declares(!makes)\n" :
            rand(random) < 0.25 ? make_bytes_declaration(random) : ""
    array = rand(random) < 0.15 ? make_array_statement(random) : ""
    value = isempty(callees) ? "count" : join(("$callee(values, tally, count - 1)" for callee in callees), " + ")
    # A loop that changes its array comes only when the function has the write of `values` too, so each declaration stays right or wrong.
    chance = rand(random)
    loop = chance < 0.15 ? " for value in values\n  count = count + value\n end\n" :
           chance < 0.3 && !isempty(write) ? " for value in values\n  push!(values, value)\n end\n" :
           chance < 0.45 ? make_count_loop(random) : ""
    measure = rand(random) < 0.25 ? make_end_declaration(random) : ""
    condition = rand(random) < 0.15 ? " requires($(make_plain_call(random, "0")) >= 0)\n" : ""
    chance = rand(random)
    fault = chance < 0.15 ? " count = values[count]\n" : chance < 0.3 ? " count = div(count, tally.calls)\n" : chance < 0.4 ? " if count == 7\n  throw(Refused(count))\n end\n" : ""
    chance = rand(random)
    throws = chance < 0.15 ? " declares(!throws)\n" : chance < 0.3 ? " declares(throws($(rand(random, ("BoundsError", "Refused, DivideError", "Exception")))))\n" : ""
    chance = rand(random)
    ending = chance < 0.2 ? " try\n  return $value\n catch\n  return 0\n end" : chance < 0.3 ? " try\n  return $value\n catch\n  rethrow()\n end" :
             chance < 0.4 ? " try\n  return $value\n finally\n  count = div(count, 2)\n end" : " return $value"
    keeps = rand(random) < 0.3 ? " keeps($(join(choose_restrictions(random, 1:SET_COUNT), ", ")))\n" : ""
    return "function $name(values::Vector{Int}, tally::Tally, count::Int)::Int\n$condition$declaration$writes$measure$throws$makes$keeps if count <= 0\n" *
           "  return 0\n end\n$array$loop$write$field_write$part_write$effect$selection$fault$ending\nend"
end

const RESTRICTIONS = ["!outside_effect", "!writes", "ends", "same_result", "!throws", "exact_types", "!makes", "keeps_nothing", "fresh_result"]
const LANGUAGE_SETS = ["condition", "test"]
const SET_COUNT = 3

"One or two restrictions: words, the sets of the language, and names of some of the sets."
choose_restrictions(random, sets) = unique(rand(random) < 0.4 && !isempty(sets) ? "Set$(rand(random, sets))" : rand(random, [RESTRICTIONS; LANGUAGE_SETS]) for _ in 1:rand(random, 1:2))

"A set of restrictions with a random number. It can hold a set with a smaller number, so no set holds itself."
make_set_definition(random, number = rand(random, 1:SET_COUNT)) = "const Set$number = restrictions($(join(choose_restrictions(random, 1:number - 1), ", ")))"

"The line of a function with a set. Most lines are of `read_source`, whose calls in the ring select their methods."
make_function_set(random) =
    "keeps($(rand(random) < 0.5 ? "read_source" : rand(random) < 0.7 ? "r$(rand(random, 1:RING_SIZE))" : "p$(rand(random, 1:PLAIN_SIZE))"), $(join(choose_restrictions(random, 1:SET_COUNT), ", ")))"

"""
A method of `read_source`, which gives its number, has an effect outside of the program, or calls a function of the ring or a plain one. So a cycle of calls can go
through a call that selects its method.
"""
function make_source_definition(random)
    type, field = rand(random, (("Fixed", "number"), ("Scaled", "scale")))
    value = rand(random, ("source.$field", "source.$field", "get_parent()", "r$(rand(random, 1:RING_SIZE))(Int[], Tally(0, 0), source.$field - 1)",
                          "p$(rand(random, 1:PLAIN_SIZE))(Int[], Tally(0, 0), source.$field - 1)"))
    return "function read_source(source::$type)::Int\n return $value\nend"
end

"A declaration that a function ends: with a measure, or with a depth."
make_bytes_declaration(random) = " declares(makes(bytes = $(rand(random, (8, 56, 200, 1000, "count", "8 * length(values)")))))\n"

"An array of two or three numbers, which has 64 or 72 bytes."
make_array_statement(random) = " count = count + length([count, $(rand(random, ("1", "1, 2")))]) - 2\n"

make_end_declaration(random) = " declares(ends($(rand(random) < 0.6 ? "measure = count" : "depth = $(rand(random, 1:9))")))\n"

"A `while` that counts down. It can have a measure, which can call a plain function: this call can make a cycle of calls."
function make_count_loop(random)
    chance = rand(random)
    measure = chance < 0.4 ? "  declares(ends(measure = count))\n" : chance < 0.55 ? "  declares(ends(measure = count + $(make_plain_call(random, "0"))))\n" : ""
    return " while count > 3\n$measure  count = count - 1\n end\n"
end

"A call of a random plain function with a count."
make_plain_call(random, count) = "p$(rand(random, 1:PLAIN_SIZE))(values, tally, $count)"

"""
A plain function `p1` to `p3`: it only reads, has no effect outside of the program, and calls up to two plain functions. So a condition can
call it when it ends. It ends when each `while` in it has a measure, and when the measures and the depths cut each cycle of calls that it is in.
It can keep words and sets of restrictions, and it breaks a word when it does not end, throws, or rests on a measure.
Its own `requires` can call a plain function, so a cycle of calls can go through a condition. Its measure can call a plain function too, which
is an error when the two are in one cycle of calls.
"""
function make_plain_definition(random)
    callees = [make_plain_call(random, "count - 1") for _ in 1:rand(random, 0:2)]
    chance = rand(random)
    measure = chance < 0.45 ? make_end_declaration(random) :
              chance < 0.55 ? " declares(ends(measure = $(make_plain_call(random, "0"))))\n" : ""
    condition = rand(random) < 0.3 ? " requires($(make_plain_call(random, "0")) >= 0)\n" : ""
    makes = rand(random) < 0.2 ? make_bytes_declaration(random) : ""
    array = rand(random) < 0.3 ? make_array_statement(random) : ""
    chance = rand(random)
    loop = chance < 0.2 ? " for value in values\n  count = count + value\n end\n" : chance < 0.4 ? make_count_loop(random) : ""
    value = isempty(callees) ? "count" : join(callees, " + ")
    keeps = rand(random) < 0.4 ? " keeps($(join(choose_restrictions(random, 1:SET_COUNT), ", ")))\n" : ""
    return "function p$(rand(random, 1:PLAIN_SIZE))(values::Vector{Int}, tally::Tally, count::Int)::Int\n$condition$measure$makes$keeps if count <= 0\n" *
           "  return 0\n end\n$array$loop return $value\nend"
end

"""
A scoped value with a random type and first value, a method that reads it, and methods that give it a value. An edit can bring one of them alone, so a type of
the scoped value can stand beside a `with` for another one.
"""
function make_scope_definitions(random)
    type, first, other = rand(random, (("Int", "1", "x"), ("Int", "2", "x + 1"), ("Union{Int, Nothing}", "nothing", "x"), ("Any", "\"a\"", "[x]"), ("Union{Vector{Int}, Nothing}", "nothing", "[x, 1]")))
    return """
        const LEVEL = ScopedValue$(rand(random, ("{$type}", type == "Int" ? "" : "{$type}")))($first)
        const NAMES = ScopedValue{Union{Vector{String}, Nothing}}(nothing)
        function read_level()
            return LEVEL[]
        end
        function add_name!(name::String)
            names = NAMES[]
            names isa Vector{String} && push!(names, name)
        end
        function call_level(x::Int)
            $(rand(random, ("", "declares(same_result)\n    ", "declares(!writes)\n    ")))return with($(rand(random, ("read_level", "() -> read_level()", "() -> LEVEL[]"))), LEVEL => $other)
        end
        function call_names(x::Int)
            with(NAMES => $(rand(random, ("String[]", "nothing", "[\"a\"]"))), LEVEL => $other) do
                add_name!("b")
            end
        end
        """
end

"""
The programs whose definitions the edits take. The same name has another type in each one. Each program has the functions of the ring, some plain functions, and
two functions with a set.
"""
function make_programs(random)
    function make_definitions()
        definitions = read_definitions(first(make_language_program(random)) * C_PROGRAM * OPEN_PROGRAM * make_scope_definitions(random))
        # Two of the plain functions can have one name, and then the later one holds.
        append!(definitions, (only(read_definitions(make_plain_definition(random))) for _ in 1:4))
        append!(definitions, (only(read_definitions(make_ring_definition(random, "r$number"))) for number in 1:RING_SIZE))
        append!(definitions, (only(read_definitions(make_set_definition(random, number))) for number in 1:SET_COUNT))
        rand(random) < 0.7 && push!(definitions, only(read_definitions(make_tally_condition(random))))
        append!(definitions, (only(read_definitions(make_function_set(random))) for _ in 1:2))
        return Dict(get_slot(definition) => definition for definition in definitions)
    end
    return [make_definitions() for _ in 1:8]
end

"Give the program of some questions one definition more, or a new text for one that it has."
function put_definition!(questions, text)
    definitions, definition = copy(questions.known.definitions), only(read_definitions(text))
    definitions[get_slot(definition)] = definition
    Giulia.set_program!(questions, Giulia.Program(definitions))
end

"""
Make random edits of a program, of the compiler and of its setting. The first program has definitions of all kinds. After each edit, compare each answer and its record with those
of an empty program. Return how many answers were compared, and how many edits gave a difference. Return also what the edits gave the facts
to do: the edits that changed the cycles of calls, and as sums over the edits the functions, those in a cycle, those that can change an
argument, those with an effect outside of the program, those that only print, those about which nothing is known, and those whose declaration gives
the fact "no effect outside of the program" its value, a yes or a no. For the fact "reads only", return the functions that can change a field, and those whose
declaration gives the fact its value: `!writes` a yes, and `writes` a no. For the fact "ends", return the functions that end, those that
are not known to end, those that end by a measure, and those of them that end by the measure of a loop. For the fact "the same result each time",
return the functions that can give another result, those whose declaration gives a yes, and those whose value does not follow from the fact "no effect
outside of the program", which is 0. For the fact "throws nothing", return the functions that throw nothing, and those whose declaration gives a yes and a no.
For the fact "makes nothing", return the functions that make no value, those that can make one, and those with a yes that comes from
their declaration. For the fact "keeps nothing", return the functions after which nothing keeps an object of an argument, and the others.
For the sets, return the functions that keep their set and those that break it, and
those with a call that selects its method and has the facts of a set. For the fact "exact types", return the functions with it, and those with a
step of their own against it. For the condition of the tally, return the functions with a step that can break it. For the depth of the calls, return the
functions with a call whose depth the compiler finds, those of them whose depth rests on a declared one, and those whose depth it does not know. A depth that a walk through the calls does not find, a rule that does not agree with the facts, a code that
does not agree with the exact types, and steps that do not agree with the text of a function count as a difference. The program starts again with new questions
when it has more than `largest_memory` bytes before an edit. `ring_chance` is the share of the edits that only change a function of the ring, so they make and break cycles of calls.
"""
function compare_questions(random, edit_count; largest_memory = LARGEST_MEMORY, ring_chance = 0.0)
    questions, answers, different, limit = Giulia.Questions(), 0, 0, ""
    cycles, cycle_edits, functions, in_cycles, changes, effects, unknown = "", 0, 0, 0, 0, 0, 0
    declared_yes, declared_no, field_changes, declared_reads, declared_writes, ended, not_ended, declared_ends, loop_ends = 0, 0, 0, 0, 0, 0, 0, 0, 0
    other_results, declared_same, unordered, throw_nothing, declared_nothing, declared_throws, prints = 0, 0, 0, 0, 0, 0, 0
    make_nothing, make_values, declared_makes, keep_nothing, keep_objects, fresh_results, other_values, unknown_results = 0, 0, 0, 0, 0, 0, 0, 0
    set_counts = Dict(:kept => 0, :broken => 0, :exact => 0, :open => 0, :selected => 0)
    can_break = known_depths = declared_depths = unknown_depths = 0
    known_bytes = unknown_bytes = declared_bytes = 0
    programs = make_programs(random)
    set_copy_limit!(questions, limit)        # new questions take the settings of the environment, and a test file can have one
    Giulia.set_program!(questions, Giulia.Program(rand(random, programs)))
    try
        for _ in 1:edit_count
            if Giulia.CompilerMemory.get_used_size(Giulia.CompilerMemory.get_region(questions.program)) > largest_memory
                known = questions.known
                free_questions!(questions)
                questions = make_new_questions(known, limit)
            end
            is_ring_edit = ring_chance > 0 && rand(random) < ring_chance
            choice = rand(random)
            if is_ring_edit
                put_definition!(questions, make_ring_definition(random, "r$(rand(random, 1:RING_SIZE))"))
            elseif choice < 0.2
                switch_compiler!(questions, rand(random, eachindex(COMPILER_CHANGES)))
            elseif choice < 0.25
                limit = rand(random, COPY_LIMITS)
                set_copy_limit!(questions, limit)
            elseif choice < 0.35
                Giulia.set_program!(questions, Giulia.Program(rand(random, programs)))
            elseif choice < 0.6
                definitions, other = copy(questions.known.definitions), rand(random, programs)
                foreach(slot -> definitions[slot] = other[slot], rand(random, sort!(collect(keys(other))), rand(random, 1:2)))
                Giulia.set_program!(questions, Giulia.Program(definitions))
            elseif choice < 0.8
                chance = rand(random)
                text = chance < 0.1 ? make_set_definition(random) : chance < 0.25 ? make_function_set(random) : chance < 0.35 ? make_source_definition(random) :
                       chance < 0.45 ? make_plain_definition(random) : chance < 0.55 ? make_tally_condition(random) :
                       make_ring_definition(random, "r$(rand(random, 1:RING_SIZE))")
                put_definition!(questions, text)
            else
                definitions = copy(questions.known.definitions)
                for _ in 1:rand(random, 1:2)
                    if rand(random) < 0.15 && !isempty(definitions)
                        delete!(definitions, rand(random, sort!(collect(keys(definitions)))))
                    else
                        # No function calls the condition of a struct or a line `precompile`.
                        known = filter(((slot, definition),) -> !(definition isa Union{Giulia.ConstantDefinition,Giulia.AbstractTypeDefinition,Giulia.FunctionName} ||
                                                                  startswith(slot, r"(maintains|precompile)\(")), definitions)
                        definition = only(read_definitions(make_random_definition(random, Giulia.Program(known); operation_chance = 0.2)))
                        definitions[get_slot(definition)] = definition
                    end
                end
                Giulia.set_program!(questions, Giulia.Program(definitions))
            end
            counts = compare_answers(questions, limit)
            answers += counts.answers
            different += counts.different
            # A copy of the random numbers, so the edits do not depend on this check.
            names_random = copy(random)
            rand(names_random) < 0.2 && (different += compare_other_names(names_random, questions, limit))
            facts = read_facts(questions)
            cycle_edits += facts.cycles != cycles
            cycles = facts.cycles
            functions += length(facts.reads_only)
            in_cycles += count(!isempty, split(cycles, '\n'))
            changes += count(==(Compiler.FACT_NO), facts.reads_only)
            effects += count(==(Compiler.FACT_NO), facts.no_outside_effect)
            prints += count(==(Compiler.FACT_ONLY_PRINTS), facts.no_outside_effect)
            unknown += count(==(Compiler.FACT_UNKNOWN), facts.reads_only)
            declared_yes += count(==(Compiler.FACT_DECLARED_YES), facts.no_outside_effect)
            declared_no += count(==(Compiler.FACT_DECLARED_NO), facts.no_outside_effect)
            other_results += count(==(Compiler.FACT_NO), facts.same_result)
            unordered += count(is_unordered, zip(facts.no_outside_effect, facts.same_result))
            declared_same += count(==(Compiler.FACT_DECLARED_YES), facts.same_result)
            field_changes += count(!isempty, facts.fields)
            declared_reads += count(==(Compiler.FACT_DECLARED_YES), facts.reads_only)
            declared_writes += count(==(Compiler.FACT_DECLARED_NO), facts.reads_only)
            ended += count(==(Compiler.FACT_YES), facts.ends)
            not_ended += count(==(Compiler.FACT_UNKNOWN), facts.ends)
            declared_ends += count(==(Compiler.FACT_DECLARED_YES), facts.ends)
            loop_ends += count(facts.by_loop)
            throw_nothing += count(==(Compiler.FACT_YES), facts.throws_nothing)
            declared_nothing += count(==(Compiler.FACT_DECLARED_YES), facts.throws_nothing)
            declared_throws += count(==(Compiler.FACT_DECLARED_NO), facts.throws_nothing)
            make_nothing += count(==(Compiler.FACT_YES), facts.makes_nothing)
            make_values += count(==(Compiler.FACT_NO), facts.makes_nothing)
            declared_makes += count(==(Compiler.FACT_DECLARED_YES), facts.makes_nothing)
            keep_nothing += count(==(Compiler.FACT_YES), facts.keeps_nothing)
            keep_objects += count(==(Compiler.FACT_NO), facts.keeps_nothing)
            fresh_results += count(==(Compiler.FACT_YES), facts.fresh_result)
            other_values += count(==(Compiler.FACT_NO), facts.fresh_result)
            unknown_results += count(==(Compiler.FACT_UNKNOWN), facts.fresh_result)
            slots = filter(endswith(')'), sort!(collect(keys(questions.known.definitions))))
            depths, walked = read_call_depths(questions.program, slots), walk_call_depths(questions.program, slots)
            known_depths += count(>(1), depths)
            unknown_depths += count(==(0), depths)
            declared_depths += length(list_promised_depths(questions.program, slots))
            depths == walked || println("The depths of the calls differ: ", [(slot, pair...) for (slot, pair) in zip(slots, zip(depths, walked)) if !allequal(pair)])
            different += depths != walked
            bytes, walked = read_made_bytes(questions.program, slots), walk_made_bytes(questions.program, slots)
            known_bytes += count(number -> number !== nothing && number > 0, bytes)
            unknown_bytes += count(isnothing, bytes)
            declared_bytes += length(list_promised_bytes(questions.program, slots))
            bytes == walked || println("The bytes of the calls differ: ", [(slot, pair...) for (slot, pair) in zip(slots, zip(bytes, walked)) if !allequal(pair)])
            different += bytes != walked
            for slot in keys(questions.known.definitions)
                endswith(slot, ')') || continue
                kind, is_right = check_set(questions.program, slot)
                kind === nothing || (set_counts[kind] += 1)
                is_right || println("The rule of the set of $slot does not agree with the facts: $(get_function_errors(questions.program, slot))")
                different += !is_right
                has_facts, is_right = check_selected_facts(questions.program, slot)
                set_counts[:selected] += has_facts
                is_right || println("A method that $slot can select does not have a fact of the set of its function")
                different += !is_right
                kind, is_right = check_exact_types(questions.program, slot)
                kind === nothing || (set_counts[kind] += 1)
                is_right || println("The code of $slot does not agree with its exact types: $kind, $(list_open_steps(questions.program, slot))\n$(questions.known.definitions[slot].text)")
                different += !is_right
                has_break, is_right = check_break_steps(questions, slot)
                can_break += has_break
                is_right || println("The steps of $slot that can break the condition of the tally do not agree with its text:\n$(questions.known.definitions[slot].text)")
                different += !is_right
            end
        end
    finally
        # The next random edits start from the same compiler. After a fault, the memory of the questions is not complete, so new questions get the change.
        foreach(index -> switch_compiler!(Giulia.Questions(), index), findall(IS_CHANGED))
    end
    free_questions!(questions)
    return (; answers, different, cycle_edits, functions, in_cycles, changes, effects, prints, unknown, declared_yes, declared_no, field_changes,
            declared_reads, declared_writes, ended, not_ended, declared_ends, loop_ends, other_results, declared_same, unordered,
            throw_nothing, declared_nothing, declared_throws, make_nothing, make_values, declared_makes, keep_nothing, keep_objects,
            fresh_results, other_values, unknown_results, kept = set_counts[:kept], broken = set_counts[:broken], selected = set_counts[:selected],
            exact = set_counts[:exact], open_steps = set_counts[:open], can_break, known_depths, declared_depths, unknown_depths, known_bytes, declared_bytes, unknown_bytes)
end

set_copy_limit!((; program), limit) =
    Compiler.set_input!(program, Compiler.ASK_SETTING, Compiler.get_number!(program.names, "copy limit"), limit)

# The memory of a program in Julia only grows. When it has this size before an edit, the program starts again with new questions, so a process has an end of its memory.
const LARGEST_MEMORY = 2^30

"New questions about a program, which have no answer from an earlier one."
function make_new_questions(program, limit)
    questions = Giulia.Questions()
    set_copy_limit!(questions, limit)
    Giulia.set_program!(questions, program)
    Compiler.update_program!(questions.program)
    return questions
end

"Free the memory of the compiler for some questions."
free_questions!(questions) = free_program!(questions.program)

"""
Give the functions of the ring and the plain functions other names among themselves, and compare the summary of each function in an empty program. The compiler lists the
methods of a cycle of calls in the order of their names, and no summary depends on this order. Return 1 when there is a difference.
"""
function compare_other_names(random, questions, limit)
    names = Dict("$start$number" => "$start$other" for (start, count) in ("r" => RING_SIZE, "p" => PLAIN_SIZE) for (number, other) in enumerate(shuffle(random, 1:count)))
    change_names(text) = replace(text, r"\b[rp]\d\b" => name -> get(names, name, name))
    renamed = read_definitions(change_names(join((definition.text for definition in values(questions.known.definitions)), "\n")))
    program = Giulia.Program(Dict(get_slot(definition) => definition for definition in renamed))
    expected, other = make_new_questions(questions.known, limit), make_new_questions(program, limit)
    read_summaries(program, slots) = [get_answer(program.program, Compiler.ASK_SUMMARY, slot) for slot in slots]
    slots = filter(endswith(')'), sort!(collect(keys(questions.known.definitions))))
    summaries, others = read_summaries(expected, slots), read_summaries(other, map(change_names, slots))
    foreach(free_questions!, (expected, other))
    different = [slot => pair for (slot, pair) in zip(slots, zip(summaries, others)) if !allequal(pair)]
    isempty(different) || println("The summary of a function depends on the names $names: $different")
    return Int(!isempty(different))
end

"Compare each answer with the one of an empty program. Return how many answers there are, and 1 when there is a difference."
function compare_answers(questions, limit)
    Compiler.update_program!(questions.program)
    expected = make_new_questions(questions.known, limit)
    kept, new = collect_answers(questions), collect_answers(expected)
    for key in union(keys(kept), keys(new))
        get(kept, key, nothing) == get(new, key, nothing) || println("The answer to $key differs.\nkept: $(get(kept, key, nothing))\nnew:  $(get(new, key, nothing))")
    end
    free_questions!(expected)
    return (; answers = length(new), different = Int(kept != new))
end

# The forms of two structs with a type parameter, and of the functions that make and read them. A struct changes the number of its type parameters, or it is an abstract type or a constant, or it goes
# away, and the program still has the questions about the exact codes for its last form. A type names a closure or another struct in its braces.
const LOST_TYPE_FORMS = [
    ["struct Case{T}\n    value::T\nend", "struct Case{T}\n    value::T\nend", "struct Case{T}\n    value::T\n    count::Int\nend", "struct Case\n    value::Int\nend", "struct Case{T, S}\n    value::T\nend",
     "mutable struct Case{T}\n    value::T\nend", "abstract type Case{T}\nend", "abstract type Case\nend", "const Case = 3", ""],
    ["struct Hold{T}\n    item::T\nend", "struct Hold{T}\n    item::T\nend", "struct Hold{T}\n    item::Case{T}\nend", "struct Hold\n    item::Int\nend", "struct Hold{T, S}\n    item::T\nend",
     "abstract type Hold{T}\nend", "const Hold = \"a\"", ""],
    ["function wrap_case(value::T)::Case{T} where {T}\n    return Case{T}(value)\nend", "function wrap_case(value::T) where {T}\n    return Case(value)\nend", "function wrap_case(value)\n    return value\nend", ""],
    ["function read_case(case::T) where {T}\n    return case.value\nend", "function read_case(case::Case{T})::T where {T}\n    return case.value\nend",
     "function read_case(case::Case)\n    return case.value\nend", "function read_case(case)\n    return 1\nend"],
    ["function hold(item::T)::Hold{T} where {T}\n    return Hold{T}(item)\nend", "function hold(item::T) where {T}\n    return Hold(item)\nend",
     "function hold(item::T; count = 1)::Hold{T} where {T}\n    return Hold{T}(item)\nend", "function hold(item::T, count = 1) where {T}\n    items = T[item]\n    return items[count]\nend"],
    ["function get_item(hold::Hold{T})::T where {T}\n    return hold.item\nend", "function get_item(hold::T) where {T}\n    return hold.item\nend", "function get_item(hold)\n    return hold\nend"],
    ["function use_closure(x::Int)\n    return read_case(wrap_case(y -> y + x))(x)\nend", "function use_closure(x::Int)\n    return read_case(get_item(hold(wrap_case(y -> y * x))))(x)\nend", ""],
    ["function use_value(x::Int)\n    return get_item(hold(wrap_case(x)))\nend", "function use_value(x::Int)\n    return hold((wrap_case(x), [wrap_case(\"a\")]))\nend",
     "function use_value(x::Int)\n    items = Union{Nothing, Case{Int}}[wrap_case(x)]\n    return hold(items)\nend", "function use_value(x::Int)\n    return x\nend"],
    ["function print_value(x::Int)\n    return string(hold(wrap_case(x)), wrap_case(x) == wrap_case(x))\nend", "function print_value(x::Int)\n    return string(x)\nend"]]

"""
Make random edits of a program with the definitions of `LOST_TYPE_FORMS`. Each one gives one to three of them another form. After each edit, compare each answer and its record with those of an empty
program. Return how many answers were compared, how many edits gave a difference, and as a sum over the edits how many exact codes for a lost type the program still has.
"""
function compare_lost_types(random, edit_count)
    forms = map(first, LOST_TYPE_FORMS)
    make_known() = Giulia.Program(Dict{String,Giulia.Definition}(get_slot(definition) => definition for definition in read_definitions(join(forms, '\n'))))
    questions, answers, different, lost = Giulia.Questions(), 0, 0, 0
    set_copy_limit!(questions, "")
    Giulia.set_program!(questions, make_known())
    for _ in 1:edit_count
        last_forms = copy(forms)
        foreach(place -> forms[place] = rand(random, LOST_TYPE_FORMS[place]), rand(random, eachindex(forms), rand(random, 1:3)))
        Giulia.set_program!(questions, make_known())
        counts = compare_answers(questions, "")
        counts.different == 0 || println("The last edit is from\n", join(last_forms, '\n'), "\nto\n", join(forms, '\n'))
        answers += counts.answers
        different += counts.different
        lost += count_lost_codes(questions.program)
    end
    free_questions!(questions)
    return (; answers, different, lost)
end

"How many exact codes a program still has for a type that it lost."
function count_lost_codes(program)
    is_lost(question) = question.kind == Compiler.ASK_TREE && question.answer != 0 && isempty(program.answers.texts[question.answer]) &&
                        Compiler.is_exact_slot(program.names, question.name) && Compiler.names_lost_type(program, question.name)
    return count(is_lost, program.questions)
end

# The program around the struct `Disc`, which reads each part of its definition: the kind, the supertype, the type parameters, the fields, and the place of a field.
const DISC_USES = """
    abstract type Shape
    end

    abstract type Round <: Shape
    end

    struct Ring <: Round
        wide::Int
    end

    struct Box
        disc::Disc
        count::Int
    end

    struct Holder{S}
        item::S
    end

    make_none() = Disc()
    make_one() = Disc(1)
    make_two() = Disc(1, "a")
    make_three() = Disc(1, "a", true)
    make_from(values) = Disc(values...)
    make_text() = Disc("a")
    Disc(ring::Ring) = Disc(ring.wide)

    read_size(disc::Disc) = disc.size
    read_name(disc::Disc) = disc.name
    read_open(value) = value.size
    read_by_name(disc::Disc, name::Symbol) = getfield(disc, name)
    read_by_number(disc::Disc, number::Int) = getfield(disc, number)
    read_first(disc::Disc) = getfield(disc, 1)
    read_box(box::Box) = box.disc.size + box.count
    read_all(discs::Vector{Disc}) = sum(disc -> disc.size, discs)

    function write_size(disc::Disc)
        disc.size = 2
        return disc
    end

    function write_open(value)
        value.size = 2
        return 1
    end

    choose(shape::Shape) = 1
    choose(round::Round) = 2
    choose(value) = "other"
    choose_disc(disc::Disc) = choose(disc)
    choose_round(round::Round) = choose(round)
    choose_shape(shape::Shape) = choose(shape)
    get_kind(::Type{<:Ring}) = 1
    get_kind(::Type{<:Disc}) = "disc"
    get_kind(::Type{<:Holder}) = true
    get_disc_kind() = get_kind(Disc)
    choose_each(values::Vector{Any}) = Any[choose(value) for value in values]
    call_choose() = choose(Disc(1))
    take_shapes(shapes::Vector{Shape}) = length(shapes)
    push_disc(shapes::Vector{Shape}) = push!(shapes, Disc(1))

    is_changing(disc::Disc) = ismutable(disc)
    is_changing_type() = ismutabletype(Disc)
    is_plain(disc::Disc) = isbits(disc)
    is_shape(disc::Disc) = disc isa Shape
    is_same(disc::Disc, other::Disc) = disc === other
    is_equal(disc::Disc, other::Disc) = disc == other
    is_union(value::Union{Nothing,Disc}) = value === nothing
    get_names() = fieldnames(Disc)
    get_count() = fieldcount(Disc)
    has_size() = hasfield(Disc, :size)
    get_parent() = supertype(Disc)

    hold(disc::Disc) = Holder(disc)
    hold_one() = Holder(Disc(1)).item
    print_one(disc::Disc) = string(disc)
    make_reader(disc::Disc) = () -> disc.size
    read_exact(value::V) where {V <: Shape} = value.size
    call_exact() = read_exact(Disc(1))
    call_number() = read_one(1)
    read_one(number::Int) = number + 1
    """

# The fields that `Disc` can have. An edit of its type gives a field the next one of its types.
const DISC_FIELDS = ["size" => ["Int", "Float64", "Any"], "name" => ["String", "Symbol"], "is_full" => ["Bool"], "ring" => ["Ring", "Shape", "Any"], "parts" => ["Vector{Int}", "Vector{Shape}"], "item" => ["T", "Vector{T}"]]
const DISC_SUPERTYPES = ["", " <: Shape", " <: Round"]
const DISC_PARAMETERS = ["", "{T}", "{T <: Number}", "{T, S}"]
const DISC_CONSTRUCTORS = ["", "    Disc() = new()\n", "    Disc(size::Int) = new(size)\n"]

# The ways to change `Disc`. One of them makes the name a function in place of a type, or a type again. The last two change the methods around it: a new method takes
# a `Disc`, or it goes away.
const DISC_CHANGES = (:is_type, :first_field, :middle_field, :last_field, :field_type, :no_field, :field_order, :supertype, :parameters, :is_mutable, :constructor, :method)
const DISC_METHODS = ["", "choose(disc::Disc) = disc", "read_one(disc::Disc) = disc", "read_open(disc::Disc) = 1", "get_kind(::Type{<:Round}) = :round", "get_kind(::Type{Disc}) = 3", "choose(disc::Disc) = disc\nread_one(disc::Disc) = 1"]

"The definition of a struct `Disc` in parts, or of two functions with this name."
mutable struct DiscForm
    fields::Vector{Pair{String,Int}}         # the name of a field and the number of its type
    supertype::String
    parameters::String
    is_mutable::Bool
    constructor::String
    methods::String
    is_type::Bool
end

function write_disc(form)
    form.is_type || return "Disc() = Ring(1)\nDisc(size::Int) = Ring(size)\n$(form.methods)\n"
    types = Dict(DISC_FIELDS)
    fields = join("    $name::$(types[name][place])\n" for (name, place) in form.fields)
    return "$(form.is_mutable ? "mutable " : "")struct Disc$(form.parameters)$(form.supertype)\n$fields$(form.constructor)end\n$(form.methods)\n"
end

"Change a struct in one of the ways of `DISC_CHANGES`. Return whether it has another definition."
function change_disc!(random, form, change)
    last_text = write_disc(form)
    (; fields) = form
    missing_names = setdiff(map(first, DISC_FIELDS), map(first, fields), isempty(form.parameters) ? ["item"] : String[])
    if change in (:first_field, :middle_field, :last_field)
        isempty(missing_names) && return false
        change == :middle_field && length(fields) < 2 && return false
        place = change == :first_field ? 1 : change == :last_field ? length(fields) + 1 : rand(random, 2:length(fields))
        insert!(fields, place, rand(random, missing_names) => 1)
    elseif change == :field_type
        isempty(fields) && return false
        place = rand(random, eachindex(fields))
        name, type = fields[place]
        fields[place] = name => mod1(type + 1, length(Dict(DISC_FIELDS)[name]))
    elseif change == :no_field
        isempty(fields) || deleteat!(fields, rand(random, eachindex(fields)))
    elseif change == :field_order
        form.fields = shuffle(random, fields)
    elseif change == :supertype
        form.supertype = rand(random, DISC_SUPERTYPES)
    elseif change == :parameters
        form.parameters = rand(random, DISC_PARAMETERS)
        isempty(form.parameters) && filter!(field -> first(field) != "item", fields)
    elseif change == :is_type
        form.is_type = !form.is_type
    elseif change == :is_mutable
        form.is_mutable = !form.is_mutable
    elseif change == :constructor
        form.constructor = rand(random, DISC_CONSTRUCTORS)
    else
        form.methods = rand(random, DISC_METHODS)
    end
    return write_disc(form) != last_text
end

"""
Make random edits of the struct `Disc`. Each one changes one part of its definition, or a method that takes it. After each edit, compare each answer and its record with those of an empty program. Return how many
answers were compared, how many edits gave a difference, and for each way how many edits took it.
"""
function compare_struct_edits(random, edit_count)
    form = DiscForm(["size" => 1], " <: Shape", "", false, "", "", true)
    make_known() = Giulia.Program(Dict{String,Giulia.Definition}(get_slot(definition) => definition for definition in read_definitions(DISC_USES * write_disc(form))))
    questions, answers, different = Giulia.Questions(), 0, 0
    counts = Dict(change => 0 for change in DISC_CHANGES)
    set_copy_limit!(questions, "")
    Giulia.set_program!(questions, make_known())
    compare_answers(questions, "")
    edits = 0
    while edits < edit_count
        last_text, change = write_disc(form), rand(random, DISC_CHANGES)
        change_disc!(random, form, change) || continue
        edits += 1
        counts[change] += 1
        Giulia.set_program!(questions, make_known())
        compared = compare_answers(questions, "")
        compared.different == 0 || println("The last edit is from\n", last_text, "\nto\n", write_disc(form))
        answers += compared.answers
        different += compared.different
    end
    free_questions!(questions)
    return (; answers, different, counts...)
end
