# A look at the branch `type-of-an-open-tuple` 211f8ff4d, before its land: a file of `giulia build` makes the exact types of tuples that only the run knows. The output is compared with stock Julia.
#
#   julia --project test/runtests.jl test/adversarial/ExecutableWithOpenTuple.jl

load_helpers("NewServerUse", "InstanceUse", "ExecutableComparison")

const TYPE_PROGRAM = """
    struct Box{T}
        value::T
    end
    mutable struct Cache{K,V}
        keys::Vector{K}
        values::Vector{V}
    end
    struct Dot
        x::Int
    end
    struct Holder
        size::Int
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
    function read_value(word::String)::Any
        if word == "pair"
            return (1, word)
        elseif word == "names"
            return (name = word, count = 2)
        elseif word == "nested"
            return ((1, 2.5), (a = nothing,))
        elseif word == "empty"
            return ()
        elseif word == "dot"
            return Dot(3)
        elseif word == "holder"
            return Holder(4)
        end
        return ncodeunits(word)
    end
    function read_size(value)::String
        try
            return string(value.size)
        catch exception
            if exception isa FieldError
                return string(exception.type, " ", exception.field)
            end
            return "another"
        end
    end
    function make_often(value, count::Int)::Any
        kept = Any[]
        for index in 1:count
            push!(kept, make_box((value, index)))
        end
        return kept[count]
    end
    function main(words::Vector{String})::Int
        for word in words
            value = read_value(word)
            println(typeof(value))
            println(typeof(make_box(value)), " ", make_box(value))
            println(typeof(make_box((word, value))), " ", typeof((value, value)))
            println(typeof(Any[value]), " ", typeof([value]), " ", typeof((left = value,)))
            cache = start_cache(value, (value, 1))
            println(typeof(cache), " ", add!(cache, value, (value, 2)), " ", add!(cache, "no", (value, 2)), " ", length(cache.keys))
            println(read_size(value))
            println(typeof(make_often(value, 20000)))
            println(typeof(value) === typeof(read_value(word)), " ", typeof(value) <: Tuple, " ", read_value(word) isa typeof(value))
        end
        return 0
    end
    """

@testset "an executable makes the types of tuples that only the run knows" begin
    words = ["pair", "names", "nested", "empty", "dot", "holder", "other", "pair"]
    program_module = Module()
    Core.eval(program_module, Meta.parseall(TYPE_PROGRAM))
    path, file = mktemp()
    redirect_stdout(() -> Base.invokelatest(program_module.main, words), file)
    close(file)
    # Julia writes the module of a type of the program, and Giulia has no modules.
    expected = replace(read(path, String), r"(Main\.)?(var\"[^\"]*\"|anonymous)\." => "", "$program_module." => "")
    mktempdir() do folder
        with_new_server(joinpath(folder, "store"); seed = 5) do send
            code, answer = send("set", "main", "--from", "1", "--whole"; input = "# group main.gl\n\n" * TYPE_PROGRAM)
            @test code == 0 && contains(answer, "\"errors\": []")
            for level in ("0", "2")
                path = joinpath(folder, "types$level")
                code, answer = send("build", "main", "main(Vector{String})", path, "--safety", level)
                @test code == 0
                code == 0 || (println(answer); continue)
                @test run_executable(path, words...) == (0, expected, "")
            end
        end
    end
end
