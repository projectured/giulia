# An edit adds a method of `convert` for a place that the program has already: a variable with a type, and an array whose type only the run knows.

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

# No answer about the call `push!(items, value)` names the change of the value, so the walk over the slots of a run must find it. One server has it in its memory from the first edit.
@testset "an edit has the error of a new `convert` for an array that only the run knows: $title" for (title, line) in [
        ("push!", "push!(items, hide(1))"), ("an assignment", "items[1] = hide(1)"), ("a known value", "push!(items, 1)"), ("a closure", "add = value -> push!(items, value)\n    add(1)")]
    program = "$(OWN_PROGRAM)function test_places()\n    items = hide(Own[Own(5)])\n    $line\n    return true\nend\n"
    convert = "function make_own(::Type{Int8})\n    return Own(8)\nend\nfunction Base.convert(::Type{Own}, size::T) where {T<:Integer}\n    return make_own(T)\nend\n"
    edit(send) = (last(send("set", "main"; input = convert)), last(send("test", "main")))
    one_server = mktempdir(folder -> with_new_server(send -> (send("set", "main"; input = program); edit(send)), folder; seed = 7))
    new_start = mktempdir() do folder
        with_new_server(send -> send("set", "main"; input = program), folder; seed = 7)
        return with_new_server(edit, folder; seed = 7)
    end
    @test contains(one_server[1], "there is no make_own(Type{Int})")
    @test hide_numbers.(new_start) == hide_numbers.(one_server)
end
