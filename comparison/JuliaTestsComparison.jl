# The tests of Julia for the language: which share of their checks passes in Giulia with the text that Julia has, and what stops the others. The plan
# the-tests-of-julia-measure-the-language.md has the rules. `cut-tests.jl` makes a program of each check and runs it in stock Julia, and this file gives the program to Giulia.

using Dates: Date, UTC, now
using SHA: sha1

foreach(name -> include("julia-tests/$name.jl"), ("TestRow", "TestLists", "TestReason", "TestRecord", "TestReport"))
load_test_definitions("InstanceUse", "read_json_value")

const TEST_FOLDER = joinpath(Sys.BINDIR, Base.DATAROOTDIR, "julia", "test")
const KNOWN_TESTS = joinpath(@__DIR__, "julia-tests", "KnownTests.jl")
const TASK_COUNT = min(Sys.EFFECTIVE_CPU_THREADS, 4)

"The seconds that the process for one test file can take. The largest file, `core.jl`, needs about 30 s."
const CUT_LIMIT = 600

# ── stock Julia ─────────────────────────────────────────────────────────────

"The rows of a test file, or of its check in one line, from a process of stock Julia."
function cut_tests(path, line = nothing)
    output = joinpath(WORK_FOLDER, string(first(splitext(basename(path))), ".tsv"))
    tool = joinpath(@__DIR__, "julia-tests", "cut-tests.jl")
    arguments = line === nothing ? String[] : [string(line)]
    process = run(ignorestatus(`timeout $CUT_LIMIT $(Base.julia_cmd()) --startup-file=no $tool $path $output $arguments`))
    success(process) || error("the checks of $path are not cut: the process ended with the code $(process.exitcode) at line $(read("$output.current", String))")
    return read_rows(output)
end

# ── Giulia ──────────────────────────────────────────────────────────────────

"Give the program of a check to Giulia, and write into the row what Giulia did with it: `passes`, `refused` or `differs`."
function ask_giulia!(row::TestRow, number)
    branch = "check-$number"
    program = read_program_number(send_command("branch", branch, "library"))
    row.result = row.message = ""
    _, text = send_request("set", branch, "--from", program, "--all"; input = row.program)
    send_command("delete-branch", branch)
    answer = first(read_json_value(text))
    if !(answer isa Dict) || !haskey(answer, "tests")
        row.result, row.message = "refused", answer isa Dict && haskey(answer, "errors") ? join_messages(answer["errors"]) : first(text, 300)
    elseif !isempty(answer["errors"])
        row.result, row.message = "refused", join_messages(answer["errors"])
    elseif isempty(answer["tests"]["problems"])
        # a function of the file such as `test_old()` is a test of Giulia too
        row.result, row.message = answer["tests"]["passed"] > 0 ? ("passes", "") : ("refused", "the test does not run")
    else
        problem = first(answer["tests"]["problems"])
        row.result, row.message = "differs", strip(string(problem["outcome"], ": ", get(problem, "exception", ""), " ", get(problem, "reason", "")), [':', ' '])
    end
    return row
end

join_messages(errors) = join(unique(String[entry["message"] for entry in errors]), MESSAGE_END)

"""
Give each program of the rows to Giulia. A check can end at its time limit on a busy machine, so one that differs gets a second try alone. A row that is not asked before `end_time` keeps an empty
result.
"""
function ask_giulia_about!(rows, end_time = Inf)
    asked = filter(row -> !isempty(row.program), rows)
    asyncmap(((number, row),) -> time() < end_time && ask_giulia!(row, number), collect(enumerate(asked)); ntasks = TASK_COUNT)
    foreach(row -> row.result == "differs" && ask_giulia!(row, 0), asked)
    return rows
end

"The library in a branch of its own. Each check starts from it."
const load_library = OncePerProcess{Nothing}() do
    send_command("load", joinpath(ROOT_FOLDER, "library"), "library")
    return nothing
end

# ── the run ─────────────────────────────────────────────────────────────────

"Do a step of the run, and print how many seconds it needed."
function with_time(action, name)
    start = time()
    value = action()
    println(name, ": ", round(Int, time() - start), " s")
    return value
end

