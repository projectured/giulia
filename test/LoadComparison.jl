# The random comparison of the files in git: a program comes back from its files with the same things, whatever program was there before.

using Giulia: HASH_FILE, PART_CONTENT, PART_DECLARES, PART_KEEPS, PART_NAME, PART_PROVIDES, PART_REQUIRES, PART_SHORT_NUMBER, compute_hashes, get_files, get_version, load_files

load_helpers("NamedProgram", "BinderComparison")

"What a program has but the keys of the places, which are not in git."
get_program_parts(program) = Dict((thing, part) => get_version(program, thing, part) for part in (PART_NAME, PART_CONTENT, PART_SHORT_NUMBER, PART_REQUIRES, PART_PROVIDES, PART_DECLARES, PART_KEEPS)
                                  for thing in keys(part == PART_CONTENT ? program.contents : Giulia.get_texts(program, part)))

"""
The groups in which other definitions stand between a struct and a method that calls `new`. A file has the method inside its struct, so it does not say which ones, and
a load can give the things of such a group other places.
"""
function find_split_groups(program)
    owners, last_owners, groups = find_inner_methods(program), Dict{String,String}(), Set{String}()
    for thing in sort!(collect(keys(program.places)); by = thing -> program.places[thing])
        group, owner = Giulia.get_group(program, thing), get(owners, thing, thing)
        owner == thing || get(last_owners, group, "") == owner || push!(groups, group)
        last_owners[group] = owner
    end
    return groups
end

"""
Load the files of one program as an edit of another one, and stop when this gives another program. `places` has places that other programs gave to things. Return
the number of the files that were read.
"""
function check_load(random, checked, old, questions = old.questions; places = Dict{String,String}())
    files, read_names = get_files(checked), Set{String}()
    read_text(name) = (push!(read_names, name); files[name])
    edited = load_files(read_text, questions, old.program, isempty(old.program.contents) ? Dict{String,String}() : compute_hashes(get_files(old)), compute_hashes(files),
                        rand(random, UInt64), Ref(0), sort!(collect(places); by = first))
    parts, expected = get_program_parts(edited.program), get_program_parts(checked.program)
    if parts != expected
        differences = [(key, get(expected, key, nothing), get(parts, key, nothing)) for key in union(keys(parts), keys(expected)) if get(expected, key, nothing) != get(parts, key, nothing)]
        error("another program came back: $differences\n", join(("$name:\n$text" for (name, text) in files), "\n"))
    end
    if places === checked.program.places
        groups = find_split_groups(checked.program)
        differences = [(thing, place, edited.program.places[thing]) for (thing, place) in places if edited.program.places[thing] != place && !(Giulia.get_group(checked.program, thing) in groups)]
        isempty(differences) || error("a thing has another place than the one that the load got for it: $differences\n$(Giulia.write_program(checked))")
    end
    return length(read_names)
end

"Make random edits of one program, and load its files after some of them: into an empty program, and into one of the last programs. Return how often."
function compare_loads(random, edit_count)
    counts = Dict(name => 0 for name in (:edits, :loads, :read, :files))
    empty = make_checked_program(Giulia.EMPTY_PROGRAM.program)
    programs = [empty]
    for _ in 1:edit_count
        arguments, input = choose_random_edit(random, last(programs))
        # A text for a group can have the comment of the group.
        arguments == ["set"] && rand(random) < 0.3 && (arguments = ["set", rand(random, ["main.gl", "model/new.gl"])]; input = rand(random, ["", "# Group $(rand(random, 1:3)).\n\n"]) * input)
        edited = try
            edit_program(Giulia.make_edit(arguments[1], arguments[2:end], input), last(programs), rand(random, UInt64))
        catch exception
            exception isa Union{EditException,ReadException} || rethrow()
            continue
        end
        counts[:edits] += 1
        push!(programs, make_checked_program(edited.program, last(programs)))
        length(programs) > 30 && popfirst!(programs)
        for old in (rand(random, programs), rand(random) < 0.1 ? make_checked_program(Giulia.EMPTY_PROGRAM.program) : programs[end-1])
            # The load gets no places, all right ones, or those of another program.
            places = rand(random, [Dict{String,String}(), last(programs).program.places, rand(random, programs).program.places])
            counts[:read] += check_load(random, last(programs), old; places)
            counts[:files] += length(get_files(last(programs)))
            counts[:loads] += 1
        end
    end
    return counts
end
