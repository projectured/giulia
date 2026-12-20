# Checks that each program of the measure writes the same number in Giulia and in stock Julia, with a few small counts of rounds. Stock Julia
# reads the source of the compiler for each call, which takes seconds, so the compiler runs one round only.

load_helpers("MeasurePrograms")

get_checked_counts(program) = program.is_compiler ? [1] : [0, 1, 3]

@testset "the programs of the measure" begin
    mktempdir() do folder
        paths = build_measure_programs(folder)
        calls = [(program, count) for program in MEASURE_PROGRAMS for count in get_checked_counts(program)]
        expected = readlines(make_julia_command(calls))
        @test length(expected) == length(calls)
        for (index, (program, count)) in enumerate(calls)
            @testset "$(program.file) with $count rounds" begin
                @test readchomp(make_giulia_command(paths[program.file], program, count)) == get(expected, index, "")
            end
        end
    end
end
