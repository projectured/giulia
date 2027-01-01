# The random comparison of the queries: after random edits, each query gives what a search in the texts of the whole program gives.

using Giulia: AbstractTypeDefinition, AnswerEntries, QueryParameters, StructDefinition, compare_programs, describe_thing, find_things, find_uses, get_thing_slot, is_group, list_program, show_names, show_text

load_helpers("BinderComparison", "NamedProgram")

"Ask a query without a limit. Return the fields of the answer."
ask_query(find, checked, references = String[], groups = String[]) =
    find(AnswerEntries(typemax(Int)), checked, QueryParameters(references, groups, typemax(Int)))

is_number(name::Symbol) = startswith(string(name), '~')
is_set_name(name) = !Compiler.is_restriction_word(string(name))

"""
The uses in the content of a definition, which Julia reads: pairs of a name and whether it is the one of a field. A name is the number of a thing, or a text that
has no thing. The name of the definition, of its fields, of its variables and of its type parameters is no use.
"""
function find_written_uses(text)
    uses = Set{Tuple{String,Bool}}()
    add(name, is_field = false) = (push!(uses, (string(name), is_field)); nothing)
    parameters = Set{Symbol}()
    # A type names the type before its braces, and those in them. A symbol, as in `Val{:dark}`, and a number are no names.
    add_type(_) = nothing
    add_type(type::Symbol) = type in parameters || add(type)
    add_type(type::Expr) = foreach(add_type, type.args)
    # The type parameters, each one with the limit that it can have.
    function add_parameters(written)
        foreach(parameter -> push!(parameters, parameter isa Symbol ? parameter : parameter.args[1]), written)
        foreach(parameter -> parameter isa Expr && add_type(parameter.args[2]), written)
    end
    # The head of a struct and of an abstract type: `Name{T} <: Supertype{T}`.
    function add_head(head)
        name = Meta.isexpr(head, :<:) ? head.args[1] : head
        name isa Expr && add_parameters(name.args[2:end])
        Meta.isexpr(head, :<:) && add_type(head.args[2])
    end
    # An argument of the type `Any` has no `::` in the text.
    get_argument_name(argument) = argument isa Symbol ? argument : argument.args[1]
    definition = Meta.parse(text)
    if Meta.isexpr(definition, :call) && definition.args[1] === :maintains
        # The condition of a struct is a method with the argument `list::List`.
        _, type, closure = definition.args
        definition = Expr(:function, :(maintains($(closure.args[1])::$type)), closure.args[2])
    end
    if definition.head === :struct
        add_head(definition.args[2])
        foreach(field -> add_type(field.args[2]), filter(field -> field isa Expr, definition.args[3].args))
    elseif definition.head === :abstract
        add_head(definition.args[1])
    elseif definition.head === :const && Meta.isexpr(definition.args[1].args[2], :call)
        # A set of restrictions names other sets.
        foreach(add, filter(is_set_name, definition.args[1].args[2].args[2:end]))
    elseif definition.head === :call && definition.args[1] === :precompile
        add(definition.args[2])
        foreach(type -> Meta.isexpr(type, :call) ? add(type.args[2]) : add_type(type), definition.args[3].args)
    elseif definition.head === :call
        # The line of a function with its set: `keeps(area, Algorithm)`.
        foreach(add, filter(is_set_name, definition.args[3:end]))
    elseif definition.head === :const
        # A name for a type.
        add_type(definition.args[1].args[2])
    elseif definition.head === :function && length(definition.args) == 2
        call, body = definition.args
        if call.head === :where
            add_parameters(call.args[2:end])
            call = call.args[1]
        end
        # The braces of a method such as `Box{Item}(x)` name types. The name before them is that of the method.
        Meta.isexpr(call.args[1], :curly) && foreach(add_type, call.args[1].args[2:end])
        variables = union!(Set{Symbol}(get_argument_name(argument) for argument in call.args[2:end]), parameters)
        find_variables(_) = nothing
        find_variables(code::Expr) = (code.head === :(=) && code.args[1] isa Symbol && push!(variables, code.args[1]); foreach(find_variables, code.args))
        find_variables(body)
        find_code_uses(_) = nothing
        # The `new` of a struct is no name.
        find_code_uses(name::Symbol) = name in variables || name === :new || add(name)
        function find_code_uses(code::Expr)
            if code.head === :.
                add(code.args[2].value, true)
                find_code_uses(code.args[1])
            elseif code.head === :call && code.args[1] === :declares
                # A declaration is no call. The word of a fact, which can have a `!`, and the name of a value are no uses. A value without a name is a use.
                remove_not(fact) = Meta.isexpr(fact, :call, 2) && fact.args[1] === :! ? fact.args[2] : fact
                for fact in remove_not.(code.args[2:end]), value in (Meta.isexpr(fact, :call) ? fact.args[2:end] : [])
                    find_code_uses(Meta.isexpr(value, :kw) ? value.args[2] : value)
                end
            elseif code.head === :call && code.args[1] === :keeps
                # The names of a `keeps` are sets, also when a variable has such a name.
                foreach(add, filter(is_set_name, code.args[2:end]))
            elseif code.head === :call
                # A condition is no call. A call of a variable is the call of its value, and no use of a thing with this name.
                code.args[1] in (:requires, :provides) || find_code_uses(code.args[1])
                foreach(find_code_uses, code.args[2:end])
            elseif code.head === :->
                # The name of the result of a `provides` is a name only in its condition.
                is_new = !(code.args[1] in variables)
                push!(variables, code.args[1])
                find_code_uses(code.args[2])
                is_new && delete!(variables, code.args[1])
            else
                foreach(find_code_uses, code.args)
            end
        end
        find_code_uses(body)
        foreach(argument -> add_type(argument.args[2]), filter(argument -> argument isa Expr, call.args[2:end]))
    end
    return uses
