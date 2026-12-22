load_helpers("Example", "JuliaComparison", "MachineCode", "NamedProgram", "RandomProgram", "StoreUse")

"Compare each function of a program with Julia, with some values for each argument."
function compare_with_julia(store, program, make_value; call_count = 5)
    functions = [slot for (slot, definition) in program.definitions if definition isa FunctionDefinition]
    checks = check_program(program)
    @test all(is_valid, values(checks))
    running, _ = start_program(store, program, functions)
    julia_module = load_in_julia(program)
    get_julia_type(name) = name == "Int" ? Int : name == "Bool" ? Bool : getglobal(julia_module, Symbol(name))
    differences = 0
    Base.invokelatest() do
        for slot in functions, _ in 1:call_count
            arguments = [make_value(get_julia_type, type) for type in get_argument_types(program, slot)]
            expected = getglobal(julia_module, Symbol(program.definitions[slot].name))(arguments...)
            result = call_function(running, slot, checks[slot].result_type, get_julia_type(checks[slot].result_type), arguments...)
            result === expected && continue
            differences += 1
            @info "the machine code gives another result" slot arguments expected result program.definitions[slot].text
        end
    end
    stop_program(running)
    @test differences == 0
end

"""
Compare random programs with Julia. All programs use one store. The code runs in the test process without the pages of a run process, so it has
no room for a box, and the programs have exact types only.
"""
function compare_random_programs(store, random, count)
    for _ in 1:count
        program = make_program(make_random_program(random; open_types = false))
        @test find_result_types(program) == find_julia_result_types(program)
        compare_with_julia(store, program, (get_type, type) -> make_random_value(random, get_type, type))
    end
end

