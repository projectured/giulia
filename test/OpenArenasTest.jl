# The memories of a run in C, without a program: `OpenArenas.c` runs random blocks with arenas and compares all values with what it knows about them after each step.

load_helpers("StepProcess")

const ARENA_SETTINGS = ["the usual searches" => (), "each page moves" => ("GIULIA_MOVE_ALL" => "1",), "each third write that can join joins" => ("GIULIA_JOIN_EACH" => "3",),
                        "a search after each 40 values" => ("GIULIA_SEARCH_EACH" => "40",),
                        "3 threads and a search at each check" => ("GIULIA_SEARCH_THREADS" => "3", "GIULIA_SEARCH_EACH_CHECKS" => "1"), "no arenas" => ("GIULIA_ARENAS" => "0",)]

@testset "random blocks with arenas keep all values" begin
    mktempdir() do folder
        path = build_test_process(folder, "OpenArenas", ("Machine.c", "Samples.c", "ProfileRun.c"))
        runs = asyncmap([(seed, setting) for seed in 1:8 for setting in ARENA_SETTINGS]; ntasks = 4) do (seed, (name, setting))
            output, errors = IOBuffer(), IOBuffer()
            process = run(pipeline(ignorestatus(addenv(`$path hold $seed 100`, "GIULIA_CHECK_MEMORY" => "1", setting...)); stdout = output, stderr = errors))
            (; seed, name, is_good = success(process), output = String(take!(output)), errors = String(take!(errors)))
        end
        @testset "seed $(result.seed), $(result.name)" for result in runs
            @test result.is_good
            @test result.errors == ""
            counts = match(r"^100 programs, (\d+) steps, (\d+) arenas, (\d+) joined, (\d+) results, (\d+) exceptions$"m, result.output)
            @test counts !== nothing && (result.name == "no arenas") == (counts[3] == "0")
        end
    end
end