end

"The lines of a text that contain a part, without the spaces around them."
find_lines(text, part) = [strip(line) for line in split(text, '\n') if contains(line, part)]

show_comment(checked, group) = (text = checked.program.contents[group].text; join(split(text, '\n')[1:end-1], '\n'))

"Stop when the lines of a use are no lines of the definition, or do not have the name."
function check_lines(checked, definition, lines, name)
    text = split(show_text(checked, definition), '\n')
    isempty(lines) && error("a use has no line in $definition")
    for piece in lines
        pieces = split(piece, '\n')
        is_here(first) = all(index -> strip(text[first+index-1]) == strip(pieces[index]), eachindex(pieces))
        any(is_here, 1:length(text)-length(pieces)+1) || error("$(repr(piece)) is not in $(join(text, '\n'))")
        contains(piece, Regex("(?<![\\w])\\Q$name\\E(?![A-Za-z0-9_])")) || error("$(repr(piece)) does not have $name")
    end
end

"Compare the uses of each thing, and of each name without a thing, with a search in all contents. Return how many uses there are."
function compare_uses(checked)
    (; program) = checked
    definitions = [thing for (thing, content) in program.contents if content.definition !== nothing || haskey(program.keeps, thing)]
    uses = Dict(thing => find_written_uses(get_definition_text(program, thing)) for thing in definitions)
    shown(thing) = only(show_names(checked, [get_thing_slot(program, thing)]))
    exact(thing) = only(show_names(checked, [replace(get_thing_slot(program, thing), "~" => "~~")]))
    made_codes = Dict{String,Vector{String}}()
    for (slot, check) in checked.checks
        check isa FunctionCheck && Giulia.is_exact_slot(slot) && check.definition !== nothing && push!(get!(() -> String[], made_codes, check.definition), slot)
    end
    slot_things = Dict(Giulia.find_definition_slot(program, thing) => thing for thing in definitions)
    count = 0
    for thing in collect(keys(program.names))
        haskey(program.contents, thing) && is_group(program.contents[thing]) && continue
        expected = filter(user -> any(((name, _),) -> name == thing, uses[user]), definitions)
        isempty(find_things(checked, exact(thing))) && (isempty(expected) || error("$(exact(thing)) has users and is not found"); continue)
        found = only(ask_query(find_uses, checked, [exact(thing)]).uses).definitions
        Set(entry.slot for entry in found) == Set(shown.(expected)) && allunique(entry.slot for entry in found) ||
            error("the uses of $(exact(thing)) are $([entry.slot for entry in found]), and not $(shown.(expected))")
        by_slot = Dict(shown(user) => user for user in expected)
        foreach(entry -> check_lines(checked, by_slot[entry.slot], entry.lines, program.names[thing]), found)
        count += length(found)
    end
    for method in definitions
        program.contents[method].definition isa FunctionDefinition || continue
        slot = get_thing_slot(program, method)
        # A type without a thing has no exact name, so the name of a method can mean more than one.
        found = Set(entry.slot for use in ask_query(find_uses, checked, [exact(method)]).uses if use.thing == shown(method) for entry in use.definitions)
        # A method of the language calls the methods of the program for the text: `a < b` calls `isless(a, b)`.
        # The own check of a method with type parameters does not know a call whose types depend on them, so the codes that the compiler made from it count too.
        function reaches(user, part, fits = ==)
            own_slot = Giulia.find_definition_slot(program, user)
            waiting, seen = [own_slot; get(made_codes, own_slot, String[])], Set{String}()
            while !isempty(waiting)
                check = get(checked.checks, pop!(waiting), nothing)
                for called in setdiff(check isa FunctionCheck ? [check.called_slots; check.value_slots] : String[], seen)
                    fits(replace(called, r"\) where \{.*\}$" => ")"), part) && return true
                    push!(seen, called)
                    startswith(called, "language ") && push!(waiting, called)
                end
            end
            return false
        end
        calls(user) = reaches(user, slot)
        callers = Set(shown(user) for user in definitions if calls(user))
        shown_callers = describe_thing(checked, method).callers
        Set(shown_callers) == callers && allunique(shown_callers) || error("$(exact(method)) has the callers $callers, and `show` gives $shown_callers")
        issubset(callers, found) || error("$(exact(method)) has the callers $callers, and the uses are $found")
        # Without an error, the checker knows each method. A method can have the function as a value and not call it. A call in code that never runs
        # calls none, and a call with a value of an open type selects its method when the program runs. Only a function with one method finds these two.
        value_slot = "type Typeof {$(program.contents[method].definition.name)}"
        others = [user for user in definitions if shown(user) in found && !calls(user) && !reaches(user, value_slot)]
        is_only_method = !any(other -> other != method && program.contents[other].definition isa FunctionDefinition &&
                                       program.contents[other].definition.name == program.contents[method].definition.name, definitions)
        # The code after a call that never returns does not run either. The exact code of a method can stop before each `return` with a value, and then its result type is that of a function
        # without a value.
        function never_returns(called)
            check = get(checked.checks, called, nothing)
            check isa FunctionCheck || return false
            return check.result_type === nothing || check.result_type == "nothing" && haskey(slot_things, check.definition) && contains(get_definition_text(program, slot_things[check.definition]), r"^ *return \S"m)
        end
        function calls_without_return(user)
            own_slot = Giulia.find_definition_slot(program, user)
            codes = [get(checked.checks, code, nothing) for code in [own_slot; get(made_codes, own_slot, String[])]]
            return any(check -> check isa FunctionCheck && any(never_returns, check.called_slots), codes)
        end
        can_have_dead_code(user) = contains(get_definition_text(program, user), r" isa |[!=]== nothing") || calls_without_return(user)
        selects_in_run(user) = reaches(user, "select $(program.contents[method].definition.name)(", startswith)
        # A `precompile` with an error can mean each method of its function, so it is a use of each one.
        is_precompile(user) = contains(get_definition_text(program, user), r"^precompile\("m)
        # The own check of a method with type parameters does not know the method for a value of the type `T`, so each use that can call the method is one. The condition of a struct
        # has the type parameters of the struct.
        function has_type_parameters(user)
            text = get_definition_text(program, user)
            condition = match(r"^maintains\(var\"(~\w+)\","m, text)
            condition === nothing && return contains(text, ") where {")
            holder = String(condition[1])
            return haskey(program.contents, holder) && contains(get_definition_text(program, holder), r"^(mutable )?struct var\"~\w+\"\{"m)
        end
        is_expected(user) = !is_valid(checked.checks[Giulia.find_definition_slot(program, user)]) || has_type_parameters(user) || is_precompile(user) ||
                            is_only_method && (can_have_dead_code(user) || selects_in_run(user))
        all(is_expected, others) ||
            error("$(exact(method)) has too many uses: $found")
    end
    for (kind, names) in RANDOM_NAMES, name in names
        kind == "field" && continue
        expected = Set(shown(user) for user in definitions if (name, false) in uses[user])
        answer = isempty(expected) && isempty(find_things(checked, name)) ? (;) : ask_query(find_uses, checked, [name])
        found = haskey(answer, :unbound) ? only(answer.unbound).definitions : []
        Set(entry.slot for entry in found) == expected || error("the unbound uses of $name are $found, and not $expected")
    end
    for name in RANDOM_NAMES["field"]
        users = Dict(shown(user) => user for user in definitions if (name, true) in uses[user])
        isempty(users) || (count += compare_field_uses(checked, name, users, exact))
    end
    return count
