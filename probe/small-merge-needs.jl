# What a definition of another version needs: part 3 of step 1 of plan/pending/a-merge-brings-single-definitions.md.
#
# The program is the compiler and the server in the language, from two commits of the git history of Giulia. The older version is the target, and the
# newer one is an edit of it with a whole text, so a definition with the same name is the same thing in both. The probe takes 200 definitions by chance
# from those that are new or that changed, and brings each one alone into the older version. It counts:
#
#   missing    the definitions that it uses and that the older version does not have, also a method that the newer version selects for a call
#   fields     the fields that it uses and that a struct of the older version does not have. A field comes only with its struct.
#   differ     the definitions that it uses and that both versions have in two forms
#   all        the definitions that come with `--with-used`: the missing ones, what these miss, and so on
#
# Then it makes the merge with `merge_things!` of compiler/Merge.gl and only these things, and counts the errors that the older version did not have:
# for the definition alone, and with all that is missing. `with structs` also brings each struct that both have and that misses a field. `with all that
# differs` also brings each definition that the merge uses and that both have in two forms.
#
#   julia --startup-file=no --project probe/small-merge-needs.jl <older commit> <newer commit> [<definitions>] [<seed>]
using Giulia
using Giulia: Check, Compiler, FunctionCheck, FunctionDefinition, PARTS, PART_CONTENT, Program, Questions, SIDE_PARTS, StructDefinition, edit_program,
              find_answered_slots!, find_last_number, get_function, get_slot, get_version, get_version_text, limit_size!, make_check, restart!,
              set_size_limit!, use_program!
using Random: Xoshiro, shuffle

const OLD_COMMIT, NEW_COMMIT = ARGS[1], ARGS[2]
const SAMPLE_COUNT = length(ARGS) > 2 ? parse(Int, ARGS[3]) : 200
const SEED = length(ARGS) > 3 ? parse(Int, ARGS[4]) : 1
const ROOT = dirname(@__DIR__)

read_git(name) = read(`git -C $ROOT show $name`, String)

"The whole text of the program of a commit, with the line of each group."
read_whole_text(commit) = join(("# group $path\n" * read_git("$commit:$path") for path in split(read_git("$commit:server/groups"))), "\n")

# ----------------------------------------------------------------------------------------------------------------------------- the checks

"""
The checks of the program that the compiler had last. The probe needs no code of a function, so the compiler gives only the checks. After an edit, only the
slots with another answer get a new check.
"""
mutable struct Checker
    const questions::Questions
    program::Program
    const checks::Dict{String,Check}
end

const CHECKER = Checker(Questions(), Program(Dict{String,Giulia.Definition}()), Dict())

function check_program!(program)
    (; questions, checks) = CHECKER
    # The memory of the questions becomes free only when they start again.
    limit_size!(questions)
    use_program!(questions, program)
    slots = find_answered_slots!(questions, CHECKER.program)
    foreach(slot -> delete!(checks, slot), something(slots, collect(keys(checks))))
    for slot in something(slots, keys(program.definitions))
        haskey(program.definitions, slot) && (checks[slot] = make_check(questions, slot))
    end
    CHECKER.program = program
    set_size_limit!(questions)
    return checks
end

count_errors(checks) = sum(check -> length(check.errors), values(checks); init = 0)

edit(action, program, seed) = edit_program(action, CHECKER.questions, program, UInt64(seed), find_last_number(program)).program
set_whole(program, text, seed) = edit(bound -> Compiler.set_whole_text!(bound, text, ""), program, seed)

# ------------------------------------------------------------------------------------------------------------------------------- the uses

"A program with what the probe asks about it. `slots` has the thing of each slot, `methods` those of each function, and `structs` the struct of each field."
struct Version
    program::Program
    checks::Dict{String,Check}
    slots::Dict{String,String}
    methods::Dict{String,Vector{String}}
    structs::Dict{String,String}
end

const NUMBER = r"~[a-z][a-z0-9]{9}"
find_numbers(text) = Set{String}(found.match for found in eachmatch(NUMBER, text))

function make_version(program)
    checks = copy(check_program!(program))
    slots, methods, structs = Dict{String,String}(), Dict{String,Vector{String}}(), Dict{String,String}()
    for (thing, content) in program.contents
        (; definition) = content
        definition === nothing && continue
        slots[get_slot(definition)] = thing
        definition isa FunctionDefinition && push!(get!(() -> String[], methods, get_function(program, thing)), thing)
        definition isa StructDefinition && foreach(field -> structs[field.name] = thing, definition.fields)
    end
    return Version(program, checks, slots, methods, structs)
end

has_thing(version, thing) = haskey(version.program.contents, thing)
get_definition(version, thing) = version.program.contents[thing].definition
is_method(version, thing) = has_thing(version, thing) && get_definition(version, thing) isa FunctionDefinition

