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

    @testset "two functions that begin to call each other have no type" begin
        callee(text) = make_program("function f()\n return g()\nend\nfunction g()\n return $text\nend\n")
        checked = make_checked_program(callee("f()"), make_checked_program(callee("1")))
        @test !is_valid(checked.checks["f()"]) && !is_valid(checked.checks["g()"])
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
        # Of two definitions with errors, the first one counts, whatever the order in a table is.
        random = MersenneTwister(5)
        names = shuffle(random, ["broken_$(Char('a' + index))" for index in 0:19])
        text = join("function $name()::Int\n return nothing\nend\n" for name in names) *
               join("function use_$index()\n return $(names[index])() + $(names[index+10])()\nend\n" for index in 1:10)
        obstacles = Giulia.find_obstacles(check_program(make_program(text)))
        @test all(index -> obstacles["use_$index()"] == minimum(names[[index, index + 10]]) * "()", 1:10)
    end

    @testset "a slot without a definition that is not valid is blocked by the definition that it comes from" begin
        bad = "function bad()\n return nothing_here()\nend\n"
        box = "struct Box <: Shape\n size::Int\nend\n"
        cases = [
            # The body waits for `bad()`, so the slot of the call has no result type.
            bad * "function f(a::Int; j::Int = 1, k::Int = 2)\n return a + j + k + bad()\nend\nfunction g()\n return f(1; k = 3)\nend\n" => "bad()",
            bad * "function f(a::Int; j::Int = 1, k::Int = 2)\n return a + j + k + bad()\nend\nfunction g()\n return f(1; j = 1, k = 3)\nend\n" => "bad()",
            bad * "function f(a::Int, b::Int = 2)\n return a + b + bad()\nend\nfunction g()\n return f(1)\nend\n" => "bad()",
            # With a written result type the caller has a type, and the slot that it calls has no code.
            bad * "function f(a::Int; j::Int = 1, k::Int = 2)::Int\n return a + j + k + bad()\nend\nfunction g()\n return f(1; k = 3)\nend\n" => "bad()",
            bad * "function f(a::Int, b::Int = 2)::Int\n return a + b + bad()\nend\nfunction g()\n return f(1)\nend\n" => "bad()",
            # A default value with an error. The definition has the error also when the call gives that keyword.
            "function f(a::Int; j::Int = 1, k::Int = nothing_here())\n return a\nend\nfunction g()\n return f(1; j = 1)\nend\n" => "f(Int)",
            "function f(a::Int; j::Int = nothing_here(), k::Int = 2)::Int\n return a\nend\nfunction g()\n return f(1; j = 1)\nend\n" => "f(Int)",
            "function f(a::Int, b::Int = nothing_here())::Int\n return a\nend\nfunction g()\n return f(1)\nend\n" => "f(Int, Int)",
            # A call that selects its method when the program runs reaches the slot with keywords of each method that can fit.
            bad * "function f(a::Any; j::Int = 1)::Int\n return j\nend\nfunction f(a::Int; j::Int = 1, k::Int = 2)::Int\n return a + j + k + bad()\nend\n" *
                "function g()\n items = Any[]\n return f(items[1]; j = 3)\nend\n" => "bad()",
            # A default constructor has no definition of its own, so its struct has the error, also when the call selects it when the program runs.
            box * "function g()\n return Box(1)\nend\n" => "Box",
            box * "function keep(x)::Any\n return x\nend\nfunction g()\n return Box(keep(1))\nend\n" => "Box"]
        for (text, error_slot) in cases
            checks = check_program(make_program(text))
            @test Giulia.find_obstacles(checks)["g()"] == error_slot
            # The caller names the definition, which an agent can read.
            blocked_by = checks["g()"].blocked_by
            @test blocked_by === nothing || !Giulia.is_made_slot(blocked_by)
        end
    end

    @testset "a call whose keyword has an error tells it after the error of an argument is gone" begin
        definitions = "struct B <: Missing\nend\nstruct A\nend\nfunction A(x::Int; k::Int = 1)\n return 1\nend\nfunction f(x::Int; k::Int = 1)\n return 1\nend\n"
        # The function asks for no result type after its first obstacle, so it names a slot with keywords that no method has.
        for (call, message) in ["A(; k = 2)" => "A() has no keyword k", "A(1; q = 2)" => "A(Int) has no keyword q", "f(1; q = 2)" => "f(Int) has no keyword q",
                                "f(1; k = \"a\")" => "the keyword k of f(Int) needs Int, the call gives String"]
            text = definitions * "function g(a::B)\n $call\n return 1\nend\n"
            checks = check_program(make_program(text))
            @test isempty(checks["g(B)"].errors) && Giulia.find_obstacles(checks) == Dict("g(B)" => "B")
            checks = check_program(make_program(replace(text, " <: Missing" => "")))
            @test only(checks["g(B)"].errors).message == message
        end
    end

    @testset "a default constructor has no keywords" begin
        for (fields, method, call, message) in [("", "", "A(; k = 2)", "A() has no keyword k"), (" x::Int\n", "", "A(1; k = 2)", "A(Int) has no keyword k"),
                                                (" x::Int\n", "function A(x::Int, y::Int)\n return 1\nend\n", "A(1; k = 2)", "A(Int) has no keyword k"),
                                                (" x::Int\n", "", "A(a; k = 2)", "A(Int) has no keyword k")]
            checks = check_program(make_program("struct A\n$(fields)end\n$(method)function g(a::Int)\n $call\n return 1\nend\n"))
            @test only(checks["g(Int)"].errors).message == message
        end
        # A method of the struct with this keyword takes the call.
        @test isempty(check_program(make_program("struct A\n x::Int\nend\nfunction A(x; k::Int = 1)\n return k\nend\nfunction g()\n return A(1; k = 2)\nend\n"))["g()"].errors)
    end

    @testset "a call that can select the default constructor of a struct with an error is blocked by the struct" begin
        beside = "function Row()\n return\nend\nfunction use(value)\n return Row(value)\nend\n"
        for row in ("struct Row\n size::Missing\nend\n", "struct Row <: Missing\n size::Int\nend\n",
                    "struct Part\n size::Missing\nend\nstruct Row\n part::Part\nend\n")
            checks = check_program(make_program(row * beside))
            @test checks["use(Any)"].blocked_by == "Row" && isempty(checks["use(Any)"].errors)
            @test Giulia.find_obstacles(checks) == Dict("use(Any)" => contains(row, "Part") ? "Part" : "Row")
        end
        # `Row` has no error when its field can hold a value of another type. So the type with the error blocks the function.
        checks = check_program(make_program("struct Part\n part::Part\nend\nstruct Row\n part::Union{Int,Part}\nend\n" * beside))
        @test checks["use(Any)"].blocked_by == "Part" && Giulia.find_obstacles(checks) == Dict("use(Any)" => "Part")
    end
end
