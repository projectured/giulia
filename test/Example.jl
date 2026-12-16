# The example program of the plan. Each step of the prototype uses it.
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
