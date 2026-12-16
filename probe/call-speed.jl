# Measures the speed of code like that of a compiler: the same program in Julia, and in C with the ways to
# call that probe/call-speed.c describes. Each build must give the same result.
# Run: julia --startup-file=no probe/call-speed.jl
using Random
mutable struct Reader
    text::Vector{UInt8}; at::Int; names::Vector{Int}; name_count::Int; name_room::Int
    kinds::Vector{Int}; firsts::Vector{Int}; seconds::Vector{Int}; node_count::Int; types::Vector{Int}
end
is_letter(c::Int) = (c >= Int('a') && c <= Int('z')) || c == Int('_')
is_digit(c::Int) = c >= Int('0') && c <= Int('9')
peek_character(r::Reader) = r.at >= length(r.text) ? 0 : Int(r.text[r.at+1])
step!(r::Reader) = (r.at += 1; nothing)
skip!(r::Reader) = while peek_character(r) == Int(' '); step!(r); end
hash_step(h::Int, c::Int) = xor(h, c) * 1099511628211
function is_same(r::Reader, a::Int, b::Int, n::Int)
    for i in 1:n; r.text[a+i] == r.text[b+i] || return false; end
    return true
end
function find_name!(r::Reader, start::Int, n::Int, h::Int)
    i = h & (r.name_room - 1)
    while true
        if r.names[2i+2] == 0; r.names[2i+1] = start; r.names[2i+2] = n; r.name_count += 1; return i; end
        r.names[2i+2] == n && is_same(r, r.names[2i+1], start, n) && return i
        i = (i + 1) & (r.name_room - 1)
    end
end
function add_node!(r::Reader, kind::Int, first::Int, second::Int)
    n = r.node_count; r.kinds[n+1] = kind; r.firsts[n+1] = first; r.seconds[n+1] = second; r.node_count = n + 1; return n
end
function read_name!(r::Reader)
    start = r.at; h = 1469598103934665603
    while is_letter(peek_character(r)) || is_digit(peek_character(r)); h = hash_step(h, peek_character(r)); step!(r); end
    return add_node!(r, 1, find_name!(r, start, r.at - start, h), 0)
end
function read_number!(r::Reader)
    v = 0
    while is_digit(peek_character(r)); v = v * 10 + peek_character(r) - Int('0'); step!(r); end
    return add_node!(r, 2, v, 0)
end
function read_primary!(r::Reader)
    skip!(r); c = peek_character(r)
    is_letter(c) && return read_name!(r)
    is_digit(c) && return read_number!(r)
    c == Int('(') || error("syntax")
    step!(r); e = read_expression!(r, 0); skip!(r); step!(r); return e
end
get_level(c::Int) = c == Int('<') ? 1 : c == Int('+') || c == Int('-') ? 2 : c == Int('*') ? 3 : 0
function read_expression!(r::Reader, level::Int)
    left = read_primary!(r)
    while true
        skip!(r); l = get_level(peek_character(r)); l <= level && return left
        step!(r); left = add_node!(r, 2 + l, left, read_expression!(r, l))
    end
end
function read_statement!(r::Reader)
    skip!(r); name = read_name!(r); skip!(r); step!(r); value = read_expression!(r, 0); step!(r); return add_node!(r, 9, name, value)
end
function check!(r::Reader, n::Int)
    kind, a, b = r.kinds[n+1], r.firsts[n+1], r.seconds[n+1]
    if kind == 1; t = r.types[a+1]; return t == 0 ? 1 : t; end
    kind == 2 && return 1
    if kind == 9; t = check!(r, b); r.types[r.firsts[a+1]+1] = t == 2 ? 1 : t; return t; end
    x, y = check!(r, a), check!(r, b)
    x == 1 && y == 1 || return 3
    return kind == 3 ? 2 : 1
end
function run_program(r::Reader)
    result = 0
    while r.at < length(r.text); node = read_statement!(r); result = result * 31 + check!(r, node) + r.node_count; end
    return xor(result, r.name_count)
end
function make_text(count)
    names = [join(rand('a':'z', rand(3:14))) * rand(["", "_" * join(rand('a':'z', rand(3:9)))]) for _ in 1:4000]
    make(d) = d == 0 || rand() < 0.3 ? (rand() < 0.75 ? rand(names) : string(rand(0:999))) : (s = make(d - 1) * rand([" + ", " * ", " - ", " + ", " < "]) * make(d - 1); rand() < 0.4 ? "($s)" : s)
    return Vector{UInt8}(join("    $(rand(names)) = $(make(3))\n" for _ in 1:count))
end
Random.seed!(1); text = make_text(40_000); n = length(text); rounds = 15
new_reader() = Reader(text, 0, zeros(Int, 1 << 17), 0, 1 << 16, zeros(Int, n), zeros(Int, n), zeros(Int, n), 0, zeros(Int, 1 << 16))
run_program(new_reader()); best = minimum((r = new_reader(); @elapsed run_program(r)) for _ in 1:rounds) * 1000; expected = run_program(new_reader())
println("a text of ", round(n / 1e6, digits = 2), " MB; the best of $rounds runs, in ms\n")
println(rpad("Julia $VERSION", 66), lpad(round(best, digits = 1), 7))
titles = ["C, direct calls", "C, each call through the table, with marks (the prototype)", "C, the same, but small functions are copied into their callers", "C, each call through the table, without marks"]
mktempdir() do folder
    write(joinpath(folder, "text"), text)
    for (calls, title) in zip(0:3, titles)
        run(`clang -O2 -march=native -DCALLS=$calls -Wno-unused-function -o $folder/run $(joinpath(@__DIR__, "call-speed.c"))`)
        time, result = split(read(`$folder/run $folder/text $rounds`, String)); parse(Int, result) == expected || error("$title gives $result, Julia gives $expected")
        println(rpad(title, 66), lpad(round(parse(Float64, time), digits = 1), 7), lpad(round(parse(Float64, time) / best, digits = 2), 7), " of Julia")
    end
end
