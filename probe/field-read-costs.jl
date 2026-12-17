# What does the read of a field cost when the compiler knows the struct and the name, and when it does not? It does the work in Julia, and it builds and runs
# `field-read-costs.c`, which does the same work in the form of the plan.
#
# Run: julia --startup-file=no <path>/field-read-costs.jl
# Each time is for one read, in ns, and the least of many rounds. The structs "with cells" have their own `getproperty`, as the documents of projectured do: each
# field holds a cell, and `x.size` gives what the cell holds. "In turn": 1,000 reads, and the structs and the names come in a fixed order, which the processor
# learns. "By chance": 10,000 reads in an order by chance.
using Random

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
function sum_sizes_by_hand(items)                                       # the two reads without the method
    sum = 0
    for item in items; sum += getfield(item, :size).value::Int; end
    return sum
end
function sum_fields(items, names)
    sum = 0
    for index in eachindex(items); sum += getproperty(items[index], names[index])::Int; end
    return sum
end
function measure(work, items, arguments...)
    work(items, arguments...); least = Inf
    for _ in 1:20
        start = time_ns(); for _ in 1:20; work(items, arguments...); end
        least = min(least, (time_ns() - start) / 20 / length(items))
    end
    return least
end
measure_latest(arguments...) = Base.invokelatest(measure, arguments...)

const IN_JULIA = Dict{Tuple{String,String},Float64}()
Random.seed!(1)
for order in ("in turn", "by chance"), (kind, makers) in (("without cells", plain_structs), ("with cells", cell_structs))
    is_by_chance = order == "by chance"; count = is_by_chance ? 10000 : 1000
    make(structs) = [Base.invokelatest(makers[is_by_chance ? rand(1:structs) : mod1(index, structs)], "a", 1000 + index, 1005 + index) for index in 1:count]
    names = [(is_by_chance ? rand(Bool) : isodd(index)) ? :size : :color for index in 1:count]
    known = make(1)
    IN_JULIA[order, "$kind: the struct and the name are known"] = measure_latest(sum_sizes, known)
    IN_JULIA[order, "$kind: only the struct is known"] = measure_latest(sum_fields, known, names)
    kind == "with cells" && (IN_JULIA[order, "$kind: the struct and the name are known, the two reads without the method"] = measure_latest(sum_sizes_by_hand, known))
    for structs in (1, 4, 20)
        items = Any[make(structs)...]
        IN_JULIA[order, "$kind: $structs structs, only the name is known"] = measure_latest(sum_sizes, items)
        IN_JULIA[order, "$kind: $structs structs, nothing is known"] = measure_latest(sum_fields, items, names)
    end
end

mktempdir() do folder
    run(`clang -O2 -fno-omit-frame-pointer -o $folder/run $(joinpath(@__DIR__, "field-read-costs.c"))`); last_order = nothing
    for line in split(read(`$folder/run`, String), '\n'; keepempty = false)
        order, name, time = split(line, '\t'); theirs = get(IN_JULIA, (order, name), nothing)
        order == last_order || println("\n", rpad(isempty(order) ? "ns" : "ns for each read, $order", 88), lpad("C", 8), lpad("Julia", 9)); last_order = order
        println(rpad(name, 88), lpad(round(parse(Float64, time); digits = 1), 8), lpad(theirs === nothing ? "" : round(theirs; digits = 1), 9))
    end
end