end

"""
The types of the objects in which the checks of a definition looked for a field by its name, from the questions of the compiler: those of the text itself, and
those of each exact code.
"""
function find_asked_types(checked, name)
    (; program) = Giulia.use_questions!(checked)
    get_text(number) = program.names.texts[number]
    asked = Dict{String,Vector{String}}()
    for question in program.questions
        # An edit can leave a code that nothing calls now, and the checks do not have it.
        question.kind == Compiler.ASK_BODY && haskey(checked.checks, get_text(question.name)) || continue
        fields = [get_text(program.questions[number].name) for number in question.reads[1:2:end] if program.questions[number].kind == Compiler.ASK_FIELD]
        types = [text[ncodeunits(name)+2:end-1] for text in fields if startswith(text, "$name(")]
        definition = isempty(types) ? 0 : Compiler.find_code_definition(program, question.name)
        definition == 0 || append!(get!(asked, get_text(definition), String[]), types)
    end
    return asked
end

"""
Compare the open uses of a field in each struct and each abstract type of a program with the questions of the compiler. `users` has the definitions whose text uses the
field by its name, by their names in an answer. Return how many uses there are.
"""
function compare_field_uses(checked, name, users, exact)
    (; program) = checked
    count, unbound_users = 0, nothing
    asked = find_asked_types(checked, name)
    for (type, content) in program.contents
        content.definition isa Union{StructDefinition,AbstractTypeDefinition} || continue
        reference = "$(exact(type)).$name"
        answer = try
            ask_query(find_uses, checked, [reference])
        catch exception
            exception isa EditException || rethrow()
            (;)
        end
        list_found(list) = haskey(answer, list) ? only(getproperty(answer, list)).definitions : []
        open, unbound = list_found(:open_uses), list_found(:unbound)
        for entry in [open; unbound]
            haskey(users, entry.slot) || error("$(entry.slot) uses no field $name by its name, and it is in the uses of $reference")
            check_lines(checked, users[entry.slot], entry.lines, name)
        end
        # What the compiler does not know about an object does not depend on the type that somebody asks for.
        unbound_slots = [entry.slot for entry in unbound]
        something(unbound_users, unbound_slots) == unbound_slots || error("the unbound uses of $reference are $unbound_slots, and those of another type $unbound_users")
        unbound_users = unbound_slots
        found = Set(entry.slot for entry in open)
        # A query can move the questions of the program to another memory.
        questions = Giulia.use_questions!(checked).program
        get_number(text) = Compiler.get_number!(questions.names, text)
        for (shown, user) in users
            slot = Giulia.find_definition_slot(program, user)
            fits = any(object -> Compiler.can_meet(questions, get_number(object), get_number(type)), get(asked, slot, String[]))
            fits && !(shown in found) && error("the object of a use in $shown can be a $(exact(type)), and the uses of $reference are $found")
            # A definition with an error can use the field of a struct that does not have it. A method with type parameters knows the limit of each one, and `hasfield`
            # can ask about each type.
            text = get_definition_text(program, user)
            is_expected = fits || !is_valid(checked.checks[slot]) || contains(text, ") where {") || contains(text, r"\b(hasfield|fieldtype|isdefined)\(")
            shown in found && !is_expected && error("no object of a use in $shown can be a $(exact(type)), and it is in the uses of $reference")
        end
        count += length(open)
    end
    return count
