# How fast are the functions of the folder library-of-arrays/ beside those of Julia, and which order do the additions of `sum(f, items)` have in Julia?
#
# Stock Julia runs both. The first table has the time of one call. The second one says for some functions `f` how many of 100 lists with 16 to 5,609
# items get the sum that one order of the additions gives. LLVM decides about this order: it adds in rows when it can put the function into rows.
#
# Run: julia --startup-file=no probe/library-of-arrays-times.jl
include(joinpath("library-of-arrays", "LoadLibrary.jl"))

# The times

struct Item
    name::String
    size::Int
end
const L = Library

"The least time of one call in ns, in rounds of 20 calls for 30 ms. Each call gets new values, because some calls change them."
function find_least_time(called, make)
    called(make())
    least, stop = Inf, time() + 0.03
    while time() < stop
        values = [make() for _ in 1:20]
        start = time_ns()
        foreach(value -> Base.donotdelete(called(value)), values)
        least = min(least, (time_ns() - start) / 20)
    end
    return least
end

"Print one row: the time of Julia and our time against it, for 10 and for 10,000 items."
function print_row(name, julia, own, make)
    parts = map((10, 10_000)) do n
        a, b = find_least_time(julia, () -> make(n)), find_least_time(own, () -> make(n))
        a = min(a, find_least_time(julia, () -> make(n)))
        "$(lpad(round(a; sigdigits = 3), 10)) $(lpad(round(b / a; digits = 2), 6))"
    end
    println(rpad(name, 46), join(parts, " |"))
end
ints(n) = rand(1:1000, n); floats(n) = randn(n); texts(n) = ["name $(rand(1:1000))" for _ in 1:n]; items(n) = [Item("a$(rand(1:99))", rand(1:1000)) for _ in 1:n]
println(rpad("ns for one call, and own / Julia", 46), "  10 items          | 10,000 items")
print_row("in(0, list of Int)", v -> 0 in v, v -> L.in(0, v), ints)
print_row("collect(range)", n -> collect(1:n[1]), n -> L.collect(1:n[1]), n -> [n])
print_row("vcat(a, b)", v -> vcat(v, v), v -> L.vcat(v, v), ints)
print_row("append!(a, b)", v -> append!(v, v), v -> L.append!(v, v), ints)
print_row("deleteat!(a, 1)", v -> deleteat!(v, 1), v -> L.deleteat!(v, 1), ints)
print_row("deleteat!(a, 1:5)", v -> deleteat!(v, 1:5), v -> L.deleteat!(v, 1:5), ints)
print_row("empty!(a)", v -> empty!(v), v -> L.empty!(v), ints)
print_row("reverse(a)", v -> reverse(v), v -> L.reverse(v), ints)
print_row("fill(0, n)", v -> fill(0, v[1]), v -> L.fill(0, v[1]), n -> [n])
print_row("any(closure, a)", v -> any(x -> x < 0, v), v -> L.any(x -> x < 0, v), ints)
print_row("filter(closure, a)", v -> filter(x -> x > 500, v), v -> L.filter(x -> x > 500, v), ints)
print_row("map(closure, items)", v -> map(x -> x.size, v), v -> L.map(x -> x.size, v), items)
print_row("findfirst(closure, a)", v -> findfirst(x -> x < 0, v), v -> L.findfirst(x -> x < 0, v), ints)
print_row("sum(a) of Int", v -> sum(v), v -> L.sum(v), ints)
print_row("sum(a) of Float64", v -> sum(v), v -> L.sum(v), floats)
print_row("sum(closure, items)", v -> sum(x -> x.size, v), v -> L.sum(x -> x.size, v), items)
print_row("maximum(a) of Int", v -> maximum(v), v -> L.maximum(v), ints)
print_row("maximum(a) of Float64", v -> maximum(v), v -> L.maximum(v), floats)
print_row("sort!(a) of Int", v -> sort!(v), v -> L.sort!(v), ints)
print_row("sort!(a) of Float64", v -> sort!(v), v -> L.sort!(v), floats)
print_row("sort!(a) of String", v -> sort!(v), v -> L.sort!(v), texts)
print_row("sort!(items; by = closure)", v -> sort!(v; by = x -> x.size), v -> L.sort!(v; by = x -> x.size), items)
print_row("sortperm(a) of Int", v -> sortperm(v), v -> L.sortperm(v), ints)
print_row("unique(a) of Int", v -> unique(v), v -> L.unique(v), ints)
print_row("unique(a) of String", v -> unique(v), v -> L.unique(v), texts)
print_row("searchsortedlast(a, x)", v -> searchsortedlast(v, 500), v -> L.searchsortedlast(v, 500), n -> sort!(ints(n)))
print_row("argmin(a) of Int", v -> argmin(v), v -> L.argmin(v), ints)

# The order of the additions

println()
struct Box
    width::Float64
    height::Float64
end

mutable struct Label
    name::String
    width::Float64
end

"The sum one after the other, in halves of at most 1,024 values."
function add_in_order(values, from = 1, to = length(values))
    to - from < 1024 && return foldl(+, view(values, from:to))
    middle = from + (to - from) >> 1
    return add_in_order(values, from, middle) + add_in_order(values, middle + 1, to)
end

"Print how many lists have the sum of each order in Julia."
function print_orders(name, change, make; T = Base.typeof(make()))
    order = rows = both = other = 0
    for n in [16:80; 100:37:1000; 1100:501:6000]
        items = T[make() for _ in 1:n]
        given, values = sum(change, items), Float64[change(item) for item in items]
        is_in_order, is_in_rows = given === add_in_order(values), given === Library.add_list(values)
        is_in_order && is_in_rows ? (both += 1) : is_in_order ? (order += 1) : is_in_rows ? (rows += 1) : (other += 1)
    end
    println(rpad(name, 58), "one after the other $order, rows of 8 $rows, both $both, neither $other")
end
offset = 0.3
print_orders("x -> 2.1x, a list of Float64", x -> 2.1x, randn)
print_orders("abs, a list of Float64", abs, randn)
print_orders("sin, a list of Float64", sin, randn)
print_orders("x -> x / 7, a list of Int", x -> x / 7, () -> rand(1:1000))
print_orders("a condition, a list of Float64", x -> x > 0 ? x : 0.1, randn)
print_orders("a field of an immutable struct", box -> box.width, () -> Box(randn(), 1.0))
print_orders("a product of two fields of an immutable struct", box -> box.width * box.height, () -> Box(randn(), randn()))
print_orders("a field of a mutable struct", label -> label.width, () -> Label("a", randn()))
print_orders("a field of a value in a list of Any", label -> label.width, () -> Label("a", randn()); T = Any)
print_orders("a global variable that is no constant", x -> x + offset, randn)
const NAMES = Dict(i => randn() for i in 1:1000)
print_orders("a value from a dictionary", i -> NAMES[i], () -> rand(1:1000))