@testset "machine code" begin
    @testset "the example gives the results of Julia" begin
        with_store() do store
            set_definitions!(store, "main", EXAMPLE)
            program = get_named_program(store, "main")
            random = MersenneTwister(4)
            make_value(get_type, type) = type == "Int" ? rand(random, (-1, 0, 50, 98, 99, 100, typemax(Int), typemin(Int))) :
                                         get_type(type)(rand(random, 0:120), rand(random, -3:3))
            compare_with_julia(store, program, make_value; call_count = 20)

            functions = [slot for (slot, definition) in program.definitions if definition isa FunctionDefinition]
            running, compiled = start_program(store, program, functions)
            @test isempty(compiled)
            @test call_function(running, "test_advance()", "Bool", Bool)
            @test take_marks!(running) == Set(["test_advance()", "advance(State)", "wrap(Int)"])
            @test call_function(running, "test_wrap()", "Bool", Bool)
            @test take_marks!(running) == Set(["test_wrap()", "wrap(Int)"])
            @test take_marks!(running) == Set()
            stop_program(running)
        end
    end

    @testset "two programs share the code, and each has its own table" begin
        with_store() do store
            set_definitions!(store, "main", EXAMPLE)
            create_branch!(store, "agent-a", "main")
            set_definitions!(store, "agent-a", replace(EXAMPLE, "< 100" => "< 50"))
            slots = ["advance(State)", "wrap(Int)", "make_state()"]
            main, compiled = start_program(store, get_named_program(store, "main"), slots)
            @test Set(compiled) == Set(slots)
            size = filesize(store.code_path)
            agent, compiled = start_program(store, get_named_program(store, "agent-a"), slots)
            @test compiled == ["wrap(Int)"]
            @test filesize(store.code_path) - size <= 128
            @test call_function(main, "wrap(Int)", "Int", Int, 60) == 60
            @test call_function(agent, "wrap(Int)", "Int", Int, 60) == 0
            stop_program(main), stop_program(agent)
        end
    end

    @testset "code stays in the store, and damaged code is made again" begin
        mktempdir() do folder
            compile(store) = compile_functions!(store, make_checked_program(get_named_program(store, "main")), ["wrap(Int)", "make_state()"])
            store = open_store(folder)
            set_definitions!(store, "main", EXAMPLE)
            offsets, compiled = compile(store)
            @test length(compiled) == 2 && allunique(values(offsets)) && all(offset -> offset % 64 == 0, values(offsets))
            close_store!(store)
            store = open_store(folder)
            @test compile(store) == (offsets, [])
            close_store!(store)
            open(file -> (seek(file, offsets["wrap(Int)"]); write(file, 0xcc)), joinpath(folder, "code"); read = true, write = true)
            store = open_store(folder)
            @test compile(store)[2] == ["wrap(Int)"]
            close_store!(store)
            write(joinpath(folder, "code"), "")
            store = open_store(folder)
            @test length(compile(store)[2]) == 2
            close_store!(store)
        end
    end

    @testset "a block holds no address" begin
        compile(text) = Giulia.make_code_block(Giulia.with_target_machine(machine -> Giulia.compile_llvm_text(text, machine)))
        head = "define i64 @function(ptr %table, i64 %x) nounwind {\n"
        @test !isempty(compile(head * " %y = add i64 %x, 1\n ret i64 %y\n}"))
        for text in ("@value = external global i64\n" * head * " %y = load i64, ptr @value\n ret i64 %y\n}",
                     "declare i64 @other(i64)\n" * head * " %y = call i64 @other(i64 %x)\n %z = add i64 %y, 1\n ret i64 %z\n}",
                     "@value = internal global i64 1\n" * head * " %y = atomicrmw add ptr @value, i64 %x monotonic\n ret i64 %y\n}",
                     "@value = external global i64\n@table = internal constant [2 x ptr] [ptr @value, ptr null]\n" * head *
                     " %e = getelementptr ptr, ptr @table, i64 %x\n %a = load ptr, ptr %e\n %y = ptrtoint ptr %a to i64\n ret i64 %y\n}")
            @test_throws Giulia.CodeBlockException compile(text)
        end
        @test_throws Giulia.LlvmException compile("no LLVM text")
        @test_throws Giulia.LlvmException compile(head * " ret i64 %y\n}")
    end

    @testset "large structs and long chains of if" begin
        fields = join(" x$i::Int\n y$i::Bool\n" for i in 1:40)
        chain(count, value) = join((i == 1 ? " if" : " elseif") * " x == $i\n  return $(value(i))\n" for i in 1:count) * " end\n"
        text = """
            struct Large
            $fields
            end
            struct Two
             first::Large
             second::Large
            end
            function make_constant()
             return Large($(join(("$(i * 1000), $(isodd(i))" for i in 1:40), ", ")))
            end
            function make_zero()
             return Large($(join(("0, false" for i in 1:40), ", ")))
            end
            function swap(x::Two)
             return Two(x.second, Large($(join(("x.first.x$i + $i, x.first.y$i" for i in 1:40), ", "))))
            end
            function choose(x::Int)
            $(chain(30, i -> i * i * 7919))
             return 0 - x
            end
            function choose_call(x::Int)
            $(chain(30, i -> "choose(x + $i) * $i"))
             return 0 - x
            end
            function make_two(x::Int)
             return swap(Two(make_zero(), swap(Two(make_constant(), make_zero())).first))
            end
            """
        random = MersenneTwister(5)
        make_value(get_type, type) = type == "Int" ? rand(random, -3:40) : make_random_value(random, get_type, type)
        with_store(store -> compare_with_julia(store, make_program(text), make_value; call_count = 50))
    end

    @testset "structs without data" begin
        text = """
            struct Empty
            end
            struct Pair
             first::Empty
             second::Empty
            end
            struct Mixed
             empty::Pair
             value::Int
             last::Empty
            end
            function make_pair(x::Bool)
             return Pair(Empty(), Empty())
            end
            function ignore(x::Int)
             pair = make_pair(x < 3)
             return x
            end
            function pass(pair::Pair, x::Int)
             if x < 3
              return pair
             end
             return make_pair(true)
            end
            function mix(mixed::Mixed)
             return Mixed(pass(mixed.empty, mixed.value), ignore(mixed.value) + 1, Empty())
            end
            """
        random = MersenneTwister(7)
        with_store(store -> compare_with_julia(store, make_program(text), (get_type, type) -> make_random_value(random, get_type, type)))
    end

    @testset "random programs give the results of Julia" begin
        with_store(store -> compare_random_programs(store, MersenneTwister(6), 20))
    end
end
