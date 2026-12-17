# A small model of the bound database: things with a name, a place and a content, the rules that bind a
# name, the text for git, and the merge. It has no compiler; `bound-database-costs.jl` adds one, and
# `bound-database-edits.jl` makes random edits and merges and checks the rules.
#
# FAULT names one deliberate fault, to show that the checks can fail.
using Random
const FAULT = Symbol(get(ENV, "FAULT", "none"))
const Id = String
make_id() = rand('a':'z') * randstring(['a':'z'; '0':'9'], 9)

# ── the data ────────────────────────────────────────────────────────────────
struct Use; id::Id; name::String; end          # bound: only the number. Unbound: no number, and the name.
bind_use(id) = Use(id, ""); leave_open(name) = Use("", name); is_open(use) = use.id == ""

abstract type Content end
struct Group <: Content; comment::String; end
struct Struct <: Content; comment::String; fields::Vector{Pair{Id,Any}}; end       # the number of a field, and its type
struct Constant <: Content; comment::String; value::Any; end
struct Function_ <: Content; comment::String; end
struct Method_ <: Content; comment::String; owner::Use; arguments::Vector{Pair{Symbol,Any}}; body::Expr; end
Base.:(==)(a::T, b::T) where {T<:Content} = all(i -> getfield(a, i) == getfield(b, i), 1:fieldcount(T))
Base.hash(a::T, h::UInt) where {T<:Content} = foldl((h, i) -> hash(getfield(a, i), h), 1:fieldcount(T); init = hash(T, h))

struct Program
    names::Dict{Id,String}           # of each thing that has a name, and of each deleted thing that something uses
    contents::Dict{Id,Content}       # of each live thing, but a field is in its struct
    order::Dict{Id,Vector{Id}}       # the things of each group
end
Program() = Program(Dict(), Dict(), Dict())
Base.copy(p::Program) = Program(copy(p.names), copy(p.contents), Dict(g => copy(l) for (g, l) in p.order))
Base.:(==)(a::Program, b::Program) = a.names == b.names && a.contents == b.contents && a.order == b.order
struct Refused <: Exception; reason::String; end
refuse(reason) = throw(Refused(reason))

# ── uses ────────────────────────────────────────────────────────────────────
struct Object; expression::Any; end      # the place of a use of a field; the others are :outside (a head, a type) and :inside
change_uses(change, e) = e isa Use ? change(e, :inside) : e isa Expr ?
    e.head === :. && e.args[2] isa Use ? Expr(:., change_uses(change, e.args[1]), change(e.args[2], Object(e.args[1]))) :
    Expr(e.head, Any[change_uses(change, a) for a in e.args]...) : e
change_type(change, t) = t isa Use ? change(t, :outside) : t
change_uses(change, c::Content) = c
change_uses(change, c::Struct) = Struct(c.comment, Pair{Id,Any}[f => change_type(change, t) for (f, t) in c.fields])
change_uses(change, c::Method_) = Method_(c.comment, change(c.owner, :outside),
    Pair{Symbol,Any}[a => change_type(change, t) for (a, t) in c.arguments], change_uses(change, c.body))
each_use(look, c) = (change_uses((use, place) -> (look(use, place); use), c); nothing)
collect_uses(c) = (uses = Use[]; each_use((use, _) -> push!(uses, use), c); uses)
function collect_variables(c::Method_)
    found = Set{Symbol}(first.(c.arguments))
    walk(e) = e isa Expr && (e.head === :(=) && push!(found, e.args[1]); foreach(walk, e.args))
    walk(c.body); return found
end
collect_variables(::Content) = Set{Symbol}()

# ── questions about a program ───────────────────────────────────────────────
is_group(p, id) = get(p.contents, id, nothing) isa Group
has_name(c) = !(c isa Method_ || c isa Group)
get_definitions(id, c) = Pair{Id,Content}[id => c]      # a content can hold more than one, such as a macro call (macro-programs.jl)
find_fields(p) = Dict{Id,Id}(f => s for (id, c) in p.contents for (s, d) in get_definitions(id, c) if d isa Struct for (f, _) in d.fields)
find_group(p, id) = (for (g, l) in p.order; id in l && return g; end; nothing)
function make_index(p)               # the live things with a name; a field is not here, because its struct gives it a meaning
    index = Dict{String,Vector{Id}}()
    for (id, c) in p.contents; has_name(c) && push!(get!(() -> Id[], index, p.names[id]), id); end
    return index
