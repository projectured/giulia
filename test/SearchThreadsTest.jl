# A search for free memory on many threads gives the same memory as one on one thread, and no two threads use one place of the memory without an order.
# `SearchThreads.c` makes the random values. The language programs of `compare_memory_settings` run with helpers too.

load_helpers("StepProcess")

"Run a program with a number of threads for each search, and return whether it ended with the exit code 0, its output, and its errors."
function run_search_program(command, thread_count, settings...)
    output, errors = IOBuffer(), IOBuffer()
    process = run(pipeline(ignorestatus(addenv(command, "GIULIA_SEARCH_THREADS" => string(thread_count), settings...)); stdout = output, stderr = errors))
    return (; is_good = success(process), output = String(take!(output)), errors = String(take!(errors)))
end

@testset "a search on many threads" begin
    mktempdir() do folder
        # `SearchThreads.c` contains `Machine.c`. The two other files need the code of the server.
        path, races_path = asyncmap((("search", ``), ("races", `-g -fsanitize=thread`))) do (name, more)
            build_test_process(folder, "SearchThreads", ("Machine.c", "Samples.c", "ProfileRun.c"); more, path = joinpath(folder, name))
        end

        @testset "the places of the values do not depend on the number of the threads" begin
            for seed in 1:3, move_all in ("1", nothing)
                results = [run_search_program(`$path random $seed 100`, thread_count, "GIULIA_MOVE_ALL" => move_all) for thread_count in (1, 2, 3, 8)]
                @test all(result -> result.is_good && isempty(result.errors), results)
                @test startswith(first(results).output, "100 graphs, ")
                @test allequal(result.output for result in results)
            end
        end

        @testset "no two threads use one place without an order" begin
            # The check for data races needs the usual addresses, so the program starts without random ones.
            for (seed, thread_count) in ((4, 2), (5, 8))
                result = run_search_program(`setarch -R $races_path random $seed 60`, thread_count)
                @test result.is_good
                @test result.errors == ""
            end
        end

        @testset "a search has as many threads as free processors, also when the free processors become fewer or more" begin
            result = run_search_program(`$path processors 8,3,1,8 14`, 8, "GIULIA_SEARCH_EACH" => nothing, "GIULIA_SEARCH_EACH_CHECKS" => nothing)
            @test result.is_good
            shared, both, lists... = split(result.output, '\n'; keepempty = false)
            @test shared == "after a step on 2 threads that share a processor: 1"
            if endswith(both, "no such step")
                @test_skip "this computer is too busy for two threads with a processor for each"
            else
                @test both == "after a step on 2 threads with a processor for each: 3"
            end
            @test lists == ["8 free: 8 8 8 8 8 8 8 8 8 8 8 8 8 8", "3 free: 8 3 4 3 4 3 4 3 4 3 4 3 4 3", "1 free: 4 1 1 1 1 1 1 1 1 2 1 1 1 1", "8 free: 1 1 1 1 2 3 4 5 6 7 8 8 8 8"]
        end

        @testset "a wrong number of threads is an error" begin
            for wrong in ("0", "65", "-1", "8x", "many")
                result = run_search_program(`$path random 1 1`, wrong)
                @test !result.is_good
                @test contains(result.errors, "GIULIA_SEARCH_THREADS is not a number from 1 to 64")
            end
            @test run_search_program(`$path random 1 1`, "").is_good
            @test run_search_program(`$path random 1 1`, 64).is_good
        end
    end
end
