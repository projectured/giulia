# Fault 255: `deepcopy` of a tuple with names throws a `MethodError`. The library has a method of `deepcopy_internal` for `Tuple`, but none for `NamedTuple`, and a tuple with names is no `Tuple`.
#
#   deepcopy((a = 1, b = [2]))
#   Giulia   MethodError
#   Julia    (a = 1, b = [2]), with a list of its own
#
#   julia --project test/runtests.jl test/adversarial/DeepcopyOfNamedTuple.jl

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const COPY_PROGRAM = """
    struct Options
        names::Vector{String}
        limits::@NamedTuple{low::Int, high::Int}
    end
    function copy_tuple()::Int
        return deepcopy((1, 2))[2]
    end
    function copy_names()::Int
        return deepcopy((a = 1, b = 2)).b
    end
    # The copy has a list of its own.
    function copy_list()::Int
        first = (a = 1, b = [2])
        second = deepcopy(first)
        push!(second.b, 3)
        return length(first.b) * 10 + length(second.b)
    end
    function copy_in_list()::Int
        items = Any[(a = 1,), 2]
        return length(deepcopy(items))
    end
    function copy_in_struct()::Int
        return deepcopy(Options(["a"], (low = 1, high = 2))).limits.high
    end
    function get_answer(name::String)::String
        try
            name == "tuple" && return string(copy_tuple())
            name == "names" && return string(copy_names())
            name == "list" && return string(copy_list())
            name == "in a list" && return string(copy_in_list())
            return string(copy_in_struct())
        catch exception
            return "throws"
        end
    end
    """

const COPY_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "list.gl", "range.gl", "array.gl", "function.gl", "text.gl", "character.gl",
                                                   "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl", "conversion.gl", "deepcopy.gl", "eachsplit.gl", "task.gl", "pattern.gl", "match.gl"]), "\n") * "\n" * TEXT_FUNCTIONS

@testset "deepcopy of a tuple with names" begin
    @test find_differences(COPY_PROGRAM, ["get_answer" => name for name in ["tuple", "names", "list", "in a list", "in a struct"]]; known_text = COPY_LIBRARY) == []
end
