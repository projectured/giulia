# The questions of the compiler about a program, and its answers as checks.

"""
The program `known` in the memory of the compiler: its questions are `program`, and its things are `bound`. `before` is the program that the
compiler had before, and `changed_things` are the things that have another part in one of the two. A report goes from one to the other some times, and
`change_count` counts it: each time costs as much as an edit, so their number must not depend on the number of the functions.
The compiler lists each question that got another answer since it had the program `listed`.
Each edit uses more memory. When the questions use more than `size_limit` bytes, they start again.
"""
mutable struct Questions
    known::Program
    size_limit::Int
    change_count::Int
    bound::Compiler.BoundProgram
    program::Compiler.Program
    before::Program
    changed_things::Set{String}
    listed::Program
    Questions(::Nothing) = new(Program(Dict{String,Definition}()), typemax(Int), 0)       # the questions of no program
end

Questions() = restart!(Questions(nothing))

"""
Forget all that the compiler knows. Each use of the questions holds `COMPILER_LOCK` and keeps no value of their memory after this call, so the memory
of the old questions goes back to the system here.
"""
function restart!(questions::Questions)
    old_region = isdefined(questions, :program) ? CompilerMemory.get_region(questions.program) : nothing
    questions.known = questions.before = questions.listed = Program(Dict{String,Definition}())
    questions.changed_things = Set()
    questions.size_limit = typemax(Int)
    questions.program = make_program_with_settings()
    questions.bound = Compiler.make_bound_program(questions.program)
    old_region === nothing || CompilerMemory.free_memory!(old_region)
    return questions
end

# The variable `GIULIA_SETTINGS` of the environment has the settings of the compiler, such as `copy limit=0`. A `,` is between two.
function make_program_with_settings()
    program = Compiler.make_marked_program()
    for setting in eachsplit(get(ENV, "GIULIA_SETTINGS", ""), ','; keepempty = false)
        name, value = split(setting, '=')
        Compiler.set_input!(program, Compiler.ASK_SETTING, Compiler.get_number!(program.names, String(name)), String(value))
    end
    return program
end

get_used_size(questions::Questions) = CompilerMemory.get_used_size(CompilerMemory.get_region(questions.program))

# What is in the memory of the first check stays, and what the edits add is for the most part not used again. The room for the edits is a quarter of
# the first check and 256 MB: with the program of the compiler, whose first check takes about 1.4 GB, a new start costs less than the memory.
set_size_limit!(questions::Questions) = questions.size_limit == typemax(Int) && (questions.size_limit = 5 * get_used_size(questions) ÷ 4 + 1 << 28)

# The programs of the chain then give their definitions again.
limit_size!(questions::Questions) = get_used_size(questions) > questions.size_limit && restart!(questions)

"Give the compiler another program, and find the answers about it. After a fault, the compiler starts again, because its things can be wrong."
function use_program!(questions::Questions, program::Program)
    questions.known === program && return questions
    try
        set_program!(questions, program)
        Compiler.update_program!(questions.program)
    catch
        restart!(questions)
        rethrow()
    end
    return questions
end

"Give the compiler another program."
function set_program!(questions::Questions, new::Program)
    (; known, bound, program) = questions
    if isempty(known.contents) && isempty(new.contents)
        change(slot, text) = Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        foreach(slot -> change(slot, ""), setdiff(keys(known.definitions), keys(new.definitions)))
        get_text(definitions, slot) = haskey(definitions, slot) ? definitions[slot].text : ""
        foreach(((slot, definition),) -> definition.text == get_text(known.definitions, slot) || change(slot, definition.text), new.definitions)
        return set_known!(questions, new, Set{String}())
    end
    things = questions.before === new ? questions.changed_things : find_changed_things(known, new)
    # The long number of a method can be that of a field in the other program. So the things without a definition lose the old one first.
    foreach(is_empty -> foreach(thing -> set_thing!(bound, new, thing), filter(thing -> haskey(new.contents, thing) != is_empty, things)), (true, false))
    return set_known!(questions, new, things)
end

"Say that the compiler has another program now, and which things have another part in it."
function set_known!(questions::Questions, new::Program, changed_things::Set{String})
    questions.before, questions.known, questions.changed_things = questions.known, new, changed_things
    questions.change_count += 1
    return questions
end