end
get_type(p, t) = t isa Symbol ? t : !is_open(t) && get(p.contents, t.id, nothing) isa Struct ? t.id : nothing
get_signature(c::Method_) = (c.owner, Any[t for (_, t) in c.arguments])
find_double(p) = (seen = Dict{Any,Id}(); for (id, c) in p.contents; c isa Method_ || continue
    s = get_signature(c); haskey(seen, s) && return (id, seen[s]); seen[s] = id; end; nothing)

# The types that the binder needs for a field. `nothing` is an unknown type; a function in a circle of calls has it.
struct Types; p::Program; methods::Dict{Any,Id}; results::Dict{Id,Any}; end
function make_types(p)
    methods = Dict{Any,Id}()
    for (id, c) in p.contents
        c isa Method_ || continue
        types = Any[get_type(p, t) for (_, t) in c.arguments]; nothing in types || (methods[(c.owner.id, types)] = id)
    end
    return Types(p, methods, Dict())
end
function find_result(t, m)
    haskey(t.results, m) && return t.results[m]
    t.results[m] = nothing; c = t.p.contents[m]; variables = find_variables(t, c); found = Any[]
    walk(e) = e isa Expr && (e.head === :return ? push!(found, find_type(t, variables, e.args[1])) : foreach(walk, e.args))
    walk(c.body)
    return t.results[m] = isempty(found) || any(x -> x === nothing || x != found[1], found) ? nothing : found[1]
end
function find_variables(t, c)
    variables = Dict{Symbol,Any}(a => get_type(t.p, x) for (a, x) in c.arguments)
    walk(e) = e isa Expr && (e.head === :(=) ? get!(() -> find_type(t, variables, e.args[2]), variables, e.args[1]) : foreach(walk, e.args))
    walk(c.body); return variables
end
const OPERATORS = (:+, :-, :*, :<, :<=, :(==))
function find_type(t, variables, e)
    e isa Bool && return :Bool
    e isa Int && return :Int
    e isa Symbol && return get(variables, e, nothing)
    e isa Use && return is_open(e) || !(get(t.p.contents, e.id, nothing) isa Constant) ? nothing : find_type(t, variables, t.p.contents[e.id].value)
    if e.head === :.
        s = find_type(t, variables, e.args[1]); s isa Id || return nothing
        for (f, x) in t.p.contents[s].fields; f == e.args[2].id && return get_type(t.p, x); end
        return nothing
    end
    f = e.args[1]; f in OPERATORS && return f in (:<, :<=, :(==)) ? :Bool : :Int
    f isa Use && !is_open(f) || return nothing
    get(t.p.contents, f.id, nothing) isa Struct && return f.id
    types = Any[find_type(t, variables, a) for a in e.args[2:end]]
    return nothing in types || !haskey(t.methods, (f.id, types)) ? nothing : find_result(t, t.methods[(f.id, types)])
end

# The one rule that gives a name a meaning, for the binder, for the load and for the printer.
function find_things(p, index, types, variables, name, place)
    place isa Object || return get(index, name, Id[])
    s = find_type(types, variables, place.expression)
    return s isa Id ? Id[f for (f, _) in p.contents[s].fields if p.names[f] == name] : Id[]
end
# Binds each open use that has exactly one thing, again and again, because a bound field can give a type to the next one.
function bind_open(p)
    open = Id[id for (id, c) in p.contents if any(is_open, collect_uses(c))]
    isempty(open) && return p
    p = copy(p); index = make_index(p); changed = true
    while changed
        changed = false; types = make_types(p)
        for id in open
            c = p.contents[id]; variables = c isa Method_ ? find_variables(types, c) : nothing
            new = change_uses(c) do use, place
                is_open(use) || return use
                found = find_things(p, index, types, variables, use.name, place)
                length(found) == 1 ? bind_use(found[1]) : use
            end
            new == c || (p.contents[id] = new; changed = true)
        end
    end
    return p
