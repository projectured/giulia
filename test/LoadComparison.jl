# The random comparison of the files in git: a program comes back from its files with the same things, whatever program was there before.

using Giulia: HASH_FILE, PART_CONTENT, PART_DECLARES, PART_KEEPS, PART_NAME, PART_PROVIDES, PART_REQUIRES, PART_SHORT_NUMBER, compute_hashes, get_files, get_version, load_files
using Random: shuffle!

load_helpers("NamedProgram", "BinderComparison")

"What a program has but the keys of the places, which are not in git."
get_program_parts(program) = Dict((thing, part) => get_version(program, thing, part) for part in (PART_NAME, PART_CONTENT, PART_SHORT_NUMBER, PART_REQUIRES, PART_PROVIDES, PART_DECLARES, PART_KEEPS)
                                  for thing in keys(part == PART_CONTENT ? program.contents : Giulia.get_texts(program, part)))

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
        # The files of two programs with another order of such a group are the same, so a load over the old one can keep the order of the old one.
        groups = union(find_split_groups(checked.program), find_split_groups(old.program))
        differences = [(thing, place, edited.program.places[thing]) for (thing, place) in places if edited.program.places[thing] != place && !(Giulia.get_group(checked.program, thing) in groups)]
        isempty(differences) || error("a thing has another place than the one that the load got for it: $differences\n$(Giulia.write_program(checked))")
    end
    return length(read_names)
end

"""
Exchange long numbers in the file `numbers` of a program: those of two lines, or of all lines. A merge of git can give such a file, because two stores can draw the
same long number for different things. Return the files.
"""
function exchange_long_numbers(random, files)
    pattern = r"(?<= )[a-z][a-z0-9]{9}(?=\n| )"
    old_numbers = [match.match for match in eachmatch(pattern, files["numbers"])]
    new_numbers = Dict(old_numbers .=> old_numbers)
    places = shuffle!(random, collect(eachindex(old_numbers)))[1:(rand(random, Bool) ? min(end, 2) : end)]
    foreach((place, other) -> new_numbers[old_numbers[place]] = old_numbers[other], places, circshift(places, 1))
    return merge(files, Dict("numbers" => replace(files["numbers"], pattern => number -> new_numbers[number])))
end

"Load the files of a program with other long numbers as an edit of another program, and stop when an empty program gets other things from the same files."
function check_exchanged_load(random, checked, old, empty)
    files = exchange_long_numbers(random, get_files(checked))
    load_over(program) = get_program_parts(load_files(name -> files[name], program.questions, program.program, program === empty ? Dict{String,String}() : compute_hashes(get_files(program)),
                                                      compute_hashes(files), rand(random, UInt64), Ref(0)).program)
    expected = load_over(empty)
    parts = try
        load_over(old)
    catch exception
        error("a load with other long numbers is refused: ", sprint(showerror, exception), "\n", Giulia.write_program(old), "\n", files["numbers"], "\n", get_files(old)["numbers"])
    end
    differences = [(key, get(expected, key, nothing), get(parts, key, nothing)) for key in union(keys(parts), keys(expected)) if get(expected, key, nothing) != get(parts, key, nothing)]
    isempty(differences) || error("a load with other long numbers gives another program: $differences\n", files["numbers"], "\n", get_files(old)["numbers"])
end

"Make random edits of one program, and load its files after some of them: into an empty program, and into one of the last programs. Return how often."
function compare_loads(random, edit_count)
    counts = Dict(name => 0 for name in (:edits, :loads, :read, :files, :exchanged))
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
        check_exchanged_load(random, last(programs), rand(random, programs[2:end]), empty)
        counts[:exchanged] += 1
    end
    return counts
end
