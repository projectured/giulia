# A model of the macros: a main program names a macro program, which can name an older one. All of them are
# programs of the model in `bound-database.jl`. A small interpreter runs a macro and writes down the functions
# that ran and the questions that it asked. `macro-program-costs.jl` makes the table of the plan with it, and
# `macro-program-edits.jl` makes random edits and merges.
#
# Code is a tree of `Expr`. A use is a number, a definition in a call is a `Define`, and a variable is a symbol.
# The environment variable FAULT names one deliberate fault, as in `bound-database.jl`.
include("bound-database-compiler.jl")

# ── the data ────────────────────────────────────────────────────────────────
struct Macro_ <: Content; comment::String; arguments::Vector{Symbol}; body::Expr; end    # its name is a part, as of each thing
struct Call_ <: Content; comment::String; code::Expr; end                  # a call between the definitions
struct Define; id::Id; content::Content; end                               # a definition in a call
Base.:(==)(a::Define, b::Define) = a.id == b.id && a.content == b.content
Base.hash(d::Define, h::UInt) = hash(d.content, hash(d.id, hash(:Define, h)))
Base.isequal_exprarg(a::Define, b::Define) = a == b       # without it, two equal trees with a `Define` are not equal
struct Chain; program::Program; macros::Union{Nothing,Chain}; end          # a program and the macro program that it names
const BUILTINS = (:content, :name, :fields, :field, :thing, :each, :count, :error, :is_number)
const TYPES = (:Int, :Bool, :Code, :List)
has_name(::Call_) = false
change_uses(change, d::Define) = Define(d.id, change_uses(change, d.content))
change_uses(change, c::Macro_) = Macro_(c.comment, c.arguments, change_uses(change, c.body))
change_uses(change, c::Call_) = Call_(c.comment, change_uses(change, c.code))
get_definitions(id, c::Call_) = [id => c; Pair{Id,Content}[a.id => a.content for a in c.code.args if a isa Define]]
function get_definitions(id, c::Macro_)      # a field that a quote defines is a thing of the macro program
    found = Pair{Id,Content}[id => c]
    each_expression(c.body) do e
        e.head === :struct || return
        push!(found, "$id/$(length(found))" => Struct("", [f.args[1].id => f.args[2] for f in e.args[2:end] if f isa Expr && f.head === :(::) && f.args[1] isa Use]))
    end
    return found
end
each_expression(look, e) = e isa Expr && (look(e); foreach(a -> each_expression(look, a), e.args); nothing)
has_call(e) = (found = false; each_expression(x -> found |= x.head === :macrocall, e); found)
# The uses outside of a quote mean things of this program, and the ones in a quote things of the program that uses the macros.
function collect_names(p::Program, in_quotes)
    found = Set{Id}()
    walk(e, quoted) = e isa Use ? (quoted == in_quotes && !is_open(e) && push!(found, e.id)) : e isa Expr && foreach(a -> walk(a, e.head === :quote || quoted && e.head !== :$), e.args)
    for c in values(p.contents); c isa Union{Macro_,Method_} ? walk(c.body, false) : in_quotes || union!(found, (u.id for u in collect_uses(c) if !is_open(u))); end
    return found
end

# ── variables ───────────────────────────────────────────────────────────────
is_word(e, i) = e.head === :call && i == 1 && (e.args[1] in OPERATORS || e.args[1] in BUILTINS)     # it is no variable
change_variables(change, e) = e isa Symbol ? (e in TYPES ? e : change(e)) : e isa Expr ? Expr(e.head, Any[is_word(e, i) ? a : change_variables(change, a) for (i, a) in enumerate(e.args)]...) : e
function number_variables(e, prefix, numbers = Dict{Symbol,Symbol}())
    FAULT === :with_names && return e
    return change_variables(v -> get!(() -> Symbol(prefix, length(numbers) + 1), numbers, v), e)