end
find_live(p) = Set{Id}(x for (id, c) in p.contents for (x, _) in get_definitions(id, c))
function forget_names!(p)            # of deleted things that nothing uses
    used = Set{Id}(u.id for c in values(p.contents) for u in collect_uses(c)); fields = find_fields(p)
    live = find_live(p)
    filter!(((id, _),) -> id in live || haskey(fields, id) || id in used, p.names); return p
end
# Each edit ends here: open uses can now have a thing, and no function can have two methods with the same types.
function finish(p)
    p = forget_names!(bind_open(p)); d = find_double(p)
    d === nothing || refuse("two methods of one function have the same types: $(d[1]) and $(d[2])")
    return p
end

# ── the text ────────────────────────────────────────────────────────────────
struct Writer; p::Program; index::Dict{String,Vector{Id}}; types::Types; end
make_writer(p) = Writer(p, make_index(p), make_types(p))
show_name(name::String) = '~' in name ? "var\"$name\"" : name
show_type(t) = t isa Symbol ? string(t) : show_name(t.name)
with_number(p, id) = p.names[id] * "~" * id
# Gives each use the name that it has in the text. The number is there only when the name alone does not lead back.
function name_uses(w::Writer, c)
    hidden = collect_variables(c); variables = c isa Method_ ? find_variables(w.types, c) : nothing
    return change_uses(c) do use, place
        is_open(use) && return use
        name = w.p.names[use.id]; leads_back = find_things(w.p, w.index, w.types, variables, name, place) == [use.id]
        FAULT === :no_numbers && (leads_back = true)
        FAULT === :plain_fields && place isa Object && (leads_back = true)
        place === :inside && Symbol(name) in hidden && FAULT !== :forget_variables && (leads_back = false)
        Use("", leads_back ? name : with_number(w.p, use.id))
    end
end
to_julia(e) = e isa Use ? Symbol(e.name) : !(e isa Expr) ? e :
    e.head === :. ? Expr(:., to_julia(e.args[1]), QuoteNode(Symbol(e.args[2].name))) : Expr(e.head, Any[to_julia(a) for a in e.args]...)
add_comment(c, text) = c.comment == "" ? text : "# $(c.comment)\n$text"
function add_number(text, ids...)     # at the end of the first line
    lines = split(text, '\n'; limit = 2); return join([lines[1] * "  # ~" * join(ids, " "); lines[2:end]], '\n')
end
write_head(w, id, numbers) = numbers || length(w.index[w.p.names[id]]) == 1 ? w.p.names[id] : with_number(w.p, id)
# The text of a definition. `numbers` is the form for git; without it, it is the answer of `giulia show`.
function write_definition(w::Writer, id; numbers = true, together = nothing)
    p = w.p; c = p.contents[id]; n = name_uses(w, c)
    end_line(text, ids...) = numbers ? add_number(text, ids...) : text
    if c isa Struct
        same(name) = count(((f, _),) -> p.names[f] == name, c.fields)
        lines = [end_line("    " * show_name(numbers || same(p.names[f]) == 1 ? p.names[f] : with_number(p, f)) * "::" * show_type(t), f) for (f, t) in n.fields]
        text = join([end_line("struct " * show_name(write_head(w, id, numbers)), id); lines; "end"], '\n')
    elseif c isa Constant; text = end_line("const $(show_name(write_head(w, id, numbers))) = $(c.value)", id)
    elseif c isa Function_; text = end_line("function $(show_name(write_head(w, id, numbers))) end", id)
    else
        head = together === nothing ? n.owner.name : p.names[together]
        call = Expr(:call, Symbol(head), [Expr(:(::), a, t isa Symbol ? t : Symbol(t.name)) for (a, t) in n.arguments]...)
        text = string(Expr(:function, call, to_julia(n.body)))
        text = together === nothing ? end_line(text, id) : end_line(text, together, id)
    end
    return add_comment(c, text)
end
# A function and its only method share a line when they stand together and the function has no comment of its own.
function is_one_line(p, list, i)
    c = p.contents[list[i]]; c isa Function_ && c.comment == "" && i < length(list) || return false
    is_method(x) = x isa Method_ && x.owner.id == list[i]
    FAULT === :far_function || is_method(p.contents[list[i + 1]]) || return false
    return count(is_method, values(p.contents)) == 1
