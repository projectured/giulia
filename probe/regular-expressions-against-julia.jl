# Does the engine of regular-expression-in-own-code.jl give the results of Julia, and how fast is it? The first part gives each pattern of the editor
# random texts: some are random characters, some come from the pattern itself, and some of these have a wrong byte. The second part does the same
# with random patterns, of which some are wrong. The third part measures the times.
#
# Run: julia --startup-file=no probe/regular-expressions-against-julia.jl <list of count-regular-expressions.jl> [<texts for each pattern, 1000>]
#      [<random patterns, 20000>] [<seed, 1>] [no-auto-possess]
# It writes each difference into differences-editor.txt and differences-random.txt in the folder of the list.
include(joinpath(@__DIR__, "regular-expression-in-own-code.jl"))
using .OwnRegularExpression: CHARACTER, SET, CHOICE, REPEAT, LOOK, LINE_END, read_pattern, match_text, has_character, PatternError, TooManySteps
const Own = OwnRegularExpression
using Random

function read_editor_patterns(path)
    patterns = Tuple{String,String}[]
    for line in eachline(path)
        fields = split(line, '\t')
        fields[1] == "r" || continue
        call = Meta.parse(fields[5])
        push!(patterns, (call.args[3], length(call.args) > 3 ? call.args[4] : ""))
    end
    return unique(patterns)
end

# With `NO_AUTO_POSSESS`, PCRE2 does not make a repeat possessive by itself.
const OPTIONS = length(ARGS) > 4 ? Base.PCRE.NO_AUTO_POSSESS : UInt32(0)

const POOL = ['a', 'b', 'k', 'A', 'Z', 'K', '0', '9', ' ', '\t', '\n', '\r', '_', '-', '.', ':', '"', '\\', '(', ')', '[', ']', '#', '*', '`', 'é', 'ß', '÷', '·', '✓', '日', '٣', '\u2028', '\u212a', '𝔸']

function write_sample!(io, rng, sets, node, alphabet)
    k = node.kind
    if k == CHARACTER
        print(io, Char(node.number))
    elseif k == SET
        for _ in 1:40
            c = rand(rng, Bool) ? rand(rng, alphabet) : Char(rand(rng, 32:126))
            has_character(sets[node.number], Int(c)) && (print(io, c); break)
        end
    elseif k == CHOICE
        write_sample!(io, rng, sets, rand(rng, node.parts), alphabet)
    elseif k == REPEAT
        most = node.most == -1 ? node.least + 4 : min(node.most, node.least + 4)
        for _ in 1:rand(rng, node.least:most); write_sample!(io, rng, sets, node.parts[1], alphabet); end
    elseif k == LINE_END
        print(io, rand(rng, ("\n", "\r\n", "\r", "\u2028")))
    elseif k == LOOK
        rand(rng, Bool) && write_sample!(io, rng, sets, node.parts[1], alphabet)
    else
        foreach(p -> write_sample!(io, rng, sets, p, alphabet), node.parts)
    end
end

function make_text(rng, pattern, alphabet)
    io = IOBuffer()
    kind = rand(rng, 1:4)
    if kind == 1
        foreach(_ -> print(io, rand(rng, alphabet)), 1:rand(rng, 0:20))
    else
        for _ in 1:rand(rng, 1:3)
            kind >= 3 && foreach(_ -> print(io, rand(rng, alphabet)), 1:rand(rng, 0:4))
            write_sample!(io, rng, pattern.sets, pattern.tree, alphabet)
        end
    end
    bytes = take!(io)
    if kind == 4 && !isempty(bytes)
        for _ in 1:rand(rng, 1:2)
            place = rand(rng, 1:length(bytes))
            what = rand(rng, 1:3)
            what == 1 ? deleteat!(bytes, place) : what == 2 ? (bytes[place] = rand(rng, UInt8)) : insert!(bytes, place, UInt8(rand(rng, 32:126)))
            isempty(bytes) && break
        end
    end
    String(bytes)
