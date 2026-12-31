# The function `invokelatest` of the library, which calls a function with its newest methods. Stock Julia runs the same calls with its own function.

load_helpers("LibraryCalls")

const NEWEST_FUNCTIONS = """
    mutable struct Place
        x::Int
        y::Any
    end
    function open_value(value)::Any
        return value
    end
    scale_sum(value::Int, other::Int = 1; factor::Int = 2) = (value + other) * factor
    function set_place!(place::Place, value; is_text::Bool = false)
        place.y = is_text ? string(value) : value
        return
    end
    function stop(text::String)
        error(text)
    end
    """

const NEWEST_CALLS = ["invokelatest(scale_sum, 3)", "invokelatest(scale_sum, 3, 4)", "invokelatest(scale_sum, 3; factor = 5)", "invokelatest(open_value(scale_sum), 3, 4; (; factor = 3)...)",
                      "invokelatest(scale_sum, [3, 4]...)", "invokelatest(open_value(scale_sum), Any[3, 4]...)", "invokelatest(value -> value + 1, 4)", "invokelatest(() -> :alone)",
                      "invokelatest(Place, 1, \"b\").y", "invokelatest(open_value(Place), 1, \"b\").x", "invokelatest(sprint, print, :a)",
                      "invokelatest(sprint, show, 1.23456789; context = (:compact => true, :limit => true))", "invokelatest(repr, open_value(:b))", "invokelatest(string, 1, \"c\")",
                      "invokelatest(invokelatest, scale_sum, 3)", "invokelatest(stop, \"it stopped\")", "invokelatest(open_value(stop), \"it stopped\")"]

# A function that gives no value can stand in such a call, when the call is a statement. The text of a `MethodError` is not the same as in Julia, so the last body asks only for its type.
const NEWEST_STATEMENTS = ["place = Place(1, nothing)\ninvokelatest(set_place!, place, 4)\nreturn string(place.y)", "place = Place(1, nothing)\ninvokelatest(open_value(set_place!), place, 4; is_text = true)\nreturn repr(place.y)",
                           "buffer = IOBuffer()\ninvokelatest(print, buffer, 1, \"a\")\ninvokelatest(open_value(println), buffer, 2)\nreturn String(take!(buffer))",
                           "try\n    return string(invokelatest(open_value(scale_sum), \"no number\"))\ncatch exception\n    return string(exception isa MethodError)\nend"]

@testset "a call of the newest method gives what the call gives" begin
    @test [first(string(difference), 1500) for difference in compare_bodies(CALL_LIBRARY, NEWEST_FUNCTIONS, [map(write_body, NEWEST_CALLS); NEWEST_STATEMENTS])] == []
end