end
function save_files(p)
    w = make_writer(p); files = Dict{String,String}(); names = [p.names[g] for g in keys(p.order)]
    for (g, list) in p.order
        blocks = [add_comment(p.contents[g], "# ~$g")]; i = 1
        while i <= length(list)
            if is_one_line(p, list, i); push!(blocks, write_definition(w, list[i + 1]; together = list[i])); i += 1
            else push!(blocks, write_definition(w, list[i])); end
            i += 1
        end
        name = p.names[g]; files[(count(==(name), names) == 1 ? name : "$name~$g") * ".jl"] = join(blocks, "\n\n") * "\n"
    end
    return files
end

# One more file with the hash of all files. Two sides that changed the program always have a git conflict in it.
hash_files(files) = string(hash(sort!([f => t for (f, t) in files if f != "hash"])), base = 16) * "\n"
add_hash(files) = merge(files, Dict("hash" => hash_files(files)))
has_right_hash(files) = files["hash"] == hash_files(files)
# What git makes of three saved programs, line by line; `nothing` at a conflict.
function merge_lines(base, ours, theirs)
    files = Dict{String,String}()
    for name in union(keys(base), keys(ours), keys(theirs))
        x, y, z = get(base, name, nothing), get(ours, name, nothing), get(theirs, name, nothing)
        if y == z || x == z; y === nothing || (files[name] = y); continue
        elseif x == y; z === nothing || (files[name] = z); continue; end
        any(isnothing, (x, y, z)) && return nothing
        files[name] = mktempdir() do folder
            paths = [joinpath(folder, n) for n in ("ours", "base", "theirs")]; foreach(write, paths, (y, x, z)); out = IOBuffer()
            success(pipeline(`git merge-file -p -q $paths`; stdout = out, stderr = devnull)) ? String(take!(out)) : ""
        end
        files[name] == "" && return nothing
    end
    return files
end

# ── read a text ─────────────────────────────────────────────────────────────
split_name(s) = (parts = split(string(s), '~'); (String(parts[1]), length(parts) == 2 ? Id(parts[2]) : ""))
read_use(s) = ((name, id) = split_name(s); Use(id, name))
read_type(s) = s in (:Int, :Bool) ? s : read_use(s)
function read_uses(e, variables)
    e isa Symbol && return e in variables ? e : read_use(e)
    e isa Expr || return e
    e.head === :. && return Expr(:., read_uses(e.args[1], variables), read_use(e.args[2].value))
    e.head === :(=) && return Expr(:(=), e.args[1], read_uses(e.args[2], variables))
    e.head === :call && e.args[1] in OPERATORS && return Expr(:call, e.args[1], Any[read_uses(a, variables) for a in e.args[2:end]]...)
    return Expr(e.head, Any[read_uses(a, variables) for a in e.args if !(a isa LineNumberNode)]...)
end
struct Block; kind::Type; comment::String; head::Use; numbers::Vector{Vector{Id}}; content::Any; end
const NUMBER = r"^(.*?) *# ~([a-z0-9]{10})(?: ([a-z0-9]{10}))?$"
function read_block(text)
    lines = split(text, '\n'); comment = ""; numbers = Vector{Id}[]; code = String[]
    startswith(lines[1], "# ") && !startswith(lines[1], "# ~") && (comment = String(popfirst!(lines)[3:end]))
    for line in lines
        m = match(NUMBER, line); push!(numbers, m === nothing ? Id[] : Id[x for x in m.captures[2:3] if x !== nothing])
        push!(code, m === nothing ? line : m[1])
    end
    all(isempty, code) && return Block(Group, comment, Use("", ""), numbers, Group(comment))
    e = Meta.parse(join(code, '\n'))
    if e.head === :struct
        fields = [read_use(f.args[1]) => read_type(f.args[2]) for f in e.args[3].args if f isa Expr]
        return Block(Struct, comment, read_use(e.args[2]), numbers, fields)
    end
    e.head === :const && return Block(Constant, comment, read_use(e.args[1].args[1]), numbers, e.args[1].args[2])
    e.args[1] isa Symbol && return Block(Function_, comment, read_use(e.args[1]), numbers, nothing)
    head = read_use(e.args[1].args[1]); arguments = Pair{Symbol,Any}[a.args[1] => read_type(a.args[2]) for a in e.args[1].args[2:end]]
    raw = Method_(comment, head, arguments, e.args[2])
    return Block(Method_, comment, head, numbers, Method_(comment, head, arguments, read_uses(e.args[2], collect_variables(raw))))
