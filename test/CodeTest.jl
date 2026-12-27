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
        # The second compile can not help here, because no text of the function itself needs the section.
        @test_throws "the machine code needs the section .data.rel.ro" compile("@value = external global i64\n@table = internal constant [2 x ptr] [ptr @value, ptr null]\n" * head *
            " %e = getelementptr ptr, ptr @table, i64 %x\n %a = load ptr, ptr %e\n %y = ptrtoint ptr %a to i64\n ret i64 %y\n}")
        @test_throws Giulia.LlvmException compile("no LLVM text")
        @test_throws Giulia.LlvmException compile(head * " ret i64 %y\n}")
    end

    # LLVM makes a table from a switch whose branches give constants. The numbers from 1 to 8 have a text each, and `other` is the end of the last branch.
    @testset "a function whose table would hold addresses is compiled a second time, without tables" begin
        function make_switch(numbers, other, values = number -> "getelementptr (i8, ptr @t$number, i64 8)"; type = "ptr")
            constants = join("@t$number = private unnamed_addr constant { i64, i64, [2 x i8] } { i64 5, i64 1, [2 x i8] c\"$number\\00\" }, align 8\n" for number in 1:8)
            ends = other === nothing ? "" : ", [ $(last(other)), %last ]"
            return constants * "define $type @function(ptr %table, i64 %x) #0 {\nstart:\n switch i64 %x, label %last [ $(join("i64 $number, label %b$number " for number in numbers))]\n" *
                   join("b$number:\n br label %end\n" for number in numbers) * "last:\n $(other === nothing ? "unreachable" : first(other) * "\n br label %end")\nend:\n" *
                   " %y = phi $type $(join(("[ $(values(number)), %b$number ]" for number in numbers), ", "))$ends\n ret $type %y\n}\n"
        end
        with_call = (" %call = load ptr, ptr %table\n %other = call ptr %call(ptr %table, i64 %x)", "%other")
        with_read = (" %other = load ptr, ptr %table", "%other")
        without_five = setdiff(1:8, 5)
        Giulia.with_target_machine() do machine
            needs_second(text) = Giulia.has_changed_section(Giulia.compile_object(text, machine, nothing))
            # One number has no text, or the last branch and the table share one read.
            for text in (make_switch(without_five, with_call), make_switch(without_five, nothing), make_switch(1:8, with_read), make_switch(without_five, with_read))
                @test needs_second(text) && !isempty(Giulia.compile_stored_block(text, machine))
                @test Giulia.compile_stored_block(text, machine) == Giulia.compile_stored_block(text, machine)
            end
            # A table of distances and a table of numbers stay.
            for text in (make_switch(1:8, with_call), make_switch(1:8, ("", "0"), number -> 100 - number^2; type = "i64"))
                @test !needs_second(text)
                @test Giulia.make_code_block(Giulia.compile_llvm_text(text, machine)) != Giulia.make_code_block(Giulia.compile_object(text, machine, nothing; can_have_tables = false))
            end
        end
    end
end
