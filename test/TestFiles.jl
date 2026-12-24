# The test files, and the process that runs one of them.

# The files start in this order: the one that takes the longest with 8 processes comes first, so that no long file starts near the end of a
# run. A new file takes the place of its time.
const TEST_FILES = ["CloneTest", "LanguageTest", "TestProgramTest", "NewServerTest", "WorkersTest", "InstanceCommandTest", "BinderTest",
                    "SelfCompileTest", "TaskTest", "RandomTest", "FileTest", "TestFolderTest", "TestInputTest", "TaskLibraryTest", "ClosureTest", "StructCheckTest", "TupleTest", "NamedTupleTest", "OpenTupleTest", "ExceptionFieldTest", "TypeParameterTest", "InstanceTest", "QuestionTest", "ProofTest", "KeptAnswerTest", "LanguageServerTest", "LanguageProgramTest", "FaultsTest", "FieldNameTest", "FieldNameServerTest", "OpenFieldTest", "OpenOperationTest", "HashTest", "IterateTest", "TypeParameterFormTest", "ProgramRunTest", "StopTest", "TypeParameterServerTest", "CodeTest",
                    "MergeTest", "BuildTest", "PrintTest", "WriteTest", "ShowTest", "TextOrderTest", "ShowErrorTest", "OwnPrintTest", "OwnComparisonTest", "SmallFormTest", "ManyAgentsTest", "CollectTest", "ExplanationTest", "ProfileTest",
                    "ReaderProgramTest", "MeasureProgramTest", "InstanceComparisonTest", "ReaderComparisonTest", "PrinterTest", "CheckedProgramTest", "LoadTest", "GitBranchTest", "BranchRuleTest",
                    "HolderTest", "TestRunTest", "ServerTest", "WholeTextTest", "QueryTest", "SmallMergeTest", "SavedOriginsTest", "StoreFormTest", "ScopedValueTest", "StoreTest", "CheckerTest", "MutationTest", "SeedTest",
                    "SaveTest", "CloneErrorTest", "OperationServerTest", "ScopedValueServerTest", "NumberTextTest", "LibraryTest", "MemoryKindTest", "LibraryFunctionTest", "StructFunctionTest", "ShortFormTest", "ValueTypeTest", "SignTest", "ArrayLibraryTest", "WaitingCallsTest", "WindowTest", "QueueTest", "MeasureTableTest", "LandTest", "RequestTest", "DocumentationTest", "ReaderTest", "NamesTest"]

# These tests say which functions an edit compiles. They hold when no function is copied into another.
const FILES_WITHOUT_COPIES = ["BinderTest", "CheckedProgramTest", "CheckerTest", "CodeTest", "CollectTest", "ManyAgentsTest", "MergeTest", "MutationTest",
                              "ProgramRunTest", "ProofTest", "ServerTest", "StoreTest", "TestRunTest"]

# A run without a name and without a part leaves these files to GitHub, which runs all files at each land. They cost much, and most of them test a part
# that few branches change. The testing guide says which branch runs one of them by its name before its land.
const FILES_ONLY_ON_GITHUB = ["CloneTest", "TestProgramTest", "ReaderProgramTest", "LanguageProgramTest", "BuildTest", "ProfileTest", "ProofTest", "KeptAnswerTest", "CollectTest",
                              "ManyAgentsTest", "InstanceComparisonTest", "ReaderComparisonTest", "CheckedProgramTest", "FaultsTest"]
const LOCAL_FILES = setdiff(TEST_FILES, FILES_ONLY_ON_GITHUB)

# The files that can use more memory than the others, in MB. The files that hold the program of the whole compiler have 4,500 MB, because this program grows with the
# compiler: it needs about 1,900 MB with 2,748 functions. The summaries of `SelfCompileTest` need 850 MB more and its two edits 350 MB, and a round of
# `KeptAnswerTest` needs up to 1,100 MB more. The rest is the memory of Julia. The peaks are about 3,500 MB and 4,000 MB.
const MEMORY_OF_FILES = Dict("KeptAnswerTest" => 4500, "SelfCompileTest" => 4500)

issetequal(TEST_FILES, chopsuffix.(filter(endswith("Test.jl"), readdir(@__DIR__)), ".jl")) || error("the list of the test files is not the one of the folder")

# The instructions in user mode that all `LOCAL_FILES` can use: 60 s with 8 free cores, as decision 2 of the plan of the short tests says. Only
# the owner changes it. The count holds for the processor and the versions of Julia and of LLVM of the machine that measured it, an AMD Ryzen
# AI Max+ 395, and a change of one of them measures the budget again.
const BUDGET = 3_300 * 10^9
# One file can use this share of the budget. From the second share on, a run of all files says that the budget is nearly full.
const FILE_SHARE, FULL_SHARE = 0.13, 0.9
const LARGEST_COUNT = 5

