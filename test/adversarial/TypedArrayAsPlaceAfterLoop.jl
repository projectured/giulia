# Fault 339, found on main ac85043b6. `Int[1] = 2` gives a value to a new array, which is no place for a value, and Giulia has a clear error for it: "Int is a type, so this is an array with its elements, and no
# place for a value". When the function also has a loop with a variable whose type grows after a read, the check has a second pass, and this pass does not know the array that the first pass made of `Int[1]`:
#
# - `Int[1] = 2`, `Int[1] += 2` and `Int[1], y = 2, 3` end the edit with "a fault in the server".
# - `Int[1, 2] = 3` goes into the program with no error. LLVM then refuses the machine code of the function, and each test that calls it is blocked.
# - In a closure after such a loop, also `Int[1] = 2` goes in with no error.
#
# In stock Julia each program throws a `MethodError`, which the first test set checks. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/TypedArrayAsPlaceAfterLoop.jl

load_helpers("NewServerUse")

const WRONG_PLACES = ["Int[1] = 2", "Int[n] = 2", "Int[1, 2] = 3", "Int[1, 2, 3] = 4", "Int[1] += 2", "Int[1], y = 2, 3", "String[\"a\"] = \"b\"", "String[\"a\", \"b\"] = \"c\"", "Vector{Int}[[1]] = [2]"]

# A loop with a variable whose type grows after a read of it.
const GROWING_LOOP = """
        last = nothing
        for i in 1:n
            if last !== nothing
                n = n + 0 * last
            end
            last = i
        end
    """

make_plain(place) = "function change(n::Int)\n    $place\n    return n\nend\n"
make_after_loop(place) = "function change(n::Int)\n$GROWING_LOOP    $place\n    return n\nend\n"
make_in_loop(place) = "function change(n::Int)\n    last = nothing\n    i = 0\n    while i < n\n        if last !== nothing\n            i = i + 0 * last\n        end\n        i = i + 1\n        last = i\n        $place\n    end\n    return n\nend\n"
make_in_closure(place) = "function change(n::Int)\n$GROWING_LOOP    action = y -> begin\n        $place\n        return y\n    end\n    return action(n)\nend\n"

const PLACE_PROGRAMS = [("without a loop", make_plain), ("after a loop", make_after_loop), ("in a loop", make_in_loop), ("in a closure after a loop", make_in_closure)]

@testset "stock Julia throws a MethodError $title: $place" for (title, make_program) in PLACE_PROGRAMS, place in WRONG_PLACES
    space = Module()
    include_string(space, make_program(place))
    @test_throws MethodError Base.invokelatest(getglobal(space, :change), 3)
end

@testset "a new array is no place for a value" begin
    mktempdir() do folder
        with_new_server(folder) do send
            for (row, (title, make_program)) in enumerate(PLACE_PROGRAMS), (column, place) in enumerate(WRONG_PLACES)
                branch = "place-$row-$column"
                send("branch", branch, "main")
                _, answer = send("set", branch, "--all"; input = make_program(place))
                @testset "$title: $place" begin
                    @test !contains(answer, "a fault in the server")
                    @test contains(answer, "is a type, so this is an array with its elements, and no place for a value")
                end
            end
        end
    end
end