"Give a thing in the memory of the compiler the parts that it has in a program."
set_thing!(bound::Compiler.BoundProgram, program::Program, thing::String) =
    Compiler.set_thing!(bound, thing, get(program.names, thing, ""), get(program.places, thing, ""), haskey(program.contents, thing) ? program.contents[thing].text : "",
                        get(program.short_numbers, thing, ""), get_side_parts(program, thing)...)

function get_question(questions::Questions, kind::Int, slot::String)
    (; program) = questions
    return program.questions[Compiler.get_question!(program, kind, Compiler.get_number!(program.names, slot))]
end

"""
The slots where another answer or another definition can be than in the program `previous`, also when no definition is there now; or `nothing` when
the compiler does not know. The next call counts from the program that the compiler has now.
"""
function find_answered_slots!(questions::Questions, previous::Program)
    (; program) = questions
    slots = nothing
    if questions.listed === previous
        kinds = (Compiler.ASK_SOURCE, Compiler.ASK_LAYOUT, Compiler.ASK_FUNCTION, Compiler.ASK_CODE)
        names = Set(question.name for question in program.questions[program.answered] if question.kind in kinds)
        slots = [program.names.texts[name] for name in names]
        # A computed constant has the errors of its method.
        is_constant(name) = Compiler.has_slot_start(program.names, name, Compiler.CONSTANT_SLOT_START)
        append!(slots, (program.names.texts[Compiler.get_constant_name(program, name)] for name in names if is_constant(name)))
    end
    empty!(program.answered)
    Compiler.empty_asked!(program)
    questions.listed = questions.known
    return slots
end

is_function_slot(slot::String) = endswith(slot, ')') || is_exact_slot(slot)

"The kind and the slot of the question about the definition in a slot. The answer about a computed constant is that about its method."
function find_answer_kind(questions::Questions, slot::String)
    is_function_slot(slot) && return Compiler.ASK_FUNCTION, slot
    (; program) = questions
    number = Compiler.get_number!(program.names, slot)
    Compiler.find_answer!(program, Compiler.get_question!(program, Compiler.ASK_TREE, number))
    code_slot = Compiler.find_code_slot(program, number)
    return code_slot == number ? (Compiler.ASK_LAYOUT, slot) : (Compiler.ASK_FUNCTION, program.names.texts[code_slot])
end

get_answer_question(questions::Questions, slot::String) = get_question(questions, find_answer_kind(questions, slot)...)
get_answer_text(questions::Questions, slot::String) = questions.program.answers.texts[get_answer_question(questions, slot).answer]

find_name(questions::Questions, name::Int) = name == 0 ? nothing : questions.program.names.texts[name]

"""
Errors with their lines. The names in a message without a long number are those that a person reads, so its lists get their order here. `show_names` gives it to each other message.
"""
function make_code_errors(program, lines, messages)
    return map(lines, messages) do line, message
        occursin(Char(Compiler.THING_MARK), message) && return CodeError(line, message)
        shown = Compiler.write_circle_lists(program, message)
        while !Compiler.has_each_answer!(program)
            shown = Compiler.write_circle_lists(program, message)
        end
        return CodeError(line, Compiler.show_lists(shown))
    end
end

"""
The answer about the definition in a slot, as a check. An abstract type has the check of a struct, and so has a constant, which has an answer only
when it is computed, a set of restrictions, a name for a type or a scoped value.
"""
function make_check(questions::Questions, slot::String)
    (; program) = questions
    definition = questions.known.definitions[slot]
    definition isa ConstantDefinition && isempty(get_answer_text(questions, slot)) && return StructCheck([], [], nothing)
    number = Compiler.get_number!(program.names, slot)
    answer = read_answer(questions, slot)
    errors = make_code_errors(program, Compiler.find_lines(program, number, answer.error_nodes), answer.error_messages)
    obstacles = program.names.texts[Compiler.list_obstacle_definitions(program, answer.obstacles)]
    if !(definition isa FunctionDefinition)
        kind, code_slot = find_answer_kind(questions, slot)
        return StructCheck(errors, obstacles, kind == Compiler.ASK_FUNCTION ? code_slot : nothing)
    end
    called_slots = [program.names.texts[name] for name in answer.called_slots]
    warnings = make_code_errors(program, Compiler.find_lines(program, number, answer.warning_nodes), answer.warning_messages)
    value_slots = [program.names.texts[name] for name in answer.value_slots]
    has_body = isempty(definition.keywords)
    body_slot = has_body ? nothing : program.names.texts[Compiler.get_body_slot(program.names, number, Compiler.list_keywords(Compiler.ask_tree(program, number)))]
    return FunctionCheck(find_name(questions, answer.result_type), called_slots, errors, obstacles, warnings, value_slots, slot, has_body, body_slot)
