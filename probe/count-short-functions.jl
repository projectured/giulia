# How often does the text of the projectured editor use a short form that makes a function, a struct that is a function, and a drop of the first item?
#
# It reads the syntax and no types. So `!name` counts only as the first argument of a function that takes a test, because `!name` at another place is mostly a `Bool`.
# A macro of the editor makes methods for `typeof(f)` and `Type{T}`. They are no structs, and they do not count.
#   julia --startup-file=no probe/count-short-functions.jl <path>/projectured-julia/source
const COMPARISONS = Set(Symbol.(["==", "!=", "<", ">", "<=", ">=", "isequal"]))
const TAKES_A_TEST = Set(Symbol.(split("filter filter! any all count findfirst findlast findall findnext findprev")))
const places = Dict{String,Vector{String}}()

note(form, place) = push!(get!(Vector{String}, places, form), place)
count_arguments(call) = count(argument -> !(argument isa Expr && argument.head in (:parameters, :kw)), call.args[2:end])
get_function_name(call) = call.args[1] isa Symbol ? call.args[1] : call.args[1] isa Expr && call.args[1].head === :. && call.args[1].args[2] isa QuoteNode ? call.args[1].args[2].value : nothing

"The first part of a definition, without `where` and without a result type."
function get_head(definition)
    head = definition.args[1]
    while head isa Expr && head.head in (:where, :(::)) && length(head.args) > 1
        head = head.args[1]
    end
    return head
end

function visit(node, place, line)
    node isa Expr || return
    if node.head in (:function, :(=)) && (head = get_head(node)) isa Expr && head.head === :call && head.args[1] isa Expr && head.args[1].head === :(::) && !(head.args[1].args[end] isa Expr)
        note("a struct that is a function", "$place:$line")
    elseif node.head === :call
        name = get_function_name(node)
        if name in COMPARISONS && count_arguments(node) == 1
            note("$name(x)", "$place:$line")
        elseif name === :in && count_arguments(node) == 1
            note("in(items)", "$place:$line")
        elseif name === Symbol("∘")
            note("f ∘ g", "$place:$line")
        elseif name in TAKES_A_TEST && length(node.args) > 2 && node.args[2] isa Expr && node.args[2].head === :call && node.args[2].args[1] === :!
            note("!test", "$place:$line")
        elseif name === :popfirst!
            note("popfirst!(items)", "$place:$line")
        elseif name === :deleteat! && length(node.args) == 3
            index = node.args[3]
            index === 1 && note("deleteat!(items, 1)", "$place:$line")
            index isa Expr && index.head === :call && index.args[1:2] == [:(:), 1] && note("deleteat!(items, 1:n)", "$place:$line")
        end
    end
    for part in node.args
        part isa LineNumberNode ? (line = part.line) : visit(part, place, line)
    end
end

const FILES = [joinpath(folder, name) for (folder, _, names) in walkdir(ARGS[1]) for name in names if endswith(name, ".jl")]
foreach(path -> visit(Meta.parseall(read(path, String)), relpath(path, ARGS[1]), 0), FILES)
println(length(FILES), " files; all comparisons with one argument: ", sum(name -> length(get(places, "$name(x)", [])), COMPARISONS))
for (form, found) in sort!(collect(places); by = pair -> -length(pair[2]))
    println(rpad(form, 30), lpad(length(found), 4), "   ", join(first(found, 3), ", "))
end
