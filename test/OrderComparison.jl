# The random comparison of the order of the definitions. Four branches get the definitions of one random program in four orders, and each branch gives its things other long
# numbers. At the end, the four branches must have the same program, the same errors, the same facts, the same code and the same outcome of each test, and stock Julia gives these
# outcomes too. Then each branch gets one more edit: the functions that compile again are those whose code changed, and the tests that run are those whose record has a changed key.

load_helpers("InstanceUse", "LanguageComparison", "LanguageRun", "LanguageText", "NewServerUse", "RandomEdit", "RandomLanguageProgram", "ServerUse", "SystemComparison")

"""
A program whose definitions enter a branch in some order. `definitions` has the text of each one, in an order that stock Julia can run, and `slots` the slot of each one. `tests` has the
outcome, the exception and the reason that stock Julia gives for each test that it can run. A program of the whole language has its module of stock Julia.
"""
struct OrderedProgram
    definitions::Vector{String}
    slots::Vector{String}
    tests::Dict{String,NTuple{3,String}}
    program_module::Union{Nothing,Module}
end

"The definitions of a text, each one with its slot."
function read_ordered_definitions(text)
    reading = read_text(text)
    isempty(reading.error_lines) || error("the random program has an error: $(first(reading.error_messages))\n$text")
    texts = [Compiler.get_read_definition_text(reading, index) for index in eachindex(reading.definitions)]
    return texts, [reading.names.texts[definition.slot] for definition in reading.definitions]
end

const ORDER_ARGUMENTS = ("", "héllo")

# The signs of stock Julia that the language writes with a number.
const NUMBERED_SIGNS = Dict("\\a" => "\\x07", "\\b" => "\\x08", "\\v" => "\\x0b", "\\f" => "\\x0c", "\\e" => "\\x1b")

"The text of a value in the form of the language."
write_text_literal(value) = replace(repr(value), r"\\." => sign -> get(NUMBERED_SIGNS, sign, sign))

"""
A random program of the whole language with a test for each call of its `run_<k>`, one edit of it, and the program after the edit. A test compares the text of the call with the one that
stock Julia gave before the edit, and with "" when the call stopped there.
"""
function make_language_order(random)
    text, runs = make_language_program(random; struct_count = rand(random, 0:3), function_count = rand(random, 2:5), can_write_constants = true)
    program_module = define_in_julia(text; known = TEXT_MODULE, is_interpreted = true)
    tests = Dict{String,Tuple{String,String,String}}()
    for run in runs, (place, argument) in enumerate(ORDER_ARGUMENTS)
        outcome, answer, _ = run_in_julia(program_module, run, argument)
        # A text of a program can not have the character 0.
        outcome == Giulia.stack_full || contains(answer, '\0') || (tests["test_$(run)_$place()"] = (run, argument, outcome == Giulia.passed ? answer : ""))
    end
    function describe_test((run, argument, answer), program_module)
        outcome, found, exception = run_in_julia(program_module, run, argument)
        outcome == Giulia.passed && return found == answer ? "passed" : "failed", "", ""
        return outcome == Giulia.stack_full ? "stack full" : "stopped", exception, found
    end
    outcomes(program_module) = Dict(test => describe_test(call, program_module) for (test, call) in tests)
    test_texts = ["function $test\n    return $run($(repr(argument))) == $(write_text_literal(answer))\nend" for (test, (run, argument, answer)) in sort!(collect(tests); by = first)]
    definitions, slots = read_ordered_definitions(join([text; test_texts], "\n\n"))
    before = OrderedProgram(definitions, slots, outcomes(program_module), program_module)
    place, edit = make_language_edit(random, before, text)
    changed_module = define_in_julia(replace(text, definitions[place] => edit; count = 1); known = TEXT_MODULE, is_interpreted = true)
    return before, edit, OrderedProgram([index == place ? edit : other for (index, other) in enumerate(definitions)], slots, outcomes(changed_module), changed_module)
end

"""
The place of a function in a program that stands in the text for stock Julia as it is, and another text for it: one with a comment, which changes no code, one with a call that does nothing, or one with a wrong value or a name that is
missing. No such edit makes a loop without an end. When the program has computed constants, half of the edits change the value of one or more of them.
"""
function make_language_edit(random, program::OrderedProgram, whole_text)
    # A function inside of a struct has another text there.
    # With an error in a function that a constant needs, stock Julia can not load the program.
    places = [place for (place, text) in enumerate(program.definitions) if startswith(text, "function") && !contains(text, CONSTANT_FUNCTION_HEAD) && occursin("$text\n", whole_text) &&
              make_wrong_text(random, text) !== nothing]
    # A program has many functions that only convert a value or make a text from it, and no test needs most of them.
    main_places = filter(place -> !startswith(program.slots[place], r"describe|as_"), places)
    constant_edits = [(place, make_constant_edit(text)) for (place, text) in enumerate(program.definitions) if make_constant_edit(text) !== nothing]
    isempty(constant_edits) || rand(random) < 0.5 || return rand(random, constant_edits)
    place = rand(random, isempty(main_places) || rand(random) < 0.2 ? places : main_places)
    text = program.definitions[place]
    choice = rand(random)
    # The result of `run_<k>` is a text in each program.
    choice < 0.4 && return place, startswith(program.slots[place], "run_") ? replace(make_wrong_text(random, text), r"(?<=return )\d" => s"\"\0\"") : make_wrong_text(random, text)
    return place, replace(text, r"^function [^\n]*\n" => head -> head * (choice < 0.6 ? "    # An edit.\n" : "    print(\"\")\n"))
