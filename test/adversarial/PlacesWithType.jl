# A place with a type takes each form that stock Julia runs, also when a method of `convert` for this type exists (fault 258):
#
#     push!(lists, maybe(1))                                      # `lists::Vector{Vector{String}}`, and `maybe` gives `Union{Nothing,Vector{String}}`
#     names[1], paths[1] = "a", hide("b")                         # `hide` gives `Any`
#     function get(value)::AbstractVector; return value; end
#
# The programs come from `programs/PlacePrograms.jl` and `programs/TypePrograms.jl`.

include("programs/PlacePrograms.jl")
include("programs/TypePrograms.jl")

const SINGLE_PLACES = ["field with a parameter", "field that changes", "element of a list", "element that changes", "push"]
const DOUBLE_PLACES = ["two elements", "two fields", "two parts of a value"]
const OPEN_SOURCES = ["maybe some", "maybe nothing", "variable some", "variable nothing"]

"Whether the check takes the program. A tuple with names does not change, and `choose` in the last two kinds of value can have two types."
function is_taken(name)
    type, place, source = split(name, " | ")
    startswith(type, "@NamedTuple") && return false
    return (place in SINGLE_PLACES && source in OPEN_SOURCES) || (place in DOUBLE_PLACES && !(source in ("one of two", "the other of two")))
end

const PLACE_PROGRAMS = list_place_programs()
const TAKEN = [index for (index, (name, text)) in enumerate(PLACE_PROGRAMS) if is_taken(name)]

@testset "the check takes a value that can fit" begin
    for indices in Iterators.partition(TAKEN, 500)
        errors = find_place_errors(PLACE_PROGRAMS[indices])
        @test [first(PLACE_PROGRAMS[index]) => errors[index] for index in sort!(collect(keys(errors)))] == []
        GC.gc()
    end
end

"The text of the result, or `throws`."
make_place_run(index) = "function run_$index(text::String)\n try\n  return string(place_$index(1))\n catch exception\n  return \"throws\"\n end\nend\n"

@testset "the run gives the result of Julia" begin
    # A value of an open type that needs a `convert` stays out, because the run does not change it.
    sample = [index for index in TAKEN if !endswith(first(PLACE_PROGRAMS[index]), "any other")][1:7:end]
    for indices in Iterators.partition(sample, 60)
        text = PLACE_START * join(last.(PLACE_PROGRAMS[indices])) * join(make_place_run.(indices))
        differences = find_differences(text, ["run_$index" => "a" for index in indices]; known_text = PLACE_LIBRARY)
        @test [first(PLACE_PROGRAMS[parse(Int, chopprefix(first(first(difference)), "run_"))]) => difference[2:3] for difference in differences] == []
    end
end

@testset "a place with the type `AbstractVector`" begin
    programs = list_type_programs()
    is_open(given, type, place) = type == "AbstractVector" && (place == "result" || given == "Any" && place in ("field", "field that changes", "field with a parameter", "push"))
    indices = [index for (index, (name, text)) in enumerate(programs) if is_open(split(name, " | ")...)]
    errors = find_place_errors(programs[indices])
    @test [first(programs[index]) => errors[index] for index in sort!(collect(keys(errors)))] == []
    taken = [index for index in indices if !haskey(errors, index)]
    if !isempty(taken)
        text = PLACE_START * join(last.(programs[taken])) * join(make_place_run.(taken))
        differences = find_differences(text, ["run_$index" => "a" for index in taken]; known_text = PLACE_LIBRARY)
        @test [first(programs[parse(Int, chopprefix(first(first(difference)), "run_"))]) => difference[2:3] for difference in differences] == []
    end
end
