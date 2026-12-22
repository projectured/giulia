# What does an operation with values of open types cost, such as `a + b` and `items[i]`, and a call with a keyword, and `invoke`? It builds and runs
# `operation-costs.c`, which has the form of the plan, and does the same work with the same values in Julia. Each time is for one operation, in ns, and the
# least of many rounds. Each result is compared: the bits and the type of each sum, and the count of each comparison.
#
# Run: julia --startup-file=no probe/operation-costs.jl
struct Money; cents::Int; end
Base.:+(a::Money, b::Money) = Money(a.cents + b.cents)
Base.isless(a::Money, b::Money) = a.cents < b.cents
Base.:<(a::Money, b::Money) = a.cents < b.cents
struct List; items::Vector{Any}; end
Base.length(x::List) = length(x.items)
Base.getindex(x::List, i::Int) = x.items[i]
abstract type Item end
for n in 0:15
    T = Symbol(:Item, n)
    @eval struct $T <: Item; size::Int; end
    @eval @noinline row(x::$T; indent::Int = 2) = x.size + indent + $(n % 7)
end
@noinline read_exact(x::Item0) = x.size + 1
@noinline read_default(@nospecialize(x)) = (x::Item0).size + 1
@noinline read_default(x::Item0) = 0                                      # the special method, which `invoke` does not take
@noinline read_item(@nospecialize(x::Item)) = (x::Item0).size + 1
@noinline read_item(x::Item0) = 0

const NUMBERS = [Int, Int32, Int16, Int8, UInt64, UInt32, UInt16, UInt8, Float64, Float32]
const ITEMS = [getfield(Main, Symbol(:Item, n)) for n in 0:15]
const COUNT, ROUNDS = 10000, 300
const STATE = Ref{UInt32}(1)
function choose(count)                                                    # the same numbers as in C
    x = STATE[]; x ⊻= x << 13; x ⊻= x >> 17; x ⊻= x << 5; STATE[] = x
    return Int((UInt64(x) * count) >> 32)
end
make_number(T, n) = T <: Integer ? n % T : T(n + 0.25)
get_bits(x::Money) = UInt64(12) * (x.cents % UInt64)
get_bits(x) = UInt64(findfirst(==(typeof(x)), NUMBERS)) * UInt64(reinterpret(Dict(1 => UInt8, 2 => UInt16, 4 => UInt32, 8 => UInt64)[sizeof(x)], x))
add_bits(out, first) = (sum = UInt64(0); for i in first:COUNT; sum += get_bits(out[i]); end; sum)

add_all(items, out) = (for i in 2:length(items); out[i] = items[i-1] + items[i]; end; 0)
count_less(items) = (count = 0; for i in 2:length(items); count += (items[i-1] < items[i])::Bool; end; count)
sum_lengths(items) = (sum = 0; for x in items; sum += length(x)::Int; end; sum)
index_all(items, out) = (for i in 1:length(items); out[i] = items[i][1 + ((i - 1) & 3)]; end; 0)
sum_rows(items) = (sum = 0; for x in items; sum += row(x)::Int; end; sum)
sum_rows_indent(items) = (sum = 0; for i in 1:length(items); sum += row(items[i]; indent = i - 1)::Int; end; sum)
sum_exact(items::Vector{Item0}) = (sum = 0; for x in items; sum += read_exact(x); end; sum)
sum_invoke(items) = (sum = 0; for x in items; sum += invoke(read_default, Tuple{Any}, x)::Int; end; sum)
sum_invoke_tested(items) = (sum = 0; for x in items; sum += invoke(read_item, Tuple{Item}, x)::Int; end; sum)

function measure(work, arguments...)
    work(arguments...); least = Inf; work = Base.inferencebarrier(work)      # so that the compiler keeps each call
    for _ in 1:ROUNDS; start = time_ns(); work(arguments...); least = min(least, (time_ns() - start) / COUNT); end
    return least
