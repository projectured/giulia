# The random comparisons of the whole system. Each one does random work with a server, and compares the results with those of another
# way to get them: an empty store, stock Julia, a server that works alone, or a server that deletes nothing.

using Giulia: AbstractTypeDefinition, StructCheck, close_server!, find_obstacles, get_branch_state!, open_server, run_branch_tests!, write_json, write_program

load_helpers("BinderComparison", "JuliaComparison", "LoadComparison", "NamedProgram", "RandomEdit", "RandomProgram", "ServerUse", "StoreUse")

"Print two results when they differ. Return whether they are equal."
function compare_results(place, result, expected)
    result == expected && return true
    println("A difference $place:\n$result\nexpected:\n$expected\n")
    return false
end

# The proof that a kept answer is correct. After each random edit, three systems give the outcome of each test: the
# server, which keeps code and results; a server with an empty store; and stock Julia.

"A call in Julia calls too deep or too often."
struct NoEndException <: Exception end
Giulia.is_run_limit(::NoEndException) = true

const MAXIMUM_CALL_COUNT, MAXIMUM_STACK_SIZE = 1_000_000, 4_000_000

"The address of the place on the stack that a call of this function has."
@noinline get_stack_address() = Int(ccall("llvm.frameaddress.p0", llvmcall, Ptr{Cvoid}, (Int32,), 0))

"""
The outcome of some tests in stock Julia, each with the slots of the functions that ran. A test that calls too deep or
too often has the outcome "no end". A test has the outcome "stopped" when no method or constructor fits a call, or two without a winner, when a value does not have the
field that a use finds by its name, when this field has no value, when a write finds a field of a struct that can not change, when a value does not fit into the type of a
field, when a condition gets a value that is no `Bool`, when a value does not have the type behind it, as in `f(x)::Int`, or when an index is outside of a text or an array.
A program for Julia has no definition with an error, so a test with a call of such a function has the outcome "missing function". The language blocks this test.
"""
function run_tests_in_julia(program, tests; get_shown_name = identity)
    used_slots, call_count, stack_address = Set{String}(), Ref(0), get_stack_address()
    function start_call(slot)
        push!(used_slots, slot)
        call_count[] += 1
        (call_count[] > MAXIMUM_CALL_COUNT || stack_address - get_stack_address() > MAXIMUM_STACK_SIZE) && throw(NoEndException())
        return nothing
    end
    julia_module = load_in_julia(program; is_interpreted = true, start_call, get_shown_name)
    return Dict(test => begin
                    empty!(used_slots)
                    call_count[] = 0
                    run_test() = getglobal(julia_module, Symbol(program.definitions[test].name))()
                    outcome = try
                        Base.invokelatest(run_test) ? "passed" : "failed"
                    catch exception
                        # These stop the run, as in the language.
                        is_stop = exception isa Union{MethodError,FieldError,InexactError,BoundsError,UndefRefError} ||
                                  exception isa ErrorException && startswith(exception.msg, "setfield!: immutable struct") ||
                                  exception isa TypeError && exception.func in (:setfield!, :if, :typeassert)
                        is_missing = exception isa UndefVarError && exception.scope === julia_module
                        is_stop ? "stopped" : is_missing ? "missing function" : exception isa NoEndException ? "no end" : rethrow()
                    end
                    (outcome, copy(used_slots))
                end for test in tests)
end

"A program without the definitions that have an error or need one that has an error."
remove_errors(program, checks) = Giulia.Program(filter(((slot, _),) -> is_valid(checks[slot]), program.definitions))

"""
A slot in one form for each store and for the program in Julia. The members of a union have the order of the long numbers of a store, and a program with names has the
slots of the compiler, such as `::(S1, Int)` for `(::S1)(Int)`.
"""
show_slot(slot) = sort_selection_names(Compiler.show_function_types(slot))

"""
The program of a checked one that stock Julia runs: the definitions with the number in each name that have no error in the checked program, and each type.
"""
function make_julia_program(checked::CheckedProgram)
    slots = collect(String, keys(checked.checks))
    valid = Set(show_slot(slot) for (slot, stored) in zip(make_exact_slots(checked, slots), slots) if is_valid(checked.checks[stored]))
    return Giulia.Program(filter(((slot, definition),) -> is_type_definition(definition) || show_slot(slot) in valid, make_exact_program(checked).definitions))
end

"""
The program that stock Julia runs: the valid functions and constants, and each type. A valid function can name a type with an error, because no value of it exists.
"""
make_julia_program(program, checks) =
    Giulia.Program(filter(((slot, definition),) -> is_valid(checks[slot]) || is_type_definition(definition), program.definitions))

get_random_key(random, dict) = rand(random, sort!(collect(keys(dict))))

"A run of a function can reach the same function again."
can_call_itself(checks, slot) = any(caller -> slot in checks[caller].called_slots, find_reached_slots(checks, [slot]))

"""
The definitions of a program that a random text can use: those without an error in which no name needs the number of a thing, and which need no other struct, also
not in the body of a function.
"""
function find_usable_definitions(program, checks)
    usable = filter(((_, definition),) -> !contains(definition.text, r"[₀-₉]"), remove_errors(program, checks).definitions)
    is_usable(type) = all(name -> haskey(usable, name) || name in ("Int", "Bool", "Vector", "Any", "Union", "Nothing"), find_type_names(type))
    find_needed_types(slot, definition) = definition isa FunctionDefinition ? [find_types(definition); checks[slot].result_type] : find_types(definition)
    # The slot of a function has parentheses, so a word that is a slot names a type or a constant.
    used_names = Dict(slot => [String(word.match) for word in eachmatch(r"\w+", definition.text) if haskey(program.definitions, word.match)] for (slot, definition) in usable)
    # A struct that goes away can be the type of a field in another one.
    while true
        count = length(usable)
        filter!(((slot, definition),) -> all(is_usable, find_needed_types(slot, definition)) && all(name -> haskey(usable, name), used_names[slot]), usable)
        length(usable) == count && return usable
    end
end

# The chance that a function of a random program is an own method of an operator or of a function of the language.
const OPERATION_CHANCE = 0.25
# The chance that a struct of a random program has an own `show`. The program also has functions that read the text of a value.
const PRINT_CHANCE = 0.4

