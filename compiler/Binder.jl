# Puts a text into a program. It finds the thing of each name in the text, one time, and the content then has the numbers.

# Split a name such as `wrap~k3f9a2m7qd`. The name is 0 when it is not there, and the number is 0 for a name without one.
struct SplitName
    name::Int
    number::Int
end

function split_name(names::TextTable, name::Int)
    text = get_text(names, name)
    place = find_thing_number(text)
    if place == 0
        return SplitName(name, 0)
    elseif place == 1
        return SplitName(0, name)
    end
    return SplitName(get_number!(names, get_text_part(text, 1, place - 1)), get_number!(names, get_text_part(text, place, ncodeunits(text))))
end

# A text while its things are set.
mutable struct TextEdit
    bound::BoundProgram
    group::Int                               # the place of the group for the things that are new; or 0 until the first one of them
    is_group_named::Bool                     # whether the request names this group
    place::Int                               # the place of the next thing in the text
    last_place::Int
    key_starts::Vector{String}               # the starts of the keys of the new things
end

# The group of new things, when the request names no group.
const MAIN_GROUP = "main.jl"

# Put a text into a program. The things that the program does not have go into the group with the name `group_name`, which is "" when the
# request names none. When the text has errors or the edit is refused, the program can be changed in part.
function set_text!(bound::BoundProgram, text::String, group_name::String)
    reading = read_definitions(text, bound.program.names)
    if length(reading.error_lines) > 0
        bound.error_lines = reading.error_lines
        bound.error_messages = reading.error_messages
        return
    end
    group = 0
    if group_name != ""
        group = find_group!(bound, group_name)
        if group == 0
            return
        end
    end
    edit = TextEdit(bound, group, group != 0, 0, 2 * length(reading.definitions), String[])
    if reading.comment != "" && group == 0
        refuse!(bound, "the first comment belongs to a group; name the group, or remove the empty line after the comment")
    elseif reading.comment != ""
        set_content!(bound, group, make_group_content(bound, group, reading.comment))
    end
    # Each thing of the text exists before the first use gets its thing. So a use can mean a thing that comes later in the text. A
    # method stands behind its function, so each definition has two places.
    owners = Int[]
    for index in 1:length(reading.definitions)
        if bound.fault == ""
            edit.place = 2 * index - 1
            push!(owners, find_defined_thing!(edit, reading.definitions[index]))
        end
    end
    for index in 1:length(reading.definitions)
        if bound.fault == ""
            edit.place = 2 * index
            set_definition_text!(edit, reading.definitions[index], owners[index])
        end
    end
end

# The content of a group: its comment, and a last line with its number.
function make_group_content(bound::BoundProgram, group::Int, comment::String)
    names = bound.program.names
    printer = Printer(names, Note[], UInt8[], 0, 0, false)
    if comment != ""
        print_comment_lines!(printer, comment)
    end
    thing = bound.things[group]
    print!(printer, combine_texts(["# ", get_text(names, thing.number)]))
    return make_text(printer.bytes)
end

# Refuse the edit because more than one thing has a name.
function refuse_shared_name!(bound::BoundProgram, name::Int, things::Vector{Int})
    refuse!(bound, combine_texts(["more than one thing has the name ", get_text(bound.program.names, name), ": ", list_things(bound, things),
                                  "; write one of them, as `var\"", get_exact_name(bound, things[1]), "\"`"]))
end

function list_things(bound::BoundProgram, things::Vector{Int})
    texts = String[]
    for index in things
        push!(texts, get_exact_name(bound, index))
    end
    sort_texts!(texts)
    return join_texts(texts, ", ")
end

# The thing of a name in the text, or 0 when no thing has it.
function find_used_thing!(bound::BoundProgram, name::Int)
    names = bound.program.names
    parts = split_name(names, name)
    if parts.number != 0
        return find_numbered_thing!(bound, parts.number)
    end
    entry = get_named_things!(bound, name)
    if length(entry.things) > 1
        refuse_shared_name!(bound, name, entry.things)
        return 0
    elseif length(entry.things) == 0
        return 0
    end
    return entry.things[1]
