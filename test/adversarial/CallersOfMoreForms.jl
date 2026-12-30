# As CallersOfBothServers.jl, with callers that change, functions that call each other, default values that call a function, methods with a type parameter, inner functions, structs with
# their made constructors, new names of functions, and the question `uses`. Both servers must give the same answer.
#
#   julia --project test/runtests.jl test/adversarial/CallersOfMoreForms.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

using Random

const MORE_METHODS = [
    "draw(Int, Vararg{Any})" => "function draw(x::Int, others...; size = 1)\n    return size + length(others)\nend",
    "draw(Int, Vararg{Any})" => "function draw(x::Int, others...)\n    return length(others)\nend",
    "draw(String)" => "function draw(text::String = \"a\")\n    return 0\nend",
    "draw(String)" => "function draw(text::String = \"a\"; size = count_it(2))\n    return size\nend",
    "draw(Any, Any)" => "function draw(x, y = 3; size = 4)\n    return size\nend",
    "draw(Any, Any)" => "function draw(x, y = count_it(x))\n    return y\nend",
    "draw(Vector{T}) where {T}" => "function draw(items::Vector{T}, size::Int = 5) where {T}\n    return size + length(items)\nend",
    "count_it(Any)" => "function count_it(x)\n    return 1\nend",
    "count_it(Any)" => "function count_it(x, y = 2; size = 0)\n    return y + size\nend",
    "count_it(Int)" => "function count_it(x::Int = 4)\n    return paint(x)\nend",
    "paint(Any)" => "function paint(x; size = 3)\n    return size\nend",
    "paint(Any)" => "function paint(x)\n    return draw(x, x)\nend",
    "paint(Int)" => "function paint(x::Int = 2, others...)\n    return x\nend",
    "Crate{Int}(Vararg{Any})" => "function Crate{Int}(items...; size = 2)\n    return Crate(size, length(items))\nend",
    "Crate{Int}(Vararg{Any})" => "function Crate{Int}(items...)\n    return Crate(0, length(items))\nend",
    "Crate{String}(Int)" => "function Crate{String}(count::Int = 3)\n    return Crate(\"a\", count)\nend",
    "Crate(Symbol)" => "function Crate(name::Symbol, count::Int = count_it(1))\n    return Crate(name, count, 1)\nend",
    "draw_list(Any)" => "function draw_list(items)\n    return draw(items...; size = 7)\nend",
    "draw_list(Any)" => "function draw_list(items, size = 7)\n    return draw(items...)\nend",
    "draw_list(Any)" => "function draw_list(items; size = 7)\n    return draw(items..., 1; size = size)\nend",
    "draw_all(Any)" => "function draw_all(items)\n    return map(x -> draw(x), items)\nend",
    "draw_all(Any)" => "function draw_all(items)\n    action = (x, y = 1) -> count_it(x, y)\n    return action(items) + action(items, 2)\nend",
    "make(Any)" => "function make(items)\n    return (Crate{Int}(items...), Crate{String}(items...), paint())\nend",
    "make(Any)" => "function make(items)\n    return Crate{Int}(items...; size = count_it())\nend"]

const MORE_USES = """
    struct Crate{T}
        value::T
        count::Int
    end

    function draw(x::Symbol)
        return 9
    end

    function count_it(x::Symbol)
        return 8
    end

    function paint(x::Symbol)
        return 7
    end

    function draw_list(items::Symbol)
        return draw(items)
    end

    function draw_open(items, size)
        return draw(items...; size = size)
    end

    function draw_none()
        return draw() + count_it() + paint()
    end

    function make_key(items)
        return Crate{Int}(items...; size = 5)
    end

    function test_list()
        return draw_open([1, 2], 7) == 8
    end

    function test_symbols()
        return draw(:a) + count_it(:a) + paint(:a) + draw_list(:a) == 33
    end
    """

@testset "both servers give the same answers, seed $seed" for seed in 1:14
    random = MersenneTwister(seed)
    with_both_servers() do ask
        ask("set", "--all"; input = MORE_USES)
        present = Set{String}()
        names = Dict("draw" => "draw", "count_it" => "count_it", "paint" => "paint")
        rename_words(text) = reduce((t, name) -> replace(t, Regex("\\b$name\\b") => names[name]), collect(keys(names)); init = text)
        for step in 1:16
            (slot, text) = rand(random, MORE_METHODS)
            kind = rand(random, 1:12)
            if kind <= 4 && !isempty(present)
                slot = rand(random, sort!(collect(present)))
                ask("delete", rename_words(slot), "--all")
                delete!(present, slot)
            elseif kind == 5
                name = rand(random, sort!(collect(keys(names))))
                new_name = names[name] == name ? "$(name)_new" : name
                ask("rename", names[name], new_name, "--all")
                names[name] = new_name
            elseif kind == 6
                ask("uses", names[rand(random, sort!(collect(keys(names))))])
            else
                ask("set", "--all"; input = rename_words(text))
                push!(present, slot)
            end
            haskey(ENV, "STEPS_FOLDER") && open(io -> println(io, "step $step kind $kind: ", kind == 5 ? names : slot, "\n", kind > 6 ? rename_words(text) : ""), joinpath(ENV["STEPS_FOLDER"], "$seed.txt"), "a")
        end
    end
end
