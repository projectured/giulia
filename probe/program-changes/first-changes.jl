# The first changes between the written versions: each picture is the one of a fresh executable, and each refusal names the right function and task.
#
#   julia --project probe/program-changes/first-changes.jl <folder>
const FOLDER = ARGS[1]
include("versions.jl")
include("Harness.jl")
read_programs()

pictures = Dict(name => begin
    probe = start_process(name)
    picture = ask_line(probe, "draw")
    check("the end of $name", stop_process(probe), 0)
    picture
end for name in first.(VERSIONS))
for (name, picture) in pictures
    println("--- ", name, "\n", picture)
end

probe = start_process("first")
check("the first picture", ask_line(probe, "draw"), pictures["first"])
steps = Dict("copied" => 100)
global count = 0
function change_and_check(name)
    answer = ask_line(probe, "change $(PROGRAMS[name])")
    println("change to ", name, ": ", answer, "; ", ask_line(probe, "times"))
    startswith(answer, "changed to") || push!(FAULTS, "the change to $name")
    check("the picture of $name", ask_line(probe, "draw"), pictures[name])
    global count += get(steps, name, 1)
    check("the tick in $name", ask_line(probe, "tick"), "count $count")
end
foreach(change_and_check, first.(VERSIONS))
foreach(change_and_check, reverse(first.(VERSIONS)))

println("--- what the change refuses")
function check_refusal(name, command, reason)
    answer = ask_line(probe, command)
    println(name, ": ", answer)
    check("the refusal of $name", last(split(answer, "\n")), "refused: $reason")
    check("the picture after the refusal of $name", ask_line(probe, "draw"), pictures["first"])
end
check_refusal("inside", "inside $(PROGRAMS["inside"])", "the function change_inside(ProbeState, Int) waits in the task 1")
check_refusal("step", "change $(PROGRAMS["step"])", "the function work_in_task(ProbeState) waits in the task 2")
ask(probe, "hold")
check_refusal("held", "change $(PROGRAMS["held"])", "the function hold_in_task(ProbeState) waits in the task 3")
check_refusal("field", "change $(PROGRAMS["field"])", "the struct Square has other fields")
check_refusal("type", "change $(PROGRAMS["type"])", "the struct Square has other fields")
check_refusal("mutable", "change $(PROGRAMS["mutable"])", "the struct Square has other fields")
check_refusal("above", "change $(PROGRAMS["above"])", "the type Square has other types above it")
check("the end of the task that stopped the change", ask_line(probe, "release"), "held 1")
answer = ask_line(probe, "change $(PROGRAMS["held"])")
println("held, after the end of the task: ", answer)
check("the change after the end of the task", startswith(answer, "changed to"), true)
println("the end: ", stop_process(probe))

println("--- a struct that is written again")
probe = start_process("struct")
ask(probe, "board")
ask(probe, "show 3")
check("the value of a new struct", ask_line(probe, "call 1"), "board triangle 3 12")
check("the change to the same text of a struct", startswith(ask_line(probe, "change $(PROGRAMS["again"])"), "changed to"), true)
check("the old value of a struct that is written again", ask_line(probe, "call 1"), "no method")
ask(probe, "show 3")
check("the new value of a struct that is written again", ask_line(probe, "call 1"), "board triangle 3 12")
ask(probe, "change $(PROGRAMS["struct"])")
check("the newer value in the older version", ask_line(probe, "call 1"), "no method")
println("the end: ", stop_process(probe))
println("--- the constants of an old closure")
probe = start_process("first")
ask(probe, "marks")
for name in ("numbers", "first", "numbers")
    startswith(ask_line(probe, "change $(PROGRAMS[name])"), "changed to") || push!(FAULTS, "the change to $name before the first use")
end
ask(probe, "marks")
check("the first use of a constant in an old closure, after three changes", ask_line(probe, "call 1"), "[\"mark\"]")
check("the constant of the version of now", ask_line(probe, "call 2"), "[5, 6]")
ask(probe, "change $(PROGRAMS["first"])")
ask(probe, "marks")
check("the constant after the change back", ask_line(probe, "call 3"), "[\"mark\"]")
check("the constant of a closure that is old now", ask_line(probe, "call 2"), "[5, 6]")
check("one object in the version that came back", ask_line(probe, "same 1 3"), "true")
check("two objects in two versions", ask_line(probe, "same 1 2"), "false")
println("the end: ", stop_process(probe))
println(isempty(FAULTS) ? "no fault" : "$(length(FAULTS)) faults: $(join(FAULTS, "; "))")
exit(isempty(FAULTS) ? 0 : 1)
