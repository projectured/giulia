# Counts two facts of the functions of the editor: whether the methods of one function give one type, and
# for how many lists of exact types Julia compiled each method. The type is what the inference of Julia
# finds for the declared types of the method.
# Run in the folder of projectured-julia, with the compiled packages:
#   julia --startup-file=no --compiled-modules=existing --project=environment/all <path>/count-editor-methods.jl
t0 = time(); using ProjecturedAll; println("load ", round(time() - t0, digits = 1), " s"); flush(stdout)
mods = Set{Module}(); walk(m) = (m in mods && return; push!(mods, m); for n in names(m; all = true); isdefined(m, n) || continue; x = getfield(m, n); x isa Module && parentmodule(x) === m && x !== m && walk(x); end)
for (id, m) in Base.loaded_modules; startswith(id.name, "Projectured") && walk(m); end
own(m) = Base.moduleroot(m.module) in roots; const roots = Set(m for m in mods if parentmodule(m) === m)
table = Dict{Any,Vector{Method}}()
for m in mods, n in names(m; all = true)
    isdefined(m, n) || continue; f = getfield(m, n); f isa Function && parentmodule(f) in mods && !startswith(string(nameof(f)), "#") || continue
    haskey(table, f) && continue; ms = [x for x in methods(f) if own(x)]; isempty(ms) || (table[f] = ms)
end
println(length(table), " functions, ", sum(length, values(table)), " methods"); flush(stdout)
widen(T) = T === Union{} ? nothing : T isa Core.Const ? typeof(T.val) : T
many = [(f, ms) for (f, ms) in table if length(ms) >= 2]; println(length(many), " functions with 2 or more methods, ", sum(x -> length(x[2]), many), " methods"); flush(stdout)
kinds = Dict{String,Int}(); methods_of = Dict{String,Int}(); example = Dict{String,Vector{Any}}(); lone = 0
world = Base.get_world_counter()
for (f, ms) in many
    types = Any[]
    for m in ms
        T = try widen(Core.Compiler.return_type(Tuple{m.sig.parameters...} isa Type && m.sig isa DataType ? m.sig : Base.unwrap_unionall(m.sig) |> s -> Tuple{[p isa TypeVar ? p.ub : p for p in s.parameters]...}, world)) catch; Any end
        T === nothing || push!(types, T)             # a method that only throws gives no type
    end
    u = unique(types)
    k = isempty(u) ? "each method throws" : u == [Any] ? "each method gives Any" : length(u) == 1 ? "one type" : Any in u ? "some give Any" : all(T -> T <: Union{Nothing,first(filter(!=(Nothing), u))}, u) ? "one type or nothing" : "different types"
    kinds[k] = get(kinds, k, 0) + 1; methods_of[k] = get(methods_of, k, 0) + length(ms); push!(get!(example, k, []), (length(ms), nameof(f), first(u, 3)))
end
for (k, v) in sort(collect(kinds), by = last, rev = true)
    println(rpad(k, 24), lpad(v, 5), " functions ", lpad(methods_of[k], 6), " methods   largest: ", join(["$(n) ($c)" for (c, n, _) in first(sort(example[k], by = first, rev = true), 6)], ", "))
end
# For how many lists of exact types did Julia compile each method that has code in the images?
counts = Int[]; big = []
for (f, ms) in table, m in ms
    c = count(x -> x !== nothing && isdefined(x, :cache), Base.specializations(m)); c > 0 && (push!(counts, c); push!(big, (c, nameof(f), length(m.sig isa DataType ? m.sig.parameters : Base.unwrap_unionall(m.sig).parameters) - 1)))
end
sort!(counts); n = length(counts); println(n, " methods have code, for ", sum(counts), " lists of types. Lists for each method: median ", counts[cld(n, 2)], ", 90 % ", counts[cld(9n, 10)], ", 99 % ", counts[cld(99n, 100)], ", largest ", counts[end])
println("largest: ", join(["$f ($c)" for (c, f, _) in first(sort(big, by = first, rev = true), 12)], ", "))