end

"""
A random program in which some definitions have errors, one edit of it, and the program after the edit. It has functions that call themselves through others with and without a written type,
names that are missing, and methods without a winner. Stock Julia runs the tests that the errors do not block.
"""
function make_faulty_order(random)
    program = make_program(make_tested_program(random; operation_chance = OPERATION_CHANCE, print_chance = PRINT_CHANCE))
    for _ in 1:rand(random, 0:12)
        merge!(program.definitions, make_program(make_readable_definition(random, program)).definitions)
    end
    rand(random) < 0.3 && merge!(program.definitions, make_program(make_circle(random)).definitions)
    rand(random) < 0.3 && merge!(program.definitions, make_program(make_constant_circle(random)).definitions)
    before = make_ordered_program(program)
    edits = [make_readable_definition(random, program) for _ in 1:20]
    # Most edits change a definition that the program has, because a test can reach it.
    known = filter(edit -> any(((slot, definition),) -> haskey(program.definitions, slot) && program.definitions[slot].text != definition.text, make_program(edit).definitions), edits)
    edit = first(isempty(known) || rand(random) < 0.2 ? edits : known)
    merge!(program.definitions, make_program(edit).definitions)
    return before, edit, make_ordered_program(program)
end

"A random definition for a program, without the errors that the reader finds."
function make_readable_definition(random, program)
    while true
        text = make_random_definition(random, program; operation_chance = OPERATION_CHANCE)
        isempty(read_text(text).error_lines) && return text
    end
end

"The program of the faulty kind for some definitions, with the outcomes of stock Julia."
function make_ordered_program(program)
    checks = check_program(program)
    tests = sort!([slot for (slot, definition) in program.definitions if is_test(definition) && is_valid(checks[slot])])
    outcomes = run_tests_in_julia(make_julia_program(program, checks), tests)
    definitions, slots = read_ordered_definitions(join((definition.text for (_, definition) in sort!(collect(program.definitions); by = first)), "\n\n"))
    return OrderedProgram(definitions, slots, Dict(test => (first(outcome), "", "") for (test, outcome) in outcomes), nothing)
end

"Methods that call each other in one circle, each one with an argument of a type of its own or of an open type. Some have a written result type."
function make_circle(random)
    count = rand(random, 2:6)
    get_type(place) = "K$(mod1(place, count))"
    structs = ["struct $(get_type(place))\n    inner::Any\n    next::Union{Nothing,$(get_type(place + 1))}\nend" for place in 1:count]
    methods = map(1:count) do place
        written = rand(random) < 0.2 ? "::Int" : ""
        value = rand(random) < 0.5 ? "item.inner" : "$(get_type(place + rand(random, 1:2)))(1, nothing)"
        "function walk_$(rand(random) < 0.5 ? "all" : mod1(place, 2))(item::$(get_type(place)))$written\n    return walk_$(rand(random) < 0.5 ? "all" : rand(random, 1:2))($value)\nend"
    end
    return join([structs; methods], "\n\n")
end

const ORDER_GROUP = "# group main.gl\n"

"Send an edit that the server must take."
function send_edit(send, arguments...; input = "")
    code, answer = send(arguments...; input)
    code == 0 || error("the edit $(join(arguments, ' ')) was refused: $answer\n$input")
    return answer
end

"The four ways to fill a branch with the definitions of a program. The first one is one step in the order of the text."
fill_in_order(counts, random, send, branch, program) = send_edit(send, "set", branch; input = join(program.definitions, "\n\n") * "\n")

"One step with the definitions in a random order."
fill_in_random_order(counts, random, send, branch, program) = send_edit(send, "set", branch; input = join(shuffle(random, program.definitions), "\n\n") * "\n")

"""
The places of the definitions of a program in a random order for small steps. A type comes before the methods with its name: with such a method alone, the name belongs to a function, and
the store then takes no type with this name.
"""
function shuffle_places(random, program)
    places = shuffle(random, collect(eachindex(program.slots)))
    for place in eachindex(program.slots)
        contains(program.slots[place], '(') && continue
        first_use = findfirst(other -> startswith(program.slots[other], Regex("\\Q$(program.slots[place])\\E[({]")), places)
        old_place = findfirst(==(place), places)
        first_use === nothing || first_use > old_place || insert!(deleteat!(places, old_place), first_use, place)
    end
    return places
end

"One step for each definition in a random order, so most steps have errors in between."
fill_one_by_one(counts, random, send, branch, program) = foreach(place -> send_edit(send, "set", branch; input = program.definitions[place] * "\n"), shuffle_places(random, program))

