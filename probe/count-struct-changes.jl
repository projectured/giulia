# How do the structs of a live program change? The script reads each version of each struct in the git history of the projectured editor, and compares
# the versions before and after each commit. Then it takes 50 changes by chance, which `struct-changes-of-50.jl` answers one by one.
#
# Run: julia --startup-file=no probe/count-struct-changes.jl <folder of projectured-julia> [<file for the 50 changes>]
# It needs about 2 minutes. The commit, the seed and the rules below fix the result.
#
# A change is one struct whose fields differ before and after one commit without a merge. The struct can move to another file in the same commit. The parser of
# Julia reads the files, so a comment or a new form of a line is no change. A struct with a name that two files of the commit define is left out.
# Files of tests and of examples are left out.
#
# A field stayed when its name is in both versions. The history has no numbers of things, so a rename shows as a field that is gone and a new one. The script counts a
# change as a rename when the types of all fields and their order are equal and only names differ.
using Random

const COMMIT, SEED, SAMPLE = "44e17ce04", 20261222, 50
const FOLDER = isempty(ARGS) ? "." : ARGS[1]

struct Field; name::Symbol; type::String; default::Union{String,Nothing}; end
struct Struct; name::Symbol; kind::String; is_mutable::Bool; parameters::String; supertype::String; fields::Vector{Field}; text::String; end
struct Change; commit::String; path::String; before::Struct; after::Struct; end

# ── the structs of a file ──
show_type(x) = replace(string(x), r"\s+" => " ")
function read_field(x)                                         # a field, or nothing for a method, a comment or a text
    x isa Symbol && return Field(x, "Any", nothing)
    x isa Expr || return nothing
    x.head === :const && return read_field(x.args[1])
    x.head === :(::) && length(x.args) == 2 && x.args[1] isa Symbol && return Field(x.args[1], show_type(x.args[2]), nothing)
    if x.head === :(=) && !(x.args[1] isa Expr && x.args[1].head in (:call, :where))
        field = read_field(x.args[1])
        return field === nothing ? nothing : Field(field.name, field.type, show_type(x.args[2]))
    end
    if x.head === :macrocall                                   # a field with a mark, such as `@reactive name::T`
        for argument in Iterators.reverse(x.args)
            field = read_field(argument); field === nothing || return field
        end
    end
    return nothing
end
function read_struct(x::Expr, kind)
    head = x.args[2]; supertype = "Any"
    head isa Expr && head.head === :(<:) && (supertype = show_type(head.args[2]); head = head.args[1])
    parameters = ""
    head isa Expr && head.head === :curly && (parameters = join(show_type.(head.args[2:end]), ", "); head = head.args[1])
    head isa Symbol || return nothing
    fields = Field[]
    for line in x.args[3].args; field = read_field(line); field === nothing || push!(fields, field); end
    return Struct(head, kind, x.args[1], parameters, supertype, fields, "")
end
function find_structs!(found, x, kind = "")
    x isa Expr || return found
    if x.head === :struct
        s = read_struct(x, kind); s === nothing || push!(found, s)
    elseif x.head === :macrocall
        name = string(x.args[1]); name = occursin("doc", name) && !occursin("document", name) ? kind : name       # a docstring is a macro too
        foreach(argument -> find_structs!(found, argument, name), x.args[2:end])
    elseif x.head in (:module, :toplevel, :block, :baremodule, :if, :elseif)
        foreach(argument -> find_structs!(found, argument, ""), x.args)
    end
    return found
end

# ── the history ──
const reader = open(`git -C $FOLDER cat-file --batch`, "r+")
const structs_of = Dict{String,Vector{Struct}}()
const unread = Ref(0)
function read_blob(blob)
    println(reader, blob); flush(reader)
    size = parse(Int, last(split(readline(reader)))); text = String(read(reader, size)); read(reader, UInt8)
    return text
end
function get_structs(blob)
    all(==('0'), blob) && return Struct[]
    return get!(structs_of, blob) do
        text = read_blob(blob)
        (occursin("struct ", text) && isvalid(text)) || return Struct[]
        parsed = Meta.parseall(text)
        any(x -> x isa Expr && x.head in (:error, :incomplete), parsed.args) && (unread[] += 1; return Struct[])
        find_structs!(Struct[], parsed)
    end
end
is_source(path) = endswith(path, ".jl") && !occursin(r"test|example|probe|plan/|tool/|environment/"i, path)