end

function read_answer(questions::Questions, slot::String)
    (; program) = questions
    return first(find_answer_kind(questions, slot)) == Compiler.ASK_FUNCTION ? Compiler.read_function_answer(program, get_answer_text(questions, slot)) :
           Compiler.ask_layout(program, Compiler.get_number!(program.names, slot))
end

"The slots of the functions for the memory of C, such as `unsafe_load`. Each one counts as a C function without the pure declaration."
const MEMORY_SLOTS = split(Compiler.FIXED_NAMES)[Compiler.NAME_UNSAFE_LOAD:Compiler.NAME_UNSAFE_STRING]

is_c_slot(slot::String) = startswith(slot, Compiler.C_SLOT_START) || slot in MEMORY_SLOTS
is_type_slot(slot::String) = startswith(slot, Compiler.TYPE_SLOT_START)

"""
The name of now that Julia prints of the type of each slot `type X` among some slots of a program. The caller holds the lock of the compiler.
"""
find_type_names(program::Compiler.Program, slots) =
    Dict{String,String}(slot => Compiler.get_shown_type_name(program, Compiler.get_number!(program.names, chopprefix(slot, Compiler.TYPE_SLOT_START)))
                        for slot in filter(is_type_slot, collect(String, slots)))

"""
The names that a run process needs to find a field by its name, each with its number in the request: the name of now of the field of each slot
`field X`, and with the number `-n` the names of the fields of the type with the slot number `n`, or of the types that the run makes with the block `forms Box` of this
number. A run without a slot `field X` needs none. The
caller holds the lock of the compiler.
"""
function find_field_names(program::Compiler.Program, slot_numbers::Dict{String,Int})
    field_slots = filter(startswith(Compiler.FIELD_SLOT_START), collect(keys(slot_numbers)))
    isempty(field_slots) && return Pair{Int,String}[]
    get_name(text) = Compiler.get_number!(program.names, String(text))
    fields = [slot_numbers[slot] => Compiler.find_slot_field_name(program, get_name(slot)) for slot in field_slots]
    types = [-number => Compiler.make_field_names(program, get_name(chopprefix(slot, Compiler.TYPE_SLOT_START))) for (slot, number) in slot_numbers if is_type_slot(slot)]
    blocks = [-number => Compiler.make_made_field_names(program, get_name(slot)) for (slot, number) in slot_numbers if startswith(slot, Compiler.FORMS_SLOT_START)]
    return Pair{Int,String}[fields; types; blocks]
end

"""
The names of the methods in a list of calls, each with its number in the request, and with the number `-n` the text of `make_call_text` for the block
`methods f(T)` with the slot number `n`. Only a run whose code writes such names needs them. The caller holds the lock of the compiler.
"""
function find_call_names(program::Compiler.Program, slot_numbers::Dict{String,Int})
    names = Pair{Int,String}[]
    haskey(slot_numbers, Compiler.CALL_NAMES_SLOT) || return names
    for (slot, number) in slot_numbers
        text = Compiler.make_call_text(program, Compiler.get_number!(program.names, slot))
        isempty(text) || push!(names, (startswith(slot, Compiler.METHODS_SLOT_START) ? -number : number) => text)
    end
    return names
end

"""
Write names after the entries of a request of a run process, which keeps them beside its table for its print and to find a field by its name: their
count, and the number and the text of each one.
"""
function write_slot_names(io::IO, names::Vector{Pair{Int,String}})
    write(io, length(names))
    foreach(((number, name),) -> write(io, number, ncodeunits(name), name), names)
