# Runs the tests, each file in a process of its own:
#
#   julia --project test/runtests.jl                        all files without those that only GitHub runs
#   julia --project test/runtests.jl --part 1/1             all files
#   julia --project test/runtests.jl StoreTest BinderTest   two files
#   julia --project test/runtests.jl /tmp/try.jl            a file that is not a part of the tests, with all helpers
#
# `--processes <number>` says how many processes run at the same time, `--limit <number>` how many seconds one file can take, and
# `--memory <number>` how many MB of memory. `--part 2/3` runs the second of three parts of all files, so that three machines can share them. `INSTRUCTION_LIMIT` in
# `TestFiles.jl` is the limit of the instructions of a file. Each file shows its share of this limit, and the last line shows the instructions of all files, which
# have no limit together. `--results <file>` adds a line for each file that passed: its name, the part `1/1`, and its seconds. The exit code is 1 when a file did not pass.

include("Workers.jl")
include("TestFiles.jl")

# When all files run, each process needs about 2 GB. A job with 14 GB of memory then has 6 processes.
const OPTIONS, NAMES = read_options(ARGS, (; processes = find_process_count(2 * 2^30), limit = 180, memory = 3500, part = "", results = ""))
check_names(NAMES)
const CHOSEN_FILES = choose_files(NAMES, OPTIONS.part)
# The files with the prepared store are in one part, so some files can give fewer parts than a job expects.
isempty(CHOSEN_FILES) && (println("this part has no file"); exit(0))
const REPORT_FOLDER = make_process_folder()

get_report_path(name) = joinpath(REPORT_FOLDER, replace(name, '/' => '_'))

"What a process wrote into the report of its file: the number of checks, or `nothing`, and the test that ran last."
function read_report(name)
    report = isfile(get_report_path(name)) ? read(get_report_path(name), String) : ""
    checks, test = match(r"^checks: (\d+)", report), match(r"^test: (.*)", report)
    return checks === nothing ? nothing : parse(Int, checks[1]), test === nothing ? "" : test[1]
end

"Write a file that passed into the file of `--results`. When the prepared store is over its limit, no file that uses it has passed."
function write_result((; job, fault, time))
    is_green = isempty(fault) && (IS_STORE_WITHIN_LIMIT || !uses_prepared_store(job.name))
    is_green && open(file -> println(file, job.name, "\t1/1\t", round(time; digits = 1)), OPTIONS.results, "a")
end

const NAME_WIDTH = maximum(textwidth ∘ basename, CHOSEN_FILES) + 2

"Print one line for a file that passed, why it ran more than one time, and the tests that it skipped. For each other one, print also what it printed."
function show_result((; job, fault, places, output, time, instructions, old_faults))
    isempty(OPTIONS.results) || write_result((; job, fault, time))
    checks, test = read_report(job.name)
    text = isempty(fault) ? "$(lpad(format_number(checks), 7)) checks" : fault
    share = instructions === nothing ? "" : lpad(format_share(job.name, instructions), 20)
    println(rpad(basename(job.name), NAME_WIDTH), rpad(text, 20), lpad(round(time; digits = 1), 6), " s", share)
    foreach(((number, old_fault),) -> println("  the file ran again, because the try $number $old_fault"), enumerate(old_faults))
    isempty(fault) && return foreach(println, filter(startswith(SKIP_MARK), split(output, '\n')))
    checks === nothing && println("  in the test: $test")
    isempty(places) || println("  at: ", join(places, ", "))
    show_output(output)
end

build_package()
# A build of the server takes most of the memory that a file can use, so no file makes it.
const SERVER = any(name -> loads_helper(get_test_path(name), "NewServerUse"), CHOSEN_FILES) ? build_test_server() : nothing
const IS_STORE_WITHIN_LIMIT = !any(uses_prepared_store, CHOSEN_FILES) || prepare_test_store(SERVER; time_limit = max(180, OPTIONS.limit))
any(uses_merge_store, CHOSEN_FILES) && prepare_merge_store(SERVER; time_limit = max(180, OPTIONS.limit))
const TIME = @elapsed const RESULTS = run_jobs(show_result, [make_test_job(name, get_report_path(name); server = SERVER) for name in CHOSEN_FILES]; process_count = OPTIONS.processes, time_limit = OPTIONS.limit,
                                               memory_limit = OPTIONS.memory * 2^20, instruction_limit = INSTRUCTION_LIMIT)
const FAULT_COUNT = count(result -> !isempty(result.fault), RESULTS)
const CHECK_COUNT = sum(result -> something(first(read_report(result.job.name)), 0), RESULTS)
println(FAULT_COUNT == 0 ? "$(length(RESULTS)) files passed" : "$FAULT_COUNT of $(length(RESULTS)) files did not pass", ", ", format_number(CHECK_COUNT), " checks, ",
        round(TIME; digits = 1), " s", describe_sum(RESULTS))
any(result -> result.instructions === nothing, RESULTS) && println("this machine can not count instructions, so no file has a limit for them")
IS_STORE_WITHIN_LIMIT || println("the store with the server did not pass: it is over the limit of $(format_instructions(STORE_INSTRUCTION_LIMIT))")
CHOSEN_FILES == LOCAL_FILES && println("GitHub runs $(join(setdiff(FILES_ONLY_ON_GITHUB, ADVERSARIAL_FILES), ", ")) and the files of test/adversarial at each land, and this run did not. `--part 1/1` runs all files")
exit(FAULT_COUNT == 0 && IS_STORE_WITHIN_LIMIT ? 0 : 1)
