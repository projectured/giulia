# How many values of the open documents of the projectured editor can an agent carry from one process to another as text? The answer of a request shows at
# most 10,000 bytes, and the text must give an equal value when it is read.
#
# Run in the folder of projectured-julia, with the compiled packages and with no network:
#   julia --startup-file=no --compiled-modules=existing --project=environment/all <path>/text-of-values.jl <part> <parts> [<seconds>]
# The examples of the editor lie in <parts> random parts, one for each process, because the first use of an example compiles much code. A process takes
# documents for at most <seconds>, 40 without it. The part 0 is the JSON document alone, after its print and 100 keys, as an open document of the editor is.
# The walk goes from the document through its fields and arrays, and
# counts each struct and each array. A document keeps its fields in cells: a cell holds a value, the function that computes it, and the cells that depend
# on it. So the probe writes each value in two forms:
#   all fields   `T(a, b)` with each field of each cell, as Giulia prints a struct
#   only values  the same, but a cell is the text of its value, as code of the application writes it
# The second form is read again: the text is parsed, each name makes a value of its struct from the fields, and the new value must have the same text. A
# field or an element that is a cell gets a new cell.
include("editor-codes.jl")
using ProjecturedKernel.CellModule: Cell
using Random

const LIMIT = 10_000
const NO_TEXT = Union{Function,WeakRef,Task,IO,Module,Ptr,Base.AbstractLock,Method}
is_plain(x) = x isa Union{Number,String,Symbol,Char,Nothing,Missing,Type,AbstractRange,Regex} || Base.issingletontype(typeof(x))
get_name(x) = string(nameof(typeof(x)))

# The parts of a value, or `nothing` when it has no text.
function get_parts(x, shows_cells)
    x isa NO_TEXT && return nothing
    x isa Cell && !shows_cells && return Any[x.value]
    x isa AbstractDict && return Any[y for pair in pairs(x) for y in pair]
    x isa Union{AbstractArray,AbstractSet} && return Any[y for y in x]
    return Any[isdefined(x, i) ? getfield(x, i) : nothing for i in 1:nfields(x)]
end
# The bytes of the text, or why it has none. `path` holds the values around this one, and `known` the results.
function measure_text!(known, path, x, shows_cells)
    is_plain(x) && return (sizeof(repr(x)), :text)
    haskey(known, x) && return known[x]
    haskey(path, x) && return (0, :leads_to_itself)
    parts = get_parts(x, shows_cells)
    parts === nothing && return (0, x isa Function ? :function : :no_text)
    path[x] = true; bytes = x isa Cell && !shows_cells ? 0 : x isa AbstractArray ? 2 : sizeof(get_name(x)) + 2; kind = :text
    for part in parts
        size, found = measure_text!(known, path, part, shows_cells); bytes = min(bytes + size + 2, 10^12)
        found === :text || kind !== :text || (kind = found)
    end
    delete!(path, x); known[x] = (bytes, kind)
    return (bytes, kind)
end

write_text(io, x) =
    if is_plain(x) print(io, x isa Type ? "nothing" : repr(x))
    elseif x isa Cell write_text(io, x.value)
    elseif x isa AbstractVector print(io, "["); for y in x; write_text(io, y); print(io, ", "); end; print(io, "]")
    else NAMES[Symbol(get_name(x))] = typeof(x); print(io, get_name(x), "("); for y in get_parts(x, false); write_text(io, y); print(io, ", "); end; print(io, ")") end
const NAMES = Dict{Symbol,Any}()
get_text(x) = sprint(write_text, x)
fit(x, T) = x isa T ? x : Cell <: T ? Cell(x) : x isa Vector && T <: Array ? convert(T, Any[fit(y, eltype(T)) for y in x]) : convert(T, x)
function make_value(T, fields)
    T <: AbstractVector && T <: Array && return fields
    length(fields) == fieldcount(T) || error("another count of fields")
    fields = Any[fit(x, F) for (x, F) in zip(fields, fieldtypes(T))]
    return ccall(:jl_new_structv, Any, (Any, Ptr{Any}, UInt32), T, fields, length(fields))
