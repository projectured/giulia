# Fault 261: a dictionary gets a value that does not fit its type. Stock Julia throws a `MethodError` of `convert`, which `catch` takes. Giulia ends the whole run in some cases, so `catch` and `finally` do not run:
#
#   entries = Dict{Int,Vector{Int}}();  entries[1] = (1, 2)
#   Giulia   the run stops: the result of make_item(Vector, Any) is Vector{Int}, value gives Tuple{Int,Int}
#   Julia    MethodError
#
# The text of the program must know the type of the value: a tuple, a pair or a list. A value of the type `Any` gives the `MethodError` in Giulia too. `setindex!` in library/library/dictionary.gl calls
# `make_item(dictionary.values, value)`, whose result has the type `V`. The fault is old: `main` f18521cf3 has it.
#
#   julia --project test/runtests.jl test/adversarial/DictionaryValueWithOtherType.jl

include("programs/PlacePrograms.jl")

const VALUE_PROGRAM = """
    function put_value(name::String)
        if name == "a tuple into lists"
            entries = Dict{Int,Vector{Int}}()
            entries[1] = (1, 2)
        elseif name == "a pair into tuples"
            pairs = Dict{Int,Tuple{Int,Int}}()
            pairs[1] = 1 => 2
        elseif name == "a list into functions"
            functions = Dict{Int,Function}()
            functions[1] = [1, 2]
        elseif name == "a tuple with get!"
            texts = Dict{Int,Vector{Int}}()
            get!(texts, 1, (1, 2))
        elseif name == "an open value"
            lists = Dict{Int,Vector{Int}}()
            lists[1] = hide((1, 2))
        elseif name == "a value that fits"
            numbers = Dict{Int,Vector{Int}}()
            numbers[1] = [1, 2]
        end
        return nothing
    end
    function try_value(name::String)::String
        try
            put_value(name)
            return "put"
        catch exception
            exception isa MethodError && return "MethodError"
            return "another exception"
        end
    end
    """

@testset "a dictionary gets a value of another type" begin
    names = ["a tuple into lists", "a pair into tuples", "a list into functions", "a tuple with get!", "an open value", "a value that fits"]
    @test find_differences(PLACE_START * VALUE_PROGRAM, ["try_value" => name for name in names]; known_text = PLACE_LIBRARY) == []
end
