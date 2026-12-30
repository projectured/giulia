# Fault 114. `giulia compare old new --reached-by test_label()` says which changes can give the test another result, and decision 225 says that no definition that a run can need is missing. Two kinds
# of a change are missing (seen on ed843db08):
# - A new method with an error. An open call can select it, so it blocks the test, and `giulia test` names it in `error_in`. But `compare` has no change, and `list --reached-by` does not
#   have the method either. Without the error, both have it.
# - A new `==` for a struct without an own `hash`. The struct has no hash then, so a test with `hash(label)` has an error. `compare` has no change.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ReachedByWithError.jl

load_helpers("NewServerUse")

const LABEL = """
    struct Label
        size::Int
    end

    function open_it(value)::Any
        return value
    end

    """

const CHANGES = [
    ("a method without an error", "open_it(Label(1))[2] == 2", "function Base.getindex(label::Label, place::Int)\n    return place\nend\n", "getindex(Label, Int)"),
    ("a method with an error", "open_it(Label(1))[2] == 2", "function Base.getindex(label::Label, place::Int)\n    return find_nothing(place)\nend\n", "getindex(Label, Int)"),
    ("an own `==` that takes the hash away", "hash(Label(1)) == hash(Label(1))", "function Base.:(==)(first::Label, second::Label)\n    return first.size === second.size\nend\n",
     "==(Label, Label)")]

@testset "`compare --reached-by` has $name that changes the result of a test" for (name, value, added, slot) in CHANGES
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main"; input = LABEL * "function test_label()\n    return $value\nend\n")
            @test code == 0
            _, before = send("test", "main", "--all")
            send("branch", "other", "main")
            send("set", "other"; input = added)
            _, after = send("test", "other", "--all")
            # The change gives the test another result, or it blocks the test.
            @test replace(before, r"\"ran.*" => "") != replace(after, r"\"ran.*" => "")
            _, answer = send("compare", "main", "other", "--reached-by", "test_label()", "--names")
            @test contains(answer, slot)
            _, answer = send("list", "other", "--reached-by", "test_label()")
            @test contains(answer, slot)
        end
    end
end
