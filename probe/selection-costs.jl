# What does a call cost that selects its method when the program runs, and what does general code cost? It builds and runs `selection-costs.c`, which has the
# form of the plan, and does the same work in Julia. Each time is for one call, in ns, and the least of many rounds.
# Run: julia --startup-file=no probe/selection-costs.jl [<calls in a row, 10000>]. With more calls, the processor can not learn the order of the types.
using Random

abstract type Item end
for f in (:width, :width_and, :width_box, :meet, :first_width); @eval function $f end; end
for n in 0:399
    T = Symbol(:Item, n)
    @eval struct $T <: Item; size::Int; end
    @eval @noinline width(x::$T) = x.size + $(n % 7)
    @eval @noinline width_and(x::$T, more::Int) = x.size + more + $(n % 7)
    @eval @noinline width_box(x::$T) = x.size + $(1000 + n % 7)           # Julia keeps boxes for the numbers below 512
    @eval first_width(x::$T) = 1
end
first_width(x::Item) = 0
const TYPES = [getfield(Main, Symbol(:Item, n)) for n in 0:399]
for n in 0:399; @eval @noinline meet(a::$(TYPES[n÷20+1]), b::$(TYPES[n%20+1])) = a.size + b.size + $(n % 7); end
@noinline area(x::Item0) = x.size; @noinline area(x::Item1) = x.size + 1
struct Label <: Item; size::Int; end
@noinline is_smaller(a::Int, b::Int) = a < b
@noinline is_smaller(a::Label, b::Label) = a.size < b.size
is_smaller_exact(a::Int, b::Int) = a < b; is_smaller_exact(a::Label, b::Label) = a.size < b.size

sum_direct(items::Vector{Item0}) = (s = 0; for x in items; s += width(x); end; s)
sum_width(items::Vector{Item}) = (s = 0; for x in items; s += width(x)::Int; end; s)
sum_width_and(items::Vector{Item}) = (s = 0; for i in eachindex(items); s += width_and(items[i], i)::Int; end; s)
sum_width_box(items::Vector{Item}) = (s = 0; for x in items; s += width_box(x)::Int; end; s)
sum_meet(items::Vector{Item}) = (s = 0; for i in 2:length(items); s += meet(items[i-1], items[i])::Int; end; s)
sum_area(items::Vector{Item}) = (s = 0; for x in items; s += area(x); end; s)
count_items(items::Vector{Any}) = (s = 0; for x in items; s += x isa Item; end; s)
count_smaller(items::Vector{T}, limit::T) where {T} = (s = 0; for x in items; s += is_smaller_exact(x, limit); end; s)
Base.@nospecializeinfer function count_smaller_general(@nospecialize(items::Vector), @nospecialize(limit))
    s = 0; for i in 1:length(items); s += is_smaller(items[i], limit)::Bool; end; return s
end

const COUNT, ROUNDS = parse(Int, get(ARGS, 1, "10000")), 200
function measure(work, items)
    work(items); least = Inf
    work = Base.inferencebarrier(work)                          # so that the compiler keeps each call
    for _ in 1:ROUNDS; start = time_ns(); work(items); least = min(least, (time_ns() - start) / COUNT); end
    return least
end
const IN_JULIA = Dict{String,Float64}()
Random.seed!(1)
for count in (1, 2, 16, 400)
    items = Item[rand(TYPES[1:count])(1 + i % 100) for i in 1:COUNT]
    count == 1 && (IN_JULIA["direct call through the program table"] = measure(sum_direct, Item0[items...]))
    IN_JULIA["select, $count types"] = measure(sum_width, items)
    IN_JULIA["select, an `Int` as one more argument, $count types"] = measure(sum_width_and, items)
    IN_JULIA["select, the result has no known type, $count types"] = measure(sum_width_box, items)
    count <= 16 && (IN_JULIA["select with two arguments, $count types"] = measure(sum_meet, items))
    count == 2 && (IN_JULIA["a test of the type in the caller, 2 types"] = measure(sum_area, items))
    count == 400 && (IN_JULIA["`isa` an abstract type"] = measure(count_items, Any[items...]))
end
numbers = rand(0:999, COUNT); labels = map(Label, numbers)
IN_JULIA["type parameter, `Int`, exact code"] = measure(x -> count_smaller(x, 500), numbers)
IN_JULIA["type parameter, `Int`, general code"] = measure(x -> count_smaller_general(x, 500), numbers)
IN_JULIA["type parameter, `Label`, exact code"] = measure(x -> count_smaller(x, Label(500)), labels)
IN_JULIA["type parameter, `Label`, general code"] = measure(x -> count_smaller_general(x, Label(500)), labels)
find_methods(list) = Base._which(list; raise = false)
lists = [Tuple{typeof(first_width),T} for T in TYPES]; find_methods(lists[1])
IN_JULIA["first selection, one of 401 methods"] = minimum((s = time_ns(); foreach(find_methods, lists); (time_ns() - s) / length(lists)) for _ in 1:20)

mktempdir() do folder
    run(`clang -O2 -fno-omit-frame-pointer -DCOUNT=$COUNT -o $folder/run $(joinpath(@__DIR__, "selection-costs.c"))`)
    println(rpad("ns for each call", 66), lpad("C", 8), lpad("Julia", 9), lpad("C/Julia", 9))
    for line in split(read(`$folder/run`, String), '\n'; keepempty = false)
        name, time = split(line, '\t'); ours, theirs = parse(Float64, time), pop!(IN_JULIA, name)
        println(rpad(name, 66), lpad(round(ours; digits = 1), 8), lpad(round(theirs; digits = 1), 9), lpad(round(ours / theirs; digits = 2), 9))
    end
end
for (name, time) in IN_JULIA; println(rpad(name, 74), lpad(round(time; digits = 1), 9)); end
