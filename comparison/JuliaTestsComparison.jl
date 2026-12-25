# The tests of Julia for the language: which share of their checks passes in Giulia with the text that Julia has, and what stops the others. The plan
# the-tests-of-julia-measure-the-language.md has the rules. `cut-tests.jl` makes a program of each check and runs it in stock Julia, and this file gives the program to Giulia.

using SHA: sha1

foreach(name -> include("julia-tests/$name.jl"), ("TestRow", "TestLists", "TestReason", "TestReport"))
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

"Give each program of the rows to Giulia. A check can end at its time limit on a busy machine, so one that differs gets a second try alone."
function ask_giulia_about!(rows)
    asked = filter(row -> !isempty(row.program), rows)
    asyncmap(((number, row),) -> ask_giulia!(row, number), collect(enumerate(asked)); ntasks = TASK_COUNT)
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

"The keys of the rows: the file, and the hash of the program or of the check. So a check that moves in its file keeps its key."
function make_keys(rows)
    counts = Dict{String,Int}()
    return map(rows) do row
        key = string(row.file, "-", first(bytes2hex(sha1(isempty(row.program) ? row.check : row.program)), 12))
        counts[key] = get(counts, key, 0) + 1
        counts[key] == 1 ? key : string(key, "-", counts[key])
    end
end

"""
Measure the tests of the language, and write the report and the record into a folder. `only` names one file or one check, as `core` or `core:3153`, and the
output then has each row of it.
"""
function compare_julia_tests(folder, only)
    with_time(get_server, "the start of the server")
    with_time(load_library, "the library")
    with_time(check_known_tests, "the file with known answers")
    name, line = only === nothing ? (nothing, nothing) : (split(only, ':')..., nothing)
    names = name === nothing ? LANGUAGE_FILES : [name]
    parts = with_time(() -> asyncmap(name -> cut_tests(joinpath(TEST_FOLDER, "$name.jl"), line), names; ntasks = TASK_COUNT), "the checks in stock Julia")
    rows = with_time(() -> ask_giulia_about!(reduce(vcat, parts)), "the checks in Giulia")
    mkpath(folder)
    commit = readchomp(`git -C $ROOT_FOLDER rev-parse --short HEAD`)
    open(output -> print_report(output, rows, commit), joinpath(folder, "report.md"), "w")
    write_rows(joinpath(folder, "record.tsv"), rows, make_keys(rows))
    println("the report: ", joinpath(folder, "report.md"))
    line === nothing || foreach(row -> println(row.program, "\n", row.class, " ", row.reason, "\n", row.result, " ", row.message), rows)
    for row in rows
        row.class == "counts" && row.result == "differs" && find_known_difference(row) === nothing || continue
        println(write_place(row), " differs: ", row.check, "\n  ", row.message, "\nrepeat: julia --project=comparison comparison/compare.jl julia-tests --only ", row.file, ":", row.line)
        @test row.result != "differs"
    end
    only === nothing && check_lists(rows)
end

"Each entry of the lists is about a check of today, and each plan has its file."
function check_lists(rows)
    has_file(name) = any(folder -> isfile(joinpath(ROOT_FOLDER, "plan", folder, "$name.md")), ("pending", "done"))
    @test filter(!has_file, collect(values(PLAN_FILES))) == []
    @test filter(((_, plan),) -> !isempty(plan) && !any(name -> startswith(plan, name), keys(PLAN_FILES)), PLANS) == []
    has_check(entry, is_wanted) = any(row -> row.file == entry.file && row.check == entry.check && is_wanted(row), rows)
    @test filter(entry -> !has_check(entry, row -> row.class == "implementation"), IMPLEMENTATION_CHECKS) == []
    @test filter(entry -> !has_check(entry, row -> row.result == "differs"), KNOWN_DIFFERENCES) == []
end
