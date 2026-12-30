# Checks a list of small programs and runs them against stock Julia. It is no test of its own: it writes one line for each program that has an error, that ends differently, or that is the same.
#
#   LIST=list_convert_programs LOOK=convert.tsv PART=120 SHARE=3 julia --project test/runtests.jl --processes 1 --memory 3500 --limit 2400 test/adversarial/programs/RunPrograms.jl
#
# LIST is the function that gives the list: `list_place_programs`, `list_type_programs`, `list_convert_programs` or `list_closure_programs`. LOOK is the file for the lines. SHARE=3 runs each third program, and it asks for the errors of all.
# WANTED is a file with the numbers of the programs, for a part of the list. PART is the number of programs in one question: 480 programs with own methods of `convert` need more than 3.5 GB.

include("PlacePrograms.jl")
include("TypePrograms.jl")
include("ConvertPrograms.jl")
include("ClosurePrograms.jl")
const LIST_START = PLACE_START * (ENV["LIST"] == "list_closure_programs" ? CLOSURE_START : "")
programs = getglobal(@__MODULE__, Symbol(ENV["LIST"]))()
const SHARE = parse(Int, get(ENV, "SHARE", "1"))
wanted = haskey(ENV, "WANTED") ? parse.(Int, split(read(ENV["WANTED"], String))) : collect(eachindex(programs))
file = open(ENV["LOOK"], "w")
line(text) = replace(first(string(text), 400), '\n' => ' ', '\t' => ' ')
function run_programs(indices)
    isempty(indices) && return
    call(index) = "function run_$index(text::String)\n try\n  return string(place_$index(1))\n catch exception\n  exception isa MethodError && return \"MethodError\"\n  exception isa TypeError && return \"TypeError\"\n  exception isa ArgumentError && return \"ArgumentError\"\n  return \"throws\"\n end\nend\n"
    try
        differences = find_differences(LIST_START * join(last.(programs[indices])) * join(call.(indices)), ["run_$index" => "a" for index in indices]; known_text = PLACE_LIBRARY)
        different = Dict(first(first(difference)) => difference for difference in differences)
        for index in indices
            found = get(different, "run_$index", nothing)
            println(file, index, "\t", first(programs[index]), "\t", found === nothing ? "same" : "different\t$(line(found[2]))\t$(line(string(found[3].outcome, " ", found[3].text)))")
        end
    catch exception
        if length(indices) == 1
            println(file, only(indices), "\t", first(programs[only(indices)]), "\tstopped\t", line(sprint(showerror, exception)))
        else
            half = length(indices) ÷ 2
            run_programs(indices[1:half])
            run_programs(indices[half+1:end])
        end
    end
    flush(file)
end
for part in Iterators.partition(wanted, parse(Int, get(ENV, "PART", "480")))
    errors = find_place_errors(programs[part]; start = PLACE_LIBRARY * LIST_START)
    for index in part
        haskey(errors, index) && println(file, index, "\t", first(programs[index]), "\trefused\t", line(errors[index]))
    end
    foreach(run_programs, Iterators.partition([index for index in part if !haskey(errors, index) && index % SHARE == 0], 60))
    GC.gc()
end
close(file)
@testset "run" begin
    @test true
end
