# Counts what an edit reaches when the language has the features that the editor needs: a method that the
# program selects when it runs, type parameters, closures, and data that can change. As in
# count-questions.jl, a question gets each fact through `ask`, which records what was read. The probe
# makes no machine code: the text for LLVM stands for it. An interpreter runs the tests.
#
# It compares three designs:
#   wide       a caller reads the list of methods, the type of a closure holds its text, and the use of a
#              field reads the whole struct
#   exact      a call goes to a slot that is named by what the caller knows, so the caller reads only the type
#              of the result; a closure is named by its place; the use of a field reads the place of the field
#   declared   the same, but a function is compiled one time for its declared types, and for the exact types
#              of a call only where it has a type parameter. The two others compile for the exact types of
#              each call, as Julia does.
# The program has 100 callers of each thing, so an edit that reaches all callers shows a large number.
# Run: julia --startup-file=no probe/count-hard-features.jl
const CALLERS = 100
const Question = Tuple{Symbol,Any}
struct Record; reads::Vector{Pair{Question,UInt}}; answer::Any; end
struct Program
    definitions::Dict{String,Any}                      # the place of a definition => its tree
    promises::Dict{String,Any}                         # a function => the result type of each of its methods
    fine::Bool
    exact::Bool
    store::Dict{Question,Vector{Record}}               # shared by all programs of one design
    answers::Dict{Question,Any}
    stack::Vector{Vector{Pair{Question,UInt}}}
    asked::Vector{Question}
end
function ask(p::Program, kind::Symbol, name)
    q = (kind, name)
    haskey(p.answers, q) || (p.answers[q] = find_answer(p, q))
    isempty(p.stack) || push!(p.stack[end], q => hash(p.answers[q]))
    return p.answers[q]
end
aside(f, p) = (push!(p.stack, []); try f() finally pop!(p.stack) end)      # asks, and records nothing
fits(p, record) = all(((q, h),) -> hash(aside(() -> ask(p, q...), p)) == h, record.reads)
function find_answer(p, q)
    q[1] === :definition && return get(p.definitions, q[2], nothing)
    q[1] === :promise && return get(p.promises, q[2], nothing)
    q[1] === :methods && return sort!([s for (s, d) in p.definitions if d.head === :function && function_name(d) == q[2]])
    records = get!(p.store, q, Record[]); i = findfirst(r -> fits(p, r), records)
    i === nothing || return records[i].answer
    push!(p.stack, []); push!(p.asked, q)
    answer = compute(p, Val(q[1]), q[2])
    push!(records, Record(unique(pop!(p.stack)), answer))
    return answer
end

# The parts of a definition.
signature(d) = d.args[1].head === :where ? d.args[1].args[1] : d.args[1]
function_name(d) = string(signature(d).args[1])
arguments(d) = [(a.args[1], a.args[2]) for a in signature(d).args[2:end]]
parameters(d) = d.args[1].head === :where ? d.args[1].args[2:end] : Any[]
struct_head(d) = (s = d.args[2]; s isa Expr && s.head === :<: ? s.args[1] : s)
struct_parameters(d) = (s = struct_head(d); s isa Expr ? s.args[2:end] : Any[])
fields(d) = [(f.args[1], f.args[2]) for f in d.args[3].args]
place_of(d) = d.head === :function ? "$(function_name(d))($(join(last.(arguments(d)), ", ")))" :
    d.head === :abstract ? string(d.args[1]) : (s = struct_head(d); string(s isa Expr ? s.args[1] : s))

# A type is a tuple: ("Int",), ("Box", ("Int",)), or ("closure", place of the owner,
# number, types of the owner, types of the captured values).
const INT, BOOL, ANY, NOTHING = ("Int",), ("Bool",), ("Any",), ("nothing",)
type_of(x, bound = Dict()) = x isa Symbol ? get(bound, x, (string(x),)) : (string(x.args[1]), [type_of(a, bound) for a in x.args[2:end]]...)
show_type(t) = t[1] == "closure" ? "closure $(t[3]) of $(t[2])" * (length(t) > 5 ? string(t[6]) : "") : length(t) == 1 ? t[1] : "$(t[1]){$(join(show_type.(t[2:end]), ","))}"
compute(p, ::Val{:shape}, name) = (d = ask(p, :definition, name); d === nothing || d.head === :function ? :none : d.head === :abstract ? :abstract : d.args[1] ? :mutable : :value)
compute(p, ::Val{:parent}, name) = (d = ask(p, :definition, name); d === nothing || d.head !== :struct || !(d.args[2] isa Expr && d.args[2].head === :<:) ? ANY : type_of(d.args[2].args[2]))
shape(p, t) = t in (INT, BOOL, NOTHING) ? :number : t == ANY ? :abstract : t[1] == "closure" ? :closure : ask(p, :shape, t[1])
is_exact(p, t) = shape(p, t) !== :abstract
is_below(p, t, w) = t == w || w == ANY || (shape(p, t) in (:value, :mutable) && ask(p, :parent, t[1]) == w)

