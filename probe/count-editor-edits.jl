# Counts what the commits of a Julia repository change: each changed definition of the folder `source`, by
# kind. It reads the text only. A call counts by the name of the function, so methods with one name in two
# modules count as one function. A function is small when its tree has at most 40 nodes.
# Run: julia --startup-file=no probe/count-editor-edits.jl <path of projectured-julia> [commits]
const R = ARGS[1]; const COMMITS = length(ARGS) > 1 ? ARGS[2] : "400"
git(args...) = read(Cmd(`git -C $R $args`; ignorestatus = true) |> c -> pipeline(c; stderr = devnull), String)
strip_lines(e) = e isa Expr ? Expr(e.head, Any[strip_lines(a) for a in e.args if !(a isa LineNumberNode)]...) : e
sig(e) = e isa Expr && e.head in (:where, :(::)) ? sig(e.args[1]) : e
typename(x) = string(x isa Expr && x.head in (:curly, :<:) ? typename(x.args[1]) : x)
iscall(s) = (s = sig(s); s isa Expr && s.head === :call)
argtype(a) = a isa Expr && a.head === :kw ? argtype(a.args[1]) : a isa Expr && a.head === :... ? argtype(a.args[1]) * "..." : a isa Expr && a.head === :(::) ? string(a.args[end]) : "Any"
function collect!(d, e)
    e isa Expr || return
    if e.head in (:module,); collect!(d, e.args[3])
    elseif e.head in (:toplevel, :block); foreach(a -> collect!(d, a), e.args)
    elseif e.head === :macrocall
        m = string(e.args[1])
        if occursin("@doc", m) || m in ("@inline", "@noinline", "Base.@propagate_inbounds"); collect!(d, e.args[end])
        else; s = findfirst(a -> a isa Expr && a.head === :struct, e.args)
            s !== nothing ? struct!(d, e.args[s], e) : (d[("macro call", first(string(strip_lines(e)), 90))] = (strip_lines(e), nothing)); end
    elseif e.head === :struct; struct!(d, e, e)
    elseif e.head === :abstract; d[("type", typename(e.args[1]))] = (strip_lines(e), nothing)
    elseif e.head === :macro; d[("macro", string(sig(e.args[1]).args[1]))] = (strip_lines(e), nothing)
    elseif e.head in (:function, :(=)) && iscall(e.args[1])
        c = sig(e.args[1]); f = typename(c.args[1]); pos = [a for a in c.args[2:end] if !(a isa Expr && a.head === :parameters)]
        d[("method", f * "(" * join(argtype.(pos), ",") * ")")] = (strip_lines(e), f)
    elseif e.head === :function && e.args[1] isa Symbol; d[("function", string(e.args[1]))] = (strip_lines(e), nothing)
    elseif e.head in (:const, :(=)); d[("constant", string(e.head === :const && e.args[1] isa Expr ? e.args[1].args[1] : e.args[1]))] = (strip_lines(e), nothing)
    elseif e.head in (:using, :import, :export, :public); d[("import or export", string(strip_lines(e)))] = (nothing, nothing)
    else; d[("other", first(string(strip_lines(e)), 90))] = (strip_lines(e), nothing); end
end
fields(e) = [string(strip_lines(a)) for a in e.args[3].args if !(a isa LineNumberNode || a isa String) && !(a isa Expr && a.head in (:function, :macrocall))]
struct!(d, s, whole) = (d[("type", typename(s.args[2]))] = (strip_lines(whole), fields(s)))
defs(t) = (d = Dict{Tuple{String,String},Any}(); try collect!(d, Meta.parseall(t)) catch end; d)
# how many methods each function has now, and how often its name is called
methods_now = Dict{String,Int}(); calls_now = Dict{String,Int}()
walkcalls(e) = if e isa Expr; e.head === :call && e.args[1] isa Symbol && (calls_now[string(e.args[1])] = get(calls_now, string(e.args[1]), 0) + 1); foreach(walkcalls, e.args); end
for (r, _, fs) in walkdir(R * "/source"), f in fs; endswith(f, ".jl") || continue; x = Meta.parseall(read(joinpath(r, f), String)); d = Dict(); collect!(d, x); walkcalls(x)
    for ((k, n), (_, g)) in d; k == "method" && (methods_now[g] = get(methods_now, g, 0) + 1); end; end
