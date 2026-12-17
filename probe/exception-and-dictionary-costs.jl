# What do exceptions and dictionaries cost in Julia, and which order does a dictionary give?
#
# Run in a project whose manifest has OrderedCollections, such as that of projectured-julia:
#   julia --startup-file=no --project=environment/all <path>/exception-and-dictionary-costs.jl
# Each time is the least of 9 rounds, for one call or one entry. Run it more than once: the order of the objects differs.
const OrderedDict = Base.require(Base.PkgId(Base.UUID("bac558e1-5e72-5ebc-8fee-abe8a469f55d"), "OrderedCollections")).OrderedDict

function measure(work, count, parts = 1)
    work(); least = Inf
    for _ in 1:9
        start = time_ns(); for _ in 1:count; work(); end
        least = min(least, (time_ns() - start) / count / parts)
    end
    return round(least; digits = 1)
end

struct ProbeException <: Exception end
@noinline call_deep(depth, is_thrown) = depth == 0 ? (is_thrown ? throw(ProbeException()) : 1) : call_deep(depth - 1, is_thrown) + 1
call_in_try(depth, is_thrown) = try call_deep(depth, is_thrown) catch exception; exception isa ProbeException ? 0 : rethrow() end
for depth in (1, 10, 100, 1000)
    println(depth, " calls deep: without `try` ", measure(() -> call_deep(depth, false), 20000), " ns, with `try` ", measure(() -> call_in_try(depth, false), 20000),
            " ns, throw and catch ", measure(() -> call_in_try(depth, true), 500), " ns")
end

mutable struct Item; name::String; end
others = [Item("") for _ in 1:rand(1:1000)]                        # the addresses then differ from run to run
println("objects a b c d e f:  ", join((item.name for item in keys(Dict(Item(name) => 1 for name in ("a", "b", "c", "d", "e", "f")))), " "))
println("title width height color font children:  ", join(keys(Dict(name => 1 for name in ("title", "width", "height", "color", "font", "children"))), " "))

fill_table(Table, keys) = (table = Table(); for key in keys; table[key] = 1; end; table)
look_up(table, keys) = (sum = 0; for key in keys; sum += table[key]; end; sum)
walk(table) = (sum = 0; for (_, value) in table; sum += value; end; sum)
delete_and_put(table, keys) = for key in keys; delete!(table, key); table[key] = 1; end
for (kind, make_key) in (("numbers", i -> i * 7919), ("texts", i -> "field_" * string(i)), ("objects", i -> Item(string(i)))), count in (8, 100, 10000)
    keys = [make_key(i) for i in 1:count]; rounds = max(1, 20000 ÷ count)
    for (name, Table) in (("Dict", Dict{eltype(keys),Int}), ("OrderedDict", OrderedDict{eltype(keys),Int}))
        table = fill_table(Table, keys)
        println(count, " ", kind, ", ", name, ": fill ", measure(() -> fill_table(Table, keys), rounds, count), " ns, look up ", measure(() -> look_up(table, keys), rounds, count),
                " ns, walk ", measure(() -> walk(table), rounds, count), " ns, delete and put ", measure(() -> delete_and_put(table, keys), rounds, count),
                " ns, ", round((Base.summarysize(table) - Base.summarysize(keys) + sizeof(keys)) / count; digits = 1), " bytes for each entry without the memory of its key")
    end
end
