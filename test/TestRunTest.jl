load_helpers("Workers", "Example", "MachineCode", "NamedProgram", "OutputProgram", "StoreUse")

"Compile and run tests of the branch `main` after an edit, or all of them. Return the results by test, with names."
function run_branch_tests(store, text; tests = nothing, runtime_path = get_runtime_path(), options...)
    set_definitions!(store, "main", text)
    checked = get_checked_program(store, "main")
    names = make_shown_slots(checked, keys(checked.checks))
    chosen = filter(slot -> tests === nothing ? is_test(checked.program, slot) : names[slot] in tests, collect(keys(names)))
    return Dict(names[result.test] => (; result.outcome, result.signal, reason = Giulia.describe_run_fault(checked, result.fault),
                                         used_slots = Set(names[slot] for slot in result.used_slots))
                for result in compile_and_run_tests(runtime_path, store, checked, chosen; options...))
end

"Make a program that starts the run process after some commands of the shell."
function make_changed_runtime(folder, commands)
    path = joinpath(folder, "changed-runtime")
    write(path, "#!/bin/bash\n$commands\nexec $(get_runtime_path()) \"\$@\"\n")
    chmod(path, 0o700)
    return path
end

"The instructions of this process and of those that `action` starts and waits for, or `nothing` on a machine that can not count."
function count_work(action)
    counter = open_instruction_counter(getpid())
    action()
    return read_instruction_count!(counter)
end

get_outcomes(results) = Dict(test => result.outcome for (test, result) in results)

"A test that calls itself `depth` times. Each call waits for the next one, and LLVM can make no loop from it, so the stack grows."
make_deep_test(depth) = """
    function count_calls(x::Int)::Int
     if x == 0
      return 1
     end
     return 0 - count_calls(x - 1)
    end
    function test_deep()
     return count_calls($depth) < 2
    end
    """

@testset "the names of the types for the print need only their slots" begin
    # An explanation names the types of old data too, so a struct can be gone from the program.
    slots = ["type Box", "type Union{Box,Nothing}", "type Vector{Union{Box,Int}}", "f(Int)"]
    @test Giulia.find_type_names(Compiler.make_program(), slots) == Dict(slots[1] => "Box", slots[2] => "Union{Nothing, Box}", slots[3] => "Vector{Union{Box, Int64}}")
end

