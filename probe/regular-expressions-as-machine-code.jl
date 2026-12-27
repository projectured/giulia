# The search of a pattern as functions, which the compiler of Julia compiles to machine code, against PCRE2 and against the steps of
# regular-expression-in-own-code.jl. It is a probe for part 4.5 of plan/pending/the-language-gets-the-values-of-julia.md.
#
#   julia --project probe/regular-expressions-as-machine-code.jl <list>
#
# `count-regular-expressions.jl` writes the list. The answer has the other results against Julia, the times, and the bytes of the machine code.
include(joinpath(@__DIR__, "regular-expression-in-own-code.jl"))
const Own = OwnRegularExpression
import .Own: has_character, list_cases, read_text, CHARACTER, SET, SEQUENCE, CHOICE, GROUP, REPEAT, LOOK, ATOMIC, BACKWARD, PLACE, LINE_END, GREEDY, LAZY, POSSESSIVE, Node, CharacterSet

const STEP_LIMIT = 1_000_000
const DEPTH_LIMIT = 5_000
struct Next; name::Symbol; bytes::Vector{UInt64}; is_any::Bool; end      # `bytes`: what can come first in the text at this step
mutable struct Maker; sets::Vector{CharacterSet}; definitions::Vector{Any}; count::Int; group_count::Int; prefix::String; loops::Int; end
new_name(m) = (m.count += 1; Symbol(m.prefix, m.count))
function define!(m, body, bytes, is_any; name = new_name(m), inline = false)
    # A step that is a call counts itself. At the limit it gives -1, and the interpreter repeats the search.
    steps = 3 * m.group_count + 3
    inline || (body = quote; slots[$steps] += 1; slots[$steps] > STEP_LIMIT && return -1; $body; end)
    push!(m.definitions, inline ? :(@inline function $name(text::String, place::Int, slots::Vector{Int})::Int; $body; end) : :(function $name(text::String, place::Int, slots::Vector{Int})::Int; $body; end))
    Next(name, bytes, is_any)
end
call(n::Next, place) = :($(n.name)(text, $place, slots))
zero_bytes() = UInt64[0, 0, 0, 0]
join_bytes(a, b) = a .| b
function item_bytes(m, node); b = zero_bytes(); Own.add_first_bytes!(b, m.sets, node); b; end
is_wide(set) = set.is_negated || !isempty(set.ranges) || set.classes != 0
# A test of one character: (test of the byte below 128, or nothing for "never"; what a wide character needs)
function byte_test(m, node, byte)
    node.kind == CHARACTER && return node.number < 128 ? :($byte == $(UInt8(node.number))) : false
    set = m.sets[node.number]
    low, high = set.low, set.high
    # one range or few characters: compare; else the bits
    :( $byte < 0x80 && (($byte < 0x40 ? $low : $high) >> ($byte & 0x3f)) & 1 == 1 )
end
has_wide(m, node) = node.kind == CHARACTER ? node.number >= 128 : is_wide(m.sets[node.number])
wide_test(m, node, c) = node.kind == CHARACTER ? :($c == $(node.number)) : :($c != -1 && Own.has_wide_character($(m.sets[node.number]), $c))
# Reads one character of the node at `p`; sets `q` to the place after it, or to 0
function read_one(m, node)
    ascii = byte_test(m, node, :byte)
    wide = has_wide(m, node) ? :(if byte >= 0x80; c, after = Own.read_wide(text, p, Int(byte)); $(wide_test(m, node, :c)) ? after : 0; else 0 end) : 0
    :(p > ncodeunits(text) ? 0 : (byte = codeunit(text, p); $ascii ? p + 1 : $wide))
end
make(m, node, next) = make(m, node, next, Val(node.kind))
function make(m, node, next, ::Union{Val{CHARACTER},Val{SET}})
    define!(m, :(p = place; q = $(read_one(m, node)); q == 0 && return 0; return $(call(next, :q))), item_bytes(m, node), false; inline = true)
