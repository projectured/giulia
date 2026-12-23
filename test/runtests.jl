# Runs the tests, each file in a process of its own:
#
#   julia --project test/runtests.jl                        all files without those that only GitHub runs
#   julia --project test/runtests.jl --part 1/1             all files
#   julia --project test/runtests.jl StoreTest BinderTest   two files
#   julia --project test/runtests.jl /tmp/try.jl            a file that is not a part of the tests, with all helpers
#
# `--processes <number>` says how many processes run at the same time, `--limit <number>` how many seconds one file can take, and
# `--memory <number>` how many MB of memory. `--part 2/3` runs the second of three parts of all files, so that three machines can share them. Each file shows the
# share of the budget of `TestFiles.jl` that its instructions used, and a file can use `FILE_SHARE` of it. A run that has all `LOCAL_FILES` also shows
# their sum. The exit code is 1 when a file did not pass, or when this sum is over the budget.

include("Workers.jl")
include("TestFiles.jl")

const OPTIONS, NAMES = read_options(ARGS, (; processes = find_process_count(), limit = 180, memory = 3500, part = ""))
check_names(NAMES)
const CHOSEN_FILES = choose_files(NAMES, OPTIONS.part)
const REPORT_FOLDER = mktempdir()

get_report_path(name) = joinpath(REPORT_FOLDER, replace(name, '/' => '_'))

"What a process wrote into the report of its file: the number of checks, or `nothing`, and the test that ran last."
function read_report(name)
    report = isfile(get_report_path(name)) ? read(get_report_path(name), String) : ""
    checks, test = match(r"^checks: (\d+)", report), match(r"^test: (.*)", report)
    return checks === nothing ? nothing : parse(Int, checks[1]), test === nothing ? "" : test[1]
end

const NAME_WIDTH = maximum(textwidth ∘ basename, CHOSEN_FILES) + 2

format_number(number) = replace(string(number), r"(?<=\d)(?=(\d{3})+$)" => ",")

"Print one line for a file that passed, and the tests that it skipped. For each other one, print also what it printed."
function show_result((; job, fault, places, output, time, instructions))
    checks, test = read_report(job.name)
    text = isempty(fault) ? "$(lpad(format_number(checks), 7)) checks" : fault
    share = instructions === nothing ? "" : lpad(format_share(instructions), 9)
    println(rpad(basename(job.name), NAME_WIDTH), rpad(text, 20), lpad(round(time; digits = 1), 6), " s", share)
    isempty(fault) && return foreach(println, filter(startswith(SKIP_MARK), split(output, '\n')))
    checks === nothing && println("  in the test: $test")
    isempty(places) || println("  at: ", join(places, ", "))
    show_output(output)
end

build_package()
# A build of the server takes most of the memory that a file can use, so no file makes it.
const SERVER = any(name -> loads_helper(get_test_path(name), "NewServerUse"), CHOSEN_FILES) ? build_test_server() : nothing
const TIME = @elapsed const RESULTS = run_jobs(show_result, [make_test_job(name, get_report_path(name); server = SERVER) for name in CHOSEN_FILES]; process_count = OPTIONS.processes, time_limit = OPTIONS.limit,
                                               memory_limit = OPTIONS.memory * 2^20, instruction_limit = round(Int, FILE_SHARE * BUDGET))
const FAULT_COUNT = count(result -> !isempty(result.fault), RESULTS)
const CHECK_COUNT = sum(result -> something(first(read_report(result.job.name)), 0), RESULTS)
const BUDGET_STATE = LOCAL_FILES ⊆ CHOSEN_FILES ? describe_budget(RESULTS) : (; share = nothing, lines = String[], is_over = false)
println(FAULT_COUNT == 0 ? "$(length(RESULTS)) files passed" : "$FAULT_COUNT of $(length(RESULTS)) files did not pass", ", ", format_number(CHECK_COUNT), " checks, ",
        round(TIME; digits = 1), " s", BUDGET_STATE.share === nothing ? "" : ", $(BUDGET_STATE.share) of the budget")
foreach(println, BUDGET_STATE.lines)
CHOSEN_FILES == LOCAL_FILES && println("GitHub runs $(join(FILES_ONLY_ON_GITHUB, ", ", " and ")) at each land, and this run did not. `--part 1/1` runs all files")
exit(FAULT_COUNT == 0 && !BUDGET_STATE.is_over ? 0 : 1)
