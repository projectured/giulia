# Checks that each small program of the measure writes the same number in Giulia and in stock Julia, with a few small counts of rounds. The compiler
# is a program of the measure too, but its build and its run in stock Julia cost 6 % of the budget of the tests, so the exact run of the measures
# checks its number (`measure_programs` of `run-measures.jl`).

load_helpers("MeasurePrograms")

const CHECKED_COUNTS = [0, 1, 3]

@testset "the programs of the measure" begin
    mktempdir() do folder
        programs = filter(program -> !program.is_compiler, MEASURE_PROGRAMS)
        paths = build_measure_programs(folder, programs)
        calls = [(program, count) for program in programs for count in CHECKED_COUNTS]
        expected = readlines(make_julia_command(calls))
        @test length(expected) == length(calls)
        for (index, (program, count)) in enumerate(calls)
            @testset "$(program.file) with $count rounds" begin
                @test readchomp(make_giulia_command(paths[program.file], program, count)) == get(expected, index, "")
            end
        end
    end
end
