# Do the power and the text of a float in the run process give the bits and the texts of Julia?
#
# The program compiles runtime/FloatArithmetic.c and runtime/FloatText.c into a library that needs only libc, and calls it for random floats:
# `^` with a whole exponent from -4,096 to 24,576, and the three texts of a float: `repr`, `string`, and an element of an array of its type.
# Two `NaN`s are equal. At the end, it compares the texts of each 997th bit pattern of `Float32`.
#
# Run: julia --startup-file=no probe/float-copies-against-julia.jl [<seed, 1>] [<floats of each type, 1000000>]
using Random

const RUNTIME = joinpath(dirname(@__DIR__), "runtime")
const LIBRARY = joinpath(mktempdir(), "float-copies.so")
run(`cc -std=c11 -D_GNU_SOURCE -O2 -ffp-contract=off -shared -fPIC -Wl,--no-undefined -I $RUNTIME -o $LIBRARY
     $(joinpath(RUNTIME, "FloatArithmetic.c")) $(joinpath(RUNTIME, "FloatText.c")) -lc`)

own_power(x::Float64, n::Int) = ccall((:compute_float_power, LIBRARY), Float64, (Float64, Int64), x, n)
own_power(x::Float32, n::Int) = ccall((:compute_single_power, LIBRARY), Float32, (Float32, Int64), x, n)

function write_own(x::Union{Float64,Float32}, is_typed, mark)
    bytes = Vector{UInt8}(undef, 64)
    size = ccall((:write_float_text, LIBRARY), Csize_t, (Ptr{UInt8}, Float64, Bool, Bool, Cchar, Bool), bytes, Float64(x), x isa Float32, is_typed, mark, false)
    return String(bytes[1:size])
end

get_forms(x) = (repr(x), string(x), sprint(show, x; context = :typeinfo => typeof(x)))
get_own_forms(x::Float64) = (write_own(x, true, 'e'), write_own(x, false, 'e'), write_own(x, false, 'e'))
get_own_forms(x::Float32) = (write_own(x, true, 'f'), write_own(x, false, 'e'), write_own(x, false, 'f'))

is_same(a, b) = (isnan(a) && isnan(b)) || reinterpret(Unsigned, a) == reinterpret(Unsigned, b)

function make_base(random, T)
    choice = rand(random)
    choice < 0.05 && return rand(random, T[0.0, -0.0, 1.0, -1.0, Inf, -Inf, NaN, floatmin(T), nextfloat(zero(T)), floatmax(T), 2.0, 0.5, -2.0])
    choice < 0.5 && return T((rand(random) - 0.5) * 4)
    choice < 0.7 && return T(1 + (rand(random) - 0.5) * 1e-3)
    return reinterpret(T, rand(random, T == Float64 ? UInt64 : UInt32))
end

function make_exponent(random)
    choice = rand(random)
    choice < 0.5 && return rand(random, -10:20)
    choice < 0.8 && return rand(random, -300:1100)
    return rand(random, -4096:24576)
end

function make_printed(random, T)
    U = T == Float64 ? UInt64 : UInt32
    choice = rand(random)
    choice < 0.3 && return reinterpret(T, rand(random, U))
    choice < 0.45 && return T(rand(random, -10^7:10^7)) * T(10)^rand(random, -8:8)
    choice < 0.55 && return T(rand(random, 1:10^6))
    choice < 0.65 && return T(5)^rand(random, 0:(T == Float64 ? 300 : 40)) * T(2)^rand(random, -60:60)
    choice < 0.75 && return T(rand(random) * 10.0^rand(random, -30:30))
    choice < 0.85 && return reinterpret(T, rand(random, U(0):U(2^20)))
    choice < 0.9 && return prevfloat(T(10)^rand(random, -30:30), rand(random, -3:3))
    return rand(random, T[0.0, -0.0, Inf, -Inf, NaN, -NaN, 1.0, 0.1, 1e-5, 1e-4, 1e5, 1e6, 1e15, 1e16, 123456.0, 1234567.0, floatmax(T),
                         floatmin(T), nextfloat(zero(T)), 0.3, 2.5e-5, 9.5e5, 999999.0, 1e7])
end

function compare(seed, count)
    random = MersenneTwister(seed)
    for T in (Float64, Float32)
        powers = texts = 0
        for _ in 1:count
            x, n = make_base(random, T), make_exponent(random)
            if !is_same(x^n, own_power(x, n))
                powers += 1
                powers <= 10 && println("$T: $(repr(x))^$n gives $(repr(x^n)) in Julia and $(repr(own_power(x, n))) here")
            end
            y = make_printed(random, T)
            if get_forms(y) != get_own_forms(y)
                texts += 1
                texts <= 10 && println("$T bits $(string(reinterpret(Unsigned, y), base = 16)): Julia $(get_forms(y)), here $(get_own_forms(y))")
            end
        end
        println("$T: $count powers, $powers different; $count texts, $texts different")
    end
    texts = 0
    for bits in UInt32(0):UInt32(997):typemax(UInt32)
        x = reinterpret(Float32, bits)
        get_forms(x) == get_own_forms(x) || (texts += 1) <= 10 && println("Float32 bits $(string(bits, base = 16)): Julia $(get_forms(x))")
    end
    println("each 997th Float32: $(length(UInt32(0):UInt32(997):typemax(UInt32))) texts, $texts different")
end

compare(parse(Int, get(ARGS, 1, "1")), parse(Int, get(ARGS, 2, "1000000")))
