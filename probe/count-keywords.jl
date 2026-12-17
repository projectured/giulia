# How do the sources of the projectured editor use keyword arguments, tuples and a variable number of arguments? The parser of Julia
# reads each file, and this program counts forms in the trees.
#
# Run: julia --startup-file=no <path>/count-keywords.jl <folder of projectured-julia>/source
# A function is its last name, so two functions with one name in two modules count as one. A call in a macro call counts as it is written.
const keywords_of_calls = Dict{Symbol,Dict{Vector{Symbol},Int}}()   # a function => each set of keywords, and the number of calls with it
const methods_with_keywords = Dict{Symbol,Vector{Int}}()            # a function => the number of keywords of each method
const counts = Dict{String,Int}()
count_form!(name) = counts[name] = get(counts, name, 0) + 1

get_last_name(name) = name isa Symbol ? name : name isa Expr && name.head === :. && name.args[2] isa QuoteNode && name.args[2].value isa Symbol ? name.args[2].value : nothing
get_keyword_name(part) = part isa Symbol ? part : part isa Expr && part.head === :kw ? get_keyword_name(part.args[1]) : part isa Expr && part.head === :(::) ? get_keyword_name(part.args[1]) :
                         part isa Expr && part.head === :... ? Symbol("...") : part isa Expr && part.head === :. ? get_last_name(part) : nothing
function find_keywords(call::Expr)
    names = Symbol[]
    for part in call.args[2:end]
        part isa Expr || continue
        part.head === :parameters && append!(names, filter(!isnothing, get_keyword_name.(part.args)))
        part.head === :kw && push!(names, something(get_keyword_name(part), Symbol("?")))
    end
    return sort!(unique(names))
end
function find_signature(head)                                       # the call in `f(x; a = 1)::Int where {T}`
    while head isa Expr && head.head in (:where, :(::)); head = head.args[1]; end
    return head isa Expr && head.head === :call ? head : nothing
end
function walk(tree, is_signature = false)
    tree isa Expr || return
    if tree.head === :function || (tree.head === :(=) && find_signature(tree.args[1]) !== nothing)
        signature = find_signature(tree.args[1])
        if signature !== nothing
            names = find_keywords(Expr(:call, signature.args[1], filter(part -> part isa Expr && part.head === :parameters, signature.args[2:end])...)); name = get_last_name(signature.args[1])
            name !== nothing && !isempty(names) && push!(get!(methods_with_keywords, name, Int[]), length(names))
            any(part -> part isa Expr && (part.head === :... || part.head === :(::) && part.args[end] isa Expr && part.args[end].head === :curly && part.args[end].args[1] === :Vararg), signature.args[2:end]) && count_form!("methods with a variable number of arguments")
            foreach(part -> walk(part), signature.args[2:end]); foreach(part -> walk(part), tree.args[2:end])
            return
        end
    end
    if tree.head === :call
        names = find_keywords(tree); name = get_last_name(tree.args[1])
        if name !== nothing && !isempty(names)
            sets = get!(keywords_of_calls, name, Dict{Vector{Symbol},Int}()); sets[names] = get(sets, names, 0) + 1
        end
        any(part -> part isa Expr && part.head === :..., tree.args[2:end]) && count_form!("calls that spread a list into the arguments")
    end
    tree.head === :tuple && !isempty(tree.args) && (any(part -> part isa Expr && part.head in (:(=), :parameters), tree.args) ? count_form!("named tuples") : count_form!("tuples"))
    tree.head === :string && count_form!("texts with values in them")
    foreach(part -> walk(part), tree.args)
end
for (folder, _, files) in walkdir(ARGS[1]), file in files
    endswith(file, ".jl") && walk(Meta.parseall(read(joinpath(folder, file), String)))
end
get_part(sorted, share) = sorted[clamp(ceil(Int, share * length(sorted)), 1, length(sorted))]
own = filter(entry -> haskey(methods_with_keywords, entry[1]), keywords_of_calls)
sets = sort!([length(value) for value in values(own)]); calls = sum(sum(values(value)) for value in values(own))
println(length(methods_with_keywords), " functions of the editor have keywords, in ", sum(length, values(methods_with_keywords)), " methods")
println(calls, " calls with keywords of ", length(own), " of them; different sets of keywords for each function: median ", get_part(sets, 0.5), ", 90 % ", get_part(sets, 0.9), ", 99 % ", get_part(sets, 0.99), ", most ", sets[end], "; all ", sum(sets))
println("the most sets: ", join(["$(name) $(length(value))" for (name, value) in sort!(collect(own); by = entry -> -length(entry[2]))[1:10]], ", "))
println("calls with `...` in the keywords: ", sum(sum(count for (names, count) in value if Symbol("...") in names; init = 0) for value in values(keywords_of_calls)))
foreach(entry -> println(entry[1], ": ", entry[2]), sort!(collect(counts); by = last, rev = true))
