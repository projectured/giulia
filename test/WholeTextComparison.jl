# The random comparison of the edits by text: a whole text gives the program of this text, whatever program was there before. The expected text
# comes from the parts of the text, and not from the compiler.

using Giulia: EditException, PART_NAME, PART_PLACE, set_text, set_whole_text, write_program

load_helpers("NamedProgram", "BinderComparison")

"The part of a whole text about one group. Each block is a definition with its comment."
mutable struct GroupText
    name::String
    comment::String
    blocks::Vector{String}
end

copy_groups(groups) = [GroupText(group.name, group.comment, copy(group.blocks)) for group in groups]

"The definitions of a text of a group. No empty line is between two constants, and one is before each method inside a struct."
split_blocks(text) = filter(!isempty, map(String ∘ strip, split(replace(text, r"^(const .*)\n(?=const )"m => s"\1\n\n"), r"\n\n(?! )")))

"The same definitions, with each method of a struct as a block of its own."
list_definitions(blocks) = isempty(blocks) ? String[] : split_blocks(format_text(join(blocks, "\n\n")))

"Read a whole text, as `show` prints it, without the compiler."
function read_groups(text)
    groups = GroupText[]
    for part in split(text, r"(?:\A|(?<=\n\n))# group "; keepempty = false)
        name, rest = split(part, '\n'; limit = 2)
        comment = match(r"^(#.*\n)*", rest).match
        push!(groups, GroupText(name, comment, split_blocks(rest[ncodeunits(comment)+1:end])))
    end
    return groups
end

"The text of some groups, in the order that they have here."
write_groups(groups) = join(("# group $(group.name)\n$(group.comment)\n$(join(group.blocks, "\n\n"))\n" for group in groups), "\n")

drop_numbers(text) = replace(text, r"[₀-₉]+" => "")

const FUNCTION_LINE = r"\Afunction ([A-Za-z_][A-Za-z_0-9]*)([₀-₉]*) end\z"
# The line of a function with a set starts with `keeps(`, and it defines the function as its line without a set.
const DEFINED_NAME = r"^(?:mutable struct |struct |abstract type |const |function |keeps\()([A-Za-z_][A-Za-z_0-9]*)([₀-₉]*)"m

"The name and the types of the arguments of a definition."
function find_head(block)
    line = match(r"^(?!#).*"m, block).match
    startswith(line, "maintains") && return String(split(line, ',')[1]) * ")"
    startswith(line, "precompile(") && return replace(line, ", ()" => "", ", (" => ", ", ",))" => ")", "))" => ")")
    startswith(line, "keeps(") && return chopprefix(split(line, ',')[1], "keeps(") * " end"
    startswith(line, "function") || return String(split(line, ' ')[startswith(line, "mutable") || startswith(line, "abstract") ? 3 : 2])
    endswith(line, " end") && !contains(line, '(') && return chopprefix(line, "function ")
    # An argument without a type takes each value, and its name can be the name of a struct.
    line = replace(line, r"(?<=[(, ])\w+(?=[,)])(?![^{]*})" => "Any")
    return String(replace(line, "function " => "", r"\w+::" => ""))
end

"""
The text of some blocks as the server prints it, with their numbers. A method that calls `new` stands inside the struct with its name when the same group has it, after
the fields and in the order of the group. A method without a number belongs to the struct with its name, also when the struct has a number. `format_text` takes each method out of
its struct. Two constants with only such methods between them stand together without an empty line.
"""
function format_blocks(blocks)
    parts = split(chomp(format_text(join(blocks, "\n\n"))), "\n\n")
    find_struct(name, number) = findfirst(part -> contains(part, Regex("^(mutable )?struct $name$number\\b", "m")), parts)
    owners = map(parts) do part
        found = calls_new(part) ? match(r"^(?:@noinline )?function ([A-Za-z_]\w*?)([₀-₉]*)[({]"m, part) : nothing
        found === nothing ? nothing : something(find_struct(found[1], found[2]), find_struct(found[1], isempty(found[2]) ? "[₀-₉]*" : ""), Some(nothing))
    end
    text = join(map(filter(place -> owners[place] === nothing, eachindex(parts))) do place
        methods = ["\n\n" * replace(part, r"^(?=.)"m => "    ") for (part, owner) in zip(parts, owners) if owner == place]
        isempty(methods) ? parts[place] : chopsuffix(parts[place], "\nend") * join(methods) * "\nend"
    end, "\n\n") * "\n"
    return replace(text, r"^(const .*)\n\n(?=const )"m => s"\1\n")