"""
A generator for a new text of a program. It knows the types of some definitions, and it calls only the given functions, also those with a name
`as_<type>`. `planned` has the own methods of comparisons that the new text can not call.
"""
function make_program_generator(random, definitions, functions; has_operations = false, planned = [])
    structs = [definition for (_, definition) in sort!(collect(definitions); by = first) if definition isa StructDefinition]
    return ProgramGenerator(random, [definition.name => [field.name => field.type for field in definition.fields] for definition in structs], functions, 0;
                            supertypes = Dict(definition.name => definition.supertype for definition in structs if definition.supertype != "Any"),
                            helpers = Set(only(callee.argument_types) for callee in functions
                                          if length(callee.argument_types) == 1 && callee.name == name_helper(only(callee.argument_types))),
                            has_operations, planned, has_open_fields = true)
end

# `put_first` writes a field that it finds by its name. The value is never a number, because Julia converts a number to the type of the field.
const OPEN_WRITE_PROGRAM = """
    struct W1
        x1::Int
    end
    mutable struct W2
        x1::Any
        x2::Int
    end
    mutable struct W3
        x2::Int
        x1::W1
    end
    function put_first(holder, value::Union{Nothing,W1})
        holder.x1 = value
        return 0
    end
    function test_put_1()
        holder = W2(1, 2)
        put_first(holder, W1(5))
        return holder.x1 === W1(5)
    end
    function test_put_2()
        holder = W3(1, W1(2))
        put_first(holder, W1(6))
        return holder.x1.x1 == 6
    end
    function test_put_3()
        holder = W2(1, 2)
        put_first(holder, nothing)
        return holder.x1 === nothing
    end
    function test_put_4()
        holder = W3(1, W1(2))
        put_first(holder, nothing)
        return true
    end
    function test_put_5()
        return put_first(W1(3), W1(4)) == 0
    end
    """

# A name that is a value finds a field, and `fieldnames` gives the names of now. The other functions here have a symbol, which stands for a field beside its struct.
const FIELD_NAME_PROGRAM = """
    function take_named(value, name::Symbol)
        return getfield(value, name)
    end
    function find_name(type::DataType, name::Symbol)
        place = 1
        for other in fieldnames(type)
            if other === name
                return place
            end
            place = place + 1
        end
        return 0
    end
    function change_second!(holder::W2, value::Int)
        setfield!(holder, :x2, value)
        return getfield(holder, :x2) + 1
    end
    function test_name_1()
        return take_named(W2(1, 2), :x2) === 2
    end
    function test_name_2()
        return find_name(typeof(W3(1, W1(2))), :x1) == 2
    end
    function test_name_3()
        return change_second!(W2(1, 2), 5) == 6 && hasfield(W2, :x2) && fieldtype(W2, :x2) === Int
    end
    function test_name_4()
        holder = W3(1, W1(2))
        setfield!(holder, Symbol("x1"), W1(4))
        return take_named(holder, :x1) === W1(4)
    end
    function test_name_5()
        return isdefined(W1(3), Symbol("x1")) && !hasfield(typeof(W1(3)), Symbol("x2")) && fieldcount(typeof(W3(1, W1(2)))) == 2
    end
    function test_name_6()
        return setfield!(W2(1, 2), Symbol("x2"), W1(3)) === W1(3)
    end
    """

# A `new` that leaves fields without a value. A read of such a field throws, and `isdefined` asks the object. A symbol keeps the number of its field, and it is an error when an
# edit takes the field away. A store that reads only the text does not know the number, so each function with such a symbol also reads the field itself.
const EMPTY_FIELD_PROGRAM = """
    mutable struct W4
        x1::Int
        x2::Any
        x3::W2
        function W4(x1::Int)
            return new(x1)
        end
        function W4(x1::Int, x2::Any)
            return new(x1, x2)
        end
        function W4(x1::Int, x2::Any, x3::W2)
            return new(x1, x2, x3)
        end
    end
    function read_second(holder)
        return holder.x2
    end
    function fill_second!(holder::W4, value::Int)
        if !isdefined(holder, :x2)
            holder.x2 = value
        end
        return holder.x2 === value
    end
    function test_empty_1()
        holder = W4(1)
        if isdefined(holder, :x2)
            return holder.x2 === 5
        end
        return true
    end
    function test_empty_2()
        holder = W4(1)
        is_filled = fill_second!(holder, 5)
        if isdefined(holder, :x3)
            return is_filled && holder.x3.x2 == 7
        end
        return is_filled
    end
    function test_empty_3()
        return read_second(W4(1)) === 5
    end
    function test_empty_4()
        return W4(1, 4).x3.x2 == 2
    end
    function test_empty_5()
        return isdefined(W4(1, 2, W2(3, 4)), Symbol("x3")) && !isdefined(W4(1, 2), Symbol("x3"))
    end
    function test_empty_6()
        return take_named(W4(1, 4), :x2) === 4 && take_named(W4(1, 4), :x3) === 5
    end
    """

# Other texts for the methods of `W4`. With them, the smallest number of values that a `new` gives gets larger and smaller, so a read of a field gets its check or loses it.
const EMPTY_FIELD_EDITS = [
    "function W4(x1::Int)\n    return new(x1)\nend\n", "function W4(x1::Int)\n    return new(x1, 5)\nend\n", "function W4(x1::Int)\n    return new(x1, 5, W2(6, 7))\nend\n",
    "function W4(x1::Int)\n    holder = new()\n    holder.x1 = x1\n    return holder\nend\n",
    "function W4(x1::Int, x2::Any)\n    return new(x1, x2)\nend\n", "function W4(x1::Int, x2::Any)\n    return new(x1, x2, W2(x2, 2))\nend\n",
    "function W4(x1::Int, x2::Any)\n    holder = new(x1)\n    holder.x3 = W2(x2, 3)\n    return holder\nend\n"]

# A test that calls too deep. Few tests reach a random function that calls itself. The branch goes back after such an edit.
const CIRCLE_PROGRAM = """
    function count_up(number::Int)::Int
        return count_up(number + 1)
    end
    function test_circle()
        return count_up(1) == 0
    end
    """