end
make(m, node, next, ::Val{SEQUENCE}) = foldr((part, n) -> make(m, part, n), node.parts; init = next)
function make(m, node, next, ::Val{CHOICE})
    ways = [make(m, part, next) for part in node.parts]
    body = Expr(:block)
    for w in ways
        # leave a way out when the next byte can not start it
        guarded = w.is_any ? :(r = $(call(w, :place))) : :(r = place > ncodeunits(text) || $(bytes_test(w.bytes)) ? $(call(w, :place)) : 0)
        push!(body.args, guarded, :(r != 0 && return r))
    end
    push!(body.args, :(return 0))
    define!(m, body, reduce(join_bytes, [w.bytes for w in ways]), any(w -> w.is_any, ways))
end
function bytes_test(b)
    wide = b[3] != 0 || b[4] != 0
    :(begin byte = codeunit(text, place); byte < 0x80 ? ((byte < 0x40 ? $(b[1]) : $(b[2])) >> (byte & 0x3f)) & 1 == 1 : $wide end)
end
function make(m, node, next, ::Val{GROUP})
    n = node.number; waiting = 2 * m.group_count + 2 + n; first, last = 2n + 1, 2n + 2
    finish = define!(m, quote
        a, b = slots[$first], slots[$last]
        slots[$first] = slots[$waiting]; slots[$last] = place
        r = $(call(next, :place)); r != 0 && return r
        slots[$first] = a; slots[$last] = b; return 0
    end, next.bytes, next.is_any; inline = true)
    inner = make(m, node.parts[1], finish)
    define!(m, :(w = slots[$waiting]; slots[$waiting] = place; r = $(call(inner, :place)); r != 0 && return r; slots[$waiting] = w; return 0), inner.bytes, inner.is_any; inline = true)
end
function make(m, node, next, ::Val{REPEAT})
    item, least, most, mode = node.parts[1], node.least, node.most, node.mode
    if item.kind == CHARACTER || item.kind == SET
        bytes = item_bytes(m, item)
        is_apart = !next.is_any && all(iszero, bytes .& next.bytes)          # nothing that the repeat gives back can start the next step
        all_bytes, is_any = least == 0 ? (join_bytes(bytes, next.bytes), next.is_any) : (bytes, false)
        limit = most == -1 ? true : :(count < $most)
        if mode != LAZY
            back = has_wide(m, item) ? :(p -= 1; while codeunit(text, p) & 0xc0 == 0x80; p -= 1; end) : :(p -= 1)
            test = next.is_any ? true : :(p <= ncodeunits(text) && $(replace_place(bytes_test(next.bytes))))
            tail = is_apart || mode == POSSESSIVE ? :(return $(call(next, :p))) :
                :(while true; slots[$(3 * m.group_count + 3)] += 1; if $test || p > ncodeunits(text); r = $(call(next, :p)); r != 0 && return r; end; p <= least_place && return 0; $back; end)
            return define!(m, quote
                p = place; count = 0; least_place = place
                while $limit
                    q = $(read_one(m, item)); q == 0 && break
                    p = q; count += 1
                    count == $least && (least_place = p)
                end
                count < $least && return 0
                $tail
            end, all_bytes, is_any)
        end
        return define!(m, quote
            p = place; count = 0
            while count < $least
                q = $(read_one(m, item)); q == 0 && return 0
                p = q; count += 1
            end
            while true
                r = $(call(next, :p)); r != 0 && return r
                $(most == -1 ? nothing : :(count >= $most && return 0))
                q = $(read_one(m, item)); q == 0 && return 0
                p = q; count += 1
            end
        end, all_bytes, is_any)
    end
    mode == POSSESSIVE && return make(m, Node(ATOMIC, 0, Node[Node(REPEAT, 0, least, most, GREEDY, node.parts)]), next)
    if most == -1
        name = new_name(m); m.loops += 1; slot = 3 * m.group_count + 5 + m.loops; depth = 3 * m.group_count + 4
        bytes0 = join_bytes(next.bytes, (x = zero_bytes(); Own.add_first_bytes!(x, m.sets, item); x))
        again = Next(new_name(m), bytes0, true)
        inner = make(m, item, again)
        # after a pass that read nothing, the loop ends
        push!(m.definitions, :(function $(again.name)(text::String, place::Int, slots::Vector{Int})::Int; slots[$slot] == place ? $(call(next, :place)) : $name(text, place, slots); end))
        pass = :(old = slots[$slot]; slots[$slot] = place; slots[$depth] += 1; slots[$depth] > DEPTH_LIMIT && return -1; r = $(call(inner, :place)); r != 0 && return r; slots[$depth] -= 1; slots[$slot] = old)
        loop = define!(m, mode == GREEDY ? :($pass; return $(call(next, :place))) : :(r = $(call(next, :place)); r != 0 && return r; $pass; return 0), bytes0, next.is_any; name)
        return foldr((_, n) -> make(m, item, n), 1:least; init = loop)
    end
    result = next
    for _ in 1:(most - least)
        inner = make(m, item, result)
        body = mode == GREEDY ? :(r = $(call(inner, :place)); r != 0 && return r; return $(call(next, :place))) : :(r = $(call(next, :place)); r != 0 && return r; return $(call(inner, :place)))
        result = define!(m, body, join_bytes(inner.bytes, next.bytes), inner.is_any || next.is_any)
    end
    foldr((_, n) -> make(m, item, n), 1:least; init = result)