counts = Dict{String,Int}(); commits = Dict{String,Int}(); wide = Int[]; callers_body = Int[]; callers_small = Int[]
get_size(e) = e isa Expr ? 1 + sum(get_size, e.args; init = 0) : 1
inc!(k, seen) = (counts[k] = get(counts, k, 0) + 1; k in seen || (push!(seen, k); commits[k] = get(commits, k, 0) + 1))
shas = split(git("log", "--no-merges", "-$COMMITS", "--format=%H", "--", "source"))
for sha in shas
    seen = Set{String}(); old = Dict(); new = Dict()
    for l in split(git("diff-tree", "-r", "--no-commit-id", "--name-only", "--no-renames", sha, "--", "source"), '\n'; keepempty = false)
        endswith(l, ".jl") || continue
        merge!(old, defs(git("show", "$sha^:$l"))); merge!(new, defs(git("show", "$sha:$l")))
    end
    oldnames = Set(g for ((k, _), (_, g)) in old if k == "method"); newsigs = Set(n for ((k, n), _) in new if k == "method")
    for ((k, n), (e, x)) in new
        if !haskey(old, (k, n))
            if k == "method"; m = get(methods_now, x, 0)
                if x in oldnames && any(((kk, v),) -> kk[1] == "method" && v[2] == x && !haskey(new, kk), old); inc!("method: other argument types", seen)
                elseif m >= 2; inc!("method: new, of a function with more methods", seen); push!(wide, m)
                else; inc!("method: new function", seen); end
            else; inc!("$k: new", seen); end
        elseif e != old[(k, n)][1]
            if k == "method"; inc!("method: new body", seen); push!(callers_body, get(calls_now, x, 0)); get_size(e) <= 40 && push!(callers_small, get(calls_now, x, 0))
            elseif k == "type" && x isa Vector; o = old[(k, n)][2]
                if o isa Vector && x == o; inc!("type: changed, same fields", seen)
                elseif o isa Vector && length(x) > length(o) && x[1:length(o)] == o; inc!("type: new field at the end", seen)
                elseif o isa Vector && all(in(x), o); inc!("type: new field in the middle", seen)
                elseif o isa Vector && all(in(o), x); inc!("type: field removed", seen)
                else; inc!("type: field changed", seen); end
            else; inc!("$k: changed", seen); end
        end
    end
    for (k, n) in keys(old); haskey(new, (k, n)) || inc!("$k: removed", seen); end
end
println(length(shas), " commits, newest first from ", git("log", "-1", "--format=%cs", shas[1]), " to ", git("log", "-1", "--format=%cs", shas[end]))
tot = sum(values(counts)); for (k, v) in sort(collect(counts), by = last, rev = true); println(rpad(k, 48), lpad(v, 7), lpad(round(100v / tot, digits = 1), 7), " %   in ", commits[k], " commits"); end
q(v, p) = isempty(v) ? 0 : sort(v)[clamp(ceil(Int, p * length(v)), 1, length(v))]
println("methods of the function that gets a new method: median ", q(wide, .5), ", 90 % ", q(wide, .9), ", largest ", q(wide, 1.0), "; with 10 or more: ", count(>=(10), wide), " of ", length(wide))
println("calls (by name) of the function with the new body: median ", q(callers_body, .5), ", 90 % ", q(callers_body, .9), ", largest ", q(callers_body, 1.0))
println("small functions with a new body: ", length(callers_small), " of ", length(callers_body), "; calls of them by name: median ", q(callers_small, .5), ", 90 % ", q(callers_small, .9), ", largest ", q(callers_small, 1.0), ", sum ", sum(callers_small))