"A text that changes one function: a new body, sometimes with another result type or other arguments, or a new test."
function make_function_edit(random, program, checks)
    valid = Giulia.Program(find_usable_definitions(program, checks))
    result_types = Dict(slot => checks[slot].result_type for (slot, definition) in valid.definitions if definition isa FunctionDefinition && !is_test(definition))
    isempty(result_types) && return nothing
    slot = get_random_key(random, result_types)
    choice = rand(random)
    if choice < 0.3
        # A random call must have an end, so it reaches no function that can call itself.
        haskey(find_obstacles(checks), slot) && return nothing
        any(reached -> can_call_itself(checks, reached) || !haskey(valid.definitions, reached), find_reached_slots(checks, [slot])) && return nothing
        return make_test(random, valid, load_in_julia(valid; is_interpreted = true), "test_$(rand(random, 1:99))", slot, result_types[slot])
    end
    choice < 0.36 && return make_narrower_method(random, valid)
    choice > 0.85 && return CIRCLE_PROGRAM
    # Most functions call only those that do not call them, so most tests end.
    can_make_circle = rand(random) < 0.1
    callees = sort!([callee for callee in keys(result_types) if can_make_circle || !(slot in find_reached_slots(checks, [callee]))])
    # The generator takes one of the callees, so a function that can call itself mostly does.
    can_make_circle && append!(callees, fill(slot, length(callees)))
    get_types(slot) = [argument.type for argument in program.definitions[slot].arguments]
    functions = [RandomFunction(program.definitions[callee].name, get_types(callee), result_types[callee]) for callee in callees]
    # A comparison that is no callee can call this function, so its operator is not in the new text.
    planned = [(definition.name, get_types(other)) for (other, definition) in program.definitions if definition isa FunctionDefinition && is_comparison_name(definition.name) && !(other in callees)]
    generator = make_program_generator(random, valid.definitions, functions; has_operations = true, planned)
    if rand(random) < OPERATION_CHANCE && !isempty(generator.structs)
        # A new own operation, which the functions with a fallback of the language call then, or a new text of one.
        (; name, argument_types, result_type) = make_operation(generator)
        return make_function(generator, name, argument_types, result_type)
    end
    name = program.definitions[slot].name
    argument_types = choice < 0.4 && !takes_own_methods(name) ? [choose_type(generator) for _ in 1:rand(random, 0:4)] : get_types(slot)
    result_type = choice < 0.5 && !is_comparison_name(name) ? choose_type(generator) : result_types[slot]
    return make_function(generator, name, argument_types, result_type; can_call_itself = can_make_circle)
end

"A text that gives a struct another abstract type above it, or other fields. With other fields, it mostly also changes the functions that use the struct."
function make_struct_edit(random, program)
    structs = filter(((_, definition),) -> definition isa StructDefinition, program.definitions)
    isempty(structs) && return nothing
    definition = structs[get_random_key(random, structs)]
    (; name, fields) = definition
    contains(definition.text, r"[₀-₉]") && return nothing
    supertypes = ["Any"; sort!([other.name for other in values(program.definitions) if other isa AbstractTypeDefinition])]
    if length(supertypes) > 1 && rand(random) < 0.2
        return write_struct(name, [field.name => field.type for field in fields]; supertype = rand(random, filter(!=(definition.supertype), supertypes)))
    elseif rand(random) < 0.2 || isempty(fields)
        types = ["Int"; "Bool"; sort!(collect(keys(structs)))]
        return write_struct(name, ["x$position" => rand(random, types) for position in 1:rand(random, 0:4)]; definition.supertype)
    elseif rand(random) < 0.3
        # Two fields of one type change their places. No code changes, and a use that finds a field by its name reads another part of the value.
        pairs = [(place, other) for place in eachindex(fields) for other in 1:(place - 1) if fields[place].type == fields[other].type]
        isempty(pairs) && return nothing
        (place, other), names = rand(random, pairs), [field.name for field in fields]
        names[place], names[other] = names[other], names[place]
        return write_struct(name, [field_name => field.type for (field_name, field) in zip(names, fields)]; definition.supertype)
    elseif rand(random) < 0.4
        field = rand(random, fields).name
        return replace(write_julia_program(program), Regex("\\b$field\\b") => "$(field)z")
    end
    # A new first field, which each call of the constructor gets. The order of the old fields can change too.
    field = "n$(rand(random, 1:9999))"
    text = write_struct(name, [field => "Int"; [field.name => field.type for field in fields]]; definition.supertype)
    others = [definition.text for (slot, definition) in sort!(collect(program.definitions); by = first) if slot != name]
    return join([text; replace.(others, Regex("\\b$name\\((?!\\))") => "$name($(rand(random, 0:9)), ")], "\n")
end

"The arguments of a command that gives a thing another name, or another group."
function choose_name_edit(random, branch, checked)
    (; contents, names) = checked.program
    if rand(random) < 0.4
        slots = [Giulia.get_thing_slot(checked.program, thing) for (thing, content) in contents if !Giulia.is_group(content)]
        isempty(slots) && return nothing
        return ["move", branch, rand(random, sort!(make_exact_slots(checked, slots))), rand(random, ["main.gl", "other.gl"])]
    end
    things = filter(thing -> !(haskey(contents, thing) && Giulia.is_group(contents[thing])), collect(keys(names)))
    isempty(things) && return nothing
    # A field has a name and no content. Its new name is often that of a field in another struct, so a use that finds a field by its name finds another one.
    fields = filter(thing -> !haskey(contents, thing), things)
    is_field = !isempty(fields) && rand(random) < 0.5
    thing = rand(random, sort!(is_field ? fields : things))
    # A test stays one. Sometimes two things get one name, and then the names in the texts have numbers.
    name = is_field && rand(random) < 0.7 ? "x$(rand(random, 1:4))" : rand(random) < 0.1 ? names[rand(random, sort!(things))] : "r$(rand(random, 1:999))"
    startswith(names[thing], "test_") && !startswith(name, "test_") && (name = "test_$name")
    return ["rename", branch, only(make_exact_slots(checked, [Giulia.get_thing_slot(checked.program, thing)])), name]
end

