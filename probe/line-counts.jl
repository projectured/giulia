# How many pieces of lines a program gets when nobody calls `collect`, and what they cost: a measure for plan/pending/a-collect-changes-no-program-that-stays.md.
#
# Each agent makes a branch from `main`, edits one of its own functions there, merges the branch into `main` and deletes it, again and again. The agents take turns at random,
# so `main` often moved before a merge. With one agent it never did, and then no merge writes a program. `GIULIA_HOLDERS` is 0, so each request opens its program from the store.
#
#   julia --startup-file=no --project probe/line-counts.jl [<merges>] [<functions>] [<agents>]
include(joinpath(get(ENV, "GIULIA_WORKTREE", dirname(@__DIR__)), "test", "Setup.jl"))
load_helpers("NewServerUse")
ENV["GIULIA_HOLDERS"] = "0"

const ROUND_COUNT = length(ARGS) > 0 ? parse(Int, ARGS[1]) : 1000
const FUNCTION_COUNT = length(ARGS) > 1 ? parse(Int, ARGS[2]) : 1000
const AGENT_COUNT = length(ARGS) > 2 ? parse(Int, ARGS[3]) : 4

make_work(index, number) = "function work_$index(x::Int)\n    return x + $number\nend\n"
get_median(values) = sort(values)[cld(length(values), 2)]
time_command(action) = round(1000 * get_median([@elapsed(action()) for _ in 1:15]); digits = 1)

"The count of the pieces of the line of a check of the program of a branch."
function count_check_pieces(folder, branch)
    number = only(only(run_store_query(folder, "SELECT MAX(checks.number) FROM checks JOIN branches USING (program) WHERE name = '$branch'")))
    rows = Dict(row[1] => (row[2], row[3]) for row in run_store_query(folder, "SELECT number, parent, line FROM checks"))
    count = 0
    while number != 0
        count += 1
        number = rows[rows[number][2]][1]
    end
    return count
end

"The count of the pieces of the line of the program of each branch."
count_pieces(folder) = Dict(Tuple(row) for row in run_store_query(folder, """
    WITH RECURSIVE pieces (name, line) AS (SELECT name, line FROM branches JOIN programs ON programs.number = program
        UNION ALL SELECT name, start_line FROM pieces JOIN lines USING (line) WHERE start != 0) SELECT name, COUNT(*) FROM pieces GROUP BY name"""))

mktempdir() do folder
    with_new_server(folder; seed = 1) do send
        send("set", "main", "work.gl"; input = join((make_work(index, index) for index in 1:FUNCTION_COUNT), "\n"))
        function show_costs(count)
            pieces = (count_pieces(folder)["main"], count_check_pieces(folder, "main"))
            shows = time_command(() -> send("show", "main", "work_7"))
            uses = time_command(() -> send("list", "main", "work_77"))
            edit = Ref(0)
            edits = time_command(() -> (edit[] += 1; send("set", "main"; input = make_work(8, 100000 * count + edit[]))))
            merges = Float64[]
            for index in 1:15
                send("branch", "timed", "main")
                send("set", "timed"; input = make_work(9, 100000 * count + index))
                push!(merges, @elapsed send("merge", "timed", "main"))
                send("delete-branch", "timed")
            end
            merge = round(1000 * get_median(merges); digits = 1)
            rows = [only(only(run_store_query(folder, "SELECT COUNT(*) FROM $table"))) for table in ("programs", "origins", "changes", "states")]
            println("after $count merges: pieces of the program and of its check $pieces; `show` $shows ms, `list` $uses ms, `set` $edits ms, `merge` $merge ms; ",
                    "rows of programs, origins, changes, states: $rows")
            flush(stdout)
        end
        show_costs(0)
        function ask(arguments...; input = "")
            code, answer = send(arguments...; input)
            code == 0 || error("$arguments: $answer")
        end
        foreach(agent -> ask("branch", "agent-$agent", "main"), 1:AGENT_COUNT)
        has_edit = fill(false, AGENT_COUNT)
        merge_count, most_pieces = 0, 0
        while merge_count < ROUND_COUNT
            agent = rand(1:AGENT_COUNT)
            branch = "agent-$agent"
            if !has_edit[agent]
                index = AGENT_COUNT * rand(3:(FUNCTION_COUNT ÷ AGENT_COUNT - 1)) + agent
                ask("set", branch; input = make_work(index, 1000 + merge_count))
            else
                merge_count += 1
                ask("merge", branch, "main"), ask("delete-branch", branch), ask("branch", branch, "main")
                merge_count in (ROUND_COUNT ÷ 4, ROUND_COUNT) && show_costs(merge_count)
            end
            most_pieces = max(most_pieces, maximum(values(count_pieces(folder))))
            has_edit[agent] = !has_edit[agent]
        end
        println("the most pieces of a branch after each command: $most_pieces")
        foreach(agent -> ask("delete-branch", "agent-$agent"), 1:AGENT_COUNT)
        time = @elapsed answer = last(send("collect"))
        println("`collect`: $(round(1000time)) ms, ", chomp(answer))
        show_costs(ROUND_COUNT + 1)
    end
end