end

describe(m) = m === nothing ? nothing : (m.offset, String(m.match), [c === nothing ? nothing : String(c) for c in m.captures], m.offsets)
attempt(f) = try f() catch e; e isa InterruptException && rethrow(); e isa TooManySteps ? "limit" : e isa PatternError ? sprint(showerror, e) : e isa ErrorException ? e.msg : "FAULT " * first(sprint(showerror, e), 200) end

function compare(io, rng, text, flags, count, totals)
    regex = attempt(() -> Regex(text, flags))
    OPTIONS != 0 && regex isa Regex && (regex = Regex(text, regex.compile_options | OPTIONS, regex.match_options))
    own = attempt(() -> read_pattern(String(text), String(flags)))
    if regex isa String || own isa String
        key = regex isa String && own isa String ? (regex == own ? "wrong pattern, equal text" : "wrong pattern, other text") : regex isa String ? "only Julia refuses" : "only the own engine refuses"
        totals[key] = get(totals, key, 0) + 1
        key == "wrong pattern, equal text" || println(io, key, "\t", repr(text), "\t", flags, "\t", regex isa String ? regex : "-", "\t", own isa String ? own : "-")
        return
    end
    alphabet = vcat(POOL, collect(filter(c -> true, text)))
    totals["patterns"] = get(totals, "patterns", 0) + 1
    for _ in 1:count
        subject = make_text(rng, own, alphabet)
        a = attempt(() -> describe(match(regex, subject)))
        b = attempt(() -> describe(match_text(own, subject)))
        totals["texts"] = get(totals, "texts", 0) + 1
        a === nothing || (totals["with a match"] = get(totals, "with a match", 0) + 1)
        if !isequal(a, b)
            totals["OTHER RESULT"] = get(totals, "OTHER RESULT", 0) + 1
            isvalid(subject) || (totals["of these, with bytes that are no character"] = get(totals, "of these, with bytes that are no character", 0) + 1)
            println(io, "other result\t", repr(text), "\t", flags, "\t", repr(subject), "\tJulia ", a, "\town ", b)
        end
    end
end

# A random pattern, as a text. Some are wrong.
function random_pattern(rng, depth)
    r = rand(rng, 1:100)
    atom() = rand(rng, ("a", "b", "ab", "k", "K", ".", "\\w", "\\d", "\\s", "\\W", "\\S", "[ab]", "[^a]", "[a-k]", "[^\\s:]", "[\\w-]", "é", "[é-ü]", "\\n", "\\.", "0", "[0-9]+", "\\R", " ", "-", "[[:alpha:]]"))
    quantifier() = rand(rng, ("*", "+", "?", "{2}", "{1,3}", "{0,2}", "{2,}", "*?", "+?", "??", "{1,2}?", "*+", "++"))
    place() = rand(rng, ("^", "\$", "\\b", "\\B", "\\A", "\\z", "(?i)", "(?m)", "(?<=a)", "(?<!a)", "(?=b)", "(?!b)", "(?<=\\s)", "(?<![\\w!])", "(?s)"))
    depth == 0 && return atom()
    r <= 25 && return atom()
    r <= 45 && return atom() * quantifier()
    r <= 70 && return random_pattern(rng, depth - 1) * random_pattern(rng, depth - 1)
    r <= 78 && return "(" * random_pattern(rng, depth - 1) * ")" * rand(rng, ("", quantifier()))
    r <= 83 && return "(?:" * random_pattern(rng, depth - 1) * ")" * rand(rng, ("", quantifier()))
    r <= 90 && return "(" * random_pattern(rng, depth - 1) * "|" * random_pattern(rng, depth - 1) * ")" * rand(rng, ("", quantifier()))
    r <= 96 && return place() * random_pattern(rng, depth - 1)
    r <= 97 && return random_pattern(rng, depth - 1) * "|" * random_pattern(rng, depth - 1)
    r <= 98 && return "(?>" * random_pattern(rng, depth - 1) * ")"
    r <= 99 && return "(" * random_pattern(rng, depth - 1) * ")\\1"
    random_pattern(rng, depth - 1) * rand(rng, ("(", ")", "[", "+", "**", "{3,1}", "\\", "(?", "[z-a]", "\\y"))