end
# A content without names and comments: what the machine code of a macro function is made from.
drop_code_names(c::Content) = drop_names(c)
drop_code_names(c::Macro_) = number_variables(Expr(:macro, c.arguments..., c.body), "a")
drop_code_names(c::Method_) = number_variables(Expr(:function, Expr(:call, c.owner, [Expr(:(::), a, t) for (a, t) in c.arguments]...), c.body), "a")
drop_names(c::Macro_) = Macro_("", Symbol[], drop_code_names(c))
drop_names(c::Call_) = Call_("", make_key(c.code)[1])

# ── the plain program ───────────────────────────────────────────────────────
struct Plain
    program::Program                 # what the compiler gets: the written definitions and the made ones
    methods::Dict{Any,Id}
    errors::Dict{Id,String}          # of each written definition that a macro call blocks
    bytes::Dict{Any,UInt}
end
# The hash of the machine code of a macro, of the method for a function with a list of types, or of a constant.
# It is 0 when there is none, because a later edit can add it.
get_bytes(p::Plain, key) = get!(p.bytes, key) do
    id = key[1] === :method ? get(p.methods, key[2:3], "") : key[2]; c = get(p.program.contents, id, nothing)
    c === nothing ? UInt(0) : hash(drop_code_names(c))
end
# A question about the main program. Only a written definition gives an answer.
function answer_question(definitions, names, (kind, id))
    kind === :name && return get(names, id, nothing)
    c = get(definitions, id, nothing); c === nothing && return nothing
    c isa Struct && return Expr(:struct, bind_use(id), [Expr(:(::), bind_use(f), t) for (f, t) in c.fields]...)
    c isa Function_ && return Expr(:function, bind_use(id))
    c isa Constant && return c.value
    c isa Method_ || return nothing
    return number_variables(drop_code_names(c), "c~")
end

# ── one macro call ──────────────────────────────────────────────────────────
struct Stop <: Exception; reason::String; end
struct Failure; reason::String; end
struct Kept; ran::Dict{Any,UInt}; asked::Dict{Any,UInt}; result::Any; end       # the record of a call, and its code or its failure
struct Store; records::Dict{Any,Vector{Kept}}; runs::Base.RefValue{Int}; end
Store() = Store(Dict(), Ref(0))
const LEVELS = 8                     # 100 in the plan
mutable struct Runner; macros::Plain; definitions::Dict{Id,Content}; names::Dict{Id,String}; ran::Dict{Any,UInt}; asked::Dict{Any,UInt}; steps::Int; end
struct Returned; value::Any; end
get_value_type(x) = x isa Bool ? :Bool : x isa Int ? :Int : x isa Vector ? :List : :Code
function note!(r::Runner, key)       # writes down what ran, also when there was nothing to run
    h = get_bytes(r.macros, key); is_forgotten = FAULT === :no_functions || FAULT === :only_macro && key[1] !== :macro || FAULT === :no_missing && h == 0
    is_forgotten || (r.ran[key] = h); return h != 0
end
function ask_question(r::Runner, kind, id)
    answer = answer_question(r.definitions, r.names, (kind, id)); FAULT === :no_questions || (r.asked[(kind, id)] = hash(answer))
    return answer === nothing ? throw(Stop("the main program has no such thing")) : answer
end
get_thing(x) = x isa Use ? x : x isa Define ? bind_use(x.id) : x isa Expr && x.head in (:struct, :function) && x.args[1] isa Use ? x.args[1] : throw(Stop("no thing"))
function call_function(r, f::Use, values)
    key = (:method, f.id, Any[get_value_type(v) for v in values]); note!(r, key) || throw(Stop("no method"))
    m = r.macros.program.contents[r.macros.methods[key[2:3]]]; x = run_body(r, m.body, Dict{Symbol,Any}(a => v for ((a, _), v) in zip(m.arguments, values)))
    return x isa Returned ? x.value : throw(Stop("no value"))