end

"The text that `show` prints for some groups, without numbers. The line of a function with a method stands there only with a comment."
function make_expected_text(groups)
    # The name of a method of a type in braces, such as `Box{T}(value)`, is the one of the type.
    methods = [split(head, ('(', '{'))[1] for group in groups for head in map(find_head, group.blocks) if contains(head, '(')]
    has_method(name, number) = any(method -> drop_numbers(method) == name && (method == name || isempty(number) || method == name * number), methods)
    text = IOBuffer()
    for group in sort(groups; by = group -> group.name)
        blocks = filter(group.blocks) do block
            line = match(FUNCTION_LINE, block)
            return line === nothing || !has_method(line...)
        end
        position(text) == 0 || print(text, '\n')
        print(text, "# group ", drop_numbers(group.name), '\n', group.comment)
        isempty(blocks) || print(text, '\n', drop_numbers(format_blocks(blocks)))
    end
    return String(take!(text))
end

"Change some random parts of the groups of a whole text."
function change_groups!(random, checked, groups; renamed = Set{String}())
    has_blocks() = any(group -> !isempty(group.blocks), groups)
    function choose_block()
        group = rand(random, filter(group -> !isempty(group.blocks), groups))
        return group, rand(random, eachindex(group.blocks))
    end
    insert_block!(group, block) = insert!(group.blocks, rand(random, 1:length(group.blocks)+1), block)
    for _ in 1:rand(random, 1:4)
        choice = rand(random, 1:10)
        if choice <= 2 && has_blocks()
            group, place = choose_block()
            deleteat!(group.blocks, place)
        elseif choice <= 4 && has_blocks()
            group, place = choose_block()
            block = group.blocks[place]
            deleteat!(group.blocks, place)
            insert_block!(rand(random, groups), block)
        elseif choice <= 6 && !isempty(groups)
            insert_block!(rand(random, groups), make_random_text(random, checked))
        elseif choice == 7 && has_blocks()
            # Another name before the number of a definition, or a definition without its number.
            group, place = choose_block()
            name = choose_name(random, rand(random, ["struct", "abstract", "function", "constant"]))
            group.blocks[place] = replace(group.blocks[place], DEFINED_NAME => rand(random, Bool) ? (line -> drop_numbers(line)) :
                                          (line -> replace(line, r"[A-Za-z_]+(?=[₀-₉]+$)" => name)); count = 1)
            found = match(DEFINED_NAME, group.blocks[place])
            found === nothing || push!(renamed, string(found[1], found[2]))
        elseif choice == 8
            name = rand(random, ["main.gl", "other.gl", "a.gl", "model/new.gl"])
            any(group -> drop_numbers(group.name) == name, groups) || push!(groups, GroupText(name, "", []))
        elseif choice == 9 && length(groups) > 1
            deleteat!(groups, rand(random, eachindex(groups)))
        elseif choice == 10 && !isempty(groups)
            rand(random, groups).comment = rand(random, ["", "# Group $(rand(random, 1:3)).\n", "# One.\n# group two.gl\n"])
        end
    end
    return shuffle(random, groups)
end

"""
The names in a text, each with its number or \"\". A line of a function without a comment does not count, because it stands there only for its place. The
members of a union have the order of their names, because the printer orders them by their texts, and the text of a name that has its thing is a long number.
"""
function list_names(text)
    get_name(member) = replace(member, r"[₀-₉]+" => "")
    text = replace(text, r"Union\{([^{}]*)\}" => found -> "Union{$(join(sort(strip.(split(chop(found; head = 6, tail = 1), ',')); by = get_name), ','))}")
    blocks = filter(block -> !contains(strip(block), FUNCTION_LINE), split(text, r"\n\n(?! )"))
    return [(match[1], match[2]) for block in blocks for match in eachmatch(r"([A-Za-z_][A-Za-z_0-9]*)([₀-₉]*)", block)]
end