"""
Steps with some definitions each, in a random order. Some definitions have a wrong text first, and the right one comes later. Then some definitions go away, and the whole text of the
program brings them back: a use of a definition that went away keeps its error until its text comes again.
"""
function fill_in_groups(counts, random, send, branch, program)
    waiting = shuffle_places(random, program)
    wrong = Dict(place => text for place in waiting if rand(random) < 0.2 for text in (make_wrong_text(random, program.definitions[place]),) if text !== nothing)
    steps = [place => get(wrong, place, program.definitions[place]) for place in waiting]
    # The right text of a definition comes at any place after the wrong one.
    for place in filter(in(keys(wrong)), waiting)
        insert!(steps, rand(random, findfirst(==(place), first.(steps)):length(steps)) + 1, place => program.definitions[place])
    end
    while !isempty(steps)
        group = Pair{Int,String}[]
        for _ in 1:rand(random, 1:12)
            # A step has each definition one time.
            (isempty(steps) || first(first(steps)) in first.(group)) && break
            push!(group, popfirst!(steps))
        end
        send_edit(send, "set", branch; input = join(last.(group), "\n\n") * "\n")
    end
    deleted = [slot for slot in program.slots if rand(random) < 0.08 && first(send("delete", branch, slot)) == 0]
    isempty(deleted) || send_whole_text(send, branch, program)
end

"""
Send the whole text of a program again when a use in it still has an old field, and count it as `old_fields`. A use keeps the number of the field that it found, also when a later
definition gives the value another type. `show` then prints the number behind the name, and the text without the number finds the field of the new type.
"""
function renew_old_fields(counts, send, branch, program)
    contains(last(send("show", branch)), r"[₀-₉]") || return
    counts[:old_fields] += 1
    send_whole_text(send, branch, program)
end

"Send the text of a branch as a whole, so the branch has these definitions and no other ones."
send_whole_text(send, branch, program) = send_edit(send, "set", branch, "--whole"; input = ORDER_GROUP * TEXT_FUNCTIONS * "\n" * join(program.definitions, "\n\n") * "\n")

"Another text for the slot of a definition, which mostly gives errors, or `nothing`."
function make_wrong_text(random, text)
    startswith(text, "const") && return replace(text, r"= .*"s => "= $(rand(random, 0:9))")
    startswith(text, r"(mutable )?struct") && return contains(text, "function") ? nothing : replace(text, r"\nend\s*$" => "\n    extra::Int\nend")
    startswith(text, "function") || return nothing
    head = match(r"^function [^\n]*\n", text)
    # The head can go on in the next line, also inside of a text, and an inner method belongs to its struct.
    (head === nothing || Meta.isexpr(Meta.parse("$(head.match)end"; raise = false), (:incomplete, :error)) || occursin(r"\bnew[({]", text)) && return nothing
    return head.match * (rand(random) < 0.5 ? "    return missing_name(1)\nend" : "    return $(rand(random, 0:9))\nend")
end

const FILLS = (fill_in_order, fill_in_random_order, fill_one_by_one, fill_in_groups)

"The names of the things of a store, by their long numbers. A thing that got another name has the last one, and a thing that went away has the name \"\"."
read_thing_names(folder) =
    Dict{String,String}(thing => something(name, "") for (thing, name) in run_store_query(folder, """SELECT things.text, names.text FROM changes JOIN texts AS things ON things.number = thing
        LEFT JOIN texts AS names ON names.number = version WHERE part = ? ORDER BY program""", Giulia.PART_NAME))

# A long number has ten letters. In an answer, the size of the next text can stand right behind it. A text for LLVM has a number with an escape in a text of the program.
const LONG_NUMBER = r"var\"~[0-9a-z]{10}\"|(?:~|\\7E)[0-9a-z]{10}"

"A text with the names of the things in the place of their long numbers."
show_thing_names(names, text) = replace(text, LONG_NUMBER => found -> (number = replace(strip(chopprefix(found, "var"), '"'), "\\7E" => "~"); get(names, number, number)))

"""
The name of a question with the names of the things. A use of a field asks for the code with the number of the field or with only its name, and a program can ask both questions, so the first
one gets a sign.
"""
show_question_name(names, name) = show_thing_names(names, replace(name, r"^field (?=~)" => "field number of "))

# A field of a struct with its size in an answer. The size of a type with parameters differs, and the digits of the number before it can stand in front of it.
const SIZED_FIELD = r"\d+:~[0-9a-z]{10}(?:\{[^\n]*?\})?\.~[0-9a-z]{10}"

"""
An answer with a line for each item of its lists that have the order of the long numbers, so `sort_order_lines` can order them: the fields in the answer about the facts of a method, and the
methods in the answer about a circle of calls.
"""
function split_order_lists(kind, answer)
    if kind == Compiler.ASK_CYCLE_FACTS
        items, rest = String[], answer
        while !isempty(rest)
            size, rest = split(rest, ':'; limit = 2)
            push!(items, split_order_lists(Compiler.ASK_SUMMARY, first(rest, parse(Int, size))))
            rest = chop(rest; head = parse(Int, size), tail = 0)
        end
        return join(items, '\n')
    end
    return split_type_names(replace(answer, SIZED_FIELD => function (found)
        size, field = split(found, ':'; limit = 2)
        return "$(chopsuffix(size, string(ncodeunits(field))))\n$field\n"
    end))
end