"Whether two versions have a thing in two forms. The place, the name and the short number do not count."
is_other(old, new, thing) = any(part -> get_version(old.program, thing, part) != get_version(new.program, thing, part), (PART_CONTENT, SIDE_PARTS...))

"The numbers of what a definition uses: the names in its text, and the methods that its calls select."
function find_uses(version, thing)
    (; program, checks) = version
    texts = [get_version_text(program, thing, part) for part in (PART_CONTENT, SIDE_PARTS...)]
    uses = union(map(find_numbers, texts)...)
    slot = get_slot(get_definition(version, thing))
    check = get(checks, slot, nothing)
    check isa FunctionCheck && foreach(called -> haskey(version.slots, called) && push!(uses, version.slots[called]), check.called_slots)
    # A field without its struct in the text also uses the struct.
    foreach(field -> haskey(version.structs, field) && push!(uses, version.structs[field]), collect(uses))
    own = Set((thing, get_function(program, thing)))
    definition = get_definition(version, thing)
    definition isa StructDefinition && union!(own, (field.name for field in definition.fields))
    return setdiff!(uses, own)
end

"What a definition of the newer version needs in the older one. A function is missing by itself only when no method of it is selected."
function find_needs(old, new, thing)
    uses = find_uses(new, thing)
    definitions = filter(use -> has_thing(new, use), uses)
    selected = Set(get_function(new.program, use) for use in definitions if is_method(new, use))
    missing_ones = filter(use -> !has_thing(old, use) && !(use in selected && !is_method(new, use)), definitions)
    fields = filter(use -> haskey(new.structs, use) && !haskey(old.structs, use) && has_thing(old, new.structs[use]), uses)
    differ = filter(use -> has_thing(old, use) && is_other(old, new, use), definitions)
    return (; missing_ones, fields, differ)
end

"A definition with all that `--with-used` brings. With `has_differ`, also what both versions have in two forms, and the structs of the fields."
function find_all_used(old, new, start; has_differ = false)
    found, waiting = Set{String}(), [start]
    while !isempty(waiting)
        thing = pop!(waiting)
        thing in found && continue
        push!(found, thing)
        if get_definition(new, thing) === nothing
            # The function as a value has all its methods.
            append!(waiting, get(new.methods, thing, String[]))
        else
            needs = find_needs(old, new, thing)
            append!(waiting, needs.missing_ones)
            has_differ && append!(waiting, needs.differ, (new.structs[field] for field in needs.fields))
        end
    end
    return found
end

# ------------------------------------------------------------------------------------------------------------------------------ the merge

"The things that a merge of some definitions needs in its list: with the function of a method, the fields of a struct, and a group that the target does not have."
function list_things(old, new, definitions)
    things = Set{String}()
    for thing in definitions
        push!(things, thing, get_function(new.program, thing))
        for version in (old, new)
            has_thing(version, thing) && get_definition(version, thing) isa StructDefinition && union!(things, (field.name for field in get_definition(version, thing).fields))
        end
    end
    for thing in collect(things)
        place = get(new.program.places, thing, nothing)
        place === nothing || union!(things, filter(group -> !has_thing(old, group), find_numbers(place)))
    end
    return sort!(collect(things))
end

"Merge only some things of the newer version into the older one, as section 3.3 of the plan says. Return the program."
function merge_things(old, new, things)
    is_changed(thing) = any(part -> get_version(old.program, thing, part) != get_version(new.program, thing, part), PARTS)
    filter!(is_changed, things)
    versions = String[get_version_text(side, thing, part) for thing in things for side in (new.program, old.program) for part in PARTS]
    return edit(old.program, 1) do bound
        conflicts = Compiler.merge_things!(bound, things, versions, 1, false, String[], "")
        return isempty(conflicts) ? nothing : Giulia.EditException("a conflict about $(length(conflicts)) things")
    end
end

"The errors that a program has more than the older version, or `nothing` when the merge is refused."
function count_new_errors(old, new, definitions, refusals)
    program = try
        merge_things(old, new, list_things(old, new, definitions))
    catch exception
        exception isa Union{Giulia.EditException,Giulia.ReadException} || rethrow()
        message = sprint(showerror, exception)
        refusals[message] = get(refusals, message, 0) + 1
        return nothing
    end
    return count_errors(check_program!(program)) - count_errors(old.checks)
end

# --------------------------------------------------------------------------------------------------------------------------- the counts

function describe(values)
    sorted = sort(values)
    get_part(part) = sorted[max(1, ceil(Int, part * length(sorted)))]
    return string("median ", get_part(0.5), ", 90 % ", get_part(0.9), ", largest ", last(sorted), ", none in ", count(==(0), sorted), " of ", length(sorted))
