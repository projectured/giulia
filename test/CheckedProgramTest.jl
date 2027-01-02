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

    @testset "a method that joins a circle of calls is in the message of each function of the circle" begin
        circle = "function f(x::Int)\n return i()\nend\nfunction i()\n return j(3)\nend\nfunction h()\n return f(3)\nend\nfunction j(x::Any)\n return h()\nend\n"
        before = make_checked_program(make_program(circle))
        # The call `j(3)` selects the new method.
        after = make_checked_program(make_program_like(before.program, circle * "function j(x::Int)\n return h()\nend\n"), before)
        find_message(checked, slot) = only(checked.checks[slot].errors).message
        @test find_message(before, "h()") == "h() calls itself through f(Int), i(), j(Any), and none of them has a written result type"
        @test find_message(after, "h()") == "h() calls itself through f(Int), i(), j(Int), and none of them has a written result type"
        @test find_message(after, "i()") == "i() calls itself through f(Int), h(), j(Int), and none of them has a written result type"
        checks = check_program(after.program)
        @test is_same(after, (; checks, keys = compute_keys(after.program, checks)))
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

    # An earlier program or a report can ask for the body of an exact code that the check of the method does not need.
    @testset "the check of an exact code does not depend on the questions before" begin
        slot = "count_items(Int) where {_}"
        # The limit of `P` blocks the method, and the exact code has an error of its own. In the second program the method has the error, so it blocks the exact code.
        item_text = "struct Item\n size::Absent\nend\nfunction count_items(size::Int) where {P<:Item}\n return count_items(8)\nend\n"
        error_text = "function count_items(size::Int) where {P}\n count_items(8)\n return missing_name(size)\nend\n"
        for (text, messages, obstacles, first_error) in ((item_text, ["count_items(Int) calls itself and has no written result type"], [], "Item"),
                                                        (error_text, [], ["count_items(Int)"], "count_items(Int)"))
            checked = make_checked_program(make_program(text))
            again = @lock Giulia.COMPILER_LOCK begin
                questions = Giulia.use_questions!(checked)
                Compiler.find_answer!(questions.program, Compiler.get_question!(questions.program, Compiler.ASK_BODY, Compiler.get_number!(questions.program.names, slot)))
                Giulia.make_made_check(questions, slot)
            end
            for check in (checked.checks[slot], again)
                @test ([error.message for error in check.errors], check.blocked_by) == (messages, obstacles)
            end
            @test Giulia.find_obstacles(checked.checks)["count_items(Int)"] == first_error
        end
        # The method has an error, so `count_all(Any) where {String}` names no called slot. The test is blocked by the exact code that this code calls.
        text = "struct Box{T}\n value::T\nend\nfunction count_all(value::T) where {T}\n if value isa Int\n  return missing_name(value)\n end\n return count_all(Box(1))\nend\n" *
               "function test_all()\n count_all(\"a\")\n return true\nend\n"
        checks = check_program(make_program(text))
        @test checks["test_all()"].blocked_by == ["count_all(Any) where {Box{Int}}"]
        @test Giulia.find_obstacles(checks)["test_all()"] == "count_all(Any)"
        # The type is right first, and an edit brings the error.
        before = make_checked_program(make_program(replace(item_text, "Absent" => "Int")))
        program = make_program_like(before.program, item_text)
        @test is_same(make_checked_program(program, before), make_checked_program(program))
    end

    # Each method has an error, so the call with an open type has no code, and its check names no called slot.
    @testset "a call with an open type reaches the errors of all its methods" begin
        boolean_text = "function read(value::Bool, box::Box)::Int\n return box.first\nend\n"
        integer_text = "function read(value::Int, box::Box)::Int\n return box.first + value\nend\n"
        rest = "function choose(value::Any)\n return read(value, Box(1, 2))\nend\nfunction test_choose()\n return choose(true) == 1\nend\n"
        make_text(field, methods...) = "struct Box\n $field::Int\n second::Int\nend\n" * join(methods) * rest
        # A method without a written result type is one that the call needs before its own type is known.
        remove_result(text) = replace(text, ")::Int\n" => ")\n")
        for methods in ((boolean_text, integer_text), (boolean_text, remove_result(integer_text)), (remove_result(boolean_text), integer_text),
                        (remove_result(boolean_text), remove_result(integer_text)))
            for ordered_methods in (methods, reverse(methods))
                before = make_checked_program(make_program(make_text("first", ordered_methods...)))
                @test all(is_valid, values(before.checks))
                program = make_program_like(before.program, make_text("third", ordered_methods...))
                for checked in (make_checked_program(program, before), make_checked_program(program))
                    obstacles = Giulia.find_obstacles(checked)
                    @test Giulia.show_names(checked, [obstacles["test_choose()"]]) == ["read(Bool, Box)"]
                end
            end
        end
    end
end
