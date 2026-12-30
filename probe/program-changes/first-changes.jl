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
println(ask_line(probe, "inside $(PROGRAMS["inside"])"))
check("the picture after a refusal", ask_line(probe, "draw"), pictures["first"])
ask(probe, "hold")
println(ask_line(probe, "change $(PROGRAMS["held"])"))
for name in first.(REFUSED_VERSIONS)
    println(name, ": ", ask_line(probe, "change $(PROGRAMS[name])"))
    check("the picture after the refusal of $name", ask_line(probe, "draw"), pictures["first"])
end
println("the end: ", stop_process(probe))
println(isempty(FAULTS) ? "no fault" : "$(length(FAULTS)) faults: $(join(FAULTS, "; "))")
exit(isempty(FAULTS) ? 0 : 1)
