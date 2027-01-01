# The random comparison of the binder: after random edits with each command, each name has the thing that it had.

using Giulia: EditException, edit_program, get_saved_files, show_names

load_helpers("NamedProgram", "RandomOperation")

"""
The uses in a text, in their order: the number of a thing, the mark of an argument in a condition, or a name that has none. A name behind a `.` is the name of a
field.
"""
find_content_names(text::AbstractString) = [String(match.match) for match in eachmatch(r"\.?(?:var\"[~#]\w+\"|(?<![\w\"])[A-Za-z_]\w*)", text)]
find_content_names(definition) = find_content_names(definition.text)

"""
A text in which the members of each union have the order of their names, which `names` gives for each thing. A union keeps its members in the order of their
texts, so a name that gets its thing, whose text is a long number, can move in it.
"""
function sort_union_members(names, text)
    get_name(member) = (number = match(r"^var\"(~\w+)\"$", member); number === nothing ? member : get(names, number[1], member))
    sort_members(found) = "Union{$(join(sort(split(chop(found; head = 6, tail = 1), ','); by = member -> get_name(strip(member))), ','))}"
    return replace(text, r"Union\{([^{}]*)\}" => sort_members)
end

"The text of the definition of a thing: its content, with its conditions after the signature."
get_definition_text(program, thing) =
    Giulia.join_definition(program.contents[thing].text, Giulia.get_side_parts(program, thing)...)

"Whether the text of a definition is a method that makes its value with `new`."
calls_new(text) = contains(text, r"^(@noinline )?function .*\n"m) && contains(text, r"\bnew[({]")

"The methods that the text of a struct shows inside it, each with its struct: those that call `new` and lie in the group of the struct."
function find_inner_methods(program)
    owners = Dict{String,String}()
    for (thing, content) in program.contents
        content.definition isa FunctionDefinition && calls_new(content.text) || continue
        owner = String(first(eachsplit(content.definition.name, '{')))
        haskey(program.contents, owner) && program.contents[owner].definition isa StructDefinition && Giulia.get_group(program, owner) == Giulia.get_group(program, thing) &&
            (owners[thing] = owner)
    end
    return owners
end