# The memory of a value. Data that can change, and a value with more than two words, is behind a pointer.
bound_types(d, t) = Dict{Any,Any}(zip(struct_parameters(d), t[2:end]))
compute(p, ::Val{:words}, t) = (d = ask(p, :definition, t[1]); reduce(vcat, [get_words(p, type_of(x, bound_types(d, t))) for (_, x) in fields(d)]; init = String[]))
compute(p, ::Val{:layout}, t) = (w = ask(p, :words, t); length(w) > 2 ? ["ptr"] : w)
get_words(p, t) = t == INT ? ["i64"] : t == BOOL ? ["i8"] : t == NOTHING ? String[] : shape(p, t) === :value ? ask(p, :layout, t) : ["ptr"]
function compute(p, ::Val{:field}, (t, name))          # the place and the type of one field
    d = ask(p, :definition, t[1]); at = 0
    for (f, x) in fields(d)
        ft = type_of(x, bound_types(d, t)); string(f) == name && return (at, ft); at += length(get_words(p, ft))
    end
end

# Which method does a call select? `signature` holds the declared types; a type parameter is ("where", name).
compute(p, ::Val{:signature}, s) = (d = ask(p, :definition, s); b = Dict{Any,Any}(a => ("where", string(a)) for a in parameters(d)); [type_of(x, b) for (_, x) in arguments(d)])
has_parameter(w) = w[1] == "where" || any(a -> a isa Tuple && has_parameter(a), w[2:end])
covers(p, w, t) = w[1] == "where" || (has_parameter(w) ? t[1] == w[1] : is_below(p, t, w))
can_meet(p, w, t) = covers(p, w, t) || (!has_parameter(w) && is_below(p, w, t))
rank(w, t) = w == t ? 3 : has_parameter(w) ? 2 : w == ANY ? 0 : 1
reach(p, f, ts, test) = [s => w for s in ask(p, :methods, f) for w in (ask(p, :signature, s),) if length(w) == length(ts) && all(test(p, a, t) for (a, t) in zip(w, ts))]
function compute(p, ::Val{:select}, (f, ts))           # for exact types
    found = reach(p, f, ts, covers); isempty(found) && return nothing
    return first(found[argmax([sum(rank.(w, ts); init = 0) for (_, w) in found])])
end
# The types that a method is compiled for.
instance_types(p, w, ts) = Any[has_parameter(a) ? t : p.exact && is_exact(p, t) ? t : a for (a, t) in zip(w, ts)]
# What is behind a slot: one instance for exact types, else each one that the program can select.
function compute(p, ::Val{:link}, (f, ts))
    if all(t -> is_exact(p, t), ts)
        s = ask(p, :select, (f, ts)); return s === nothing ? [] : [(s, instance_types(p, ask(p, :signature, s), ts))]
    end
    return [(s, instance_types(p, w, [is_exact(p, t) || !is_below(p, a, t) ? t : a for (a, t) in zip(w, ts)])) for (s, w) in reach(p, f, ts, can_meet)]
end
function compute(p, ::Val{:result}, (f, ts))
    promise = ask(p, :promise, f); promise === nothing || return promise
    found = unique([ask(p, :result_of, i) for i in ask(p, :link, (f, ts))])
    return length(found) == 1 ? found[1] : ANY         # the methods do not agree, so the caller knows nothing
end
compute(p, ::Val{:result_of}, i) = ask(p, :instance, i).result

