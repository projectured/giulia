# Fault 333, found on main 4390470ac and on `compare-forms` 8867b2d33. The definitions that a run needs, when a method with a type parameter stands between them and the test:
#
# - `giulia merge a b --only test_a --with-used` brings what the merged definitions use. For `use(x::T, y::T) where {T}` with `x == y`, it leaves the own `==` of the struct behind. The answer has no error, and the
#   test then gives another result in the target. The same is so for each own method of a function of the language, for an own `convert` that a place with the type `T` calls, and for the types below `T`.
# - `giulia compare a b --reached-by test_a` has each change that can move the result of the test (decision 225). It leaves out the same definitions. This option is not on `main` yet, so the test checks it only when
#   the server has it.
#
# Both searches read the slots of the general code of the method, which has the type parameter in the place of the type. The code that the run takes has the type and names the method. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ReachedThroughTypeParameter.jl

load_helpers("NewServerUse")

const OWN_START = """
    struct Own
        size::Int
    end

    """

make_method(head, value) = "function $head\n    return $value\nend\n"

# The use, the definitions beside the method, the value of the test, the method, its text after the edit, and its slot. With the first method, the value is `true` in stock Julia. With the second one or without a method,
# it is `false`, or there is an exception.
const OWN_METHODS = [
    ("x == y", "function use(x::T, y::T) where {T}\n    return x == y\nend\n", "use(Own(1), Own(2))", make_method.("Base.:(==)(a::Own, b::Own)::Bool", ("a.size + 1 == b.size", "a.size == b.size"))..., "==(Own, Own)"),
    ("an array of T == another one", "function use(x::Vector{T}, y::Vector{T}) where {T}\n    return x == y\nend\n", "use([Own(1)], [Own(2)])",
     make_method.("Base.:(==)(a::Own, b::Own)::Bool", ("a.size + 1 == b.size", "a.size == b.size"))..., "==(Own, Own)"),
    ("x < y", "function use(x::T, y::T) where {T}\n    return x < y\nend\n", "use(Own(2), Own(1))", make_method.("Base.isless(a::Own, b::Own)::Bool", ("a.size > b.size", "a.size < b.size"))..., "isless(Own, Own)"),
    ("x + y", "function use(x::T, y::T) where {T}\n    return (x + y).size\nend\n", "use(Own(1), Own(2)) == 3", make_method.("Base.:(+)(a::Own, b::Own)", ("Own(a.size + b.size)", "Own(0)"))..., "+(Own, Own)"),
    ("length(x)", "function use(x::T) where {T}\n    return length(x)\nend\n", "use(Own(1)) == 1", make_method.("Base.length(a::Own)::Int", ("a.size", "0"))..., "length(Own)"),
    ("x[1]", "function use(x::T) where {T}\n    return x[1]\nend\n", "use(Own(1)) == 1", make_method.("Base.getindex(a::Own, place::Int)::Int", ("place", "0"))..., "getindex(Own, Int)"),
    ("x.size", "function use(x::T) where {T}\n    return x.size\nend\n", "use(Own(1)) == 2", make_method.("Base.getproperty(a::Own, name::Symbol)", ("2 * getfield(a, name)", "getfield(a, name)"))..., "getproperty(Own, Symbol)"),
    ("a text of x", "function use(x::T) where {T}\n    return \"\$x\"\nend\n", "use(Own(1)) == \"a\"", make_method.("Base.show(io::IO, a::Own)", ("print(io, \"a\")", "print(io, \"b\")"))..., "show(IO, Own)"),
    ("hash(x)", "function use(x::T) where {T}\n    return hash(x, UInt64(1))\nend\n", "use(Own(1)) == UInt64(3)", make_method.("Base.hash(a::Own, seed::UInt64)::UInt64", ("UInt64(3)", "UInt64(4)"))..., "hash(Own, UInt64)"),
    ("a loop over x", "function Base.iterate(a::Own, state)\n    return nothing\nend\n\nfunction use(x::T) where {T}\n    total = 0\n    for item in x\n        total = total + item\n    end\n    return total\nend\n", "use(Own(1)) == 1",
     make_method.("Base.iterate(a::Own)", ("(a.size, 0)", "(0, 0)"))..., "iterate(Own)"),
    ("a variable of the type T", "function use(::Type{T}, value) where {T}\n    result::T = value\n    return result\nend\n", "use(Own, 3).size == 3", make_method.("Base.convert(::Type{Own}, size::Int)::Own", ("Own(size)", "Own(0)"))...,
     "convert(Type{Own}, Int)"),
    ("a result of the type T", "function use(::Type{T}, value)::T where {T}\n    return value\nend\n", "use(Own, 3).size == 3", make_method.("Base.convert(::Type{Own}, size::Int)::Own", ("Own(size)", "Own(0)"))..., "convert(Type{Own}, Int)"),
    ("T[value]", "function use(::Type{T}, value) where {T}\n    return T[value]\nend\n", "use(Own, 3)[1].size == 3", make_method.("Base.convert(::Type{Own}, size::Int)::Own", ("Own(size)", "Own(0)"))..., "convert(Type{Own}, Int)"),
    ("push! to an array of T", "function use(items::Vector{T}, value) where {T}\n    push!(items, value)\n    return items\nend\n", "use(Own[], 3)[1].size == 3",
     make_method.("Base.convert(::Type{Own}, size::Int)::Own", ("Own(size)", "Own(0)"))..., "convert(Type{Own}, Int)"),
    ("a field of the type T", "struct Cell{T}\n    value::T\nend\n\nfunction use(::Type{T}, value) where {T}\n    return Cell{T}(value)\nend\n", "use(Own, 3).value.size == 3",
     make_method.("Base.convert(::Type{Own}, size::Int)::Own", ("Own(size)", "Own(0)"))..., "convert(Type{Own}, Int)"),
    ("a function as a value", "function use(x::T, y::T) where {T}\n    return x == y\nend\n\nfunction apply(action::Function, x, y)::Bool\n    return action(x, y)\nend\n", "apply(use, Own(1), Own(2))",
     make_method.("Base.:(==)(a::Own, b::Own)::Bool", ("a.size + 1 == b.size", "a.size == b.size"))..., "==(Own, Own)"),
    ("subtypes(T)", "abstract type Shape end\n\nstruct Circle <: Shape\n    size::Int\nend\n\nfunction use(::Type{T}) where {T}\n    return length(subtypes(T))\nend\n", "use(Shape) == 2", "struct Square <: Shape\n    size::Int\nend\n",
     "struct Square\n    size::Int\nend\n", "Square"),
    ("subtypes of a type that is a value", "abstract type Shape end\n\nstruct Circle <: Shape\n    size::Int\nend\n\nfunction use(type::DataType)\n    return length(subtypes(type))\nend\n", "use(Shape) == 2", "struct Square <: Shape\n    size::Int\nend\n",
     "struct Square\n    size::Int\nend\n", "Square")]