end
replace_place(e) = e isa Expr ? Expr(e.head, map(replace_place, e.args)...) : e === :place ? :p : e
function make(m, node, next, ::Val{PLACE})
    w = node.number
    bytes = w == Own.TEXT_END || w == Own.LINE_STOP ? (b = zero_bytes(); Own.add_first_byte!(b, 10); b) : next.bytes
    is_any = w == Own.TEXT_END || w == Own.LINE_STOP ? false : true
    test = w == Own.TEXT_START ? :(place == 1) : w == Own.TEXT_END ? :(place > ncodeunits(text) || place == ncodeunits(text) && codeunit(text, place) == 0x0a) : :(Own.is_at_place(text, place, $w))
    define!(m, :($test ? $(call(next, :place)) : 0), bytes, is_any; inline = true)
end
const DONE = Next(:done, zero_bytes(), true)
done(text::String, place::Int, slots::Vector{Int}) = place
function make(m, node, next, ::Val{LOOK})
    choices = node.number >= 3 && node.parts[1].kind == CHOICE ? node.parts[1].parts : node.parts
    width = node.number >= 3 ? something(Own.compute_width(choices[1])) : 0
    inner = make(m, node.parts[1], DONE)
    wanted = node.number in (1, 3)
    define!(m, quote
        p = place; for _ in 1:$width; p = Own.find_before(text, p); p == 0 && break; end
        r = p == 0 ? 0 : $(call(inner, :p)); r == -1 && return -1
        found = r != 0
        found == $wanted ? $(call(next, :place)) : 0
    end, next.bytes, true)
end
make(m, node, next, ::Val{ATOMIC}) = (inner = make(m, node.parts[1], DONE); define!(m, :(p = $(call(inner, :place)); p <= 0 ? p : $(call(next, :p))), next.bytes, true))
make(m, node, next, ::Val{LINE_END}) = (b = zero_bytes(); Own.add_first_bytes!(b, m.sets, node); define!(m, quote
    c, q = Own.read_text(text, place)
    10 <= c <= 13 || c == 0x85 || c == 0x2028 || c == 0x2029 || return 0
    c == 13 && q <= ncodeunits(text) && codeunit(text, q) == 0x0a && (q += 1)
    $(call(next, :q)) end, b, false))

