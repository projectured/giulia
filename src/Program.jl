# A program, and what the compiler knows about each definition of it. An error belongs to the definition that holds it. A definition
# that needs another one with an error is blocked by it: it has no error of its own, and it can not run.

"""
The content of a thing: a text with the long numbers of things in the place of their names, and its hash. `definition` is what the text
defines for the compiler. It is `nothing` for a function without its methods, and for a group.
"""
struct Content
    text::String
    hash::String
    definition::Union{Definition,Nothing}
end

function make_content(text::String, hash::String = compute_hash(text))
    is_group_text(text) && return Content(text, hash, nothing)
    definition = only(read_definitions(text))
    return Content(text, hash, definition isa FunctionName ? nothing : definition)
end

# The last line of a group is a comment with its number.
is_group_text(text::String) = startswith(SubString(text, something(findlast('\n', text), 0) + 1), '#')
is_group(content::Content) = content.definition === nothing && is_group_text(content.text)

compute_hash(text::String) = bytes2hex(sha256(text))

"""
A set of things. Each thing has a long number, such as `~k3f9a2m7qd`, and up to eight parts: its name, its place, its content, its short
number, such as `412`, and the `requires`, the `provides`, the `declares` and the `keeps` of a method. `compiler/Thing.gl` describes them.
`definitions` holds the definitions that the compiler reads, each in its slot: a content with the side parts of its thing.

A program that comes directly from a text has only `definitions`, with the names of the text.
"""
struct Program
    definitions::Dict{String,Definition}
    names::Dict{String,String}
    places::Dict{String,String}
    contents::Dict{String,Content}
    short_numbers::Dict{String,String}
    requires::Dict{String,String}
    provides::Dict{String,String}
    declares::Dict{String,String}
    keeps::Dict{String,String}
end

Program(definitions::Dict{String,Definition}) = Program(definitions, Dict(), Dict(), Dict(), Dict(), Dict(), Dict(), Dict(), Dict())

"""
Make a program from definitions, or from a text.
"""
make_program(definitions::Vector{Definition}) =
    Program(Dict{String,Definition}(get_slot(definition) => definition for definition in definitions if !(definition isa FunctionName) || definition.has_set))
make_program(text::String) = make_program(read_definitions(text))

const PART_NAME, PART_PLACE, PART_CONTENT, PART_SHORT_NUMBER = Compiler.PART_NAME, Compiler.PART_PLACE, Compiler.PART_CONTENT, Compiler.PART_SHORT_NUMBER
const PART_REQUIRES, PART_PROVIDES, PART_DECLARES, PART_KEEPS = Compiler.PART_REQUIRES, Compiler.PART_PROVIDES, Compiler.PART_DECLARES, Compiler.PART_KEEPS
const SIDE_PARTS = (PART_REQUIRES, PART_PROVIDES, PART_DECLARES, PART_KEEPS)
const PARTS = (PART_NAME, PART_PLACE, PART_CONTENT, PART_SHORT_NUMBER, SIDE_PARTS...)
const TEXT_PARTS = (PART_NAME, PART_PLACE, PART_SHORT_NUMBER, SIDE_PARTS...)
const DEFINITION_PARTS = (PART_CONTENT, SIDE_PARTS...)

"""
Another version of one part of a thing, which has the long number `thing`. `version` is the name, the place, the hash of the content, the short number, or
the text of a side part. It is `nothing` when the part goes away.
"""
struct PartChange
    thing::String
    part::Int
    version::Union{String,Nothing}
end

get_version(program::Program, thing::String, part::Int) =
    part == PART_CONTENT ? get_hash(get(program.contents, thing, nothing)) : get(get_texts(program, part), thing, nothing)
get_texts(program::Program, part::Int) =
    part == PART_NAME ? program.names : part == PART_PLACE ? program.places : part == PART_REQUIRES ? program.requires :
    part == PART_PROVIDES ? program.provides : part == PART_DECLARES ? program.declares : part == PART_KEEPS ? program.keeps : program.short_numbers
get_hash(::Nothing) = nothing
get_hash(content::Content) = content.hash

