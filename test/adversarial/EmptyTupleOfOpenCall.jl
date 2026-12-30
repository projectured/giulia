# Fault 110. When the run selects the code of a call and this code gives a tuple without bytes, the caller gets a wrong value. `call_it(() -> ()) === ()` is `false`, and `isa Tuple` is
# `false` too. The print of the value ends the run process with "a fault in the server: the run process stopped with the exit code 100: the print meets a value that is not plain", so no
# test of the branch has a result. This is so for a closure, for a function as a value, for a method that a value of an open type selects, for a field with a function, and for a task.
# `(nothing,)`, `((), ())` and `(first = nothing,)` have the same fault. A struct without fields and `nothing` are right. Also on main 316024ac5.
# Probable cause: `write_called_result!` in compiler/SelectionCode.gl gives each result without bytes to `write_missing_box!`, and this writes the value of a struct without fields. For a
# tuple, `write_converted!` to `Any` writes another form. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/EmptyTupleOfOpenCall.jl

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
