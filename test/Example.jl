# The example program of the plans.
const EXAMPLE = """
struct State
    position::Int
    speed::Int
end

function make_state()
    return State(0, 2)
end

function wrap(position::Int)
    if position < 100
        return position
    else
        return 0
    end
end

function advance(state::State)
    return State(wrap(state.position + state.speed), state.speed)
end

function test_make_state()
    return make_state().speed == 2
end

function test_wrap()
    return wrap(100) == 0
end

function test_advance()
    return advance(State(5, 2)).position == 7
end

function test_second_step()
    return advance(make_state()).speed == 2
end
"""

# The example with a `make_state` that calls a function with values of an open type, which two methods fit, and none of them accepts fewer types.
const STOPPED_SELECTION_EXAMPLE = replace(EXAMPLE, "    return State(0, 2)\n" =>
                                          "    shapes = Shape[]\n    push!(shapes, Box(1))\n    return State(combine(shapes[1], shapes[1]), 2)\n") * """

abstract type Shape end

struct Box <: Shape
    size::Int
end

function combine(first::Box, second::Shape)
    return 0
end

function combine(first::Shape, second::Box)
    return 1
end
"""

const STOPPED_SELECTION = "the call combine(Shape, Shape) fits combine(Box, Shape) and combine(Shape, Box) with the types of its values, " *
                          "and none of them accepts fewer types"