end

function main(path, texts, patterns, seed)
    rng = Xoshiro(seed)
    open(joinpath(dirname(path), "differences-editor.txt"), "w") do io
        totals = Dict{String,Int}()
        extra = [("^(?:.*/)?a/[^/]*\\.log\$", ""), ("(?<![\\w!@])f(?=[({\\s]|\$)", ""), ("\\Qa.b\\E", "i"), ("^(\\[\\*\\]|\\w+)\\s*-->\\s*(\\[\\*\\]|\\w+)(?:\\s*:\\s*(.*))?\$", "")]
        for (text, flags) in vcat(read_editor_patterns(path), extra); compare(io, rng, text, flags, texts, totals); end
        println("THE EDITOR"); foreach(p -> println("  ", p), sort(collect(totals)))
    end
    open(joinpath(dirname(path), "differences-random.txt"), "w") do io
        totals = Dict{String,Int}()
        for _ in 1:patterns; compare(io, rng, random_pattern(rng, 3), rand(rng, ("", "", "", "i", "m", "s")), 10, totals); end
        println("RANDOM PATTERNS"); foreach(p -> println("  ", p), sort(collect(totals)))
    end
end

const NUMBERS = [parse(Int, get(ARGS, index, default)) for (index, default) in ((2, "1000"), (3, "20000"), (4, "1"))]
main(ARGS[1], NUMBERS...)

# ---- The times ----

const C = Base.PCRE
best(f, n) = (f(); t = Inf; stop = time_ns() + 400_000_000; while time_ns() < stop; a = time_ns(); for _ in 1:n; f(); end; t = min(t, (time_ns() - a) / n); end; t)
sink = Ref{Any}(nothing)
function each_own(p, text, action)
    place = 1; was_empty = false; count = 0
    while true
        m = Own.match_text(p, text, place, was_empty, was_empty)
        if m === nothing
            was_empty && place <= ncodeunits(text) || break
            place = nextind(text, place); was_empty = false; continue
        end
        count += 1; action(m)
        place = m.offset + ncodeunits(m.match); was_empty = isempty(m.match)
    end
    count
end
each_julia(r, text) = (n = 0; for m in eachmatch(r, text); n += 1; end; n)
# PCRE2 without its machine code: the same loop as `eachmatch`, with a code that `jit_compile` did not see.
function plain(r)
    q = Regex(r.pattern, r.compile_options, r.match_options)
    q.regex = C.compile(r.pattern, r.compile_options); q
