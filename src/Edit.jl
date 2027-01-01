# The edits of a program. The binder in `compiler/Binder.gl` and `compiler/Edit.gl` makes them, and gives each use its thing.

"A request asks for an edit that a program can not take."
struct EditException <: Exception
    message::String
end

Base.showerror(io::IO, exception::EditException) = print(io, "EditException: ", exception.message)

"""
A program after an edit. `changes` counts from the program before it. `given` holds the things whose content came with the request; the
content of each other one changed because its names have a thing now.
"""
struct EditedProgram
    program::Program
    changes::Vector{PartChange}
    given::Set{String}
end

"A number from chance. The long numbers of the new things of an edit come from it."
draw_seed() = open(file -> read(file, UInt64), "/dev/urandom")

edit_program(edit::Function, checked::CheckedProgram, seed::UInt64 = draw_seed(), last_number::Ref{Int} = find_last_number(checked.program)) =
    edit_program(edit, checked.questions, checked.program, seed, last_number)

"The largest short number of a program."
find_last_number(program::Program) = Ref(maximum(number -> parse(Int, number), values(program.short_numbers); init = 0))

"""
Edit a program with a function that gets its things in the memory of the compiler. The function can return an exception, which refuses the edit. Throw
a `ReadException` when a text has errors, and an `EditException` when the program can not take the edit.

The new things get the short numbers after `last_number`. All edits of a store share this counter, so no two things of a store get the same number.
"""
edit_program(edit::Function, questions::Questions, program::Program, seed::UInt64, last_number::Ref{Int}) = @lock COMPILER_LOCK begin
    (; bound) = use_program!(questions, program)
    refusal = nothing
    edited = try
        Compiler.start_edit!(bound, seed, last_number[])
        refusal = edit(bound)
        refusal isa Exception || Compiler.finish_edit!(bound)
        make_edited_program(program, bound)
    catch
        restart!(questions)
        rethrow()
    end
    # The compiler has the things of a refused edit too. The next use of the program before it takes them back.
    set_known!(questions, edited.program, Set(change.thing for change in edited.changes))
    isempty(bound.error_lines) || throw(ReadException(map(CodeError, bound.error_lines, bound.error_messages)))
    isempty(bound.fault) || throw(EditException(bound.fault))
    refusal isa Exception && throw(refusal)
    last_number[] = bound.last_short_number
    return edited
end

function make_edited_program(program::Program, bound::Compiler.BoundProgram)
    (; texts) = bound.program.names
    get_number(index) = texts[bound.things[index].number]
    changes, contents = PartChange[], Dict{String,Content}()
    for index in bound.changed_things
        thing, number = bound.things[index], get_number(index)
        name, place = thing.name == 0 ? nothing : texts[thing.name], Compiler.get_place(bound, index)
        name == get_version(program, number, PART_NAME) || push!(changes, PartChange(number, PART_NAME, name))
        place = isempty(place) ? nothing : place
        place == get_version(program, number, PART_PLACE) || push!(changes, PartChange(number, PART_PLACE, place))
        short_number = thing.short_number == 0 ? nothing : string(thing.short_number)
        short_number == get_version(program, number, PART_SHORT_NUMBER) || push!(changes, PartChange(number, PART_SHORT_NUMBER, short_number))
        for (part, text) in ((PART_REQUIRES, thing.requires), (PART_PROVIDES, thing.provides), (PART_DECLARES, thing.declares), (PART_KEEPS, thing.keeps))
            version = isempty(text) ? nothing : text
            version == get_version(program, number, part) || push!(changes, PartChange(number, part, version))
        end
        text = thing.content
        hash = isempty(text) ? nothing : compute_hash(text)
        hash == get_version(program, number, PART_CONTENT) && continue
        push!(changes, PartChange(number, PART_CONTENT, hash))
        hash === nothing || (contents[hash] = make_content(text, hash))
    end
    return EditedProgram(apply_changes(change -> contents[change.version], program, changes), changes, Set(map(get_number, bound.given_things)))
end

# The text of a program starts with a line such as `# program 12`. It is not a part of the program, and the numbers of the lines stay.
remove_head(text::String) = replace(text, r"^# program \d+.*" => ""; count = 1)

"Put a text into a checked program. New things go into a group, or into `main.gl`, or beside their function."
set_text(checked::CheckedProgram, text::String, group::String = "") = edit_program(bound -> Compiler.set_text!(bound, remove_head(text), group), checked)

"Make the program of a text, or the group of a text. A definition that the text does not have goes away."
set_whole_text(checked::CheckedProgram, text::String, group::String = "") =
    edit_program(bound -> Compiler.set_whole_text!(bound, remove_head(text), group), checked)

# ------------------------------------------------------------------------------------------------------------------------- shown names