# One function or closure for one list of types: its result type, its text for LLVM, its errors, and the
# slots that it calls.
compute(p, ::Val{:closure}, (owner, number)) = get_closures(ask(p, :definition, owner))[number]
function get_closures(d)
    found = []; names = Set{Symbol}(first.(arguments(d)))
    function walk(e)
        e isa Expr || return
        e.head === :(=) && e.args[1] isa Symbol && push!(names, e.args[1])
        e.head === :-> ? push!(found, (e, sort!(collect(intersect(names, get_symbols(e.args[2])))))) : foreach(walk, e.args)
    end
    walk(d.args[2]); return found
end
get_symbols(x) = x isa Symbol ? Set([x]) : x isa Expr ? union(Set{Symbol}(), map(get_symbols, x.args)...) : Set{Symbol}()
function compute(p, ::Val{:instance}, (place, types))
    if place isa Tuple
        p.fine || ask(p, :definition, place[2])
        tree, names = ask(p, :closure, (place[2], place[3]))
        variables = Dict{Symbol,Any}(tree.args[1] => types[1], (names .=> place[5])...)
        return write_function(p, Expr(:return, tree.args[2]), variables, place, types)
    end
    d = ask(p, :definition, place)
    return write_function(p, d.args[2], Dict{Symbol,Any}(a => t for ((a, _), t) in zip(arguments(d), types)), place, types)
end
function write_function(p, body, variables, place, types)
    results, calls, errors = [], [], String[]; number = 0
    heads = [join(get_words(p, t), ",") for t in types]
    words(t) = join(get_words(p, t), ",")
    function write_call(f, a)
        ts = Any[x[1] for x in a]; s = join(last.(a), ", ")
        if f in ("+", "*", "<", "==")
            exact = !any(t -> t == ANY, ts)
            return (f in ("<", "==") ? BOOL : exact ? INT : ANY, exact ? "$f $s" : "$f by table $s")
        elseif haskey(variables, Symbol(f))            # a closure: its value holds the slot of its code
            c = variables[Symbol(f)]; push!(calls, (c, ts)); r = ask(p, :result_of, (c, ts))
            return (r, "call $(words(r)) " * (p.fine ? "code in %$f" : show_type(c)) * "($s)")
        end
        p.fine || ask(p, :methods, f)
        push!(calls, (f, ts)); r = ask(p, :result, (f, ts))
        target = p.fine ? "slot $f[$(join(show_type.(ts), ","))]" : join(["$(m[1])[$(join(show_type.(m[2]), ","))]" for m in ask(p, :link, (f, ts))], " or ")
        return (r, "call $(words(r)) $target($s)")
    end
    function walk(e)
        e isa Bool && return (BOOL, string(e)); e isa Int && return (INT, string(e))
        e === :nothing && return (NOTHING, "nothing"); e isa Symbol && return (variables[e], "%$e")
        if e.head === :block
            return (NOTHING, join([walk(x)[2] for x in e.args], "; "))
        elseif e.head === :return
            t, s = walk(e.args[1]); push!(results, t); return (t, "return $(words(t)) $s")
        elseif e.head === :->
            number += 1; names = ask(p, :closure, (place, number))[2]
            c = ("closure", place, number, types, Any[variables[n] for n in names]); p.fine || (c = (c..., hash(e)))
            return (c, "closure slot $(show_type(c)) {$(join(string.("%", names), ","))}")
        elseif e.head === :. || (e.head === :(=) && e.args[1] isa Expr)
            x = e.head === :. ? e : e.args[1]; t, s = walk(x.args[1])
            p.fine || ask(p, :definition, t[1])
            at, ft = ask(p, :field, (t, string(x.args[2].value)))
            e.head === :. && return (ft, "load $(words(ft)) $s+$at")
            return (ft, "store $(words(ft)) $(walk(e.args[2])[2]), $s+$at")
        elseif e.head === :(=)
            t, s = walk(e.args[2]); variables[e.args[1]] = t; return (t, "%$(e.args[1]) = $s")
        end
        f = type_of(e.args[1]); a = [walk(x) for x in e.args[2:end]]
        f[1] in ("+", "*", "<", "==") || haskey(variables, Symbol(f[1])) || ask(p, :shape, f[1]) === :none || return (f, "make $(join(ask(p, :words, f), ",")) ($(join(last.(a), ", ")))")
        return write_call(f[1], a)
    end
    text = walk(body)[2]; result = length(unique(results)) == 1 ? results[1] : ANY
    if place isa String
        promise = ask(p, :promise, split(place, '(')[1]); promise in (nothing, result) || push!(errors, "$place gives $(show_type(result)), not $(show_type(promise))")
    end
    return (; result, text = "$(join(heads, "; ")) -> $(words(result)): $text", errors, calls)