end
function run_body(r, e, variables)
    (r.steps += 1) > 2000 && throw(Stop("too many steps"))
    e isa Expr && e.head === :block && (for a in e.args; x = run_body(r, a, variables); x isa Returned && return x; end; return nothing)
    e isa Expr && e.head === :return && return Returned(evaluate(r, e.args[1], variables))
    e isa Expr && e.head === :(=) && (variables[e.args[1]] = evaluate(r, e.args[2], variables); return nothing)
    if e isa Expr && e.head === :if
        x = evaluate(r, e.args[1], variables); x isa Bool || throw(Stop("no Bool")); return x ? run_body(r, e.args[2], variables) : length(e.args) > 2 ? run_body(r, e.args[3], variables) : nothing
    end
    evaluate(r, e, variables); return nothing
end
function evaluate(r, e, variables)
    (r.steps += 1) > 2000 && throw(Stop("too many steps"))
    e isa Symbol && return haskey(variables, e) ? variables[e] : throw(Stop("no variable $e"))
    e isa Use && return note!(r, (:constant, e.id)) && r.macros.program.contents[e.id] isa Constant ? r.macros.program.contents[e.id].value : throw(Stop("no constant"))
    e isa Expr || return e
    e.head === :quote && return build_code(r, e.args[1], variables)
    e.head === :failed && throw(Stop("the macro has an error: $(e.args[1])"))
    e.head === :block && (foreach(a -> run_body(r, a, variables), e.args[1:end-1]); return evaluate(r, e.args[end], variables))
    e.head === :call || throw(Stop("the language has no $(e.head)"))
    f = e.args[1]; f === :each && return Any[call_function(r, e.args[3], Any[x]) for x in evaluate(r, e.args[2], variables)]
    x = Any[evaluate(r, a, variables) for a in e.args[2:end]]; f isa Use && return call_function(r, f, x)
    if f in OPERATORS; all(v -> v isa Int, x) || throw(Stop("no Int")); return getfield(Base, f)(x...); end
    f === :content && return ask_question(r, :content, get_thing(x[1]).id)
    f === :name && return length(ask_question(r, :name, get_thing(x[1]).id))          # the model has no texts, so it gives the count of the characters
    f === :thing && return get_thing(x[1])
    f === :is_number && return x[1] isa Int
    f === :count && return x[1] isa Vector ? length(x[1]) : throw(Stop("no list"))
    f === :field && return x[1] isa Expr && x[1].head === :(::) ? x[1].args[1] : throw(Stop("no field"))
    if f === :fields
        s = x[1] isa Define && x[1].content isa Struct ? answer_question(Dict(x[1].id => x[1].content), r.names, (:content, x[1].id)) : x[1]
        return s isa Expr && s.head === :struct ? Any[s.args[2:end]...] : throw(Stop("no struct"))
    end
    throw(Stop("the macro calls error"))
end
# A quote: `$x` puts in a value, and `$(x...)` a list. A variable of a quote gets a mark, so it is no variable of the call.
function build_code(r, e, variables)
    e isa Symbol && return e in TYPES ? e : Symbol("q~", e)
    e isa Expr || return e
    if e.head === :$; x = evaluate(r, e.args[1], variables); return x isa Vector ? throw(Stop("a list at the place of one value")) : x; end
    args = Any[]
    for (i, a) in enumerate(e.args)
        if is_word(e, i); push!(args, a)
        elseif a isa Expr && a.head === :$ && a.args[1] isa Expr && a.args[1].head === :...
            x = evaluate(r, a.args[1].args[1], variables); x isa Vector || throw(Stop("no list")); append!(args, x)
        else push!(args, build_code(r, a, variables)); end
    end
    return Expr(e.head, args...)