end

"""
Write a method with a type parameter that reads a field of a random struct, and two calls of it: one with a value of an open type, and one that gives the method an exact code for this struct. The run can
then give the method a value of each struct, so its use counts for each struct that has a field with this name. Without the open call, it counts only for the struct of the exact call and for a struct below it. The program itself
does not change. Return for how many other structs the use counts.
"""
function compare_general_uses(random, checked)
    (; program) = checked
    structs = [thing => [program.names[field.name] for field in content.definition.fields] for (thing, content) in program.contents if content.definition isa StructDefinition]
    exact(thing) = only(show_names(checked, [replace(get_thing_slot(program, thing), "~" => "~~")]))
    # The text of an argument would need a type in the braces of a struct with type parameters.
    chosen = [thing => name for (thing, names) in sort!(structs; by = first) for name in names if !contains(exact(thing), '{') && !contains(get_definition_text(program, thing), r"^(mutable )?struct [^\n]*\{"m)]
    isempty(chosen) && return 0
    owner, name = rand(random, chosen)
    # With a second method, the open call asks for the method in the run.
    other_method = rand(random, Bool) ? "function read_general(value::String)\n    return 0\nend\n" : ""
    text = "function read_general(value::P) where {P}\n    return value.$name\nend\n$(other_method)function call_open(value)\n    return read_general(value)\nend\n" *
           "function call_exact(value::$(exact(owner)))\n    return read_general(value)\nend\n"
    edit(arguments, input, before) = make_checked_program(edit_program(Giulia.make_edit(arguments[1], arguments[2:end], input), before, rand(random, UInt64)).program, before)
    with_open_call = edit(["set"], text, checked)
    exact_call = only(thing for (thing, other) in with_open_call.program.names if other == "call_exact")
    # The struct can have an error, such as a field of a type that does not exist. Then the exact call has no code.
    is_valid(only(check for (slot, check) in with_open_call.checks if startswith(slot, "$exact_call("))) || return 0
    without_open_call = edit(["delete", "call_open"], "", with_open_call)
    count = 0
    for (thing, names) in structs, (now, is_open) in (with_open_call => true, without_open_call => false)
        name in names || continue
        answer = ask_query(find_uses, now, ["$(exact(thing)).$name"])
        is_found = haskey(answer, :open_uses) && any(entry -> startswith(entry.slot, "read_general("), only(answer.open_uses).definitions)
        # A random struct can stand below another struct, which is an error. The exact call for the struct above then takes its values too.
        questions = Giulia.use_questions!(now).program
        get_number(other) = Compiler.get_number!(questions.names, get_thing_slot(now.program, other))
        is_found == (is_open || Compiler.can_meet(questions, get_number(owner), get_number(thing))) ||
            error("the open uses of $(exact(thing)).$name $(is_found ? "have" : "do not have") the general method $(is_open ? "with" : "without") the open call:\n$text")
        count += is_open && thing != owner
    end
    return count
