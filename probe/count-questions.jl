# Shows that no rule about dependencies is necessary. The compiler is a set of questions. A question
# gets each fact through `ask`, and `ask` writes down what the question read and the hash of each
# answer. A stored answer fits a program when each question in its record has the same answer there.
# The probe makes the table of the first plan again with no written key, and adds rows that the key
# did not cover. It makes no machine code: the text for LLVM stands for it.
# Run: julia --startup-file=no probe/count-questions.jl
const Question = Tuple{Symbol,String}
struct Record; reads::Vector{Pair{Question,UInt}}; answer::Any; end
const STORE = Dict{Question,Vector{Record}}()          # one store for all programs
mutable struct Program
    definitions::Dict{String,Any}                      # the inputs: the text of each definition ...
    compiler::Dict{String,Int}                         # ... and the version of each function of the compiler
    answers::Dict{Question,Any}
    stack::Vector{Vector{Pair{Question,UInt}}}         # the record of each question that is open
    asked::Vector{Question}                            # the questions that this program computed
end
function ask(p::Program, kind::Symbol, name::String)
    q = (kind, name)
    haskey(p.answers, q) || (p.answers[q] = find_answer(p, q))
    answer = p.answers[q]
    isempty(p.stack) || push!(p.stack[end], q => hash(answer))
    return answer
end
function find_answer(p, q)
    q[1] === :definition && return get(p.definitions, q[2], nothing)   # "there is none" is an answer too
    q[1] === :compiler && return p.compiler[q[2]]
    for r in get(STORE, q, Record[])
        push!(p.stack, []); fits = all(((read, h),) -> hash(ask(p, read...)) == h, r.reads); pop!(p.stack)
        fits && return r.answer
    end
    push!(p.stack, []); push!(p.asked, q)
    answer = compute(p, Val(q[1]), q[2])
    push!(get!(STORE, q, Record[]), Record(unique(pop!(p.stack)), answer))
    return answer
end
# The compiler. A type is its layout, so `State` is "State(position::Int,speed::Int)".
step!(p, part) = ask(p, :compiler, part)               # a function of the compiler marks itself
compute(p, ::Val{:layout}, name) = (step!(p, "layout"); d = ask(p, :definition, name);
    name * "(" * join([string(f.args[1], "::", type_of(p, string(f.args[2]))) for f in d.args[3].args], ",") * ")")
type_of(p, name) = name in ("Int", "Bool") ? name : ask(p, :layout, name)
compute(p, ::Val{:kind}, name) = (d = ask(p, :definition, name); d === nothing ? :missing : d.head)
compute(p, ::Val{:result}, name) = ask(p, :function, name)[1]
compute(p, ::Val{:code}, text) = length(text)          # LLVM: it reads nothing but the text
function compute(p, ::Val{:function}, name)            # the type of the result, and the text for LLVM
    step!(p, "function"); d = ask(p, :definition, name)
    d === nothing && return ("missing", "")
    types = Dict{Symbol,String}(); numbers = Dict{Symbol,Int}(); results = String[]
    declare(s, t) = (types[s] = t; get!(numbers, s, length(numbers) + 1))
    for a in d.args[1].args[2:end]; declare(a.args[1], type_of(p, string(a.args[2]))); end
    function walk(e)                                   # gives (type, text)
        e isa Bool && return ("Bool", string(e)); e isa Int && return ("Int", string(e))
        e isa Symbol && return (types[e], "%$(numbers[e])")
        e.head === :block && return ("", join([walk(x)[2] for x in e.args], ";"))
        if e.head === :return
            t, s = walk(e.args[1]); push!(results, t); return (t, "ret $t $s")
        elseif e.head === :(=)
            t, s = walk(e.args[2]); return (t, "%$(declare(e.args[1], t)) = $s")
        elseif e.head === :if
            step!(p, "if"); return ("", "br " * join([walk(x)[2] for x in e.args], " | "))
        elseif e.head === :.
            t, s = walk(e.args[1]); f = string(e.args[2].value); m = match(Regex("\\b$f::(\\w+)"), t)
            return (m[1], "$s.$(count(',', t[1:m.offset]))")
        end
        f = string(e.args[1]); a = [walk(x) for x in e.args[2:end]]; s = join(last.(a), ", ")
        f == "<" && return ("Bool", string(step!(p, "less") == 1 ? "icmp slt " : "icmp sgt swapped ", s))
        f == "==" && return ("Bool", "icmp eq $s"); f in ("+", "-", "*") && return ("Int", "$f $s")
        step!(p, "call")
        ask(p, :kind, f) === :struct && (t = type_of(p, f); return (t, "make $t $s"))
        t = ask(p, :result, f); return (t, "call $t @$f($s)")
    end
    text = walk(d.args[2])[2]
    return (first(results), "define $(first(results)) ($(join([types[a.args[1]] for a in d.args[1].args[2:end]], ", "))) $text")