end
# The content of a call, without what belongs to its place: the names of its variables, the numbers of its open uses, its comments.
function make_key(code)
    variables = Dict{Symbol,Symbol}(); opens = Dict{Id,Use}()
    key = number_variables(code, "v", variables)
    key = change_uses((u, _) -> startswith(u.id, "?") ? get!(() -> Use("?$(length(opens) + 1)", u.name), opens, u.id) : u, key)
    key = Expr(key.head, Any[a isa Define ? Define(a.id, drop_names(a.content isa Function_ ? Function_("") : a.content)) : a for a in key.args]...)
    return key, Dict(v => k for (k, v) in variables), Dict(v.id => Use(k, v.name) for (k, v) in opens)
end
struct MacroStep; macros::Union{Nothing,Plain}; definitions::Dict{Id,Content}; names::Dict{Id,String}; store::Store; end
function find_code(s::MacroStep, key)
    s.macros === nothing && return Failure("the program names no macro program")
    for k in get(s.store.records, key, Kept[])
        all(((x, h),) -> get_bytes(s.macros, x) == h, k.ran) && all(((q, h),) -> hash(answer_question(s.definitions, s.names, q)) == h, k.asked) && return k.result
    end
    s.store.runs[] += 1; r = Runner(s.macros, s.definitions, s.names, Dict(), Dict(), 0); m = key.args[1]
    result = try
        note!(r, (:macro, m.id)) && s.macros.program.contents[m.id] isa Macro_ || throw(Stop("no such macro")); c = s.macros.program.contents[m.id]
        length(c.arguments) == length(key.args) - 1 || throw(Stop("the macro has $(length(c.arguments)) arguments"))
        x = run_body(r, c.body, Dict{Symbol,Any}(zip(c.arguments, key.args[2:end]))); x isa Returned && !(x.value isa Vector) || throw(Stop("no code"))
        numbers = Dict{Symbol,Symbol}(); is_made(v) = (t = string(v); startswith(t, "q~") || startswith(t, "c~"))
        change_variables(v -> is_made(v) && FAULT !== :raw_variables ? get!(() -> Symbol("m", length(numbers) + 1), numbers, v) : v, x.value)
    catch e; e isa Stop ? Failure(e.reason) : rethrow() end
    push!(get!(() -> Kept[], s.store.records, key), Kept(r.ran, r.asked, result)); return result
end
get_items(e) = e isa Expr && e.head === :block ? reduce(vcat, Any[get_items(a) for a in e.args]; init = Any[]) : Any[e]
# The code of a call at its place, with the calls that it contains. Each made variable and each made thing without a
# written name is found by the place of the call and its number in the code.
function expand_call(s::MacroStep, code, place, level)
    level > LEVELS && throw(Stop("more than $LEVELS levels"))
    key, variables, opens = make_key(code); result = find_code(s, key); result isa Failure && throw(Stop(result.reason))
    owners = Set{Any}(x.args[1] isa Expr ? x.args[1].args[1] : x.args[1] for x in get_items(result) if x isa Expr && x.head in (:struct, :function))
    e = change_variables(result) do v
        haskey(variables, v) ? variables[v] : FAULT === :raw_variables ? Symbol(chopprefix(string(v), "q~")) : v in owners ? bind_use("$place#$v") : Symbol(v, "@", place)
    end
    e = change_uses((u, _) -> get(opens, u.id, u), e)
    FAULT === :absolute_places && push!(empty!(s.store.records[key]), Kept(Dict(), Dict(), e))
    return expand_code(s, e, place, level + 1)
end
function expand_code(s::MacroStep, e, place, level)
    k = 0
    walk(e, quoted) = !(e isa Expr) ? e : e.head === :macrocall && !quoted ? (k += 1; expand_call(s, e, "$place.$k", level)) :
        Expr(e.head, Any[walk(a, e.head === :quote || quoted && e.head !== :$) for a in e.args]...)
    return walk(e, false)
end