end
is_selection_slot(slot::String) =
    any(start -> startswith(slot, start), (Compiler.SELECT_SLOT_START, Compiler.METHODS_SLOT_START, Compiler.OPEN_SLOT_START, Compiler.BOXED_SLOT_START,
                                          Compiler.HAS_SLOT_START, Compiler.PROPERTIES_SLOT_START, Compiler.CALLED_SLOT_START, Compiler.FIELD_SLOT_START, Compiler.FORMS_SLOT_START, Compiler.ENDED_SLOT_START, Compiler.CALLS_SLOT_START,
                                          Compiler.ASKS_SLOT_START, Compiler.SIGNATURE_SLOT_START)) ||
    is_type_list_slot(slot) || slot == Compiler.CALL_NAMES_SLOT

"Whether the entry of a slot is a list of types that only the run process reads, such as `below Item`."
is_type_list_slot(slot::AbstractString) = startswith(slot, Compiler.BELOW_SLOT_START) || startswith(slot, Compiler.ARGUMENTS_SLOT_START)

"Whether a slot that a run marked is data that it read, and no function that ran."
is_read_slot(slot::String) = is_type_slot(slot) || is_type_list_slot(slot)

"""
The name of a row of the table of selections in the record of a test: `selected f(M)`, with the type at each place of the call when it ran, and
with the keywords of the call, or `found size(Item)` for a field that the run found by its name. `select` is the slot `select f(T)` of a call, `has f(T)` of a `hasmethod`, or
`field size`. The slot of a name that is a value names no field, so its name is `found (Item)`, for all names of the fields.
"""
function make_selected_name(select::String, type_slots)
    call = select[findfirst(' ', select)+1:end]
    select == Compiler.VALUE_FIELD_SLOT && return make_found_name("", only(type_slots))
    startswith(select, Compiler.FIELD_SLOT_START) && return make_found_name(call, only(type_slots))
    keywords = Compiler.find_slot_byte(call, Int(';'))
    given_types = [chopprefix(slot, Compiler.TYPE_SLOT_START) for slot in type_slots]
    types = find_selected_types(call, given_types)
    head = call[1:Compiler.find_slot_byte(call, Int('('))]
    if endswith(head, "}(") && length(given_types) > length(types)
        # The call can leave the type parameters of the type in its braces open, and the run knows them: `Dict{Symbol,Int}(` for `Dict{K,V}(`.
        names = CompilerInJulia.make_names()
        array = CompilerInJulia.get_number!(names, String(given_types[length(types)+1]))
        head = string(names.texts[CompilerInJulia.get_element_type(names, array)], "(")
    end
    return string(Compiler.SELECTED_NAME_START, head, join(types, ", "),
                  keywords == 0 ? ")" : call[keywords:end])
end

"""
The name of a row for a field that the run looked for by its name in a type: `found size(Item)`, or `found (Item)` for all names of the fields.
"""
make_found_name(name::AbstractString, type_slot::String) = string(Compiler.FOUND_NAME_START, name, '(', chopprefix(type_slot, Compiler.TYPE_SLOT_START), ')')

"""
The types in the name of a selection. For a tuple, the call can know more than the run: `find_selected_type` of the compiler gives the type. The type in braces that a call names can
stand behind the types of the values, and it is no part of the name.
"""
function find_selected_types(call::String, types)
    has_braces = call[prevind(call, Compiler.find_slot_byte(call, Int('(')))] == '}'
    has_braces || any(in(("Tuple", "NamedTuple")), types) || return types
    names = CompilerInJulia.make_names()
    call_types = CompilerInJulia.get_selecting_types(names, CompilerInJulia.get_number!(names, call))
    count = has_braces ? length(call_types) : length(types)
    return map(enumerate(types[1:count])) do (index, type)
        index <= length(call_types) || return type
        return names.texts[CompilerInJulia.find_selected_type(names, CompilerInJulia.get_number!(names, String(type)), call_types[index])]
    end
end

"""
Whether a name in the record of a test is no function that ran: `selected f(M)`, `found size(Item)`, `type Box` for a type whose description the run read,
`below Item` or `arguments get_extensions(1)` for a list of types that it read, or `name Box` for a type or a function whose name is in a text of the run.
"""
is_selected_name(name::AbstractString) = any(start -> startswith(name, start), (Compiler.SELECTED_NAME_START, Compiler.FOUND_NAME_START, Compiler.SHOWN_NAME_START, Compiler.TYPE_SLOT_START)) || is_type_list_slot(name)

