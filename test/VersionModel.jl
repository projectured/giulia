# The second description of the versions of the definitions, which `server/Version.gl` numbers. It keeps the state of each version for ever, also when a `collect` deleted
# the programs with it, so it finds each number that means two things.

load_helpers("MergeComparison", "NewServerUse")

using Giulia: FunctionDefinition, StructDefinition

# The part of a thing with the number of its version, as in `server/Version.gl`.
const PART_VERSION = 10

"""
The versions of the definitions of a program, from those of its parent and its own rows. A definition without a row has version 1, and it is not here. A `collect` that gives a program another parent
writes the version 0 for a definition that has a row in the parent and none in the program.
"""
function read_versions(folder, number, parent_versions)
    rows = run_store_query(folder, "SELECT texts.text, version FROM changes JOIN texts ON texts.number = thing WHERE program = ? AND part = ?", number, PART_VERSION)
    return merge(parent_versions, Dict{String,Int}(thing => max(version, 1) for (thing, version) in rows))
end

"The number of the function or the type of a method, or `nothing` for a function of the language and for each other definition."
function find_owner(content)
    content.definition isa FunctionDefinition || return nothing
    found = match(r"^~\w+", content.definition.name)
    return found === nothing ? nothing : String(found.match)
end

"""
What each definition of a program says, as its version covers it: its text, its side parts, the names of the fields of a struct, and the versions of the methods of a function or a type.
"""
function describe_states(program, versions)
    methods = Dict{String,Vector{Pair{String,Int}}}()
    for (thing, content) in program.contents
        owner = find_owner(content)
        owner === nothing || push!(get!(() -> [], methods, owner), thing => get(versions, thing, 1))
    end
    return Dict(thing => (content.text, [get_part(program, thing, part) for part in SIDE_PARTS],
                          content.definition isa StructDefinition ? [get(program.names, field.name, field.name) for field in content.definition.fields] : String[],
                          sort!(get(methods, thing, Pair{String,Int}[])))
                for (thing, content) in program.contents if !Giulia.is_group(content))
end

"A program with the versions and the states of its definitions, and the numbers of the programs from which it was made, each one with the thing for which it counts, or `:all`."
struct VersionedProgram
    parent::Int
    origins::Vector{Tuple{Int,Symbol}}
    versions::Dict{String,Int}
    states::Dict{String,Any}
end

"All programs that a store ever had, the state of each version of each definition, and the largest version of each definition."
struct VersionHistory
    programs::Dict{Int,VersionedProgram}
    states::Dict{Tuple{String,Int},Any}
    largest::Dict{String,Int}
end
VersionHistory() = VersionHistory(Dict(0 => VersionedProgram(0, [], Dict(), Dict())), Dict(), Dict())

"Describe a version of a definition for an error."
name_version(program, thing, state, version, number) = "the version $version of $(get(program.names, thing, state[1])) ($thing) in the program $number"

"Stop when the version of a definition says something else than in another program. A number never means two things."
function record_states!(history::VersionHistory, number, program, versions, states)
    for (thing, state) in states
        known = get!(history.states, (thing, get(versions, thing, 1)), state)
        isequal(known, state) || error("$(name_version(program, thing, state, get(versions, thing, 1), number)) said something else before:\n$known\nand now\n$state")
    end
end

"""
Check that no version of a definition means two things in all programs that a store has now, also after loads and collects. The other rules need the programs that a `collect` deleted, so only
`add_versioned_program!` checks them.
"""
function check_store_versions(folder)
    history, programs, versions = VersionHistory(), Dict(0 => Giulia.EMPTY_PROGRAM.program), Dict(0 => Dict{String,Int}())
    for (number, parent) in run_store_query(folder, "SELECT number, parent FROM programs ORDER BY number")
        changes = [Giulia.PartChange(thing, part, version) for (thing, part, version) in read_new_parts(folder, number)]
        programs[number] = Giulia.apply_changes(change -> Giulia.make_content(change.version), programs[parent], changes)
        versions[number] = read_versions(folder, number, versions[parent])
        record_states!(history, number, programs[number], versions[number], describe_states(programs[number], versions[number]))
    end