"""
An answer with a line for each type that its text for LLVM names, such as `6:type S1`. These names have the order in which the text needs them, which can be that of the members of a union.
"""
function split_type_names(answer)
    parts, rest = SubString{String}[], SubString(answer)
    while (found = match(r"(\d+):type ", rest)) !== nothing
        digits, start = found[1], found.offset + ncodeunits(found[1]) + 1
        # The digits of the name before the size can stand in front of it. Behind the type comes another size.
        ends = [(place, start + parse(Int, digits[place:end])) for place in eachindex(digits)]
        fitting = findlast(((_, stop),) -> stop <= ncodeunits(rest) && isvalid(rest, stop) && occursin(r"^\d+:", SubString(rest, stop)), ends)
        place, stop = fitting === nothing ? (length(digits) + 1, start) : ends[fitting]
        push!(parts, rest[begin:prevind(rest, found.offset + place - 1)], rest[start:prevind(rest, stop)])
        rest = SubString(rest, stop)
    end
    return join([parts; rest], '\n')
end

# The compiler puts the methods of a program into groups by their long numbers, so these answers are other ones in each branch.
const KINDS_OF_GROUPS = (Compiler.ASK_METHOD_GROUPS, Compiler.ASK_GROUP_METHODS, Compiler.ASK_GROUP_CALLS)

"""
Whether the name of a question is from another time: it has the name of a thing in the place of its number, from before the thing came, or it has the number of a thing that went away. The
program does not ask such a question now.
"""
function is_old_question(names, thing_names, name)
    any(found -> found.match in thing_names, eachmatch(r"[\w!]+", replace(name, LONG_NUMBER => ""))) && return true
    return any(found -> get(names, strip(chopprefix(found.match, "var"), '"'), "?") == "", eachmatch(LONG_NUMBER, name))
end

"""
What a store says about the program of a branch, with names in the place of numbers: the text of each definition, the errors and the warnings, what the tests gave, the definitions that use
each one, the facts of some methods, and each answer of the compiler that the store has.
"""
function read_order_state(send, folder, branch, asked_slots)
    code, text = send("show", branch)
    number = parse(Int, match(r"^# program (\d+)", text)[1])
    texts = get_order_texts(text)
    tests = ask_json(send, "test", branch, "--all")
    facts = Dict(slot => last(send("explain", branch, slot, "--facts")) for slot in asked_slots if endswith(slot, ')'))
    shown = Dict(slot => last(send("show", branch, slot)) for slot in asked_slots)
    uses = Dict(slot => describe_uses(send("uses", branch, slot, "--all")) for slot in asked_slots)
    names = read_thing_names(folder)
    thing_names = intersect(Set(values(names)), Set(match(r"^[^({]*", slot).match for slot in keys(texts)))
    answers = Dict((show_question_name(names, name), kind) => show_thing_names(names, split_order_lists(kind, answer)) for ((name, kind), answer) in read_check_answers(folder, number)
                   if !(kind in KINDS_OF_GROUPS || is_old_question(names, thing_names, name)))
    return (; branch, number, texts, tests, facts, shown, uses, answers)
end

"The uses of a thing in the order of the names of the definitions. The answer has the order of the text, which is another one in each branch."
function describe_uses((code, answer))
    code == 0 || return answer
    list_uses(found) = sort!(["$(use["slot"]): $(join(use["lines"], " | "))" for use in found["definitions"]])
    return join(("$(found["thing"]) in\n$(join(list_uses(found), '\n'))" for found in read_json_answer((code, answer))["uses"]), '\n')
end

"The text of each definition of a whole program that `show` printed, by its slot."
function get_order_texts(text)
    definitions, slots = read_ordered_definitions(remove_group_lines(Giulia.remove_head(text)))
    return Dict(zip(slots, definitions))
end

"A text with the members of each union and the methods of each message in the order of their names."
sort_order_names(text) = sort_selection_names(sort_unions(text))

"""
The same for a text for LLVM, without the numbers of the types in the tests of a value. The code tests the members of a union one after the other, and the last one needs no test, so the order
of the members decides which type has more tests.
"""
hide_union_tests(text) = replace(sort_order_names(text), r"(icmp eq i64 %x\d+, )\$\d+" => s"\1")

"""
A text without the types that the compiler takes as an example. It names the first types that it finds, and the search has the order of the long numbers: in the warning about a call without a
winner, in the answer about such a call, and in the step that puts one of the fields with a name into a box. The two methods in the warning are those that fit the types of the example, so
another example can have another pair.
"""
function hide_examples(text)
    text = replace(text, r"\d+:(?=the call )" => "", r"(?<= fits )(?:(?! fits |, and none)[^\n])*(?= for values of the types )" => "", r"(?<=for values of the types ).*?(?=, and none)" => "",
                   r"(?<=write a method for ).*?(?=, or make)" => "")
    return replace(text, r"(?<=puts a value of the type `)[^`]*" => "", BOX_STEP => s"\1")
end

# The step that puts a value into a box, in the answer about the facts of a body: its kind, the target 0, its source, no slot, and the type of the value before the count 0 of its values.
const BOX_STEP = Regex("(2:$(Compiler.STEP_MAKE_BOX)1:01:\\d0:)\\d+:.*?(?=1:0)")

