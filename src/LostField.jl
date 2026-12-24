# The open uses that a command leaves behind when it takes the name of a field from a struct, as `server/LostField.gl` finds them.

"""
A definition with open uses of a field that its struct does not have any more. `field` and `slot` are as the answer names them, and `definition` has its long numbers. `found`
is the start of the name for this field and struct in the record of a test, such as `found size(Label`.
"""
struct LostUse
    field::String
    slot::String
    lines::Vector{String}
    definition::String
    found::String
end

describe_lost_use(use::LostUse, count::Int = 0) = (; use.slot, use.lines, tests = count)

is_struct(content) = content !== nothing && content.definition isa StructDefinition

"The fields whose name their struct had before some changes and does not have now: the struct and the name."
function find_lost_fields(before::Program, after::Program, changes::Vector{PartChange})
    fields = Set{NTuple{2,String}}()
    for (; thing) in changes
        owner, name = find_field_owner(before, thing), get(before.names, thing, nothing)
        (owner === nothing || name === nothing || !is_struct(get(after.contents, owner, nothing))) && continue
        has_name(field) = get(after.names, field.name, nothing) == name
        any(has_name, after.contents[owner].definition.fields) || push!(fields, (owner, name))
    end
    return fields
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

"The open uses that can mean the fields that some changes took away. The uses of one field are together, in the order of the program."
function find_lost_uses(before::CheckedProgram, after::CheckedProgram, changes::Vector{PartChange})
    fields = find_lost_fields(before.program, after.program, changes)
    isempty(fields) && return LostUse[]
    return use_things(after) do bound
        (; names) = bound.program
        uses = LostUse[]
        for (owner, name) in fields
            field = Compiler.FieldReference(get_index(bound, owner), Compiler.get_number!(names, name))
            for use in Compiler.find_lost_field_uses(bound, field)
                slot, lines = Compiler.show_slot(bound, use.thing), collect(Compiler.find_node_lines(bound, use.thing, use.nodes))
                push!(uses, LostUse(Compiler.show_field_reference(bound, field), slot, lines, names.texts[bound.things[use.thing].slot], "$(Compiler.FOUND_NAME_START)$name($owner"))
            end
        end
        return sort!(uses; by = use -> use.field)
    end
end

"Count for each use the tests of a report that ran now, that used the definition, and that looked for the name in the struct."
function count_use_tests(report::TestReport, uses::Vector{LostUse})
    counts = zeros(Int, length(uses))
    isempty(uses) && return counts
    # A struct with type parameters has its braces behind its number.
    has_looked(result, use) = any(name -> startswith(name, use.found) && name[ncodeunits(use.found)+1] in (')', '{'), result.selections)
    find_definition(names, program, slot) = (number = Compiler.find_code_definition(program, Compiler.get_number!(names, slot)); number == 0 ? "" : names.texts[number])
    for result in report.results
        result.test in report.ran || continue
        looked = findall(use -> has_looked(result, use), uses)
        isempty(looked) && continue
        definitions = @lock COMPILER_LOCK begin
            (; program) = use_questions!(report.checked)
            Set(find_definition(program.names, program, slot) for slot in result.used_slots)
        end
        foreach(place -> counts[place] += uses[place].definition in definitions, looked)
    end
    return counts
end