end
read_blocks(text) = [read_block(b) for b in split(chomp(text), "\n\n")]

# ── git: save and load ──────────────────────────────────────────────────────
function load_files(files)           # reads what `save_files` wrote, and nothing else
    p = Program(); written = Dict{Id,String}()
    define!(id, name, c) = (haskey(p.contents, id) && refuse("two things have the number $id"); p.contents[id] = c; name === nothing || (p.names[id] = name))
    keep(use, _) = use.id == "" ? use : (written[use.id] = use.name; bind_use(use.id))
    for (file, text) in files
        blocks = read_blocks(text); g = blocks[1].numbers[end][1]
        define!(g, split_name(chopsuffix(file, ".jl"))[1], blocks[1].content); list = p.order[g] = Id[]
        for b in blocks[2:end]
            ids = b.numbers[1]; isempty(ids) && refuse("$file: a definition has no number"); append!(list, ids)
            if b.kind === Struct
                fields = Pair{Id,Any}[]
                for ((use, t), n) in zip(b.content, b.numbers[2:end]); isempty(n) && refuse("$file: a field has no number")
                    push!(fields, n[1] => change_type(keep, t)); p.names[n[1]] = use.name; end
                define!(ids[1], b.head.name, Struct(b.comment, fields))
            elseif b.kind === Constant; define!(ids[1], b.head.name, Constant(b.comment, b.content))
            elseif b.kind === Function_; define!(ids[1], b.head.name, Function_(b.comment))
            else
                c = b.content; length(ids) == 2 && (define!(ids[1], b.head.name, Function_("")); c = Method_(c.comment, bind_use(ids[1]), c.arguments, c.body))
                define!(ids[end], nothing, change_uses(keep, c))
            end
        end
    end
    for (id, name) in written; get!(p.names, id, name); end        # a use of a deleted thing has its name
    p = bind_open(p); again = save_files(p)
    for (file, text) in files; get(again, file, "") == text || refuse("$file is not what save writes"); end
    return p
end

