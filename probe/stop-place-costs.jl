# What does a check for a stop cost in a loop and in a call? A check reads one word of memory and compares it with 0.
# Each loop runs in three forms: no check, a check in each pass, and a check after each block of 1,024 passes.
#
# Run: julia --startup-file=no probe/stop-place-costs.jl. It needs about 10 seconds.
const STOP = Ptr{Int}(Libc.malloc(64))
unsafe_store!(STOP, 0)
@noinline stop_here() = error("stopped")
@inline check() = (unsafe_load(STOP, :monotonic) == 0 || stop_here(); nothing)

# Makes the three forms of a loop over the array `a`, which starts with `s = init` and does `step` for each index `i`.
macro loops(name, init, step)
    a, s, i = esc(:a), esc(:s), esc(:i)
    init, step = esc(init), esc(step)
    return quote
        function $(esc(Symbol(name, :_none)))($a)
            $s = $init
            for $i in 1:length($a)
                $step
            end
            return $s
        end
        function $(esc(Symbol(name, :_each)))($a)
            $s = $init
            for $i in 1:length($a)
                check()
                $step
            end
            return $s
        end
        function $(esc(Symbol(name, :_block)))($a)
            $s = $init
            count = length($a)
            first = 1
            while first <= count
                check()
                last = min(first + 1023, count)
                for $i in first:last
                    $step
                end
                first = last + 1
            end
            return $s
        end
    end
end

const TABLE = Dict(i => i for i in 1:1000)
@loops sum_integers 0 s += a[i]
@loops sum_floats 0.0 s += a[i]
@loops count_lines 0 s += (a[i] == 0x0a)
@loops hash_bytes 0xcbf29ce484222325 s = (s ⊻ a[i]) * 0x00000100000001b3
@loops look_up 0 s += TABLE[a[i]]

# A small function that calls itself. Julia already has a check of its own at the start of each function.
@noinline call_none(n::Int)::Int = n < 2 ? n : call_none(n - 1) + call_none(n - 2)
@noinline call_each(n::Int)::Int = (check(); n < 2 ? n : call_each(n - 1) + call_each(n - 2))

const RESULT = Ref{Any}(0)
function measure(@nospecialize(f), x, rounds)
    least = typemax(UInt64)
    for _ in 1:rounds
        start = time_ns()
        RESULT[] = Base.invokelatest(f, x)
        least = min(least, time_ns() - start)
    end
    return least
end

const COUNT = 100_000
integers, floats, bytes = rand(1:1000, COUNT), rand(COUNT), rand(UInt8, COUNT)
println(rpad("ns for each pass, the least of 2,000 rounds", 46), lpad("none", 8), lpad("each", 8), lpad("block", 8))
for (name, data) in ((:sum_integers, integers), (:sum_floats, floats), (:count_lines, bytes), (:hash_bytes, bytes), (:look_up, integers))
    times = [measure(getfield(Main, Symbol(name, :_, form)), data, 2000) / COUNT for form in (:none, :each, :block)]
    println(rpad(name, 46), join(lpad(round(time; digits = 3), 8) for time in times))
end
const CALLS = 2 * 2178309 - 1    # the calls of call_none(32)
times = [measure(f, 32, 50) / CALLS for f in (call_none, call_each)]
println(rpad("ns for each call, the least of 50 rounds", 46), join(lpad(round(time; digits = 3), 8) for time in times))
