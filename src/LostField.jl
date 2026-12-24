# The open uses, the texts and the symbols that a command leaves behind when it takes the name of a field from a struct, as `server/LostField.gl` finds them.

"""
A definition with open uses of a field that its struct does not have any more; or, with `is_text`, with texts or symbols that are equal to the old name. `field` and `slot` are as
the answer names them. `definitions` has it with its long numbers, and for a constant also the definitions that use it. `found` has the starts of the names in the record of a test
that count for it: `found size(Label`, and for a text also `found (Label`, which stands for all names of the struct. `codes` has the codes of the definition in which the compiler
answers a use, so their runs look for no name.
"""
struct LostUse
    is_text::Bool
    field::String
    slot::String
    lines::Vector{String}
    definitions::Vector{String}
    codes::Vector{String}
    found::Vector{String}
end

describe_lost_use(use::LostUse, count::Int = 0) = (; use.slot, use.lines, tests = count)

has_name_text(text::String, name::String) = contains(text, "\"$name\"") || contains(text, ":$name")

is_struct(content) = content !== nothing && content.definition isa StructDefinition

"Some things and the fields that each struct among them has in a program. A field that its struct does not have any more keeps its name while a use has its number, so only the struct changed."
function add_struct_fields(program::Program, things)
    get_fields(thing) = is_struct(get(program.contents, thing, nothing)) ? [field.name for field in program.contents[thing].definition.fields] : String[]
    return unique(Iterators.flatten([thing; get_fields(thing)] for thing in things))
end

"The fields among some things of an older program whose name their struct does not have now: the struct and the name."
function find_lost_fields(before::Program, after::Program, things)
    fields = Set{NTuple{2,String}}()
    for thing in things
        name = get(before.names, thing, nothing)
        owner = name === nothing ? nothing : find_field_owner(before, thing)
        (owner === nothing || !is_struct(get(after.contents, owner, nothing))) && continue
        has_name(field) = get(after.names, field.name, nothing) == name
        any(has_name, after.contents[owner].definition.fields) || push!(fields, (owner, name))
    end
    return fields
end

"""
The fields in the program from which a merge took its parts whose name their struct does not have now. Only the names count that one of some definitions looks for, because the
search for the struct of a field reads each struct.
"""
function find_lost_source_fields(bound, source::Program, after::Program, definitions::Set{Int})
    has_texts = !isempty(Compiler.load_name_value_users!(bound))
    asked = Set(bound.program.names.texts[name] for definition in definitions for name in Compiler.list_asked_names(bound, definition, has_texts))
    return find_lost_fields(source, after, [thing for (thing, name) in source.names if name in asked])
end

"The names that fields got or lost."
function find_changed_field_names(before::CheckedProgram, after::CheckedProgram, changes::Vector{PartChange})
    names = Set{String}()
    for thing in unique(change.thing for change in changes)
        old, new = get(before.program.names, thing, nothing), get(after.program.names, thing, nothing)
        old != new && any(program -> find_field_owner(program, thing) !== nothing, (before.program, after.program)) && union!(names, filter(!isnothing, [old, new]))
    end
    return names
end

"""
The open uses that can mean the fields that some changes took away. The uses of one field are together, in the order of the program. `source` is the program from which a merge
took its parts. When only this program had the name, the branch got the new name before, so only the definitions that the merge brought count.
"""
function find_lost_uses(before::CheckedProgram, after::CheckedProgram, changes::Vector{PartChange}, source::Union{Program,Nothing})
    fields = find_lost_fields(before.program, after.program, add_struct_fields(before.program, [change.thing for change in changes]))
    isempty(fields) && source === nothing && return LostUse[]
    return use_things(after) do bound
        (; names) = bound.program
        uses = LostUse[]
        brought = Set(get_index(bound, change.thing) for change in changes if change.part in (PART_CONTENT, PART_REQUIRES, PART_PROVIDES, PART_DECLARES))
        source_fields = source === nothing ? empty(fields) : setdiff(find_lost_source_fields(bound, source, after.program, brought), fields)
        for (owner, name) in union(fields, source_fields)
            field = Compiler.FieldReference(get_index(bound, owner), Compiler.get_number!(names, name))
            users = collect(Compiler.load_field_users!(bound, field.name))
            (owner, name) in source_fields && filter!(in(brought), users)
            # Code can compare a text with each name that `fieldnames` gives.
            function add_uses!(found, is_text)
                starts = [Compiler.FOUND_NAME_START * looked * "($owner" for looked in (is_text ? (name, "") : (name,))]
                for use in found
                    slot, lines = Compiler.show_slot(bound, use.thing), collect(Compiler.find_node_lines(bound, use.thing, use.nodes))
                    push!(uses, LostUse(is_text, Compiler.show_field_reference(bound, field), slot, lines, Compiler.list_run_slots(bound, use.thing), names.texts[use.codes], starts))
                end
            end
            add_uses!(Compiler.find_lost_field_uses(bound, field, users), false)
            isempty(Compiler.load_name_value_users!(bound)) && continue
            things = [get_index(bound, thing) for thing in keys(after.program.contents) if has_name_text(join_definition(after.program.contents[thing].text, get_side_parts(after.program, thing)...), name)]
            (owner, name) in source_fields && filter!(in(brought), things)
            add_uses!(Compiler.find_name_texts(bound, field.name, things), true)
        end
        return sort!(uses; by = use -> use.field)
    end
end

"""
Count for each use the tests of a report that ran now, that used the definition, and that looked for the name in the struct. For a text, a test that read all names of the struct counts too. So does a
test that used a code in which the compiler answers the use.
"""
function count_use_tests(report::TestReport, uses::Vector{LostUse})
    counts = zeros(Int, length(uses))
    isempty(uses) && return counts
    # A struct with type parameters has its braces behind its number.
    has_looked(result, use) = any(name -> any(start -> startswith(name, start) && name[ncodeunits(start)+1] in (')', '{'), use.found), result.selections)
    find_definition(names, program, slot) = (number = Compiler.find_text_definition(program, Compiler.get_number!(names, slot)); number == 0 ? "" : names.texts[number])
    for result in report.results
        result.test in report.ran || continue
        looked = findall(use -> has_looked(result, use), uses)
        answered = findall(use -> !isdisjoint(use.codes, result.used_slots), uses)
        foreach(place -> counts[place] += 1, setdiff(answered, looked))
        isempty(looked) && continue
        definitions = @lock COMPILER_LOCK begin
            (; program) = use_questions!(report.checked)
            Set(find_definition(program.names, program, slot) for slot in result.used_slots)
        end
        foreach(place -> counts[place] += !isdisjoint(uses[place].definitions, definitions), looked)
    end
    return counts
end