# ── the macro step ──────────────────────────────────────────────────────────
read_arguments(call) = Pair{Symbol,Any}[a isa Expr && a.head === :(::) && a.args[1] isa Symbol ? a.args[1] => read_made_type(a.args[2]) : throw(Stop("no argument")) for a in call.args[2:end]]
read_made_type(t) = t isa Use || t in TYPES ? t : throw(Stop("no type"))
function read_made(e, id)            # a definition that a macro made
    e isa Define && return e.id => e.content
    e isa Expr && e.head === :struct && e.args[1] isa Use && return e.args[1].id => Struct("", Pair{Id,Any}[f isa Expr && f.head === :(::) && f.args[1] isa Use ? f.args[1].id => read_made_type(f.args[2]) : throw(Stop("no field")) for f in e.args[2:end]])
    e isa Expr && e.head === :function && e.args[1] isa Use && return e.args[1].id => Function_("")
    e isa Expr && e.head === :function && e.args[1] isa Expr && e.args[1].args[1] isa Use && return id => Method_("", e.args[1].args[1], read_arguments(e.args[1]), e.args[2])
    throw(Stop("no definition"))
end
# The calls run in any order, and the compiler starts after the last one.
function make_plain(chain::Chain, store::Store)
    macros = chain.macros === nothing ? nothing : make_plain(chain.macros, store); p = chain.program
    definitions = Dict{Id,Content}(x => d for (id, c) in p.contents for (x, d) in get_definitions(id, c))
    names = macros === nothing ? p.names : merge(macros.program.names, p.names); s = MacroStep(macros, definitions, names, store)
    found = Dict{Id,Vector{Pair{Content,Id}}}(); errors = Dict{Id,String}(); add!(id, c, from) = push!(get!(() -> Pair{Content,Id}[], found, id), c => from)
    for (id, c) in shuffle(collect(p.contents))
        if c isa Call_
            for a in c.code.args; a isa Define && a.content isa Function_ && add!(a.id, a.content, id); end
            try
                made = [read_made(e, "$id/$k") for (k, e) in enumerate(get_items(expand_call(s, c.code, id, 1)))]
                for (x, d) in made
                    d isa Function_ && any(y -> y[2] == id, get(found, x, [])) || add!(x, d, id)
                    FAULT === :made_content && (definitions[x] = d)
                end
                for (_, d) in made; d isa Method_ && occursin('#', d.owner.id) && !haskey(found, d.owner.id) && add!(d.owner.id, Function_(""), id); end
            catch e; e isa Stop || rethrow(); errors[id] = e.reason; end
        elseif c isa Union{Macro_,Method_} && has_call(c.body)
            body = try expand_code(s, c.body, id, 1) catch e; e isa Stop || rethrow(); errors[id] = e.reason; Expr(:block, Expr(:failed, e.reason)) end
            add!(id, c isa Macro_ ? Macro_(c.comment, c.arguments, body) : Method_(c.comment, c.owner, c.arguments, body), id)
        elseif !(c isa Group); add!(id, c, id); end
    end
    contents = Dict{Id,Content}(); methods = Dict{Any,Vector{Id}}()     # no rule takes the first one, so the order of the calls changes nothing
    for (id, l) in found
        length(l) == 1 || FAULT === :first_wins ? (contents[id] = l[1][1]) : for (_, from) in l; errors[from] = "two definitions of one thing"; end
    end
    for (id, c) in contents; c isa Method_ && push!(get!(() -> Id[], methods, (c.owner.id, Any[get_type(Program(names, contents, Dict()), t) for (_, t) in c.arguments])), id); end
    for l in values(methods), id in (FAULT === :first_wins ? l[2:end] : l)
        length(l) > 1 && (errors[found[id][1][2]] = "two methods with the same types"; delete!(contents, id))
    end
    for id in keys(contents); haskey(names, id) || contents[id] isa Method_ || (names === p.names && (names = copy(names)); names[id] = "made"); end
    plain = Program(names, contents, Dict()); return Plain(plain, make_types(plain).methods, errors, Dict())
end

