# The machine code of a program in the store. The comparison `code` of the folder `comparison` compares the results of the code with stock Julia.

load_helpers("Example", "MachineCode", "NamedProgram", "StoreUse")

@testset "machine code" begin
    @testset "a call marks each function that ran" begin
        with_store() do store
            set_definitions!(store, "main", EXAMPLE)
            program = get_named_program(store, "main")
            functions = [slot for (slot, definition) in program.definitions if definition isa FunctionDefinition]
            running, compiled = start_program(store, program, functions)
            @test Set(compiled) == Set(functions)
            @test call_function(running, "test_advance()", "Bool", Bool)
            @test take_marks!(running) == Set(["test_advance()", "advance(State)", "wrap(Int)"])
            @test call_function(running, "test_wrap()", "Bool", Bool)
            @test take_marks!(running) == Set(["test_wrap()", "wrap(Int)"])
            @test take_marks!(running) == Set()
            stop_program(running)
            running, compiled = start_program(store, program, functions)
            @test isempty(compiled)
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
            @test_throws ErrorException compile(text)
        end
        @test_throws Giulia.LlvmException compile("no LLVM text")
        @test_throws Giulia.LlvmException compile(head * " ret i64 %y\n}")
    end
end