end

# The types and the values of the argument for `compare_error_uses`.
const ERROR_ARGUMENTS = ["Int" => "1", "Bool" => "true", "String" => "\"a\""]

"""
Write a method that calls a random function on some lines, with an error between them. The compiler does not know the method of a call behind the error, so this call counts for each method of the function.
The method stands in the program in three forms: with the type of its argument, with a type parameter, and with a type parameter and a call that gives it an exact code for this type. The exact code stops
at the error and has no error of its own, and the call must not take a use away that the form with the type has. Without an error, the exact code knows each method, and both forms have the same uses.
A call that no method takes is an error only in the form with the type. The exact code knows that it calls none.
The program itself does not change. Return how many uses the exact code does not know.
"""
function compare_error_uses(random, checked)
    (; program) = checked
    is_function(definition) = definition isa FunctionDefinition && startswith(definition.name, '~') && !contains(definition.name, '{') && !haskey(program.contents, definition.name)
    lists = Dict{String,Vector{String}}()
    foreach(((thing, content),) -> is_function(content.definition) && push!(get!(() -> String[], lists, content.definition.name), thing), program.contents)
    names = sort!([name for (name, methods) in lists if length(methods) > 1])
    own_methods = ["function call_item(value::$type)\n    return $index\nend\n" for (index, type) in enumerate(("Int", "String", "Bool", "Integer", "Any"))]
    # The random programs have few functions with more than one method for the number of the arguments of a call, so half of the calls are of a function with methods for one argument.
    is_own = isempty(names) || rand(random, Bool)
    name = is_own ? "call_item" : rand(random, names)
    called_name = is_own ? name : only(show_names(checked, [replace(name, "~" => "~~")]))
    count = is_own ? 1 : length(program.contents[rand(random, sort!(lists[name]))].definition.arguments)
    type, value = rand(random, ERROR_ARGUMENTS)
    error_line = rand(random, ("first = missing_name", "first = find_nothing()", "first = 2"))
    make_call() = "$called_name($(join(rand(random, ("first", "value", "1"), count), ", ")))"
    # The variable has a value before the error, so that a call can stand before it.
    lines = ["first = 1"; [make_call() for _ in 1:rand(random, 0:2)]; error_line; [make_call() for _ in 1:rand(random, 1:2)]]
    body = join("    $line\n" for line in lines) * "    return 0\nend\n"
    added = is_own ? join(shuffle(random, own_methods)[1:rand(random, 2:5)]) : ""
    call = "function call_exact()\n    return call_behind($value)\nend\n"
    "The uses in `call_behind`, which are pairs of a method and a line, whether it has an error, and whether one of its calls has no method."
    function find_behind_uses(text)
        edit = Giulia.make_edit("set", String[], added * text)
        now = make_checked_program(edit_program(edit, checked, rand(random, UInt64)).program, checked)
        methods = is_own ? [thing for (thing, content) in now.program.contents if content.definition isa FunctionDefinition && get(now.program.names, content.definition.name, "") == name] : lists[name]
        uses = Set{Tuple{String,String}}()
        for method in methods
            slot = get_thing_slot(now.program, method)
            exact, shown = only(show_names(now, [replace(slot, "~" => "~~")])), only(show_names(now, [slot]))
            for use in ask_query(find_uses, now, [exact]).uses, entry in use.definitions
                use.thing == shown && startswith(entry.slot, "call_behind(") && union!(uses, [(shown, line) for line in entry.lines])
            end
        end
        checks = [check for (slot, check) in now.checks if startswith(only(show_names(now, [slot])), "call_behind(")]
        return (; uses, has_error = !all(is_valid, checks), has_no_method = any(check -> any(startswith("methods "), check.called_slots), checks))
    end
    typed = find_behind_uses("function call_behind(value::$type)\n$body$call")
    general = find_behind_uses("function call_behind(value::P) where {P}\n$body")
    exact = find_behind_uses("function call_behind(value::P) where {P}\n$body$call")
    program_text = "$added$body$call"
    exact.has_no_method || issubset(typed.uses, exact.uses) || error("the call of the method with a type parameter takes the uses $(setdiff(typed.uses, exact.uses)) away:\n$program_text")
    issubset(exact.uses, general.uses) || error("the call of the method with a type parameter adds the uses $(setdiff(exact.uses, general.uses)):\n$program_text")
    typed.has_error || typed.uses == exact.uses || error("without an error, the uses are $(exact.uses), and not $(typed.uses):\n$program_text")
    return length(setdiff(exact.uses, typed.uses))