"""
Stop when a use means another thing than before an edit. `sources` are the programs that the new one was made from. Only a name without a thing can get one. The
things in `given` came with a text of the agent, which says what its names mean.
"""
function check_kept_uses(sources, after, given)
    is_same_use(old_name, name) = old_name == name ||
        !contains(old_name, '~') && contains(name, '~') && after.program.names[match(r"~\w+", name).match] == lstrip(old_name, '.')
    for (thing, content) in after.program.contents
        # A group and the name of a function use nothing.
        (thing in given || content.definition === nothing) && continue
        old_texts = [get_definition_text(program, thing) for program in sources if haskey(program.contents, thing)]
        text = get_definition_text(after.program, thing)
        names = find_content_names(text)
        any(old_texts) do old_text
            old_names = find_content_names(old_text)
            return length(old_names) == length(names) && all(splat(is_same_use), zip(old_names, names))
        end || error("a use in $text means another thing than in $(join(old_texts, " and "))")
    end
    for program in sources, (thing, number) in program.short_numbers
        # Two branches can make the same group, each with a number of its own.
        haskey(program.contents, thing) && Giulia.is_group(program.contents[thing]) && continue
        get(after.program.short_numbers, thing, number) == number || error("the thing $thing has another small number")
    end
end

"""
Make random edits, merges and deletions in three branches of a server. Some edits are from an older program of the branch. After each one, four things must hold:

1. Each use means the same thing as before, when the edit did not ask for another one.
2. The files for git give the same program again in an empty store.
3. A server with an empty store gives the same outcome of each test, and the same functions run for it.
4. Stock Julia gives them too, for the program with the number in each name.

Sometimes the server starts again, and it deletes what it does not need. With `known_store`, the second system keeps its code, which is much faster. Return what
happened.
"""
function compare_three_systems(random, edit_count; known_store = nothing)
    counts = Dict(name => 0 for name in (:different, :edits, :outcomes, :passed, :failed, :stopped, :no_end, :crashed, :blocked, :kept, :ran, :compiled, :changed, :merges, :late, :restarts, :renames, :moves))
    folder = mktempdir()
    cp(get_runtime_path(), joinpath(folder, "giulia"))
    draw_seed = make_seed_source(1)
    server = open_server(folder; time_limit = 0.2, draw_seed)
    ask(arguments...; input = "") = ask_server(server, arguments...; input)
    get_checked(branch) = get_branch_state!(server, branch).checked
    get_definitions(branch) = make_named_program(get_checked(branch)).definitions
    branches = ["main", "agent-a", "agent-b"]
    ask("set", "main"; input = make_tested_program(random; operation_chance = OPERATION_CHANCE, print_chance = PRINT_CHANCE) * "\n" * OPEN_WRITE_PROGRAM * FIELD_NAME_PROGRAM * EMPTY_FIELD_PROGRAM)
    foreach(branch -> ask("branch", branch, "main"), branches[2:end])
    old_texts, old_outcomes = String[], Dict(branch => Dict() for branch in branches)
    while counts[:edits] < edit_count
        branch, choice = rand(random, branches), rand(random)
        before = get_checked(branch)
        program = make_named_program(before)
        checks = check_program(program)
        sources, has_text = [before.program], false
        if choice < 0.12
            source = rand(random, branches)
            push!(sources, get_checked(source).program)
            answer = ask("merge", source, branch, "--all")
            if !answer.is_good
                definitions = get_definitions(source)
                slots = [match[1] for match in eachmatch(r"\{\"slot\": \"([^\"]*)\"", answer.text)]
                removed = filter(slot -> !haskey(definitions, slot), slots)
                answer = ask("merge", source, branch, removed..., "-", "--all"; input = join((definitions[slot].text for slot in setdiff(slots, removed)), "\n"))
                has_text = true
            end
            counts[:merges] += 1
        elseif choice < 0.17
            slot = get_random_key(random, program.definitions)
            # A function goes with its methods, or only one method goes.
            answer = ask("delete", branch, choice < 0.145 ? slot : program.definitions[slot].name)
        elseif choice < 0.27
            arguments = choose_name_edit(random, branch, before)
            arguments === nothing && continue
            answer = ask(arguments...)
            answer.is_good && (counts[arguments[1] == "move" ? :moves : :renames] += 1)
        else
            # Sometimes the agent read an older program of the branch.
            number = get_program_number(server.store, branch)
            from = rand(random) < 0.25 ? rand(random, last(sort!(collect(keys(find_ancestors(server.store, number)))), 5)) : number
            read_program = from == number ? program : make_named_program(make_checked_program(get_program(server.store, from)))
            isempty(read_program.definitions) && continue
            read_checks = from == number ? checks : check_program(read_program)
            input = choice < 0.47 ? make_edit(random, read_program.definitions[get_random_key(random, read_program.definitions)]) :
                    choice < 0.51 ? "# a comment\n" * read_program.definitions[get_random_key(random, read_program.definitions)].text :
                    choice < 0.54 && haskey(read_program.definitions, "W4") ? rand(random, EMPTY_FIELD_EDITS) :
                    choice < 0.60 && !isempty(old_texts) ? rand(random, old_texts) :
                    choice < 0.69 ? make_struct_edit(random, read_program) : make_function_edit(random, read_program, read_checks)
            input === nothing && continue
            answer, has_text = ask("set", branch, "--from", "$from", "--all"; input), true
            counts[:late] += from != number && get_checked(branch) !== before
        end
        after = get_checked(branch)
        after === before && continue                                                          # nothing changed
        new_program = make_named_program(after)
        # The answer names what came with a text, and `--all` gives the whole list.
        given_slots = [match[1] for match in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"change\": \"(added|changed)\"", answer.text)]
        check_kept_uses(sources, after, has_text ? union(String[], (Giulia.find_things(after, String(slot)) for slot in given_slots)...) : String[])
        check_load(random, after, make_checked_program(Giulia.EMPTY_PROGRAM.program))
        for (slot, text) in sort!(collect(get_texts(program)); by = first)
            get(get_texts(new_program), slot, nothing) == text || push!(old_texts, text)
        end

        counts[:edits] += 1
        if rand(random) < 0.02
            close_server!(server)
            server = open_server(folder; time_limit = 0.2, draw_seed)
            counts[:restarts] += 1
        end
        # Most edits run the tests too, so their answer says a part of the work.
        find_work(name) = (found = match(Regex("\"$(name)_count\": (\\d+)"), answer.text); found === nothing ? 0 : parse(Int, found[1]))
        report = run_branch_tests!(server, branch)
        ran_count, compiled_count = length(report.ran) + find_work("ran"), length(report.compiled) + find_work("compiled")
        (; outcomes, obstacles) = name_report(report)
        new_report = compute_new_report(after, new_program, known_store)
        sort_slots(outcomes) = Dict(test => (outcome, Set(show_slot.(used_slots))) for (test, (outcome, used_slots)) in outcomes)
        is_equal = sort_slots(outcomes) == sort_slots(new_report.outcomes) && have_same_obstacles(after, obstacles, new_report.obstacles)
        new_checks, exact_program = check_program(new_program), make_julia_program(after)
        slots = collect(String, keys(after.checks))
        exact_slots = Dict(zip(show_names(after, slots), make_exact_slots(after, slots)))
        # The program for Julia has the exact names, and a text can hold the name of a struct.
        shown_names = Dict(exact => shown for (shown, exact) in exact_slots)
        julia_outcomes = run_tests_in_julia(exact_program, [exact_slots[test] for test in keys(outcomes)]; get_shown_name = name -> get(shown_names, name, name))
        definitions = Set(show_slot.(keys(exact_program.definitions)))
        differences = filter(collect(outcomes)) do (test, (outcome, used_slots))
            julia_outcome = julia_outcomes[exact_slots[test]]
            # Where a test that never ends stops is not the same in each system. Julia runs only the functions of the program, and no slot that the
            # compiler makes, such as `select f(T)` or `language !=(S1, S1)`.
            ran = intersect!(Set(show_slot(exact_slots[slot]) for slot in used_slots), definitions)
            julia_ran = Set(show_slot.(last(julia_outcome)))
            return !(outcome == "no end" == first(julia_outcome) || (outcome, ran) == (first(julia_outcome), julia_ran))
        end
        is_equal &= isempty(differences)
        with_julia = [(test, first(outcome), julia_outcomes[exact_slots[test]]) for (test, outcome) in first(differences, 3)]
        is_equal || @error "the three systems do not agree" with_julia counts[:edits] branch report new_report julia_outcomes program = write_program(after)
        counts[:different] += !is_equal

        counts[:outcomes] += length(outcomes)
        foreach(((outcome, _),) -> counts[outcome == "no end" ? :no_end : Symbol(outcome)] += 1, values(outcomes))
        counts[:blocked] += length(report.obstacles)
        counts[:ran] += ran_count
        counts[:kept] += max(0, length(outcomes) - ran_count)
        counts[:compiled] += compiled_count
        counts[:changed] += count(((test, outcome),) -> haskey(old_outcomes[branch], test) && first(old_outcomes[branch][test]) != first(outcome), outcomes)
        old_outcomes[branch] = outcomes
        rand(random) < 0.05 && ask("collect")
        # An edit with new errors or with a test that never ends is mostly taken back, so that most tests run.
        is_worse = length(find_obstacles(new_checks)) > length(find_obstacles(checks)) || any(outcome -> first(outcome) == "no end", values(outcomes))
        if is_worse && rand(random) < 0.85
            foreach(slot -> ask("delete", branch, slot), setdiff(keys(new_program.definitions), keys(program.definitions)))
            ask("set", branch; input = write_julia_program(program))
        end
    end
    close_server!(server)
    rm(folder; recursive = true)
    return counts
