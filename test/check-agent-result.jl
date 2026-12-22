# Checks what an agent made, in a process of its own, because the program of an agent can run without an end or stop the process:
#
#   julia test/check-agent-result.jl <shop|large> <task> <folder>
#
# The folder has the program in `program.txt` and the answer in `answer.txt`. Each line of the output that starts with `fault: ` is a requirement that does
# not hold, and the last line is `checked`.

include("AgentTasks.jl")

const TASK = read_agent_task(ARGS[2], ARGS[1])
const RESULT_TEXTS = [read(joinpath(ARGS[3], name), String) for name in ("program.txt", "answer.txt")]
foreach(fault -> println("fault: ", replace(fault, '\n' => ' ')), Base.invokelatest(find_faults, TASK, RESULT_TEXTS...))
println("checked")