"The changes from one program to another, for some things or for all."
function find_changes(old::Program, new::Program, things = find_changed_things(old, new))
    return [PartChange(thing, part, get_version(new, thing, part))
            for thing in things for part in PARTS if get_version(old, thing, part) != get_version(new, thing, part)]
end

"The numbers of the things that have another part in one of two programs."
function find_changed_things(old::Program, new::Program)
    things = Set{String}()
    for (parts, new_parts) in ((old.names, new.names), (old.places, new.places), (old.contents, new.contents), (old.short_numbers, new.short_numbers),
                               (old.requires, new.requires), (old.provides, new.provides), (old.declares, new.declares), (old.keeps, new.keeps))
        parts === new_parts && continue
        foreach(((thing, part),) -> is_same_part(get(parts, thing, nothing), part) || push!(things, thing), new_parts)
        foreach(thing -> haskey(new_parts, thing) || push!(things, thing), keys(parts))
    end
    return things
end

is_same_part(part, other) = part === other
is_same_part(part::Content, other::Content) = part === other || part.hash == other.hash

"The program after some changes. `get_content` gives the content of a change."
function apply_changes(get_content::Function, program::Program, changes::Vector{PartChange})
    has_part(part) = any(change -> change.part == part, changes)
    names, places, short_numbers, side_texts... =
        map(part -> has_part(part) ? copy(get_texts(program, part)) : get_texts(program, part), TEXT_PARTS)
    any(has_part, DEFINITION_PARTS) ||
        return change_parts!(Program(program.definitions, names, places, program.contents, short_numbers, side_texts...), changes)
    definitions, contents = copy(program.definitions), copy(program.contents)
    things = unique(change.thing for change in changes if change.part in DEFINITION_PARTS)
    # A slot can go from one thing to another one, so each old definition goes away first.
    for thing in things
        slot = find_definition_slot(program, thing)
        slot === nothing || delete!(definitions, slot)
    end
    for change in changes
        change.part == PART_CONTENT || continue
        delete!(contents, change.thing)
        change.version === nothing || (contents[change.thing] = get_content(change))
    end
    new = change_parts!(Program(definitions, names, places, contents, short_numbers, side_texts...), changes)
    for thing in things
        slot = find_definition_slot(new, thing)
        slot === nothing || (definitions[slot] = get_definition(new, thing))
    end
    return new
end

"The slot of a thing that has a definition for the compiler, or `nothing` for a group and for a function without a set of restrictions."
function find_definition_slot(program::Program, thing::String)
    content = get(program.contents, thing, nothing)
    content === nothing && return nothing
    content.definition === nothing || return get_slot(content.definition)
    return haskey(program.keeps, thing) ? make_function_set_slot(thing) : nothing
end

"The definition of a thing that the compiler reads: its content with its side parts."
function get_definition(program::Program, thing::String)
    content = program.contents[thing]
    side_parts = get_side_parts(program, thing)
    all(isempty, side_parts) && return content.definition
    return only(read_definitions(join_definition(content.text, side_parts...)))
end

"The `requires`, the `provides`, the `declares` and the `keeps` of a thing. A part that the thing does not have is the text \"\"."
get_side_parts(program::Program, thing::String) = map(part -> get(get_texts(program, part), thing, ""), SIDE_PARTS)

# Change the parts that are texts. They are copies.
function change_parts!(program::Program, changes::Vector{PartChange})
    for change in changes
        change.part == PART_CONTENT && continue
        parts = get_texts(program, change.part)
        change.version === nothing ? delete!(parts, change.thing) : (parts[change.thing] = change.version)
    end
    return program
end

"The number of the thing with the name of a definition: of a struct, of a constant, or of the function of a method."
get_thing(definition::Definition) = definition.name

"Whether the definition in a slot of a program is a test. A slot that the compiler makes, such as `boxed f(T)`, has no definition and is no test."
is_test(program::Program, slot::String) =
    (definition = get(program.definitions, slot, nothing); definition !== nothing && is_test(definition, get(program.names, get_thing(definition), definition.name)))

abstract type Check end

