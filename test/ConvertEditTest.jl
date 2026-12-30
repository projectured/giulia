# An edit adds a method of `convert` for a place that the program has already: a variable with a type.

load_helpers("NewServerUse", "ServerUse")

const OWN_PROGRAM = """
    struct Own
        size::Int
    end
    function hide(value)::Any
        return value
    end
    """

# The test asks for the facts of `change` before the edit, and the edit asks for them again, when the result type of the call of `convert` is not known yet.
@testset "a new method of `convert` fills a variable with a type: $type from $source" for (type, head, call) in [
        ("Own", "change(value)", "change"), ("T", "change(::Type{T}, value) where {T}", "change of Own"), ("Union{Nothing,Own}", "change(value)", "change"),
        ("Union{Nothing,T}", "change(::Type{T}, value) where {T}", "change of Own")], (source, value, size) in [("Int", "3", "size"), ("String", "\"abc\"", "ncodeunits(size)")]
    with_both_servers() do ask
        arguments = call == "change" ? value : "Own, $value"
        program = "$(OWN_PROGRAM)function $head\n    result::$type = value\n    return result\nend\nfunction test_change()\n    return change($arguments).size == 3\nend\n"
        @test contains(ask("set"; input = program), "\"tests\": {\"passed\": 0, \"problems\": [{\"test\": \"test_change()\"")
        answer = ask("set"; input = "function Base.convert(::Type{Own}, size::$source)::Own\n    return Own($size)\nend\n")
        @test contains(answer, "\"errors\": []") && contains(answer, "\"tests\": {\"passed\": 1, \"problems\": []")
    end
end