# The fixed text that each match starts with, and the longest fixed text that each match has
function list_fixed(node, caseless = false)
    out = String[]; run = IOBuffer(); starts = true; prefix = ""
    flush!() = (s = String(take!(run)); push!(out, s); s)
    function go(n)
        if n.kind == CHARACTER; print(run, Char(n.number))
        elseif n.kind == SEQUENCE || n.kind == GROUP; foreach(go, n.parts)
        else push!(out, String(take!(run))); push!(out, ""); end
    end
    go(node); push!(out, String(take!(run)))
    first(out), argmax(ncodeunits, out)
end
struct Native{F}; pattern::Own.Pattern; start::F; prefix::String; needed::String; slots::Int; count::Int; names::Vector{Symbol}; end
const SERIAL = Ref(0)
const GIVEN_UP = Ref(0)
function make_native(text, flags = "")
    pattern = Own.read_pattern(text, flags); SERIAL[] += 1
    m = Maker(pattern.sets, Any[], 0, pattern.group_count, "step$(SERIAL[])_", 0)
    finish = define!(m, :(place == slots[$(3 * pattern.group_count + 5)] ? 0 : place), zero_bytes(), true; inline = true)
    start = make(m, pattern.tree, finish)
    foreach(d -> Core.eval(@__MODULE__, d), m.definitions)
    prefix, needed = list_fixed(pattern.tree)
    Native(pattern, Core.eval(@__MODULE__, start.name), prefix, needed, 3 * pattern.group_count + 5 + m.loops, m.count, Symbol[d.args[1].args[1].args[1] for d in m.definitions if d.head == :function])
end
function find_text(text, place, part)
    n = ncodeunits(text) - place + 1
    n < ncodeunits(part) && return 0
    a = pointer(text)
    f = GC.@preserve text part ccall(:memmem, Ptr{UInt8}, (Ptr{UInt8}, Csize_t, Ptr{UInt8}, Csize_t), a + place - 1, n, part, ncodeunits(part))
    f == C_NULL ? 0 : Int(f - a) + 1
end
# `run` finds the match at one place: machine code or the steps
function search(run::R, slots, pattern, prefix, needed, text, start, is_anchored, not_empty) where {R}
    size = ncodeunits(text); place = start; first = pattern.first
    ncodeunits(needed) > 1 && size > 200 && find_text(text, start, needed) == 0 && return 0
    while place <= size + 1
        if ncodeunits(prefix) > 1 && !is_anchored
            place = find_text(text, place, prefix); place == 0 && return 0
        elseif pattern.has_first
            pattern.only_first >= 0 && (place = Own.find_byte(text, place, pattern.only_first))
            while place <= size
                byte = Int(codeunit(text, place))
                (first[byte >> 6 + 1] >> (byte & 63)) & 1 == 1 && break
                place = byte < 128 ? place + 1 : Own.read_wide(text, place, byte)[2]
            end
            place > size && return 0
            is_anchored && place != start && return 0
        end
        after = run(text, place, slots)
        after == -1 && return -1
        if after != 0 && !(not_empty && after == start)
            slots[1] = place; slots[2] = after; return 1
        end
        (is_anchored || pattern.is_anchored) && return 0
        place = place > size ? place + 1 : Own.read_text(text, place)[2]
    end
    0
end
function find_native(n::Native, text, start = 1, is_anchored = false, not_empty = false)
    slots = zeros(Int, n.slots)
    not_empty && (slots[3 * n.pattern.group_count + 5] = start)
    found = search(n.start, slots, n.pattern, n.prefix, n.needed, text, start, is_anchored, not_empty)
    found == -1 && (GIVEN_UP[] += 1; return find_native(Steps(n.pattern, n.prefix, n.needed), text, start, is_anchored, not_empty))
    found == 1 ? slots : nothing