end
read_text(e) = e isa Expr ? (e.head === :call && haskey(NAMES, e.args[1]) ? make_value(NAMES[e.args[1]], Any[read_text(a) for a in e.args[2:end]]) : e.head === :vect ? Any[read_text(a) for a in e.args] : Core.eval(ProjecturedKernel, e)) :
    e isa QuoteNode ? e.value : e isa Symbol ? Core.eval(ProjecturedKernel, e) : e

function walk_values(root)                                      # each struct and each array of a document, one time, and those that lie in two places
    seen = IdDict{Any,Int}(); line = Any[root]
    while !isempty(line)
        x = pop!(line); (is_plain(x) || x isa NO_TEXT) && continue
        seen[x] = get(seen, x, 0) + 1; seen[x] > 1 && continue
        parts = get_parts(x, false); parts === nothing || append!(line, parts)
    end
    return Any[x for x in keys(seen) if !(x isa Cell)], count(((x, n),) -> n > 1 && ismutable(x) && !(x isa Cell), seen)
end

function main()
    all_values = Any[]; roots = Any[]; failed = String[]; shared = 0
    part, parts = parse.(Int, ARGS[1:2]); seconds = length(ARGS) > 2 ? parse(Int, ARGS[3]) : 40; start = time()
    examples = shuffle!(Xoshiro(1), filter(e -> !occursin(r"assistant|conversation", e.name), collect(ProjecturedExample.domain_examples)))      # those can start work outside
    if part == 0
        host = open_json(); for _ in 1:100; press_key!(host); end
        found, places = walk_values(host.document); shared += places; append!(all_values, found); push!(roots, host.document)
    end
    chosen = part == 0 ? [] : examples[part:parts:end]
    for example in chosen
        time() - start > seconds && break
        try
            document = example.document; found, places = walk_values(document); shared += places; append!(all_values, found); push!(roots, document)
        catch error; push!(failed, example.name); end
    end
    for shows_cells in (true, false)
        known, path = IdDict{Any,Any}(), IdDict{Any,Bool}(); form = shows_cells ? "all fields" : "only values"
        results = [measure_text!(known, path, x, shows_cells) for x in all_values]; of_roots = [measure_text!(known, path, x, shows_cells) for x in roots]
        for (name, list) in (("values", results), ("documents", of_roots))
            kinds = sort!(unique(last.(list)); by = string); sizes = sort!([s for (s, k) in list if k === :text])
            println(rpad("$form, $(length(list)) $name", 36), "with a text of at most $LIMIT bytes: ", count(r -> r[2] === :text && r[1] <= LIMIT, list), "; longer: ", count(r -> r[2] === :text && r[1] > LIMIT, list), "; ",
                    join(("$k: $(count(r -> r[2] === k, list))" for k in kinds if k !== :text), ", "), isempty(sizes) ? "" : "; median $(sizes[end÷2+1]) bytes, longest $(sizes[end])")
        end
        shows_cells && continue
        for (name, list) in (("values", shuffle!(Xoshiro(1), [x for (x, r) in zip(all_values, results) if r[2] === :text && r[1] <= LIMIT])), ("documents", [x for (x, r) in zip(roots, of_roots) if r[2] === :text && r[1] <= LIMIT]))
            list = first(list, 2000); equal = different = 0; refused = Dict{String,Int}()
            for x in list
                text = get_text(x)
                try get_text(read_text(Meta.parse(text))) == text ? (equal += 1) : (different += 1) catch error; n = get_name(x); refused[n] = get(refused, n, 0) + 1; end
            end
            println("  read again, $(length(list)) $name: ", equal, " equal, ", different, " different, ", sum(last, collect(refused); init = 0), " not made: ", join(("$k $v" for (k, v) in first(sort!(collect(refused); by = last, rev = true), 6)), ", "))
        end
    end
    println(length(roots), " documents of ", length(chosen), ", ", shared, " values lie in two places of a document; not read: ", isempty(failed) ? "none" : join(failed, ", "))
end
main()