end

"""
Two reports name the same tests that can not run. A call that selects its method when the program runs asks its methods in the order of the long numbers
of a store, so when a test can reach two definitions with errors, each report can name another one of them. Each named definition has an error of its own.
The start number 1010 of the comparison `proof` shows it: the answer for a blocked test names `length(S1)` in one store and `f1(Int, S1, S1)` in the other one.
The plan `the-compiler-names-all-and-never-picks-one.md` makes the answer name each of them.
"""
function have_same_obstacles(checked, obstacles, new_obstacles)
    keys(obstacles) == keys(new_obstacles) || return false
    slots_with_errors = Set(show_slot(name) for (slot, name) in make_shown_slots(checked, keys(checked.checks)) if !isempty(checked.checks[slot].errors))
    return all(test -> show_slot(obstacles[test]) == show_slot(new_obstacles[test]) || issubset(show_slot.([obstacles[test], new_obstacles[test]]), slots_with_errors), keys(obstacles))
end

"""
The outcomes of the tests of a program, from a store that knows nothing about it, or from one that can have code from before. The program comes
from a text, so it has names and no numbers of things. But the text of a struct with two fields of one name has their numbers, which say nothing to another store.
Then the program comes with the numbers of its things.
"""
function compute_new_report(after, program, known_store)
    known_store === nothing && return with_store(store -> compute_new_report(after, program, store))
    has_more_fields = any(definition -> definition isa StructDefinition && any(field -> contains(field.name, r"[₀-₉]"), definition.fields), values(program.definitions))
    has_more_fields && (program = after.program)
    checked = make_checked_program(program)
    obstacles = filter(((slot, _),) -> haskey(program.definitions, slot) && is_test(program, slot), find_obstacles(checked))
    tests = filter(slot -> is_test(program, slot) && !haskey(obstacles, slot), collect(keys(program.definitions)))
    results = compile_and_run_tests(get_runtime_path(), known_store, checked, tests; time_limit = 0.2)
    has_more_fields && return name_report((; checked, results, obstacles, compiled = String[], ran = String[]))
    return (; outcomes = Dict(result.test => (describe_outcome(result), result.used_slots) for result in results), obstacles)
end

# The states of a program that runs while agents edit it.