"""
Stop when a name of a text with numbers means another thing in a program. `text` is in the order of the groups, and `before` is the program in which it was set.
A definition without a number is the thing of `before` that has its name and its kind. A method without a number in a text that defines a struct or an abstract type with its
name is a method of this type.
"""
function check_numbers(before, after, text)
    names, found = list_names(text), list_names(write_program(after, true))
    map(first, names) == map(first, found) || error("the names differ: $names\n$found")
    for ((name, number), (_, found_number)) in zip(names, found)
        number == found_number || isempty(number) || isempty(found_number) || error("$name$number is $name$found_number now")
    end
    get_kind(line) = startswith(line, "keeps(") ? "function" : String(split(line, ' ')[end-1])
    get_definitions(text) = [(get_kind(match.match), String(match[1]), String(match[2])) for match in eachmatch(DEFINED_NAME, text)]
    definitions, old_definitions, new_definitions = get_definitions(text), get_definitions(write_program(before, true)), Set(get_definitions(write_program(after, true)))
    taken = Set(number for (_, _, number) in definitions)
    # The kind of an abstract type is the word before its name.
    is_type(kind) = kind in ("struct", "type")
    type_names = Set(name for (kind, name, _) in definitions if is_type(kind))
    is_type_name(name, number) = any(kind -> (kind, name, number) in old_definitions, ("struct", "type"))
    for (kind, name, number) in definitions
        isempty(number) || (kind, name, number) in new_definitions || error("$name$number is no $kind now")
        isempty(number) && kind == "function" && name in type_names && continue
        # A name without a number means the thing that the text defines with this name and a number.
        isempty(number) && any(((other_kind, other_name, other_number),) -> other_kind == kind && other_name == name && !isempty(other_number), definitions) && continue
        # A method of a type has the name and the number of the type, and it is no function with this name.
        old_numbers = unique(old_number for (old_kind, old_name, old_number) in old_definitions
                             if old_kind == kind && old_name == name && (kind != "function" || !is_type_name(old_name, old_number)))
        isempty(number) && length(old_numbers) == 1 && isdisjoint(old_numbers, taken) || continue
        (kind, name, only(old_numbers)) in new_definitions || error("$kind $name has lost its number $(only(old_numbers)):\n$text\n--- before:\n$(write_program(before, true))\n--- found:\n$(write_program(after, true))")
    end
end

"Why a whole text can be refused: it defines something two times, or it has a name that does not say which thing it means."
const REFUSALS = r"two times|the name \w+ too|is a variable here|the result needs a name that no argument and no variable has|before it has a value|more than one thing has the name|has more than one field|stands behind the name|there is no thing with the number|already|is no field|is a field|is (a struct|a function|a constant|a method|an abstract type), and the text|is no abstract type, so|needs an argument that takes only structs|is a type parameter|can not be a type parameter|only the type parameters before it|is a method of it, so it has the name|in the braces of a type that only the run knows"

"""
Whether a refusal is about a constructor such as `B{T}(x) where {T}` in the struct `m`, and `m` is one of the definitions that `change_groups!` renamed. The constructor kept the name
of the struct before.
"""
function is_about_renamed_struct(message, renamed)
    found = match(r"`\w+\{…\}` inside the struct (\w+): only the struct has types in braces behind its name; write a `where` behind the arguments of \w+", message)
    return found !== nothing && found[1] in renamed
end

"Do an edit. Return the checked program after it, or the reason why it is refused. `renamed` has the definitions to which the text gives a new name."
function try_edit(edit, checked, seed; renamed = ())
    try
        edited = edit_program(edit, checked, seed)
        return make_checked_program(edited.program, checked), edited
    catch exception
        message = exception isa EditException ? exception.message : exception isa ReadException ? join((error.message for error in exception.errors), "; ") : rethrow()
        contains(message, REFUSALS) || is_about_renamed_struct(message, renamed) || rethrow()
        return message, nothing
    end
end

set_whole(text, group = "") = bound -> Compiler.set_whole_text!(bound, text, group)

"""
Whether an edit changes a program. The text shows a method that calls `new` inside its struct, also when it stands apart from it in the order of the group. So the text put
back can change places in such a group, and no text.
"""
function has_changes(program, edited)
    groups = find_split_groups(program)
    return any(change -> change.part != PART_PLACE || !haskey(program.contents, change.thing) || !(Giulia.get_group(program, change.thing) in groups), edited.changes)