end

# The interpreter. The record of a test holds each selection that the program made, and the text of each
# function that ran.
struct Closure; type::Any; tree::Expr; variables::Dict{Symbol,Any}; end
struct Object; type::Any; values::Dict{Symbol,Any}; end
get_type(v) = v isa Bool ? BOOL : v isa Int ? INT : v === nothing ? NOTHING : v.type
function run_function(p, f, values, facts)
    ts = Any[get_type(v) for v in values]; s = ask(p, :select, (f, ts)); push!(facts, (:select, (f, ts)))
    p.fine || push!(facts, (:methods, f))
    s === nothing && error("no method")
    d = ask(p, :definition, s); i = (s, instance_types(p, ask(p, :signature, s), ts))
    return run_body(p, d.args[2], Dict{Symbol,Any}(zip(first.(arguments(d)), values)), i, facts)
end
function run_body(p, body, variables, i, facts)
    push!(facts, (:machine, i)); isempty(ask(p, :instance, i).errors) || error("an error in $(i[1])"); number = 0
    function walk(e)
        e isa Union{Bool,Int} && return e; e === :nothing && return nothing; e isa Symbol && return variables[e]
        e.head === :block && (foreach(walk, e.args[1:end-1]); return walk(e.args[end])); e.head === :return && return walk(e.args[1])
        if e.head === :->
            number += 1; names = get_closures(ask(p, :definition, i[1]))[number][2]; c = ("closure", i[1], number, i[2], Any[get_type(variables[n]) for n in names]); p.fine || (c = (c..., hash(e)))
            return Closure(c, e, Dict{Symbol,Any}(n => variables[n] for n in names))
        end
        e.head === :. && return walk(e.args[1]).values[e.args[2].value]
        e.head === :(=) && return e.args[1] isa Symbol ? (variables[e.args[1]] = walk(e.args[2])) : (walk(e.args[1].args[1]).values[e.args[1].args[2].value] = walk(e.args[2]))
        f = type_of(e.args[1]); v = Any[walk(x) for x in e.args[2:end]]
        f[1] == "+" && return sum(v); f[1] == "*" && return prod(v); f[1] == "<" && return v[1] < v[2]; f[1] == "==" && return v[1] == v[2]
        if haskey(variables, Symbol(f[1]))
            c = variables[Symbol(f[1])]; return run_body(p, c.tree.args[2], merge(c.variables, Dict{Symbol,Any}(c.tree.args[1] => v[1])), (c.type, Any[get_type(v[1])]), facts)
        end
        ask(p, :shape, f[1]) === :none && return run_function(p, f[1], v, facts)
        return Object(f, Dict{Symbol,Any}(zip(first.(fields(ask(p, :definition, f[1]))), v)))
    end
    return walk(body)
end
compute(p, ::Val{:machine}, (s, types)) = ask(p, :definition, s isa Tuple ? s[2] : s) === nothing ? "none" : ask(p, :instance, (s, types)).text
function run_test(p, t)
    records = get!(p.store, (:test, t), Record[]); i = findfirst(r -> fits(p, r), records)
    i === nothing || return records[i].answer, false
    facts = Question[]
    passed = aside(() -> try run_function(p, t, [], facts) === true catch e; e isa ErrorException || rethrow(); false end, p)
    push!(records, Record([q => hash(aside(() -> ask(p, q...), p)) for q in unique(facts)], passed))
    return passed, true
end

