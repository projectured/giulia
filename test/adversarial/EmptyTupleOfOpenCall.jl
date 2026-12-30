# When the run selects the code of a call, a result without bytes keeps its value and its type: `call_it(() -> ()) === ()` (fault 110). The call is one of a closure,
# of a function as a value, of a method that a value of an open type selects, of a field with a function, or of a task. The results are `()`, `(nothing,)`, `((),
# ())` and `(first = nothing,)`, and beside them a struct without fields and `nothing`.

load_helpers("NewServerUse")

const CALLS = [
    ("a closure", "call_it(() -> ())", "()"),
    ("a function as a value", "call_it(make_nothing_else)", "()"),
    ("a method that the run selects", "give(open_it(1))", "()"),
    ("another method of the same function", "give(open_it(\"text\"))", "(1, 2)"),
    ("a field with a function", "Holder(() -> ()).action()", "()"),
    ("a tuple of empty tuples", "call_it(() -> ((), ()))", "((), ())"),
    ("a tuple with `nothing`", "call_it(() -> (nothing,))", "(nothing,)"),
    ("a tuple with names", "call_it(() -> (first = nothing,))", "(first = nothing,)"),
    ("a tuple with an empty tuple", "call_it(() -> ((), 1))", "((), 1)"),
    ("a struct without fields", "call_it(() -> Empty())", "Empty()"),
    ("a struct with an empty tuple", "call_it(() -> Box(()))", "Box(())"),
    ("a closure that the compiler knows", "(() -> ())()", "()"),
    ("a task", "run_it(() -> ())", "()")]

const PROGRAM = """
    struct Empty
    end

    struct Box{T}
        value::T
    end

    struct Holder
        action::Function
    end

    function open_it(value)::Any
        return value
    end

    function call_it(action)::Any
        return action()
    end

    function run_it(action)::Any
        task = Task(action)
        schedule(task)
        return fetch(task)
    end

    function make_nothing_else()
        return ()
    end

    function give(value::Int)
        return ()
    end

    function give(value::String)
        return (1, 2)
    end

    """

@testset "$kind of a value without parts from a call that the run selects" for (kind, make_check) in [
        ("`===`", (call, value) -> "open_it($call) === open_it($value)"),
        ("the text", (call, value) -> "string(open_it($call)) == string($value)"),
        ("the hash", (call, value) -> "hash(open_it($call)) == hash($value)")]
    mktempdir() do folder
        with_new_server(folder) do send
            for (index, (name, call, value)) in enumerate(CALLS)
                branch = "case-$index"
                send("branch", branch, "main")
                code, answer = send("set", branch, "--all"; input = PROGRAM * "function test_it()\n    return $(make_check(call, value))\nend\n")
                @test (name, code, contains(answer, "a fault in the server")) == (name, 0, false)
                _, answer = send("test", branch, "--all")
                @test (name, contains(answer, "\"passed\": 1")) == (name, true)
            end
        end
    end
end