"""
Run random programs in which each state has the results of some functions, and make random edits. Julia runs the same
programs, one step for each step of the process. After each edit, another agent makes new code in its own branch, and
deletes the old code of the store. An edit can give `advance` a call without an end. Then the process must say that its stack is full, and Julia must
throw a `StackOverflowError`. An edit of `read_text` can also let a step read the byte 0 of a text. Then the process must say that the step stopped, and Julia must throw a
`BoundsError`. The process waits for a change of its code after such a fault, so the edits of this program end. Return how many steps were equal,
how many differed, how many ended with a full stack or stopped, and how many edits the programs took and refused.
"""
function compare_runs(random, program_count, edit_count)
    counts = Dict(name => 0 for name in (:equal, :different, :stack_full, :stopped, :taken, :refused))
    find_fault(line) = (found = match(r"\"fault\": \"(\w+)\"", line); found === nothing ? "" : String(found[1]))
    for _ in 1:program_count
        with_open_server(; draw_seed = make_seed_source(1)) do server, send
            text = make_random_steps(random)
            first(send("set", "main"; input = text)) == 0 || error("the program is not correct:\n$text")
            send("branch", "other", "main")
            send("set", "other"; input = "function test_steps()\n return advance(make_state()).count == 1\nend")
            with_run(server, "main"; seconds = 300) do process
                "The next line of the program. Each line has a limit of its own, because a slow machine can need more than 30 s for all edits together."
                function read_line()
                    time = @elapsed line = with_time_limit(() -> readline(process), process)
                    isempty(line) || return line
                    wait(process)
                    error(time >= 30 ? "the program gave no line in 30 s" : "the program ended, with the exit code $(process.exitcode) and the signal $(process.termsignal)")
                end
                state = nothing
                steps = load_steps(get_checked_program(server.store, "main"))
                first_type = steps.type                                    # the process prints the names of its first fields
                show(state) = "\"state\": $(write_state(convert_state(first_type, state)))}"
                "The next state in Julia, or the name of the fault that ends the step: a call too deep for the stack, or an index outside of a text."
                function find_next_state()
                    try
                        return steps.advance(state)
                    catch exception
                        exception isa Union{StackOverflowError,BoundsError} || rethrow()
                        return exception isa BoundsError ? "stopped" : "stack_full"
                    end
                end
                versions = [get_program(server.store, "main")]
                for edit_index in 0:edit_count
                    place = "after $edit_index edits"
                    compare_state(line, state) = counts[contains(line, show(state)) || compare_results(place, line, show(state)) ? :equal : :different] += 1
                    if edit_index > 0
                        definitions = get_named_program(server.store, "main").definitions
                        number, choice = get_program_number(server.store, "main"), rand(random)
                        if choice < 0.3
                            restore_program!(server, "main", rand(random, versions))
                        elseif choice < 0.4
                            change_struct!(random, send, definitions)
                        else
                            slot = rand(random, sort!([slot for (slot, definition) in definitions if definition isa FunctionDefinition]))
                            send("set", "main"; input = make_edit(random, definitions[slot]))
                        end
                        number == get_program_number(server.store, "main") && continue
                        push!(versions, get_program(server.store, "main"))
                        send("set", "other"; input = last(send("show", "main"))), send("test", "other"), send("collect")
                    end
                    while is_state((line = read_line();))
                        state = steps.advance(state)
                        compare_state(line, state)
                    end
                    # A step of the same code can end with a fault for the state that it got.
                    fault = find_fault(line)
                    isempty(fault) || find_next_state() == fault && (counts[Symbol(fault)] += 1; break)
                    new_steps = load_steps(get_checked_program(server.store, "main"))
                    can_take = new_steps !== nothing && new_steps.form == steps.form
                    compare_results("$place: does the program take the edit? $line", contains(line, "\"changed\""), can_take) || (counts[:different] += 1)
                    counts[can_take ? :taken : :refused] += 1
                    can_take && (steps = new_steps)
                    state = edit_index == 0 ? steps.make_state() : convert_state(steps.type, state)
                    edit_index == 0 && compare_state(read_line(), state)
                    # One step or more after each edit, so that an edit does not hide the one before it.
                    next_state, line = find_next_state(), read_line()
                    if next_state isa String
                        counts[compare_results("$place: the fault of the step in $line", find_fault(line), next_state) ? Symbol(next_state) : :different] += 1
                        break
                    end
                    state = next_state
                    compare_state(line, state)
                end
            end
        end
    end
    return counts
end

"A random program with a state. `advance` puts the results of random functions into the next state."
function make_random_steps(random)
    text = make_random_program(random; function_count = 12, operation_chance = OPERATION_CHANCE, print_chance = PRINT_CHANCE)
    program = make_program(text)
    # A state holds values of exact types only, so `advance` calls the functions whose types are exact.
    is_state_type(type) = type in ("Int", "Bool") ||
                          get(program.definitions, type, nothing) isa StructDefinition && all(field -> is_state_type(field.type), program.definitions[type].fields)
    result_types = sort!([(slot, type) for (slot, type) in find_result_types(program) if haskey(program.definitions, slot) &&
                          is_state_type(type) && all(argument -> is_state_type(argument.type), program.definitions[slot].arguments)]; by = first)
    chosen = isempty(result_types) ? Tuple{String,String}[] : [rand(random, result_types) for _ in 1:4]
    fields = ["count" => "Int"; ["y$index" => type for (index, (_, type)) in enumerate(chosen)]]
    make_value(type) = type == "Int" ? string(rand(random, 0:9)) : type == "Bool" ? string(rand(random, Bool)) :
                       "$type($(join((make_value(field.type) for field in program.definitions[type].fields), ", ")))"
    function make_argument(type)
        places = ["state.$name" for (name, other) in fields if other == type]
        return isempty(places) ? make_value(type) : rand(random, places)
    end
    calls = [write_call(program.definitions[slot].name, [make_argument(argument.type) for argument in program.definitions[slot].arguments]) for (slot, _) in chosen]
    return """
        $text
        struct State
        $(join(("    $name::$type" for (name, type) in fields), "\n"))
        end
        function make_state()
            return State($(join((make_value(type) for (_, type) in fields), ", ")))
        end
        function advance(state::State)
            return State($(join(["state.count + 1"; calls], ", ")))
        end
        """
end

"Rename a field of a struct, or write the struct with another field in the place of it. Then the uses of the field change too, or they stay."
function change_struct!(random, send, definitions)
    slot = rand(random, sort!([slot for (slot, definition) in definitions if definition isa StructDefinition && !isempty(definition.fields)]))
    name, choice = rand(random, definitions[slot].fields).name, rand(random)
    choice < 0.6 && return send("rename", "main", "$slot.$name", "z$name")
    change(text) = replace(text, Regex("\\b$name\\b") => "z$name")
    return send("set", "main"; input = choice < 0.8 ? change(definitions[slot].text) : join((change(definition.text) for (_, definition) in definitions), "\n"))
end

"Give a branch an older program. It has the things with the numbers that they had."
function restore_program!(server, branch, program)
    known = get_branch_state!(server, branch)
    changes = Giulia.find_changes(known.checked.program, program)
    return Giulia.put_branch_state!(server, branch, known, [known.number], Giulia.EditedProgram(program, changes, Set()), typemax(Int))