"""
A text about the facts of a method without the way to a cause behind a call with a union. The compiler asks the methods of the members one after the other, in the order of the long numbers,
and the first method with the fact is the cause.
"""
hide_union_causes(text) = replace(text, r"(\"step\": \"[^\"]*Union\{[^\"]*\")\}[^\]]*\]" => s"\1")

"""
The lines of a text, the exact codes of a method in the list of its facts, and the fields that such an entry names, in the order of their texts. A text for LLVM names a type by its place in
the list of its names, as a number behind a dollar sign, so the places go away.
"""
function sort_order_lines(text)
    text = replace(text, r"\$\d+" => "\$")
    text = replace(text, r"\[?\{\"method\": \"[^\"]*\", \"facts\"" => s"\n\0")
    text = replace(text, r"\"fields\": \[[^\]]*\]" => found -> join(sort!(split(chop(found; head = 11, tail = 1), ", ")), ", "))
    return join(sort!([strip(line, ['[', ']', '{', '}', ',', ' ']) for line in split(text, '\n')]), '\n')
end

# The block of a call that selects its method in the run: its numbers, and the texts of the call and of each method that can fit.
const METHOD_BLOCK = r"@f\$0 = constant \{ [^{}]* \} \{ \[\d+ x i64\] \[([^\]]*)\], \[\d+ x i8\] c\"([^\"]*)\\00\" \}"

"""
An answer with the methods in the block of a call in the order of their names. The block has a row for each method, and two methods that are equally exact stand there in the order of the long
numbers. Its last numbers say for each method which other ones it wins against, one bit for each method, and with a mark also against which ones it surely does not win. They become lines
with names. The exact codes of the methods can stand behind them, and each one becomes a line with the name of its method. The numbers before them are the codes and the types of the methods,
and they stay as a sorted list. Each slot that the block names gets a line too. The size of the text goes away, because it changes with the digits of the places behind the dollar signs.
"""
function sort_method_blocks(text)
    contains(text, METHOD_BLOCK) || return text
    text = replace(text, METHOD_BLOCK => function (found)
        block = match(METHOD_BLOCK, found)
        words = chopprefix.(split(block[1], ", "), "i64 ")
        methods = split(sort_order_names(unescape_block_text(block[2])), '\n')[2:end]
        words, codes = split_exact_codes(words, methods)
        width = cld(length(methods), 64)
        relations = parse(Int, first(words)) & Compiler.HIDDEN_WINNER_MARK == 0 ? ["wins against"] : ["wins against", "surely does not win against"]
        rows = reshape(parse.(Int, last(words, width * length(methods) * length(relations))), width, length(methods), length(relations))
        lines = ["$method $relation $(join(sort([other for (index, other) in enumerate(methods) if rows[cld(index, 64), place, side] >> mod(index - 1, 64) & 1 == 1]), " and "))"
                 for (side, relation) in enumerate(relations) for (place, method) in enumerate(methods)]
        return join([lines; codes; join(sort(replace.(words[begin:(end - length(rows))], r"\$\d+" => "\$")), ' ')], '\n')
    end)
    text = replace(text, r"\d+:(?=; the methods that can fit )" => "\n", r"(?<=\))(?=\d+:\w)" => "\n")
    return join(split(text, '\n'; keepempty = false), '\n')
end

"""
The words of the block of a call without the exact codes of its methods, and a line for each exact code. Its words are the place of the method, counted from 0, its entry, and the type of each
type parameter. The last word of the block is the count of these words.
"""
function split_exact_codes(words, methods)
    parse(Int, first(words)) & Compiler.EXACT_CODES_MARK == 0 && return words, String[]
    count = parse(Int, last(words))
    codes = words[(end - count):(end - 1)]
    is_start(index) = !startswith(codes[index], '\$') && startswith(codes[index + 1], '\$') && parse(Int, codes[index]) < length(methods)
    starts = filter(is_start, 1:(count - 1))
    lines = ["$(methods[parse(Int, codes[start]) + 1]) has an exact code $(join(replace.(codes[(start + 1):(stop - 1)], r"\$\d+" => "\$"), ' '))" for (start, stop) in zip(starts, [starts[2:end]; count + 1])]
    return words[begin:(end - count - 1)], sort!(lines)
end

"The text in a constant for LLVM, where a sign that is no letter or digit is a number behind a backslash."
unescape_block_text(text) = replace(text, r"\\[0-9A-F]{2}" => found -> string(Char(parse(UInt8, chop(found; head = 1, tail = 0); base = 16))))

"""
The lines of a text for LLVM without the numbers of its values, when it tests the type of a value. It loads the members of a union in the order of the long numbers, so two members with other forms in
memory give the values other numbers. Its functions and its types have this order too.
"""
function hide_member_places(text)
    contains(text, r"icmp eq i64 %x\d+$"m) || return text
    return join(sort!(split(replace(text, r"%x\d+" => "%x", r"^type .*$"m => "", r"(?<=\))(?=\d+:\w)" => "\n"), '\n')), '\n')
end

