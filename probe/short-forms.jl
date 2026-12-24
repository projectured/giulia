# Do the short forms of the library, `==(x)`, `!test` and `f ∘ g`, give what those of stock Julia give? The module has the text of the library.
#   julia --startup-file=no probe/short-forms.jl [calls]
module Library

struct Fix2{F,T} <: Function
    f::F
    x::T
end
function (waiting::Fix2)(value)
    return waiting.f(value, waiting.x)
end
for name in (:(==), :!=, :<, :<=, :>, :>=)
    # A method of the function of Julia would take the place of the one to compare with, so the comparison has a function of its own.
    @eval make_test(::typeof($name), value) = Fix2($name, value)
end

struct ComposedFunction{O,I} <: Function
    outer::O
    inner::I
end
function (composed::ComposedFunction)(value)
    return composed.outer(composed.inner(value))
end
function (composed::ComposedFunction)(value, other)
    return composed.outer(composed.inner(value, other))
end
compose(outer, inner) = ComposedFunction(outer, inner)
negate(test::Function) = ComposedFunction(!, test)
negate(test::ComposedFunction{typeof(!)}) = test.inner

end

using Random

struct Color
    red::Int
end
Base.:(==)(a::Color, b::Color) = a.red == b.red
Base.isless(a::Color, b::Color) = a.red < b.red

const COMPARISONS = (==, !=, <, <=, >, >=)
const FUNCTIONS = (isempty, length, sqrt, string, !, -, iszero, isodd, first, ==(1), !isempty)

make_value(random) = rand(random, (() -> rand(random, -2:2), () -> rand(random, (0.0, -0.0, 1.5, NaN, Inf)), () -> rand(random, ("", "a", "b")), () -> rand(random, ('a', 'b')),
                                   () -> rand(random, Bool), () -> nothing, () -> Color(rand(random, 0:2)), () -> rand(random, 0:2, rand(random, 0:2)), () -> (1, rand(random, 0:1)),
                                   () -> rand(random, (:a, :b)), () -> Any[1, "a"], () -> Int))()

"The value of a call, or the exception that it throws, with its type. The names of the module do not count."
function run_call(call)
    try
        value = call()
        return (typeof(value), repr(value))
    catch exception
        return (typeof(exception), exception isa MethodError ? (exception.f, repr(exception.args)) : sprint(showerror, exception))
    end
end

function compare_forms(random, count)
    counts = Dict{String,NTuple{3,Int}}()
    function compare(form, own, julia)
        a, b = run_call(own), run_call(julia)
        calls, thrown, different = get(counts, form, (0, 0, 0))
        a == b || different >= 3 || println("  ", form, ": ", a, "\n  Julia: ", b)
        counts[form] = (calls + 1, thrown + (b[1] <: Exception), different + (a != b))
    end
    for _ in 1:count
        value, other = make_value(random), make_value(random)
        comparison, f, g, h = rand(random, COMPARISONS), rand(random, FUNCTIONS), rand(random, FUNCTIONS), rand(random, FUNCTIONS)
        own, julia = Library.make_test(comparison, other), comparison(other)
        compare("==(x)", () -> own(value), () -> julia(value))
        compare("the fields of ==(x)", () -> (own.f, own.x), () -> (julia.f, julia.x))
        compare("!f", () -> Library.negate(f)(value), () -> (!f)(value))
        compare("!f with two values", () -> Library.negate(comparison)(value, other), () -> (!comparison)(value, other))
        compare("!(!f)", () -> Library.negate(Library.negate(f)) === f, () -> !(!f) === f)
        compare("!(==(x))", () -> Library.negate(own)(value), () -> (!julia)(value))
        compare("f ∘ g", () -> Library.compose(f, g)(value), () -> (f ∘ g)(value))
        compare("f ∘ g ∘ h", () -> Library.compose(Library.compose(f, g), h)(value), () -> (f ∘ g ∘ h)(value))
        compare("!f ∘ g", () -> Library.compose(Library.negate(f), g)(value), () -> (!f ∘ g)(value))
        compare("findfirst(==(x), items)", () -> findfirst(own, Any[other, value, other]), () -> findfirst(julia, Any[other, value, other]))
    end
    return counts
end

random = MersenneTwister(1)
for (form, (calls, thrown, different)) in sort!(collect(compare_forms(random, parse(Int, get(ARGS, 1, "10000")))))
    println(rpad(form, 28), lpad(calls, 8), " calls ", lpad(thrown, 8), " throw ", lpad(different, 8), " different")
end
println("a wrong count of values:")
own, julia = Library.make_test(==, 1), ==(1)
for (form, a, b) in (("==(1)()", () -> own(), () -> julia()), ("==(1)(1, 2)", () -> own(1, 2), () -> julia(1, 2)), ("(!isempty)()", () -> Library.negate(isempty)(), () -> (!isempty)()),
                     ("(!isempty)(1, 2)", () -> Library.negate(isempty)(1, 2), () -> (!isempty)(1, 2)), ("(!max)(1, 2, 3)", () -> Library.negate(max)(1, 2, 3), () -> (!max)(1, 2, 3)))
    println("  ", rpad(form, 18), first(run_call(a)), " and in Julia ", first(run_call(b)))
end
