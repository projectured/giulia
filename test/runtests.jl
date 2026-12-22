# Runs the tests, each file in a process of its own:
#
#   julia --project test/runtests.jl                        all files
#   julia --project test/runtests.jl StoreTest BinderTest   two files
#   julia --project test/runtests.jl /tmp/try.jl            a file that is not a part of the tests, with all helpers
#
# `--processes <number>` says how many processes run at the same time, `--limit <number>` how many seconds one file can take, and
# `--memory <number>` how many MB of memory. The exit code is 1 when a file did not pass.

include("Workers.jl")
include("TestFiles.jl")

const OPTIONS, NAMES = read_options(ARGS, (; processes = find_process_count(), limit = 60, memory = 3500))
const CHOSEN_FILES = isempty(NAMES) ? TEST_FILES : NAMES
check_names(CHOSEN_FILES)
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
function show_result((; job, fault, places, output, time))
    checks, test = read_report(job.name)
    text = isempty(fault) ? "$(lpad(format_number(checks), 7)) checks" : fault
    println(rpad(basename(job.name), NAME_WIDTH), rpad(text, 20), lpad(round(time; digits = 1), 6), " s")
    isempty(fault) && return foreach(println, filter(startswith(SKIP_MARK), split(output, '\n')))
    checks === nothing && println("  in the test: $test")
    isempty(places) || println("  at: ", join(places, ", "))
    show_output(output)
end

build_package()
const TIME = @elapsed const RESULTS = run_jobs(show_result, [make_test_job(name, get_report_path(name)) for name in CHOSEN_FILES]; process_count = OPTIONS.processes, time_limit = OPTIONS.limit,
                                               memory_limit = OPTIONS.memory * 2^20)
const FAULT_COUNT = count(result -> !isempty(result.fault), RESULTS)
const CHECK_COUNT = sum(result -> something(first(read_report(result.job.name)), 0), RESULTS)
println(FAULT_COUNT == 0 ? "$(length(RESULTS)) files passed" : "$FAULT_COUNT of $(length(RESULTS)) files did not pass", ", ", format_number(CHECK_COUNT), " checks, ",
        round(TIME; digits = 1), " s")
exit(FAULT_COUNT == 0 ? 0 : 1)
