# The edits without a text: another name, the end of a thing, another thing for some uses, and another place. A request names a thing as
# `wrap`, `wrap(Int)`, `State.speed`, `motion.jl`, `wrap~k3f9a2m7qd` or `~k3f9a2m7qd`.

# The place of the first byte with a value in a text, or 0.
function find_byte(text::String, byte::Int)
    for index in 1:ncodeunits(text)
        if get_byte(text, index) == byte
            return index
        end
    end
    return 0
end

# The things that a request can mean. Only its number finds a thing that was deleted and that something still uses.
function find_things(bound::BoundProgram, reference::String)::Vector{Int}
    names = bound.program.names
    found = Int[]
    parenthesis = find_byte(reference, 40)
    dot = find_byte(reference, 46)
    if parenthesis != 0
        for owner in find_things(bound, get_text_part(reference, 1, parenthesis - 1))
            if bound.things[owner].kind == NODE_FUNCTION_NAME
                for index in bound.things[owner].members
                    if is_slot_meant(bound, get_text(names, bound.things[index].slot), get_text_part(reference, parenthesis, ncodeunits(reference)))
                        push!(found, index)
                    end
                end
            end
        end
    elseif find_thing_number(reference) != 0
        index = get_entry(bound.thing_places, get_number!(names, get_text_part(reference, find_thing_number(reference), ncodeunits(reference))))
        if index != 0 && (is_live(bound.things[index]) || length(bound.things[index].users) > 0)
            push!(found, index)
        end
    elseif is_group_name(reference)
        for index in 1:length(bound.things)
            if bound.things[index].kind == KIND_GROUP && get_thing_name(bound, index) == reference
                push!(found, index)
            end
        end
    elseif dot != 0
        for owner in find_things(bound, get_text_part(reference, 1, dot - 1))
            for index in bound.things[owner].members
                if is_field(bound.things[index]) && get_thing_name(bound, index) == get_text_part(reference, dot + 1, ncodeunits(reference))
                    push!(found, index)
                end
            end
        end
    else
        entry = get_named_things!(bound, get_number!(names, reference))
        found = copy(entry.things)
    end
    return found
end

# The name of a thing alone, or "" when it has none.
function get_thing_name(bound::BoundProgram, index::Int)
    thing = bound.things[index]
    if thing.name == 0
        return ""
    end
    return get_text(bound.program.names, thing.name)
end

# Whether the types of a slot such as `~k3f9a2m7qd(Int, ~h5n2r9v3bk)` are those of a request, such as `(Int, State)`.
function is_slot_meant(bound::BoundProgram, slot::String, reference::String)
    if get_byte(reference, ncodeunits(reference)) != 41
        return false
    end
    types = split_types(slot)
    others = split_types(reference)
    if length(types) != length(others)
        return false
    end
    for index in 1:length(types)
        if !is_type_meant(bound, types[index], others[index])
            return false
        end
    end
    return true
end

function split_types(slot::String)
    types = String[]
    first = find_byte(slot, 40) + 1
    for index in first:ncodeunits(slot)
        byte = get_byte(slot, index)
        if byte == 44 || byte == 41
            if index > first
                push!(types, get_text_part(slot, first, index - 1))
            end
            first = index + 1
        elseif byte == 32 && index == first
            first = index + 1
        end
    end
    return types
end

function is_type_meant(bound::BoundProgram, type::String, reference::String)::Bool
    if starts_with(type, "Vector{") && starts_with(reference, "Vector{")
        return is_type_meant(bound, get_text_part(type, 8, ncodeunits(type) - 1), get_text_part(reference, 8, ncodeunits(reference) - 1))
    elseif find_thing_number(type) == 1
        place = find_thing_number(reference)
        if place != 0
            return get_text_part(reference, place, ncodeunits(reference)) == type
        end
        return get_thing_name(bound, get_thing!(bound, get_number!(bound.program.names, type))) == reference
    end
    return type == reference
end

# The one thing that a request means. Otherwise refuse the edit.
function find_meant_thing!(bound::BoundProgram, reference::String)
    found = find_things(bound, reference)
    if length(found) == 1
        return found[1]
    elseif length(found) == 0
        refuse!(bound, combine_texts(["the program has no ", reference]))
    else
        refuse!(bound, combine_texts(["more than one thing has the name ", reference, ": ", list_things(bound, found), "; write its number too"]))
    end
    return 0
end

# ----------------------------------------------------------------------------------------------------------------------------- groups

