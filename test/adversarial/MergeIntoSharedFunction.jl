# Fault 340, found on main 5e06518f8. Two branches have the same function, and it calls a method that only one of the branches has:
#
#   function order(a, b)                                  # in both branches
#       return isless(a, b)
#   end
#   Base.isless(a::Own, b::Own) = a.size > b.size         # only in the source, as the test: order(Own(1), Own(3)) == false
#
# `giulia merge source target --only test_a --with-used` brings what the merged definitions use and the target does not have. It does not look into a function that the target has, so the own method
# stays behind. The answer has no error, and the test then stops in the target: "no method fits the call isless(Own, Own)".
#
# - The library is such a shared function: the merge of a test with `sort(items)`, `sort!`, `issorted` or `searchsortedfirst` leaves an own `isless` behind.
# - The last two programs get no message at all: the test uses the `==` of the language, or the general method of the target, and has another result.
# - A target without the function gets all definitions. The second test set checks this. A function with a type parameter, `order(a::T, b::T) where {T}`, is not here, because fault 333 loses its
#   method in such a target too.
# - `giulia compare --reached-by test_a` finds the own method on the branch `compare-forms` dabc383bf, so the server has the fact.
#
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/MergeIntoSharedFunction.jl

load_helpers("NewServerUse")

const SHARED_TYPE = "struct Own\n    size::Int\nend\n\n"
const OWN_ORDER = "function Base.isless(a::Own, b::Own)::Bool\n    return a.size > b.size\nend\n\n"
const OWN_EQUAL = "function Base.:(==)(a::Own, b::Own)::Bool\n    return a.size + 1 == b.size\nend\n\n"

# The functions of both branches, the definitions of the source alone, and the value of the test. Each value is `true` in stock Julia.
const SHARED_PROGRAMS = [
    ("a call in the text", "function order(a, b)\n    return isless(a, b)\nend\n", OWN_ORDER, "!order(Own(1), Own(3))"),
    ("a call with values of an open list", "function order(items::Vector{Any})\n    return isless(items[1], items[2])\nend\n", OWN_ORDER, "!order(Any[Own(1), Own(3)])"),
    ("a function that goes to another one", "function use(lt, a, b)\n    return lt(a, b)\nend\n\nfunction order(a, b)\n    return use(isless, a, b)\nend\n", OWN_ORDER, "!order(Own(1), Own(3))"),
    ("a call in a closure", "function order(a, b)\n    lt = (x, y) -> isless(x, y)\n    return lt(a, b)\nend\n", OWN_ORDER, "!order(Own(1), Own(3))"),
    ("the default value of a keyword", "function order(a::T, b::T; lt = isless) where {T}\n    return lt(a, b)\nend\n", OWN_ORDER, "!order(Own(1), Own(3))"),
    ("the default value of an argument", "function order(a, b, lt = isless)\n    return lt(a, b)\nend\n", OWN_ORDER, "!order(Own(1), Own(3))"),
    ("an operator with a meaning in the language", "function same(a, b; test = ==)\n    return test(a, b)\nend\n", OWN_EQUAL, "same(Own(1), Own(2))"),
    ("a method for fewer types", "function weigh(value)::Int\n    return 0\nend\n\nfunction total(a; by = weigh)\n    return by(a)\nend\n", "function weigh(own::Own)::Int\n    return own.size\nend\n\n", "total(Own(1)) == 1")]

write_shared_test(value) = "function test_a()::Bool\n    return $value\nend\n"

@testset "stock Julia: $title" for (title, shared, own, value) in SHARED_PROGRAMS
    space = Module()
    include_string(space, SHARED_TYPE * shared * own * write_shared_test(value))
    @test Base.invokelatest(() -> getglobal(space, :test_a)())
end

@testset "a merge brings the own method that a function uses, and the target $(has_function ? "has" : "does not have") the function" for has_function in (false, true)
    mktempdir() do folder
        with_new_server(folder) do send
            passes(branch) = contains(last(send("test", branch, "--all")), "\"passed\": 1, \"problems\": [], \"blocked\": []")
            for (index, (title, shared, own, value)) in enumerate(SHARED_PROGRAMS)
                source, target = "source-$index", "target-$index"
                send("branch", target, "main")
                has_function && @test first(send("set", target; input = SHARED_TYPE * shared)) == 0
                send("branch", source, target)
                @test first(send("set", source; input = (has_function ? "" : SHARED_TYPE * shared) * own * write_shared_test(value))) == 0
                @test passes(source)
                @testset "$title" begin
                    @test first(send("merge", source, target, "--only", "test_a", "--with-used", "--all")) == 0
                    @test passes(target)
                end
            end
        end
    end
end
