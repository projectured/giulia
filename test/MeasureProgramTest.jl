# Checks that each small program of the measure writes the same lines in Giulia and in stock Julia, with a few small counts of rounds, and that the version in C
# of a program writes them too. The compiler is a program of the measure too, but its build and its run in stock Julia cost half of the limit of a test file, so
# the exact run of the measures checks its number (`measure_programs` of `run-measures.jl`).

load_helpers("MeasurePrograms")

const CHECKED_COUNTS = [0, 1, 3]

"The first line that is not the expected one, with its place, or `nothing`. A program can write thousands of lines, so a fault shows only this one."
function find_other_line(lines, expected)
    index = findfirst(index -> get(lines, index, nothing) != get(expected, index, nothing), 1:max(length(lines), length(expected)))
    return index === nothing ? nothing : (index, get(lines, index, nothing), get(expected, index, nothing))
end

@testset "the programs of the measure" begin
    mktempdir() do folder
        programs = filter(program -> !program.is_compiler, MEASURE_PROGRAMS)
        paths = build_measure_programs(folder, programs)
        c_paths = Dict(program.file => build_c_version(folder, program) for program in programs if program.c_file !== nothing)
        calls = [(program, count) for program in programs for count in CHECKED_COUNTS]
        expected, place = readlines(make_julia_command(calls)), 0
        for (program, count) in calls
            @testset "$(program.file) with $count rounds" begin
                lines = readlines(make_giulia_command(paths[program.file], program, count))
                @test !isempty(lines)
                @test find_other_line(lines, expected[place+1:min(end, place + length(lines))]) === nothing
                haskey(c_paths, program.file) && @test find_other_line(readlines(`$(c_paths[program.file]) $count`), lines) === nothing
                place += length(lines)
            end
        end
        @test place == length(expected)
    end
end