# A group has the name of a file. Its folders, if it has any, are in the name too.
function is_group_name(name::String)
    size = ncodeunits(name)
    if size < 4 || get_text_part(name, size - 2, size) != ".jl"
        return false
    end
    before = 47
    for index in 1:(size - 3)
        byte = get_byte(name, index)
        if byte == 47 && before == 47 || byte != 47 && byte != 45 && !is_name_start(byte) && !is_digit(byte)
            return false
        end
        before = byte
    end
    return before != 47
end

function check_group_name!(bound::BoundProgram, name::String)
    if !is_group_name(name)
        refuse!(bound, combine_texts(["`", name, "` is no name of a group, such as `motion.jl` or `model/motion.jl`"]))
        return false
    end
    return true
end

# The group with a name. Make it when the program does not have it.
function find_group!(bound::BoundProgram, name::String)
    if !check_group_name!(bound, name)
        return 0
    end
    found = find_things(bound, name)
    if length(found) > 0
        return find_meant_thing!(bound, name)
    end
    index = get_thing!(bound, make_group_number!(bound, name))
    set_name!(bound, index, get_number!(bound.program.names, name))
    set_content!(bound, index, make_group_content(bound, index, ""))
    return index
end

# The number of a new group comes from its name. So two branches that make a group with one name make the same group.
function make_group_number!(bound::BoundProgram, name::String)
    chance = bound.chance
    bound.chance = compute_text_hash(name)
    number = 0
    while number == 0
        text = draw_number_text!(bound)
        index = get_thing!(bound, get_number!(bound.program.names, text))
        if !is_live(bound.things[index]) && length(bound.things[index].users) == 0
            number = bound.things[index].number
        end
    end
    bound.chance = chance
    return number
end

# ------------------------------------------------------------------------------------------------------------------------------ edits

# Give a thing another name. Other things can have it too.
function rename_thing!(bound::BoundProgram, reference::String, name::String)
    index = find_meant_thing!(bound, reference)
    if index == 0
        return
    end
    thing = bound.things[index]
    if !is_live(thing)
        refuse!(bound, combine_texts([get_exact_name(bound, index), " was deleted"]))
    elseif thing.kind == NODE_FUNCTION
        refuse!(bound, combine_texts([reference, " is a method; its name is that of the function ", get_exact_name(bound, thing.owner)]))
    elseif thing.kind == KIND_GROUP
        check_group_name!(bound, name)
    else
        check_new_name!(bound, thing, name)
    end
    if bound.fault == ""
        set_name!(bound, index, get_number!(bound.program.names, name))
    end
end

# A name must be good for the reader. So the smallest definition of this kind with this name shows it.
function check_new_name!(bound::BoundProgram, thing::Thing, name::String)
    if ncodeunits(name) == 0 || !is_name_text(name, 1, ncodeunits(name))
        refuse!(bound, combine_texts(["`", name, "` is no name"]))
        return
    end
    number = find_number(bound.program.names, name)
    if number > 0 && number <= LAST_KEYWORD
        refuse!(bound, combine_texts(["`", name, "` is a word of the language, so it can not be a name"]))
        return
    end
    text = combine_texts(["function ", name, " end"])
    if is_field(thing)
        text = combine_texts(["struct StructOfTheField\n    ", name, "::Int\nend"])
    elseif thing.kind == NODE_CONSTANT
        text = combine_texts(["const ", name, " = 1"])
    elseif thing.kind != NODE_FUNCTION_NAME
        text = combine_texts(["struct ", name, "\n    field_of_the_struct::Int\nend"])
    end
    reading = read_definitions(text, bound.program.names)
    if length(reading.error_lines) > 0
        refuse!(bound, reading.error_messages[1])
    end
end

# Delete a struct, a constant, a method, a function with its methods, or an empty group.
function delete_thing!(bound::BoundProgram, reference::String)
    index = find_meant_thing!(bound, reference)
    if index == 0
        return
    end
    thing = bound.things[index]
    if is_field(thing)
        refuse!(bound, combine_texts([reference, " is a field; write its struct without it"]))
    elseif !is_live(thing)
        refuse!(bound, combine_texts([get_exact_name(bound, index), " was deleted"]))
    elseif thing.kind == KIND_GROUP && length(thing.members) > 0
        refuse!(bound, combine_texts(["the group ", reference, " is not empty"]))
    else
        if thing.kind == NODE_FUNCTION_NAME
            for method in copy(thing.members)
                remove_thing!(bound, method)
            end
        end
        remove_thing!(bound, index)
    end
end