# ── edits ───────────────────────────────────────────────────────────────────
function set_text(before, text, group)          # the number of a thing that the text defines can be in its name or at the line end
    p = copy(before); blocks = read_blocks(text); things = Id[]; places = [Id[] for _ in blocks]    # new things go to the end, in the order of the text
    for (b, place) in zip(blocks, places)        # first the things of the text, so that each use in it can mean them
        kind = b.kind === Method_ ? Function_ : b.kind; name = b.head.name; line = b.numbers[1]
        id = b.head.id != "" ? b.head.id : b.kind === Method_ ? (length(line) == 2 ? line[1] : "") : isempty(line) ? "" : line[1]
        if id == ""
            found = get(make_index(p), name, Id[])
            length(found) > 1 && FAULT !== :take_first && refuse("more than one thing has the name $name: $(join(found, ", "))")
            id = isempty(found) ? make_id() : found[1]
        end
        if !haskey(p.contents, id)
            b.kind === Method_ && b.head.id != "" && refuse("no thing has the number $id")
            p.contents[id] = kind === Struct ? Struct("", []) : kind === Constant ? Constant("", 0) : Function_(""); push!(place, id)
        end
        p.contents[id] isa kind || refuse("$name is no $kind")
        p.names[id] = name; b.kind === Function_ && (p.contents[id] = Function_(b.comment)); b.kind === Constant && (p.contents[id] = Constant(b.comment, b.content))
        push!(things, id)
        if b.kind === Struct                     # a field without a number is the one that had this name in this struct
            old = p.contents[id].fields; fields = Pair{Id,Any}[]
            for ((use, t), n) in zip(b.content, b.numbers[2:end])
                f = use.id != "" ? use.id : !isempty(n) ? n[1] : ""
                if f == ""; found = [x for (x, _) in old if p.names[x] == use.name]; length(found) > 1 && refuse("two fields have the name $(use.name)")
                    f = isempty(found) ? make_id() : found[1]; end
                push!(fields, f => t); p.names[f] = use.name
            end
            allunique(first.(fields)) || refuse("a field is there two times"); p.contents[id] = Struct(b.comment, fields)
        end
    end
    index = make_index(p); set = Id[]; old = Use[]
    function bind(use, place)                    # a name without a number means the only thing that has it
        FAULT === :old_use && use.id == "" && for u in old; !is_open(u) && before.names[u.id] == use.name && return bind_use(u.id); end
        use.id != "" && return haskey(p.names, use.id) ? bind_use(use.id) : refuse("no thing has the number $(use.id)")
        place isa Object && return use           # the type of the object decides, below
        found = get(index, use.name, Id[]); length(found) > 1 && FAULT !== :take_first && refuse("more than one thing has the name $(use.name): $(join(found, ", "))")
        return isempty(found) ? use : bind_use(found[1])
    end
    for (b, id, place) in zip(blocks, things, places)
        if b.kind === Struct; p.contents[id] = change_uses(bind, p.contents[id]); end
        b.kind === Method_ || continue
        types = Pair{Symbol,Any}[a => change_type(bind, t) for (a, t) in b.content.arguments]; line = b.numbers[1]; m = isempty(line) ? nothing : line[end]
        if m === nothing                         # without a number, the method with these types
            for (x, c) in p.contents; c isa Method_ && c.owner.id == id && last.(c.arguments) == last.(types) && (m = x); end
        end
        m === nothing && (m = make_id()); haskey(p.contents, m) || push!(place, m)
        old = haskey(before.contents, m) ? collect_uses(before.contents[m]) : Use[]
        p.contents[m] = Method_(b.comment, bind_use(id), types, change_uses(bind, b.content.body)); push!(set, m)
    end
    append!(p.order[group], places...); p = finish(p); index = make_index(p); types = make_types(p)
    for id in set                                # after a merge, two fields of one struct can have the same name
        variables = find_variables(types, p.contents[id])
        each_use(p.contents[id]) do use, place
            is_open(use) && length(find_things(p, index, types, variables, use.name, place)) > 1 && refuse("more than one thing has the name $(use.name)")
        end
    end
    return p
end
function rename(p, id, name)
    haskey(p.contents, id) || id in find_live(p) || haskey(find_fields(p), id) || refuse("no such thing")
    p = copy(p); p.names[id] = name; return FAULT === :no_bind ? forget_names!(p) : finish(p)
end
function delete_thing(p, id)
    p = copy(p); c = get(p.contents, id, nothing); c === nothing && refuse("no such thing")
    if c isa Group; isempty(p.order[id]) || refuse("the group is not empty"); delete!(p.order, id); delete!(p.contents, id); return forget_names!(p); end
    gone = Id[id]; c isa Function_ && append!(gone, [m for (m, x) in p.contents if x isa Method_ && x.owner.id == id])
    for x in gone; delete!(p.contents, x); end
    for l in values(p.order); filter!(!in(gone), l); end
    return finish(p)
end
# Each use of `from` means `to`. A method stays at its function, but a method of a deleted function moves.
function bind_thing(p, from, to)
    is_deleted = !haskey(p.contents, from) && !haskey(find_fields(p), from); p = copy(p)
    is_deleted && !(get(p.contents, to, nothing) isa Function_) && any(c -> c isa Method_ && c.owner.id == from, values(p.contents)) && refuse("a method belongs to a function")
    for (id, c) in p.contents
        p.contents[id] = change_uses((use, place) -> use.id == from && (is_deleted || !(c isa Method_ && place === :outside && use == c.owner)) ? bind_use(to) : use, c)
    end
    return finish(p)
end
function move_thing(p, id, group, behind = nothing)
    id == behind && refuse("a thing can not stand behind itself"); p = copy(p)
    for l in values(p.order); filter!(!=(id), l); end
    l = p.order[group]; i = behind === nothing ? length(l) + 1 : something(findfirst(==(behind), l), length(l)) + 1
    insert!(l, i, id); return p