"""
The groups in which a method that calls `new` stands apart from its struct. A text has the method inside its struct, so it does not say this order, and a text that is
read again can give the things of such a group other places.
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

"Whether a thing has the same content and the same conditions in two programs."
has_same_definition(program, other, thing) = Giulia.get_hash(get(program.contents, thing, nothing)) == Giulia.get_hash(get(other.contents, thing, nothing)) &&
    Giulia.get_side_parts(program, thing) == Giulia.get_side_parts(other, thing)

# The names of random things. Each kind has some of its own, so that most texts are not refused, and it can have one of another kind.
const RANDOM_NAMES = Dict("struct" => ["A", "B", "C"], "abstract" => ["T", "U"], "function" => ["f", "g", "h", "i"], "constant" => ["k", "l", "m"],
                          "field" => ["a", "b", "c"])
# The functions of the language that get own methods, with the numbers of their arguments.
const OWN_METHODS = ["==" => 2, "==" => 2, "!=" => 2, "<" => 2, "isless" => 2, "isequal" => 2, "-" => 1, "length" => 1, "getindex" => 2]
choose_name(random, kind) = rand(random, RANDOM_NAMES[rand(random) < 0.03 ? rand(random, sort!(collect(keys(RANDOM_NAMES)))) : kind])

"""
Make a random definition, where the same few names come again and again. A name can have the number of a thing. Sometimes this is a thing with another name: a
definition then gives it a new name, and a use is refused. Some definitions are own methods of an operator or of a function of the language.
"""
function make_random_text(random, checked)
    function make_name(kind, other_share = 0.005)
        # `name` is a variable of the whole function: the name of the struct that its constructor gets.
        chosen = choose_name(random, kind)
        things = [thing for (thing, other) in checked.program.names if other == chosen && haskey(checked.program.contents, thing)]
        rand(random) < other_share && (things = [thing for (thing, other) in checked.program.names if other in RANDOM_NAMES[kind]])
        (length(things) > 1 || rand(random) < 0.1) && !isempty(things) && return chosen * write_low(checked.program.short_numbers[rand(random, sort!(things))])
        return chosen
    end
    # The type parameter of the definition, or "". It can have the name of a thing, which it hides.
    parameter = ""
    # Give the definition a type parameter, sometimes with a limit. Return it in braces after a start such as ` where `, or "".
    function make_parameter(start)
        rand(random) < 0.85 && return ""
        limit = rand(random) < 0.5 ? "<:$(make_name(rand(random, ("abstract", "struct"))))" : ""
        parameter = rand(random) < 0.7 ? "P" : choose_name(random, "struct")
        contains(limit, Regex("\\b$parameter\\b")) && (limit = "")
        return "$start{$parameter$limit}"
    end
    # A type with braces: a value, a limit or a type stands in them.
    function make_braces_type()
        choice = rand(random, 1:5)
        choice == 1 && return "Vector{<:$(make_name("struct"))}"
        choice == 2 && return "$(make_name("struct")){$(make_name("struct")),<:$(make_name("abstract"))}"
        choice == 3 && return "Type{$(make_name("struct"))}"
        choice == 4 && return "Val{:$(choose_name(random, "function"))}"
        return "$(make_name("struct")){Vector{$(isempty(parameter) ? "Int" : parameter)}}"
    end
    make_braces_part() = !isempty(parameter) && rand(random) < 0.7 ? parameter : rand(random) < 0.5 ? "Int" : make_name("struct")
    # A type of a field or of an argument. The open types are an abstract type, `Any` and a union. A name of the type `Any` has no `::`, as the server
    # prints it.
    typed(name) = (written = type(); written == "Any" ? name : "$name::$written")
    function type()
        !isempty(parameter) && rand(random) < 0.5 && return rand(random, (parameter, "Vector{$parameter}"))
        rand(random) < 0.05 && return make_braces_type()
        choice = rand(random)
        choice < 0.4 && return "Int"
        choice < 0.7 && return make_name("struct")
        choice < 0.8 && return make_name("abstract")
        choice < 0.87 && return "Any"
        return "Union{$(rand(random, ("Nothing", "Int"))), $(make_name("struct"))}"
    end
    function make_value(depth)
        rand(random) < 0.05 && return "nothing"
        choice = rand(random, 1:(depth == 0 ? 3 : 8))
        choice == 1 && return string(rand(random, 0:9))
        choice == 2 && return make_name("constant")
        choice == 3 && return "x.$(choose_name(random, "field"))"
        choice == 4 && return isempty(parameter) || rand(random) < 0.5 ? "x" : parameter
        if choice == 5
            name, count = rand(random, OWN_METHODS)
            return write_call(name, ["x"; [make_value(depth - 1) for _ in 2:count]])
        end
        choice == 6 && return "$(make_name("struct")){$(make_braces_part())}($(join((make_value(depth - 1) for _ in 1:rand(random, 0:2)), ", ")))"
        return "$(make_name("function"))($(join((make_value(depth - 1) for _ in 1:rand(random, 0:2)), ", ")))"
    end
    # What each value of a struct keeps reads the value.
    rand(random) < 0.04 && return "maintains($(make_name("struct")), x -> x.$(choose_name(random, "field")) == $(make_value(1)))"
    # A `precompile` names a function or a struct, and types. Many of its lists fit no method.
    if rand(random) < 0.04
        listed() = rand(random, ("Int", make_name("struct"), make_name("struct"), "Vector{$(make_name("struct"))}", "$(make_name("struct")){Int}", make_name("abstract"), "typeof($(make_name("function")))"))
        types = [listed() for _ in 1:rand(random, 0:2)]
        return "precompile($(make_name(rand(random) < 0.8 ? "function" : "struct")), ($(join(types, ", "))$(length(types) == 1 ? "," : "")))"
    end
    # A set of restrictions holds words and sets of the language and other constants.
    make_restrictions() = join((rand(random) < 0.5 ? rand(random, ("ends", "!writes", "condition", "test")) : make_name("constant") for _ in 1:rand(random, 1:2)), ", ")
    # A comment belongs to the definition below it. The line of a function can have one too, and it can have the set of the function.
    rand(random) < 0.1 && return "# Note $(rand(random, 1:3)).\n" * (rand(random) < 0.3 ? "function $(make_name("function", 0.1)) end" : make_random_text(random, checked))
    rand(random) < 0.06 && return rand(random) < 0.7 ? "keeps($(make_name("function", 0.1)), $(make_restrictions()))" : "function $(make_name("function")) end"
    # A method that makes the value with `new` stands inside the struct. It has type parameters of its own, which can have the name of that of the struct.
    function make_inner_method(name)
        rand(random) < 0.75 && return ""
        note = rand(random) < 0.2 ? " # Inside $(rand(random, 1:3)).\n" : ""
        outer, parameter = parameter, rand(random, ("", "P", "P", "Q"))
        braces() = rand(random) < 0.5 ? "" : "{$(isempty(parameter) ? "Int" : parameter)}"
        where_part = isempty(parameter) ? "" : " where {$parameter}"
        text = "$note function $name$(braces())(x$(isempty(where_part) ? "" : "::$parameter"))$where_part\n  return new$(braces())($(make_value(1)))\n end\n"
        parameter = outer
        return text
    end
    choice = rand(random, 1:8)
    # A constant is a number, a type or a set of restrictions.
    make_constant_value(choice) = choice < 0.1 ? make_braces_type() : choice < 0.6 ? rand(random, 0:9) : "restrictions($(make_restrictions()))"
    choice == 1 && return "const $(make_name("constant", 0.1)) = $(make_constant_value(rand(random)))"
    choice == 8 && return "abstract type $(make_name("abstract", 0.1))$(make_parameter("")) end"
    if choice <= 3
        name = make_name("struct", 0.1)
        parameters = make_parameter("")
        supertype = rand(random) < 0.4 ? " <: $(make_name("abstract"))$(isempty(parameter) ? "" : "{$parameter}")" : ""
        fields = shuffle(random, RANDOM_NAMES["field"])[1:rand(random, 0:3)]
        return "struct $name$parameters$supertype\n" * join(" $(typed(field))\n" for field in fields) * make_inner_method(name) * "end"
    end
    # A condition reads the values of the call. A `provides` gives the result a name, which can be the name of a thing. A comment belongs to the condition
    # below it. A condition can have a level, also the default one, which the text that `show` gives does not have.
    function make_condition(kind)
        rand(random) < 0.7 && return ""
        note = rand(random) < 0.2 ? " # Bound $(rand(random, 1:3)).\n" : ""
        result = rand(random) < 0.8 ? "r" : choose_name(random, "constant")
        level = rand(random) < 0.3 ? ", $(rand(random, 1:2))" : ""
        kind == "provides" && return "$note provides($result -> $result == $(make_value(1))$level)\n"
        return "$note requires($(make_value(1)) == $(make_value(1))$level)\n"
    end
    make_word(word) = rand(random) < 0.8 ? word : choose_name(random, "constant")
    # A declaration names one fact or two, and a fact can give values, which read the values of the call. The name of a fact or of a value can be the name of a
    # thing. A comment belongs to the declaration below it. The words of the fact "no effect outside of the program" and `!writes` take no
    # value, `writes` takes values without a name: the argument, a field of a struct, or a name that is none of the two, and `throws` takes types. Each
    # other declaration is an error of the check.
    function make_declaration()
        rand(random) < 0.75 && return ""
        note = rand(random) < 0.2 ? " # Reason $(rand(random, 1:3)).\n" : ""
        return "$note declares($(join([make_fact() for _ in 1:rand(random, (1, 1, 2))], ", ")))\n"
    end
    function make_fact()
        fact = rand(random, ["ends", "!outside_effect", "outside_effect", "!writes", "throws", "writes"])
        if fact == "throws"
            types = join((rand(random) < 0.2 ? make_braces_type() : make_name("struct") for _ in 1:rand(random, 1:2)), ", ")
            return "throws($types)"
        end
        make_place() = (choice = rand(random); choice < 0.4 ? "x" : choice < 0.9 ? "$(make_name("struct")).$(choose_name(random, "field"))" : make_name("constant"))
        places = [make_place() for _ in 1:rand(random, fact == "writes" ? (1, 1, 2, 0) : (0, 0, 0, 0, 1))]
        values = ["$(make_word(name)) = $(make_value(1))" for name in shuffle(random, ["depth", "measure"])[1:rand(random, fact == "ends" ? (0:2) : (0, 0, 0, 1))]]
        given = isempty(places) && isempty(values) ? "" : "($(join([places; values], ", ")))"
        return "$(make_word(fact))$given"
    end
    make_kept() = rand(random) < 0.8 ? "" : (rand(random) < 0.2 ? " # Language $(rand(random, 1:3)).\n" : "") * " keeps($(make_restrictions()))\n"
    # A `while` can start with a `declares`, which is a part of the body. Its names of values are no names of things.
    make_loop() = rand(random) < 0.8 ? "" : " while $(make_value(1)) > 0\n  declares(ends($(make_word("measure")) = $(make_value(1))))\n  break\n end\n"
    # An argument or a variable can have the name of a thing. A test of the type of the argument narrows it.
    argument, variable = rand(random) < 0.7 ? "x" : choose_name(random, "function"), choose_name(random, "constant")
    parameters = make_parameter(" where ")
    head = "$(make_name("function", 0.1))($(typed(argument)))$parameters"
    if rand(random) < 0.15
        (name, count), first_type = rand(random, OWN_METHODS), make_name("struct")
        other = count == 1 ? "" : ", $(rand(random) < 0.7 ? "y::$first_type" : typed("y"))"
        head = "$(write_method_name(name, first.(OWN_METHODS)))($argument::$first_type$other)$parameters"
    end
    if rand(random) < 0.1
        # A method of a type in braces, whose name is that of the type.
        head = "$(make_name("struct", 0.1)){$(make_braces_part())}($(typed(argument)))$parameters"
    end
    if rand(random) < 0.08
        # A method of an abstract type or of a struct.
        head = "$(make_name(rand(random, ("abstract", "abstract", "struct")), 0.1))($(typed(argument)))$parameters"
    end
    test = rand(random) < 0.2 ? " if $argument isa $(rand(random) < 0.1 ? make_braces_type() : make_name("struct"))\n  return $(make_value(1))\n end\n" : ""
    return "function $head\n" * make_condition("requires") * make_condition("provides") * make_declaration() * make_kept() *
           " $variable = $(make_value(1))\n$(make_loop())$test return $(make_value(2))\nend"
end

"""
Whether a text can not come back, because a name in it has no number and more than one thing has this name. The agent must then choose. One edit can give two
things a name that no thing had.
"""
function is_name_unclear(exception, texts)
    found = exception isa EditException ? match(r"(has more than one field|more than one thing has the name) (\w+):", exception.message) : nothing
    found === nothing && return false
    start = startswith(found[1], "has") ? "\\." : "(?<![\\w.])"
    return any(text -> contains(text, Regex("$start$(found[2])\\b")), texts)
end

"The questions whose answer comes from the body of a definition. A field without a number there has only its name."
const BODY_QUESTIONS = (Compiler.ASK_FUNCTION, Compiler.ASK_BODY, Compiler.ASK_LOCAL_FACTS, Compiler.ASK_CHANGED_READS)

"""
The answers about a checked program that read the name of a thing, and that must not. Only the fields of a struct give their names to an answer: to the answer about a
use that has no number, and to `ASK_FIELD`, which finds a field by its name. The exact code of a method also asks the name of a field that the struct lost: stock Julia
then reads another field with this name. The code of a function has the names in the reason of a stop (decision 375), and it reads no other name. Each other answer reads
`ASK_NAME_ROLE`.
"""
function find_name_readers(checked)
    (; program) = Giulia.use_questions!(checked)
    is_reader(question) = !(question.kind in (Compiler.ASK_NAME_ROLE, Compiler.ASK_FIELD)) && any(number -> program.questions[number].kind == Compiler.ASK_NAME, question.reads[1:2:end])
    # The code of a slot that the compiler makes, such as an exact code, has the text of its definition.
    function has_open_field(slot)
        definition = Compiler.find_code_definition(program, Compiler.get_number!(program.names, slot))
        definition == 0 && return false
        fields = filter(startswith('.'), find_content_names(checked.program.definitions[program.names.texts[definition]]))
        return any(!startswith(".var\"~"), fields) || !isempty(fields) && contains(slot, " where {")
    end
    # Whether the reason of a stop has each name that an answer reads.
    function has_names_in_stops(question)
        question.answer == 0 && return false
        reasons = list_stop_reasons(Compiler.get_answer_text!(program, question.answer))
        names = [Compiler.ask_shown_name(program, program.questions[number].name) for number in question.reads[1:2:end] if program.questions[number].kind == Compiler.ASK_NAME]
        return all(name -> any(contains(Regex("(?<!\\w)\\Q$name\\E(?!\\w)")), reasons), names)
    end
    return [(question.kind, slot) for question in program.questions if is_reader(question)
            for slot in (program.names.texts[question.name],) if !(question.kind in BODY_QUESTIONS && (has_open_field(slot) || has_names_in_stops(question)))]
end

"The reasons of the stops in the code of a function. The code gives the address of such a text to the run process as a number, and that of no other text."
function list_stop_reasons(code::AbstractString)
    texts = Dict(String(found[1]) => found[2] for found in eachmatch(r"(@t\$0_\d+) = private unnamed_addr constant [^\n]* c\"([^\"\n]*)\\00\"", code))
    numbers = unique(String(found[1]) for found in eachmatch(r"ptrtoint ptr getelementptr \(i8, ptr (@t\$0_\d+), i64 8\) to i64", code))
    return [replace(texts[number], r"\\[0-9A-F]{2}" => byte -> string(Char(parse(UInt8, byte[2:3]; base = 16)))) for number in numbers if haskey(texts, number)]
end

"Choose a random command and its input for a program. The command has its name first."
function choose_random_edit(random, checked)
    (; program) = checked
    # Two `~` ask for the name with its number. A method has the names and the numbers of its function and of its types.
    slots = Set(Giulia.get_thing_slot(program, thing) for thing in Iterators.flatten((keys(program.contents), keys(program.names))))
    references = sort!(show_names(checked, [replace(slot, "~" => "~~") for slot in slots]))
    # The name of a function of the language means its methods.
    isempty(references) || append!(references, unique!(first.(OWN_METHODS)))
    free_fields = list_free_fields(program)
    if !isempty(free_fields) && rand(random) < 0.3
        field = rand(random, free_fields)
        return ["set"], "struct $(choose_name(random, "struct"))\n $(program.names[field])$(write_low(program.short_numbers[field]))::Int\nend"
    end
    choice = rand(random)
    (choice < 0.5 || isempty(references)) && return ["set"], join((make_random_text(random, checked) for _ in 1:rand(random, 1:3)), "\n")
    choice < 0.65 && return ["rename", rand(random, references), choose_name(random, rand(random, ["struct", "abstract", "function", "constant", "field"]))], ""
    choice < 0.75 && return ["delete", rand(random, references)], ""
    choice < 0.85 && return ["move", rand(random, references), rand(random, ["main.gl", "other.gl"])], ""
    return ["bind", rand(random, references), rand(random, references)], ""
end

"The fields of each struct of a program."
list_struct_fields(program) =
    [thing => [field.name for field in content.definition.fields] for (thing, content) in program.contents if content.definition isa StructDefinition]

"Stop when two structs have one field. Its uses have only its number, so they could not say which struct they mean."
check_field_structs(program) = allunique(Iterators.flatten(last.(list_struct_fields(program)))) || error("two structs have one field: $(list_struct_fields(program))")

"The fields that something uses, and whose struct was deleted. A new struct can get such a field by its number."
function list_free_fields(program)
    used = Set(match[1] for content in values(program.contents) for match in eachmatch(r"\.var\"(~\w+)\"", content.text))
    return sort!(collect(String, setdiff(used, Iterators.flatten(last.(list_struct_fields(program))))))
end

"The things of a program with a name."
get_live_things(program, name) = [thing for (thing, other) in program.names if other == name && haskey(program.contents, thing)]

"The names of the arguments of a function in its text. An argument of the type `Any` has no `::` in the text."
function find_argument_names(text)
    found = match(r"^function [^(\n]*\(([^\n]*)\)"m, text)
    return found === nothing ? String[] : [String(first(split(argument, "::"))) for argument in split(found[1], ", ")]
end

"Stop when a name waits for its thing and there is one, or when the checks are not those of a new compiler."
function check_edited_program(checked)
    check_field_structs(checked.program)
    for thing in keys(checked.program.contents)
        text = get_definition_text(checked.program, thing)
        for name in find_content_names(text)
            any(name in names for names in values(RANDOM_NAMES)) && length(get_live_things(checked.program, name)) == 1 || continue
            # An argument, a variable, the name of a result, the name of a fact or of a value in a `declares`, a type parameter, and a symbol are no things.
            contains(text, Regex("\\b$name(::| = | -> )|\\bdeclares\\((?:[^()]|(\\((?:[^()]|(?-1))*\\)))*(?<=[(, !])$name\\b|(\\bwhere |^(struct|abstract type) \\S+)\\{$name\\b|:$name\\}", "m")) || name in find_argument_names(text) || error("$name has no thing in $text")
        end
    end
    (; names, short_numbers) = checked.program
    keys(names) == keys(short_numbers) && allunique(values(short_numbers)) || error("not each name has a number of its own: $names $short_numbers")
    other = make_checked_program(checked.program)
    is_same(checked, other) || error("the checks are not those of a new compiler")
    # The compiler keeps the text of each thing, and uses it again when nothing of it changed.
    # A save is refused when a load could not read its files.
    get_saved_files(checked) == get_saved_files(other) || error("the files for git are not those of a new compiler")
end

"""
Make random edits of one program. After each one, the names of each content that did not come with the request have the things that they had. Only a
name without a thing can get one, and `bind` changes one thing into another. Return how many edits were made, refused, and bound an open name.
"""
function check_random_edits(random, edit_count)
    counts = Dict(name => 0 for name in (:made, :refused, :opened, :shown, :unclear, :valid, :other_name))
    checked = make_checked_program(Giulia.EMPTY_PROGRAM.program)
    for _ in 1:edit_count
        (; program) = checked
        arguments, input = choose_random_edit(random, checked)
        exchange = arguments[1] == "bind" ? arguments[2:3] : nothing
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
        # Both texts order the members of a union by the names after the edit, where `bind` gives its old thing the name of the new one.
        old_names = Dict(thing => get(after.program.names, thing, name) for (thing, name) in program.names)
        exchange === nothing || (old_names[chop(exchange[1]; head = 4, tail = 1)] = after.program.names[chop(exchange[2]; head = 4, tail = 1)])
        for (thing, content) in program.contents
            new_content = get(after.program.contents, thing, nothing)
            (new_content === nothing || thing in edited.given || has_same_definition(program, after.program, thing)) && continue
            old_text, new_text = sort_union_members(old_names, get_definition_text(program, thing)), sort_union_members(after.program.names, get_definition_text(after.program, thing))
            for (old_name, new_name) in zip(find_content_names(old_text), find_content_names(new_text))
                old_name == new_name && continue
                if contains(old_name, '~')
                    exchange !== nothing && lstrip(old_name, '.') == exchange[1] && lstrip(new_name, '.') == exchange[2] || error("$old_name is $new_name now, after $arguments $input")
                else
                    number = match(r"~\w+", new_name).match
                    after.program.names[number] == lstrip(old_name, '.') || error("$old_name got a thing with another name")
                    startswith(old_name, '.') || get_live_things(after.program, old_name) == [number] || error("$old_name got one of more things")
                    counts[:opened] += 1
                end
            end
        end
        check_edited_program(after)
        for (thing, number) in after.program.short_numbers
            get(program.short_numbers, thing, number) == number || error("the thing $thing has another number, after $arguments $input")
        end
        arguments[1] == "set" && (counts[:other_name] += any(((thing, name),) -> get(program.names, thing, name) != name, after.program.names))
        # The text that an agent sees leads back to the same things.
        if rand(random) < 0.2
            counts[:shown] += 1
            for (thing, content) in after.program.contents
                Giulia.is_group(content) && continue
                text = Giulia.show_text(after, thing)
                changes = try
                    edit_program(Giulia.make_edit("set", String[], text), after).changes
                catch exception
                    is_name_unclear(exception, [text]) ? (counts[:unclear] += 1; []) : rethrow()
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
