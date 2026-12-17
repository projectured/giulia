# A program as things. A thing is a struct, a field, a function, a method of a function, a constant or a group. It has a number that never
# changes, and three parts, which have versions of their own: its name, its place and its content. A field has only a name: its number
# stands in the content of its struct. A method has no name, because its function has it.
#
# The content of a definition is its text, as the printer writes it, with the numbers of the things in the place of their names. The
# compiler gets this text, so a new name changes nothing for it.

const KIND_NONE = 0                          # the program has no such thing, or it is a field
const KIND_GROUP = 29                        # each other kind is the kind of the tree of a content

mutable struct Thing
    number::Int                              # `~k3f9a2m7qd` in the table of the names
    name::Int                                # 0 when it has none; a deleted thing keeps its name while something uses it
    group::Int                               # the place of its group in `things`, or 0
    key::String                              # its place in the group
    content::String                          # "" when the program has none
    kind::Int
    owner::Int                               # the function of a method, or the struct of a field, or 0
    members::Vector{Int}                     # the methods of a function, the fields of a struct, or the things of a group
    slot::Int                                # where the compiler has the content, or 0
    uses::Vector{Int}                        # the things that the content names, each one time
    users::Vector{Int}                       # the things whose content names this one
    open_names::Vector{Int}                  # the names in the content that no thing has, without those of fields
    has_open_field::Bool
    is_changed::Bool                         # it is in `changed_things`
end

# What has a name, or wants it.
mutable struct NamedThings
    things::Vector{Int}                      # the structs, functions and constants of the program with this name
    users::Vector{Int}                       # the things whose content has this name without a number
end

mutable struct BoundProgram
    program::Program                         # the questions of the compiler about the contents
    things::Vector{Thing}
    thing_places::Vector{Int}                # the place of a thing in `things`, by its number in the table of the names; or 0
    named_things::Vector{NamedThings}
    name_places::Vector{Int}                 # the same for `named_things`
    changed_things::Vector{Int}              # what the last edit changed
    changed_names::Vector{Int}               # the names that other things have since then
    released_things::Vector{Int}             # the things that lost a use since then
    open_field_users::Vector{Int}            # the things with a use of a field without a number
    given_things::Vector{Int}                # the things whose content came with the last edit
    chance::UInt64                           # the state of the random numbers
    fault::String                            # why the last edit is refused, or ""
    error_lines::Vector{Int}                 # the errors in the text of the last edit
    error_messages::Vector{String}
end

function make_bound_program(program::Program)
    return BoundProgram(program, Thing[], Int[], NamedThings[], Int[], Int[], Int[], Int[], Int[], Int[], UInt64(0), "", Int[], String[])
end

# The entry of a list that grows, or 0.
function get_entry(entries::Vector{Int}, index::Int)
    if index > length(entries)
        return 0
    end
    return entries[index]
end

function set_entry!(entries::Vector{Int}, index::Int, value::Int)
    while length(entries) < index
        push!(entries, 0)
    end
    entries[index] = value
end

# The place in `things` of the thing with a number. It can be a thing that the program does not have.
function get_thing!(bound::BoundProgram, number::Int)
    index = get_entry(bound.thing_places, number)
    if index == 0
        push!(bound.things, Thing(number, 0, 0, "", "", KIND_NONE, 0, Int[], 0, Int[], Int[], Int[], false, false))
        index = length(bound.things)
        set_entry!(bound.thing_places, number, index)
    end
    return index
end

function get_named_things!(bound::BoundProgram, name::Int)
    index = get_entry(bound.name_places, name)
    if index == 0
        push!(bound.named_things, NamedThings(Int[], Int[]))
        index = length(bound.named_things)
        set_entry!(bound.name_places, name, index)
    end
    return bound.named_things[index]
end

# Whether the program has a thing. A deleted one can still be in `things`.
function is_live(thing::Thing)
    return thing.kind != KIND_NONE || thing.owner != 0
end

# Whether a name alone can mean a thing. The struct of an object gives the name of a field its meaning.
function has_global_name(thing::Thing)
    return thing.kind == NODE_STRUCT || thing.kind == NODE_MUTABLE_STRUCT || thing.kind == NODE_FUNCTION_NAME || thing.kind == NODE_CONSTANT
end

function is_field(thing::Thing)
    return thing.kind == KIND_NONE && thing.owner != 0
end

function mark_changed!(bound::BoundProgram, index::Int)
    thing = bound.things[index]
    if !thing.is_changed
        thing.is_changed = true
        push!(bound.changed_things, index)
    end
end

# Forget what the last edit did.
function start_edit!(bound::BoundProgram, chance::UInt64)
    for index in bound.changed_things
        thing = bound.things[index]
        thing.is_changed = false
    end
    bound.changed_things = Int[]
    bound.changed_names = Int[]
    bound.released_things = Int[]
    bound.given_things = Int[]
    bound.chance = chance
    bound.fault = ""
    bound.error_lines = Int[]
    bound.error_messages = String[]
