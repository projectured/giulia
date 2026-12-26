# The proof that a kept answer is correct. After each random edit, three systems give the outcome of each test: the
# server, which keeps code and results; a server with an empty store; and stock Julia.

load_helpers("StoreUse", "SystemComparison")

@testset "random edits give the outcomes of an empty store and of Julia" begin
    counts = with_store(store -> compare_three_systems(MersenneTwister(3364), 27; known_store = store))
    @test counts[:different] == counts[:crashed] == 0
    # The edits must cover each case. With another generator, another seed can be necessary.
    @test all(name -> counts[name] > 0, (:no_end, :blocked, :merges, :late, :restarts, :renames, :moves))
    @test all(name -> counts[name] > 20, (:passed, :failed, :kept, :ran, :compiled, :changed))
end

# `language.md`, "A field without a value", has two rows of types that differ from Julia. For the last one, `keep_empty_fields!` lets Julia follow the language.
@testset "Julia throws for an empty field as the language does" begin
    program = make_program("""
        struct Choice
            value::Union{Nothing,Int}
        end

        mutable struct Cell
            count::Int
            choice::Choice
            number::Union{Int,Float64}
            place::Union{Nothing,Int}

            function Cell(count::Int)
                return new(count)
            end
        end

        function test_defined()
            return !isdefined(Cell(1), :choice) && !isdefined(Cell(1), :number) && Cell(1).place === nothing
        end

        function test_first_read()
            return Cell(1).choice.value === nothing
        end

        function test_second_read()
            return Cell(1).number === 0
        end

        function test_writes()
            cell = Cell(1)
            cell.choice = Choice(2)
            cell.number = 0.5
            return cell.choice === Choice(2) && cell.number === 0.5
        end

        function test_wrong_write()
            cell = Cell(1)
            cell.choice = 5
            return true
        end
        """)
    tests = ["test_defined()", "test_first_read()", "test_second_read()", "test_writes()", "test_wrong_write()"]
    outcomes = run_tests_in_julia(program, tests)
    @test [first(outcomes[test]) for test in tests] == ["passed", "stopped", "stopped", "passed", "stopped"]
end
