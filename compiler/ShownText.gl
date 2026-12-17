# The text that an agent sees. A name has its number only when the name alone does not lead back to the same thing.

# The name of a thing with its number, such as `wrap~k3f9a2m7qd`. A method has the types of its arguments behind the one of its function.
function get_exact_name(bound::BoundProgram, index::Int)::String
    thing = bound.things[index]
    if thing.kind == NODE_FUNCTION
        slot = get_text(bound.program.names, thing.slot)
        return combine_texts([get_exact_name(bound, thing.owner), write_names(bound, get_text_part(slot, find_byte(slot, 40), ncodeunits(slot)))])
    end
    return combine_texts([get_thing_name(bound, index), get_text(bound.program.names, thing.number)])
end

# Whether a name alone means this thing, where no variable has it. For a field, the struct of the object is known.
function is_name_enough(bound::BoundProgram, index::Int)
    thing = bound.things[index]
    if has_global_name(thing)
        entry = get_named_things!(bound, thing.name)
        return length(entry.things) == 1
    elseif is_field(thing)
        for other in bound.things[thing.owner].members
            if other != index && bound.things[other].name == thing.name
                return false
            end
        end
        return true
    elseif thing.kind == KIND_GROUP
        return length(find_things(bound, get_thing_name(bound, index))) == 1
    end
    return false
end

function get_shown_name(bound::BoundProgram, index::Int)
    if is_name_enough(bound, index)
        return get_thing_name(bound, index)
    end
    return get_exact_name(bound, index)
end

# Put names into a text with the numbers of things, such as a message or a slot. Two `~` ask for the name with its number. A number behind
# a name, as in `wrap~k3f9a2m7qd`, stays.
function write_names(bound::BoundProgram, text::String)::String
    bytes = UInt8[]
    index = 1
    is_after_name = false
    while index <= ncodeunits(text)
        is_exact = peek_byte(text, index) == THING_MARK && has_thing_number(text, index + 1)
        first = index
        if is_exact
            first = index + 1
        end
        thing = 0
        if !is_after_name && has_thing_number(text, first)
            number = find_number(bound.program.names, get_text_part(text, first, first + THING_NUMBER_SIZE - 1))
            if number != 0
                thing = get_entry(bound.thing_places, number)
            end
        end
        if thing == 0 || bound.things[thing].name == 0
            byte = get_byte(text, index)
            is_after_name = is_name_start(byte) || is_digit(byte) || byte == 33
            push!(bytes, codeunit(text, index))
            index = index + 1
        else
            if is_exact
                append_text!(bytes, get_exact_name(bound, thing))
            else
                append_text!(bytes, get_shown_name(bound, thing))
            end
            index = first + THING_NUMBER_SIZE
        end
    end
    return make_text(bytes)
end

# The definition of a thing with names in the place of numbers. The numbers of its nodes are those of the content.
function make_shown_definition(bound::BoundProgram, index::Int)
    names = bound.program.names
    definition = read_content(bound, index)
    variables = collect_definition_variables(definition.tree)
    unfit = Int[]
    if definition.tree.kind == NODE_FUNCTION
        answer = read_method_answer(bound, index)
        unfit = answer.field_nodes
    end
    for use in collect_uses(names, definition.tree)
        name = get_used_name(names, use)
        if find_thing_number(get_text(names, name)) != 0
            thing = get_thing!(bound, name)
            shown = get_number!(names, get_shown_name(bound, thing))
            is_hidden = use.role != USE_OWNER && use.role != USE_MEMBER && use.role != USE_FIELD && has_number(variables, shown)
            if is_hidden || use.role == USE_FIELD && has_number(unfit, use.node.number)
                shown = get_number!(names, get_exact_name(bound, thing))
            end
            set_used_name!(names, use, shown)
        end
    end
    return definition
end

# The text of a definition, as `giulia show` prints it, without the end of its last line.
function show_definition(bound::BoundProgram, index::Int)
    definition = make_shown_definition(bound, index)
    return print_content(bound.program.names, definition.tree, definition.notes)
end

# The line of each of some nodes in this text.
function find_shown_lines(bound::BoundProgram, index::Int, nodes::Vector{Int})
    tree = read_shown_tree(bound, show_definition(bound, index))
    lines = Int[]
    for node in nodes
        push!(lines, find_line(tree, node))
    end
    return lines
end

# The text of the expression at a node.
function find_shown_expression(bound::BoundProgram, index::Int, node::Int)
    text = show_definition(bound, index)
    found = find_node(read_shown_tree(bound, text), node)
    return get_text_part(text, found.first, found.last)
end

function read_shown_tree(bound::BoundProgram, text::String)
    tree = read_source(bound.program, text)
    number_nodes!(tree, 1)
    return tree
end

# The thing that the compiler has in a slot, or 0.
function find_slot_thing(bound::BoundProgram, slot::Int)
    name = find_function_name(bound.program, slot)
    if name == 0
        return get_entry(bound.thing_places, slot)
    end
    owner = get_entry(bound.thing_places, name)
    if owner != 0
        for index in bound.things[owner].members
            if bound.things[index].slot == slot
                return index
            end
        end
    end
    return 0
end

# The text of a group, with the comment of the group.
function show_group(bound::BoundProgram, group::Int)
    reading = Reading("", bound.program.names, get_group_comment(bound, group), Definition[], Int[], String[])
    show_members!(bound, reading, group)
    return print_definitions(reading)
end

# The text of the program: the things of each group, in the order of the names of the groups. A comment of a group is only in its own text.
function show_program(bound::BoundProgram)
    reading = Reading("", bound.program.names, "", Definition[], Int[], String[])
    for name in list_groups(bound)
        for group in find_things(bound, name)
            show_members!(bound, reading, group)
        end
    end
    return print_definitions(reading)
end

function show_members!(bound::BoundProgram, reading::Reading, group::Int)
    for index in sort_things(bound, bound.things[group].members)
        # The line of a function says nothing that its methods do not say.
        thing = bound.things[index]
        definition = make_shown_definition(bound, index)
        if thing.kind != NODE_FUNCTION_NAME || length(thing.members) == 0 || length(definition.notes) > 0
            push!(reading.definitions, definition)
        end
    end
end

# The name of each group, sorted.
function list_groups(bound::BoundProgram)
    texts = String[]
    for index in 1:length(bound.things)
        if bound.things[index].kind == KIND_GROUP
            push!(texts, get_shown_name(bound, index))
        end
    end
    sort_texts!(texts)
    return texts
end

# The comment in the content of a group, without its signs. The last line of the content has the number of the group.
function get_group_comment(bound::BoundProgram, group::Int)
    content = bound.things[group].content
    bytes = UInt8[]
    first = 1
    for index in 1:ncodeunits(content)
        if get_byte(content, index) == 10
            if first > 1
                append_byte!(bytes, 10)
            end
            append_text!(bytes, get_text_part(content, first + 2, index - 1))
            first = index + 1
        end
    end
    return make_text(bytes)
end
