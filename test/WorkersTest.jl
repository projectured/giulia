# The test command: a file that ends in a bad way gives a result with its name, and no process stays. The limits of one file, and the count of
# its instructions.

include(joinpath(@__DIR__, "TestFiles.jl"))

# Each file starts a process that does not end alone, and writes the number of its group.
const START_OF_FILE = """
    run(`sleep 1000`; wait = false)
    write(@__FILE__() * ".group", string(getpid()))
    """

const TRIED_FILES = Dict(
    "Good.jl" => """
        load_helpers("Example")
        @testset "the example" begin
            @test contains(EXAMPLE, "wrap")
            println("nobody reads this line")
            @test_skip "this machine has no screen"
        end
        """,
    "Failing.jl" => """
        give_error(x) = error("the number \$x")
        @testset "numbers" begin
            @test 1 + 1 == 3
            @testset "number \$index" for index in 1:2
                @test index == 1 || give_error(index)
            end
        end
        """,
    "Ending.jl" => """
        @testset "an end" begin
            @test true
            exit(0)
        end
        """,
    # The loop never gives its thread to another task. It waits in C, so the count of its instructions does not depend on the time. A signal
    # ends the wait early.
    "Endless.jl" => """
        wait_in_c() = (while true; @ccall(usleep(10_000::Cuint)::Cint); end)
        @testset "a loop" begin
            wait_in_c()
        end
        """,
    "Waiting.jl" => """
        wait_for_nothing() = wait(Condition())
        @testset "a wait" begin
            println("before the wait")
            wait_for_nothing()
        end
        """,
    "Crashing.jl" => """
        @testset "a crash" begin
            unsafe_store!(Ptr{Int}(8), 1)
        end
        """,
    # A program that guards the memory of the machine ends a process with SIGTERM. Julia then runs the actions of `atexit`, and that of the test file ends the process with an exit code.
    "Stopped.jl" => """
        @testset "a signal" begin
            @ccall(kill(getpid()::Cint, 15::Cint)::Cint)
            sleep(1000)
        end
        """,
    "Filling.jl" => """
        @testset "memory" begin
            values = Any[]
            while true
                push!(values, fill(1, 10^6)), sleep(0.001)
            end
        end
        """,
    # The first process uses the memory of the test, as a program that starts (`CLONE_VM` and `SIGCHLD`). Then three copies share the memory until one of them
    # writes it. So the memory counts one time, and the file is under its limit.
    "Copying.jl" => """
        @testset "copies" begin
            values = fill(1, 4 * 10^7)
            if is_same_memory(getpid(), getpid())
                stack = zeros(UInt8, 2^16)
                GC.@preserve stack begin
                    @test @ccall(clone(cglobal(:sleep)::Ptr{Cvoid}, (pointer(stack) + 2^16)::Ptr{Cvoid}, 0x111::Cint, Ptr{Cvoid}(2)::Ptr{Cvoid})::Cint) > 0
                    sleep(2.1)
                end
            else
                @test_skip "this system can not compare the memory of two processes"
            end
            for _ in 1:3
                @ccall(fork()::Cint) == 0 && @ccall(pause()::Cint)
            end
            sleep(2)
            @test sum(values) == 4 * 10^7
        end
        """)

const ENDLESS_FILES = ["Endless.jl", "Waiting.jl"]

"The start of what the command must print for each file, without the times."
const EXPECTED_ANSWERS = Dict(
    "Good.jl" => "2 checks\n  skipped: the example: this machine has no screen",
    "Failing.jl" => """
        failed
          numbers: Failing.jl:5
            Expression: 1 + 1 == 3
             Evaluated: 2 == 3
          numbers, number 2: Failing.jl:7
            Test threw exception
            Expression: index == 1 || give_error(index)
            the number 2
            in give_error(x::Int64) at Failing.jl:3""",
    "Ending.jl" => "failed\n  in the test: an end\n  the test file ended its process",
    "Endless.jl" => "over the limit of 8 s\n  in the test: a loop\n  at: Endless.jl:3",
    # A thread that has nothing to do can stay on the calls of the task that waits. Then the signal shows only the line that waits, and else the list of the
    # tasks also shows the lines of the calls around it.
    "Waiting.jl" => r"over the limit of 8 s\n  in the test: a wait\n  at: Waiting\.jl:3(, Waiting\.jl:6, Waiting\.jl:4)?\nbefore the wait",
    "Crashing.jl" => "ended with the signal 11\n  in the test: a crash\n  at: Crashing.jl:3",
    "Stopped.jl" => "$ENDED_BY_GUARD\n  the file ran again, because the try 1 $ENDED_BY_GUARD\n  the file ran again, because the try 2 $ENDED_BY_GUARD\n  in the test: a signal",
    "Filling.jl" => "over the limit of 700 MB of memory\n  in the test: memory",
    "Copying.jl" => "2 checks")

