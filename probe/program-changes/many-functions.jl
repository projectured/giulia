# The time of a change for the count of the functions that changed, in a small program with very many functions and closures. `start.jl` made the store.
#
#   julia --project probe/program-changes/many-functions.jl <folder>
include(joinpath(dirname(dirname(@__DIR__)), "test", "Setup.jl"))
load_helpers("NewServerUse")
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL"))
include("Builds.jl")
const FOLDER = ARGS[1]
include("Harness.jl")
const FUNCTION_COUNT, CLOSURE_COUNT, GROUP = 4000, 1000, 100

write_function(index, added) = "@noinline function add_$index(value::Int)\n    return value + $(index + added)\nend\n"
write_closure(index, added) = "@noinline function make_adder_$index(value::Int)\n    return Cell(() -> value + $(index + added), \"adder\")\nend\n"
function write_group(kind, group, write_call)
    lines = ["    sum = sum + $(write_call(index))" for index in ((group - 1) * GROUP + 1):(group * GROUP)]
    return "@noinline function $(kind)_group_$group()\n    sum = 0\n$(join(lines, "\n"))\n    return sum\nend\n"
end
groups = [["function_group_$group" for group in 1:(FUNCTION_COUNT ÷ GROUP)]; ["closure_group_$group" for group in 1:(CLOSURE_COUNT ÷ GROUP)]]
const MANY = join([[write_function(index, 0) for index in 1:FUNCTION_COUNT]; [write_closure(index, 0) for index in 1:CLOSURE_COUNT];
                   [write_group("function", group, index -> "add_$index(1)") for group in 1:(FUNCTION_COUNT ÷ GROUP)];
                   [write_group("closure", group, index -> "make_adder_$index(1).compute()::Int") for group in 1:(CLOSURE_COUNT ÷ GROUP)];
                   ["@noinline function compute_sum()\n    sum = 0\n$(join(("    sum = sum + $group()" for group in groups), "\n"))\n    return sum\nend\n"]], "\n")
const FUNCTION_STEPS, CLOSURE_STEPS = (10, 100, 1000, 4000), (10, 100, 1000)
versions = [("many", "main", MANY);
            [("functions$count", "many", join((write_function(index, 1) for index in 1:count), "\n")) for count in FUNCTION_STEPS];
            [("closures$count", "many", join((write_closure(index, 1) for index in 1:count), "\n")) for count in CLOSURE_STEPS]]
with_new_server(joinpath(FOLDER, "store")) do send
    branches = last(send("branches"))
    foreach(version -> contains(branches, "\"$(version[1])\"") && show_step("delete $(version[1])", () -> send("delete-branch", version[1])), versions)
    open(joinpath(FOLDER, "programs"), "a") do file
        foreach(version -> build_version(send, file, version...), versions)
    end
end

read_programs()
const FIRST_SUM = FUNCTION_COUNT + sum(1:FUNCTION_COUNT) + CLOSURE_COUNT + sum(1:CLOSURE_COUNT)
probe = start_process("many")
check("the first sum", ask_line(probe, "sum"), string(FIRST_SUM))
ask(probe, "change $(PROGRAMS["many"])")
println(rpad("the change", 28), join(lpad.(["entries", "first load ms", "load again ms", "still ms, first", "still ms, median", "largest"], 18)))
for (kind, steps) in (("functions", FUNCTION_STEPS), ("closures", CLOSURE_STEPS)), count in steps
    loads, stills, entries = Float64[], Float64[], 0
    for pass in 1:20
        answer = ask_line(probe, "change $(PROGRAMS["$kind$count"])")
        entries = parse(Int, last(split(answer)))
        times = parse.(Int, split(ask_line(probe, "times"))[2:end]) ./ 1e6
        push!(loads, sum(times[1:3]))
        push!(stills, times[4])
        pass in (1, 20) && check("the sum of $kind$count", ask_line(probe, "sum"), string(FIRST_SUM + count))
        ask(probe, "change $(PROGRAMS["many"])")
        pass in (1, 20) && check("the sum after $kind$count", ask_line(probe, "sum"), string(FIRST_SUM))
    end
    show_time(time) = lpad(round(time; digits = 3), 18)
    println(rpad("$count $kind", 28), lpad(entries, 18), show_time(loads[1]), show_time(sort(loads)[10]), show_time(stills[1]), show_time(sort(stills)[10]), show_time(maximum(stills)))
end
println(ask_line(probe, "memory"), ", memory of the process ", round(parse(Int, split(read("/proc/$(getpid(probe.process))/statm", String))[2]) * 4096 / 1e6; digits = 1), " MB")
println("the end: ", stop_process(probe))
println(isempty(FAULTS) ? "no fault" : "$(length(FAULTS)) faults: $(join(FAULTS, "; "))")
exit(isempty(FAULTS) ? 0 : 1)