end

"Compare the lists of a program with the texts of its groups. Return how many definitions contain a random text."
function compare_lists(random, checked)
    (; program) = checked
    groups = ask_query(list_program, checked).groups
    Set(entry.group for entry in groups) == Set(show_names(checked, [thing for (thing, content) in program.contents if is_group(content)])) || error("the groups are $groups")
    texts = Pair{String,String}[]
    contents = collect(keys(program.contents))
    things = Dict(zip(show_names(checked, [get_thing_slot(program, thing) for thing in contents]), contents))
    length(things) == length(contents) || error("two things have the same name")
    owners = find_inner_methods(program)
    for entry in groups
        group = things[entry.group]
        comment = show_comment(checked, group)
        push!(texts, entry.group => comment)
        get(entry, :comment, "") == chopprefix(first(split(comment, '\n')), "# ") || error("the group $(entry.group) has the comment $comment")
        listed = ask_query(list_program, checked, String[], [entry.group]).definitions
        length(listed) == entry.definitions || error("the group $(entry.group) has $(length(listed)) definitions, and not $(entry.definitions)")
        # The list has the order of the text of the group, and nothing of this text is missing.
        rest = show_text(checked, group)
        for definition in listed
            thing = things[definition.slot]
            text = show_text(checked, thing)
            if haskey(owners, thing)
                # The method stands inside the text of its struct, and the list has it as a definition of its own.
                contains(show_text(checked, owners[thing]), replace(text, r"^(?=.)"m => "    ")) || error("$text is not in its struct")
            else
                place = findfirst(text, rest)
                place === nothing && error("$text is not in the rest of the group $(entry.group)")
                isempty(filter(line -> !isempty(line) && !startswith(line, '#'), split(rest[1:prevind(rest, first(place))], '\n'))) || error("the list of $(entry.group) lacks something before $text")
                rest = rest[nextind(rest, last(place)):end]
            end
            push!(texts, definition.slot => text)
            check = get(checked.checks, get_thing_slot(program, thing), nothing)
            haskey(definition, :result) && definition.result != (check.result_type === nothing ? nothing : only(show_names(checked, [check.result_type]))) && error("$definition has another type")
            head = first(split(text, '\n'))
            get(definition, :comment, "") == (startswith(head, '#') ? chopprefix(head, "# ") : "") || error("$definition has another comment")
        end
        isempty(strip(rest)) || error("the list of $(entry.group) lacks $rest")
    end
    isempty(texts) && return 0
    # A part of a random line, which is mostly short, so more definitions have it.
    line = rand(random, split(last(rand(random, texts)), '\n'))
    isempty(line) && return 0
    letters = collect(line)
    start = rand(random, eachindex(letters))
    part = String(letters[start:min(end, start + rand(random, 0:6))])
    chosen = rand(random, Bool) ? String[] : [rand(random, groups).group]
    found = ask_query(list_program, checked, [part], chosen).definitions
    if !isempty(chosen)
        names = Set([chosen; [entry.slot for entry in ask_query(list_program, checked, String[], chosen).definitions]])
        filter!(((name, _),) -> name in names, texts)
    end
    expected = [(name, find_lines(text, part)) for (name, text) in texts if contains(text, part)]
    [(entry.slot, strip.(entry.lines)) for entry in found] == expected || error("$(repr(part)) is in $found, and not in $expected")
    return length(found)
