# How long do one `push!` and one `popfirst!` take in stock Julia, for a queue of some items? `drop-first-items.c` measures the forms for Giulia.
#   julia --startup-file=no probe/drop-first-items.jl
struct Entry
    number::Int
    first::Any
    second::Any
end
make_item(::Type{Int}, number) = number
make_item(::Type{Entry}, number) = Entry(number, nothing, nothing)

function use_queue!(items::Vector{T}, count) where {T}
    for number in 1:count
        push!(items, make_item(T, number))
        popfirst!(items)
    end
end

for count in (10, 100, 1000, 10_000, 100_000), T in (Int, Entry)
    items = T[make_item(T, number) for number in 1:count]
    use_queue!(items, 1000)
    time = minimum(@elapsed(use_queue!(items, 200_000)) for _ in 1:15) / 200_000
    println(lpad(count, 8), lpad(sizeof(T), 6), lpad(round(time * 1e9; digits = 1), 10), " ns")
end
