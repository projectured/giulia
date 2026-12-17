# The random comparison of the binder: after random edits with each command, each name has the thing that it had.

using Giulia: EditException, edit_program, show_names

load_helpers("NamedProgram")

"""
The uses in a content, in their order: the number of a thing, or a name that has none. A name behind a `.` is the name of a field.
"""
find_content_names(content) = [String(match.match) for match in eachmatch(r"\.?(?:var\"~\w+\"|(?<![\w\"])[A-Za-z_]\w*)", content.text)]

# The names of random things. Each kind has some of its own, so that most texts are not refused, and it can have one of another kind.
const RANDOM_NAMES = Dict("struct" => ["A", "B", "C"], "function" => ["f", "g", "h", "i"], "constant" => ["k", "l", "m"], "field" => ["a", "b", "c"])
choose_name(random, kind) = rand(random, RANDOM_NAMES[rand(random) < 0.03 ? rand(random, sort!(collect(keys(RANDOM_NAMES)))) : kind])

"Make a random definition, where the same few names come again and again. A name can have the number of a thing."
function make_random_text(random, checked)
    function make_name(kind)
        name = choose_name(random, kind)
        things = [thing for (thing, other) in checked.program.names if other == name && haskey(checked.program.contents, thing)]
        (length(things) > 1 || rand(random) < 0.1) && !isempty(things) && return "var\"$name$(rand(random, sort!(things)))\""
        return name
    end
    type() = rand(random) < 0.5 ? "Int" : make_name("struct")
    function make_value(depth)
        choice = rand(random, 1:(depth == 0 ? 3 : 6))
        choice == 1 && return string(rand(random, 0:9))
        choice == 2 && return make_name("constant")
        choice == 3 && return "x.$(choose_name(random, "field"))"
        choice == 4 && return "x"
        return "$(make_name("function"))($(join((make_value(depth - 1) for _ in 1:rand(random, 0:2)), ", ")))"
    end
    choice = rand(random, 1:7)
    choice == 1 && return "const $(make_name("constant")) = $(rand(random, 0:9))"
    choice <= 3 && return "struct $(make_name("struct"))\n" * join(" $field::$(type())\n" for field in shuffle(random, RANDOM_NAMES["field"])[1:rand(random, 0:3)]) * "end"
    # An argument or a variable can have the name of a thing.
    argument, variable = rand(random) < 0.7 ? "x" : choose_name(random, "function"), choose_name(random, "constant")
    return "function $(make_name("function"))($argument::$(type()))\n $variable = $(make_value(1))\n return $(make_value(2))\nend"
end

"Whether a text can not come back, because a name in it has no number and more than one field has this name. The agent must then choose."
function is_field_unclear(exception, content)
    found = exception isa EditException ? match(r"has more than one field (\w+):", exception.message) : nothing
    return found !== nothing && ".$(found[1])" in find_content_names(content)
end

"""
The answers about a checked program that read the name of a thing, and that must not. Only the fields of a struct give their names to an answer, for a use that has
no number yet. Each other answer reads `ASK_NAME_ROLE`.
"""
function find_name_readers(checked)
    (; program) = Giulia.use_questions!(checked)
    is_reader(question) = question.kind != Compiler.ASK_NAME_ROLE && any(number -> program.questions[number].kind == Compiler.ASK_NAME, question.reads[1:2:end])
    has_open_field(slot) = any(startswith('.') ∘ (name -> replace(name, r"^\.var\"~" => "")), find_content_names(checked.program.definitions[slot]))
    return [(question.kind, slot) for question in program.questions if is_reader(question)
            for slot in (program.names.texts[question.name],) if !(question.kind == Compiler.ASK_FUNCTION && has_open_field(slot))]
end

"""
Make random edits of one program. After each one, the names of each content that did not come with the request have the things that they had. Only a
name without a thing can get one, and `bind` changes one thing into another. Return how many edits were made, refused, and bound an open name.
"""
function check_random_edits(random, edit_count)
    counts = Dict(name => 0 for name in (:made, :refused, :opened, :shown, :unclear, :valid))
    checked = make_checked_program(Giulia.EMPTY_PROGRAM.program)
    for _ in 1:edit_count
        (; program) = checked
        references = sort!([show_names(checked, ["~" * thing for thing in keys(program.contents)]); [only(show_names(checked, ["~" * thing])) for thing in keys(program.names)]])
        choice, exchange = rand(random), nothing
        arguments, input = if choice < 0.5 || isempty(references)
            ["set"], join((make_random_text(random, checked) for _ in 1:rand(random, 1:3)), "\n")
        elseif choice < 0.65
            ["rename", rand(random, references), choose_name(random, rand(random, ["struct", "function", "constant", "field"]))], ""
        elseif choice < 0.75
            ["delete", rand(random, references)], ""
        elseif choice < 0.85
            ["move", rand(random, references), rand(random, ["main.gl", "other.gl"])], ""
        else
            exchange = [rand(random, references), rand(random, references)]
            ["bind"; exchange], ""
        end
        edited = try
            edit_program(Giulia.make_edit(arguments[1], arguments[2:end], input), checked, rand(random, UInt64))
        catch exception
            exception isa Union{EditException,ReadException} || rethrow()
            counts[:refused] += 1
            continue
        end
        counts[:made] += 1
        after = make_checked_program(edited.program, checked)
        exchange === nothing || (exchange = ["var\"$(only(Giulia.find_things(checked, reference)))\"" for reference in exchange])
        get_live_things(name) = [thing for (thing, other) in after.program.names if other == name && haskey(after.program.contents, thing)]
        for (thing, content) in program.contents
            new_content = get(after.program.contents, thing, nothing)
            (new_content === nothing || thing in edited.given || new_content === content) && continue
            for (old_name, new_name) in zip(find_content_names(content), find_content_names(new_content))
                old_name == new_name && continue
                if contains(old_name, '~')
                    exchange !== nothing && lstrip(old_name, '.') == exchange[1] && lstrip(new_name, '.') == exchange[2] || error("$old_name is $new_name now, after $arguments $input")
                else
                    number = match(r"~\w+", new_name).match
                    after.program.names[number] == lstrip(old_name, '.') || error("$old_name got a thing with another name")
                    startswith(old_name, '.') || get_live_things(old_name) == [number] || error("$old_name got one of more things")
                    counts[:opened] += 1
                end
            end
        end
        # No name waits for its thing when there is one, and the checks are those of a new compiler.
        for content in values(after.program.contents), name in find_content_names(content)
            any(name in names for names in values(RANDOM_NAMES)) && length(get_live_things(name)) == 1 || continue
            contains(content.text, Regex("\\b$name(::| = )")) || error("$name has no thing in $(content.text)")
        end
        is_same(after, make_checked_program(after.program)) || error("the checks are not those of a new compiler")
        # The text that an agent sees leads back to the same things.
        if rand(random) < 0.2
            counts[:shown] += 1
            for (thing, content) in after.program.contents
                Giulia.is_group(content) && continue
                text = Giulia.show_text(after, thing)
                changes = try
                    edit_program(Giulia.make_edit("set", String[], text), after).changes
                catch exception
                    is_field_unclear(exception, content) ? (counts[:unclear] += 1; []) : rethrow()
                end
                isempty(changes) || error("the text does not lead back: $text")
            end
            after = make_checked_program(after.program, after)
        end
        isempty(find_name_readers(after)) || error("an answer reads a name: $(find_name_readers(after)), after $arguments $input")
        counts[:valid] += count(is_valid, values(after.checks))
        checked = after
    end
    return counts
end
