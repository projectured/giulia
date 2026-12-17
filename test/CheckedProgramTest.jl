"Whether two checked programs have the same checks and keys."
function is_same(checked, other)
    keys(checked.checks) == keys(other.checks) && checked.keys == other.keys || return false
    get_parts(check) = [getfield(check, field) for field in fieldnames(typeof(check))]
    return all(((slot, check),) -> typeof(check) == typeof(other.checks[slot]) && get_parts(check) == get_parts(other.checks[slot]), checked.checks)
end

"The program of a text, where each definition with a text of `program` is the same object, as the store gives it."
function make_program_like(program, text)
    keep(definition) = (known = get(program.definitions, get_slot(definition), nothing);
                        known !== nothing && known.text == definition.text ? known : definition)
    return make_program(Giulia.Definition[keep(definition) for definition in read_definitions(text)])
end

"""
A random definition for a program. It mostly uses definitions that exist, so most functions are valid,
and an edit gives new types, new circles of calls, and names that are missing.
"""
function make_random_definition(random, program)
    definitions = [program.definitions[slot] for slot in sort!(collect(keys(program.definitions)))]
    structs, functions = filter(is_struct, definitions), filter(!is_struct, definitions)
    type() = isempty(structs) || rand(random) < 0.7 ? rand(random, ("Int", "Int", "Int", "Bool")) : rand(random, ("A", "B", "C"))
    if rand(random) < 0.2
        # In some programs a struct and a function have the same name, which is an error.
        return "struct $(rand(random) < 0.05 ? "f" : rand(random, ("A", "B", "C")))\n" * join(" x$i::$(type())\n" for i in 1:rand(random, 0:2)) * "end"
    end
    arguments = [type() for _ in 1:rand(random, 0:1)]
    make_values(names, depth) = join((make_value(name.type, depth - 1) for name in names), ", ")
    function make_value(type, depth)
        type in arguments && return "a1"
        type == "Int" && return string(rand(random, 0:9))
        type == "Bool" && return rand(random, ("true", "1 < 2"))
        position = findfirst(definition -> definition.name == type, structs)
        return position === nothing || depth < 0 ? "1" : "$type($(make_values(structs[position].fields, depth)))"
    end
    function make_any_value()
        choice = rand(random)
        if choice < 0.6 && !isempty(functions)
            callee = rand(random, functions)
            return "$(callee.name)($(make_values(callee.arguments, 2)))" * (rand(random) < 0.1 ? ".x1" : "")
        end
        return choice < 0.97 ? make_value(type(), 2) : "missing(1)"
    end
    name = rand(random, ("f", "g", "h", "i", "j", "k"))
    written = rand(random) < 0.2 ? "::$(type())" : ""
    value = make_any_value()
    block = rand(random) < 0.7 ? "" : " if 1 < 2\n  return $(rand(random, (value, make_any_value())))\n end\n"
    return "function $name($(join(("a$i::$argument" for (i, argument) in enumerate(arguments)), ", ")))$written\n x = $(make_any_value())\n$block return $value\nend"
end

is_struct(definition) = definition isa StructDefinition

"""
Make random edits of a program, and compare each result with a check without kept answers. Return how many
checks were kept, and how many edits gave another result. An edit with new errors is mostly taken back
after the comparison, so that most functions of the program are valid.
"""
function compare_edits(random, edit_count)
    checked = make_checked_program(make_program(Giulia.Definition[]))
    kept_count = difference_count = 0
    count_invalid(checked) = count(!is_valid, values(checked.checks))
    for _ in 1:edit_count
        definitions = copy(checked.program.definitions)
        for _ in 1:rand(random, 1:2)
            if rand(random) < 0.15 && !isempty(definitions)
                delete!(definitions, rand(random, sort!(collect(keys(definitions)))))
            else
                definition = only(read_definitions(make_random_definition(random, checked.program)))
                definitions[get_slot(definition)] = definition
            end
        end
        program = Giulia.Program(definitions)
        new_checked = make_checked_program(program, checked)
        checks = check_program(program)
        is_equal = is_same(new_checked, (; checks, keys = compute_keys(program, checks)))
        is_equal || @info "a kept check is not equal to a new one" texts = [definition.text for definition in values(definitions)]
        difference_count += !is_equal
        kept_count += count(((slot, check),) -> check isa FunctionCheck && check === get(checked.checks, slot, nothing), new_checked.checks)
        if count_invalid(new_checked) <= count_invalid(checked) || rand(random) < 0.1
            checked = new_checked
        end
    end
    return kept_count, difference_count, checked
end

@testset "a check after an edit" begin
    @testset "random edits give the checks and the keys of a new check" begin
        # The bridge has a test of its own that also changes the compiler, so it makes fewer edits here.
        edit_count = LANGUAGE_TESTS == (@__DIR__) ? 5000 : 1000
        kept_count, difference_count, _ = compare_edits(MersenneTwister(8), edit_count)
        @test difference_count == 0
        @test kept_count > 4 * edit_count
    end

    @testset "two functions that begin to call each other have no type" begin
        callee(text) = make_program("function f()\n return g()\nend\nfunction g()\n return $text\nend\n")
        checked = make_checked_program(callee("f()"), make_checked_program(callee("1")))
        @test !is_valid(checked.checks["f()"]) && !is_valid(checked.checks["g()"])
    end

    @testset "only what the edit can reach is checked again" begin
        before = make_checked_program(make_program(EXAMPLE))
        find_checked(changes...) = (after = make_checked_program(make_program_like(before.program, replace(EXAMPLE, changes...)), before);
                                    Set(slot for (slot, check) in after.checks if check isa FunctionCheck && check !== before.checks[slot]))
        @test find_checked() == Set()
        @test find_checked("< 100" => "< 50") == Set(["wrap(Int)"])
        @test find_checked("return position\n" => "return true\n", "return 0\n" => "return false\n") ==
              Set(["wrap(Int)", "advance(State)", "test_wrap()", "test_advance()", "test_second_step()"])
    end

    @testset "what stops a function that can not run" begin
        text = """
            function broken()::Int
             return true
            end
            function valid()
             return broken()
            end
            function test_valid()
             return valid() == 1
            end
            function test_other()
             return true
            end
            """
        checks = check_program(make_program(text))
        @test is_valid(checks["test_valid()"])
        @test Giulia.find_obstacles(checks) == Dict("broken()" => "broken()", "valid()" => "broken()", "test_valid()" => "broken()")
        # Of two definitions with errors, the first one counts, whatever the order in a table is.
        random = MersenneTwister(5)
        names = shuffle(random, ["broken_$(Char('a' + index))" for index in 0:19])
        text = join("function $name()::Int\n return true\nend\n" for name in names) *
               join("function use_$index()\n return $(names[index])() + $(names[index+10])()\nend\n" for index in 1:10)
        obstacles = Giulia.find_obstacles(check_program(make_program(text)))
        @test all(index -> obstacles["use_$index()"] == minimum(names[[index, index + 10]]) * "()", 1:10)
    end
end
