# The types that the checker finds are those that Julia finds. The other rules of the checker and its messages are in the tests of `CheckerTest.gl`.

load_helpers("Example", "JuliaComparison")

const STATE = "struct State\n position::Int\n speed::Int\nend\n"
const ROUND_SHAPES = "abstract type Shape end\nabstract type Round <: Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Circle <: Round\n color::Int\nend\n"

# Each program with what it checks.
const PROGRAMS_WITH_TYPES = [
    "the example" => EXAMPLE,
    "the methods of a shared name" => STATE * """
        function size(value::Int)
            return value
        end
        function size(value::Bool)
            return value
        end
        function size(value::State)
            return State(value.speed, size(value.position))
        end
        function f()
            return size(size(State(size(1), 2)).speed) < 3
        end
        """,
    "default values" => """
        function f(a::Int, b::Int = a + 1, c::Int = b * 2)
            return a + b + c
        end
        function g()
            return f(1) + f(1, 2) + f(1, 2, 3)
        end
        """,
    "keywords" => """
        function draw(text::String; color::Int = 0, size::Int = color + 12)
            return size
        end
        function g()
            return draw("a") + draw("a"; size = 1) + draw("a"; color = 1, size = 2) + draw("a"; size = 2, color = 1)
        end
        """,
    "branches that never run" => ROUND_SHAPES * """
        function dead_if(x::Box)
            if x isa Circle
                return x.color
            end
            return "text"
        end
        function dead_else(x::Box)
            if x isa Shape
                return 1
            else
                return "text"
            end
        end
        function dead_rest(x::Union{Box,Circle})
            if x isa Box
                return x.size
            elseif x isa Circle
                return x.color
            end
            return "text"
        end
        function dead_guard(x::Box)
            x isa Box || return "text"
            return x.size
        end
        function dead_and(x::Box)
            return x isa Circle && x.color > 1
        end
        function dead_or(x::Box)
            return !(x isa Circle) || x.color > 1
        end
        function dead_while(x::Box)
            while x isa Circle
                y = x.color
                for z in 1:y
                    x.color == z && return "text"
                end
            end
            return x.size
        end
        function dead_nothing(x::Box)
            y = x
            y === nothing && return y.size + 1
            return nothing !== y
        end
        function dead_abstract(x::Round)
            x isa Union{Box,Int} && return "text"
            return x isa Circle
        end
        function dead_variables(x::Box)
            if x isa Circle
                y = x.color
                z = "text"
            else
                z = x.size
                y = z
            end
            return y + z
        end
        function grows_in_loop(x::Box)
            y = nothing
            sum = 0
            for number in 1:3
                if y isa Box
                    z = y.size
                    sum = sum + z
                end
                w = sum
                y = x
                sum = w + 1
            end
            return sum
        end
        function narrows_to_member(x::Union{Int,Shape})
            x isa Union{Int,Box} || return 0
            x isa Int && return x
            return x.size
        end
        function grows_in_chain(x::Box)
            a = nothing
            b = nothing
            c = nothing
            d = nothing
            e = nothing
            f = nothing
            for number in 1:9
                a = b
                b = c
                c = d
                d = e
                e = f
                f = x
            end
            a === nothing && return 0
            return a.size
        end
        """,
    "a variable without a name in a later pass" => ROUND_SHAPES * """
        function grows_before_index(x::Box)
            y = nothing
            sum = 0
            for number in 1:3
                if y isa Box
                    sum = sum + [y.size, 2][end]
                end
                y = x
            end
            whole = 1
            text = "text"
            real = 2.5
            return string(sum, whole, text, real)
        end
        function grows_in_closure(x::Box)
            add = function (first::Int)
                y = nothing
                sum = first
                for number in 1:3
                    if y isa Box
                        sum = sum + [y.size, 2][end]
                    end
                    y = x
                end
                whole = 1
                text = "text"
                return string(sum, whole, text)
            end
            return add(1)
        end
        """,
    "blocks of a `try` that never run" => ROUND_SHAPES * """
        function dead_try(x::Box)
            if x isa Circle
                try
                    y = x.color
                    throw(ErrorException(string(y)))
                catch exception
                    z = x.color
                    return exception
                finally
                    z = x.color + 1
                end
            end
            y = 1
            z = "text"
            return y
        end
        function dead_throw(x::Box)
            if x isa Box
                return x.size
            else
                throw(ErrorException(x.color))
            end
        end
        function dead_in_try(x::Box)
            y = 0
            try
                if x isa Circle
                    throw(ErrorException(x.color))
                end
                y = x.size
            catch exception
                exception isa ErrorException || rethrow()
                x isa Box || throw(x.color)
                y = 1
            finally
                x isa Box || error(x.color)
            end
            return y
        end
        function dead_after_try(x::Box)
            try
                x isa Box && return x.size
            catch exception
                x isa Shape && return 0
            end
            return "text"
        end
        function dead_catch(x::Box)
            exception = nothing
            if x isa Circle
                try
                    y = x.color
                catch exception
                end
            end
            return exception
        end
        """,
    "arrays, texts and numbers" => """
        const LIBC = "libc.so.6"
        const SIZES = 3
        const NAME = "a name"
        mutable struct Tree
            name::String
            children::Vector{Tree}
        end
        function make_tree()
            return Tree(NAME, [Tree("", Tree[])])
        end
        function get_children()
            return make_tree().children
        end
        function get_child(index::Int)
            return get_children()[index]
        end
        function get_byte()
            return codeunit(get_child(SIZES).name, 1) << 2
        end
        function find_lists()
            lists = [[UInt32(1)], UInt32[]]
            for list in lists
                for number in copy(list)
                    push!(list, div(number, UInt32(2)))
                end
            end
            return lists
        end
        function take(numbers::Vector{Bool})
            return pop!(numbers) && length(numbers) >= ncodeunits(NAME) || !(NAME == "b")
        end
        function join(bytes::Vector{UInt8})
            return String(copy(bytes))
        end
        function get_address()
            return ccall((:malloc, LIBC), Ptr{UInt8}, (Int,), 3)
        end
        function get_number()
            return xor(UInt64(Int32(5)), UInt64(get_address()))
        end
        """,
    "two methods that call each other" => "function f(x::Int)\n if x < 2\n return 1\n end\n return x * g(x - 1)\nend\nfunction g(x::Int)::Int\n return f(x)\nend"]

