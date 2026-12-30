# Random edits that add, change and remove methods with default values, keywords and rest arguments, beside calls with a list. After each edit, the server in Julia and the server in Giulia must
# give the same answer, also the same callers of each changed method. This part of an answer was the place of fault 154.
#
#   julia --project test/runtests.jl test/adversarial/CallersOfBothServers.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

using Random

const CALLER_METHODS = [
    "draw(Int, Vararg{Any})" => "function draw(x::Int, others...; size = 1)\n    return size + length(others)\nend",
    "draw(Int, Vararg{Any})" => "function draw(x::Int, others...)\n    return length(others)\nend",
    "draw(String)" => "function draw(text::String = \"a\")\n    return 0\nend",
    "draw(String)" => "function draw(text::String = \"a\"; size = 2)\n    return size\nend",
    "draw(Vararg{String})" => "function draw(texts::String...)\n    return length(texts)\nend",
    "draw(Any, Any)" => "function draw(x, y = 3; size = 4)\n    return size\nend",
    "draw(Any, Any)" => "function draw(x, y = 3)\n    return other\nend",
    "Crate{Int}(Vararg{Any})" => "function Crate{Int}(items...; size = 2)\n    return Crate(size, length(items))\nend",
    "Crate{Int}(Vararg{Any})" => "function Crate{Int}(items...)\n    return Crate(0, length(items))\nend",
    "Crate{String}(Int)" => "function Crate{String}(count::Int = 3)\n    return Crate(\"a\", count)\nend"]

const CALLER_USES = """
    struct Crate{T}
        value::T
        count::Int
    end

    function draw(x::Symbol)
        return 9
    end

    function draw_list(items)
        return draw(items...; size = 7)
    end

    function draw_plain(items)
        return draw(items...)
    end

    function draw_open(items, size)
        return draw(items...; size = size)
    end

    function draw_none()
        return draw()
    end

    function make_list(items)
        return Crate{Int}(items...)
    end

    function make_key(items)
        return Crate{Int}(items...; size = 5)
    end

    function make_text(items)
        return Crate{String}(items...)
    end

    function test_list()
        return draw_list([1, 2]) == 8
    end

    function test_plain()
        return draw_plain((1, 2)) == 1
    end

    function test_make()
        return make_list([1, 2, 3]).count == 3
    end
    """

@testset "both servers name the same callers, seed $seed" for seed in 1:4
    random = MersenneTwister(seed)
    with_both_servers() do ask
        ask("set", "--all"; input = CALLER_USES)
        present = Set{String}()
        for step in 1:14
            (slot, text) = rand(random, CALLER_METHODS)
            if slot in present && rand(random, Bool)
                ask("delete", slot, "--all")
                delete!(present, slot)
            else
                ask("set", "--all"; input = text)
                push!(present, slot)
            end
        end
    end
end