end
const IN_JULIA = Dict{String,Tuple{Float64,UInt64}}()
out = Vector{Any}(undef, COUNT)
for (kind, name) in enumerate(["two `Int`", "two `Float64`", "`Int` or `Float64`, by chance", "ten types of numbers, by chance", "a struct of the program"])
    STATE[] = 1
    items = Any[(T = kind == 1 ? Int : kind == 2 ? Float64 : kind == 3 ? (choose(2) == 1 ? Float64 : Int) : kind == 4 ? NUMBERS[choose(10)+1] : Money; n = 1000 + choose(1000); T === Money ? Money(n) : make_number(T, n)) for _ in 1:COUNT]
    time = measure(add_all, items, out); IN_JULIA["`a + b`, $name"] = (time, add_bits(out, 2))
    IN_JULIA["`a < b`, $name"] = (measure(count_less, items), count_less(items))
end
const ARRAYS = [Any[T === Any ? Any[1000 + 10n + i for i in 0:3+n%8] : [make_number(T, 1000 + 10n + i) for i in 0:3+n%8] for T in (Int, Float64, UInt8, Any)] for n in 0:63]
const LISTS = [List(arrays[4]) for arrays in ARRAYS]
for (kind, name) in enumerate(["`Vector{Int}`", "`Vector{Any}`", "four types of arrays, by chance", "a struct of the program"])
    STATE[] = 1
    items = Any[(k = kind == 1 ? 0 : kind == 2 ? 3 : kind == 3 ? choose(4) : 4; n = choose(64); k == 4 ? LISTS[n+1] : ARRAYS[n+1][k+1]) for _ in 1:COUNT]
    IN_JULIA["`length(x)`, $name"] = (measure(sum_lengths, items), sum_lengths(items))
    time = measure(index_all, items, out); IN_JULIA["`x[i]`, $name"] = (time, add_bits(out, 1))
end
for count in (1, 2, 16)
    STATE[] = 1
    items = Any[ITEMS[choose(count)+1](1 + (i - 1) % 100) for i in 1:COUNT]
    IN_JULIA["`row(x)`, no keyword, $count types"] = (measure(sum_rows, items), sum_rows(items))
    IN_JULIA["`row(x; indent = i)`, $count types"] = (measure(sum_rows_indent, items), sum_rows_indent(items))
    if count == 1
        exact = Item0[items...]; IN_JULIA["a call with an exact type"] = (measure(sum_exact, exact), sum_exact(exact))
        IN_JULIA["`invoke` with the written type `Any`"] = (measure(sum_invoke, items), sum_invoke(items))
        IN_JULIA["`invoke` with an abstract type, which the caller tests"] = (measure(sum_invoke_tested, items), sum_invoke_tested(items))
    end
end

mktempdir() do folder
    program = joinpath(folder, "run"); run(`clang -O2 -fno-omit-frame-pointer -Wall -Wextra -o $program $(joinpath(@__DIR__, "operation-costs.c"))`)
    names = String[]; times = Dict{Tuple{String,String},Float64}(); wrong = 0
    for line in split(read(`$program`, String), '\n'; keepempty = false)
        name, form, time, result = split(line, '\t'); name in names || push!(names, name)
        times[(name, form)] = min(get(times, (name, form), Inf), parse(Float64, time))
        parse(UInt64, result) == IN_JULIA[name][2] || (wrong += 1; println("WRONG: $name, $form gives $result, and Julia gives $(IN_JULIA[name][2])"))
    end
    println(rpad("ns for each operation", 58), join(lpad.(["today", "row", "slot", "caller", "number", "Julia"], 9)))
    for name in names
        cells = [haskey(times, (name, form)) ? string(round(times[(name, form)]; digits = 1)) : "" for form in ("today", "row", "slot", "caller", "number")]
        println(rpad(name, 58), join(lpad.([cells; string(round(IN_JULIA[name][1]; digits = 1))], 9)))
    end
    println(wrong, " results differ from Julia")
    sizes = Dict(split(line)[4] => parse(Int, split(line)[2]; base = 16) for line in eachline(`nm -S $program`) if length(split(line)) == 4)
    println("bytes of the caller with `a + b`: ", sizes["add_slot"], " with a call, ", sizes["add_caller"], " with the test; with `a < b`: ", sizes["less_slot"], " and ", sizes["less_caller"])
end
