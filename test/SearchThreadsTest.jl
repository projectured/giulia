# A search for free memory on many threads gives the same memory as one on one thread, and no two threads use one place of the memory without an order.
# `SearchThreads.c` makes the random values. The language programs of `compare_memory_settings` run with helpers too.

"Compile `SearchThreads.c` with the run process into a folder, and return the path of the program."
function build_search_program(folder, name, options...)
    runtime = joinpath(dirname(@__DIR__), "runtime")
    # `SearchThreads.c` contains `Machine.c`. The others have a `main` of their own, or need the code of the server.
    sources = filter(name -> endswith(name, ".c") && !(name in ("Main.c", "ExecutableMain.c", "Machine.c", "Samples.c", "ProfileRun.c")), readdir(runtime))
    common = `-std=c11 -D_GNU_SOURCE -O2 -g -ffp-contract=off -DRUNTIME_VERSION='"test"' $(collect(String, options))`
    objects = asyncmap([joinpath(@__DIR__, "SearchThreads.c"); joinpath.(runtime, sources)]) do path
        object = joinpath(folder, "$name-$(basename(path)).o")
        run(`cc $common -ffunction-sections -fdata-sections -c $path -o $object`)
        object
    end
    path = joinpath(folder, name)
    run(`cc $common -Wl,--gc-sections -o $path $objects`)
    return path
end

"Run a program with a number of threads for each search, and return whether it ended with the exit code 0, its output, and its errors."
function run_search_program(command, thread_count, settings...)
    output, errors = IOBuffer(), IOBuffer()
    process = run(pipeline(ignorestatus(addenv(command, "GIULIA_SEARCH_THREADS" => string(thread_count), settings...)); stdout = output, stderr = errors))
    return (; is_good = success(process), output = String(take!(output)), errors = String(take!(errors)))
end

@testset "a search on many threads" begin
    mktempdir() do folder
        path, races_path = fetch.([Threads.@spawn(build_search_program(folder, "search")), Threads.@spawn(build_search_program(folder, "races", "-fsanitize=thread"))])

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
