# gen.jl <seed> <count> <file>: random sets of methods with unions of types, and the method that stock Julia selects for each call
using Random
const START = """
abstract type Shape end

abstract type Round <: Shape end

struct Circle <: Round
    size::Int
end

struct Ball <: Round
    size::Int
end

struct Square <: Shape
    size::Int
end

struct Box{T}
    value::T
end

function hide(value)::Any
    return value
end

"""
const NAMES = ["Circle", "Ball", "Square", "Shape", "Round", "Int", "String", "Bool", "Integer", "Nothing", "Float64", "Box{Int}", "Number"]
const PLAIN = ["Int", "String", "Nothing", "Circle", "Shape", "Round", "Integer", "Any", "Bool", "Square", "Box{Int}", "Box", "Number"]
const VALUES = ["Circle(1)", "Ball(1)", "Square(1)", "1", "\"a\"", "nothing", "true", "1.5", "Box{Int}(1)", "Circle", "Ball", "Square", "Shape", "Round", "Int", "String", "Bool", "Integer", "Nothing", "Box{Int}", "Box", "Number", "Union{Circle,Square}", "Union{Int,String}"]
pick(rng, list) = list[rand(rng, 1:length(list))]
union_of(rng, make, count) = "Union{" * join(unique([make(rng) for _ in 1:count]), ",") * "}"
name(rng) = pick(rng, NAMES)
function type_form(rng)
    r = rand(rng)
    r < 0.30 && return "Type{$(name(rng))}"
    r < 0.55 && return "Type{<:$(name(rng))}"
    r < 0.80 && return "Type{<:$(union_of(rng, name, 2))}"
    r < 0.88 && return "DataType"
    r < 0.95 && return "Type"
    return "Type{$(union_of(rng, name, 2))}"
end
part(rng) = rand(rng) < 0.6 ? type_form(rng) : pick(rng, PLAIN)
function parameter(rng)
    r = rand(rng)
    r < 0.45 && return union_of(rng, part, rand(rng, 2:3))
    r < 0.75 && return type_form(rng)
    return pick(rng, PLAIN)
end
function make_method(rng, index, arity)
    types = [parameter(rng) for _ in 1:arity]; tail = ""
    if rand(rng) < 0.25
        place = rand(rng, 1:arity); types[place] = pick(rng, ["Type{T}", "T", "Union{Nothing,Type{T}}", "Union{String,Type{T}}"]); bound = pick(rng, ["", "<:Shape", "<:Round", "<:Union{Round,Int}", "<:Integer"])
        arity == 2 && rand(rng) < 0.4 && (types[3 - place] = pick(rng, ["T", "Type{T}", "Type{<:T}"]))
        tail = " where {T$bound}"
    end
    return "function pick($(join(("x$i::$t" for (i, t) in enumerate(types)), ", ")))::Int$tail\n    return $index\nend\n"
end
function make_program(rng)
    arity = rand(rng) < 0.7 ? 1 : 2
    methods_text = [make_method(rng, i, arity) for i in 1:rand(rng, 2:4)]
    space = Module(); include_string(space, START)
    for (i, text) in enumerate(methods_text)
        before = i == 1 ? 0 : length(methods(getglobal(space, :pick)))
        try
            include_string(space, text)
        catch
            return nothing
        end
        Base.invokelatest(() -> length(methods(getglobal(space, :pick)))) == before + 1 || return nothing
    end
    tests = String[]; expected = String[]
    for k in 1:12
        arguments = [pick(rng, VALUES) for _ in 1:arity]
        winner = try
            string(Base.invokelatest(() -> Core.eval(space, Meta.parse("pick($(join(arguments, ", ")))"))))
        catch exception
            exception isa MethodError || return nothing
            occursin("is ambiguous", Base.invokelatest(sprint, showerror, exception)) ? "ambiguous" : "none"
        end
        shown = [rand(rng) < 0.35 ? "hide($a)" : a for a in arguments]
        push!(tests, "function test_$k()::Bool\n    return pick($(join(shown, ", "))) == $(winner in ("none", "ambiguous") ? 99 : winner)\nend\n")
        push!(expected, "$k $winner pick($(join(shown, ", ")))")
    end
    return join([methods_text; tests], "\n"), expected
end
seed, count, path = parse(Int, ARGS[1]), parse(Int, ARGS[2]), ARGS[3]
rng = Xoshiro(seed); made = 0
open(path, "w") do io
    println(io, START, "\n%%START")
    while made < count
        result = redirect_stderr(() -> make_program(rng), devnull)
        result === nothing && continue
        global made += 1
        println(io, result[1], "\n%%EXPECT\n", join(result[2], "\n"), "\n%%END")
    end
end