# The known differences between two branches, each one with what hides it. All of them come from the order of the long numbers.
const ORDER_CAUSES = (:union_order => hide_union_causes ∘ hide_union_tests, :examples => hide_examples, :list_order => sort_order_lines ∘ sort_method_blocks, :member_order => hide_member_places)

"Compare one text of two branches. A difference that goes away without one of the known causes counts under the last one that it needs."
function compare_order_texts(counts, place, text, expected)
    counts[:compared] += 1
    text == expected && return true
    for (name, hide) in ORDER_CAUSES
        text, expected = hide(text), hide(expected)
        text == expected || continue
        counts[name] += 1
        return true
    end
    # The answer about a call without a winner has the first types for which two methods fit.
    is_example = place isa Tuple && last(place) == Compiler.ASK_SELECTION && startswith(first(place), "select ") && first(split(text, '(')) == first(split(expected, '('))
    counts[:examples] += is_example
    return is_example
end

"What the tests of a branch gave: the outcome of each test that did not pass, with its reason and the functions that ran, the number of those that passed, and the blocked ones."
function describe_order_tests(tests)
    problems = Dict(problem["test"] => (problem["outcome"], sort_order_names(get(problem, "exception", "")), sort_order_names(get(problem, "reason", "")), sort(sort_order_names.(get(problem, "used", String[]))))
                    for problem in tests["problems"])
    return (; passed = tests["passed"], problems, blocked = Dict(test["test"] => test["error_in"] for test in tests["blocked"]))
end

"The part of a text around the first place where another text differs."
function cut_same_part(text, other)
    place = something(findfirst(splat(!=), collect(zip(text, other))), min(length(text), length(other)) + 1)
    return "⋯"^(place > 200) * first(chop(text; head = max(place - 200, 0), tail = 0), 500)
end

"The errors of a definition that has no result type, without those that name a circle of calls, or `nothing` for another definition."
function describe_own_errors(send, branch, slot)
    code, answer = send("show", branch, slot)
    code == 0 && startswith(answer, "{") || return nothing
    definition = read_json_answer((code, answer))
    get(definition, "result", "") === nothing || return nothing
    return sort!([(error["line"], sort_order_names(error["message"])) for error in definition["errors"] if !contains(error["message"], "calls itself")])
end

"""
Compare what two branches say about one program. The known differences count apart, and each other one prints and counts as `different`. `context` says which program and which branch it is.
"""
function compare_order_states(send, counts, context, state, expected)
    # In a program with errors, the way to a circle decides which member has the error, and which one of the functions with an error the answer names.
    function has_same_errors(slot)
        same = describe_own_errors(send, state.branch, slot) == describe_own_errors(send, expected.branch, slot) !== nothing
        counts[:circles] += same
        return same
    end
    function report(place, text, other)
        counts[:different] += 1
        text, other = (foldl((text, (_, hide)) -> hide(text), ORDER_CAUSES; init = text) for text in (text, other))
        println("$context: $place\n$(cut_same_part(text, other))\nthe first branch:\n$(cut_same_part(other, text))\n")
    end
    # A program keeps the answer about the code of a method for exact types also when an edit takes the call away that needed it, and `callers` then names this method.
    function has_old_callers(slot, text, other)
        lists = [(found = match(r"\"callers\": \[(.*?)\]", shown); found === nothing ? [] : split(strip(found[1], '"'), "\", \"")) for shown in (text, other)]
        hide(shown) = replace(shown, r"\"callers\": \[.*?\]" => "")
        has_exact_code(state, caller) = any(((name, _),) -> startswith(name, "$caller where {"), keys(state.answers))
        is_old = hide(text) == hide(other) && all(caller -> has_exact_code(state, caller) && !has_exact_code(expected, caller), setdiff(lists...)) &&
                 all(caller -> has_exact_code(expected, caller) && !has_exact_code(state, caller), setdiff(reverse(lists)...))
        counts[:old_callers] += is_old
        return is_old
    end
    for slot in union(keys(state.texts), keys(expected.texts))
        text, other = get(state.texts, slot, ""), get(expected.texts, slot, "")
        text == other || report("the text of $slot", text, other)
    end
    tests, expected_tests = describe_order_tests(state.tests), describe_order_tests(expected.tests)
    (tests.passed, tests.problems, Set(keys(tests.blocked))) == (expected_tests.passed, expected_tests.problems, Set(keys(expected_tests.blocked))) ||
        report("the tests", string(tests), string(expected_tests))
    counts[:error_in] += count(((test, slot),) -> haskey(expected_tests.blocked, test) && sort_order_names(slot) != sort_order_names(expected_tests.blocked[test]), tests.blocked)
    for name in (:facts, :shown, :uses), slot in keys(getfield(expected, name))
        text, other = getfield(state, name)[slot], getfield(expected, name)[slot]
        # The state has the text of each definition already, and that of a struct has its inner methods in the order in which they came.
        hide(text) = replace(text, r"\"program\": \d+" => "", r"# program \d+" => "", r"\"text\": \"(?:[^\"\\]|\\.)*\"" => "")
        compare_order_texts(counts, slot, hide(text), hide(other)) || name == :shown && has_old_callers(slot, hide(text), hide(other)) || has_same_errors(slot) ||
            report("the $name of $slot", text, other)
    end
    for (key, answer) in expected.answers
        haskey(state.answers, key) || continue
        compare_order_texts(counts, key, state.answers[key], answer) || has_same_errors(first(key)) || report("the answer to the question $key", state.answers[key], answer)
    end
