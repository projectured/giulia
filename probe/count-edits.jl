# Counts what each edit compiles and which tests it runs, with the rule of the plan. The key of a
# function is the hash of its own content, the layout of each struct that it names, and the result
# type of each function that it calls, with its layout. It runs the functions in Julia and makes no
# machine code. Run: julia --startup-file=no probe/count-edits.jl
const BASE = """
struct State
    position::Int
    speed::Int
end
function make_state()
    return State(0, 2)
end
function wrap(position::Int)
    if position < 100
        return position
    else
        return 0
    end
end
function advance(state::State)
    return State(wrap(state.position + state.speed), state.speed)
end
function test_make_state()
    return make_state().speed == 2
end
function test_second_step()
    return advance(make_state()).speed == 2
end
function test_wrap()
    return wrap(100) == 0
end
function test_advance()
    return advance(State(5, 2)).position == 7
end
"""
definitions(text) = Dict(nameof_def(e) => e for e in map(Base.remove_linenums!, Meta.parseall(text).args) if e isa Expr)
nameof_def(e) = e.head === :struct ? e.args[2] : e.args[1].args[1]
symbols(x) = x isa Symbol ? Set([x]) : x isa Expr ? union(Set{Symbol}(), map(symbols, x.args)...) : Set{Symbol}()
layout(T) = string(nameof(T), isprimitivetype(T) ? "" : [string(n, "::", layout(fieldtype(T, n))) for n in fieldnames(T)])
const CODE = Set{UInt}(); const RESULTS = Dict{Symbol,Vector{Any}}()
function cycle(title, text)
    defs = definitions(text); m = Module(:P); used = Set{Symbol}()
    Core.eval(m, :(const USED = $used))
    for (n, e) in defs; e.head === :struct && Core.eval(m, e); end
    for (n, e) in defs
        e.head === :function || continue
        c = copy(e); c.args[2] = Expr(:block, :(push!(USED, $(QuoteNode(n)))), e.args[2].args...); Core.eval(m, c)
    end
    Base.invokelatest() do
        result(n) = layout(only(Base.return_types(getfield(m, n))))
        key(n) = hash((string(defs[n]), sort([string(s, defs[s].head === :struct ? layout(getfield(m, s)) : result(s)) for s in symbols(defs[n]) if s != n && haskey(defs, s)])))
        ran = String[]; compiled = String[]; failed = String[]
        for t in sort([n for n in keys(defs) if startswith(string(n), "test_")])
            records = get!(RESULTS, t, [])
            any(r -> all(haskey(defs, n) && key(n) == k for (n, k) in r), records) && continue
            empty!(used); push!(ran, string(t))
            getfield(m, t)() || push!(failed, string(t))
            for n in sort!(collect(used)); key(n) in CODE || (push!(CODE, key(n)); push!(compiled, string(n))); end
            push!(records, Dict(n => key(n) for n in used))
        end
        println(rpad(title, 34), "compiled ", isempty(compiled) ? "-" : join(compiled, ", "), " | ran ", isempty(ran) ? "-" : join(ran, ", "), " | failed ", isempty(failed) ? "-" : join(failed, ", "))
    end
end
A = replace(BASE, "< 100" => "< 50"); B = replace(BASE, "State(0, 2)" => "State(10, 2)")
cycle("first", BASE)
cycle("comment", replace(BASE, "    if position" => "    # a comment\n\n    if position"))
cycle("agent A: wrap at 50", A)
cycle("agent B: start at 10", B)
cycle("merge of A and B", replace(A, "State(0, 2)" => "State(10, 2)"))
cycle("A undoes the edit", BASE)
cycle("fault: wrap at 5", replace(BASE, "< 100" => "< 5"))
cycle("new function, no caller", BASE * "function double(x::Int)\n    return x * 2\nend\n")
F = replace(BASE, "    speed::Int\n" => "    speed::Int\n    paused::Bool\n", "State(0, 2)" => "State(0, 2, false)", "), state.speed)" => "), state.speed, state.paused)", "State(5, 2)" => "State(5, 2, false)")
cycle("new field in State", F)