"The tool finds for each check of the file with known answers what the comment behind the check says."
function check_known_tests()
    lines = readlines(KNOWN_TESTS)
    rows = ask_giulia_about!(cut_tests(KNOWN_TESTS))
    @test length(rows) == count(contains(r"^\s*@test(_\w+)? "), lines)
    for row in rows
        expected = last(split(lines[row.line], "# "))
        @test (row.check, row.class == "counts" ? row.result : row.class) == (row.check, expected)
    end
    @test all(row -> contains(row.program, "srand"), filter(row -> contains(row.check, "rand"), rows))
end

"""
Measure the tests of the language, and write the report and the record into a folder. `only` names one file or one check, as `core` or `core:3153`, and the
output then has each row of it. `night` is the date of the run of a night, and `before` the folder with the record of the night before. A run whose `time_limit` ends first writes no record.
"""
function compare_julia_tests(folder, only; night = nothing, before = nothing, time_limit = nothing)
    end_time = time() + something(time_limit, Inf)
    with_time(get_server, "the start of the server")
    with_time(load_library, "the library")
    with_time(check_known_tests, "the file with known answers")
    name, line = only === nothing ? (nothing, nothing) : (split(only, ':')..., nothing)
    names = name === nothing ? LANGUAGE_FILES : [name]
    parts = with_time(() -> asyncmap(name -> cut_tests(joinpath(TEST_FOLDER, "$name.jl"), line), names; ntasks = TASK_COUNT), "the checks in stock Julia")
    rows = with_time(() -> ask_giulia_about!(reduce(vcat, parts), end_time), "the checks in Giulia")
    unasked = count(row -> !isempty(row.program) && isempty(row.result), rows)
    if unasked > 0
        println("the time of $time_limit s ended before $unasked checks, so this run has no report and no record")
        @test unasked == 0
        return
    end
    mkpath(folder)
    commit = readchomp(`git -C $ROOT_FOLDER rev-parse --short HEAD`)
    date, record = something(night, string(Date(now(UTC)))), before === nothing ? nothing : read_night(before)
    change = record === nothing || only !== nothing ? nothing : compare_with_night(record, rows, date)
    open(output -> print_report(output, rows, commit, change), joinpath(folder, "report.md"), "w")
    only === nothing && write_night(folder, rows, string(VERSION), date, change === nothing ? Dict{String,String}() : change.lost)
    println("the report: ", joinpath(folder, "report.md"))
    line === nothing || foreach(row -> println(row.program, "\n", row.class, " ", row.reason, "\n", row.result, " ", row.message), rows)
    for row in rows
        row.class == "counts" && row.result == "differs" && find_known_difference(row) === nothing || continue
        println(write_place(row), " differs: ", row.check, "\n  ", row.message, "\n", write_repeat(row))
        @test row.result != "differs"
    end
    change === nothing || check_change(change)
    only === nothing && check_lists(rows, night !== nothing)
end

"The checks that passed in the night before make this one red when Giulia refuses them now, or when they have no row now."
function check_change(change)
    print_row(row, text) = println(write_place(row), " passed on ", change.before.date, text, row.check, "\n", write_repeat(row))
    refused, missing_rows = list_refused_rows(change), list_missing_rows(change, string(VERSION))
    foreach(row -> print_row(row, ", and is refused now: $(row.message): "), refused)
    foreach(row -> print_row(row, ", and has no row now: "), missing_rows)
    @test isempty(refused) && isempty(missing_rows)
end

write_repeat(row) = string("repeat: julia --project=comparison comparison/compare.jl julia-tests --only ", row.file, ":", row.line)

"Each entry of the lists is about a check of today, and each plan has its file. In a night, an entry that no check needs is no fault: its repair can land on each day."
function check_lists(rows, is_night)
    has_file(name) = any(folder -> isfile(joinpath(ROOT_FOLDER, "plan", folder, "$name.md")), ("pending", "done"))
    @test filter(!has_file, collect(values(PLAN_FILES))) == []
    @test filter(((_, plan),) -> !isempty(plan) && !any(name -> startswith(plan, name), keys(PLAN_FILES)), PLANS) == []
    has_check(entry, is_wanted) = any(row -> row.file == entry.file && row.check == entry.check && is_wanted(row), rows)
    unused = [filter(entry -> !has_check(entry, row -> row.class == "implementation"), IMPLEMENTATION_CHECKS); filter(entry -> !has_check(entry, row -> row.result == "differs"), KNOWN_DIFFERENCES)]
    foreach(entry -> println("no check needs this entry of TestLists.jl: ", entry.file, " ", entry.check), unused)
    is_night || @test unused == []
end