# ── the fields ──────────────────────────────────────────────────────────────
# A field is bound after the macro step, because the type of the object can come from a macro. Each open use keeps a
# mark on its way through the macros. Its copies in the plain program have types, and they say which field it is.
function bind_fields(chain::Chain, store::Store)
    p = chain.program
    while true
        opens = Use[]; marked = copy(p)
        for (id, c) in p.contents; marked.contents[id] = change_uses((u, place) -> is_open(u) && place isa Object ? (push!(opens, u); Use("?~$(length(opens))", u.name)) : u, c); end
        isempty(opens) && return p
        plain = FAULT === :bind_before ? marked : make_plain(Chain(marked, chain.macros), store).program; types = make_types(plain); found = Dict{Id,Set{Id}}()
        for c in values(plain.contents)
            c isa Method_ || continue; variables = find_variables(types, c)
            each_use(c) do u, place
                startswith(u.id, "?") && place isa Object || return
                union!(get!(() -> Set{Id}(), found, u.id), find_things(plain, nothing, types, variables, u.name, place))
            end
        end
        new = copy(p); for (id, c) in marked.contents; new.contents[id] = change_uses((u, _) -> !startswith(u.id, "?") ? u : length(get(found, u.id, ())) == 1 ? bind_use(only(found[u.id])) : leave_open(u.name), c); end
        new == p && return p; p = new
    end
end

# ── programs that name each other ───────────────────────────────────────────
mutable struct World; programs::Vector{Program}; above::Vector{Int}; origins::Vector{Vector{Int}}; branches::Vector{Int}; end
get_chain(w, n) = n == 0 ? nothing : Chain(w.programs[n], get_chain(w, w.above[n]))
add_program!(w, p, above, origins) = (push!(w.programs, p); push!(w.above, above); push!(w.origins, origins); length(w.programs))
find_names(w, n) = n == 0 ? Dict{Id,String}() : merge(find_names(w, w.above[n]), w.programs[n].names)
# A program keeps the name of each thing that it uses, or that a quote of its macro program uses, also when the thing is gone.
function complete_names(w, p, above, sources)
    known = find_names(w, above); needed = collect_names(p, false)
    above == 0 || union!(needed, collect_names(w.programs[above], true)); old = nothing; new = nothing
    for id in needed
        (haskey(p.names, id) || haskey(known, id) || FAULT === :no_old_names) && continue
        old === nothing && (old = merge(Dict{Id,String}(), (find_names(w, n) for n in sources)...)); haskey(old, id) || continue
        new === nothing && (new = copy(p)); new.names[id] = old[id]
    end
    return new === nothing ? p : new
end
# An edit of the program `level` steps above a main program makes a new version of it, and of each program below it.
function edit_program!(w, n, level, edit)
    level == 0 && return add_program!(w, complete_names(w, edit(w.programs[n]), w.above[n], [n]), w.above[n], [n])
    above = w.above[n] == 0 ? (level == 1 ? add_program!(w, edit(Program()), 0, Int[]) : error("no macro program")) : edit_program!(w, w.above[n], level - 1, edit)
    return add_program!(w, complete_names(w, w.programs[n], above, [n]), above, [n])
end
# The merge goes up the chain first. Each level has its own last common programs.
function merge_numbers!(w, a, b, choose, bases = nothing)
    (a == 0 || a == b || a in find_ancestors(w.origins, b)) && return b
    (b == 0 || b in find_ancestors(w.origins, a)) && return a
    common = bases === nothing ? find_bases(w.origins, a, b) : bases
    above = merge_numbers!(w, w.above[a], w.above[b], choose, FAULT === :main_bases ? filter(!=(0), w.above[common]) : nothing)
    FAULT === :target_macros && (above = w.above[b])
    p = merge_programs(isempty(common) ? [Program()] : w.programs[common], w.programs[a], w.programs[b], choose)
    return add_program!(w, complete_names(w, p, above, [a, b]), above, [b, a])
end
