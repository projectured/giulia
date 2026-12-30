# A look at the branch `type-of-an-open-tuple` and at the joined branch `editor-build-speed`, before their land. An instance keeps tuples, and structs whose types come from a tuple that only the run knows, while the
# program gets new methods for these types and while a `collect` runs. Stock Julia gives each answer.
#
#   julia --project test/runtests.jl test/adversarial/InstanceWithOpenTuple.jl

load_helpers("NewServerUse", "InstanceUse")

const INSTANCE_PROGRAM = """
    struct Small
        size::Int
    end
    struct Box{T}
        value::T
    end
    mutable struct Cache{K,V}
        keys::Vector{K}
        values::Vector{V}
    end
    function hide(value::Any)::Any
        return value
    end
    function make_box(value::T) where {T}
        return Box{T}(value)
    end
    function start_cache(key::K, value::V) where {K,V}
        return Cache{K,V}(K[key], V[value])
    end
    function add!(cache::Cache{K,V}, key, value)::Bool where {K,V}
        if key isa K && value isa V
            push!(cache.keys, key)
            push!(cache.values, value)
            return true
        end
        return false
    end
    function name_kind(value)::String
        return "another"
    end
    # An instance makes only types that a code of its run names, so its first request calls this function.
    function list_types()::Vector{Any}
        return Any[Box{Tuple{Int,String}}, Box{Tuple{Int,Int}}, Box{@NamedTuple{a::Int, b::Small}}, Box{Tuple{Small,Tuple{Int,Int}}}, Box{Tuple{}}, Cache{Tuple{Int,Small},Tuple{Int}}, Tuple{Int,Small}, Tuple{Int}, Tuple{Int,String}]
    end
    function name_kinds(values::Vector{Any})::String
        text = ""
        for value in values
            text = string(text, name_kind(value), ";")
        end
        return text
    end
    """

const KEPT_VALUES = ["types = list_types()", "x = hide(1)", "small = hide(Small(3))", "pair = hide((x, \"a\"))", "box = make_box(pair)", "names = hide((a = x, b = small))", "cache = start_cache((x, small), (x,))", "tuple_type = typeof((x, small))",
                     "boxes = Any[box, make_box((x, x)), make_box(names), make_box((small, (x, 1))), make_box(()), pair, 5]"]

const INSTANCE_REQUESTS = ["typeof(pair) === Tuple{Int,String}", "typeof(box) === Box{Tuple{Int,String}}", "typeof(box) === typeof(make_box((2, \"b\")))", "string(typeof(cache))", "tuple_type === typeof((2, Small(4)))", "tuple_type === Tuple{Int,Small}",
                           "add!(cache, (hide(2), Small(1)), (x,))", "add!(cache, (hide(\"a\"), Small(1)), (x,))", "length(cache.keys)", "cache.keys[end] isa tuple_type", "string(typeof(boxes[3]))", "string(typeof(boxes[4]))", "typeof(boxes[5]) === Box{Tuple{}}",
                           "name_kind(box)", "name_kinds(boxes)", "pair == (1, \"a\")", "names == (a = 1, b = Small(3))", "string(boxes)", "hash(pair) == hash((1, \"a\"))", "(x, small) isa tuple_type"]

const INSTANCE_STEPS = ["a method for a tuple in braces" => "function name_kind(value::Box{Tuple{Int,String}})::String\n    return \"number and text\"\nend\n", "collect" => "",
                        "a method with type parameters for the parts" => "function name_kind(value::Box{Tuple{A,B}})::String where {A,B}\n    return \"a pair in braces\"\nend\n",
                        "a method for the names" => "function name_kind(value::Box{@NamedTuple{a::A, b::Small}})::String where {A}\n    return \"names\"\nend\n",
                        "a method for the tuple" => "function name_kind(value::Tuple)::String\n    return string(typeof(value))\nend\n", "collect" => "",
                        "another struct with the tuple" => "struct Pocket\n    place::Tuple{Int,Any}\nend\n", "a changed method" => "function name_kind(value)::String\n    return string(\"another \", typeof(value))\nend\n"]

@testset "an instance keeps tuples while its program changes" begin
    program_module = Module(:Program)
    Core.eval(program_module, Meta.parseall(INSTANCE_PROGRAM))
    find_expected(request) = replace(repr(Core.eval(program_module, Meta.parse(request))), r"(Main\.)?Program\." => "")
    foreach(request -> Core.eval(program_module, Meta.parse(request)), KEPT_VALUES)
    mktempdir() do folder
        with_new_server(joinpath(folder, "store"); seed = 9) do send
            code, answer = send("set", "main"; input = INSTANCE_PROGRAM)
            @test code == 0 && contains(answer, "\"errors\": []")
            @test first(send("start", "main", "worker")) == 0
            for request in KEPT_VALUES
                code, answer = send("evaluate", "worker", request)
                @test code == 0
                code == 0 || println(request, ": ", answer)
            end
            function ask_all(step)
                found = []
                for request in INSTANCE_REQUESTS
                    answer = ask_json(send, "evaluate", "worker", request)
                    given = (answer["code"], get(answer, "value", get(answer, "message", answer)))
                    expected = (0, find_expected(request))
                    given == expected || push!(found, (step, request, given, expected))
                end
                return found
            end
            @test ask_all("start") == []
            for (step, text) in INSTANCE_STEPS
                if step == "collect"
                    @test first(send("collect")) == 0
                else
                    code, answer = send("set", "main"; input = text)
                    @test code == 0 && contains(answer, "\"errors\": []")
                    code, answer = send("update", "worker")
                    @test code == 0
                    code == 0 || println(step, ": ", answer)
                    Core.eval(program_module, Meta.parseall(text))
                end
                @test ask_all(step) == []
            end
        end
    end
end