end

"Whether a test of a branch gives what stock Julia gives, `:equal`, `:other`, or `:unknown` when the language has a limit there that Julia does not have."
function compare_with_julia(program::OrderedProgram, tests, name)
    haskey(tests.blocked, name) && return :unknown
    outcome, exception, reason, _ = get(tests.problems, name, ("passed", "", "", String[]))
    expected, expected_exception, expected_reason = program.tests[name]
    if program.program_module === nothing
        return (outcome in ("stack full", "time over") ? "no end" : outcome) == expected ? :equal : :other
    end
    outcome == "stopped" && (startswith(reason, "the run used ") || contains(reason, "not in the language yet") || is_no_winner(reason) || is_missing_operation(program.program_module, reason)) && return :unknown
    # Stock Julia does this write, and the language must end the run there. An edit can give the function another body, without the write.
    if startswith(name, "test_run_constant_write_") && any(contains("KEPT_COUNTS[1] = "), program.definitions)
        return outcome == "stopped" && startswith(reason, "the run changed the value of the constant ") ? :equal : :other
    end
    # A code for exact types can have an error that the method does not have for each type. The run then ends there with the text of this error, and stock Julia with an exception.
    outcome == "stopped" && exception in ("", "MethodError") && contains(reason, r"^the result of .* gives ") && return :unknown
    (outcome in ("time over", "stack full") || expected == "stack full") && return :unknown
    outcome == expected || return :other
    return outcome != "stopped" || exception == expected_exception && startswith(sort_order_names(reason), sort_order_names(expected_reason)) ? :equal : :other
end

"The names and the codes of each kept result of a store, by the number of the text of the code of the test."
function read_kept_records(folder)
    read_words(bytes) = Int.(reinterpret(Int32, collect(codeunits(bytes))))
    records = Dict{Int,Vector{Tuple{Vector{Int},Vector{Int}}}}()
    for (test, slots, codes) in run_store_query(folder, "SELECT runs.test, runs.slots, results.codes FROM runs JOIN results ON results.run = runs.number")
        push!(get!(Vector{Tuple{Vector{Int},Vector{Int}}}, records, test), (read_words(slots), read_words(codes)))
    end
    return records
end

const RECORD_NAMES = Compiler.make_names()
const NAME_QUESTIONS = Dict{String,Tuple{String,Int}}()

"The question whose answer is the key of a name in the record of a test. For a selection by the types in a tuple, it is another one than the name says."
function find_name_question(name)
    return get!(NAME_QUESTIONS, name) do
        number = Compiler.get_number!(RECORD_NAMES, name)
        return Compiler.get_text(RECORD_NAMES, Compiler.get_key_name(RECORD_NAMES, number)), Compiler.get_key_kind(RECORD_NAMES, number)
    end
end

"""
Whether one of the records holds in a program after an edit: each name that ran has the key of the record. `answers` has the answers of the program, and `texts` the texts of the store. The
server also computes the key of a selection or of a field that no stored answer has. Such a key stays the same when the edit has no type and no method of this function, and in the other
cases the answer is `missing`. `edited` has the name of the function with the edit, or "" for a type.
"""
function holds_record(texts, answers, records, edited)
    function holds_key(name, key)
        haskey(answers, find_name_question(name)) && return first(answers[find_name_question(name)]) == key
        return edited != "" && !contains(name, edited) ? true : missing
    end
    return any(((names, codes),) -> all(((name, key),) -> holds_key(texts[name], key), zip(names, codes[2:end])), records)
end

read_store_texts(folder) = Dict{Int,String}(number => text for (number, text) in run_store_query(folder, "SELECT number, text FROM texts"))
read_code_rows(folder) = Dict{Int,Tuple{Int,Int}}(answer => (size, hash) for (answer, size, hash) in run_store_query(folder, "SELECT answer, size, hash FROM code"))
read_branch_number(send, branch) = parse(Int, match(r"^# program (\d+)", last(send("show", branch)))[1])