@testset "run process" begin
    @testset "the file stays when its sources are the same" begin
        mktempdir() do folder
            path = cp(get_runtime_path(), joinpath(folder, "giulia"))
            number = stat(path).inode
            @test build_runtime(path) == path && stat(path).inode == number
            # This C compiler gives the finished run process as each file, so nothing is compiled here. The next test compiles the sources.
            compiler = joinpath(mkdir(joinpath(folder, "compiler")), "cc")
            write(compiler, "#!/bin/sh\nwhile [ \"\$1\" != -o ]; do shift; done\nexec cp $(get_runtime_path()) \"\$2\"\n")
            chmod(compiler, 0o700)
            for other in ("#!/bin/sh\necho another version\n", "#!/bin/sh\nexit 1\n")
                replace_program(path, other)
                withenv(() -> build_runtime(path), "PATH" => "$(dirname(compiler)):$(ENV["PATH"])")
                @test readchomp(`$path runtime-version`) == Giulia.compute_runtime_version()
            end
        end
    end

    @testset "the help needs no server and no store" begin
        mktempdir() do folder
            # `set` reads its input, and the help of `set` does not.
            function ask(words...)
                output, errors = IOBuffer(), IOBuffer()
                process = run(pipeline(Cmd(`$(get_runtime_path()) $(collect(String, words))`; dir = folder, ignorestatus = true); stdin = devnull, stdout = output, stderr = errors))
                return process.exitcode, String(take!(output)), String(take!(errors))
            end
            general = Giulia.write_usage("giulia")
            @test ask() == (1, general, "")
            @test ask("help") == ask("--help") == ask("-h") == ask("help", "help") == ask("help", "giulia") == (0, general, "")
            for command in setdiff(keys(Giulia.HELP_PAGES), ["giulia"])
                @test ask("help", command) == ask(command, "--help") == ask(command, "-h") == (0, Giulia.write_usage(command), "")
            end
            code, text, errors = ask("help", "--all")
            @test (code, errors) == (0, "") && startswith(text, general) && all(page -> contains(text, page), values(Giulia.HELP_PAGES))
            @test ask("help", "tset") == ask("tset", "--help") == (1, "", "giulia: there is no command tset; 'giulia help' lists the commands\n")
            # At a later place, the word is a text of the command, which needs a server.
            @test ask("list", "main", "--help") == (100, "", "no server has this store open: No such file or directory\n")
            @test isempty(readdir(folder))
        end
    end

    @testset "two C compilers give one version, and a change of a source gives another one" begin
        mktempdir() do folder
            sources = cp(Giulia.RUNTIME_FOLDER, joinpath(folder, "sources"))
            path = joinpath(folder, "giulia")
            compiler = joinpath(mkdir(joinpath(folder, "compiler")), "cc")
            write(compiler, "#!/bin/sh\nexec $(Sys.which("cc")) \"\$@\" -O0\n")
            chmod(compiler, 0o700)
            function find_version()
                run(addenv(`sh $(joinpath(sources, "compile.sh")) $path`, "PATH" => "$(dirname(compiler)):$(ENV["PATH"])"))
                return readchomp(`$path runtime-version`)
            end
            @test find_version() == Giulia.compute_runtime_version()
            @test read(path) != read(get_runtime_path())
            open(file -> println(file, "// another version"), joinpath(sources, "Main.c"), "a")
            @test find_version() != Giulia.compute_runtime_version()
        end
    end

    @testset "each large table of the run process lies behind all small variables, so a process touches few pages for these" begin
        if Sys.which("objdump") === nothing
            @test_skip "objdump is not on this machine"
        else
            # A line of a variable has its place, its flags, its section, its size and its name.
            lines = [match(r"^[0-9a-f]+ .{7} (\S+)\t([0-9a-f]+) +(?:\.hidden )?(\S+)$", line) for line in eachline(`objdump -t $(get_runtime_path())`)]
            variables = [(; name = line[3], section = line[1], size = parse(Int, line[2]; base = 16)) for line in lines if line !== nothing]
            @test count(variable -> variable.section == ".bss", variables) > 100 && count(variable -> variable.section == ".lbss", variables) > 20
            unmarked = [variable.name for variable in variables if variable.section in (".data", ".bss") && variable.size >= 2000]
            isempty(unmarked) || @info "give each of these tables the mark LARGE_TABLE of runtime/Runtime.h" unmarked
            @test isempty(unmarked)
            # The section of the large tables has a place in memory and no bytes in the file.
            @test contains(read(`objdump -h $(get_runtime_path())`, String), r" \.lbss .*\n +ALLOC\n")
        end
    end

    @testset "the tests of the example, and the functions that ran for each" begin
        with_store() do store
            results = run_branch_tests(store, EXAMPLE)
            @test Dict(test => result.used_slots for (test, result) in results) == Dict(
                "test_make_state()" => Set(["test_make_state()", "make_state()"]),
                "test_wrap()" => Set(["test_wrap()", "wrap(Int)"]),
                "test_advance()" => Set(["test_advance()", "advance(State)", "wrap(Int)"]),
                "test_second_step()" => Set(["test_second_step()", "make_state()", "advance(State)", "wrap(Int)"]))
            @test all(==(Giulia.passed), values(get_outcomes(results)))
            results = run_branch_tests(store, replace(EXAMPLE, "< 100" => "< 5"))
            @test get_outcomes(results) == Dict("test_make_state()" => Giulia.passed, "test_wrap()" => Giulia.passed,
                                                "test_advance()" => Giulia.failed, "test_second_step()" => Giulia.passed)
            @test isempty(run_branch_tests(store, EXAMPLE; tests = String[]))
        end
    end

    @testset "each outcome, and the marks of a test that did not end" begin
        text = """
            function spin(x::Int)::Int
             return spin(x + 1)
            end
            function first(x::Int)::Int
             return second(x) + 1
            end
            function second(x::Int)::Int
             return first(x) + 1
            end
            function unused(x::Int)
             return x
            end
            function choose(x::Int)
             if x < 0
              return unused(x)
             end
             return x
            end
            function test_pass()
             return choose(1) == 1
            end
            function test_fail()
             return choose(1) == 2
            end
            function test_stack()
             return first(1) == 1
            end
            function test_time()
             return spin(choose(1)) == 1
            end
            """
        expected = Dict("test_pass()" => Giulia.passed, "test_fail()" => Giulia.failed, "test_stack()" => Giulia.stack_full, "test_time()" => Giulia.time_over)
        with_store() do store
            for copy_count in (1, 2, 64)
                results = run_branch_tests(store, text; time_limit = 0.1, copy_count)
                @test get_outcomes(results) == expected
                @test results["test_pass()"].used_slots == Set(["test_pass()", "choose(Int)"])
                @test results["test_stack()"].used_slots == Set(["test_stack()", "first(Int)", "second(Int)"])
                @test results["test_time()"].used_slots == Set(["test_time()", "choose(Int)", "spin(Int)"])
            end
            # No program of the language gives a signal, so this test puts a wrong instruction into the code.
            checked = get_checked_program(store, "main")
            slot = only(slot for (slot, name) in make_shown_slots(checked, keys(checked.checks)) if name == "choose(Int)")
            offsets, _ = compile_functions!(store, checked, [slot])
            open(file -> (seek(file, offsets[slot]); write(file, 0x0f, 0x0b)), store.code_path; read = true, write = true)
            result = run_branch_tests(store, text; tests = ["test_pass()"])["test_pass()"]
            @test (result.outcome, result.signal, result.used_slots) == (Giulia.crashed, 4, Set(["test_pass()"]))
        end
    end

    @testset "many tests, more than the copies" begin
        text = join("function test_$i()\n return $i * $i == $(i % 7 == 0 ? 0 : i * i)\nend\n" for i in 1:300)
        results = with_store(store -> run_branch_tests(store, text; copy_count = 5))
        @test length(results) == 300
        @test all(i -> results["test_$i()"].outcome == (i % 7 == 0 ? Giulia.failed : Giulia.passed), 1:300)
        @test all(i -> results["test_$i()"].used_slots == Set(["test_$i()"]), 1:300)
    end

    # A run that makes a type reads all types of the program first, and each test runs in a copy of the run process. The copies after the first such test have the types already.
    @testset "many tests that make a type read the types of the program one time" begin
        structs = join("struct Point$i\n    x::Int\nend\n" for i in 1:600)
        lists = join("function make_list_$k()::Vector{Any}\n    return Any[$(join(("Point$i($i)" for i in 100k-99:100k), ", "))]\nend\n" for k in 1:6)
        uses = "function count_points()\n    return $(join(("length(make_list_$k())" for k in 1:6), " + "))\nend\n"
        functions = "struct Wrap{T}\n    value::T\nend\nfunction wrap(value::T)::Any where {T}\n    return Wrap{T}(value)\nend\n@noinline function hide(value)::Any\n    return value\nend\n"
        make_tests(name, check) = join("function test_$(name)_$i()\n    hide($i) == 0 && count_points() == 0 && return false\n    return $check\nend\n" for i in 1:100)
        text = string(structs, lists, uses, functions, make_tests("wrap", "wrap(hide(1)) isa Wrap"), make_tests("hide", "hide(1) isa Int"))
        mktempdir() do folder
            with_store() do store
                request = joinpath(folder, "request")
                runtime_path = make_changed_runtime(folder, "cat > $request\nexec < $request")
                "The work of the run process for the first tests with a name."
                function count_tests(name, count)
                    results = run_branch_tests(store, text; tests = ["test_$(name)_$i()" for i in 1:count], runtime_path, copy_count = 1)
                    @test length(results) == count && all(result -> result.outcome == Giulia.passed, values(results))
                    command = pipeline(`$(get_runtime_path()) run-tests $(store.code_path) $folder`; stdin = request, stdout = devnull)
                    counts = [count_work(() -> run(command)) for _ in 1:3]
                    return nothing in counts ? nothing : minimum(counts)
                end
                one, many, one_other, many_others = [count_tests(name, count) for name in ("wrap", "hide") for count in (1, 100)]
                # A machine that can not count checks only the outcomes.
                @test one === nothing || many - many_others < 30 * (one - one_other)
            end
        end
    end

    @testset "the standard files of a test are empty, and what it writes there is not in the answer" begin
        with_store() do store
            tests = ["test_write()", "test_puts()", "test_read()", "test_plain()"]
            results = run_branch_tests(store, OUTPUT_PROGRAM; tests)
            @test get_outcomes(results) == Dict(test => Giulia.passed for test in tests)
            @test results["test_write()"].used_slots == Set(["test_write()", "compute_size(String)", "write_text(String)", "ccall((:write, LIBC))"])
        end
    end

    @testset "the machine does not change a result" begin
        with_store() do store
            is_passed(depth; options...) = run_branch_tests(store, make_deep_test(depth); tests = ["test_deep()"], options...)["test_deep()"].outcome == Giulia.passed
            low, high = 1, 8 << 20                        # each call needs more than one byte of the 8 MB
            while high - low > 1
                depth = (low + high) ÷ 2
                is_passed(depth) ? (low = depth) : (high = depth)
            end
            @test low > 100_000
            spin = "function spin(x::Int)::Int\n return spin(x + 1)\nend\nfunction test_spin()\n return spin(1) == 1\nend\n"
            for commands in ("ulimit -s 256", "ulimit -s unlimited", "export LARGE=\$(printf '%100000s')", "trap '' PROF SEGV CHLD")
                runtime_path = make_changed_runtime(dirname(store.code_path), commands)
                @test is_passed(low; runtime_path) && !is_passed(high; runtime_path)
                @test run_branch_tests(store, spin; runtime_path, time_limit = 0.05, tests = ["test_spin()"])["test_spin()"].outcome == Giulia.time_over
            end
        end
    end

    @testset "a busy machine does not use the time of a test" begin
        # 20 tests share one processor, so each one waits much longer than it runs. The speed of the machine decides how long the work takes, so the limit comes from the machine itself: it is a quarter of the
        # time that all tests need together, and one test needs a twentieth. Another program can make one run slower, so the shorter time of two runs counts. The time starts with the
        # run process, so the compile is not in it.
        text = "function add(x::Int)::Int\n if x < 2\n  return x\n end\n return add(x - 1) + add(x - 2)\nend\n" *
               join("function test_$i()\n return add(34) == 5702887\nend\n" for i in 1:20)
        with_store() do store
            start_path = joinpath(dirname(store.code_path), "start")
            runtime_path = make_changed_runtime(dirname(store.code_path), "taskset -pc 0 \$\$ > /dev/null\ndate +%s.%N > $start_path")
            function run_beside(time_limit)
                results = run_branch_tests(store, text; runtime_path, time_limit, copy_count = 20)
                return time() - parse(Float64, read(start_path, String)), values(get_outcomes(results))
            end
            time_limit = minimum(first(run_beside(20.0)) for _ in 1:2) / 4
            time_beside, outcomes = run_beside(time_limit)
            late = count(==(Giulia.time_over), outcomes)
            late == 0 || println("$late of 20 tests were over the limit of $time_limit s; together they needed $(4time_limit) s without it, and $time_beside s with it")
            @test all(==(Giulia.passed), outcomes)
            @test time_beside > 2time_limit
        end
    end

    @testset "a large frame can not jump over the end of the stack" begin
        # Each struct holds two of the one before it, so `Large9` has 8 kB. A page has 4 kB.
        structs = join(("struct Large$i\n first::$(i == 0 ? "Int" : "Large$(i - 1)")\n second::$(i == 0 ? "Int" : "Large$(i - 1)")\nend\n" for i in 0:9))
        text = structs * """
            function fill(x::Int)
             return $(foldl((value, i) -> "Large$i($value, $value)", 0:9; init = "x"))
            end
            function change(large::Large9, x::Int)
             return Large9(large.second, fill(x).first)
            end
            function descend(large::Large9, x::Int)::Int
             next = change(large, x)
             return descend(next, x + 1) + next$(".first"^10) + large$(".second"^10)
            end
            function descend_after(count::Int)::Int
             if count == 0
              return descend(fill(1), 1)
             end
             return descend_after(count - 1) + 1
            end
            """
        # The small calls before the large ones move the place where the stack becomes full.
        tests = join("function test_large_$i()\n return descend_after($(8i)) == 1\nend\n" for i in 1:100)
        results = with_store(store -> run_branch_tests(store, text * tests))
        @test count(result -> result.outcome == Giulia.stack_full, values(results)) == 100
        @test all(((test, result),) -> result.used_slots == Set([test, "descend_after(Int)", "fill(Int)", "change(Large9, Int)", "descend(Large9, Int)"]), results)
    end

    @testset "a test has a clock of its own, which jumps when no task can run" begin
        text = """
            function test_steps()
             start = time_ns()
             return time() == 1.767225600000001e9 && time_ns() - start == UInt64(2000)
            end
            function test_long_sleep()
             start = time()
             sleep(1.0e9)
             pause = time() - start
             return pause >= 1.0e9 && pause < 1.0e9 + 0.001
            end
            function test_loop()
             limit = time_ns() + UInt64(1000000)
             count = 0
             while time_ns() < limit
              count = count + 1
             end
             return count == 999
            end
            function test_order()
             log = Int[]
             for number in [300, 100, 200]
              @async begin
               sleep(number)
               push!(log, number)
              end
             end
             sleep(301)
             return log == [100, 200, 300]
            end
            function test_yields()
             is_done = false
             count = 0
             @async begin
              sleep(0.001)
              is_done = true
             end
             while !is_done
              yield()
              count = count + 1
             end
             return count == 1001
            end
            function test_no_end()
             sleep(1.0e12)
             return true
            end
            function test_system()
             declares(outside_effect)
             start = time_ns()
             sleep(0.01)
             return time() > 1.78e9 && time_ns() - start < UInt64(1000000000)
            end
            """
        outcomes = get_outcomes(with_store(store -> run_branch_tests(store, text)))
        @test outcomes == Dict([["test_$name()" => Giulia.passed for name in ("steps", "long_sleep", "loop", "order", "yields", "system")]; "test_no_end()" => Giulia.time_over])
    end

    @testset "each test starts with the random numbers of the seed 0" begin
        text = """
            function test_first()
             return rand() == 0.4056994708920292
            end
            function test_second()
             return rand() == 0.4056994708920292
            end
            function test_tasks()
             first = rand()
             second = fetch(@async rand())::Float64
             Random.seed!(0)
             return rand() == first && fetch(@async rand())::Float64 == second
            end
            function test_system()
             declares(outside_effect)
             return rand() != 0.4056994708920292
            end
            """
        outcomes = get_outcomes(with_store(store -> run_branch_tests(store, text)))
        @test outcomes == Dict("test_$name()" => Giulia.passed for name in ("first", "second", "tasks", "system"))
    end

    @testset "a wrong request is an error, and not a result" begin
        with_store() do store
            run_branch_tests(store, EXAMPLE)
            run(numbers; path = store.code_path) = Giulia.run_process(`$(get_runtime_path()) run-tests $path /`, numbers)
            header = [2, 1, 1, 0, 1000, 1]
            # After the entries come the names of the types, here none, and then the tests.
            for (request, message) in ([header; 1; 0; 0] => "the request is not complete", [header; 3; 0; 0; 1] => "a slot is outside the table",
                                       [header; 1; 0; 1; 3; 0; 1] => "a name is outside the table", [header; 1; 0; 1; 1; 8] => "the request is not complete",
                                       [header; 1; 1 << 40; 0; 1] => "an offset is outside the code file", [header; 1; 0; 0; 2; 0] => "a test has no code",
                                       [2, 1, 1, 0, 0, 1] => "the request has no limit", [2, 1 << 62, 1, 0, 1000, 1] => "cannot get memory")
                @test_throws message run(request)
            end
            @test_throws "cannot open the code file: No such file or directory" run([header; 1; 0; 0; 1; 0]; path = "/none")
            killed = make_changed_runtime(dirname(store.code_path), "kill -9 \$\$")
            @test_throws "the run process stopped with the signal 9" run_branch_tests(store, EXAMPLE; runtime_path = killed)
        end
    end
end
