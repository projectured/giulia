"Call a function with a new store, and remove the store after it."
function with_store(action)
    mktempdir() do folder
        store = open_store(folder)
        try
            action(store)
        finally
            close_store!(store)
        end
    end
end

"""
The functions that a test run of a branch compiles: those that its tests reach and whose key is not
in `known_keys`. Add their keys.
"""
function find_compiled!(known_keys, store, branch)
    checked = get_checked_program(store, branch)
    tests = filter(slot -> is_test(checked.program, slot), keys(checked.program.definitions))
    compiled = filter(slot -> !(checked.keys[slot] in known_keys), find_reached_slots(checked.checks, tests))
    union!(known_keys, (checked.keys[slot] for slot in compiled))
    return show_slots(checked, compiled)
end

@testset "store" begin
    @testset "each edit of the plan compiles what the table says" begin
        with_store() do store
            known_keys = Set{String}()
            edit(branch, changes...) = set_definitions!(store, branch, replace(EXAMPLE, changes...))
            function edit_new_branch(branch, changes...)
                create_branch!(store, branch, "main")
                edit(branch, changes...)
                return find_compiled!(known_keys, store, branch)
            end
            edit("main")
            functions = Set(slot for (slot, definition) in get_named_program(store, "main").definitions if definition isa FunctionDefinition)
            @test length(functions) == 7
            @test find_compiled!(known_keys, store, "main") == functions
            @test edit_new_branch("comment", "    if position" => "    # a comment\n\n    if   position") == Set()
            @test get_program_number(store, "comment") != get_program_number(store, "main")
            @test edit_new_branch("agent-a", "< 100" => "< 50") == Set(["wrap(Int)"])
            @test edit_new_branch("agent-b", "State(0, 2)" => "State(10, 2)") == Set(["make_state()"])
            create_branch!(store, "merged", "agent-a")
            merge_branch!(store, "agent-b", "merged")
            @test get_texts(store, "merged") == get_texts(replace(EXAMPLE, "< 100" => "< 50", "State(0, 2)" => "State(10, 2)"))
            @test find_compiled!(known_keys, store, "merged") == Set()
            edit("agent-a")
            @test get_texts(store, "agent-a") == get_texts(store, "main")
            @test find_compiled!(known_keys, store, "agent-a") == Set()
            @test edit_new_branch("fault", "< 100" => "< 5") == Set(["wrap(Int)"])
            create_branch!(store, "new-function", "main")
            set_definitions!(store, "new-function", "function double(x::Int)\n    return x * 2\nend")
            @test find_compiled!(known_keys, store, "new-function") == Set()
            @test edit_new_branch("new-field", "    speed::Int\n" => "    speed::Int\n    paused::Bool\n", "State(0, 2)" => "State(0, 2, false)",
                                  "), state.speed)" => "), state.speed, state.paused)", "State(5, 2)" => "State(5, 2, false)") ==
                  Set(["make_state()", "advance(State)", "test_make_state()", "test_advance()", "test_second_step()"])
        end
    end

    @testset "a key holds each thing that the machine code depends on" begin
        find_key(text, slot) = (program = make_program(text); compute_keys(program, check_program(program))[slot])
        callee(type, value) = "function g()::$type\n return $value\nend\n"
        structs = "struct A\n x::Int\n b::B\nend\nstruct B\n y::Int\nend\n"
        caller = "function f(a::A)\n return g(a)\nend\nfunction g(a::A)\n return a\nend\n"
        key = find_key(structs * caller, "f(A)")
        @test key == find_key("# a comment\n" * caller * structs, "f(A)")
        @test key == find_key(replace(structs * caller, "return a\n" => "return A(a.x, a.b)\n"), "f(A)")
        @test key != find_key(replace(structs * caller, "y::Int" => "y::Bool"), "f(A)")
        @test key != find_key(replace(structs * caller, "return a\n" => "return a.x\n"), "f(A)")
        # The text of `f` does not name the type that the call gives.
        use = "function f()\n x = g()\n return 1\nend\n"
        @test find_key(use * callee("Int", 1), "f()") == find_key(use * callee("Int", 2), "f()")
        @test find_key(use * callee("Int", 1), "f()") != find_key(use * callee("Bool", true), "f()")
        # A wrong program gives no key to the functions that it blocks.
        program = make_program(replace(EXAMPLE, "return position\n" => "return true\n", "return 0\n" => "return false\n"))
        @test Set(keys(compute_keys(program, check_program(program)))) == Set(["wrap(Int)", "make_state()", "test_make_state()"])
    end

    @testset "an edit changes one branch and nothing else" begin
        with_store() do store
            @test isempty(get_program(store, "main").contents)
            first_program = set_definitions!(store, "main", EXAMPLE)
            create_branch!(store, "agent-a", "main")
            second_program = set_definitions!(store, "agent-a", "function wrap(position::Int)\n return 0\nend")
            @test get_texts(store, "agent-a") == merge(get_texts(store, "main"), Dict("wrap(Int)" => "function wrap(position::Int)\n    return 0\nend"))
            @test get_program_number(store, "main") == first_program < second_program == get_program_number(store, "agent-a")
            @test set_definitions!(store, "agent-a", "function wrap(position::Int)\n return 0\nend") == second_program
            delete_definition!(store, "agent-a", "test_wrap")
            @test !haskey(get_texts(store, "agent-a"), "test_wrap()") && haskey(get_texts(store, "main"), "test_wrap()")
            set_definitions!(store, "agent-a", "function test_wrap()\n return true\nend")
            @test haskey(get_texts(store, "agent-a"), "test_wrap()")
            # The example has a struct, 7 functions with a method each, and a group. The test that comes back is a new thing.
            @test length(Giulia.run_query!(store.database, "SELECT 1 FROM contents")) == 1 + 2 * 7 + 1 + 1 + 2
        end
    end

    @testset "a program comes from any other one" begin
        random = MersenneTwister(5)
        with_store() do store
            programs = Dict{Int,Giulia.Program}()
            keep(branch) = (number = get_program_number(store, branch); programs[number] = get_program(store, number))
            edit(branch) = (keep(branch); slots = collect(keys(get_texts(store, branch)));
                            rand(random) < 0.2 && length(slots) > 3 ? delete_definition!(store, branch, replace(rand(random, slots), r"^(\w+)\(.*" => s"\1")) :
                            set_definitions!(store, branch, "function f$(rand(random, 1:6))(x$(rand(random, 1:2))::Int)\n return $(rand(random, 1:3))\nend"))
            set_definitions!(store, "main", EXAMPLE)
            create_branch!(store, "a", "main")
            foreach(_ -> edit(rand(random, ("a", "main"))), 1:40)
            create_branch!(store, "b", "a")
            foreach(_ -> edit(rand(random, ("a", "b", "main"))), 1:40)
            foreach(keep, ("a", "b", "main"))
            for number in keys(programs), known_number in keys(programs)
                program = get_program(store, number, known_number, programs[known_number])
                @test isempty(Giulia.find_changes(program, programs[number]))
                @test keys(program.definitions) == keys(programs[number].definitions)
                get_order(changes) = sort!([(change.thing, change.part, something(change.version, "")) for change in changes])
                @test get_order(Giulia.get_changes(store, known_number, number)) == get_order(Giulia.find_changes(programs[known_number], programs[number]))
            end
            # The number of a program that was deleted.
            @test isempty(Giulia.find_changes(get_program(store, 5, 1000, programs[5]), programs[5]))
            # Without a change, the two programs have the same tables.
            @test get_program(store, 5, 5, programs[5]) === programs[5]
        end
    end

    @testset "a wrong request changes nothing" begin
        with_store() do store
            number = set_definitions!(store, "main", EXAMPLE)
            @test_throws ReadException set_definitions!(store, "main", "function wrap(position::Int)\n return 0\nend\nx = 1")
            @test_throws StoreException set_definitions!(store, "no-branch", EXAMPLE)
            @test_throws EditException delete_definition!(store, "main", "wrap(Bool)")
            @test_throws StoreException create_branch!(store, "main", "main")
            @test_throws StoreException create_branch!(store, "agent-a", "no-branch")
            @test_throws StoreException get_program(store, "agent-a")
            @test_throws ErrorException Giulia.run_transaction!(store.database) do
                Giulia.move_branch!(store, "main", 1)
                error("stop")
            end
            @test get_program_number(store, "main") == number
            @test_throws Giulia.DatabaseException Giulia.run_query!(store.database, "SELECT x FROM no_table")
        end
    end

    @testset "a store stays on disk" begin
        mktempdir() do folder
            store = open_store(folder)
            text = replace(EXAMPLE, "struct State\n" => "# the state, é\nstruct State\n")
            set_definitions!(store, "main", text)
            program, texts = get_program(store, "main"), get_texts(store, "main")
            numbers = Dict(slot => get_slot_number!(store, slot) for slot in keys(texts))
            @test allunique(values(numbers))
            close_store!(store)
            store = open_store(folder)
            @test isempty(Giulia.find_changes(get_program(store, "main"), program))
            @test get_texts(store, "main") == texts == get_texts(text)
            @test texts["State"] == "# the state, é\nstruct State\n    position::Int\n    speed::Int\nend"
            @test all(slot -> get_slot_number!(store, slot) == numbers[slot], keys(texts))
            close_store!(store)
        end
    end
end