end

"The fields in a type of a program, each with its number and its type."
function get_form(program, type)
    definition = get(program.definitions, type, nothing)
    return definition === nothing ? type : [(field.name, get_form(program, field.type)) for field in definition.fields]
end

"The functions of a program in Julia, or `nothing` when `advance` can not run. Julia interprets them, because each edit makes a new module."
function load_steps(numbered)
    state_thing = only(thing for (thing, name) in numbered.program.names if name == "State" && haskey(numbered.program.contents, thing))
    program = make_named_program(numbered)
    checked = make_checked_program(program)
    haskey(Giulia.find_obstacles(checked.checks), "advance(State)") && return nothing
    definitions = filter(((slot, _),) -> is_valid(checked.checks[slot]), program.definitions)
    julia_module = load_in_julia(Giulia.Program(definitions); is_interpreted = true)
    call(name) = (arguments...) -> Base.invokelatest(getglobal, julia_module, name) |> f -> Base.invokelatest(f, arguments...)
    return (; form = get_form(numbered.program, state_thing), type = Base.invokelatest(getglobal, julia_module, :State), make_state = call(:make_state), advance = call(:advance))
end

"The state as a value of the struct `type`, which can be in another module of Julia."
convert_state(type, value) = value isa Union{Int,Bool} ? value :
    Base.invokelatest(type, (convert_state(field_type, getfield(value, index)) for (index, field_type) in enumerate(fieldtypes(type)))...)

get_fields(value) = value isa Union{Int,Bool} ? value : NamedTuple{fieldnames(typeof(value))}(ntuple(index -> get_fields(getfield(value, index)), fieldcount(typeof(value))))
write_state(value) = sprint(write_json, get_fields(value))

# A server that deletes what nobody needs.

"The text of an answer without what depends on the code and the results that the store has."
remove_work(text) = replace(text, r", \"compiled(_count)?\": .*" => "")

"""
Send the same random commands to two servers, where only the first one deletes what nobody needs. Each answer must be
the same, so both servers draw the same numbers for new things. Return the number of answers that differ, how many
programs the first server deleted, and how many commands a branch took back because a test ran out of its time.
"""
function compare_with_twin(random, command_count)
    counts = (; different = Ref(0), deleted = Ref(0), conflicts = Ref(0), kept_work = Ref(0), taken_back = Ref(0))
    seed = Ref(UInt64(0))
    draw_seed() = seed[]
    with_server(server -> with_server(; draw_seed) do twin
        # The server keeps the checked program of each branch. A read of the store alone would check the whole program again.
        read_definitions(branch) = make_named_program(remove_group_lines(Giulia.remove_head(ask_server(server, "show", branch).text))).definitions
        # What a branch has in the store: its texts, the keys of its machine code, and its tests with a kept result. The answers do not show a lost row, because
        # the server compiles lost code again and has the results of each branch in its memory too.
        function read_stored_parts(branch)
            (; store) = server
            (; checked) = server.branches[branch]
            texts = Dict(thing => content.text for (thing, content) in get_program(store, branch).contents)
            code = intersect(Set(key for (key,) in run_query!(store.database, "SELECT key FROM code")), values(checked.keys))
            tests = filter(slot -> haskey(checked.keys, slot) && Giulia.is_test(checked.program, slot), keys(checked.program.definitions))
            return (; texts, code, results = filter(test -> Giulia.find_result(server, checked, test) !== nothing, tests))
        end
        function ask(arguments...; input = "")
            seed[] = rand(random, UInt64)
            answer, expected = (ask_server(one, arguments...; input) for one in (server, twin))
            compare_results("in the answer to $(join(arguments, ' '))", remove_work(answer.text), remove_work(expected.text)) || (counts.different[] += 1)
            return answer
        end
        ask("set", "main"; input = make_tested_program(random; operation_chance = OPERATION_CHANCE, print_chance = PRINT_CHANCE))
        branches = ["main"]
        for index in 1:command_count
            branch, choice = rand(random, branches), rand(random)
            old_definitions = read_definitions(branch)
            if choice < 0.15 && length(branches) < 6
                ask("branch", "agent-$index", branch)
                push!(branches, "agent-$index")
            elseif choice < 0.22 && length(branches) > 2
                ask("delete-branch", branch)
                filter!(!=(branch), branches)
                continue
            elseif choice < 0.5
                source = rand(random, branches)
                answer = ask("merge", source, branch, "--all")
                if !answer.is_good
                    counts.conflicts[] += 1
                    definitions = read_definitions(source)
                    slots = [match[1] for match in eachmatch(r"\{\"slot\": \"([^\"]*)\"", answer.text)]
                    removed = filter(slot -> !haskey(definitions, slot), slots)
                    ask("merge", source, branch, removed..., "-"; input = join((definitions[slot].text for slot in setdiff(slots, removed)), "\n"))
                end
            else
                definitions = read_definitions(branch)
                slots = sort!([slot for (slot, definition) in definitions if definition isa FunctionDefinition])
                slot = rand(random, slots)
                # A function goes with its methods, or only one method goes.
                choice < 0.55 ? ask("delete", branch, choice < 0.52 ? slot : definitions[slot].name) : ask("set", branch; input = make_edit(random, definitions[slot]))
            end
            if contains(ask("test", branch).text, "\"outcome\": \"time_over\"")
                # The command made a method that calls itself without an end. The store keeps no result of a test that ran out of its time, so such a test
                # uses its whole time at each later command. The branch takes its old definitions back, and the round ends in its time.
                definitions = read_definitions(branch)
                slots = sort!([slot for (slot, old) in old_definitions if !haskey(definitions, slot) || definitions[slot].text != old.text])
                if !isempty(slots)
                    ask("set", branch; input = join((old_definitions[slot].text for slot in slots), "\n"))
                    counts.taken_back[] += 1
                end
            end
            ask("show", branch)
            rand(random) < 0.3 || continue
            foreach(name -> ask("test", name), branches)
            ask_collect() = ask_server(server, "collect").text
            stored_parts = map(read_stored_parts, branches)
            counts.deleted[] += parse(Int, match(r"\"programs\": (\d+)", ask_collect())[1])
            for (branch, before, after) in zip(branches, stored_parts, map(read_stored_parts, branches)), part in keys(before)
                before[part] == after[part] || (println("the branch $branch has other $part in the store after `collect`"); counts.different[] += 1)
            end
            # Nothing more goes, and each test that a branch has is still answered.
            answer = ask_collect()
            nothing_deleted = """{"deleted": {"programs": 0, "contents": 0, "code": 0, "results": 0}"""
            startswith(answer, nothing_deleted) || compare_results("in a second `collect`", answer, nothing_deleted) || (counts.different[] += 1)
            counts.kept_work[] += count(name -> endswith(ask("test", name).text, "\"compiled\": [], \"ran\": []}\n"), branches) == length(branches)
            compare_results("in the code file", find_code_faults(server.store), []) || (counts.different[] += 1)
        end
        # The store still has all that a compiler without an answer needs to check each program.
        foreach(branch -> get_checked_program(server.store, branch), branches)
    end; draw_seed)
    return map(getindex, counts)
