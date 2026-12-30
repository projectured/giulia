# The answers about a method with type parameters when a call gives it an exact code: `uses` of a call behind an error, and the facts of the code that a run selects.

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

# `use_text` and `fill_text!` give each method an exact code. `use_open` and `fill_open!` select it in the run, which then runs its general code.
const SELECTED_PROGRAM = """
    function pass(value::P) where {P}
        return wrap(value)
    end
    function use_text()
        return pass("a")
    end
    function use_open(values::Vector{Any})
        total = 0
        for value in values
            total = total + pass(value)
        end
        return total
    end
    mutable struct List
        items::Vector{Any}
        count::Int
    end
    maintains(List, list -> list.count <= length(list.items))
    function add!(list::List, item::T) where {T}
        push!(list.items, item)
        list.count = list.count + 1
        return nothing
    end
    function fill_text!(list::List)
        return add!(list, "a")
    end
    function fill_open!(list::List, values::Vector{Any})
        for value in values
            add!(list, value)
        end
        return nothing
    end
    function test_open()
        return use_open(Any[1, "a"]) == 1
    end
    function test_number()
        return use_open(Any[1.5]) == 1
    end
    """

# The same program, whose methods with type parameters have a keyword. The slot of such a method has the keyword, and its body has a slot of its own.
const KEYWORD_PROGRAM = replace(SELECTED_PROGRAM, "pass(value::P)" => "pass(value::P; count::Int = 1)", "pass(\"a\")" => "pass(\"a\"; count = 2)",
                                "add!(list::List, item::T)" => "add!(list::List, item::T; count::Int = 1)", "add!(list, \"a\")" => "add!(list, \"a\"; count = 1)")

@testset "the facts of a method name its general code when a call selects it in the run" for (program, pass, add) in ((SELECTED_PROGRAM, "pass(Any)", "add!(List, Any)"),
                                                                                                                       (KEYWORD_PROGRAM, "pass(Any; count::Int)", "add!(List, Any; count::Int)"))
    with_new_server(mktempdir()) do send
        ask(command, arguments...; options...) = last(send(command, "main", arguments...; options...))
        "The codes of a method, each one with the fact that no exception leaves it."
        list_codes(method) = [String(found[1]) => String(found[2]) for found in eachmatch(r"\"method\": \"([^\"]*)\", \"facts\": .*?\"throws_nothing\": \{\"value\": \"(\w+)\"", ask("explain", method, "--facts"))]
        "The codes that can break the condition of a struct."
        list_breakers(type) = unique(String(found[1]) for found in eachmatch(r"\"method\": \"([^\"]*)\"", ask("explain", type, "--facts")))
        answer = ask("set"; input = TWO_WRAPS * program)
        # The exact code throws nothing, and the general code does.
        @test contains(answer, "\"test\": \"test_number()\"") && contains(answer, "MethodError") && !contains(answer, "\"test\": \"test_open()\"")
        @test list_codes("pass") == ["$pass where {*}" => "unknown", "$pass where {String}" => "yes"]
        @test contains(ask("explain", "pass", "--facts"), "{\"method\": \"$pass where {*}\", \"line\": 2, \"step\": \"calls select wrap(Any)\"}")
        @test list_breakers("List") == ["$add where {*}", "$add where {String}"]
        # When only the run selects the method, the general code is the only one.
        ask("delete", "use_text"), ask("delete", "fill_text!")
        @test list_codes("pass") == ["$pass where {*}" => "unknown"] && list_breakers("List") == ["$add where {*}"]
        # When no call selects it, no run comes to the general code.
        foreach(name -> ask("delete", name), ("test_open", "test_number", "use_open", "fill_open!"))
        @test list_codes("pass") == ["pass(Any)" => "unknown"] && contains(ask("explain", "pass", "--facts"), "has type parameters, and no call gives them types")
        ask("set"; input = "function use_text()\n    return pass(\"a\")\nend\nfunction fill_text!(list::List)\n    return add!(list, \"a\")\nend\n")
        @test list_codes("pass") == ["$pass where {String}" => "yes"] && list_breakers("List") == ["$add where {String}"]
    end
end