end

"Make the second text from the first one with the lines that changed."
function apply_lines(text, changes)
    lines = split(text, '\n')
    for change in reverse(changes)
        last = change.line + length(change.old) - 1
        lines[change.line:last] == change.old || error("line $(change.line) is not $(change.old) in $text")
        lines = [lines[1:change.line-1]; change.new; lines[last+1:end]]
    end
    return join(lines, '\n')
end

"Compare two programs, and make each definition of the second one from the first one. Return how many definitions have new lines."
function compare_versions(before, after)
    changes = compare_programs(AnswerEntries(typemax(Int)), before, after)
    count = 0
    for thing in union(keys(before.program.contents), keys(after.program.contents))
        old, new = (get(checked.program.contents, thing, nothing) for checked in (before, after))
        # Another thing can have the name of one that went away, so a removed one has its name in the first program.
        slot = only(show_names(new === nothing ? before : after, [get_thing_slot((new === nothing ? before : after).program, thing)]))
        found = filter(change -> change.slot == slot && (change.change == "removed") == (new === nothing), changes)
        length(found) < 2 || error("$slot has more than one change: $found")
        entry = isempty(found) ? nothing : only(found)
        function has_change(kind, text)
            entry !== nothing && entry.change == kind || return false
            return is_group(something(new, old)) || get(entry, :text, "") == text
        end
        if old === nothing || new === nothing
            checked, kind = old === nothing ? (after, "added") : (before, "removed")
            # The line of a function without a comment and without a set says nothing that its methods do not say.
            content = something(old, new)
            is_said = entry === nothing && content.definition === nothing && !is_group(content) && !startswith(content.text, '#') && !haskey(checked.program.keeps, thing)
            is_said || has_change(kind, show_text(checked, thing)) || error("$slot is $kind, and the answer is $entry")
        elseif !has_same_definition(before.program, after.program, thing)
            is_group(new) || entry !== nothing || error("$slot has another definition, and the answer does not say it")
            is_group(new) && continue
            made = apply_lines(show_text(before, thing), get(entry, :lines, []))
            made == show_text(after, thing) || error("the lines of $slot make $made")
            (entry.change == "bound") == !haskey(entry, :lines) || error("$slot has the change $entry")
            count += haskey(entry, :lines)
        elseif entry !== nothing
            entry.change in ("renamed", "moved", "renumbered") || error("$slot has the same content, and the answer is $entry")
        end
    end
    return count
end

"Make random edits of one program. After each one, compare the queries, and compare the program with one from some edits before."
function compare_queries(random, edit_count)
    counts = Dict(name => 0 for name in (:programs, :uses, :lines_found, :compared, :general_uses, :error_uses))
    checked = make_checked_program(Giulia.EMPTY_PROGRAM.program)
    programs = [checked]
    while counts[:programs] < edit_count
        arguments, input = choose_random_edit(random, checked)
        edited = try
            edit_program(Giulia.make_edit(arguments[1], arguments[2:end], input), checked, rand(random, UInt64))
        catch exception
            exception isa Union{EditException,ReadException} || rethrow()
            continue
        end
        checked = make_checked_program(edited.program, checked)
        counts[:programs] += 1
        counts[:uses] += compare_uses(checked)
        rand(random) < 0.1 && (counts[:general_uses] += compare_general_uses(random, checked))
        rand(random) < 0.1 && (counts[:error_uses] += compare_error_uses(random, checked))
        counts[:lines_found] += compare_lists(random, checked)
        counts[:compared] += compare_versions(rand(random, programs), checked)
        push!(programs, checked)
        length(programs) > 10 && popfirst!(programs)
    end
    return counts
end