end

# A test without an end uses the whole time or the whole stack of a test, and the server keeps no result of it. So a program with some of them makes each
# request slow.
const ENDLESS_TEST_LIMIT = 2

"Whether the answer of an edit has so many tests without an end that a random comparison takes the edit back."
has_endless_tests(answer) = count(r"\"outcome\": \"(time_over|stack_full)\"", answer) > ENDLESS_TEST_LIMIT

# Many agents at the same time.

"The commands of an agent: edits of its branch with a test after each one, and a merge. Each command has its arguments and its input."
function make_agent_commands(random, branch, definitions, edit_count)
    functions = sort!([definition for (_, definition) in definitions if definition isa FunctionDefinition]; by = get_slot)
    edits = [(["set", branch], make_edit(random, rand(random, functions))) => (["test", branch], "") for _ in 1:edit_count]
    return [(["branch", branch, "main"], ""); collect(Iterators.flatten(edits)); (["merge", "other", branch], ""); (["test", branch], ""); (["show", branch], "")]
end

"""
An answer without the number of the program, without the numbers of things, and without what depends on the work of other agents. The members of a union
have the order of the long numbers of a store, so they are sorted. The server sorts the names in a list `used` with this order in them, so each such list is sorted after them.
"""
remove_order(text) = sort_used_names(sort_selection_names(replace(hide_numbers(remove_work(text)), r"(# |\")program\"?:? \d+" => "")))

sort_used_names(text) = replace(text, r"(?<=\"used\": \[)[^\]]*(?=\])" => list -> join(sort!([name.match for name in eachmatch(r"\"(?:[^\"\\]|\\.)*\"", list)]), ", "))

"The parts of the text of a program between its empty lines."
split_definitions(text) = split(strip(text), r"\n\n+")

"The first line of a definition."
get_head(definition) = first(eachsplit(definition, '\n'))

"The definitions of a program whose first line is in `old_heads`, in the order of the text, and then the others in the order of their texts."
function sort_new_definitions(text, old_heads)
    is_old(definition) = get_head(definition) in old_heads
    definitions = split_definitions(text)
    return join([filter(is_old, definitions); sort!(filter(!is_old, definitions))], "\n\n")
end

"""
Send the commands of an agent to a server. Each edit that makes tests without an end goes back with one more command. Return all commands, their
answers, and how many edits went back.
"""
function run_agent_commands(server, commands)
    sent, answers, taken_back = eltype(commands)[], String[], 0
    function ask((arguments, input))
        push!(sent, (arguments, input))
        push!(answers, ask_server(server, arguments...; input).text)
        return last(answers)
    end
    for command in commands
        name, branch = first(command)
        before = name == "set" ? ask_server(server, "show", branch).text : ""
        answer = ask(command)
        if name == "set" && has_endless_tests(answer)
            ask((["set", branch, "--whole"], before))
            taken_back += 1
        end
    end
    return (; sent, answers, taken_back)
end

"""
Start agents that work at the same time, each in its own branch, while another one sends `collect` again and again.
Compare the answers with those of a server that gets the commands of one agent after the other. Return how many answers
differ, how many faults the code file has, and how many edits went back because of tests without an end.
"""
function compare_agents(random, agent_count, edit_count)
    text = make_tested_program(random; operation_chance = OPERATION_CHANCE, print_chance = PRINT_CHANCE)
    definitions = make_program(text).definitions
    agents = [make_agent_commands(random, "agent-$index", definitions, edit_count) for index in 1:agent_count]
    other_edits = filter(((arguments, _),) -> arguments[1] in ("branch", "set"), make_agent_commands(random, "other", definitions, 4))
    alone, other, old_heads = with_server() do server
        ask_server(server, "set", "main"; input = text)
        old_heads = Set(get_head.(split_definitions(remove_order(ask_server(server, "show", "main").text))))
        other = run_agent_commands(server, other_edits)
        [run_agent_commands(server, commands) for commands in agents], other, old_heads
    end
    mktempdir() do folder
        answers = with_server_process(folder) do send
            foreach(((arguments, input),) -> send(arguments...; input), [(["set", "main"], text); other.sent])
            is_done = Ref(false)
            collecting = @async while !is_done[]
                first(send("collect")) == 0 || error("`collect` failed")
            end
            answers = asyncmap(run -> [last(send(arguments...; input)) for (arguments, input) in run.sent], alone; ntasks = agent_count)
            is_done[] = true
            wait(collecting)
            answers
        end
        store = open_store(folder)
        faults = find_code_faults(store)
        close_store!(store)
        different = 0
        for (run, agent_answers) in zip(alone, answers), ((arguments, _), answer, expected) in zip(run.sent, agent_answers, run.answers)
            answer, expected = remove_order(answer), remove_order(expected)
            if first(arguments) == "show"
                # After the merge, the branch has the new definitions of two agents. Each of them stands at the end of its group, and a random number in its key says which one comes first.
                answer, expected = sort_new_definitions(answer, old_heads), sort_new_definitions(expected, old_heads)
            end
            different += !compare_results("in the answer to $(join(arguments, ' '))", answer, expected)
        end
        compare_results("in the code file", faults, [])
        return (; different, faults = length(faults), taken_back = other.taken_back + sum(run -> run.taken_back, alone))
    end
end
