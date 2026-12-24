# The operations on values whose types only the run knows: each operation with each value, and with a part of the pairs of values. The comparison `operations` of
# `run-comparisons.jl` takes all pairs.

load_helpers("OperationComparison")

@testset "the operations on values of open types" begin
    actions = list_actions()
    # Each value stands at each place of each operation some times, because the length of the step has no divisor in common with the number of the values.
    chosen = [call for (index, call) in enumerate(actions) if count_action_values(OPEN_ACTIONS[call[1]]) == 1 || rem(index, 16) == 0]
    (; limited, different) = compare_actions(chosen)
    @test different == 0
    @test limited > 0
end

# Julia compares two arrays by their own size and elements, so a method `length` or `getindex` of the program for one of its types has no part in it.
@testset "a comparison of two arrays or tuples calls no `length` and no `getindex` of the program" begin
    text = """
        struct Box
            size::Int
        end
        function Base.length(box::Box, count::Int = 1)
            count > 0 || error("no box")
            return
        end
        function Base.getindex(box::Box, index::Int)
            return
        end
        function Base.getindex(box::Any, index::Box)
            return "none"
        end
        function Base.:(==)(box::Box, other::Box)
            return box.size == other.size + 1
        end
        function is_equal(value::Any, other::Any)::Bool
            return value == other
        end
        function run(argument::String)
            boxes, numbers = [Box(2), Box(3)], [1, 2]
            return string(is_equal(boxes, [Box(1), Box(2)]), is_equal(boxes, [Box(1), Box(3)]), is_equal(boxes, [Box(1)]), is_equal(numbers, [1.0, 2.0]),
                          is_equal((Box(2), argument), (Box(1), argument)), is_equal((1, argument), (1, "other")))
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run" => "a"]; is_direct) == []
    end
end

# A call of the function as a value reaches the own method only when the program runs, so the error about the keyword is one of the run.
@testset "an own method that misses a keyword has the exception of Julia when its function is a value" begin
    text = """
        struct Mark
            size::Int
        end
        function Base.xor(mark::Mark, count::Int = 1; level::Int)
            return mark.size + count + level
        end
        function call_one(action, value)
            return action(value)
        end
        function call_two(action, value, other)
            return action(value, other)
        end
        function run_one(argument::String)
            if call_one(xor, Mark(1)) === nothing
                return "none"
            end
            return argument
        end
        function run_two(argument::String)
            if call_two(xor, Mark(1), 2) === nothing
                return "none"
            end
            return argument
        end
        function run_numbers(argument::String)
            return string(call_two(xor, 1, 3)::Int, argument)
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run_one" => "a", "run_two" => "a", "run_numbers" => "a"]; is_direct) == []
    end
end

# A call that selects its method has the type above the results of all methods. Two tuples of one size join part by part, so each part that all methods agree on keeps its type.
@testset "the results of the methods of an open call are tuples" begin
    text = """
        abstract type Shape end
        struct Box <: Shape
            size::Int
        end
        struct Line <: Shape end
        struct Dot <: Shape end
        function get_pair(box::Box)
            return (box.size, "box")
        end
        function get_pair(line::Line)
            return (2, 1.5)
        end
        function get_pair(dot::Dot)
            return (3, (dot, 'a'))
        end
        function find_pair(box::Box)::Union{Nothing,Tuple{Int,Tuple{Int,String}}}
            if box.size > 1
                return nothing
            end
            return (4, (5, "a"))
        end
        function find_pair(line::Line)
            return (6, (7, 'b'))
        end
        function find_pair(dot::Dot)
            return nothing
        end
        # Two sizes, and one of them has no part.
        function get_parts(shape::Shape)
            return ()
        end
        function get_parts(box::Box)
            return (box.size, box.size)
        end
        function describe(value)
            if value isa String
                return value
            elseif value isa Float64
                return "real"
            end
            return string(value isa Tuple{Dot,Char}, value isa Char)
        end
        function run(argument::String)
            count, all, texts = 0, 0, ""
            for shape in Shape[Box(1), Line(), Dot(), Box(2)]
                pair = get_pair(shape)
                count = count + pair[1]
                size, note = pair
                all = all * 10 + size
                texts = string(texts, describe(note), ";")
                found = find_pair(shape)
                if found !== nothing
                    texts = string(texts, found[1] + found[2][1], describe(found[2][2]), ";")
                end
                parts = get_parts(shape)
                if parts isa Tuple{Int,Int}
                    texts = string(texts, parts[1] + parts[2], ";")
                end
            end
            return string(count, ";", all, ";", texts)
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run" => "a"]; is_direct) == []
    end
end
