# Shows how to find the answers again after an edit without a look at the whole program, and that the
# short ways are wrong. Each way goes up from the edit and stops at an equal answer. Before that, the
# full way marks all that reads the edit, directly or not. A marked question is checked before its old
# answer is used. So two functions that begin to call each other do not both keep an old answer.
#   no marks    uses each old answer
#   one list    marks, but an answer that changes during a check does not call its readers
#   full        marks, and each answer that changes calls its readers
# The correct result comes from a computation of the whole program.
#
# A program here is a list of functions: each has calls and a body. The result type of a function is 1,
# or 2 when it is in a circle of calls or reaches one.
# Run: julia --startup-file=no probe/check-from-edit.jl
using Random
struct Code; calls::Vector{Int32}; body::Int32; end
mutable struct Program
    code::Vector{Code}
    type::Vector{Int8}           # the answer of `result_type`
    text::Vector{UInt64}         # the answer of `typed_function`: the hash of the text for LLVM
    readers::Vector{Vector{Int32}}
    state::Vector{UInt8}         # 0 valid, 1 marked, 2 its own code changed, 3 open
    old::Dict{Int32,Int8}        # the answer before this edit, where it changed
    work::Vector{Int32}; changed::Vector{Int32}; asked::Int; way::Symbol
end
text_of(p, i) = hash(p.code[i].body, hash([p.type[c] for c in p.code[i].calls]))
function ask(p, i)               # gives true when the question is open, which is a circle of calls
    p.state[i] == 3 && return true
    p.state[i] == 2 && compute!(p, i)
    p.state[i] == 1 && check!(p, i)
    return false
end
function compute!(p, i)
    p.state[i] = 3; p.asked += 1; type = Int8(1)
    for c in p.code[i].calls; (ask(p, c) || p.type[c] == 2) && (type = Int8(2)); end
    set_answer!(p, i, type)
end
function check!(p, i)            # its own code did not change: the answer holds when each callee kept its answer
    p.state[i] = 3; circle = changed = false
    for c in p.code[i].calls; ask(p, c) ? (circle = true) : (changed |= haskey(p.old, c)); end
    circle ? set_answer!(p, i, Int8(2)) : changed ? compute!(p, i) : (p.state[i] = 0)
end
count_open(p) = count(==(3), p.state)
function set_answer!(p, i, type)
    p.state[i] = 0
    if type != p.type[i]
        get!(p.old, i, p.type[i]); p.type[i] = type
        (p.way !== :one_list || count_open(p) == 0) && append!(p.work, p.readers[i])
    end
    text = text_of(p, i); text != p.text[i] && (p.text[i] = text; push!(p.changed, i))
end
function compute_all(code)
    n = length(code); readers = [Int32[] for _ in 1:n]
    for i in 1:n, c in code[i].calls; push!(readers[c], i); end
    p = Program(code, zeros(Int8, n), zeros(UInt64, n), readers, zeros(UInt8, n), Dict(), [], [], 0, :full)
    find_types!(p)
    for i in 1:n; p.text[i] = text_of(p, i); end
    return p
end
function find_types!(p)      # take away each function whose callees are all good, again and again
    left = [length(c.calls) for c in p.code]; fill!(p.type, 2); ready = Int32[i for i in eachindex(left) if left[i] == 0]
    while !isempty(ready); i = pop!(ready); p.type[i] = 1
        for r in p.readers[i]; (left[r] -= 1) == 0 && push!(ready, r); end
    end
end
function edit!(p, edits, way)     # returns the number of marked questions; `p.changed` has those with other code
    p.asked = 0; p.way = way; empty!(p.old); empty!(p.changed); list = Int32[]
    for (i, code) in edits
        for c in p.code[i].calls; deleteat!(p.readers[c], findfirst(==(i), p.readers[c])); end
        p.code[i] = code; for c in code.calls; push!(p.readers[c], i); end
        p.state[i] = 2; push!(list, i)
    end
    if way !== :no_marks
        next = 1
        while next <= length(list); for r in p.readers[list[next]]; p.state[r] == 0 && (p.state[r] = 1; push!(list, r)); end; next += 1; end
    end
    for (i, _) in edits; ask(p, i); end
    while !isempty(p.work); i = pop!(p.work); p.state[i] = 2; ask(p, i); end
    for i in list; p.state[i] = 0; end
    return length(list)
end
random_code(n, i, forward) = Code(unique(Int32[forward ? rand(min(i + 1, n):n) : rand(1:n) for _ in 1:(i < n ? rand(0:3) : 0)]), rand(Int32))
const EDITS = 200_000
for way in (:no_marks, :one_list, :full)
    Random.seed!(1); n = 12; p = compute_all([random_code(n, i, true) for i in 1:n]); wrong = 0
    for k in 1:EDITS
        edit!(p, [i => random_code(n, i, rand() < 0.6) for i in shuffle(1:n)[1:rand(1:3)]], way); right = compute_all(copy(p.code))
        if p.type != right.type || p.text != right.text; wrong += 1; p = right; end
    end
    println(rpad(way, 10), " edits with a wrong answer, of $EDITS: $wrong")
end
function measure(title, code, i)
    p = compute_all(code); times = Float64[]; marks = 0
    for k in 1:200; t = @elapsed (marks = edit!(p, [i => Code(p.code[i].calls, rand(Int32))], :full)); push!(times, t); end
    println(rpad("$(length(code)) functions, $title", 62), " median ", lpad(round(1e6 * sort(times)[100], digits = 1), 7), " µs, marked $marks, computed again $(p.asked), other code for $(length(p.changed))")
end
for n in (10_000, 50_000)
    measure("a tree, edit of a leaf", [Code(Int32[c for c in (2i, 2i + 1) if c <= n], 1) for i in 1:n], n)
    measure("all call the one that changes", [Code(i == n ? Int32[] : unique(Int32[n; 2i + 1 < n ? 2i : n]), 1) for i in 1:n], n)
end
