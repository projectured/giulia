# What an edit costs when its new line takes all changes of a large program: a measure for plan/pending/a-collect-changes-no-program-that-stays.md.
#
# A line with one function is below a line with all others. Each of some branches starts from the large line, which goes on. An edit of one function there starts a line and takes nothing. An
# edit of two functions takes the small line, so it also takes the large one before it. The other edits go on with the line of their branch.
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
        foreach(index -> (ask("branch", "one-$index", "large"), ask("branch", "two-$index", "large")), 1:BRANCH_COUNT)
        ask("set", "large"; input = make_work(1, 0))
        for round in 1:2, (name, functions) in (("one", 1:1), ("two", 1:2))
            before = count_rows()
            times = [ask("set", "$name-$index"; input = join((make_work(number, 1000round + index) for number in functions), "\n")) for index in 1:BRANCH_COUNT]
            println(round == 1 ? "the first edit of a branch" : "the next edit of it", ", ", length(functions), " functions: ", Base.round(get_median(times); digits = 1), " ms, at most ",
                    Base.round(maximum(times); digits = 1), " ms, ", (count_rows() - before) ÷ BRANCH_COUNT, " rows for each")
        end
        println("the store: ", (read_number("PRAGMA page_count") * read_number("PRAGMA page_size")) ÷ 2^20, " MB")
        println("`collect`: ", round(ask("collect")), " ms, then ", count_rows(), " rows of changes")
    end
end