end

function refuse!(bound::BoundProgram, message::String)
    if bound.fault == ""
        bound.fault = message
    end
end

# ------------------------------------------------------------------------------------------------------------------------- the parts

# Take a thing out of the index of the names, before its name or its kind changes.
function remove_from_names!(bound::BoundProgram, index::Int)
    thing = bound.things[index]
    if thing.name != 0 && has_global_name(thing)
        entry = get_named_things!(bound, thing.name)
        remove_number!(entry.things, index)
        push!(bound.changed_names, thing.name)
        if thing.kind == NODE_CONSTANT
            give_constants!(bound, thing.name)
        end
    end
end

function add_to_names!(bound::BoundProgram, index::Int)
    thing = bound.things[index]
    if thing.name != 0 && has_global_name(thing)
        entry = get_named_things!(bound, thing.name)
        push!(entry.things, index)
        push!(bound.changed_names, thing.name)
        if thing.kind == NODE_CONSTANT
            give_constants!(bound, thing.name)
        end
    end
end

# Give the compiler the constants with a name.
function give_constants!(bound::BoundProgram, name::Int)
    entry = get_named_things!(bound, name)
    texts = String[]
    for index in entry.things
        thing = bound.things[index]
        if thing.kind == NODE_CONSTANT
            push!(texts, get_text(bound.program.names, thing.number))
        end
    end
    sort_texts!(texts)
    set_input!(bound.program, ASK_CONSTANTS, name, join_texts(texts, "\n"))
end

# Give the compiler the name of a thing, or "" when the program does not have the thing.
function give_name!(bound::BoundProgram, index::Int)
    thing = bound.things[index]
    name = ""
    if is_live(thing) && thing.name != 0
        name = get_text(bound.program.names, thing.name)
    end
    question = bound.program.questions[get_question!(bound.program, ASK_NAME, thing.number)]
    if question.answer == 0 || get_text(bound.program.answers, question.answer) != name
        set_input!(bound.program, ASK_NAME, thing.number, name)
    end
end

# Give a thing another name. The number 0 takes its name away.
function set_name!(bound::BoundProgram, index::Int, name::Int)
    thing = bound.things[index]
    if thing.name != name
        remove_from_names!(bound, index)
        thing.name = name
        add_to_names!(bound, index)
        give_name!(bound, index)
        mark_changed!(bound, index)
    end
end

# Put a thing into a group. The group 0 takes its place away.
function set_place!(bound::BoundProgram, index::Int, group::Int, key::String)
    thing = bound.things[index]
    if thing.group != group || thing.key != key
        if thing.group != 0
            remove_number!(bound.things[thing.group].members, index)
        end
        thing.group = group
        thing.key = key
        if group != 0
            push!(bound.things[group].members, index)
        end
        mark_changed!(bound, index)
    end
end

# The kind of a thing decides whether the index has its name.
function set_kind!(bound::BoundProgram, index::Int, kind::Int)
    thing = bound.things[index]
    if thing.kind != kind
        remove_from_names!(bound, index)
        thing.kind = kind
        add_to_names!(bound, index)
        give_name!(bound, index)
    end
end

# Whether a content is that of a group: a comment, and no definition.
function is_group_content(content::String)
    line = 1
    for index in 1:ncodeunits(content)
        if get_byte(content, index) == 10
            line = index + 1
        end
    end
    return peek_byte(content, line) == 35
end

# Give a thing another content. The text "" takes it away.
function set_content!(bound::BoundProgram, index::Int, content::String)
    thing = bound.things[index]
    if thing.content == content
        return
    end
    old_fields = Int[]
    if thing.kind == NODE_STRUCT || thing.kind == NODE_MUTABLE_STRUCT
        old_fields = copy(thing.members)
    end
    remove_links!(bound, index)
    thing.content = content
    mark_changed!(bound, index)
    if content == ""
        set_kind!(bound, index, KIND_NONE)
    elseif is_group_content(content)
        set_kind!(bound, index, KIND_GROUP)
    else
        add_links!(bound, index, read_content(bound, index))
    end
    for field in old_fields
        give_name!(bound, field)
        push!(bound.released_things, field)
    end
end

# The definition of a content, with its notes.
function read_content(bound::BoundProgram, index::Int)
    reading = read_definitions(bound.things[index].content, bound.program.names)
    if length(reading.definitions) != 1 || length(reading.error_lines) > 0
        error("the content of a thing is not one definition")
    end
    return reading.definitions[1]
end

