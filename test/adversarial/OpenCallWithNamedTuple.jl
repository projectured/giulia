# Fault 316: an open call takes a method with a tuple with names whose part is an abstract type. `@NamedTuple{a::Dot}` is not below `@NamedTuple{a::Kind{T}} where {T}`, because the types in braces must be equal. Stock Julia throws a
# `MethodError`.
#
#   find(y::Int, x::@NamedTuple{a::Kind{T}}) where {T} = y;  find(hide(1), (a = Dot(1),))
#
#   julia --project test/runtests.jl test/adversarial/OpenCallWithNamedTuple.jl

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const NAMED_START = """
    abstract type Kind{A} end
    struct Dot <: Kind{Int}
        size::Int
    end
    abstract type Shape end
    struct Line <: Shape
        size::Int
    end
    struct Box{A}
        value::A
    end
    function hide(value)::Any
        return value
    end
    """

# The type of the second argument, and a value for it.
const NAMED_ARGUMENTS = ["@NamedTuple{a::Kind{T}}" => "(a = Dot(1),)", "@NamedTuple{a::Kind{Int}}" => "(a = Dot(1),)", "@NamedTuple{a::Kind}" => "(a = Dot(1),)", "@NamedTuple{a::Shape}" => "(a = Line(1),)", "@NamedTuple{a::T}" => "(a = Dot(1),)", "@NamedTuple{a::Real}" => "(a = 1,)",
                         "@NamedTuple{a::Kind{T}, b::T}" => "(a = Dot(1), b = 1)", "@NamedTuple{a::Vector{T}}" => "(a = [1],)", "@NamedTuple{a::Vector{Kind{T}}}" => "(a = [Dot(1)],)", "Tuple{Kind{T},Int}" => "(Dot(1), 1)", "Tuple{@NamedTuple{a::Kind{T}},Int}" => "((a = Dot(1),), 1)",
                         "Vector{Kind{T}}" => "[Dot(1)]", "Box{Kind{T}}" => "Box(Dot(1))", "Box{@NamedTuple{a::Kind{T}}}" => "Box((a = Dot(1),))", "Vector{@NamedTuple{a::Kind{T}}}" => "[(a = Dot(1),)]", "Union{Nothing,@NamedTuple{a::Kind{T}}}" => "(a = Dot(1),)", "@NamedTuple{a::Box{T}}" => "(a = Box(1),)", "@NamedTuple{a::Box{Kind{T}}}" => "(a = Box(Dot(1)),)"]

@testset "an open call with a tuple with names" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    texts, names = String[], String[]
    for (index, (type, value)) in enumerate(NAMED_ARGUMENTS), (kind, call) in enumerate(["find_$index(1, $value)", "find_$index(hide(1), $value)", "find_$index(1, hide($value))", "find_$index(hide(1), hide($value))"])
        kind == 1 && push!(texts, "function find_$index(y::Int, x::$type)::Int$(contains(type, r"\bT\b") ? " where {T}" : "")\n return y\nend\n")
        push!(texts, "function use_$(index)_$kind()::String\n return string($call)\nend\nfunction try_$(index)_$kind(text::String)::String\n try\n  return use_$(index)_$kind()\n catch exception\n  exception isa MethodError && return \"MethodError\"\n  return \"another exception\"\n end\nend\n")
        push!(names, "$(index)_$kind")
    end
    text = NAMED_START * join(texts)
    refused = Set{String}()
    for (slot, line, message) in find_errors(ask_about(text))
        println(report, "error\t", slot, " line ", line, "\t", first(split(message, '\n')))
        found = match(r"^(?:use|try)_(\d+_\d)\(", slot)
        found === nothing ? foreach(kind -> push!(refused, "$(match(r"^find_(\d+)\(", slot)[1])_$kind"), 1:4) : push!(refused, found[1])
    end
    bad_methods = [index for index in eachindex(NAMED_ARGUMENTS) if all(kind -> "$(index)_$kind" in refused, 1:4)]
    is_taken(part) = !any(found -> found[1] in refused || parse(Int, split(found[1], '_')[1]) in bad_methods, eachmatch(r"^function (?:use|try)_(\d+_\d)\("m, part)) && !any(index -> startswith(part, "function find_$index("), bad_methods)
    taken = filter(name -> !(name in refused), names)
    differences = find_differences(NAMED_START * join(filter(is_taken, texts)), ["try_$name" => "" for name in taken])
    for ((slot, _), expected, result) in differences
        index, kind = parse.(Int, split(chopprefix(slot, "try_"), '_'))
        println(report, "DIFFERENT\t", NAMED_ARGUMENTS[index], " call ", kind, "\tJulia: ", expected, "\tGiulia: ", result.outcome, " ", first(split(result.text, '\n')))
    end
    println(report, length(taken) - length(differences), " same of ", length(names))
    report === devnull || close(report)
    @test filter(difference -> !contains(last(difference).text, "not in the language yet"), differences) == []
end
