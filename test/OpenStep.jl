# The check of the fact "exact types": the machine code of a function has a step for an open type exactly when the fact says so.

load_helpers("LanguageRun")

"""
The steps in the machine code of a function whose cost depends on a type that only the run knows: a call that selects its method, a value that gets a
box, a tuple whose count only the run knows, a field that the run finds by its name, a question about the fields of a type or about the type itself, a value that the run changes for a place with a type, and a question to the run about a type or about the parts of a tuple. A value that the code throws, and one that a `with` gives a scoped value of an
exact type, is in a box each time, so this box is no such step. A path that ends in a fault has none. The slots of a method with default values also name the calls of these values, and the code of the
method does not make them.
"""
function list_open_steps(program, slot)
    code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
    slots = program.names.texts[code.slots]
    used = unique(parse(Int, found[1]) for found in eachmatch(r"\$(\d+)", code.text))
    steps = filter(startswith("select "), slots[used.+1])                # the first slot has the number 0
    # The last label before a place names its block. In these blocks the code makes the value that a fault shows.
    labels = collect(eachmatch(r"^\w+:$"m, code.text))
    ends_in_fault(offset) = (place = searchsortedlast(labels, offset; by = label -> label isa Int ? label : label.offset);
                             place > 0 && occursin(r"^(no_part|no_field|wrong|fits_not)\d+:", labels[place].match))
    questions = eachmatch(r"call \S+ @(has_method|is_same_value|compute_open_object_id|find_entry|make_tuple|collect_tuple|collect_list|collect_names|find_part|holds_value|take_part|take_named_part|find_field|read_field|write_field|take_called_field|take_field_at|write_called_field|ask_fields|list_field_names|ask_type|convert_value)\b", code.text)
    # `ismutable` and `isbits` ask about the type of a value.
    for question in (Compiler.ASK_HAS_IDENTITY, Compiler.ASK_IS_BITS)
        occursin("call i64 @describe_value(ptr %table, i64 $question, ", code.text) && push!(steps, "a question about the type of a value")
    end
    # `fieldnames(Label)` and `nameof(Label)` ask the run for the names of now, but the compiler knows the type: its slot is in the two lines before the call.
    known_type = r"(%\w+) = getelementptr ptr, ptr %table, i64 \$(\d+)\n  (%\w+) = load ptr, ptr \1\n  %\w+ = call (?:ptr @list_field_names\(ptr %table, i64 \$\d+|i64 @ask_type\(ptr %table, i64 [12]), ptr \3,"
    known_calls = [found.offset + first(findfirst("call", found.match)) - 1 for found in eachmatch(known_type, code.text) if startswith(slots[parse(Int, found[2])+1], Compiler.TYPE_SLOT_START)]
    # `subtypes(T)` gives the run the type only when the compiler does not know it.
    append!(steps, (found.match for found in eachmatch(r"call ptr @list_types\(ptr %table, i64 \$\d+, ptr %", code.text)))
    append!(steps, (found.match for found in questions if !ends_in_fault(found.offset) && !(found.offset in known_calls)))
    for found in eachmatch(r"(%\w+) = call ptr @make_object\(ptr %table, i64 \$(\d+)", code.text)
        # The rest of the function that makes the box: the text also has the copies of small functions, and each one has its own values.
        rest = first(eachsplit(SubString(code.text, found.offset), "\n}"))
        occursin(Regex("@throw\\(ptr %table, ptr $(found[1])\\b"), rest) && continue
        given = match(Regex("@set_scoped_value\\(ptr %table, i64 \\\$(\\d+), ptr $(found[1])\\)"), rest)
        given === nothing || is_open_result(program, slots[parse(Int, given[1])+1]) || continue
        type_slot = slots[parse(Int, found[2])+1]
        ends_in_fault(found.offset) && continue
        type_slot in Compiler.TYPE_SLOT_START .* ("Tuple", "NamedTuple") && (push!(steps, "a box of a tuple"); continue)
        type = Compiler.get_number!(program.names, chopprefix(type_slot, Compiler.TYPE_SLOT_START))
        Compiler.needs_box(program, type) && push!(steps, "a box of $type_slot")
    end
    return steps
end

"Whether the function in a slot gives a value of an open type."
function is_open_result(program, slot)
    answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot))
    return Compiler.is_open_type(program, answer.result_type)
end

"""
What the code of a function with a code says about its fact "exact types": `:exact` for a function with this fact, `:open` for one whose own body has the
step that is the cause, `nothing` for each other one, and whether the code agrees.
"""
function check_exact_types(program, slot)
    get_answer(program, Compiler.ASK_CODE, slot) == "" && return nothing, true
    summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    summary.values[Compiler.FACT_EXACT_TYPES] == Compiler.FACT_YES && return :exact, isempty(list_open_steps(program, slot))
    cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_EXACT_TYPES])
    cause.kind in (Compiler.STEP_SELECT, Compiler.STEP_BOX, Compiler.STEP_OPEN_USE) || return nothing, true
    # The code can know a value that the facts do not know, such as `UInt64(127)`, and its box is then a constant.
    is_constant = cause.kind == Compiler.STEP_BOX && contains(Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot)).text, r"^@b\$0_"m)
    return :open, is_constant || !isempty(list_open_steps(program, slot))
end