end
# The steps of the probe, with the better search for the start
struct Steps; pattern::Own.Pattern; prefix::String; needed::String; end
make_steps(text, flags = "") = (p = Own.read_pattern(text, flags); Steps(p, list_fixed(p.tree)...))
function find_native(n::Steps, text, start = 1, is_anchored = false, not_empty = false)
    p = n.pattern
    s = Own.Search(text, zeros(Int, p.slot_count + p.group_count), Vector{Int}(undef, 48), 0, 0)
    run = (text, place, slots) -> (s.count = 0; Own.run_steps!(s, p.steps, p.sets, 1, place))
    search(run, s.slots, p, n.prefix, n.needed, text, start, is_anchored, not_empty) == 1 ? s.slots : nothing
end
function match_native(n, text, start = 1, is_anchored = false, not_empty = false)
    slots = find_native(n, text, start, is_anchored, not_empty)
    slots === nothing && return nothing
    captures = Union{Nothing,SubString{String}}[]; offsets = Int[]
    for g in 1:n.pattern.group_count
        a, b = slots[2g + 1], slots[2g + 2]
        push!(captures, b == 0 ? nothing : SubString(text, a, prevind(text, b))); push!(offsets, b == 0 ? 0 : a)
    end
    Own.Match(SubString(text, slots[1], prevind(text, slots[2])), captures, slots[1], offsets, n.pattern)
end

# ---- The comparison and the times ----

using Random
const C = Base.PCRE
source = read(joinpath(@__DIR__, "regular-expressions-against-julia.jl"), String)
# The comparison of the other probe has the makers of the texts and the cases of the times. It runs when a file includes it, so its text is cut here.
part(a, b) = source[first(findfirst(a, source)):prevind(source, first(findfirst(b, source)))]
include_string(Main, replace(part("function read_editor_patterns", "function compare("), "attempt(f)" => "attempt(f)"))
include_string(Main, part("const POOL", "function write_sample!"))
patterns = read_editor_patterns(ARGS[1])
rng = Xoshiro(5); differ = 0; texts = 0
natives = [(t, f, make_native(t, f)) for (t, f) in patterns]
function check(natives)
    for (t, f, n) in natives
        r = Regex(t, f); alphabet = vcat(POOL, collect(t))
        for _ in 1:600
            s = make_text(rng, n.pattern, alphabet)
            a = describe(match(r, s)); b = Base.invokelatest(m -> describe(match_native(m, s)), n)
            global texts += 1
            isequal(a, b) || (global differ += 1; differ <= 6 && println("differs ", repr(t), " ", repr(s), "\n   ", a, "\n   ", b))
        end
    end
end
check(natives); println(length(natives), " patterns, ", texts, " texts, ", differ, " other results, ", GIVEN_UP[], " given up")
function list_matches(p, text)
    place = 1; was_empty = false; out = Tuple{Int,String}[]
    while true
        m = match_native(p, text, place, was_empty, was_empty)
        if m === nothing
            was_empty && place <= ncodeunits(text) || break
            place = nextind(text, place); was_empty = false; continue
        end
        push!(out, (m.offset, String(m.match))); place = m.offset + ncodeunits(m.match); was_empty = isempty(m.match)
    end
    out
end
function check_each(natives)
    total = 0; other = [0, 0]; shown = 0
    for (t, f, n) in natives
        r = Regex(t, f); alphabet = vcat(POOL, collect(t)); q = make_steps(t, f)
        for _ in 1:200
            s = make_text(rng, n.pattern, alphabet); isvalid(s) || continue
            total += 1
            a = [(m.offset, String(m.match)) for m in eachmatch(r, s)]
            for (i, p) in enumerate((q, n))
                b = Base.invokelatest(list_matches, p, s)
                a == b || (other[i] += 1; (shown += 1) <= 6 && println("eachmatch differs ", ("steps ", "machine code ")[i], repr(t), " ", repr(s), "\n   ", a, "\n   ", b))
            end
        end
    end
    println("eachmatch: ", total, " texts, other results: steps ", other[1], ", machine code ", other[2])
