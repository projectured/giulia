# What an edit costs when its new line takes all changes of a large program: a measure for plan/pending/a-collect-changes-no-program-that-stays.md.
#
# A line with one function is below a line with all others. Each of some branches starts from the large line, which goes on. An edit of one function there starts a line and takes nothing. An
# edit of two functions takes the small line, so it also takes the large one before it. The next edit goes on with the line of its branch.
#
#   julia --startup-file=no --project probe/copy-costs.jl [<functions>]
include(joinpath(get(ENV, "GIULIA_WORKTREE", dirname(@__DIR__)), "test", "Setup.jl"))
load_helpers("NewServerUse")

const FUNCTION_COUNT = length(ARGS) > 0 ? parse(Int, ARGS[1]) : 10_000
const BRANCH_COUNT = 9
const GROUP_SIZE = 100                       # functions in a group, because an edit reads all things of its group

make_work(index, number) = "function work_$index(x::Int)\n    return x + $number\nend\n"
make_group(number) = "# group part_$number.gl\n\n" * join((make_work(index, index) for index in (GROUP_SIZE * (number - 1) + 1):(GROUP_SIZE * number)), "\n")
get_median(values) = sort(values)[cld(length(values), 2)]
show_times(times) = "$(round(get_median(times); digits = 1)) ms, at most $(round(maximum(times); digits = 1)) ms"

mktempdir() do folder
    with_new_server(folder; seed = 1) do send
        function ask(arguments...; input = "")
            time = @elapsed (code, answer) = send(arguments...; input)
            code == 0 || error("$arguments: $answer")
            return 1000time
        end
        read_number(query) = only(only(run_store_query(folder, query)))
        count_rows() = read_number("SELECT COUNT(*) FROM changes")
        ask("set", "main"; input = make_work(0, 0)), ask("branch", "large", "main"), ask("set", "main"; input = make_work(0, 1)), ask("set", "large"; input = make_work(0, 2))
        time = ask("set", "large"; input = join((make_group(number) for number in 1:(FUNCTION_COUNT ÷ GROUP_SIZE)), "\n"))
        println("$FUNCTION_COUNT functions in $(round(time / 1000; digits = 1)) s, ", count_rows(), " rows of changes")
        foreach(index -> (ask("branch", "one-$index", "large"), ask("branch", "two-$index", "large")), 1:2BRANCH_COUNT)
        ask("set", "large"; input = make_work(1, 0))
        make_edit(functions, number) = join((make_work(index, number) for index in functions), "\n")
        # The server keeps 8 branches ready. An edit of another branch first reads the whole program, and the first request of a warm branch did this before.
        for is_warm in (false, true), (name, functions) in (("one", 1:1), ("two", 1:2))
            before = count_rows()
            first_times, next_times = Float64[], Float64[]
            for index in (is_warm ? BRANCH_COUNT + 1 : 1):(is_warm ? 2 : 1) * BRANCH_COUNT
                is_warm && ask("show", "$name-$index", "work_1")
                push!(first_times, ask("set", "$name-$index"; input = make_edit(functions, 1000 + index)))
                push!(next_times, ask("set", "$name-$index"; input = make_edit(functions, 2000 + index)))
            end
            println("$(is_warm ? "a warm" : "a cold") branch, an edit of $(length(functions)): the first one $(show_times(first_times)), the next one $(show_times(next_times)), ",
                    (count_rows() - before) ÷ BRANCH_COUNT, " rows for both")
        end
        println("the store: ", (read_number("PRAGMA page_count") * read_number("PRAGMA page_size")) ÷ 2^20, " MB")
        println("`collect`: ", round(ask("collect")), " ms, then ", count_rows(), " rows of changes")
    end
end
