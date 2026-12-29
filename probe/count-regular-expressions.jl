# Which regular expressions does the editor have, and which forms do they use? The parser of Julia reads each file, and the own engine reads each
# pattern. The program writes a list with one line for each literal and each call, and prints the counts.
#
# Run: julia --startup-file=no probe/count-regular-expressions.jl <folder source of projectured-julia> <list to write>
include(joinpath(@__DIR__, "regular-expression-in-own-code.jl"))
const Own = OwnRegularExpression
const JS = Base.JuliaSyntax
const root = ARGS[1]
struct Found
    file::String
    line::Int
    kind::String
    text::String
    context::String
end
const found = Found[]
function walk(node, file, parents)
    k = JS.kind(node)
    if k == JS.K"macrocall"
        kids = JS.children(node)
        name = isempty(kids) ? "" : JS.sourcetext(kids[1])
        if name in ("r", "@r_str", "s", "@s_str")
            kind = name in ("r","@r_str") ? "r" : "s"
            text = JS.sourcetext(node)
            call = ""
            for p in reverse(parents)                 # the function that takes the pattern
                pk = JS.kind(p)
                if pk == JS.K"call" || pk == JS.K"dotcall"
                    call = JS.sourcetext(JS.children(p)[1])
                    call in ("=>","*") && (call = "pair"; continue)
                    break
                elseif pk == JS.K"=" || pk == JS.K"const"
                    call = "constant or variable"; break
                elseif pk == JS.K"function"
                    break
                end
            end
            push!(found, Found(file, JS.source_line(node), kind, text, call))
            return
        end
    elseif k == JS.K"call"
        kids = JS.children(node)
        name = JS.sourcetext(kids[1])
        if name in ("Regex","SubstitutionString","eachmatch","match") 
            push!(found, Found(file, JS.source_line(node), "call "*name, first(replace(JS.sourcetext(node), r"\s+"=>" "), 300), ""))
        end
    end
    kids = JS.children(node)
    kids === nothing && return
    push!(parents, node)
    for c in kids; walk(c, file, parents); end
    pop!(parents)
end
for (d, _, fs) in walkdir(root), f in fs
    endswith(f, ".jl") || continue
    path = joinpath(d, f)
    tree = JS.parseall(JS.SyntaxNode, read(path, String); filename=path, ignore_warnings=true, ignore_errors=true)
    walk(tree, relpath(path, root), Any[])
end
open(ARGS[2], "w") do io
    for f in found; println(io, join((f.kind, f.file, f.line, f.context, replace(f.text, "\n"=>"⏎", "\t"=>" ")), '\t')); end
end

function list_kinds!(kinds, node)
    push!(kinds, node.kind == Own.REPEAT ? ("a repeat", ("greedy", "lazy", "possessive")[node.mode + 1]) :
                 node.kind == Own.LOOK ? ("a look", ("ahead", "not ahead", "behind", "not behind")[node.number]) :
                 node.kind == Own.PLACE ? ("a place", ("^", "\$", "\\z", "^ of a line", "\$ of a line", "\\b", "\\B")[node.number]) : string(node.kind))
    foreach(part -> list_kinds!(kinds, part), node.parts)
    return kinds
end

read_literal(text) = (call = Meta.parse(text); (call.args[3], length(call.args) > 3 ? call.args[4] : ""))
literals = [read_literal(entry.text) for entry in found if entry.kind == "r" && !startswith(entry.file, "tool/builder")]
patterns = unique(literals)
counts = Dict{Any,Int}()
for (text, flags) in patterns
    pattern = Own.read_pattern(text, flags)
    kinds = list_kinds!(Set{Any}(), pattern.tree)
    isempty(flags) || push!(kinds, ("the flag", flags))
    isempty(pattern.names) || push!(kinds, "a group with a name")
    for part in ("\\w", "\\d", "\\s", "\\S", "[^", "(?m)")
        occursin(part, text) && push!(kinds, ("has", part))
    end
    foreach(kind -> counts[kind] = get(counts, kind, 0) + 1, kinds)
end
println("in the packages of the binary: ", length(literals), " literals, ", length(patterns), " different patterns")
foreach(println, sort(collect(counts); by = last, rev = true))
for kind in unique(entry.kind for entry in found)
    println(kind, ": ", count(entry -> entry.kind == kind, found))
end