function remove_thing!(bound::BoundProgram, index::Int)
    set_content!(bound, index, "")
    set_place!(bound, index, 0, "")
end

# Let each use of one thing mean another one. The first one can be a thing that was deleted. The methods of a function stay at it.
function bind_thing!(bound::BoundProgram, reference::String, other::String)
    from = find_meant_thing!(bound, reference)
    to = find_meant_thing!(bound, other)
    if bound.fault != ""
        return
    end
    thing = bound.things[to]
    if !is_live(thing)
        refuse!(bound, combine_texts([get_exact_name(bound, to), " was deleted"]))
    elseif !can_be_used(bound.things[from])
        refuse!(bound, combine_texts(["no definition uses ", reference, " itself, because it is a ", describe_kind(bound.things[from].kind)]))
    elseif !can_be_used(thing)
        refuse!(bound, combine_texts([other, " is a ", describe_kind(thing.kind), ", so a definition can not use it"]))
    elseif is_used_as_field(bound, from) != is_field(thing)
        refuse!(bound, "a field can take only the uses of another field")
    elseif from != to
        for user in copy(bound.things[from].users)
            change_uses!(bound, user, bound.things[from].number, thing.number, is_field(thing))
        end
    end
end

function can_be_used(thing::Thing)
    return thing.kind != NODE_FUNCTION && thing.kind != KIND_GROUP
end

# Whether a thing is a field, or was one before it was deleted.
function is_used_as_field(bound::BoundProgram, index::Int)
    thing = bound.things[index]
    if is_live(thing) || length(thing.users) == 0
        return is_field(thing)
    end
    definition = read_content(bound, thing.users[1])
    for use in collect_uses(bound.program.names, definition.tree)
        if use.role == USE_FIELD && use.node.name == thing.number
            return true
        end
    end
    return false
end

# Put a thing at the end of a group, or behind another thing of it when `behind` is not "". The methods of a function go with it.
function move_thing!(bound::BoundProgram, reference::String, group_name::String, behind::String)
    index = find_meant_thing!(bound, reference)
    if index == 0
        return
    end
    thing = bound.things[index]
    if thing.group == 0
        refuse!(bound, combine_texts([reference, " has no place in a group"]))
        return
    end
    moved = [index]
    if thing.kind == NODE_FUNCTION_NAME
        for method in sort_things(bound, thing.members)
            push!(moved, method)
        end
    end
    group = find_group!(bound, group_name)
    if bound.fault != ""
        return
    end
    low = ""
    high = ""
    if behind == ""
        low = find_last_key(bound, group)
    else
        other = find_meant_thing!(bound, behind)
        if other == 0
            return
        elseif bound.things[other].group != group || has_number(moved, other)
            refuse!(bound, combine_texts([behind, " is no other thing in the group ", group_name]))
            return
        end
        low = bound.things[other].key
        # What comes behind a function also comes behind the methods that follow it. Two things with one key stay together.
        is_behind = false
        for next in sort_things(bound, bound.things[group].members)
            if is_behind && high == "" && !has_number(moved, next)
                if bound.things[next].owner == other
                    low = bound.things[next].key
                elseif bound.things[next].key != low
                    high = bound.things[next].key
                end
            end
            is_behind = is_behind || next == other
        end
    end
    for member in moved
        low = make_middle_key(low, high)
        set_place!(bound, member, group, low)
    end
end

# Some things in the order of their keys. Two things have the same key only after a merge, and then their numbers decide.
function sort_things(bound::BoundProgram, things::Vector{Int})
    sorted = things
    size = 1
    while size < length(things)
        merged = Int[]
        start = 1
        while start <= length(sorted)
            left = start
            right = start + size
            while left < start + size && left <= length(sorted) || right < start + 2 * size && right <= length(sorted)
                is_right = left >= start + size || left > length(sorted)
                if !is_right && right < start + 2 * size && right <= length(sorted)
                    is_right = is_placed_before(bound, sorted[right], sorted[left])
                end
                if is_right
                    push!(merged, sorted[right])
                    right = right + 1
                else
                    push!(merged, sorted[left])
                    left = left + 1
                end
            end
            start = start + 2 * size
        end
        sorted = merged
        size = 2 * size
    end
    return copy(sorted)
end

function is_placed_before(bound::BoundProgram, index::Int, other::Int)
    first = bound.things[index]
    second = bound.things[other]
    if first.key != second.key
        return is_before(first.key, second.key)
    end
    return is_before(get_text(bound.program.names, first.number), get_text(bound.program.names, second.number))
end
