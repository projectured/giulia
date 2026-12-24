load_helpers("Example", "NamedProgram", "RandomEdit")

"The program of a text, where each definition with a text of `program` is the same object, as the store gives it."
function make_program_like(program, text)
    keep(definition) = (known = get(program.definitions, get_slot(definition), nothing);
                        known !== nothing && known.text == definition.text ? known : definition)
    return make_program(Giulia.Definition[keep(definition) for definition in read_definitions(text)])
end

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
                definition = only(read_definitions(make_random_definition(random, checked.program; operation_chance = 0.2)))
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
        # `ProofTest.jl` has random edits that also change the compiler, so there are fewer edits here.
        edit_count = 1000
        kept_count, difference_count, _ = compare_edits(MersenneTwister(8), edit_count)
        @test difference_count == 0
        @test kept_count > 4 * edit_count
    end

    @testset "only what the edit can reach is checked again" begin
        before = make_checked_program(make_program(EXAMPLE))
        find_checked(changes...) = (after = make_checked_program(make_program_like(before.program, replace(EXAMPLE, changes...)), before);
                                    Set(slot for (slot, check) in after.checks if check isa FunctionCheck && check !== get(before.checks, slot, nothing)))
        @test find_checked() == Set()
        @test find_checked("< 100" => "< 50") == Set(["wrap(Int)"])
        @test find_checked("return position\n" => "return nothing\n", "return 0\n" => "return nothing\n") ==
              Set(["wrap(Int)", "advance(State)", "test_wrap()", "test_advance()", "test_second_step()", "language ==(Nothing, Int)"])
    end

    @testset "what stops a function that can not run" begin
        text = """
            function broken()::Int
             return "a"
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
        # The default value of the scale is in the method for a shape, and the call can select the method for a box, which has the error.
        text = "abstract type Shape end\nstruct Box <: Shape size::Int end\nstruct Ring <: Shape size::Int end\n" *
               "function measure(shape::Box, scale::Int)\n return no_such_function(shape, scale)\nend\n" *
               "function measure(shape::Shape, scale::Int = 1)\n return shape\nend\nfunction label(shape::Ring)\n return measure(shape)\nend\n"
        @test Giulia.find_obstacles(check_program(make_program(text)))["label(Ring)"] == "measure(Box, Int)"
        # Of two definitions with errors, the first one counts, whatever the order in a table is.
        random = MersenneTwister(5)
        names = shuffle(random, ["broken_$(Char('a' + index))" for index in 0:19])
        text = join("function $name()::Int\n return nothing\nend\n" for name in names) *
               join("function use_$index()\n return $(names[index])() + $(names[index+10])()\nend\n" for index in 1:10)
        obstacles = Giulia.find_obstacles(check_program(make_program(text)))
        @test all(index -> obstacles["use_$index()"] == minimum(names[[index, index + 10]]) * "()", 1:10)
    end

    # The limit of `P` has an error, so the check of the method ends before it asks for the body of the exact code. Another question, of an earlier program or of a report, can ask for it.
    @testset "the obstacle of an exact code does not depend on the questions before" begin
        text = "struct Item\n size::Missing\nend\nfunction count_items(size::Int) where {P<:Item}\n return count_items(8)\nend\n"
        slot = "count_items(Int) where {_}"
        checked = make_checked_program(make_program(text))
        @test checked.checks[slot].blocked_by == "count_items(Int)"
        @test Giulia.find_obstacles(checked.checks)["count_items(Int)"] == "Item"
        body = @lock Giulia.COMPILER_LOCK begin
            questions = Giulia.use_questions!(checked)
            Compiler.find_answer!(questions.program, Compiler.get_question!(questions.program, Compiler.ASK_BODY, Compiler.get_number!(questions.program.names, slot)))
            Giulia.make_made_check(questions, slot)
        end
        @test (body.errors, body.blocked_by) == ([], "count_items(Int)")
        # The type is right first, and an edit brings the error.
        before = make_checked_program(make_program(replace(text, "Missing" => "Int")))
        program = make_program_like(before.program, text)
        @test is_same(make_checked_program(program, before), make_checked_program(program))
    end
end