"""
Put the names into each text of a value that has the long numbers of things, as a person sees them in a program. `before` is a program that can
have names of things that this one does not have. A text that has its names already stays.
"""
function show_names(checked::CheckedProgram, value, before::Program = checked.program)
    texts = String[]
    replace_texts(text -> (push!(texts, text); text), value)
    isempty(texts) && return value
    shown = @lock COMPILER_LOCK Compiler.write_names(use_questions!(checked).bound, join(texts, '\0'))
    names = Iterators.Stateful(eachsplit(shown, '\0'))
    return replace_texts(_ -> add_old_names(String(popfirst!(names)), before), value)
end

"""
Put the names of a program into the places of the long numbers that are left in a text. The types of a union that gets a name have the order of a print, as `write_stored_names` of the server in the
language gives it: `Missing` and `Nothing` first, and then the others in the order of their names.
"""
function add_old_names(text::AbstractString, before::Program)
    contains(text, '~') || return String(text)
    with_unions = replace(text, r"(?<![\w])Union\{((?:[^{}]|(\{(?:[^{}]|(?2))*\}))*)\}" => union -> add_old_members(union, before))
    return replace(with_unions, r"~[a-z][a-z0-9]{9}" => number -> get(before.names, number, number))
end

function add_old_members(union::AbstractString, before::Program)
    contains(union, '~') || return String(union)
    # A comma inside of other braces or of the arguments of a closure divides no types of this union.
    members = [add_old_names(found.match, before) for found in eachmatch(r"(?:[^{}(),]|(\{(?:[^{}]|(?1))*\})|(\((?:[^()]|(?2))*\)))+", chop(union; head = ncodeunits("Union{"), tail = 1))]
    any(contains('~'), members) || sort!(members; by = member -> (!(member in ("Missing", "Nothing")), Compiler.show_function_types(member)))
    return "Union{$(join(members, ','))}"
end

"Sort slots by the names that a person sees, because the long numbers of things have no order that means something."
sort_by_names!(checked::CheckedProgram, slots::Vector{String}) = permute!(slots, sortperm(show_names(checked, slots)))

find_obstacles(checked::CheckedProgram) = find_obstacles(checked.checks, slots -> sort_by_names!(checked, slots), selection -> list_possible_slots(checked, selection))

"The slots that the call of a slot such as `select f(Any)` can call. The slot has no code when one of the methods has an error, and then its check names none of them."
list_possible_slots(checked::CheckedProgram, selection::String) = @lock COMPILER_LOCK begin
    (; program) = use_questions!(checked)
    call = Compiler.get_inner_slot(program.names, Compiler.get_number!(program.names, selection))
    Compiler.find_answer!(program, Compiler.get_question!(program, Compiler.ASK_POSSIBLE_SLOTS, call))
    return String.(split(Compiler.ask(program, Compiler.ASK_POSSIBLE_SLOTS, call), '\n'; keepempty = false))
end

replace_texts(_, value) = value
# `Typeof {length}` has no long number, because the function belongs to the language.
replace_texts(change::Function, text::String) = contains(text, '~') || contains(text, Compiler.NAMED_FUNCTION_TYPE_START) ? change(text) : text
replace_texts(change::Function, values::Vector) = [replace_texts(change, value) for value in values]
replace_texts(change::Function, values::NamedTuple) = map(value -> replace_texts(change, value), values)

"The text of a program, as an agent reads it. With `has_numbers`, each definition and each field has its number, as in the files of git."
write_program(checked::CheckedProgram, has_numbers::Bool = false) = @lock COMPILER_LOCK Compiler.show_program(use_questions!(checked).bound, has_numbers)

"The text of a definition or of a group, or `nothing` when the program has no such thing."
show_text(checked::CheckedProgram, thing::String, has_numbers::Bool = false) = @lock COMPILER_LOCK begin
    haskey(checked.program.contents, thing) || return nothing
    (; bound) = use_questions!(checked)
    index = get_index(bound, thing)
    return bound.things[index].kind == Compiler.KIND_GROUP ? Compiler.show_group(bound, index, has_numbers) : Compiler.show_thing(bound, index, has_numbers)
end

get_index(bound::Compiler.BoundProgram, thing::String) = Compiler.get_thing!(bound, Compiler.get_number!(bound.program.names, thing))

"How an answer names a thing, before it gets its names: a method as `wrap(Int)`, and a field as `State.speed`."
function get_thing_slot(program::Program, thing::String)
    content = get(program.contents, thing, nothing)
    content === nothing || return content.definition === nothing ? thing : get_slot(content.definition)
    owner = find_field_owner(program, thing)
    return owner === nothing ? thing : "$owner.$thing"
end

"The number of the struct that has a field, or `nothing`."
find_field_owner(program::Program, field::String) =
    findfirst(content -> content.definition isa StructDefinition && any(other -> other.name == field, content.definition.fields), program.contents)

"""
The things that a text of a request means, such as `wrap`, `wrap(Int)` or `motion.gl`. The result has their numbers.
"""
find_things(checked::CheckedProgram, reference::String) = @lock COMPILER_LOCK begin
    (; bound) = use_questions!(checked)
    [bound.program.names.texts[bound.things[index].number] for index in Compiler.find_things(bound, reference)]
end
