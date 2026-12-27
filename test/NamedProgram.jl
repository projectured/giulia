# The store has numbers in the place of names. A test names its definitions, so it reads a program as an agent does.

using Giulia: CheckedProgram, EditException, answer_request!, edit_branch!, edit_program, show_names, write_program

"Whether two checked programs have the same checks and keys."
function is_same(checked, other)
    keys(checked.checks) == keys(other.checks) && checked.keys == other.keys || return false
    get_parts(check) = [getfield(check, field) for field in fieldnames(typeof(check))]
    return all(((slot, check),) -> typeof(check) == typeof(other.checks[slot]) && get_parts(check) == get_parts(other.checks[slot]), checked.checks)
end

"The program of a text that the server shows. Each definition is in the slot with its names, such as `wrap(Int)`."
make_named_program(text::String) = isempty(strip(replace(text, r"^#.*"m => ""))) ? make_program(Giulia.Definition[]) : make_program(text)
make_named_program(checked::CheckedProgram) = make_named_program(remove_group_lines(write_program(checked)))

"The definitions of a whole program as it is shown, without the line and the comment of each group."
remove_group_lines(text) = replace(text, r"^# group \S+\.gl\n(#.*\n)*\n?"m => "")
get_checked_program(store, branch) = make_checked_program(get_program(store, branch))
get_named_program(store, branch) = make_named_program(get_checked_program(store, branch))

"""
The program of a checked one with the number in each name, such as `wrap₄₁₂(State₃)`. So each use says which thing it means, and no rule for names decides it.
Only the name of a field has no number when its struct has no other field with the name, because a use can find the field by its name.
"""
function make_exact_program(checked)
    (; contents) = checked.program
    write_exact(use) = (number = use[5:end-1]; haskey(contents, number) ? "~$number" : number)
    texts = [replace(content.text, r"var\"~\w+\"" => write_exact) for content in values(contents) if content.definition !== nothing]
    return isempty(texts) ? make_program(Giulia.Definition[]) : make_program(join(show_names(checked, texts), "\n\n"))
end

"The slots of a checked program with the number in each name. Two `~` ask for it."
make_exact_slots(checked, slots) = show_names(checked, [replace(slot, "~" => "~~") for slot in slots])

"The text of some definitions as the printer writes it."
function format_text(text)
    reading = Compiler.read_definitions(text, Compiler.make_names())
    isempty(reading.error_lines) || error("the text has an error: $text")
    return Compiler.print_definitions(reading)
end

get_texts(program::Giulia.Program) = Dict(slot => definition.text for (slot, definition) in program.definitions)
get_texts(text::String) = get_texts(make_program(format_text(remove_group_lines(Giulia.remove_head(text)))))
get_texts(store, branch::String) = get_texts(get_named_program(store, branch))

show_slots(checked, slots) = Set(show_names(checked, collect(String, slots)))

"The names of some slots of a checked program, as a person sees them."
make_shown_slots(checked, slots) = (slots = collect(String, slots); Dict(zip(slots, show_names(checked, slots))))

"The outcome of a test. Stock Julia has no limit of a run, so a run over a limit has the outcome \"no end\"."
describe_outcome(result) = result.outcome in (Giulia.stack_full, Giulia.time_over) ? "no end" : string(result.outcome)

"A report about the tests of a branch, with the names that a person sees."
function name_report(report)
    (; checked) = report
    names = make_shown_slots(checked, keys(checked.checks))
    show(slots) = Set(names[slot] for slot in slots)
    outcomes = Dict(names[result.test] => (describe_outcome(result), show(result.used_slots)) for result in report.results)
    return (; outcomes, obstacles = Dict(names[test] => names[slot] for (test, slot) in report.obstacles), compiled = show(report.compiled), ran = show(report.ran))
end

"""
A checked program in which a struct has a field of another struct too, in the place of its own one, such as `share_field(checked, "Bag", "size", "Box.size")`. No
edit and no merge makes such a program, but an older version of Giulia could store one.
"""
function share_field(checked, struct_name, own_field, other_field)
    (; program) = checked
    thing, own, other = (only(Giulia.find_things(checked, name)) for name in (struct_name, "$struct_name.$own_field", other_field))
    text = replace(program.contents[thing].text, own => other)
    change = Giulia.PartChange(thing, Giulia.PART_CONTENT, text)
    return make_checked_program(Giulia.apply_changes(change -> Giulia.make_content(change.version), program, [change]), checked)
end

"""
A checked program in which a function with methods is a constant, such as `make_constant(checked, "f", 3)`. Julia has no method of a constant. No edit and no merge makes
such a program, but an older version of Giulia could store one.
"""
function make_constant(checked, name, value)
    thing = only(Giulia.find_things(checked, name))
    change = Giulia.PartChange(thing, Giulia.PART_CONTENT, "const var\"$thing\" = $value")
    return make_checked_program(Giulia.apply_changes(change -> Giulia.make_content(change.version), checked.program, [change]), checked)
end

"A text without the numbers of its things, so that two texts can be compared."
hide_numbers(text) = replace(text, r"[₀-₉]+" => "ₙ")

"A short number of a program as it stands behind a name."
write_low(number::String) = map(digit -> '₀' + (digit - '0'), number)

"A function that gives a server the numbers of new things, so that each run of a test gets the same ones."
make_seed_source(seed) = (random = MersenneTwister(seed); () -> rand(random, UInt64))

const EDIT_COMMANDS = ("set", "rename", "delete", "move", "bind")

"The arguments of a command. An edit that names no program gets the number that `get_number` gives for its branch."
add_program_number(get_number, arguments...) =
    arguments[1] in EDIT_COMMANDS && length(arguments) > 1 && !("--from" in arguments) ?
    String[arguments[1:2]..., "--from", string(get_number(arguments[2])), arguments[3:end]...] : collect(String, arguments)

"The answer of a server to a command. An edit is from the program that its branch has now."
function ask_server(server, arguments...; input = "")
    get_number(branch) = branch in Giulia.get_branches(server.store) ? get_program_number(server.store, branch) : 0
    return answer_request!(server, isempty(arguments) ? String[] : add_program_number(get_number, arguments...), input)
end

"""
Put a text into a branch without a run of its tests, so that the answer to `test` says what this edit compiles and which tests it runs. Return whether the
edit is not refused.
"""
function set_without_tests(server, branch, text; from = get_program_number(server.store, branch))
    try
        Giulia.edit_branch!(Giulia.make_edit("set", String[], text), server, branch, string(from), typemax(Int))
        return true
    catch exception
        exception isa Union{EditException,MergeException,ReadException} || rethrow()
        return false
    end
end
