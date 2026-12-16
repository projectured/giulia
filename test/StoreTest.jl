"Call a function with a new store, and remove the store after it."
function with_store(action)
    mktempdir() do folder
        store = open_store(joinpath(folder, "store.sqlite"))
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
    program = get_program(store, branch)
    checks = check_program(program)
    keys_by_slot = compute_keys(program, checks)
    tests = [slot for (slot, definition) in program.definitions if is_test(definition)]
    compiled = filter(slot -> !(keys_by_slot[slot] in known_keys), find_reached_slots(checks, tests))
    union!(known_keys, (keys_by_slot[slot] for slot in compiled))
    return compiled
end

get_texts(store, branch) = Dict(slot => definition.text for (slot, definition) in get_program(store, branch).definitions)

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
            functions = Set(slot for (slot, definition) in get_program(store, "main").definitions if definition isa FunctionDefinition)
            @test length(functions) == 7
            @test find_compiled!(known_keys, store, "main") == functions
            @test edit_new_branch("comment", "    if position" => "    # a comment\n\n    if   position") == Set()
            @test get_program_number(store, "comment") != get_program_number(store, "main")
            @test edit_new_branch("agent-a", "< 100" => "< 50") == Set(["wrap(Int)"])
            @test edit_new_branch("agent-b", "State(0, 2)" => "State(10, 2)") == Set(["make_state()"])
            create_branch!(store, "merged", "agent-a")
            merge_branch!(store, "agent-b", "merged")
            @test get_texts(store, "merged") ==
                  Dict(get_slot(definition) => definition.text for definition in read_definitions(replace(EXAMPLE, "< 100" => "< 50", "State(0, 2)" => "State(10, 2)")))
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
        @test key != find_key(replace(structs * caller, "y::Int" => "z::Int"), "f(A)")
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
            @test isempty(get_program(store, "main").definitions)
            first_program = set_definitions!(store, "main", EXAMPLE)
            create_branch!(store, "agent-a", "main")
            second_program = set_definitions!(store, "agent-a", "function wrap(position::Int)\n return 0\nend")
            @test get_texts(store, "agent-a") == merge(get_texts(store, "main"), Dict("wrap(Int)" => "function wrap(position::Int)\n return 0\nend"))
            @test get_program_number(store, "main") == first_program < second_program == get_program_number(store, "agent-a")
            @test set_definitions!(store, "agent-a", "function wrap(position::Int)\n return 0\nend") == second_program
            delete_definition!(store, "agent-a", "test_wrap()")
            @test !haskey(get_texts(store, "agent-a"), "test_wrap()") && haskey(get_texts(store, "main"), "test_wrap()")
            set_definitions!(store, "agent-a", "function test_wrap()\n return true\nend")
            @test haskey(get_texts(store, "agent-a"), "test_wrap()")
            @test length(Giulia.run_query!(store.database, "SELECT 1 FROM definitions")) == 8 + 2
        end
    end

    @testset "a wrong request changes nothing" begin
        with_store() do store
            number = set_definitions!(store, "main", EXAMPLE)
            @test_throws ReadException set_definitions!(store, "main", "function wrap(position::Int)\n return 0\nend\nx = 1")
            @test_throws StoreException set_definitions!(store, "no-branch", EXAMPLE)
            @test_throws StoreException delete_definition!(store, "main", "wrap(Bool)")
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
            path = joinpath(folder, "store.sqlite")
            store = open_store(path)
            text = replace(EXAMPLE, "struct State\n" => "# the state, é\nstruct State\n")
            set_definitions!(store, "main", text)
            texts = get_texts(store, "main")
            numbers = Dict(slot => get_slot_number!(store, slot) for slot in keys(texts))
            @test allunique(values(numbers))
            close_store!(store)
            store = open_store(path)
            @test get_texts(store, "main") == texts == Dict(get_slot(definition) => definition.text for definition in read_definitions(text))
            @test all(slot -> get_slot_number!(store, slot) == numbers[slot], keys(texts))
            close_store!(store)
        end
    end
end