# One edit: the functions that the compiler looks at again, those that LLVM compiles, the tests that run.
struct Design; fine::Bool; exact::Bool; store::Dict{Question,Vector{Record}}; texts::Set{String}; end
strip_lines(e) = e isa Expr ? Expr(e.head, Any[strip_lines(a) for a in e.args if !(a isa LineNumberNode)]...) : e
read_definitions(text) = Dict{String,Any}(place_of(d) => d for d in map(strip_lines, filter(e -> e isa Expr, Meta.parseall(text).args)))
function run_cycle(design, text, promises)
    p = Program(read_definitions(text), promises, design.fine, design.exact, design.store, Dict(), [], [])
    tests = sort!([function_name(d) for d in values(p.definitions) if d.head === :function && startswith(function_name(d), "test_")])
    work = Any[(t * "()", []) for t in tests]; seen = Set{Any}(work); made = 0; errors = String[]
    while !isempty(work)
        i = pop!(work); answer = ask(p, :instance, i); append!(errors, answer.errors)
        answer.text in design.texts || (push!(design.texts, answer.text); made += 1)
        for (f, ts) in answer.calls, j in (f isa Tuple ? [(f, ts)] : ask(p, :link, (f, ts))); j in seen || (push!(seen, j); push!(work, j)); end
    end
    results = [run_test(p, t) for t in tests]
    return (checked = count(q -> q[1] === :instance, p.asked), made = made, ran = count(last, results), failed = count(!first, results), errors = unique(errors), passed = Dict(zip(tests, first.(results))))
end
# Each design starts from the program before the edit, with a store that holds only that program.
function count_edit(title, before, after; promises = Dict{String,Any}())
    print("| ", title)
    for (fine, exact) in ((false, true), (true, true), (true, false))
        design = Design(fine, exact, Dict(), Set()); first_time = run_cycle(design, before, promises); r = run_cycle(design, after, promises)
        check_results(before, first_time.passed); isempty(r.errors) && check_results(after, r.passed)
        fresh = run_cycle(Design(fine, exact, Dict(), Set()), after, promises); fresh.passed == r.passed || error("$title: kept results differ from new ones")
        print(" | ", join((r.checked, r.made, r.ran), " / "))
        exact || println(" | ", r.failed, isempty(r.errors) ? "" : ", " * r.errors[1], " |")
    end
end
# The outcomes of the tests must be those of Julia.
function check_results(text, passed)
    m = Module(); Core.eval(m, Meta.parseall(text))
    for (t, outcome) in passed
        julia = try Base.invokelatest(Base.invokelatest(getfield, m, Symbol(t))) === true catch; false end
        julia == outcome || error("$t gives $julia in Julia and $outcome here")
    end
end
many(f) = join(f(i) for i in 1:CALLERS)

const ITEMS = """
abstract type Item end
struct Label <: Item
    size::Int
end
struct Icon <: Item
    size::Int
    scale::Int
end
struct Row
    item::Item
end
function width(item::Label)
    return item.size * 8
end
function width(item::Icon)
    return item.size * item.scale
end
function is_wide(item::Item)
    return 100 < width(item)
end
function describe(item::Label)
    return item.size
end
function describe(item::Icon)
    return true
end
""" * many(i -> """
function add_width$i(item::Item)
    return width(item) + $i
end
function test_add_width$i()
    return add_width$i(Label(2)) == $(16 + i)
end
function get_label_width$i()
    return width(Label($i)) + 1
end
function test_label_width$i()
    return get_label_width$i() == $(8i + 1)
end
function ask_is_wide$i(item::Item)
    return is_wide(item)
end
function test_is_wide$i()
    return ask_is_wide$i(Label($i)) == $(8i > 100)
end
function get_row_width$i(row::Row)
    return width(row.item) + $i
end
function test_row_width$i()
    return get_row_width$i(Row(Label(2))) == $(16 + i)
end
function has_description$i(item::Item)
    return describe(item) == $i
end
function test_description$i()
    return has_description$i(Label($i))
end
""")
const IMAGE = "struct Image <: Item\n    size::Int\nend\n"
const TEST_IMAGE = "function test_image()\n    return add_width1(Image(5)) == 6\nend\n"
println("$CALLERS callers of each kind. Each cell: functions that the compiler looks at again / that LLVM compiles / tests that run\n")
println("| edit | wide | exact | declared | tests that fail |\n|---|---|---|---|---|")
change(text, pairs...) = (new = replace(text, pairs...); new == text && error("the edit changes nothing"); new)
count_edit("a method gets a new body", ITEMS, change(ITEMS, "item.size * 8" => "item.size * 9"))
count_edit("a new type with its method and a test", ITEMS, ITEMS * IMAGE * "function width(item::Image)\n    return item.size\nend\n" * TEST_IMAGE)
count_edit("a new type that goes through 100 functions", ITEMS, ITEMS * IMAGE * "function width(item::Image)\n    return item.size\nend\n" * many(i -> "function test_image$i()\n    return add_width$i(Image(5)) == $(5 + i)\nend\n"))
count_edit("a new type without a method", ITEMS, ITEMS * IMAGE)
count_edit("a second method for a function that had one", ITEMS, ITEMS * "function is_wide(item::Icon)\n    return true\nend\n")
count_edit("a method for a type that a general method served", ITEMS, ITEMS * "function is_wide(item::Label)\n    return false\nend\n")
count_edit("a new method gives another type than the others", ITEMS, ITEMS * IMAGE * "function width(item::Image)\n    return nothing\nend\n")
count_edit("the same, and `width` promises `Int`", ITEMS, ITEMS * IMAGE * "function width(item::Image)\n    return nothing\nend\n"; promises = Dict{String,Any}("width" => INT))
count_edit("a new method, and the methods already differ in their type", ITEMS, ITEMS * IMAGE * "function describe(item::Image)\n    return nothing\nend\n")