end
check_each(natives)
check_each([(t, "", make_native(t)) for t in ("a*?", "a??b?", "|a", "(|ab)+", "x*|b", "\\b|\\w", "(?=a)|a.")])
include_string(Main, part("code_line =", "println(\"| Case"))
best(f, n) = (f(); t = Inf; stop = time_ns() + 300_000_000; while time_ns() < stop; a = time_ns(); for _ in 1:n; f(); end; t = min(t, (time_ns() - a) / n); end; t)
sink = Ref{Any}(nothing)
function each(p, text)
    place = 1; was_empty = false; count = 0
    while true
        m = match_native(p, text, place, was_empty, was_empty)
        if m === nothing
            was_empty && place <= ncodeunits(text) || break
            place = nextind(text, place); was_empty = false; continue
        end
        count += 1; place = m.offset + ncodeunits(m.match); was_empty = isempty(m.match)
    end
    count
end
each_julia(r, text) = (n = 0; for m in eachmatch(r, text); n += 1; end; n)
println("| Case | PCRE2 | steps, better search | machine code | steps/PCRE2 | machine/PCRE2 | equal | functions")
function row(name, r, text, kind)
    fl = r.compile_options & C.CASELESS != 0 ? "i" : r.compile_options & C.DOTALL != 0 ? "s" : ""
    n = make_native(r.pattern, fl); q = make_steps(r.pattern, fl); c = ncodeunits(text) > 1000 ? 1 : 2000
    Base.invokelatest() do
        fs = kind == :has ? (() -> occursin(r, text), () -> find_native(q, text) !== nothing, () -> find_native(n, text) !== nothing) :
             kind == :one ? (() -> (sink[] = match(r, text)), () -> (sink[] = match_native(q, text)), () -> (sink[] = match_native(n, text))) :
             (() -> each_julia(r, text), () -> each(q, text), () -> each(n, text))
        v = map(f -> f(), fs); same = kind == :one ? v[1].match == v[2].match == v[3].match : v[1] == v[2] == v[3]
        a, b, d = map(f -> best(f, c), fs)
        println("| ", join((name, map(x -> round(x; sigdigits = 3), (a, b, d))..., round(b / a; sigdigits = 2), round(d / a; sigdigits = 2), same, n.count), " | "))
    end
end
foreach(c -> row(c...), cases)

println("long texts, against Julia")
for (t, s) in ((raw"(a|b)+c", "ab"^200_000 * "c"), (raw"(a|b)+?c", "ab"^200_000 * "c"), (raw"(a+)+b", "a"^26), (raw"(?:ab)*$", "ab"^300_000))
    g = GIVEN_UP[]; n = make_native(t)
    b = try m = Base.invokelatest(match_native, n, s); m === nothing ? "nothing" : string(length(m.match)) catch e; first(sprint(showerror, e), 80) end
    a = try m = match(Regex(t), s); m === nothing ? "nothing" : string(length(m.match)) catch e; first(sprint(showerror, e), 80) end
    println("  ", t, "  Julia: ", a, "  machine code: ", b, "  given up: ", GIVEN_UP[] - g)
end
using InteractiveUtils
function count_bytes(n)
    total = 0
    for name in n.names
        text = sprint(io -> code_native(io, getglobal(Main, name), (String, Int, Vector{Int}); dump_module = false, binary = true, debuginfo = :none))
        for line in eachline(IOBuffer(text)); x = match(r"code size: (\d+)", line); x === nothing || (total += parse(Int, x[1])); end
    end
    total
end
sizes = sort([(Base.invokelatest(count_bytes, n), t, n.count) for (t, f, n) in natives])
println("machine code of ", length(sizes), " patterns: ", sum(first, sizes), " bytes, middle ", sizes[end ÷ 2][1], ", largest ", sizes[end])