function find_changes()
    changes = Change[]; counts = Dict("commits" => 0, "made" => 0, "gone" => 0, "new name" => 0, "two of one name" => 0)
    commit = ""; before = Tuple{String,Struct}[]; after = Tuple{String,Struct}[]
    function close_commit()
        isempty(before) && isempty(after) && return
        names(list) = (d = Dict{Symbol,Vector{Tuple{String,Struct}}}(); foreach(e -> push!(get!(d, e[2].name, []), e), list); d)
        old, new = names(before), names(after); gone, made = Struct[], Struct[]
        for (name, entries) in sort!(collect(old); by = first)
            haskey(new, name) || (append!(gone, last.(entries)); continue)
            others = new[name]
            (length(entries) > 1 || length(others) > 1) && (counts["two of one name"] += 1; continue)
            a, b = entries[1][2], others[1][2]
            key(s) = ([(f.name, f.type) for f in s.fields], s.is_mutable)
            key(a) == key(b) || push!(changes, Change(commit, others[1][1], a, b))
        end
        for (name, entries) in sort!(collect(new); by = first); haskey(old, name) || append!(made, last.(entries)); end
        shape(s) = [(f.name, f.type) for f in s.fields]
        for s in gone
            at = isempty(s.fields) ? nothing : findfirst(m -> shape(m) == shape(s), made)
            at === nothing ? (counts["gone"] += 1) : (counts["new name"] += 1; deleteat!(made, at))
        end
        counts["made"] += length(made)
        empty!(before); empty!(after)
    end
    for line in eachline(`git -C $FOLDER log --reverse --no-merges --raw --no-abbrev --no-renames --format=commit:%H $COMMIT -- '*.jl'`)
        if startswith(line, "commit:")
            close_commit(); commit = line[8:end]; counts["commits"] += 1
        elseif startswith(line, ":")
            head, path = split(line, '\t'); words = split(head)
            is_source(path) || continue
            foreach(s -> push!(before, (path, s)), get_structs(String(words[3]))); foreach(s -> push!(after, (path, s)), get_structs(String(words[4])))
        end
    end
    close_commit()
    return changes, counts
end

# ── the kinds of changes ──
# A view, as this script takes it: what a printer makes, or what makes it. An application computes these again.
is_view(c) = c.after.kind in ("@iomap", "@projection") || occursin(r"(IoMap|IOMap|Map|Projection|View|Layout|Reached|Wiring|Graphics|Widget|Canvas|Viewport)$", string(c.after.name)) ||
    occursin(r"/(graphics|widget|layout|text|syntax|style|appearance|screen|backend|primitive)/", lowercase(c.path))
get_names(s) = [f.name for f in s.fields]
function classify(c)
    a, b = c.before.fields, c.after.fields; types = Dict(f.name => f.type for f in a)
    new = [f for f in b if !haskey(types, f.name)]; gone = setdiff(get_names(c.before), get_names(c.after)); retyped = [f for f in b if haskey(types, f.name) && types[f.name] != f.type]
    is_rename = !isempty(new) && length(a) == length(b) && [f.type for f in a] == [f.type for f in b] && isempty(retyped)
    kind = is_rename ? "only renamed" : isempty(new) && isempty(retyped) ? (isempty(gone) ? (get_names(c.before) == get_names(c.after) ? "only `mutable`" : "only the order") : "only removed") :
        isempty(retyped) ? "new fields" : isempty(new) ? "another type" : "new fields and another type"
    return (; kind, new, gone, retyped)
end
function count_kinds(name, changes)
    kinds = classify.(changes); println(name, ": ", length(changes), " changes of ", length(unique(c.after.name for c in changes)), " structs")
    for kind in ["only removed", "only the order", "only `mutable`", "only renamed", "new fields", "another type", "new fields and another type"]; println("    ", rpad(kind, 30), count(k -> k.kind == kind, kinds)); end
    fields = [f for k in kinds for f in k.new if k.kind != "only renamed"]; pairs = [(Dict(f.name => f.type for f in c.before.fields)[f.name], f.type) for (c, k) in zip(changes, kinds) for f in k.retyped]
    println("    new fields: ", length(fields), ", with a default value: ", count(f -> f.default !== nothing, fields), "; fields with another type: ", length(pairs), ", from ", length(unique(pairs)), " pairs of types")
end
show_struct(s) = string(s.kind, isempty(s.kind) ? "" : " ", s.is_mutable ? "mutable " : "", "struct ", s.name, isempty(s.parameters) ? "" : "{$(s.parameters)}", s.supertype == "Any" ? "" : " <: $(s.supertype)", "\n",
                        join(["    $(f.name)::$(f.type)" * (f.default === nothing ? "" : " = $(f.default)") * "\n" for f in s.fields]), "end")

# One edit often gives a field with one name and one type to many structs. How many expressions does an agent write when each struct needs its own?
function count_sweeps(changes)
    groups = Dict{Tuple{String,Symbol,String},Int}()
    for c in changes, f in classify(c).new; key = (c.commit, f.name, f.type); groups[key] = get(groups, key, 0) + 1; end
    sizes = sort!(collect(values(groups)); rev = true); large = filter(>=(5), sizes)
    println("    one name and type in one commit: ", sum(sizes), " new fields in ", length(sizes), " groups; ", length(large), " groups with 5 structs or more hold ", sum(large; init = 0), " fields; the largest: ", first(sizes, 5))
end

function main()
    changes, counts = find_changes()
    println("commits with a change of a source file: ", counts["commits"], "; files that the parser refused: ", unread[], "; structs left out, because one commit has two of the name: ", counts["two of one name"])
    println("structs made: ", counts["made"], ", gone: ", counts["gone"], ", with another name and the same fields: ", counts["new name"])
    count_kinds("all", changes)
    data = filter(!is_view, changes); count_kinds("without views", data)
    count_sweeps(data)
    sample = data[sort!(randperm(Xoshiro(SEED), length(data))[1:SAMPLE])]; count_kinds("the sample", sample)
    if length(ARGS) > 1
        open(ARGS[2], "w") do file
            for (i, c) in enumerate(sample)
                k = classify(c); println(file, "── ", i, " ── ", c.after.name, " ── ", first(c.commit, 9), " ── ", c.path, " ── ", k.kind, "\nbefore: ", show_struct(c.before), "\nafter: ", show_struct(c.after), "\n")
            end
        end
    end
end
abspath(PROGRAM_FILE) == @__FILE__() && main()