end

# The thing with a number that a text has. A thing that was deleted counts while something uses it.
function find_numbered_thing!(bound::BoundProgram, number::Int)
    index = get_entry(bound.thing_places, number)
    if index != 0
        thing = bound.things[index]
        if is_live(thing) || length(thing.users) > 0
            return index
        end
    end
    refuse!(bound, combine_texts(["there is no thing with the number ", get_text(bound.program.names, number)]))
    return 0
end

function describe_kind(kind::Int)
    if kind == NODE_STRUCT || kind == NODE_MUTABLE_STRUCT
        return "struct"
    elseif kind == NODE_CONSTANT
        return "constant"
    elseif kind == KIND_GROUP
        return "group"
    elseif kind == NODE_FUNCTION
        return "method"
    end
    return "function"
end

# Find the struct, the constant or the function that a definition is about, or make it. A name with the number of a thing can be a new
# name for this thing.
function find_defined_thing!(edit::TextEdit, definition::Definition)
    bound = edit.bound
    names = bound.program.names
    kind = definition.tree.kind
    if kind == NODE_FUNCTION
        kind = NODE_FUNCTION_NAME
    end
    index = find_used_thing!(bound, definition.tree.name)
    parts = split_name(names, definition.tree.name)
    if bound.fault != ""
        return 0
    elseif index == 0
        index = get_thing!(bound, make_thing_number!(bound))
        set_name!(bound, index, parts.name)
    end
    thing = bound.things[index]
    if !is_live(thing)
        # The content comes later, but a function has no other one.
        if kind == NODE_FUNCTION_NAME
            set_content!(bound, index, print_content(names, make_node(kind, thing.number, Node[]), Note[]))
        else
            set_kind!(bound, index, kind)
        end
        if edit.group == 0
            edit.group = find_group!(bound, MAIN_GROUP)
        end
        add_to_group!(edit, index, edit.group)
    elseif describe_kind(thing.kind) != describe_kind(kind) || is_field(thing)
        refuse!(bound, combine_texts([get_text(names, definition.tree.name), " is a ", describe_thing_kind(thing), ", and the text has a ", describe_kind(kind),
                                      " with this name"]))
        return 0
    end
    if parts.name != 0
        set_name!(bound, index, parts.name)
    end
    return index
end

function describe_thing_kind(thing::Thing)
    if is_field(thing)
        return "field"
    end
    return describe_kind(thing.kind)
end

# The text of a definition, without the end of its last line.
function print_content(names::TextTable, tree::Node, notes::Vector{Note})
    text = print_definition(names, tree, notes)
    return get_text_part(text, 1, ncodeunits(text) - 1)
end

# Put a new thing at the end of a group. The new things of one text have the order of the text.
function add_to_group!(edit::TextEdit, index::Int, group::Int)
    bound = edit.bound
    chance_count = KEY_BASE * KEY_BASE
    if group != edit.group
        set_place!(bound, index, group, make_counted_key(make_key_start(find_last_key(bound, group), draw_chance!(bound, chance_count)), 1))
        return
    end
    last = ""
    if length(edit.key_starts) == 0
        last = find_last_key(bound, group)
    end
    while length(edit.key_starts) * START_COUNT < edit.last_place
        last = make_key_start(last, draw_chance!(bound, chance_count))
        push!(edit.key_starts, last)
    end
    start = edit.key_starts[div(edit.place - 1, START_COUNT) + 1]
    set_place!(bound, index, group, make_counted_key(start, rem(edit.place - 1, START_COUNT) + 1))
end

function find_last_key(bound::BoundProgram, group::Int)
    last = ""
    for index in bound.things[group].members
        thing = bound.things[index]
        if is_before(last, thing.key)
            last = thing.key
        end
    end
    return last
end

