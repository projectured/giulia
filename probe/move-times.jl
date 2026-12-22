# The time that the last one of 10 members waits: part 3 of step 1 of plan/pending/a-team-has-a-common-program.md.
#
# Ten branches are made from `main`, and each one edits a function of its own. Then `main` gets an edit too, so that each merge has two sides. The probe
# measures the ten commands `giulia merge`, one after the other, with the tests that each one runs. Each kind has another reach of the edits:
#
#   one test     only one test reaches the function
#   each test    each of the 1,000 tests reaches the function, through one other function
#   copies       each of the 1,000 tests calls the function, and it is so small that the machine code of each test has a copy of it
#
#   julia --startup-file=no --project probe/move-times.jl <kind> <rounds> [<functions>]
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
foreach(name -> delete!(ENV, name), ("GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY"))
load_helpers("NewServerUse")

const KIND, ROUND_COUNT = ARGS[1], parse(Int, ARGS[2])
const FUNCTION_COUNT = length(ARGS) > 2 ? parse(Int, ARGS[3]) : 10000
const TEST_COUNT, MEMBER_COUNT = FUNCTION_COUNT ÷ 10, 10
const WORK_COUNT = FUNCTION_COUNT - TEST_COUNT - 3MEMBER_COUNT - 1

make_work(index, number) = "function work_$index(x::Int)\n    return x + $number\nend\n"
make_part(member, number) = "function compute_part_$member(x::Int)\n    total = x\n    for index in 1:3\n        total = total + rem(total * $(2number + 1), 1000)\n    end\n    return total\nend\n"
make_offset(member, number) = "function get_offset_$member()\n    return $number\nend\n"

"A program in files of 100 functions. The first test functions call the functions of one member each."
function make_program_text()
    works = [make_work(index, index) for index in 1:WORK_COUNT]
    parts = [make_part(member, member) for member in 1:MEMBER_COUNT]
    offsets = [make_offset(member, member) for member in 1:MEMBER_COUNT]
    all_parts = "function compute_all(x::Int)\n    return $(join(("compute_part_$member(x)" for member in 1:MEMBER_COUNT), " + "))\nend\n"
    sum_offsets = join(("get_offset_$member()" for member in 1:MEMBER_COUNT), " + ")
    tests = ["function test_work_$index()\n    return work_$index(1) + compute_all($index) + $sum_offsets > 0\nend\n" for index in 1:TEST_COUNT]
    others = ["function check_work_$index(x::Int)\n    return work_$index(x) > x\nend\n" for index in 1:MEMBER_COUNT]
    texts = [works; parts; offsets; all_parts; others; tests]
    return join("# group part_$number.gl\n\n" * join(chunk, "\n") for (number, chunk) in enumerate(Iterators.partition(texts, 100)))
end

make_edit(member, number) = KIND == "one test" ? make_work(member, number) : KIND == "each test" ? make_part(member, number) :
                            KIND == "copies" ? make_offset(member, number) : error("the kinds are `one test`, `each test` and `copies`")
get_group(member) = "part_$(cld(KIND == "one test" ? member : WORK_COUNT + member + (KIND == "copies" ? MEMBER_COUNT : 0), 100)).gl"

find_number(answer, name) = parse(Int, match(Regex("\"$name\": (\\d+)"), answer)[1])
get_median(values) = sort(values)[cld(length(values), 2)]
round_time(time) = round(1000time; digits = 1)
read_load() = parse(Float64, first(split(read("/proc/loadavg", String))))

"The processor time of the whole machine that was not idle, in seconds."
read_busy_time() = (numbers = parse.(Int, split(readline("/proc/stat"))[2:9]); (sum(numbers) - numbers[4] - numbers[5]) / 100)

function measure_moves()
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            function ask(arguments...; input = "")
                code, answer = send(arguments...; input)
                code == 0 || error("$(join(arguments, ' ')): $(first(answer, 500))")
                return answer
            end
            number = find_number(ask("set", "main", "--from", "1"; input = make_program_text()), "program")
            times, set_times, last_ran, last_compiled = Vector{Float64}[], Float64[], Int[], Int[]
            for round_number in 0:ROUND_COUNT
                branches = ["agent_$(round_number)_$member" for member in 1:MEMBER_COUNT]
                for (member, branch) in enumerate(branches)
                    ask("branch", branch, "main")
                    time = @elapsed ask("set", branch, "--from", string(number), get_group(member); input = make_edit(member, 100round_number + member + 100))
                    round_number > 0 && push!(set_times, time)
                end
                number = find_number(ask("set", "main", "--from", string(number), "part_1.gl"; input = make_work(MEMBER_COUNT + 1 + round_number % 50, 100round_number + 7)), "program")
                round_times = map(branches) do branch
                    local answer
                    time = @elapsed answer = ask("merge", branch, "main")
                    contains(answer, "\"problems\": []") || error("a test does not pass: $(first(answer, 500))")
                    number = find_number(answer, "program")
                    push!(last_ran, find_number(answer, "ran_count"))
                    push!(last_compiled, find_number(answer, "compiled_count"))
                    return time
                end
                round_number > 0 && push!(times, round_times)                    # the first round loads the program into the holder
                foreach(branch -> ask("delete-branch", branch), branches)
            end
            totals = sum.(times)
            println("$KIND: $FUNCTION_COUNT functions with $TEST_COUNT tests, $ROUND_COUNT rounds of $MEMBER_COUNT merges; a merge compiles $(get_median(last_compiled)) functions and runs ",
                    get_median(last_ran), " tests (median)")
            println("  one merge: median $(round_time(get_median(reduce(vcat, times)))) ms, largest $(round_time(maximum(reduce(vcat, times)))) ms; ",
                    "the edit in the branch of the member: median $(round_time(get_median(set_times))) ms")
            println("  the last member waits: median $(round_time(get_median(totals))) ms, from $(round_time(minimum(totals))) to $(round_time(maximum(totals))) ms")
        end
    end
end

const START_TIME, START_BUSY = time(), read_busy_time()
println("load of the machine at the start: ", read_load(), ", processors of this process: ", readchomp(`nproc`))
measure_moves()
println("  load at the end: ", read_load(), "; busy processors of the machine during the run: ", round((read_busy_time() - START_BUSY) / (time() - START_TIME); digits = 1))
