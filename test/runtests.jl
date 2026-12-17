# Runs the tests, each file in a process of its own:
#
#   julia --project test/runtests.jl                        all files
#   julia --project test/runtests.jl StoreTest BinderTest   two files
#   julia --project test/runtests.jl /tmp/try.jl            a file that is not a part of the tests, with all helpers
#
# `--processes <number>` says how many processes run at the same time, `--limit <number>` how many seconds one file can take, and
# `--memory <number>` how many MB of memory. The exit code is 1 when a file did not pass.

include("Workers.jl")

# The file that takes the longest comes first.
const TEST_FILES = ["ExplanationTest", "QuestionTest", "ProgramRunTest", "WorkersTest", "ManyAgentsTest", "SelfCompileTest", "ProofTest", "CollectTest",
                    "LanguageServerTest", "CodeTest", "LanguageTest", "CheckerTest", "ServerTest", "MergeTest", "BinderTest", "TestRunTest", "PrinterTest",
                    "ReaderComparisonTest", "StoreTest", "CheckedProgramTest", "MutationTest", "NamesTest", "DocumentationTest", "ReaderTest"]

# These tests say which functions an edit compiles. They hold when no function is copied into another.
const FILES_WITHOUT_COPIES = ["BinderTest", "CheckedProgramTest", "CheckerTest", "CodeTest", "CollectTest", "ManyAgentsTest", "MergeTest", "MutationTest",
                              "ProgramRunTest", "ProofTest", "ServerTest", "StoreTest", "TestRunTest"]

issetequal(TEST_FILES, chopsuffix.(filter(endswith("Test.jl"), readdir(@__DIR__)), ".jl")) || error("the list of the test files is not the one of the folder")

const OPTIONS, NAMES = read_options(ARGS, (; processes = find_process_count(), limit = 60, memory = 3000))
const CHOSEN_FILES = isempty(NAMES) ? TEST_FILES : NAMES
for name in CHOSEN_FILES
    name in TEST_FILES || isfile(name) || (println(stderr, "there is no test file $name. The test files are $(join(TEST_FILES, ", "))"); exit(2))
end
const REPORT_FOLDER = mktempdir()

get_report_path(name) = joinpath(REPORT_FOLDER, replace(name, '/' => '_'))

function make_test_job(name)
    path = name in TEST_FILES ? joinpath(@__DIR__, "$name.jl") : name
    command = `$(make_julia_command()) $(joinpath(@__DIR__, "run-test-file.jl")) $path $(get_report_path(name))`
    return Job(name, addenv(command, "GIULIA_SETTINGS" => name in FILES_WITHOUT_COPIES ? "copy limit=0" : nothing))
end

"What a process wrote into the report of its file: the number of checks, or `nothing`, and the test that ran last."
function read_report(name)
    report = isfile(get_report_path(name)) ? read(get_report_path(name), String) : ""
    checks, test = match(r"^checks: (\d+)", report), match(r"^test: (.*)", report)
    return checks === nothing ? nothing : parse(Int, checks[1]), test === nothing ? "" : test[1]
end

const NAME_WIDTH = maximum(textwidth ∘ basename, CHOSEN_FILES) + 2

format_number(number) = replace(string(number), r"(?<=\d)(?=(\d{3})+$)" => ",")

"Print one line for a file that passed. For each other one, print also what it printed."
function show_result((; job, fault, places, output, time))
    checks, test = read_report(job.name)
    text = isempty(fault) ? "$(lpad(format_number(checks), 7)) checks" : fault
    println(rpad(basename(job.name), NAME_WIDTH), rpad(text, 20), lpad(round(time; digits = 1), 6), " s")
    isempty(fault) && return
    checks === nothing && println("  in the test: $test")
    isempty(places) || println("  at: ", join(places, ", "))
    show_output(output)
end

build_package()
const TIME = @elapsed const RESULTS = run_jobs(show_result, make_test_job.(CHOSEN_FILES); process_count = OPTIONS.processes, time_limit = OPTIONS.limit,
                                               memory_limit = OPTIONS.memory * 2^20)
const FAULT_COUNT = count(result -> !isempty(result.fault), RESULTS)
const CHECK_COUNT = sum(result -> something(first(read_report(result.job.name)), 0), RESULTS)
println(FAULT_COUNT == 0 ? "$(length(RESULTS)) files passed" : "$FAULT_COUNT of $(length(RESULTS)) files did not pass", ", ", format_number(CHECK_COUNT), " checks, ",
        round(TIME; digits = 1), " s")
exit(FAULT_COUNT == 0 ? 0 : 1)