const BOXES = "struct Box{T}\n    value::T\nend\nfunction get_value(box::Box{T}) where {T}\n    return box.value\nend\nfunction get_inner(box::Box{T}) where {T}\n    return get_value(box)\nend\n" *
    many(i -> "struct Size$i\n    size::Int\nend\nfunction test_box$i()\n    return get_inner(Box{Size$i}(Size$i($i))).size == $i\nend\n")
count_edit("a generic function with 100 types gets a new body", BOXES, change(BOXES, "    return box.value" => "    value = box.value\n    return value"))
count_edit("the same, for a generic function that calls another one", BOXES, change(BOXES, "    return get_value(box)" => "    value = get_value(box)\n    return value"))
count_edit("a generic function gets a new type", BOXES, BOXES * "struct Size0\n    size::Int\nend\nfunction test_box0()\n    return get_inner(Box{Size0}(Size0(7))).size == 7\nend\n")

const CLOSURES = "function apply(f::F, x::Int) where {F}\n    return f(x)\nend\n" *
    many(i -> "function add_margin$i(x::Int)\n    margin = $i\n    return apply(y -> y + margin, x) + apply(y -> y * 2, x)\nend\nfunction test_margin$i()\n    return add_margin$i(1) == $(3 + i)\nend\n")
count_edit("a closure gets a new body", CLOSURES, change(CLOSURES, "margin = 7\n    return apply(y -> y + margin, x)" => "margin = 7\n    return apply(y -> margin + y, x)"))
count_edit("a new closure before two others", CLOSURES, change(CLOSURES, "margin = 7\n    return " => "margin = 7\n    return apply(y -> y * 0, x) + "))
count_edit("the function that takes 200 closures gets a new body", CLOSURES, change(CLOSURES, "    return f(x)\n" => "    result = f(x)\n    return result\n"))

const COUNTERS = "mutable struct Counter\n    count::Int\n    limit::Int\nend\nstruct Style\n    size::Int\n    weight::Int\n    color::Int\nend\nfunction make_counter()\n    return Counter(1, 9)\nend\nfunction make_style()\n    return Style(1, 2, 3)\nend\n" *
    many(i -> "function pass_counter$i(counter::Counter)\n    return add_count$i(counter)\nend\nfunction add_count$i(counter::Counter)\n    counter.limit = counter.limit + $i\n    return counter.limit\nend\nfunction test_count$i()\n    return pass_counter$i(make_counter()) == $(9 + i)\nend\nfunction get_weight$i(style::Style)\n    return style.weight + $i\nend\nfunction test_weight$i()\n    return get_weight$i(make_style()) == $(2 + i)\nend\n")
count_edit("data that can change gets a new field at the end", COUNTERS, change(COUNTERS, "    limit::Int\n" => "    limit::Int\n    step::Int\n", "Counter(1, 9)" => "Counter(1, 9, 1)"))
count_edit("the same field at the start", COUNTERS, change(COUNTERS, "    count::Int\n" => "    step::Int\n    count::Int\n", "Counter(1, 9)" => "Counter(1, 1, 9)"))
count_edit("a struct of three words gets a new field at the end", COUNTERS, change(COUNTERS, "    color::Int\n" => "    color::Int\n    slant::Int\n", "Style(1, 2, 3)" => "Style(1, 2, 3, 4)"))