end
function add_group(p, name, comment = ""); p = copy(p); g = make_id(); p.names[g] = name; p.contents[g] = Group(comment); p.order[g] = Id[]; return p; end

# ── the merge ───────────────────────────────────────────────────────────────
function find_common(a, b)           # the longest list that is in both, in the order of both
    n, m = length(a), length(b); best = zeros(Int, n + 1, m + 1)
    for i in n:-1:1, j in m:-1:1; best[i, j] = a[i] == b[j] ? best[i + 1, j + 1] + 1 : max(best[i + 1, j], best[i, j + 1]); end
    found = Set{Id}(); i = j = 1
    while i <= n && j <= m; a[i] == b[j] ? (push!(found, a[i]); i += 1; j += 1) : best[i + 1, j] >= best[i, j + 1] ? (i += 1) : (j += 1); end
    return found
end
find_moved(base, side) = Set{Id}(x for (g, l) in side.order for x in setdiff(l, find_common(get(base.order, g, Id[]), l)))
# One part of one thing. `choose` decides a conflict; a side that has the part of each base did not change it.
function merge_part(bases, s, t, choose)
    s == t && return t
    all(==(s), bases) && return t
    all(==(t), bases) && return s
    return choose(s, t)
end
function merge_programs(bases, source, target, choose)
    FAULT === :first_base && (bases = bases[1:1])
    p = Program(); moved_s = union((find_moved(b, source) for b in bases)...); moved_t = union((find_moved(b, target) for b in bases)...)
    for id in union(keys(source.contents), keys(target.contents))
        c = merge_part([get(b.contents, id, nothing) for b in bases], get(source.contents, id, nothing), get(target.contents, id, nothing), (s, t) -> choose(:content, id, s, t))
        c === nothing || (p.contents[id] = c)
    end
    for id in union(keys(source.names), keys(target.names))
        s, t = get(source.names, id, nothing), get(target.names, id, nothing)
        p.names[id] = s === nothing ? t : t === nothing ? s : merge_part([get(b.names, id, nothing) for b in bases], s, t, (s, t) -> choose(:name, id, s, t))
    end
    # the places: the list of the target, and then each thing that only the source moved or made, behind the one before it
    places_s = Dict(x => g for (g, l) in source.order for x in l); places_t = Dict(x => g for (g, l) in target.order for x in l)
    is_taken(x) = haskey(places_s, x) && (!haskey(places_t, x) || (x in moved_s && !(x in moved_t)))
    for (x, c) in collect(p.contents)            # a group with a thing in it stays
        c isa Group && continue; g = is_taken(x) ? places_s[x] : places_t[x]
        haskey(p.contents, g) || (p.contents[g] = get(() -> source.contents[g], target.contents, g))
    end
    for (g, c) in p.contents; c isa Group && (p.order[g] = Id[x for x in get(target.order, g, Id[]) if haskey(p.contents, x) && !is_taken(x)]); end
    for (g, l) in source.order
        haskey(p.order, g) || continue; list = p.order[g]; before = nothing
        for x in l
            haskey(p.contents, x) || continue
            if is_taken(x)
                i = before === nothing ? 1 : findfirst(==(before), list) + 1
                while i <= length(list) && list[i] < x && (list[i] in moved_t && !is_taken(list[i])); i += 1; end
                insert!(list, i, x); before = x
            elseif x in list; before = x; end
        end
    end
    while true                                   # two methods with the same types are a conflict too
        p = forget_names!(bind_open(p)); d = find_double(p); d === nothing && return p
        x = choose(:double, d, d...); delete!(p.contents, x); for l in values(p.order); filter!(!=(x), l); end
    end
end
function find_ancestors(origins, n)
    found = Set{Int}(); work = [n]
    while !isempty(work); x = pop!(work); x in found || (push!(found, x); append!(work, origins[x])); end
    return found
end
function find_bases(origins, a, b, is_known = x -> true)     # the last common programs
    common = filter(is_known, intersect(find_ancestors(origins, a), find_ancestors(origins, b)))
    return sort!([x for x in common if !any(y -> y != x && x in find_ancestors(origins, y), common)])
end
