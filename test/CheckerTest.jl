"The errors and the blocks of a program, by slot: `(line, message)` for an error, a slot for a block."
function find_check_errors(text)
    errors = Dict{String,Any}()
    for (slot, check) in check_program(make_program(text))
        is_valid(check) && continue
        errors[slot] = isempty(check.errors) ? check.blocked_by : [(error.line, error.message) for error in check.errors]
    end
    return errors
end

find_result_types(program) =
    Dict(slot => check.result_type for (slot, check) in check_program(program) if check isa FunctionCheck)

const STATE = "struct State\n position::Int\n speed::Int\nend\n"

@testset "checker" begin
    @testset "the example has the types that Julia finds" begin
        program = make_program(EXAMPLE)
        @test all(is_valid, values(check_program(program)))
        @test find_result_types(program) == Dict(
            "make_state()" => "State", "wrap(Int)" => "Int", "advance(State)" => "State", "test_make_state()" => "Bool",
            "test_wrap()" => "Bool", "test_advance()" => "Bool", "test_second_step()" => "Bool")
        @test find_result_types(program) == find_julia_result_types(program)
    end

    @testset "each call has its slot and each expression its type" begin
        check = check_program(make_program(EXAMPLE))["advance(State)"]
        @test collect(values(check.called_slots)) == ["wrap(Int)"]
        @test sort(check.expression_types) == ["Int", "Int", "Int", "Int", "Int", "State", "State", "State", "State"]
    end

    @testset "functions share a name, and the types select the method" begin
        program = make_program(STATE * """
            function size(value::Int)
                return value
            end
            function size(value::Bool)
                return value
            end
            function size(value::State)
                return State(value.speed, size(value.position))
            end
            function f()
                return size(size(State(size(1), 2)).speed) < 3
            end
            """)
        @test find_result_types(program) == Dict("size(Int)" => "Int", "size(Bool)" => "Bool", "size(State)" => "State", "f()" => "Bool")
        @test find_result_types(program) == find_julia_result_types(program)
        @test find_check_errors("function f(x::Int)\n return 1\nend\nfunction f(x::Int, y::Int)\n return 1\nend\nfunction g()\n return f(true)\nend") ==
              Dict("g()" => [(2, "there is no f(Bool); f exists as f(Int), f(Int, Int)")])
        @test find_check_errors("function g()\n return f(true)\nend") == Dict("g()" => [(2, "there is no function or struct f")])
    end

    @testset "a variable has one type" begin
        @test find_check_errors("function f()\n x = 1\n x = true\n return x\nend") == Dict("f()" => [(3, "x is Int, the value gives Bool")])
        @test find_check_errors("function f(x::Int)\n x = x < 1\n return x\nend") == Dict("f(Int)" => [(2, "x is Int, the value gives Bool")])
        @test find_check_errors("function f(x::Bool)\n if x\n y = 1\n else\n y = x\n end\n return y\nend") == Dict("f(Bool)" => [(5, "y is Int, x gives Bool")])
    end

    @testset "a value has the type that is written" begin
        # Julia converts `true` to `1` in the first three programs.
        @test find_check_errors(STATE * "function f()\n return State(true, 1)\nend") == Dict("f()" => [(2, "field position needs Int, the value gives Bool")])
        @test find_check_errors("function f()::Int\n return true\nend") == Dict("f()" => [(2, "the result of f() is Int, the value gives Bool")])
        @test find_check_errors("function f()\n return 1 == true\nend") == Dict("f()" => [(2, "`==` needs two Int or two Bool, it gets Int and Bool")])
        @test find_check_errors("function f()\n return true + 1\nend") == Dict("f()" => [(2, "`+` needs Int, the value gives Bool")])
        @test find_check_errors("function f(x::Int)\n if x\n return 1\n end\n return 2\nend") == Dict("f(Int)" => [(2, "`if` needs Bool, x gives Int")])
        @test find_check_errors(STATE * "function f(x::State)\n return x == x\nend") == Dict("f(State)" => [(2, "`==` needs two Int or two Bool, it gets State and State")])
        @test find_check_errors(STATE * "function f()\n return State(1)\nend") == Dict("f()" => [(2, "State has 2 fields, it gets 1 values")])
        @test find_check_errors(STATE * "function f(x::State)\n return x.y + x.speed.z\nend") ==
              Dict("f(State)" => [(2, "State has no field y"), (2, "Int has no field z")])
        @test find_check_errors("function f(x::Bool)\n if x\n return 1\n end\n return x\nend") == Dict("f(Bool)" => [(5, "the result of f(Bool) is Int, x gives Bool")])
    end

    @testset "a test gives a Bool" begin
        @test find_check_errors("function test_f()\n return 1\nend") == Dict("test_f()" => [(1, "a test gives a Bool, test_f() gives Int")])
        @test isempty(find_check_errors("function test_f(x::Int)\n return 1\nend"))
    end

    @testset "a type exists, and a struct does not hold itself" begin
        @test find_check_errors("function f(x::A)::B\n return x\nend") == Dict("f(A)" => [(1, "there is no type A"), (1, "there is no type B")])
        @test find_check_errors("struct A\n x::Int\n b::B\nend") == Dict("A" => [(3, "there is no type B")])
        @test find_check_errors("struct A\n a::A\nend") == Dict("A" => [(1, "A holds itself")])
        @test find_check_errors("struct A\n b::B\nend\nstruct B\n a::A\nend\nstruct C\n a::A\nend\nstruct D\n x::Int\nend\nfunction f(c::C)\n return 1\nend") ==
              Dict("A" => [(1, "A holds itself")], "B" => [(1, "B holds itself")], "C" => "A", "f(C)" => "C")
        @test find_check_errors(STATE * "function State(x::Int)\n return 1\nend") == Dict("State(Int)" => [(1, "State is also the name of a struct")])
    end

    @testset "a function that calls itself has a written result type" begin
        @test find_check_errors("function f(x::Int)\n if x < 2\n return 1\n end\n return x * f(x - 1)\nend") ==
              Dict("f(Int)" => [(5, "f(Int) calls itself and has no written result type")])
        circle = "function f(x::Int)\n return g(x)\nend\nfunction g(x::Int)\n return h(x)\nend\nfunction h(x::Int)\n return f(x)\nend\nfunction k()\n return g(1)\nend"
        @test find_check_errors(circle) == Dict(
            "f(Int)" => [(2, "f(Int) calls itself through g(Int), h(Int), and none of them has a written result type")],
            "g(Int)" => [(2, "g(Int) calls itself through h(Int), f(Int), and none of them has a written result type")],
            "h(Int)" => [(2, "h(Int) calls itself through f(Int), g(Int), and none of them has a written result type")],
            "k()" => "g(Int)")
        program = make_program("function f(x::Int)\n if x < 2\n return 1\n end\n return x * g(x - 1)\nend\nfunction g(x::Int)::Int\n return f(x)\nend")
        @test find_result_types(program) == Dict("f(Int)" => "Int", "g(Int)" => "Int") == find_julia_result_types(program)
    end

    @testset "an error belongs to one definition" begin
        # The answers of the plan for an edit that makes `wrap` give a Bool.
        edited = replace(EXAMPLE, "return position\n" => "return true\n", "return 0\n" => "return false\n")
        @test find_check_errors(edited) == Dict(
            "advance(State)" => [(2, "field position needs Int, wrap(Int) gives Bool")],
            "test_wrap()" => [(2, "`==` needs two Int or two Bool, it gets Bool and Int")],
            "test_advance()" => "advance(State)", "test_second_step()" => "advance(State)")
        @test find_result_types(make_program(edited))["test_make_state()"] == "Bool"
        # A written result type lets the callers of a function with an error be checked.
        @test find_check_errors("function f()::Int\n return true\nend\nfunction g()\n return f()\nend") == Dict("f()" => [(2, "the result of f() is Int, the value gives Bool")])
    end

    @testset "the answers do not depend on the order of the checks" begin
        random = MersenneTwister(1)
        unknown_count = 0
        for _ in 1:2000
            callees = [rand(random, 1:8, rand(random, 0:3)) for _ in 1:8]
            written = [rand(random) < 0.1 for _ in 1:8]
            text = join("function f$i()$(written[i] ? "::Int" : "")\n return $(join(["0"; ["f$j()" for j in callees[i]]], " + "))\nend\n" for i in 1:8)
            program = make_program(text)
            # The result types by a search that repeats until nothing changes.
            known = copy(written)
            while true
                found = [known[i] || all(j -> known[j], callees[i]) for i in 1:8]
                found == known && break
                known = found
            end
            # A function without a result waits for its first callee without one.
            next(i) = callees[i][findfirst(j -> !known[j], callees[i])]
            is_on_circle(i) = any(count -> foldl((j, _) -> next(j), 1:count; init = i) == i, 1:8)
            for _ in 1:3
                checks = Dict{String,Giulia.Check}()
                foreach(i -> check_slot!(checks, program, "f$i()"), shuffle(random, 1:8))
                for i in 1:8
                    check = checks["f$i()"]
                    expected = all(j -> known[j], callees[i]) ? ("Int", 0, nothing) :
                               !known[i] && is_on_circle(i) ? (nothing, 1, nothing) : (nothing, 0, "f$(next(i))()")
                    unknown_count += !known[i]
                    @test (check.result_type, length(check.errors), check.blocked_by) == expected
                end
            end
        end
        @test unknown_count > 1000
    end

    @testset "a long chain of calls" begin
        text = join("function f$i()\n return f$(i + 1)()\nend\n" for i in 1:10_000) * "function f10001()\n return 1\nend\n"
        program = make_program(text)
        @test check_program(program)["f1()"].result_type == "Int"
        @test @elapsed(check_program(program)) < 2
    end
end