end

"""
Add a new program of a store, and stop when a definition has a version that the rules do not allow: a definition that says the same as in the parent keeps its version, one that says the same as
in another program from which a merge took it has the version there, and each other one has the number after all that it ever had.
"""
function add_versioned_program!(history::VersionHistory, folder, number, parent, origins, program)
    versions = read_versions(folder, number, history.programs[parent].versions)
    states = describe_states(program, versions)
    old = history.programs[parent]
    record_states!(history, number, program, versions, states)
    for (thing, state) in states
        version = get(versions, thing, 1)
        fail(message) = error("$(name_version(program, thing, state, version, number)): $message")
        if isequal(get(old.states, thing, nothing), state)
            version == get(old.versions, thing, 1) || fail("the program $parent has the same definition with the version $(get(old.versions, thing, 1))")
            continue
        end
        allowed = [get(history.programs[origin].versions, thing, 1) for (origin, _) in origins if origin != parent && isequal(get(history.programs[origin].states, thing, nothing), state)]
        isempty(allowed) && push!(allowed, get(history.largest, thing, 0) + 1)
        version in allowed || fail("the rules allow $allowed")
        history.largest[thing] = max(version, get(history.largest, thing, 0))
    end
    history.programs[number] = VersionedProgram(parent, origins, versions, states)
end

"The programs behind a program for a thing, with the program itself. An origin counts for all things or for one."
function find_graph_ancestors(programs, number, thing)
    found, waiting = Set{Int}(), [number]
    while !isempty(waiting)
        next = pop!(waiting)
        next in found && continue
        push!(found, next)
        append!(waiting, (origin for (origin, name) in programs[next].origins if name in (:all, thing)))
    end
    return found
end

"""
Check the answer of `giulia versions` for a definition of the program `number`: the first version is the one of the program, each entry has a program with the version, and it was made from versions
that were there before. Without a `collect`, the answer has all that the rules say. Return the versions.
"""
function check_versions_answer(history::VersionHistory, answer, number, thing, has_collected)
    found = first(read_json_value(answer))
    fail(message) = error("the versions of $thing in the program $number: $message in\n$answer")
    found["program"] == number || fail("another program")
    entries = [(; version = Int(entry["version"]), made_from = Vector{Int}(entry["made_from"]), program = Int(entry["program"])) for entry in found["versions"]]
    first(entries).version == get(history.programs[number].versions, thing, 1) || fail("the first version is not that of the program")
    issorted(entries; by = entry -> entry.version, rev = true) || fail("the versions have the wrong order")
    issetequal([first(entries).version; reduce(vcat, [entry.made_from for entry in entries])], [entry.version for entry in entries]) || fail("a version is missing or comes from nowhere")
    has_version(program, version) = haskey(program.states, thing) && get(program.versions, thing, 1) == version
    for (; version, made_from, program) in entries
        has_version(history.programs[program], version) || fail("the program $program does not have the version $version")
        # A `collect` gives a program the origins of those that it deleted.
        behind = [history.programs[other] for other in find_graph_ancestors(history.programs, program, Symbol(thing))]
        issubset(made_from, [get(other.versions, thing, 1) for other in behind if haskey(other.states, thing)]) || fail("the version $version was not made from all of $made_from")
        has_collected && continue
        program == minimum(other for (other, versioned) in history.programs if has_version(versioned, version)) || fail("an older program has the version $version")
        origins = [history.programs[origin] for (origin, name) in history.programs[program].origins if name in (:all, Symbol(thing))]
        expected = [get(origin.versions, thing, 1) for origin in origins if haskey(origin.states, thing)]
        issetequal(made_from, expected) || fail("the version $version was made from $expected")
    end
    return [entry.version for entry in entries]
end