make_test(value) = "function test_a()::Bool\n    return $value\nend\n"

@testset "stock Julia gives the value of the test only with the first method: $title" for (title, use, value, method, other_method, _) in OWN_METHODS
    has_value(text) = try
        space = Module()
        Core.eval(space, :(using InteractiveUtils: subtypes))
        include_string(space, OWN_START * use * text * make_test(value))
        Base.invokelatest(() -> getglobal(space, :test_a)())
    catch
        false
    end
    # Julia does not have the types of a module that nothing binds in `subtypes`, so the two programs with it are only for the servers.
    startswith(title, "subtypes") || @test (has_value(method), has_value(other_method), has_value("")) == (true, false, false)
end

@testset "a definition behind a method with a type parameter comes with a test" begin
    mktempdir() do folder
        with_new_server(folder) do send
            passes(branch) = contains(last(send("test", branch, "--all")), "\"passed\": 1, \"problems\": [], \"blocked\": []")
            for (index, (title, use, value, method, other_method, slot)) in enumerate(OWN_METHODS)
                source, edited, target = "source-$index", "edited-$index", "target-$index"
                foreach(branch -> send("branch", branch, "main"), (source, target))
                @test first(send("set", source; input = join((OWN_START * use, method, make_test(value)), "\n"))) == 0
                @test passes(source)
                send("branch", edited, source)
                @test first(send("set", edited; input = other_method)) == 0
                @test !passes(edited)
                @testset "merge --with-used: $title" begin
                    code, answer = send("merge", source, target, "--only", "test_a", "--with-used", "--all")
                    @test code == 0 && contains(answer, "\"slot\": \"$slot\"")
                    @test passes(target)
                end
                code, answer = send("compare", source, edited, "--reached-by", "test_a", "--names", "--all")
                # A server without the option does not take the words.
                code == 0 || continue
                @testset "compare --reached-by: $title" begin
                    @test contains(answer, "\"$slot\"")
                end
            end
        end
    end
end
