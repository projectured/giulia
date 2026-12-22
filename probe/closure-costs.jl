# Runs `closure-costs.c`, and the same work in Julia: 10,000 calls of closures from an array whose elements have the type `Function`, in ns for each
# call, the best of 300 rounds.
#   julia --startup-file=no <path>/closure-costs.jl
const FOLDER = mktempdir()
run(`cc -O3 -march=native -o $FOLDER/closure-costs $(joinpath(@__DIR__, "closure-costs.c"))`)
println("C, in the form of the plan"); run(`$FOLDER/closure-costs`)

mutable struct Item; size::Int; end
const COUNT = 10_000
@eval make_closure(k, limit) = $(foldr((k, rest) -> :(k == $k ? (item -> item.size + limit + $(k % 7)) : $rest), 1:400; init = :(item -> item.size)))
function sum_calls(closures, items)
    sum = 0
    for i in 1:length(closures); sum += closures[i](items[i])::Int; end
    return sum
end
function measure(work) least = Inf; for _ in 1:300; start = time_ns(); work(); least = min(least, (time_ns() - start) / COUNT); end; return round(least, digits = 2) end
println("Julia ", VERSION)
for count in (1, 2, 16, 400)
    items = [Item(1 + i % 100) for i in 1:COUNT]; closures = Function[make_closure(1 + (i * 7919) % count, i % 10) for i in 1:COUNT]
    count == 1 && (exact = [closures...]; println("a call that knows the type of the closure, $count closures\t", measure(() -> sum_calls(exact, items))))
    println("a call of a `Function`, $count closures\t", measure(() -> sum_calls(closures, items)))
end