end
machine(p, name) = (text = ask(p, :function, name)[2]; isempty(text) || ask(p, :code, text); text)
function compute(p, ::Val{:test}, name)                # it runs, and reads the code of each function that ran
    m = Module(); used = Set{String}(); Core.eval(m, :(const USED = $used))
    for d in values(p.definitions); d.head === :struct && Core.eval(m, d); end
    for (n, d) in p.definitions
        d.head === :function || continue
        c = copy(d); c.args[2] = Expr(:block, :(push!(USED, $n)), d.args[2].args...); Core.eval(m, c)
    end
    passed = try Base.invokelatest(Base.invokelatest(getfield, m, Symbol(name))) catch; false end
    for n in sort!(collect(used)); push!(p.stack[end], (:machine, n) => hash(machine_text(p, n))); end
    return passed
end
machine_text(p, n) = (push!(p.stack, []); t = machine(p, n); pop!(p.stack); t)
compute(p, ::Val{:machine}, n) = machine(p, n)

read_definitions(text) = Dict(string(e.head === :struct ? e.args[2] : e.args[1].args[1]) => strip_lines(e) for e in Meta.parseall(text).args if e isa Expr)
strip_lines(e) = e isa Expr ? Expr(e.head, Any[strip_lines(a) for a in e.args if !(a isa LineNumberNode)]...) : e
const COMPILER = Dict("layout" => 1, "function" => 1, "if" => 1, "less" => 1, "call" => 1)
function cycle(title, text; compiler = COMPILER)
    p = Program(read_definitions(text), compiler, Dict(), [], [])
    failed = [t for t in sort!([n for n in keys(p.definitions) if startswith(n, "test_")]) if !ask(p, :test, t)]
    of(k) = sort!([n for (kind, n) in p.asked if kind === k]); list(x) = isempty(x) ? "-" : join(x, ", ")
    texts = Dict(p.answers[(:function, n)][2] => n for (k, n) in keys(p.answers) if k === :function)
    println("| ", title, " | ", list(of(:function)), " | ", list(sort!([texts[t] for t in of(:code)])), " | ", list(of(:test)), " | ", list(failed), " |")
end
const BASE = match(r"const BASE = \"\"\"\n(.*?)\"\"\""s, read(joinpath(@__DIR__, "count-edits.jl"), String))[1]
A = replace(BASE, "< 100" => "< 50"); B = replace(BASE, "State(0, 2)" => "State(10, 2)")
println("| edit | analysed again | LLVM | tests that run | failed |\n|---|---|---|---|---|")
cycle("1 first time", BASE)
cycle("2 a comment", replace(BASE, "    if position" => "    # a comment\n\n    if position"))
cycle("3 agent A: wrap at 50", A)
cycle("4 agent B: start at 10", B)
cycle("5 merge of A and B", replace(A, "State(0, 2)" => "State(10, 2)"))
cycle("6 A undoes the edit", BASE)
cycle("7 fault: wrap at 5", replace(BASE, "< 100" => "< 5"))
cycle("8 new function, no caller", BASE * "function double(x::Int)\n    return x * 2\nend\n")
F = replace(BASE, "    speed::Int\n" => "    speed::Int\n    paused::Bool\n", "State(0, 2)" => "State(0, 2, false)", "), state.speed)" => "), state.speed, state.paused)", "State(5, 2)" => "State(5, 2, false)")
cycle("9 new field in State", F)
cycle("10 new name of an argument in wrap", replace(BASE, "function wrap(position::Int)\n    if position < 100\n        return position" => "function wrap(place::Int)\n    if place < 100\n        return place"))
M = replace(BASE, r"function wrap.*?\nend\n"s => "")
cycle("11 wrap is deleted", M)
cycle("12 wrap comes back", BASE)
cycle("13 compiler: other text for `<`", BASE; compiler = merge(COMPILER, Dict("less" => 2)))
cycle("14 compiler: `call`, same text", BASE; compiler = merge(COMPILER, Dict("call" => 2)))
# The time of one edit in a large program: each function calls two others, and one test reaches all.
big(n, edit) = join(["function f$i(x::Int)\n    return " * (2i + 1 > n ? "x + $(i == edit ? 7 : 1)" : "f$(2i)(x) + f$(2i + 1)(x)") * "\nend\n" for i in 1:n])
function measure(n)
    ready(edit) = (p = Program(read_definitions(big(n, edit)), COMPILER, Dict(), [], []); p)
    pass(p) = for i in 1:n; machine(p, "f$i"); end
    pass(ready(0)); pass(ready(n - 1))
    for edit in (n, n - 2, n - 3)
        p = ready(edit); t = @elapsed pass(p)
        println("$n functions, edit of one: ", round(1000t, digits = 1), " ms for all checks, computed again: ", length(p.asked))
    end
end
measure(1_000); measure(10_000)
