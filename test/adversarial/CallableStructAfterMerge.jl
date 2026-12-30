# Fault 338, found on main 216c65c21. A struct has a method that calls its value, such as `(adder::Adder)(number::Int)`, and a test calls the value from a place whose type is open, such as a field of the type `Any`.
# `giulia merge a b --only test_a --with-used` brings what the merged definitions use. It brings the struct, and it leaves this method behind. The answer has no error, and the test then stops in the target with
# "no method fits the call of a value of the type Adder, which is no function".
#
# - The method needs no type parameter, so this is another fault than 333.
# - A call of a value whose type the compiler knows, `Adder(1)(2)`, brings the method. For an own `==` of two open values, the merge brings each method.
#
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/CallableStructAfterMerge.jl

load_helpers("NewServerUse")

const ADDER = """
    struct Adder
        size::Int
    end

    function (adder::Adder)(number::Int)::Int
        return number + adder.size
    end

    """

# The program and the slot of the method that the test needs. Each test gives `true` in stock Julia, which the first test set checks.
const CALLABLE_PROGRAMS = [
    ("a field of the type Any", ADDER * """
        struct Holder
            action::Any
        end

        function test_a()::Bool
            return Holder(Adder(1)).action(2) == 3
        end
        """, "(::Adder)(Int)"),
    ("an argument without a type", ADDER * """
        function apply(action, number)
            return action(number)
        end

        function test_a()::Bool
            return apply(Adder(1), 2) == 3
        end
        """, "(::Adder)(Int)"),
    ("a list of the type Any", ADDER * """
        function test_a()::Bool
            total = 0
            for action in Any[Adder(1), Adder(2)]
                total = total + action(1)
            end
            return total == 5
        end
        """, "(::Adder)(Int)"),
    ("a method of the abstract type above", """
        abstract type Action end

        struct Adder <: Action
            size::Int
        end

        function (action::Action)(number::Int)::Int
            return number + action.size
        end

        struct Holder
            action::Any
        end

        function test_a()::Bool
            return Holder(Adder(1)).action(2) == 3
        end
        """, "(::Action)(Int)"),
    ("a call of a known type", ADDER * """
        function test_a()::Bool
            return Adder(1)(2) == 3
        end
        """, "(::Adder)(Int)")]

@testset "stock Julia: $title" for (title, text, _) in CALLABLE_PROGRAMS
    space = Module()
    include_string(space, text)
    @test Base.invokelatest(getglobal(space, :test_a))
end

@testset "a merge brings the method that a call of a value runs" begin
    mktempdir() do folder
        with_new_server(folder) do send
            passes(branch) = contains(last(send("test", branch, "--all")), "\"passed\": 1, \"problems\": [], \"blocked\": []")
            for (index, (title, text, slot)) in enumerate(CALLABLE_PROGRAMS)
                source, target = "source-$index", "target-$index"
                foreach(branch -> send("branch", branch, "main"), (source, target))
                @test first(send("set", source; input = text)) == 0
                @test passes(source)
                @testset "$title" begin
                    code, answer = send("merge", source, target, "--only", "test_a", "--with-used", "--all")
                    @test code == 0 && contains(answer, "\"slot\": \"$slot\"")
                    @test passes(target)
                end
            end
        end
    end
end
