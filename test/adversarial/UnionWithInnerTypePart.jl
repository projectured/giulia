# Fault 342, found on main 216c65c21, and also on fault-328 98d777998, which has the repair of 324. A method takes a union with two `Type` parts or two tuples, and one part lies inside the
# other one:
#
#   function pick(kind::Union{Type{<:Shape},Type{Round}})::Int      # Round <: Shape
#       return 1
#   end
#   function pick(kind::Type{<:Union{Round,String}})::Int
#       return 2
#   end
#   pick(Circle)                                                    # 2 in Julia, and 1 in Giulia
#
# None of the two methods accepts fewer types, because only the first one takes `Type{Shape}` and only the second one takes `Type{String}`. So the document says that the call is an error that
# names both methods. With the repair of 324, the call gets this error when the union has no inner part. With the inner part `Type{Round}`, Giulia runs the first method, with no message.
#
# - The inner part changes nothing in what the method accepts. `Union{Type{<:Shape},Nothing}` beside the same method is the case of 324.
# - `is_preferred_union` in compiler/TypeMatch.gl looks at each part of the union alone. The part `Type{Round}` is below the other type, so the union wins.
# - Of all 440 pairs of a union of two parts and a plain type that programs with `Circle <: Round <: Shape` can have from eleven parts and eight types, the first eight pairs of the list below show the fault.
# - Tuples have the same fault: `Union{Tuple{Any,Int},Tuple{Int,Int}}` beside `Tuple{Int,Any}`. All 732 calls of such pairs from the types Any, Shape, Round, Circle and Int are ambiguous in
#   stock Julia, and Giulia runs the first method in 362 of them.
#
# The calls with the fault are marked `@test_broken`. After the repair, make them `@test`:
#
#   julia --project test/runtests.jl test/adversarial/UnionWithInnerTypePart.jl

load_helpers("NewServerUse")

const INNER_PART_TYPES = """
    abstract type Shape end

    abstract type Round <: Shape end

    struct Circle <: Round
        size::Int
    end

    struct Square <: Shape
        size::Int
    end

    """

# The union, the plain type, and for each call the method that stock Julia selects. For `nothing`, Julia finds no winner.
const INNER_PART_PAIRS = [
    ("Union{Type{<:Circle},Type{<:Shape}}", "Type{<:Union{Round,String}}", ["Circle" => 2, "Round" => 2]),
    ("Union{Type{<:Round},Type{Circle}}", "Type{<:Union{Circle,String}}", ["Circle" => 2]),
    ("Union{Type{<:Round},Type{Circle}}", "Type{<:Union{Circle,Square}}", ["Circle" => 2]),
    ("Union{Type{<:Shape},Type{Circle}}", "Type{<:Union{Round,String}}", ["Circle" => 2, "Round" => 2]),
    ("Union{Type{<:Shape},Type{Circle}}", "Type{<:Union{Circle,String}}", ["Circle" => 2]),
    ("Union{Type{<:Shape},Type{Round}}", "Type{<:Union{Round,String}}", ["Circle" => 2, "Round" => 2]),
    ("Union{Type{Circle},Type{<:Union{Circle,Int}}}", "Type{<:Union{Circle,String}}", ["Circle" => nothing]),
    ("Union{Type{Circle},Type{<:Union{Circle,Int}}}", "Type{<:Union{Circle,Square}}", ["Circle" => nothing]),
    ("Union{Tuple{Any,Int},Tuple{Int,Int}}", "Tuple{Int,Any}", ["(1, 2)" => nothing]),
    ("Union{Tuple{Int,Any},Tuple{Int,Int}}", "Tuple{Any,Int}", ["(1, 2)" => nothing]),
    ("Union{Tuple{Any,Int},Tuple{Round,Int}}", "Tuple{Shape,Any}", ["(Circle(1), 2)" => nothing]),
    ("Union{Tuple{Shape,Any},Tuple{Round,Int}}", "Tuple{Any,Int}", ["(Circle(1), 2)" => nothing]),
    ("Union{Tuple{Any,Shape},Tuple{Int,Round}}", "Tuple{Int,Any}", ["(1, Circle(2))" => nothing])]

write_inner_part_program(first, second) = """
    $(INNER_PART_TYPES)function pick(kind::$first)::Int
        return 1
    end

    function pick(kind::$second)::Int
        return 2
    end

    """

@testset "stock Julia selects the method of the plain type, or none: $first and $second" for (first, second, calls) in INNER_PART_PAIRS
    space = Module()
    include_string(space, write_inner_part_program(first, second))
    for (type, expected) in calls
        call() = Base.invokelatest(Core.eval, space, Meta.parse("pick($type)"))
        if expected === nothing
            @test_throws MethodError call()
        else
            @test call() == expected
        end
    end
end

@testset "a call that fits two methods, where none accepts fewer types, is an error or runs the method of Julia" begin
    mktempdir() do folder
        with_new_server(folder) do send
            # Whether the call is refused with a text that names the reason, or gives the result of Julia.
            function is_safe(branch, first, second, type, expected)
                send("branch", branch, "main")
                result = something(expected, 0)
                _, answer = send("set", branch, "--from", "1", "program.gl", "--all"; input = write_inner_part_program(first, second) * "function test_a()::Bool\n    return pick($type) == $result\nend\n")
                return contains(answer, "none of them accepts fewer types") || contains(answer, "\"tests\": {\"passed\": 1,")
            end
            # Without an inner part, the call is refused. This is fault 324, so it needs that repair.
            @test is_safe("plain", "Union{Type{<:Shape},Nothing}", "Type{<:Union{Round,String}}", "Circle", nothing)
            @test is_safe("plain-tuple", "Union{Tuple{Any,Int},Nothing}", "Tuple{Int,Any}", "(1, 2)", nothing)
            for (number, (first, second, calls)) in enumerate(INNER_PART_PAIRS), (index, (type, expected)) in enumerate(calls)
                # @broken: fault 342
                @test_broken is_safe("pair-$number-$index", first, second, type, expected)
            end
        end
    end
end