function remove_links!(bound::BoundProgram, index::Int)
    thing = bound.things[index]
    for used in thing.uses
        remove_number!(bound.things[used].users, index)
        push!(bound.released_things, used)
    end
    thing.uses = Int[]
    for name in thing.open_names
        entry = get_named_things!(bound, name)
        remove_number!(entry.users, index)
    end
    thing.open_names = Int[]
    if thing.has_open_field
        thing.has_open_field = false
        remove_number!(bound.open_field_users, index)
    end
    if thing.kind == NODE_STRUCT || thing.kind == NODE_MUTABLE_STRUCT
        for field in thing.members
            # Another struct can have the field for a moment, while more than one thing changes.
            other = bound.things[field]
            if other.owner == index
                other.owner = 0
            end
        end
        thing.members = Int[]
    elseif thing.kind == NODE_FUNCTION
        owner = bound.things[thing.owner]
        remove_number!(owner.members, index)
        thing.owner = 0
        # Another method can have the same types for a moment, while more than one thing changes.
        for other in owner.members
            method = bound.things[other]
            if method.slot == thing.slot
                set_definition!(bound.program, method.slot, method.content)
                thing.slot = 0
            end
        end
    end
    if thing.slot != 0
        set_definition!(bound.program, thing.slot, "")
        thing.slot = 0
    end
end

function add_links!(bound::BoundProgram, index::Int, definition::Definition)
    thing = bound.things[index]
    names = bound.program.names
    tree = definition.tree
    for use in collect_uses(names, tree)
        name = get_used_name(names, use)
        if use.role == USE_MEMBER
            field = get_thing!(bound, name)
            other = bound.things[field]
            other.owner = index
            push!(thing.members, field)
            give_name!(bound, field)
        elseif use.role == USE_OWNER
            if tree.kind == NODE_FUNCTION
                owner = get_thing!(bound, name)
                thing.owner = owner
                push!(bound.things[owner].members, index)
            end
        elseif find_thing_number(get_text(names, name)) != 0
            used = get_thing!(bound, name)
            if !has_number(thing.uses, used)
                push!(thing.uses, used)
                push!(bound.things[used].users, index)
            end
        elseif use.role == USE_FIELD
            if !thing.has_open_field
                thing.has_open_field = true
                push!(bound.open_field_users, index)
            end
        elseif !has_number(thing.open_names, name)
            push!(thing.open_names, name)
            entry = get_named_things!(bound, name)
            push!(entry.users, index)
        end
    end
    set_kind!(bound, index, tree.kind)
    if tree.kind != NODE_FUNCTION_NAME
        thing.slot = find_slot(names, tree)
        set_definition!(bound.program, thing.slot, thing.content)
    end
end

# The version of the place of a thing: the number of the group and the key, or "".
function get_place(bound::BoundProgram, index::Int)
    thing = bound.things[index]
    if thing.group == 0
        return ""
    end
    group = bound.things[thing.group]
    return combine_texts([get_text(bound.program.names, group.number), " ", thing.key])
end

# Give a thing the versions of its three parts. The text "" says that it has no such part.
function set_thing!(bound::BoundProgram, number::String, name::String, place::String, content::String)
    names = bound.program.names
    index = get_thing!(bound, get_number!(names, number))
    if name == ""
        set_name!(bound, index, 0)
    else
        set_name!(bound, index, get_number!(names, name))
    end
    if place == ""
        set_place!(bound, index, 0, "")
    else
        group = get_thing!(bound, get_number!(names, get_text_part(place, 1, THING_NUMBER_SIZE)))
        set_place!(bound, index, group, get_text_part(place, THING_NUMBER_SIZE + 2, ncodeunits(place)))
    end
    set_content!(bound, index, content)
end

# ----------------------------------------------------------------------------------------------------------------------------- numbers

# The next random number, from the algorithm `splitmix64` of Sebastiano Vigna, which is in the public domain.
function draw_chance!(bound::BoundProgram, count::Int)
    bound.chance = bound.chance + (UInt64(2654435769) << 32 | UInt64(2135587861))
    value = bound.chance
    value = xor(value, value >>> 30) * (UInt64(3210233709) << 32 | UInt64(484763065))
    value = xor(value, value >>> 27) * (UInt64(2496678331) << 32 | UInt64(321982955))
    value = xor(value, value >>> 31)
    return Int(rem(value, UInt64(count)))
end

# The number of a new thing.
function make_thing_number!(bound::BoundProgram)
    names = bound.program.names
    while true
        text = draw_number_text!(bound)
        if find_number(names, text) == 0
            return get_number!(names, text)
        end
    end
end

# A `~`, a letter, and then letters or digits.
function draw_number_text!(bound::BoundProgram)
    bytes = UInt8[]
    append_byte!(bytes, THING_MARK)
    push!(bytes, codeunit(KEY_DIGITS, 11 + draw_chance!(bound, 26)))
    while length(bytes) < THING_NUMBER_SIZE
        push!(bytes, codeunit(KEY_DIGITS, 1 + draw_chance!(bound, 36)))
    end
    return make_text(bytes)
end