"What the compiler knows about a struct or a constant. `blocked_by` has the other definitions whose errors stop it. `value_slot` is the slot of the method of a computed constant, such as `value WHITE()`, or `nothing`."
struct StructCheck <: Check
    errors::Vector{CodeError}
    blocked_by::Vector{String}
    value_slot::Union{String,Nothing}
end

"""
What the compiler knows about a function. `result_type` is `nothing` when the function has an error or is blocked, and for a slot without a tree. A warning names a call that can
stop the run, and it blocks nothing. `value_slots` holds the slots that the closures of the function call, the slot `type Typeof {f}` of each function
`f` that it has as a value, and the tree of a comparison `f`, such as `language >=(Any, Any)`, which calls the methods of `<`. `definition` is the slot
of the function itself, or the one of the definition that the compiler makes the slot from, and `nothing` for a slot of no definition. `has_body` says
that the code has the body of the definition: a slot without all keywords or arguments has only the small code that computes them and calls the body. `body_slot` is the slot of the body
for a definition with keywords. The check of the definition checks this body, also when no call reaches it, as for a keyword that each call must give.
"""
struct FunctionCheck <: Check
    result_type::Union{String,Nothing}
    called_slots::Vector{String}
    errors::Vector{CodeError}
    blocked_by::Vector{String}
    warnings::Vector{CodeError}
    value_slots::Vector{String}
    definition::Union{String,Nothing}
    has_body::Bool
    body_slot::Union{String,Nothing}
end

"""
Whether a definition has no error and needs no definition with an error for its types.
"""
is_valid(check::Check) = isempty(check.errors) && isempty(check.blocked_by)

"""
The functions that can not run, each with the definition whose error stops it. A function can not run
when a run of it can reach a function that is not valid. When it can reach more than one definition with an error, the first one in the
order of `sort_slots!` counts, so the answer does not depend on the edits before. A definition with an error of its own names itself. A function that has `f` as a value can reach each
method of `f`, and of a method with type parameters only the general code. A call with values of open types can reach each slot that `list_possible_slots` gives for its `select f(T)`.
"""
function find_obstacles(checks::Dict{String,Check}, sort_slots! = sort!, list_possible_slots = selection -> String[])
    obstacles = Dict{String,String}()
    callers = Dict{String,Vector{String}}()
    all(is_valid, values(checks)) && return obstacles
    stopped_slots = Dict{String,Vector{String}}()    # the functions that are not valid, for each definition where the walk from them ends
    own_definitions = Dict{String,String}()          # for a function with an error in its own text, the definition with this text
    listed = Set(find_error_definition(checks, slot) for (slot, check) in checks if !isempty(check.errors))
    for (slot, check) in checks
        check isa FunctionCheck || continue
        for definition in (is_valid(check) ? String[] : list_error_slots(checks, slot))
            push!(get!(() -> String[], stopped_slots, definition), slot)
            definition in listed && definition == find_error_definition(checks, slot) && (own_definitions[slot] = definition)
        end
        possible_slots = startswith(slot, Compiler.SELECT_SLOT_START) ? list_possible_slots(slot) : String[]
        foreach(called_slot -> push!(get!(() -> String[], callers, called_slot), slot), [check.called_slots; check.value_slots; possible_slots])
    end
    get_callers(slot) = is_exact_slot(slot) && !is_general_slot(slot) ? get(callers, slot, String[]) :
                        [get(callers, slot, String[]); get(callers, make_function_type_slot(slot), String[])]
    # A walk that ended at a definition without an error counts only for a function that no definition with an error reaches.
    definitions = sort_slots!(collect(keys(stopped_slots)))
    for definition in [filter(in(listed), definitions); filter(!in(listed), definitions)]
        waiting = copy(stopped_slots[definition])
        while !isempty(waiting)
            slot = pop!(waiting)
            # No run passes a function with an error of its own, and its check does not know each call of it. So the search from another definition ends there.
            (haskey(obstacles, slot) || get(own_definitions, slot, definition) != definition) && continue
            obstacles[slot] = definition
            append!(waiting, get_callers(slot))
        end
    end
    return obstacles
end

"The slot of the type of the function that a slot calls."
make_function_type_slot(slot::String) = string(Compiler.TYPE_SLOT_START, Compiler.NAMED_FUNCTION_TYPE_START, first(split(slot, '('; limit = 2)), '}')

