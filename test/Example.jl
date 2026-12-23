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

# Two tests with a full stack. The first one catches the exception and passes. In the second one, the full stack is in a function of C that the program
# declares to be pure: the parser of regular expressions calls itself for each parenthesis.
const FULL_STACK_TESTS = """
    const LIBC = "libc.so.6"
    const LIBC_regcomp_is_pure = true
    function dig(depth::Int)::Int
        return depth - dig(depth + 1)
    end
    function test_caught()
        try
            dig(1)
        catch exception
            return exception isa StackOverflowError
        end
        return false
    end
    function test_parser()
        pattern = UInt8[]
        memory = UInt8[]
        for index in 1:100000
            push!(pattern, UInt8(40))
            push!(memory, UInt8(0))
        end
        try
            return ccall((:regcomp, LIBC), Int32, (Ptr{UInt8}, Ptr{UInt8}, Int32), memory, String(copy(pattern)), Int32(1)) == Int32(0)
        catch exception
            return true
        end
    end
    """

# Two tests with a weak reference. A search makes the reference of the first test empty. In the second test, an array holds its value.
const WEAK_REFERENCE_TESTS = """
    mutable struct Knot
        number::Int
    end
    @noinline function make_reference(kept::Vector{Knot}, is_kept::Bool)
        knot = Knot(7)
        is_kept && push!(kept, knot)
        return WeakRef(knot)
    end
    function test_empty()
        reference = make_reference(Knot[], false)
        GC.gc()
        return reference.value === nothing
    end
    function test_held()
        kept = Knot[]
        reference = make_reference(kept, true)
        GC.gc()
        return reference.value === kept[1]
    end
    """

# The method that makes the state declares that it makes no value. A call that selects its method makes an array, so the compiler can not say it before the run.
const BROKEN_DECLARATION_EXAMPLE = replace(EXAMPLE, "function make_state()\n    return State(0, 2)\n" => """
    function count_parts(value::Int)
        return length([value, value])
    end

    function count_parts(value::String)
        return ncodeunits(value)
    end

    function count_all(value::Any)
        declares(makes_nothing)
        return count_parts(value)
    end

    function make_state()
        return State(0, count_all(3))
    """)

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