# Bind each name of a definition, and give the thing its content. `owner` is the struct, the constant or the function.
function set_definition_text!(edit::TextEdit, definition::Definition, owner::Int)
    bound = edit.bound
    names = bound.program.names
    tree = definition.tree
    for use in collect_uses(names, tree)
        if use.role == USE_OWNER
            thing = bound.things[owner]
            tree.name = thing.number
        elseif use.role == USE_MEMBER
            use.node.name = find_defined_field!(bound, owner, use.node)
        elseif use.role == USE_FIELD
            bind_field_number!(bound, use.node)
        else
            index = find_used_thing!(bound, get_used_name(names, use))
            if index != 0
                thing = bound.things[index]
                set_used_name!(names, use, thing.number)
            end
        end
        if bound.fault != ""
            return
        end
    end
    index = owner
    if tree.kind == NODE_FUNCTION
        index = find_method!(edit, owner, find_slot(names, tree))
    elseif is_struct(tree)
        check_fields!(bound, tree)
    end
    if bound.fault != ""
        return
    elseif has_number(bound.given_things, index)
        refuse!(bound, combine_texts(["the text defines ", get_text(names, definition.slot), " two times"]))
        return
    end
    push!(bound.given_things, index)
    set_content!(bound, index, print_content(names, tree, definition.notes))
end

# The method of a function with a slot. A new one goes into the group that the request names, or beside its function.
function find_method!(edit::TextEdit, owner::Int, slot::Int)
    bound = edit.bound
    for index in bound.things[owner].members
        method = bound.things[index]
        if method.slot == slot
            return index
        end
    end
    index = get_thing!(bound, make_thing_number!(bound))
    group = edit.group
    if !edit.is_group_named
        group = bound.things[owner].group
    end
    add_to_group!(edit, index, group)
    return index
end

# The number of a field that a struct defines. Without a number, it is the field of this struct with this name, or a new one.
function find_defined_field!(bound::BoundProgram, owner::Int, node::Node)
    names = bound.program.names
    parts = split_name(names, node.name)
    if parts.number != 0
        index = find_numbered_thing!(bound, parts.number)
        if index == 0
            return 0
        end
        field = bound.things[index]
        if field.kind != KIND_NONE || field.owner != 0 && field.owner != owner
            refuse!(bound, combine_texts([get_text(names, node.name), " is no field of this struct"]))
            return 0
        end
        if parts.name != 0
            set_name!(bound, index, parts.name)
        end
        return parts.number
    end
    found = Int[]
    for index in bound.things[owner].members
        field = bound.things[index]
        if field.name == node.name
            push!(found, index)
        end
    end
    if length(found) > 1
        refuse_shared_name!(bound, node.name, found)
        return 0
    elseif length(found) == 1
        field = bound.things[found[1]]
        return field.number
    end
    number = make_thing_number!(bound)
    set_name!(bound, get_thing!(bound, number), node.name)
    return number
end

# A struct can not have one field two times, such as once with its number and once without it.
function check_fields!(bound::BoundProgram, tree::Node)
    fields = Int[]
    for field in tree.children
        if has_number(fields, field.name)
            refuse!(bound, combine_texts(["the text has the field ", get_exact_name(bound, get_thing!(bound, field.name)), " two times"]))
        end
        push!(fields, field.name)
    end
end

# The use of a field with a number keeps only the number. One without a number waits for the type of its object.
function bind_field_number!(bound::BoundProgram, node::Node)
    parts = split_name(bound.program.names, node.name)
    if parts.number != 0
        index = find_numbered_thing!(bound, parts.number)
        if index != 0 && bound.things[index].kind != KIND_NONE
            refuse!(bound, combine_texts([get_text(bound.program.names, node.name), " is no field"]))
        end
        node.name = parts.number
    end
end

# ---------------------------------------------------------------------------------------------------------------- the end of an edit