end

"The text of a program in both forms leads back to the same program, and the text of each group too."
function check_way_back(checked, counts)
    for group in read_groups(write_program(checked))
        edited = try
            set_whole_text(checked, write_groups([group]), group.name)
        catch exception
            is_name_unclear(exception, [get_definition_text(checked.program, thing) for thing in keys(checked.program.contents)]) || rethrow()
            continue
        end
        has_changes(checked.program, edited) && error("the text of $(group.name) does not lead back: $(edited.changes)\n$(write_program(checked, true))")
    end
    for has_numbers in (false, true)
        text = write_program(checked, has_numbers)
        isempty(checked.program.contents) && continue
        edited = try
            set_whole_text(checked, text)
        catch exception
            is_name_unclear(exception, [get_definition_text(checked.program, thing) for thing in keys(checked.program.contents)]) || rethrow()
            counts[:unclear] += 1
            continue
        end
        has_changes(checked.program, edited) && error("the text does not lead back: $(edited.changes)\n$text")
        counts[:same] += 1
    end
end

"""
Make random edits of one program. After each one, its whole text changes nothing, and a random change of this text gives the program of the text. Return how often.
"""
function compare_whole_texts(random, edit_count)
    counts = Dict(name => 0 for name in (:edits, :same, :unclear, :changed, :refused, :old_constructors, :from_empty, :groups))
    empty = make_checked_program(Giulia.EMPTY_PROGRAM.program)
    checked = empty
    for _ in 1:edit_count
        arguments, input = choose_random_edit(random, checked)
        arguments == ["set"] && rand(random) < 0.5 && (arguments = ["set", rand(random, ["main.gl", "other.gl", "model/new.gl"])])
        # Two groups can have one name.
        rand(random) < 0.05 && (arguments = ["rename", rand(random, ["main.gl", "other.gl"]), "model/new.gl"])
        after, edited = try_random_edit(random, checked, arguments, input)
        edited === nothing && continue
        counts[:edits] += 1
        checked = after
        check_way_back(checked, counts)
        for has_numbers in (false, true)
            renamed = Set{String}()
            groups = change_groups!(random, checked, read_groups(write_program(checked, has_numbers)); renamed)
            all(group -> isempty(group.blocks), groups) && continue
            after = check_changed_text(random, checked, empty, groups, counts; renamed)
            after === nothing || rand(random) < 0.7 || (checked = after)
        end
        check_changed_group(random, checked, counts)
    end
    return counts
end

function try_random_edit(random, checked, arguments, input)
    try
        edited = edit_program(Giulia.make_edit(arguments[1], arguments[2:end], input), checked, rand(random, UInt64))
        return make_checked_program(edited.program, checked), edited
    catch exception
        exception isa Union{EditException,ReadException} || rethrow()
        return checked, nothing
    end
end

"The words of each error of a program without the numbers of things, sorted. The order of the types in a union can be another one in another program."
list_error_words(checked) = sort!([sort!([word.match for word in eachmatch(r"\w+", drop_numbers(error.message))]) for slot in keys(checked.checks) for error in Giulia.describe_errors(checked, slot)])

