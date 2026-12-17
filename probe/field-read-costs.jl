# What does the read of a field cost in Julia, when the compiler knows the struct and the name, and when it does not?
#
# Run: julia --startup-file=no <path>/field-read-costs.jl
# Each time is the least of 9 rounds, for one read. The structs "with cells" have their own `getproperty`, as the documents of
# projectured do: each field holds a cell, and `x.size` gives what the cell holds.
mutable struct Cell; value::Any; end
const plain_structs = Any[]; const cell_structs = Any[]
for number in 1:20
    plain, with_cells = Symbol(:Plain, number), Symbol(:WithCells, number)
    @eval begin
        struct $plain; title::String; size::Int; color::Int; end
        struct $with_cells; title::Cell; size::Cell; color::Cell; end
        Base.getproperty(x::$with_cells, name::Symbol) = name === :selection ? nothing : getfield(x, name).value
        push!(plain_structs, (title, size, color) -> $plain(title, size, color))
        push!(cell_structs, (title, size, color) -> $with_cells(Cell(title), Cell(size), Cell(color)))
    end
end

function sum_sizes(items)
    sum = 0
    for item in items; sum += item.size::Int; end
    return sum
end
function sum_fields(items, names)
    sum = 0
    for index in eachindex(items); sum += getproperty(items[index], names[index])::Int; end
    return sum
end
function measure(work, items, arguments...)
    work(items, arguments...); least = Inf
    for _ in 1:9
        start = time_ns(); for _ in 1:200; work(items, arguments...); end
        least = min(least, (time_ns() - start) / 200 / length(items))
    end
    return round(least; digits = 1)
end

for (kind, makers) in (("without cells", plain_structs), ("with cells", cell_structs))
    known = [Base.invokelatest(makers[1], "a", index, index) for index in 1:1000]; names = [isodd(index) ? :size : :color for index in 1:1000]
    println(kind, ": the struct and the name are known ", Base.invokelatest(measure, sum_sizes, known), " ns, only the struct ", Base.invokelatest(measure, sum_fields, known, names), " ns")
    for count in (1, 4, 20)
        items = Any[Base.invokelatest(makers[mod1(index, count)], "a", index, index) for index in 1:1000]
        println("  ", count, " structs, not known: with a known name ", Base.invokelatest(measure, sum_sizes, items), " ns, without it ", Base.invokelatest(measure, sum_fields, items, names), " ns")
    end
end