# Put another name into the uses of a content. `is_field` says whether the uses of fields or the others change.
function change_uses!(bound::BoundProgram, index::Int, from::Int, to::Int, is_field::Bool)
    names = bound.program.names
    definition = read_content(bound, index)
    for use in collect_uses(names, definition.tree)
        if use.role != USE_OWNER && use.role != USE_MEMBER && (use.role == USE_FIELD) == is_field && get_used_name(names, use) == from
            set_used_name!(names, use, to)
        end
    end
    set_content!(bound, index, print_content(names, definition.tree, definition.notes))
end

# Bind each name without a number that exactly one thing has now.
function bind_open_names!(bound::BoundProgram)
    for name in bound.changed_names
        entry = get_named_things!(bound, name)
        if length(entry.things) == 1
            thing = bound.things[entry.things[1]]
            for user in copy(entry.users)
                change_uses!(bound, user, name, thing.number, false)
            end
        end
    end
    bound.changed_names = Int[]
end

# The answer of the compiler about a method.
function read_method_answer(bound::BoundProgram, index::Int)
    program = bound.program
    question = program.questions[get_question!(program, ASK_FUNCTION, bound.things[index].slot)]
    return read_function_answer(program, get_text(program.answers, question.answer))
end

# Bind the uses of fields whose object has a type with exactly one field of this name. Return whether a content changed.
function bind_open_fields!(bound::BoundProgram)
    has_changed = false
    for index in copy(bound.open_field_users)
        answer = read_method_answer(bound, index)
        definition = Definition(0, make_node(NODE_NONE, 0, Node[]), 0, 0, 0, Note[])
        for place in 1:length(answer.field_nodes)
            if definition.tree.kind == NODE_NONE
                definition = read_content(bound, index)
            end
            node = find_node(definition.tree, answer.field_nodes[place])
            is_open = find_thing_number(get_text(bound.program.names, node.name)) == 0
            if is_open && answer.field_names[place] != 0
                node.name = answer.field_names[place]
            elseif is_open && has_number(bound.given_things, index)
                refuse!(bound, write_names(bound, answer.error_messages[find_error(answer, answer.field_nodes[place])]))
            end
        end
        if definition.tree.kind != NODE_NONE
            content = print_content(bound.program.names, definition.tree, definition.notes)
            has_changed = has_changed || content != bound.things[index].content
            set_content!(bound, index, content)
        end
    end
    return has_changed
end

# The place of the error at a node.
function find_error(answer::FunctionAnswer, node::Int)
    for index in 1:length(answer.error_nodes)
        if answer.error_nodes[index] == node
            return index
        end
    end
    error("there is no error at this node")
end

# End an edit: bind what has a thing now, and check the methods. The questions of the compiler then have their answers.
function finish_edit!(bound::BoundProgram)
    if bound.fault != "" || length(bound.error_lines) > 0
        return
    end
    bind_open_names!(bound)
    check_methods!(bound)
    if bound.fault != ""
        return
    end
    update_program!(bound.program)
    while bind_open_fields!(bound) && bound.fault == ""
        update_program!(bound.program)
    end
    forget_names!(bound)
end

# A function can not have two methods with the same types.
function check_methods!(bound::BoundProgram)
    for index in bound.changed_things
        thing = bound.things[index]
        if thing.kind == NODE_FUNCTION
            for other in bound.things[thing.owner].members
                if other != index && bound.things[other].slot == thing.slot
                    refuse!(bound, combine_texts(["the function has another method ", get_exact_name(bound, index), " already"]))
                end
            end
        end
    end
end

# A deleted thing has a name only while something uses it.
function forget_names!(bound::BoundProgram)
    for index in bound.released_things
        forget_name!(bound, index)
    end
    for index in copy(bound.changed_things)
        forget_name!(bound, index)
    end
    bound.released_things = Int[]
end

function forget_name!(bound::BoundProgram, index::Int)
    thing = bound.things[index]
    if !is_live(thing) && length(thing.users) == 0
        set_name!(bound, index, 0)
    end
end