"Set a whole text in a program and in an empty one. Return the program after it, or `nothing` when the text is refused."
function check_changed_text(random, checked, empty, groups, counts; renamed)
    text = write_groups(groups)
    has_numbers = contains(text, r"[₀-₉]")
    after, edited = try_edit(set_whole(text), checked, rand(random, UInt64); renamed)
    from_empty, _ = has_numbers ? (nothing, nothing) : try_edit(set_whole(text), empty, rand(random, UInt64); renamed)
    if edited === nothing
        counts[:refused] += 1
        counts[:old_constructors] += is_about_renamed_struct(after, renamed)
        # Only the old program can have more than one thing with a name.
        has_numbers || from_empty isa String || contains(after, "more than one") || error("only the old program refuses the text: $after\n$text")
        return nothing
    end
    expected = make_expected_text(groups)
    # An empty line stands below the comment of a group, also when the group is empty.
    strip(drop_numbers(write_program(after))) == strip(expected) || error("the text gives another program:\n$text\n--- expected:\n$expected\n--- found:\n$(write_program(after))")
    printed = [GroupText(group.name, group.comment, isempty(group.blocks) ? String[] : [format_blocks(group.blocks)]) for group in sort(groups; by = group -> group.name)]
    check_numbers(checked, after, write_groups(printed))
    check_edited_program(after)
    check_way_back(after, counts)
    counts[:changed] += 1
    if !has_numbers
        from_empty isa String && error("only the empty program refuses the text: $from_empty\n$text")
        drop_numbers(write_program(from_empty)) == drop_numbers(write_program(after)) || error("the empty program gets another text:\n$text\n$(write_program(from_empty))")
        list_error_words(from_empty) == list_error_words(after) || error("the empty program has other errors:\n$text\n$(list_error_words(from_empty))\n$(list_error_words(after))")
        # Without `--whole`, the text puts all its definitions into an empty program too.
        added, _ = try_edit(bound -> Compiler.set_text!(bound, text, ""), empty, rand(random, UInt64))
        drop_numbers(write_program(added)) == drop_numbers(write_program(after)) || error("`set` gives another program:\n$text")
        counts[:from_empty] += 1
    end
    return after
end

"A whole group gives what the whole program gives with this group. A definition that another group has moves into this one."
function check_changed_group(random, checked, counts)
    groups = read_groups(write_program(checked))
    isempty(groups) && return
    chosen = rand(random, groups)
    renamed = Set{String}()
    part = change_groups!(random, checked, [GroupText(chosen.name, chosen.comment, copy(chosen.blocks))]; renamed)[1]
    part.name == chosen.name || return
    text = write_groups([part])
    isempty(part.blocks) || rand(random, Bool) || (text = replace(text, r"\A.*\n" => ""))
    after, edited = try_edit(set_whole(text, part.name), checked, rand(random, UInt64); renamed)
    if edited === nothing
        counts[:refused] += 1
        counts[:old_constructors] += is_about_renamed_struct(after, renamed)
        return
    end
    # A new name for a thing is in the other groups too, and the whole text does not say so.
    things = Dict(write_low(number) => thing for (thing, number) in checked.program.short_numbers)
    any(name -> checked.program.names[things[name[2]]] != name[1], eachmatch(r"([A-Za-z_][A-Za-z_0-9]*)([₀-₉]+)", text)) && return
    # The same definition has the same things in its head. In the text of the group, a name does not mean a thing that the text removes.
    function find_thing(name, is_in_part)
        number = match(r"[₀-₉]*$", name).match
        isempty(number) || return things[number]
        found = get_live_things(checked.program, name)
        return length(found) == 1 && !(is_in_part && !haskey(after.program.contents, only(found))) ? only(found) : name
    end
    find_thing_head(block, is_in_part) = replace(find_head(block), r"[A-Za-z_][A-Za-z_0-9]*[₀-₉]*" => name -> find_thing(name, is_in_part))
    heads = Set(find_thing_head(block, true) for block in list_definitions(part.blocks))
    # A method inside a struct stays in its group when the struct goes to the other one.
    list_others(group) = filter(block -> !(find_thing_head(block, false) in heads), list_definitions(group.blocks))
    whole = [group === chosen ? part : GroupText(group.name, group.comment, list_others(group)) for group in groups]
    other, _ = try_edit(set_whole(write_groups(whole)), checked, rand(random, UInt64); renamed)
    if other isa String
        # A name without a number in the other groups can mean another thing than in the text of the group.
        contains(other, r"more than one|two times") || error("only the whole program is refused: $other\n$text")
        counts[:unclear] += 1
        return
    end
    # Another group can use a thing that went away. The use then has the number of this thing, and in a whole text it is a name without a thing.
    # A text that shows a method inside its struct does not say the place that the method has when it stands alone.
    order_methods(program) = [(group.name, group.comment, filter(!calls_new, group.blocks), sort(filter(calls_new, group.blocks))) for group in read_groups(drop_numbers(write_program(program)))]
    order_methods(after) == order_methods(other) || error("the group gives another program:\n$text\n--- expected:\n$(write_program(other))\n--- found:\n$(write_program(after))")
    counts[:groups] += 1
end
