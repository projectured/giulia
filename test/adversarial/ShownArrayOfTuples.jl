# The answer of `evaluate` shows the parts of a tuple in a `Vector{Tuple}` with a wrong text: `Tuple[(1, 0)]` for `Tuple[(true, false)]`. The value is right, and
# `repr` gives the right text. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ShownArrayOfTuples.jl
#
# `show_tuple` of `runtime/Print.c` takes the exact type of each part as known. The type of the elements says only `Tuple`, so nothing is known about the parts. For
# `Tuple{Vararg{Bool}}` it is the other way around: the type says that each part is a `Bool`, and Julia shows `1`.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

# The same definitions in Giulia and in Julia.
const LISTS = """
    function list_any()
        return Tuple[(true, false), (1.5f0, 1), (Any[true], [1.5f0])]
    end

    function list_known()
        return Tuple{Vararg{Bool}}[(true, false)]
    end

    function list_first()
        return Tuple{Bool,Vararg}[(true, true)]
    end
    """

@testset "evaluate shows an array of tuples of each length as Julia does" begin
    julia = Module()
    Base.include_string(julia, LISTS)
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main"; input = LISTS)
            @test code == 0
            code, _ = send("start", "main", "worker")
            @test code == 0
            for name in ("list_any", "list_known", "list_first")
                _, answer = send("evaluate", "worker", "$name()")
                expected = repr(Base.invokelatest(getproperty(julia, Symbol(name))))
                @test contains(answer, "\"value\": \"$expected\"")
            end
        end
    end
end
