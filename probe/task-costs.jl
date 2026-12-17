# What do the tasks, locks and waits of Julia cost? The numbers are limits for those of Giulia.
#
# Run: julia --startup-file=no --threads 4 probe/task-costs.jl. It needs about 20 seconds.
# Each line has the median and the least of 9 rounds, after one round that compiles.
using Base.Threads: @spawn

function measure(@nospecialize(f), count, rounds = 9)
    f(count)
    return sort!([(start = time_ns(); f(count); (time_ns() - start) / count) for _ in 1:rounds])
end
function show_cost(name, times)
    println(rpad(name, 58), lpad(round(Int, times[(end + 1) ÷ 2]), 10), lpad(round(Int, times[1]), 10))
end

start_async(n) = for _ in 1:n; wait(@async nothing); end
start_spawn(n) = for _ in 1:n; wait(@spawn nothing); end
start_many(n) = foreach(wait, [@spawn(nothing) for _ in 1:n])
function switch_tasks(n)
    there, back = Channel{Int}(0), Channel{Int}(0)
    other = @async for _ in 1:n; put!(back, take!(there)); end
    for i in 1:n; put!(there, i); take!(back); end
    wait(other)
end
const LOCK = ReentrantLock()
const COUNT = Ref(0)
use_lock(n) = for _ in 1:n; lock(LOCK); COUNT[] += 1; unlock(LOCK); end
const BUFFER = Channel{Int}(1024)
use_channel(n) = for i in 1:n; put!(BUFFER, i); take!(BUFFER); end
sleep_shortly(n) = for _ in 1:n; sleep(0.001); end
run_program(n) = for _ in 1:n; run(`true`); end
read_program(n) = for _ in 1:n; read(`echo a`, String); end

println(rpad("ns for each", 58), lpad("median", 10), lpad("least", 10))
show_cost("start `@async` and wait for it", measure(start_async, 10_000))
show_cost("start `@spawn` and wait for it", measure(start_spawn, 10_000))
show_cost("start 10,000 tasks, then wait for all", measure(start_many, 10_000))
show_cost("a value to another task of the same thread and back", measure(switch_tasks, 10_000))
show_cost("take a free lock and give it back", measure(use_lock, 1_000_000))
show_cost("put a value into a channel with room and take it", measure(use_channel, 1_000_000))
show_cost("`sleep(0.001)`", measure(sleep_shortly, 100))
show_cost("run a program that does nothing", measure(run_program, 50))
show_cost("run a program and read its text", measure(read_program, 50))