"""
Whether a slot has no definition: a C function, the description of a type, a slot behind a call with values of open types, the default
constructor of a struct, a method of the language, a method of default values or for a number of values, a call with the parts of a tuple, a slot with keywords, an exact code of a method with type parameters, the
code of a closure, the first value of a scoped value, or the value of a computed constant.
"""
is_made_slot(slot::String) = is_c_slot(slot) || is_type_slot(slot) || is_selection_slot(slot) || startswith(slot, Compiler.NEW_SLOT_START) || has_made_tree(slot)

"""
Whether the compiler makes the tree of a slot: a method of the language, a method of default values or for a number of values, a call with the parts of a tuple, a slot with keywords, an exact code of a
method with type parameters, the code of a closure, the first value of a scoped value, or the value of a computed constant. A slot behind a call with values of open types has none.
"""
has_made_tree(slot::String) = is_closure_slot(slot) || is_exact_slot(slot) || startswith(slot, Compiler.FIRST_SLOT_START) || startswith(slot, Compiler.CONSTANT_SLOT_START) || startswith(slot, Compiler.LANGUAGE_SLOT_START) ||
    startswith(slot, Compiler.DEFAULT_SLOT_START) || startswith(slot, Compiler.REST_SLOT_START) || startswith(slot, Compiler.SPREAD_SLOT_START) ||
    !is_c_slot(slot) && !is_selection_slot(slot) && Compiler.find_slot_byte(slot, Int(';')) != 0

"""
Whether a slot is that of an exact code, such as `f(Vector) where {Int}`, or of a general code, `f(Vector) where {*}`. The text of a type can also end with a brace, but it has no
parenthesis outside its braces. The entry `boxed f(Vector) where {*}` of a code is no such slot.
"""
is_exact_slot(slot::String) = endswith(slot, '}') && Compiler.find_slot_byte(slot, Int(')')) != 0 && !is_selection_slot(slot)

"Whether an exact slot is that of the general code of a method, `f(Vector) where {*}`, which a call with values of open types runs."
is_general_slot(slot::String) = endswith(slot, "*}")

"Whether a slot is that of the code of a closure."
is_closure_slot(slot::String) = startswith(slot, Compiler.CLOSURE_TYPE_START)

"""
The slots without a definition that the functions and the constants in some slots need, and the slots without a definition that the code of these needs in turn, such as
the block and the entries behind a call with values of open types.
"""
get_made_slots(checks::Dict{String,Check}, slots) = walk_made_slots(slot -> get(checks, slot, nothing), slots)

"""
The same walk, for which `find_check` gives the check of a slot. The blocks with the constructors of the types that are values wait until the walk has a call of a type that only the run knows.
"""
function walk_made_slots(find_check, slots)
    found = Set{String}()
    held = Pair{String,Vector{String}}[]
    waiting = collect(String, slots)
    while !isempty(waiting)
        caller = pop!(waiting)
        check = find_check(caller)
        for slot in (check === nothing ? String[] : get_needed_made_slots(check))
            slot in found && continue
            marks = list_needed_marks(caller, slot)
            if issubset(marks, found)
                push!(found, slot)
                push!(waiting, slot)
            else
                push!(held, slot => marks)
            end
        end
        if isempty(waiting)
            append!(waiting, unique(slot for (slot, marks) in held if !(slot in found) && issubset(marks, found)))
            union!(found, waiting)
        end
    end
    return found
end

"""
The slots without a definition that a function calls, the trees of the comparisons that it has as values, the body of a definition with keywords, and the exact codes that block it. Such a code can be
behind another exact code whose method has an error, and then no called slot names it. A computed constant needs the slot of its value.
"""
get_needed_made_slots(check::FunctionCheck) = [filter(is_made_slot, check.called_slots); filter(has_made_tree, check.value_slots);
                                               filter(is_exact_slot, check.blocked_by); something(check.body_slot, String[])]
get_needed_made_slots(check::StructCheck) = check.value_slot === nothing ? String[] : [check.value_slot]