"The share of the budget that a count of instructions is, for example `8.1 %`."
format_share(instructions) = "$(round(100 * instructions / BUDGET; digits = 1)) %"

"""
What a run says about the budget: the share of the budget that the `LOCAL_FILES` used, or `nothing` when this machine can not count, the lines to
print, and whether these files are over the budget. A budget that is nearly full or over names the files with the largest cost. A run that also has the
files of GitHub has a line with the share of all files.
"""
function describe_budget(results)
    any(result -> result.instructions === nothing, results) &&
        return (; share = nothing, lines = ["this machine can not count instructions, so the command checks no budget"], is_over = false)
    local_results = filter(result -> !(result.job.name in FILES_ONLY_ON_GITHUB), results)
    count_all(results) = sum(result -> result.instructions, results)
    total = count_all(local_results)
    largest = first(sort(local_results; by = result -> result.instructions, rev = true), LARGEST_COUNT)
    names = join(("$(basename(result.job.name)) $(format_share(result.instructions))" for result in largest), ", ")
    is_over = total > BUDGET
    lines = is_over ? ["the test files are over the budget. The files with the largest cost: $names"] :
            total > FULL_SHARE * BUDGET ? ["the budget is nearly full. The files with the largest cost: $names"] : String[]
    length(local_results) < length(results) && push!(lines, "with the files that only GitHub runs: $(format_share(count_all(results))) of the budget")
    return (; share = format_share(total), lines, is_over)
end

"Stop the command when a name is no test file and no path of a file."
function check_names(names)
    for name in names
        name in TEST_FILES || isfile(name) || (println(stderr, "there is no test file $name. The test files are $(join(TEST_FILES, ", "))"); exit(2))
    end
end

"""
The files of a part, such as `2/3` for the second of three parts. Of three parts, each one takes each third file, so all of them get some of the long files,
which come first. Stop the command when the text is no part, or when the part has no file.
"""
function select_part(files, text)
    found = match(r"^(\d+)/(\d+)$", text)
    number, count = found === nothing ? (0, 1) : parse.(Int, (found[1], found[2]))
    1 <= number <= min(count, length(files)) || (println(stderr, "there is no part $text of $(length(files)) files. A part is a text such as 2/3"); exit(2))
    return files[number:count:end]
end

"""
The files that the test command runs: the named files, or all of them, and of these the ones of the part. Without a name and a part, it is `LOCAL_FILES`,
because an agent waits for this run.
"""
function choose_files(names, part)
    isempty(part) && return isempty(names) ? LOCAL_FILES : names
    return select_part(isempty(names) ? TEST_FILES : names, part)
end

"The path of a test file, or of a file that is not a part of the tests."
get_test_path(name, folder = @__DIR__) = name in TEST_FILES ? joinpath(folder, "$name.jl") : name

"Whether a file loads a helper file, also through other helper files."
function loads_helper(path, helper, seen = Set{String}())
    isfile(path) || return false
    names = (name[1] for call in eachmatch(r"load_helpers\(([^)]*)\)", read(path, String)) for name in eachmatch(r"\"(\w+)\"", call[1]))
    return any(names) do name
        name in seen && return false
        push!(seen, name)
        return name == helper || loads_helper(joinpath(@__DIR__, "$name.jl"), helper, seen)
    end
end

"""
Build the server in a process of its own, and show the time and the cost of the build, which belong to no test file. Return the path of the server, or
`nothing` when it has no build. Then each file that needs the server builds it and shows the error.
"""
function build_test_server()
    folder = joinpath(dirname(@__DIR__), "build")
    (; fault, output, time, instructions) =
        run_job(Job("the server", `$(make_julia_command()) --threads=$(find_process_count()) $(joinpath(dirname(@__DIR__), "server", "build.jl")) $folder`);
                time_limit = 180, memory_limit = 6 * 2^30)
    println("the server: ", isempty(fault) ? "" : "$fault, ", round(time; digits = 1), " s", instructions === nothing ? "" : ", $(format_share(instructions)) beside the budget")
    isempty(fault) && return joinpath(folder, "giulia")
    show_output(output)
    return nothing
end

"""
The job that runs a test file. `project` is the folder of Giulia, or of a copy of it, and `arguments` are those of `run-test-file.jl` after the path. `server`
is the path of the server of this project, or `nothing` when the file builds it.
"""
function make_test_job(name, arguments...; project = dirname(@__DIR__), server = nothing)
    folder = joinpath(project, "test")
    command = `$(make_julia_command(project)) $(joinpath(folder, "run-test-file.jl")) $(get_test_path(name, folder)) $arguments`
    return Job(name, addenv(command, "GIULIA_SETTINGS" => name in FILES_WITHOUT_COPIES ? "copy limit=0" : nothing, "GIULIA_TEST_SERVER" => server);
               own_memory = get(MEMORY_OF_FILES, name, 0) * 2^20)
end