end
print_row(name, value) = println("  ", rpad(name, 58), value)

const OLD = make_version(set_whole(Program(Dict{String,Giulia.Definition}()), read_whole_text(OLD_COMMIT), 1))
restart!(CHECKER.questions)
const NEW = make_version(set_whole(OLD.program, read_whole_text(NEW_COMMIT), 2))

is_definition(version, thing) = has_thing(version, thing) && get_definition(version, thing) !== nothing
get_name(thing) = replace(get_slot(get_definition(NEW, thing)), NUMBER => number -> get(NEW.program.names, number, number))

function run_probe()
    restart!(CHECKER.questions)
    all_definitions = filter(thing -> is_definition(NEW, thing), collect(keys(NEW.program.contents)))
    changed = filter(thing -> has_thing(OLD, thing) && is_other(OLD, NEW, thing), all_definitions)
    added = filter(thing -> !has_thing(OLD, thing), all_definitions)
    println("$OLD_COMMIT to $NEW_COMMIT, seed $SEED")
    print_row("definitions of the newer version", "$(length(all_definitions)), of them $(length(added)) new and $(length(changed)) changed")
    print_row("errors of the two versions with the compiler of now", "$(count_errors(OLD.checks)) and $(count_errors(NEW.checks))")
    sample = first(shuffle(Xoshiro(SEED), sort!([added; changed]; by = get_name)), SAMPLE_COUNT)
    needs = [find_needs(OLD, NEW, thing) for thing in sample]
    print_row("in the sample", "$(count(in(Set(added)), sample)) new and $(count(in(Set(changed)), sample)) changed")
    for (name, field) in (("missing" => :missing_ones), ("fields" => :fields), ("differ" => :differ))
        print_row(name, describe([length(getfield(need, field)) for need in needs]))
    end
    for (name, things) in (("missing for a new one" => added), ("missing for a changed one" => changed))
        print_row(name, describe([length(need.missing_ones) for (thing, need) in zip(sample, needs) if thing in Set(things)]))
    end
    used = [find_all_used(OLD, NEW, thing) for thing in sample]
    print_row("all", describe([length(things) - 1 for things in used]))
    all_needs = [[find_needs(OLD, NEW, thing) for thing in things if is_definition(NEW, thing)] for things in used]
    unite(needs, field) = union((getfield(need, field) for need in needs)...)
    print_row("fields of all", describe([length(unite(needs, :fields)) for needs in all_needs]))
    print_row("differ of all", describe([length(unite(needs, :differ)) for needs in all_needs]))
    worst = sortperm([length(things) for things in used]; rev = true)[1:min(3, end)]
    print_row("the largest ones", join(("$(get_name(sample[index])) $(length(used[index]) - 1)" for index in worst), ", "))

    refusals = Dict{String,Int}()
    alone = [count_new_errors(OLD, NEW, [thing], refusals) for thing in sample]
    with_used = [count_new_errors(OLD, NEW, things, refusals) for things in used]
    with_structs = map(used, all_needs) do things, needs
        # A struct that comes for a field can need more, so this goes on until nothing is missing.
        while true
            structs = setdiff(Set(NEW.structs[field] for need in needs for field in need.fields), things)
            isempty(structs) && break
            things = union(things, (find_all_used(OLD, NEW, thing) for thing in structs)...)
            needs = [find_needs(OLD, NEW, thing) for thing in things if is_definition(NEW, thing)]
        end
        return length(things) - 1, count_new_errors(OLD, NEW, things, refusals)
    end
    with_differ = [find_all_used(OLD, NEW, thing; has_differ = true) for thing in sample]
    differ_errors = [count_new_errors(OLD, NEW, things, refusals) for things in with_differ]
    show_errors(errors) = string(count(<=(0), skipmissing(something.(errors, missing))), " of ", length(errors), " without a new error, ", count(isnothing, errors), " refused")
    print_row("the definition alone", show_errors(alone))
    is_named(need) = !isempty(need.missing_ones) || !isempty(need.fields) || !isempty(need.differ)
    unnamed = [index for index in eachindex(sample) if something(alone[index], 0) > 0 && !is_named(needs[index])]
    print_row("an error, and nothing is missing or differs", "$(length(unnamed)): $(join(map(index -> get_name(sample[index]), first(unnamed, 6)), ", "))")
    print_row("with all that is missing", show_errors(with_used))
    print_row("with structs", show_errors(last.(with_structs)))
    print_row("with structs, how many come", describe(first.(with_structs)))
    print_row("also with all that differs", show_errors(differ_errors))
    print_row("also with all that differs, how many come", describe([length(things) - 1 for things in with_differ]))
    for (message, count) in sort!(collect(refusals); by = last, rev = true)[1:min(4, end)]
        print_row("refused $count times", first(message, 150))
    end
end

run_probe()