"""
The check for a slot without a definition. Its called slots are those of its code and of its tree. A slot with keywords, a method of default values or a
default constructor whose answer is not valid is blocked by the definition that the compiler makes it from, which has the errors, or by the struct of a
field with an error, and a method of the language by the definition that its body needs. An exact code has the errors and the warnings that its types bring,
and a method of default values the error of the call at its end.
"""
function make_made_check(questions::Questions, slot::String)
    (; program) = questions
    number = Compiler.get_number!(program.names, slot)
    # The text for LLVM names its own function too.
    called_slots, value_slots = filter(!=(slot), last(get_llvm_text(questions, slot))), String[]
    if isempty(called_slots) && startswith(slot, Compiler.SELECT_SLOT_START)
        # A method with an error leaves the call without a code. The call still needs the codes of its other methods, and these can have errors of their own.
        codes = Compiler.find_possible_codes(program, Compiler.get_inner_slot(program.names, number))
        called_slots = filter(is_made_slot, program.names.texts[codes])
    end
    errors, warnings, result_type = CodeError[], CodeError[], nothing
    code_definition = Compiler.find_code_definition(program, number)
    if has_made_tree(slot) && !isempty(get_answer_text(questions, slot))
        # The text for LLVM has copies of small functions, with the slots that these call. The answer has only the calls of the function itself.
        answer = read_answer(questions, slot)
        result_type = find_name(questions, answer.result_type)
        called_slots = program.names.texts[answer.called_slots]
        append!(value_slots, (program.names.texts[name] for name in answer.value_slots))
        # The other slots have the errors and the warnings of their definitions.
        if Compiler.has_own_errors(program, number)
            message_definition = Compiler.find_message_definition(program, number)
            find_lines(nodes) = Compiler.find_lines(program, message_definition, Compiler.find_message_nodes(program, number, nodes))
            append!(errors, make_code_errors(program, find_lines(answer.error_nodes), answer.error_messages))
            is_exact_slot(slot) && append!(warnings, make_code_errors(program, find_lines(answer.warning_nodes), answer.warning_messages))
        end
    end
    definition = find_name(questions, Compiler.find_made_method(program, number))
    obstacles = isempty(errors) ? list_made_obstacles(questions, slot) : String[]
    return FunctionCheck(result_type, called_slots, errors, obstacles, warnings, value_slots, definition, code_definition != 0, nothing)
end

"""
The definitions that block a slot without a definition. The answer about the code of the slot read the answer about its function. That
answer is empty for a slot that no method has, such as `h(Int; q::Int)` for a method without a keyword `q`. A function with an obstacle before this call
names the slot, because it does not ask for the error of the call yet, and nothing else blocks the slot.
"""
function list_made_obstacles(questions::Questions, slot::String)
    (; program) = questions
    definitions = Compiler.list_answered_obstacles(program, Compiler.get_number!(program.names, slot))
    (isempty(definitions) || isempty(get_answer_text(questions, slot)) || Compiler.is_function_valid(read_answer(questions, slot))) && return String[]
    return program.names.texts[Compiler.list_obstacle_definitions(program, definitions)]
end

"""
Add a check for each slot without a definition that the functions in some slots need, also through the code of another such slot, because its code has a
key and a slot too. Return the slots of the new checks.
"""
function add_made_checks!(checks::Dict{String,Check}, questions::Questions, slots)
    added = String[]
    walk_made_slots(slots) do slot
        haskey(checks, slot) || push!(added, slot)
        return get!(() -> make_made_check(questions, slot), checks, slot)
    end
    return added
end

"""
Check each definition of a program, with no answer from before.
"""
check_program(program::Program) = @lock COMPILER_LOCK begin
    questions = use_program!(Questions(), program)
    checks = Dict{String,Check}(slot => make_check(questions, slot) for slot in keys(program.definitions))
    add_made_checks!(checks, questions, collect(keys(checks)))
    LAST_CHECKS[] = (checks, questions)
    return checks
end

# The last `checks` of `check_program` or `check_slot!`, with their questions.
const LAST_CHECKS = Ref{Tuple{Any,Questions}}()

"Check the definition in one slot, with the answers that `checks` has already."
check_slot!(checks::Dict{String,Check}, program::Program, slot::String) = @lock COMPILER_LOCK begin
    if !isassigned(LAST_CHECKS) || first(LAST_CHECKS[]) !== checks
        LAST_CHECKS[] = (checks, set_program!(Questions(), program))
    end
    questions = last(LAST_CHECKS[])
    kind, answer_slot = find_answer_kind(questions, slot)
    Compiler.find_answer!(questions.program, Compiler.get_question!(questions.program, kind, Compiler.get_number!(questions.program.names, answer_slot)))
    return checks[slot] = make_check(questions, slot)
end