@testset "the checker finds the types of Julia" begin
    for (name, text) in PROGRAMS_WITH_TYPES
        program = make_program(text)
        types = filter(((slot, _),) -> !Giulia.is_made_slot(slot), find_result_types(program))
        @test (name, types) == (name, find_julia_result_types(program))
    end
end

@testset "a method that takes each value is an error for an array when Julia finds the call ambiguous" begin
    any_index = "function Base.getindex(items, color::Color)\n return 1\nend\n"
    own_index = "function Base.getindex(items::Vector{Int}, color::Color)\n return 2\nend\n"
    union_index = "function Base.getindex(items::Union{Color,Vector{Int}}, color::Color)\n return 3\nend\n"
    each_push = "function Base.push!(items, color::Color)\n return 4\nend\n"
    each_union = "function Base.push!(items::Union{Color,Vector{Int}}, color::Color)\n return 9\nend\n"
    own_push = "function Base.push!(items::Vector{Int}, color::Color)\n return 5\nend\n"
    each_place = "function Base.setindex!(items::Vector{Int}, color::Color, place)\n return 6\nend\n"
    whole_place = "function Base.setindex!(items::Vector{Int}, color::Color, place::Int)\n return 7\nend\n"
    any_value = "function Base.setindex!(items, value, color::Color)\n return 8\nend\n"
    for (methods, statement) in ((any_index, "v[c]"), (any_index * own_index, "v[c]"), (own_index, "v[c]"), (union_index, "v[c]"), (union_index, "c[c]"), (union_index, "a[c]"),
                                 (each_union, "push!(v, c)"), (each_union, "push!(a, c)"),
                                 (any_index, "a[c]"), (any_index, "c[c]"), (each_push, "push!(v, c)"), (each_push * own_push, "push!(v, c)"), (each_push, "push!(a, c)"), (each_push, "push!(c, c)"),
                                 (each_place, "v[1] = c"), (each_place, "v[c] = c"), (each_place, "v[a] = c"), (whole_place, "v[1] = c"), (any_value, "v[c] = 1"), (any_value, "c[c] = 1"))
        body = startswith(statement, r"push|.* = ") ? statement * "\n return 1" : "return " * statement
        text = "struct Color\n red::Int\nend\n" * methods * "function f(v::Vector{Int}, c::Color, a::Any)\n $body\nend\n"
        program = make_program(text)
        errors = [(error.line, error.message) for error in check_program(program)["f(Vector{Int}, Color, Any)"].errors]
        julia = load_in_julia(program)
        is_ambiguous = Base.invokelatest() do
            try
                julia.f([1], julia.Color(1), statement == "v[a] = c" ? 1 : [1])
                false
            catch exception
                exception isa MethodError && occursin("is ambiguous", sprint(showerror, exception)) || rethrow()
            end
        end
        @test (methods, statement, [(line, occursin(r" ambiguous for an array, because | none of them accepts fewer types", message)) for (line, message) in errors]) ==
              (methods, statement, is_ambiguous ? [(2, true)] : [])
    end
end

@testset "the errors of a union do not depend on the order of its types" begin
    find_errors(text) = Dict(slot => ([error.message for error in check.errors], check.blocked_by) for (slot, check) in check_program(make_program(text)))
    program = "struct Holder\n shape::Union{Box,Ring}\nend\nfunction hold(shape::Union{Box,Ring})\n return 1\nend\n"
    # In a program from a text, the names give the order of the types in the union. In a store, it comes from the random numbers of the structs.
    for (lost, broken) in (("Box", "Ring"), ("Ring", "Box"))
        checks = find_errors("struct $broken\n inner::$lost\nend\n" * program)
        @test checks["hold(Union{Box,Ring})"] == (["there is no type $lost"], broken)
        @test first(checks["Holder"]) == ["there is no type $lost"]
    end
    checks = find_errors(program)
    @test all(slot -> first(checks[slot]) == ["there is no type Box", "there is no type Ring"], ["hold(Union{Box,Ring})", "Holder"])
end

@testset "a long chain of calls" begin
    text = join("function f$i()\n return f$(i + 1)()\nend\n" for i in 1:10_000) * "function f10001()\n return 1\nend\n"
    program = make_program(text)
    @test check_program(program)["f1()"].result_type == "Int"
end