make_test_command(arguments...) = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) $(joinpath(@__DIR__, "runtests.jl")) $arguments`

"Whether no process of a group runs, at the latest after some seconds."
has_no_process(group) = timedwait(() -> @ccall(kill((-group)::Cint, 0::Cint)::Cint) == -1, 10.0; pollint = 0.02) == :ok
read_group(path) = parse(Int, read(path * ".group", String))

@testset "the test command" begin
    @testset "a file that ends in a bad way gives a result, and no process stays" begin
        mktempdir() do folder
            paths = [joinpath(folder, name) for name in sort!(collect(keys(TRIED_FILES)))]
            foreach(path -> write(path, START_OF_FILE * TRIED_FILES[basename(path)]), paths)
            # The start of a process takes some seconds on a full machine, so only the files that never end have a short time.
            groups = [filter(path -> (basename(path) in ENDLESS_FILES) == is_endless, paths) => limit for (is_endless, limit) in (true => 8, false => 60)]
            answer = join(asyncmap(((group, limit),) -> read(ignorestatus(make_test_command("--processes", 5, "--limit", limit, "--memory", 700, group...)), String), groups))
            answers = Dict(found[1] => rstrip(found[2] * found[3]) for found in eachmatch(r"^(\w+\.jl) +(.*?) +[\d.]+ s(?: +\d+ % of the limit)?$(.*?)(?=^\w+\.jl |^\d)"ms, answer))
            @testset "$name" for name in basename.(paths)
                @test startswith(get(answers, name, answer), EXPECTED_ANSWERS[name])
            end
            # A machine that can not count shows no instructions.
            @test contains(answer, r"^2 of 2 files did not pass, 0 checks, [\d.]+ s(, [\d,]+ G instructions)?$"m) && contains(answer, r"^5 of 7 files did not pass, 7 checks, [\d.]+ s(, [\d,]+ G instructions)?$"m)
            @test all(path -> has_no_process(read_group(path)), paths)
        end
    end

    @testset "the end of the command is the end of its processes" begin
        mktempdir() do folder
            path = joinpath(folder, "Waiting.jl")
            write(path, START_OF_FILE * TRIED_FILES["Waiting.jl"])
            command = run(pipeline(make_test_command(path); stdout = devnull); wait = false)
            @test timedwait(() -> isfile(path * ".group") && filesize(path * ".group") > 0, 60.0) == :ok
            kill(command, Base.SIGKILL)
            @test has_no_process(read_group(path))
        end
    end

    @testset "a process that ended because the memory was full gets another try" begin
        mktempdir() do folder
            run_try(signal, count) = run_job(Job("try", `sh -c "echo x >> $folder/$signal-$count; test \$(wc -l < $folder/$signal-$count) -gt $count || kill -$signal \$\$"`); time_limit = 5, memory_limit = 2^30)
            @testset "signal $signal" for (signal, fault) in (9 => ENDED_BY_SYSTEM, 15 => ENDED_BY_GUARD)
                @test [(result.fault, result.old_faults) for result in run_try.(signal, [1, 2, 3])] == [("", [fault]), ("", [fault, fault]), (fault, [fault, fault])]
            end
            # Another signal, and an end by the runner itself, say something about the job.
            @test [(result.fault, result.old_faults) for result in [run_try(11, 1), run_job(Job("long", `sleep 1000`); time_limit = 1, memory_limit = 2^30)]] ==
                  [("ended with the signal 11", []), ("over the limit of 1 s", [])]
        end
    end

    @testset "the signal that a process printed is its fault, also when it does not end or has an exit code" begin
        run_script(script) = run_job(Job("signal", `sh -c $script`); time_limit = 60, memory_limit = 2^30).fault
        @test run_script("echo \"[\$\$] signal 11 (1): Segmentation fault\"; sleep 1000") == run_script("echo \"[\$\$] signal 11 (1): Segmentation fault\"; exit 1") == "ended with the signal 11"
        @test run_script("echo \"[1] signal 11 (1): Segmentation fault\"; exit 1") == "failed"
    end

    @testset "no temporary file of a job stays" begin
        # The shell prints its folder first, and makes a file and a folder that nobody can write into.
        run_try(end_of_job, time_limit = 60) = run_job(Job("files", `sh -c "echo \$TMPDIR; echo x > \$TMPDIR/file; mkdir -m 0 \$TMPDIR/locked; $end_of_job"`); time_limit, memory_limit = 2^30)
        results = [run_try("exit 0"), run_try("exit 1"), run_try("kill -9 \$\$"), run_try("sleep 1000", 2)]
        @test [result.fault for result in results] == ["", "failed", ENDED_BY_SYSTEM, "over the limit of 2 s"]
        folders = [rstrip(result.output) for result in results]
        @test allunique(folders) && all(folder -> dirname(folder) == PLACE_OF_FOLDERS && contains(basename(folder), NAME_OF_FOLDER) && !ispath(folder), folders)
    end

    @testset "the next process removes the folder of a process that a signal ended" begin
        script = "include($(repr(joinpath(@__DIR__, "ProcessFolder.jl")))); println(make_process_folder()); sleep(1000)"
        process = open(`$(make_julia_command()) -e $script`)
        folder = readline(process)
        write(joinpath(folder, "file"), "x")
        # The process runs, so its folder stays. A folder with the number of a process that runs and another start time belongs to a process that ended.
        # Nobody can say this of a folder of another namespace.
        old_folder, other_folder = [mktempdir(PLACE_OF_FOLDERS; prefix = "giulia-$namespace-$(getpid())-1-") for namespace in (get_process_namespace(), 1)]
        remove_left_folders()
        @test isfile(joinpath(folder, "file")) && !ispath(old_folder) && isdir(other_folder) && remove_folder(other_folder)
        kill(process, Base.SIGKILL)
        wait(process)
        own_folder = make_process_folder()
        @test !ispath(folder) && isdir(own_folder) && remove_folder(own_folder)
    end

    @testset "a crash in a job waits for no report of the system" begin
        limits = run_job(Job("limits", `sh -c "grep 'Max core file size' /proc/self/limits"`); time_limit = 60, memory_limit = 2^30).output
        # A process can not raise the limit when its highest one is 0.
        soft, hard = split(limits)[5:6]
        @test soft == (hard == "0" ? "0" : "1")
    end

    @testset "a piece of work that ends its process has a fault, and another process does the pieces after it" begin
        mktempdir() do folder
            path = joinpath(folder, "pieces.jl")
            write(path, """
                include($(repr(joinpath(@__DIR__, "Workers.jl"))))
                # The command looks at the memory of a process after 0.1 s, and later on a full machine, so no process ends before that.
                sleep(0.5)
                for piece in ARGS
                    println("this is ", piece)
                    piece == "2" && unsafe_store!(Ptr{Int}(8), 1)
                    piece == "4" && sleep(1000)
                    piece == "6" && exit(0)
                    # The last two need more than the limit together, and the start of the process has the other half of it.
                    piece in ("7", "8") && sleep(4.1)
                    print_result(piece, "the text of \$piece")
                end
                """)
            results = PieceResult[]
            process_results = run_pieces(result -> push!(results, result), pieces -> `$(make_julia_command()) $path $pieces`, 1:8; process_count = 2, piece_count = 4, time_limit = 8, memory_limit = 2^30)
            # The pieces 2 and 6 end their processes, so another process does the pieces after each of them.
            @test length(process_results) == 4 && all(result -> isempty(result.old_faults) && result.memory > 0, process_results)
            sort!(results; by = result -> result.name)
            @test [result.name for result in results] == string.(1:8)
            @test [(result.name, result.fault) for result in results if !isempty(result.fault)] ==
                  [("2", "ended with the signal 11"), ("4", "over the limit of 8 s"), ("6", "the process ended before the piece")]
            @test all(result -> result.text == (isempty(result.fault) ? "the text of $(result.name)" : ""), results)
            @test [split(result.output, '\n'; keepempty = false)[1] for result in results] == ["this is $piece" for piece in 1:8]
        end
    end

    @testset "at the end of the time, only the pieces that ended have a result" begin
        # The piece 3 does not end. The pieces 4 to 6 did not start.
        script = """for piece; do [ \$piece = 3 ] && sleep 1000; echo "$(RESULT_MARK)\$piece: the text of \$piece"; done"""
        results = PieceResult[]
        seconds = @elapsed process_results = run_pieces(result -> push!(results, result), pieces -> `sh -c $script sh $pieces`, 1:6; process_count = 1, piece_count = 4,
                                                        time_limit = 60, memory_limit = 2^30, end_time = time() + 3)
        @test [(result.name, result.text, result.fault) for result in results] == [("1", "the text of 1", ""), ("2", "the text of 2", "")]
        @test [result.fault for result in process_results] == [ENDED_BY_TIME] && seconds < 30
    end

    @testset "the parts of the files have each file one time" begin
        @test select_part(["a", "b", "c", "d", "e"], "2/3") == ["b", "e"] && select_part(TEST_FILES, "1/1") == TEST_FILES
        parts = [choose_files(String[], "$number/3") for number in 1:3]
        @test sort!(reduce(vcat, parts)) == sort(TEST_FILES)
        # Each part with one of these files makes the store.
        store_files = filter(uses_prepared_store, TEST_FILES)
        @test issetequal(store_files, ["TestProgramTest", "ReaderProgramTest", "ProgramEditTest", "ProgramEditComparisonTest", "ProgramEditAgentsTest", "ProgramChangeTest", "ProgramQuestionTest", "ReachedErrorTest", "FirstCallTest", "MadeTypeChangeTest", "FieldNameChangeTest", "ClosureChangeTest", "StructChangeTest", "ProgramBuildTest", "ProgramBranchTest", "ChangeItselfTest", "RunCodeTest", "RunCodeStoreTest", "ServerProgramTest", "ServerEditProgramTest", "ServerGitProgramTest", "ServerSaveProgramTest",
                                         "ServerStoreProgramTest", "ServerInstanceProgramTest", "ServerExecutableProgramTest"]) && count(part -> !isempty(intersect(store_files, part)), parts) == 1
        # The other store has two files, and the file that checks its merge does not need it.
        @test issetequal(filter(uses_merge_store, TEST_FILES), ["RunCodeBuildTest", "NewValueTest"]) && !uses_prepared_store("RunCodeBuildTest") && !uses_prepared_store("NewValueTest")
        @test choose_files(["NamesTest", "TestProgramTest", "PrinterTest", "ReaderProgramTest"], "2/3") == ["TestProgramTest", "ReaderProgramTest"]
        # The part with the store has half as many of the other files as each other part, and three of them stand between two files with the store.
        counts = [count(!uses_prepared_store, part) for part in parts]
        @test maximum(counts) <= 2 * minimum(counts) + 2 && maximum(counts) >= 2 * minimum(counts) - 2
        @test put_apart(["store 1", "store 2"], string.(1:7)) == ["store 1", "1", "2", "3", "store 2", "4", "5", "6", "7"] && put_apart(["store 1", "store 2"], ["1"]) == ["store 1", "1", "store 2"]
    end

    @testset "a run without a name and a part leaves some files to GitHub" begin
        @test choose_files(String[], "") == LOCAL_FILES && issetequal([LOCAL_FILES; FILES_ONLY_ON_GITHUB], TEST_FILES)
        @test length(LOCAL_FILES) + length(FILES_ONLY_ON_GITHUB) == length(TEST_FILES)
        @test choose_files(["CloneTest", "NamesTest"], "") == ["CloneTest", "NamesTest"] && choose_files(["CloneTest", "NamesTest"], "2/2") == ["NamesTest"]
    end

    @testset "the command finds the files that use the server" begin
        uses_server(name) = loads_helper(get_test_path(name), "NewServerUse")
        # `CloneTest` and `InstanceComparisonTest` reach the helper through other helpers.
        @test all(uses_server, ["HolderTest", "CloneTest", "InstanceComparisonTest"]) && !any(uses_server, ["NamesTest", "StoreTest", "MergeTest"])
        @test !uses_server("no-file.jl")
        # The comparisons ask it for their helper files.
        @test uses_server(joinpath(@__DIR__, "ServerComparison.jl")) && !uses_server(joinpath(@__DIR__, "NumberComparison.jl"))
    end

    @testset "Julia keeps the machine code of the tests in a folder of the project" begin
        # The command that started this process gave it the folder.
        @test isfile(joinpath(ENV["JULIA_OBJCACHE_PATH"], "data.mdb"))
    end
    @testset "a file has a limit, and the sum of all files has none" begin
        make_result(name, instructions) = JobResult(make_test_job(name), "", String[], "", 1.0, 0, instructions, String[])
        @test format_share("NamesTest", INSTRUCTION_LIMIT) == format_share("CloneTest", INSTRUCTIONS_OF_FILES["CloneTest"]) == "100 % of the limit"
        @test format_share("NamesTest", INSTRUCTION_LIMIT ÷ 3) == "33 % of the limit" && keys(INSTRUCTIONS_OF_FILES) ⊆ TEST_FILES
        @test describe_sum([make_result("NamesTest", 3 * INSTRUCTION_LIMIT), make_result("CloneTest", 10^9)]) == ", 1,288 G instructions"
        @test describe_sum([make_result("NamesTest", 10^9), make_result("CloneTest", nothing)]) == ""
        # Only a larger limit of its own changes the limit of a file.
        @test make_test_job("CloneTest").own_instructions > INSTRUCTION_LIMIT && make_test_job("NamesTest").own_instructions == 0
        # The memory of a job of its own holds when it is over the limit of all jobs.
        @test run_job(Job("own", `sleep 0.5`; own_memory = 2^30); time_limit = 10, memory_limit = 1).fault == ""
        @test run_job(Job("common", `sleep 0.5`; own_memory = 1); time_limit = 10, memory_limit = 2).fault == "over the limit of 0 MB of memory"
        small = run_job(Job("small", `true`); time_limit = 10, memory_limit = 2^30, instruction_limit = 10^9)
        @test small.fault == ""
        # A machine that can not count checks no limit of instructions.
        if small.instructions !== nothing
            @test 0 < small.instructions < 10^9
            work = `$(make_julia_command()) -e "f() = (s = 0; for j in 1:4 * 10^8; s += j % 7; end; s); f()"`
            @test run_job(Job("large", work); time_limit = 60, memory_limit = 2^31, instruction_limit = 10^9).fault == "over the limit of 1 G instructions"
            @test run_job(Job("own", work; own_instructions = 10^12); time_limit = 60, memory_limit = 2^31, instruction_limit = 10^9).fault == ""
            # The first run of new code costs more, so a file over its limit runs one more time, and this run counts.
            mktempdir() do folder
                command = "echo x >> \$0; test \$(wc -l < \$0) -gt \$1 || exec \"\${@:2}\""
                run_try(name, count) = only(run_jobs(result -> nothing, [Job(name, `bash -c $command $folder/$name $count $(work.exec)`)]; time_limit = 60, memory_limit = 2^31, instruction_limit = 10^9))
                @test run_try("first", 1).fault == "" && countlines(joinpath(folder, "first")) == 2
                @test run_try("each", 9).fault == "over the limit of 1 G instructions" && countlines(joinpath(folder, "each")) == 2
            end
        end
    end

    @testset "a wrong option or file" begin
        read_errors(command) = (errors = IOBuffer(); run(pipeline(ignorestatus(command); stdout = devnull, stderr = errors)); String(take!(errors)))
        ask(arguments...) = read_errors(make_test_command(arguments...))
        @test ask("--limit", "x") == ask("--unknown", 1) == ask("--limit") ==
              "the options are --processes <number>, --limit <number>, --memory <number>, --part <text>, --results <text>\n"
        @test startswith(read_errors(`$(make_julia_command()) $(joinpath(@__DIR__, "run-comparisons.jl")) unknown 1`), "say a kind, and the number of its rounds or `--night`. Without both, it is the short comparison. The kinds are again, agent-texts, agents, ")
        answer = ask("NoTest")
        @test startswith(answer, "there is no test file NoTest. The test files are ") && contains(answer, ", WorkersTest, ")
    end
end
