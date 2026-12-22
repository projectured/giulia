# The time that the commit of a git branch adds to a move: measure 1 of plan/pending/a-team-has-a-common-program.md.
#
# Two branches of one store have the same program. A git branch follows one of them. Each round makes the same edit in both, one after the other, and the
# order changes from round to round. Then a lock file of git lets some commits wait, and the probe measures the move that makes them all.
#
#   julia --startup-file=no --project probe/commit-times.jl <rounds> [<functions>]
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
foreach(name -> delete!(ENV, name), ("GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY"))
load_helpers("NewServerUse")

const ROUND_COUNT = parse(Int, ARGS[1])
const FUNCTION_COUNT = length(ARGS) > 1 ? parse(Int, ARGS[2]) : 10000
const WAITING_COUNTS = (10, 30)
const PAUSE = 0.3                            # the seconds before a move, as an agent has them too; a holder then searches for free memory

make_work(index, number) = "function work_$index(x::Int)\n    return x + $number\nend\n"

"A program in files of 100 functions. One of ten functions is a test."
function make_program_text()
    count = FUNCTION_COUNT ÷ 10
    texts = [[make_work(index, index) for index in 1:9count]; ["function test_work_$index()\n    return work_$index(1) > 0\nend\n" for index in 1:count]]
    return join("# group part_$number.gl\n\n" * join(chunk, "\n") for (number, chunk) in enumerate(Iterators.partition(texts, 100)))
end

get_median(values) = sort(values)[cld(length(values), 2)]
show_times(times) = "median $(round(1000get_median(times); digits = 1)) ms, $(round(1000minimum(times); digits = 1)) to $(round(1000maximum(times); digits = 1)) ms"
read_load() = first(split(read("/proc/loadavg", String)))

"Measure one kind of move in both branches. `move(branch, round)` gives the arguments and the input of the command."
function measure_moves(ask, name, move)
    times = Dict("main" => Float64[], "plain" => Float64[])
    for round in 0:ROUND_COUNT, branch in (iseven(round) ? ("main", "plain") : ("plain", "main"))
        arguments, input = move(branch, round)
        sleep(PAUSE)
        time = @elapsed answer = ask(arguments...; input)
        contains(answer, "\"commit\"") == (branch == "main") || error("$branch: $(first(answer, 500))")
        round > 0 && push!(times[branch], time)
    end
    println("$name: with a commit ", show_times(times["main"]), "; without one ", show_times(times["plain"]),
            "; the commit adds ", round(1000 * (get_median(times["main"]) - get_median(times["plain"])); digits = 1), " ms")
end

println("load of the machine at the start: ", read_load(), ", processors of this process: ", readchomp(`nproc`), ", functions: $FUNCTION_COUNT, rounds: $ROUND_COUNT")
mktempdir() do folder
    with_new_server(folder; seed = 1) do send
        numbers = Dict("main" => "1")            # the newest program of each branch, from which the next edit starts
        function ask(command, arguments...; input = "")
            words = command == "set" ? [command, arguments[1], "--from", numbers[arguments[1]], arguments[2:end]...] : [command, arguments...]
            code, answer = send(words...; input)
            code == 0 || error("$(join(words, ' ')): $(first(answer, 500))")
            program = match(r"\"program\": (\d+)", answer)
            branch = command == "merge" ? arguments[2] : arguments == () ? "" : arguments[1]
            program === nothing || (numbers[branch] = program[1])
            return answer
        end
        ask("set", "main"; input = make_program_text())
        ask("branch", "plain", "main")
        repository = joinpath(folder, "shop.git")
        run(`git init -q --bare $repository`)
        println("the first commit, with `branch-settings`: ", round(1000 * @elapsed(ask("branch-settings", "main", "git=$repository:main:program")); digits = 1), " ms")
        measure_moves(ask, "an edit of one function", (branch, round) -> (["set", branch, "part_1.gl"], make_work(1 + round % 50, 1000 + round)))
        measure_moves(ask, "a new function", (branch, round) -> (["set", branch, "part_2.gl"], "const NEW_$round = $round\n"))
        for round in 0:ROUND_COUNT, branch in ("main", "plain")
            ask("branch", "$(branch)_$round", branch)
        end
        for round in 0:ROUND_COUNT, branch in ("main", "plain")
            ask("set", "$(branch)_$round", "part_3.gl"; input = make_work(201 + round, 5000 + round))
        end
        measure_moves(ask, "a merge of one function", (branch, round) -> (["merge", "$(branch)_$round", branch], ""))
        # The next branch is made from the newest program, so the merge takes its program as it is.
        measure_moves(ask, "a merge into a branch that did not move", function (branch, round)
            ask("branch", "$(branch)_next_$round", branch)
            ask("set", "$(branch)_next_$round", "part_3.gl"; input = make_work(231 + round, 6000 + round))
            return ["merge", "$(branch)_next_$round", branch], ""
        end)
        # Each edit names the program before the last edit, as when another agent was faster.
        olds = Dict{String,String}()
        measure_moves(ask, "an edit from an older program", function (branch, round)
            old = get(olds, branch, numbers[branch])
            olds[branch], numbers[branch] = numbers[branch], old
            return ["set", branch, "part_5.gl"], make_work(401 + round, 7000 + round)
        end)
        println("`giulia branches` with $(4ROUND_COUNT + 6) branches: ", show_times([@elapsed(ask("branches")) for _ in 1:ROUND_COUNT]))
        lock = joinpath(repository, "refs", "heads", "main.lock")
        for count in WAITING_COUNTS
            touch(lock)
            waits = [@elapsed(ask("set", "main", "part_4.gl"; input = make_work(301 + index % 90, 9000 + index + count))) for index in 1:count-1]
            rm(lock)
            time = @elapsed answer = ask("set", "main", "part_4.gl"; input = make_work(301, 9999 + count))
            contains(answer, "\"commit\"") || error(first(answer, 500))
            println("$count commits that waited, made by one move: $(round(1000time; digits = 1)) ms; a move that waits: ", show_times(waits))
        end
    end
end
println("load at the end: ", read_load())