"""
Make one more edit in a branch, and check what it computes again. Return whether the store took it. A function compiles again when its text for LLVM is a new one, and `same_code` counts
those whose machine code stays the same. The tests that run are exactly those for which no result holds that the store had before the edit.
"""
function check_order_edit(counts, context, send, folder, branch, edit)
    function report(text)
        counts[:different] += 1
        println("$context: $text")
    end
    before, code_before, records = read_numbered_answers(folder, read_branch_number(send, branch)), read_code_rows(folder), read_kept_records(folder)
    code, answer = send("set", branch; input = edit * "\n")
    code == 0 || return false
    counts[:edits] += 1
    tests = read_json_answer((code, answer))["tests"]
    after, code_after, texts = read_numbered_answers(folder, read_branch_number(send, branch)), read_code_rows(folder), read_store_texts(folder)
    made = setdiff(keys(code_after), keys(code_before))
    tests["compiled_count"] == length(made) || report("the edit says that it compiled $(tests["compiled_count"]) functions, and the store has $(length(made)) new ones")
    counts[:compiled] += length(made)
    for (key, (number, _)) in after
        number in made && haskey(before, key) && (counts[:same_code] += get(code_before, first(before[key]), nothing) == code_after[number])
    end
    blocked = Set(test["test"] for test in read_json_answer(send("test", branch, "--all"))["blocked"])
    names = read_thing_names(folder)
    code_numbers = Dict(show_thing_names(names, name) => number for ((name, kind), (number, _)) in after if kind == Compiler.ASK_CODE)
    # An edit has one definition. The name of a function stands in a slot as its long number, or as its text when it is a function of the language.
    _, slots = read_ordered_definitions(edit)
    name = contains(first(slots), '(') ? match(r"^[^({]*", first(slots)).match : ""
    edited = something(findfirst(==(name), filter(((thing, _),) -> any(((other, _),) -> startswith(other, thing), keys(after)), names)), name)
    holds = [holds_record(texts, after, get(records, get(code_numbers, slot, 0), []), edited) for slot in keys(get_order_texts(last(send("show", branch))))
             if startswith(slot, "test_") && endswith(slot, "()") && !(slot in blocked)]
    waiting_count, unsure_count = count(isequal(false), holds), count(ismissing, holds)
    waiting_count <= tests["ran_count"] <= waiting_count + unsure_count ||
        report("the edit ran $(tests["ran_count"]) tests, and $waiting_count tests have no result that holds, with $unsure_count unsure ones, after the edit\n$edit")
    counts[:ran] += tests["ran_count"]
    counts[:unsure] += unsure_count
    return true
end

"Compare each test of a branch with stock Julia."
function compare_order_tests(counts, context, program::OrderedProgram, state)
    tests = describe_order_tests(state.tests)
    for name in sort!(collect(keys(program.tests)))
        counts[:outcomes] += 1
        result = compare_with_julia(program, tests, name)
        counts[:unknown] += result == :unknown
        result == :other || continue
        counts[:different] += 1
        println("$context: the test $name gives $(get(tests.problems, name, "passed")), and stock Julia $(program.tests[name]), in the program:\n$(join(program.definitions, "\n\n"))\n")
    end
end

"""
Fill four branches with `count` random programs in four orders, compare them, and make one more edit in each one. Then a new branch gets the text after the edit in one step. `error_in`,
`union_order`, `list_order` and `member_order` count known differences, which come from the order of the long numbers. These
numbers come from `random` too, so a round has the same differences each time.
"""
function compare_orders(random, count)
    counts = Dict(name => 0 for name in (:programs, :faulty, :with_errors, :definitions, :compared, :outcomes, :unknown, :union_order, :list_order, :member_order, :examples, :error_in, :circles, :old_fields, :old_callers, :edits, :refused, :compiled, :same_code, :ran, :unsure, :different))
    mktempdir() do folder
        with_new_server(folder; seed = rand(copy(random), 1:1_000_000)) do send
            send_edit(send, "branch", "texts", "main")
            send_edit(send, "set", "texts"; input = ORDER_GROUP * TEXT_FUNCTIONS)
            for index in 1:count
                compare_program_orders(counts, random, send, folder, "program $index", "p$(index)_")
            end
        end
    end
    return counts
end

"Compare the four orders of one random program, and its edit."
function compare_program_orders(counts, random, send, folder, context, branch_start)
    before, edit, after = rand(random, Bool) ? make_language_order(random) : make_faulty_order(random)
    counts[:programs] += 1
    counts[:faulty] += before.program_module === nothing
    counts[:definitions] += length(before.definitions)
    function read_filled_state(fill, branch, program, asked)
        send_edit(send, "branch", branch, "texts")
        fill(counts, random, send, branch, program)
        renew_old_fields(counts, send, branch, program)
        return read_order_state(send, folder, branch, asked)
    end
    branches = ["$branch_start$fill" for fill in FILLS]
    asked = rand(random, before.slots, 4)
    states = [read_filled_state(fill, branch, before, asked) for (fill, branch) in zip(FILLS, branches)]
    for (fill, state) in zip(FILLS[2:end], states[2:end])
        compare_order_states(send, counts, "$context, $fill", state, first(states))
    end
    counts[:with_errors] += !isempty(first(states).tests["blocked"])
    compare_order_tests(counts, context, before, first(states))
    taken = [check_order_edit(counts, "$context, the edit after $fill", send, folder, branch, edit) for (fill, branch) in zip(FILLS, branches)]
    if any(taken) != all(taken)
        counts[:different] += 1
        println("$context: only some branches took the edit, $(join(taken, ", ")):\n$edit\n")
    end
    counts[:refused] += !any(taken)
    if all(taken)
        asked = rand(random, after.slots, 4)
        expected = read_filled_state(fill_in_order, branch_start * "after", after, asked)
        push!(branches, branch_start * "after")
        for (fill, branch) in zip(FILLS, branches)
            renew_old_fields(counts, send, branch, after)
            compare_order_states(send, counts, "$context, the edit after $fill", read_order_state(send, folder, branch, asked), expected)
        end
        compare_order_tests(counts, "$context after the edit", after, expected)
    end
    foreach(branch -> send_edit(send, "delete-branch", branch), branches)
end