"The definition that a person reads and edits for an error in a slot. The list of the errors names the same one."
function find_error_definition(checks::Dict{String,Check}, slot::String)
    check = checks[slot]
    return get_shown_slot(check isa FunctionCheck ? something(check.definition, slot) : slot)
end

"""
The definitions whose errors stop a function that is not valid: each one where a walk from the function over `blocked_by` ends. The call with the default values at the end of
`default f(Int)` can have an error that no definition on the way has. The walk then ends at the method with these default values, where the error stands: the slot has the error, the way
has no other slot, or it comes back to a slot. A method that calls itself can be its own obstacle, and then the walk ends at a method without an error. Such an end counts only when no walk
comes to an error. The reason of a struct can be a type with its types in braces, such as `Box{Int}`, and its definition is the struct `Box`.
"""
function list_error_slots(checks::Dict{String,Check}, slot::String)
    found, ends, visited, waiting = String[], String[], Set{String}(), [slot]
    while !isempty(waiting)
        slot = pop!(waiting)
        check = checks[slot]
        if !isempty(check.errors)
            push!(found, find_error_definition(checks, slot))
        elseif slot in visited || isempty(check.blocked_by)
            push!(ends, find_error_definition(checks, slot))
        else
            push!(visited, slot)
            append!(waiting, haskey(checks, obstacle) ? obstacle : String(first(split(obstacle, '{'; limit = 2))) for obstacle in check.blocked_by)
        end
    end
    return unique(isempty(found) ? ends : found)
end

"""
For each of some slots, the definitions whose text calls the function in it, also in a closure. A call can go to a slot that the compiler makes from the
function, such as `default f(Int)` and `f(Vector) where {Int}`, or to a method of the language that calls it: `a != b` calls the method of `==`. A function
that selects the function only when it runs is no caller.
"""
function find_callers(checks::Dict{String,Check}, slots::Vector{String})
    code_slots = Dict(slot => [slot] for slot in slots)
    direct_callers = Dict{String,Set{String}}()
    isempty(code_slots) && return direct_callers
    for (caller, check) in checks
        check isa FunctionCheck && !is_closure_slot(caller) || continue
        caller == check.definition || haskey(code_slots, check.definition) && push!(code_slots[check.definition], caller)
        foreach(slot -> (haskey(code_slots, slot) || has_made_tree(slot)) && push!(get!(Set{String}, direct_callers, slot), caller), [check.called_slots; check.value_slots])
    end
    return Dict(slot => find_calling_definitions(checks, direct_callers, slot, code_slots[slot]) for slot in slots)
end

"""
Whether a caller of the method in `slot` is a slot of default values of the same function. The last call of its code selects a method for all values, which can be another one than the
method with the default values. The text of no definition has this call, so the callers of the slot are the callers of the selected method.
"""
has_selecting_call(slot::String, caller::String) = startswith(caller, Compiler.DEFAULT_SLOT_START) && get_family_name(String(chopprefix(caller, Compiler.DEFAULT_SLOT_START))) == get_family_name(slot)

"The name of the function in a slot, without the types in its braces: `Box{` for `Box{Int}(Any)`."
function get_family_name(slot::String)
    name = first(split(slot, '('; limit = 2))
    return occursin('{', name) ? name[1:findfirst('{', name)] : name
end

"The definitions that call one of the slots of the function in `slot`. The small code before the body of the function itself calls the body, and the text has no such call."
function find_calling_definitions(checks::Dict{String,Check}, direct_callers::Dict{String,Set{String}}, slot::String, waiting::Vector{String})
    found, seen = Set{String}(), Set{String}()
    while !isempty(waiting)
        for caller in get(direct_callers, pop!(waiting), ())
            caller in seen && continue
            push!(seen, caller)
            (; definition, has_body) = checks[caller]::FunctionCheck
            if definition === nothing || has_selecting_call(slot, caller)
                has_made_tree(caller) && push!(waiting, caller)
            elseif definition != slot || has_body
                push!(found, definition)
            end
        end
    end
    return found
end

