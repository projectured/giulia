# The answers about a method with type parameters when a call gives it an exact code: `uses` of a call behind an error.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const TWO_WRAPS = """
    function wrap(value::Int)
        return value
    end
    function wrap(value::String)
        return 0
    end
    """

@testset "a call behind an error counts for each method, also when a call gives the method an exact code" begin
    # Each body has an error in its first line. `count_two` gives `count_first` an exact code, which stops at the error and has no error of its own.
    bodies = [["first = find_nothing()", "return wrap(first)"], ["first = missing_name", "return wrap(count)"], ["wrap(1)", "return wrap(missing_name)"], ["return wrap(find_nothing())"]]
    call = "function count_two()\n    return count_first(1)\nend\n"
    with_both_servers() do ask
        find_lines(method) = [String(line[1]) for found in eachmatch(r"\{\"slot\": \"count_first\([^)]*\)\", \"lines\": \[(.*?)\]\}", ask("uses", method)) for line in eachmatch(r"\"([^\"]*)\"", found[1])]
        ask("set"; input = TWO_WRAPS * call)
        for body in bodies, head in ("count_first(count::P) where {P}", "count_first(count::Int)")
            ask("set"; input = "function $head\n    $(join(body, "\n    "))\nend\n")
            text_lines = [line for line in body if contains(line, "wrap(")]
            # The method of the call before the error is known. With the type of the argument, the method of `wrap(count)` is known too.
            is_known(line) = line == "wrap(1)" || line == "return wrap(count)" && !contains(head, "{P}")
            @test (body, head, find_lines("wrap(Int)")) == (body, head, text_lines)
            @test (body, head, find_lines("wrap(String)")) == (body, head, filter(!is_known, text_lines))
            ask("delete", contains(head, "{P}") ? "count_first(Any)" : "count_first(Int)")
        end
        # Without an error, the exact code knows the method.
        ask("set"; input = "function count_first(count::P) where {P}\n    return wrap(count)\nend\n")
        @test find_lines("wrap(Int)") == ["return wrap(count)"] && isempty(find_lines("wrap(String)"))
    end
end