end
code_line = "    found = find_match(pattern, text, start + 10, \"a text\") # the first one\n"
token = r"(?<comment>#.*)|(?<string>\"(?:[^\"\\]|\\.)*\"?)|(?<char>'(?:[^'\\]|\\.)')|(?<operator>::|[&|<>=!+\-*/^%÷∈≤≥≠]+)|(?<symbol>:[A-Za-z_][A-Za-z0-9_!]*)|(?<number>\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|(?<word>[A-Za-z_][A-Za-z0-9_!]*)"
escape = r"\e\[[0-?]*[ -/]*[@-~]|\e\][^\a\e]*(?:\a|\e\\)|\e[()*+][0-9A-Za-z@]|\e[@-Z\\-_]"
prose = repeat("The quick brown fox jumps over the lazy dog, and the dog sleeps on.\n", 1500)      # 100 kB
colours = repeat("\e[32mok\e[0m test_json passed in 0.35 s\n", 2700)                                  # 100 kB
markdown = "## The values of the language   "
cases = [
  ("`occursin(r\"^[A-Za-z_][A-Za-z0-9_]*\$\", \"customer_name\")`", r"^[A-Za-z_][A-Za-z0-9_]*$", "customer_name", :has),
  ("`match` of a heading of Markdown", r"^(#{1,6})[ \t]+(.*?)[ \t]*#*[ \t]*$", markdown, :one),
  ("`match` of a date and a time with 8 groups", r"^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(\.\d+)?(Z|[+-]\d{2}:?\d{2})?$", "2026-12-27T09:28:51+01:00", :one),
  ("`match` of an address with 5 groups", r"^(?:([A-Za-z][A-Za-z0-9+.\-]*):)?(?://([^/?#]*))?([^?#]*)(?:\?([^#]*))?(?:#(.*))?$"s, "https://example.org/a/path?with=query#part", :one),
  ("the words of a line of Julia code, 74 bytes", token, code_line, :each),
  ("the escape sequences in 100 kB of a terminal, 5,400 matches", escape, colours, :each),
  ("`sleeps` in any case in 100 kB, 1,500 matches", r"sleeps"i, prose, :each),
  ("`\\s+` in 100 kB, 21,000 matches", r"\s+", prose, :each),
  ("a text that is not there, `zebra`, in 100 kB", r"zebra", prose, :has),
  ("a text that is not there, `the.*zebra`, in 100 kB", r"the.*zebra", prose, :has),
]
println("| Case | PCRE2 with machine code, ns | PCRE2 without, ns | own engine, ns | own / with | count equal |")
for (name, r, text, kind) in cases
    q = plain(r); p = Own.read_pattern(r.pattern, r.compile_options & C.CASELESS != 0 ? "i" : r.compile_options & C.DOTALL != 0 ? "s" : "")
    n = ncodeunits(text) > 1000 ? 1 : 2000
    fj, fq, fo = kind == :has ? (() -> occursin(r, text), () -> occursin(q, text), () -> Own.has_match(p, text)) :
                 kind == :one ? (() -> (sink[] = match(r, text)), () -> (sink[] = match(q, text)), () -> (sink[] = Own.match_text(p, text))) :
                 (() -> each_julia(r, text), () -> each_julia(q, text), () -> each_own(p, text, m -> nothing))
    same = kind == :one ? fj().match == fo().match : fj() == fo()
    a, b, c = best(fj, n), best(fq, n), best(fo, n)
    println("| ", name, " | ", join((round(x; sigdigits = 3) for x in (a, b, c)), " | "), " | ", round(c / a; sigdigits = 2), " | ", same, " |")
end
println("make a pattern: Julia with machine code, PCRE2 alone, own, in us")
for text in (r"^[A-Za-z_][A-Za-z0-9_]*$".pattern, r"\s+".pattern, token.pattern)
    f1 = () -> finalize(Regex(text)); o = r"a".compile_options; f2 = () -> C.free_re(C.compile(text, o)); f3 = () -> (sink[] = Own.read_pattern(text))
    println("  ", first(text, 30), "  ", [round(best(f, 20) / 1000; sigdigits = 3) for f in (f1, f2, f3)])
end
# The memory of one pattern in PCRE2: INFO_SIZE is 22, INFO_JITSIZE is 24.
for r in (r"\s+", token); Base.compile(r); println("  bytes: ", C.info(r.regex, C.INFO_SIZE, Csize_t), " and machine code ", C.info(r.regex, C.INFO_JITSIZE, Csize_t), ", own ", Base.summarysize(Own.read_pattern(r.pattern).steps)); end
# The tables: runs of equal category, and of the classes.
function count_runs(f) n = 0; last = nothing; for c in 128:0x10ffff; v = f(c); v != last && (n += 1); last = v; end; n end
println("borders of the tables: category ", count_runs(Own.find_category), ", word ", count_runs(Own.is_word_character), ", digit ", count_runs(c -> Own.is_in_class(Own.DIGIT, c)), ", space ", count_runs(c -> Own.is_in_class(Own.SPACE, c)))