"The slot with the code of a definition among the checks of a program: that of the value for a computed constant, or the slot itself."
function get_code_slot(checks::Dict{String,Check}, slot::String)
    check = get(checks, slot, nothing)
    return check isa StructCheck ? something(check.value_slot, slot) : slot
end

# The marks in the code of a call of a value that can be a type, of a question for the type of an open value, of a type before braces that only the run knows (`compiler/TypeCall.gl`), and of a
# question about the methods of a function that only the run knows (`compiler/MethodQuestion.gl`).
const TYPE_CALL_MARK, EACH_TYPE_MARK, BRACES_CALL_MARK, QUESTION_MARK = "calls of types", "calls of each type", "calls of types in braces", "calls of questions"

is_type_call_block(slot) = startswith(slot, "calls ") && !startswith(slot, "calls of ")

"""
The marks that the code of a run must have before it needs the slot `slot`, which the code of `caller` names. A block with the constructors of a type waits for a call that can reach the type, and a
block `asks X` behind the calls of a type waits for a question.
"""
function list_needed_marks(caller, slot)
    startswith(slot, "asks ") && return startswith(caller, "type ") || startswith(caller, "forms ") || is_type_call_block(caller) ? [QUESTION_MARK] : String[]
    is_type_call_block(slot) && return startswith(caller, "type ") ? [TYPE_CALL_MARK, EACH_TYPE_MARK] : [TYPE_CALL_MARK]
    return is_type_call_block(caller) && startswith(slot, "forms ") ? [TYPE_CALL_MARK, BRACES_CALL_MARK] : String[]
end

"""
Each function that a run from some slots can reach through its calls, with these slots.
"""
function find_reached_slots(checks::Dict{String,Check}, slots)
    reached = Set{String}(slots)
    waiting = collect(String, reached)
    held = Pair{String,Vector{String}}[]
    while !isempty(waiting)
        caller = pop!(waiting)
        for slot in (checks[caller]::FunctionCheck).called_slots
            slot in reached && continue
            marks = list_needed_marks(caller, slot)
            if issubset(marks, reached)
                push!(reached, slot)
                push!(waiting, slot)
            else
                push!(held, slot => marks)
            end
        end
        if isempty(waiting)
            append!(waiting, unique(slot for (slot, marks) in held if !(slot in reached) && issubset(marks, reached)))
            union!(reached, waiting)
        end
    end
    return reached
end

"""
What the code of a signature is made from. This code calls a function of the signature: `function(table, address, result, arguments)`. It
reads the arguments from memory, where they lie as the fields of a struct, and it writes the result into memory. A process that is not
written in the language calls each function in this way. `structs` holds each struct that lies in a value of the signature. `targets` holds the
other structs that a type of the signature names behind an address of C. The values do not hold them, but the check of a field needs them.
"""
struct SignatureInput
    argument_types::Vector{String}
    result_type::String
    structs::Vector{StructDefinition}
    targets::Vector{StructDefinition}
end

function make_signature_input(program::Program, argument_types::Vector{String}, result_type::String)
    types = [argument_types; result_type]
    structs, reached = collect_structs(program, types, identity), collect_structs(program, types, get_address_target)
    return SignatureInput(argument_types, result_type, structs, filter(definition -> !any(other -> other.name == definition.name, structs), reached))
end

"The type of the value at an address of C, also behind more than one address. Each other type gives itself."
get_address_target(type::String) = startswith(type, "Ptr{") ? get_address_target(type[5:end-1]) : type

"The structs that some types reach through the fields of structs, in the order of their names. `find_name` gives the name of the struct that a type means."
function collect_structs(program::Program, types::Vector{String}, find_name::Function)
    structs = Dict{String,StructDefinition}()
    function add_struct!(type)
        name = find_name(type)
        definition = get(program.definitions, name, nothing)
        definition isa StructDefinition && !haskey(structs, name) || return
        structs[name] = definition
        foreach(field -> add_struct!(field.type), definition.fields)
    end
    foreach(add_struct!, types)
    return sort!(collect(values(structs)); by = definition -> definition.name)
end

find_struct(structs::Vector{StructDefinition}, name::String) = structs[findfirst(definition -> definition.name == name, structs)]
