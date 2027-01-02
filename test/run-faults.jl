# Puts one fault after the other into the code, runs some test files with each of them, and shows the faults that no test found:
#
#   julia --project test/run-faults.jl random 200 --in Binder,Edit -- BinderTest StoreTest    200 random faults in two files of `compiler/`
#   julia --project test/run-faults.jl random --only 17,93 --in Binder,Edit -- BinderTest     two of them again
#   julia --project test/run-faults.jl random 200 --in Reader -- TestProgramTest              the tests in Giulia
#   julia --project test/run-faults.jl listed faults.txt -- TestRunTest                       the faults of a file
#   julia --project test/run-faults.jl report 30                                              30 random faults in each part of the compiler
#   julia --project test/run-faults.jl report 30 --time 2700                                  as many of them as the tests end in 2,700 s
#
# A random fault is another word, another number or a line less in a function of the compiler. Its number is its seed, and the first one is
# `--seed <number>`. Without `--in`, the faults are in all files of `compiler/`. A process of the tests gets the machine code of the fault, so
# nothing is built. A server that a test starts as a process of its own has no fault. The end of the run says how many of the found faults end at a
# broken condition of the compiler, and where this condition is: in the function with the fault, in one that calls it, or in one that it calls.
#
# `TestProgramTest` gets a random fault in another way, because its tests run in a server. A server without the fault holds two branches: the compiler with its
# tests, and the server. The fault is an edit of each one. First the tests of the first branch run with the fault. When they do not find it, the second branch
# gives a server that has the fault, and this server runs the tests of the language.
#
# The file of the listed faults has the path of a source, the old text after `- ` and the new text after `+ `, and an empty line between
# two faults:
#
#   src/Store.jl
#   -     isempty(rows) && return nothing
#   +     return nothing
#
# Each of them gets a copy of the project, which is built, so a fault can be in each source and also in the C program. A copy without a fault gives the
# limits of the test files, because a test file can build the server in a copy, and this needs much more memory than in the project.
#
# A report takes the parts of the compiler and their test files from `COMPILER_PARTS`. It has the form of Markdown, and a fault that no test found does
# not change its exit code, because some faults change nothing that a program can see.
#
# `--processes <number>` says how many processes run at the same time at most, `--limit <number>` how many seconds a test file can take at most, and
# `--memory <number>` how many MB of memory. With a fault, a file can take five times as long as without one and 10 s more, and two times the memory and
# 200 MB more. `--time <number>` says after how many seconds the command starts no other fault, and the faults that run then have no result. Each part of
# a report gets the same share of the time that is left, and the report names the parts that the time left without a result. The seed says which part comes
# first, so another part has the least time in each night. The exit code is 1 when a fault was missed, but not for a report. It is also 1 when no fault has a
# result.

include("Workers.jl")
include("TestFiles.jl")
include("Setup.jl")

"""
A fault, with its number in the answer, its place, and the lines that it changes. `prepare` makes the project that has it and gives its folder, and
`code_path` has the machine code that the process of a test loads. `slot` and `text` are the changed function of the compiler, or empty for a fault of a list.
"""
struct Fault
    number::Int
    place::String
    slot::String
    text::String
    old_lines::Vector{String}
    new_lines::Vector{String}
    prepare::Function
    code_path::String
end

const START_TIME = time()
const FOLDER = make_process_folder()
const PROJECT = dirname(@__DIR__)

# Random faults in the functions of the compiler.

"""
The machine code of each function that another text of the function `name` changes. Or `nothing` when the compiler does not accept the text, when
the function gives another type, when the code stays the same, or when LLVM makes a table of addresses for the code, which no block can hold.
"""
function compile_fault(name, text)
    reading = Compiler.read_definitions(text, COMPILER_PROGRAM.names)
    number = Compiler.get_number!(COMPILER_PROGRAM.names, name)
    isempty(reading.error_lines) && [definition.slot for definition in reading.definitions] == [number] || return nothing
    read_answer() = Compiler.read_function_answer(COMPILER_PROGRAM, get_answer(COMPILER_PROGRAM, Compiler.ASK_FUNCTION, name))
    (; result_type) = read_answer()
    set_function_text!(COMPILER_PROGRAM, name, text)
    answer, blocks = read_answer(), Pair{Int,Vector{UInt8}}[]
    if isempty(answer.error_nodes) && isempty(answer.obstacles) && answer.result_type == result_type
        try
            update_parts!((index, llvm_text) -> push!(blocks, index => make_block(llvm_text)))
        catch exception
            exception isa Giulia.CodeBlockException || rethrow()
            empty!(blocks)
        end
    end
    set_function_text!(COMPILER_PROGRAM, name, get_part_text(name))
    update_parts!((_, _) -> nothing)
    return isempty(blocks) ? nothing : blocks
end

"The fault that a seed gives in one of some functions."
function make_random_fault(seed, names)
    random = MersenneTwister(seed)
    while true
        name = rand(random, names)
        text = get_part_text(name)
        fault_text = make_fault(random, text)
        blocks = compile_fault(name, fault_text)
        blocks === nothing && continue
        path = joinpath(FOLDER, "fault-$seed")
        open(file -> foreach(((index, block),) -> write(file, index, length(block), block), blocks), path, "w")
        old_lines, new_lines = split(text, '\n'), split(fault_text, '\n')
        line = findfirst(index -> get(new_lines, index, "") != old_lines[index], eachindex(old_lines))
        new_line = length(new_lines) == length(old_lines) ? new_lines[line:line] : String[]
        return Fault(seed, "$name, $(find_place(text, line))", name, fault_text, old_lines[line:line], new_line, () -> PROJECT, path)
    end
end

"The file of the compiler that has a function, and the line in it."
function find_place(text, line)
    for file in CompilerInJulia.FILES
        source = read(joinpath(CompilerInJulia.FOLDER, "$file.gl"), String)
        place = findfirst(text, source)
        place === nothing || return "compiler/$file.gl:$(count('\n', source[1:first(place)]) + line)"
    end
end

# The parts of the compiler for a report: the files of each part, and the test files that must find a fault in them. The file that finds the most faults in the least time comes first.
const COMPILER_PARTS = [
    "the reader" => (["Text", "TextTable", "FixedNames", "Token", "Node", "FloatBits", "Note", "Parser", "JuliaNames", "Reader"],
                     ["TestProgramTest", "NamesTest", "PrinterTest", "ReaderComparisonTest", "RandomReaderTest", "RuleReaderTest"]),
    "the type parameters" => (["TypeParameter", "Val", "BracesType", "TypeMatch", "GeneralCheck", "Stop", "ExactMessage"], ["TestProgramTest", "BinderTest", "StopTest"]),
    "the printer" => (["Printer", "ShownText", "SavedText"], ["SaveTest", "TestProgramTest", "PrinterTest", "QueryTest"]),
    "the macros" => (["Macro"], ["ReaderProgramTest", "ReaderComparisonTest", "RandomReaderTest"]),
    "the things and the edits" => (["Thing", "Binder", "Edit", "Use", "Place", "WholeText", "Field"], ["StoreTest", "WholeTextTest", "TestProgramTest", "BinderTest"]),
    "the merge and the load" => (["Merge", "Load"], ["LoadTest", "MergeTest"]),
    "the queries and the requests" => (["Query", "NeededSlots", "NumberMap", "Request"], ["TestProgramTest", "RequestTest", "QueryTest", "GeneralAnswerServerTest", "InstanceTest"]),
    "the checker" => (["Type", "Subtype", "Selection", "OpenField", "Keyword", "LanguageText", "LanguageMethod", "Condition", "Checker", "Iteration", "JoinedLoop", "CFunction", "CMemory"], ["TestProgramTest", "CheckerTest", "CheckedProgramTest", "LanguageTest", "OpenFieldTest", "IterateTest", "OwnComparisonTest"]),
    "the print of a value" => (["LanguagePrint", "LanguageError", "CharacterClass"], ["TestProgramTest", "ShowTest", "OwnPrintTest"]),
    "the names of the fields" => (["FieldName", "FieldNumber"], ["TestProgramTest", "FieldNameTest", "FieldNumberTest", "OpenNameTest", "OpenFieldTest", "NamedTupleTest"]),
    "the own properties" => (["OwnProperty", "OpenProperty"], ["TestProgramTest", "OwnPropertyTest", "PropertyTest", "OpenFieldTest"]),
    "the questions about types" => (["TypeQuestion"], ["TypeQuestionTest", "TypeQuestionServerTest"]),
    "the calls of types" => (["TypeCall"], ["CalledTypeTest", "CalledTypeListTest", "PartialTypeCallTest", "CalledTypeServerTest"]),
    "the questions about methods" => (["MethodQuestion", "Signature"], ["MethodQuestionTest", "MethodQuestionServerTest", "RandomMethodTest"]),
    "the closures" => (["Closure", "ClosureCheck"], ["TestProgramTest", "ClosureTest", "DefaultClosureTest", "ListClosureTest", "OperatorValueTest", "ClosureFieldTest", "ClosurePlaceTest", "ClosurePlaceTypeTest"]),
    "the scoped values" => (["ScopedValue", "ComputedConstant"], ["TestProgramTest", "ScopedValueTest", "ComputedConstantTest"]),
    "the values of blocks" => (["BlockValue"], ["TestProgramTest", "BlockValueTest"]),
    "the calls with a dot" => (["DottedCall"], ["TestProgramTest", "DottedCallTest", "DottedUseTest", "DottedCheckTest"]),
    "the labels and the jumps" => (["Jump"], ["TestProgramTest", "JumpTest"]),
    "the values of places" => (["PlacedValue"], ["TestProgramTest", "ConvertTest", "ConvertPlaceTest"]),
    "the open arenas" => (["Arena"], ["TestProgramTest", "ArenaTest", "ArenaReportTest", "ArenaInstanceTest"]),
    "the commands" => (["Command"], ["TestProgramTest", "CommandTest"]),
    "the patterns" => (["PatternLiteral"], ["ReaderProgramTest", "ServerEditProgramTest"]),
    "the tasks" => (["Task"], ["TestProgramTest", "TaskTest"]),
    "the random numbers" => (["Random"], ["TestProgramTest", "RandomTest", "TestRunTest"]),
    "the files" => (["File"], ["TestProgramTest", "FileTest"]),
    "the tuples" => (["Tuple", "NamedTuple", "TupleCheck", "ListCall", "LlvmTuple"], ["TestProgramTest", "ListPushTest", "LanguageListTest", "TupleTest", "NamedTupleTest", "PairTest"]),
    "the questions and the facts" => (["Question", "Summary", "Cause", "Restriction", "StructCondition", "PrecompileLine", "StructStep", "Cycle", "Bound", "Description", "EmptyStore", "NoStore"], ["TestProgramTest", "CheckedProgramTest", "KeptAnswerTest", "KeptBoundTest", "KeptCycleTest", "QuestionTest", "MergeTest"]),
    "the machine code" => (["Layout", "SelectionCode", "MadeType", "ArrayType", "OpenOperation", "LlvmText", "StructCheck", "LlvmHelper", "LlvmOperation", "CodeText"], ["TestProgramTest", "CodeTest", "StructCheckTest", "TextLengthTest", "OpenArrayTest", "TestRunTest", "LanguageTest"])]

"The functions in some files of the compiler."
function find_names(files)
    sources = [read(joinpath(CompilerInJulia.FOLDER, "$file.gl"), String) for file in files]
    return filter(name -> any(source -> occursin(get_part_text(name), source), sources), Compiler.PART_NAMES)
end

# Faults from a file.

"Read the faults of a file."
function read_listed_faults(path)
    parts = split(strip(read(path, String), '\n'), r"\n[ \t]*\n+")
    return [read_listed_fault(number, split(part, '\n')) for (number, part) in enumerate(parts)]
end

function read_listed_fault(number, lines)
    path, changes = strip(lines[1]), lines[2:end]
    get_lines(mark) = [String(chopprefix(line[2:end], " ")) for line in changes if startswith(line, mark)]
    old_lines, new_lines = get_lines('-'), get_lines('+')
    !isempty(old_lines) && length(old_lines) + length(new_lines) == length(changes) && isfile(joinpath(PROJECT, path)) ||
        stop_command("the fault $number is not the path of a source, lines with `- ` and lines with `+ `")
    source, old_text = read(joinpath(PROJECT, path), String), join(old_lines, '\n')
    place_count = length(findall(old_text, source))
    place_count == 1 || stop_command("the old text of the fault $number is $place_count times in $path")
    line = count('\n', source[1:first(findfirst(old_text, source))-1]) + 1
    write(joinpath(FOLDER, "no-code"), "")
    return Fault(number, "$path:$line", "", "", old_lines, new_lines, () -> copy_project(number, path => replace(source, old_text => join(new_lines, '\n'))), joinpath(FOLDER, "no-code"))
end

"Make a copy of the project for the fault with a number, in which some sources have another text, and build it. The number 0 is the copy without a fault."
function copy_project(number, texts...)
    project = mkpath(joinpath(FOLDER, "project-$number"))
    foreach(name -> cp(joinpath(PROJECT, name), joinpath(project, name)), filter(!=(".git"), readdir(PROJECT)))
    # The compiled code of the packages belongs to the folder of the project.
    rm(joinpath(project, "build", "depot"); recursive = true, force = true)
    for (path, text) in texts
        chmod(joinpath(project, path), 0o644)
        write(joinpath(project, path), text)
    end
    # A fault that has no build is a mistake in the list, and no test found it.
    build = "include(ARGS[1]); import Giulia; Giulia.build_runtime(ARGS[2])"
    result = run_job(Job("build", `$(make_julia_command(project)) -e $build $(joinpath(project, "test", "Depot.jl")) $(joinpath(project, "giulia"))`); time_limit = 600, memory_limit = OPTIONS.memory * 2^20)
    isempty(result.fault) && return project
    show_output(result.output)
    stop_command(number == 0 ? "a copy of the project without a fault has no build" : "the fault $number has no build")
end

# The faults and the tests.

stop_command(message) = (println(stderr, message); exit(2))

const get_built_server = OncePerProcess(() -> @something build_test_server() stop_command("the server has no build"))

"""
The path of the server for a test file, or `nothing` when the file needs none or when its process builds the server of a copy of the project. A process with a
fault in the compiler must not build the server of this project, because this server would get the fault.
"""
find_server(file, project) = project == PROJECT && loads_helper(get_test_path(file), "NewServerUse") ? get_built_server() : nothing

# The tests in Giulia.

# This name stands for all tests in Giulia, also for those of `ReaderProgramTest.jl`.
const GIULIA_TESTS = "TestProgramTest"

# The most memory that the servers and the processes of their tests use for one fault.
const MEMORY_OF_A_GIULIA_FAULT = 2^30
# The most memory of one process of a server. A process without a fault holds up to 650 MB, and the compiler with a fault can ask for memory without an end.
const MEMORY_OF_A_SERVER_PROCESS = 2^30

"The processes of the servers that this process started, with the server at a path or with each server."
find_server_processes(server = "") = [process.id for process in list_process_tree(getpid()) if startswith(process.command, server) && occursin("/giulia start ", process.command)]

end_process(process) = @ccall kill(process::Cint, SIGNAL_KILL::Cint)::Cint

"""
End each process of a server that uses more memory than a process without a fault, all the time. The server then gives an error, so the tests find the fault. The memory
can be full before the next look, and then the system ends such a process, and not this one.
"""
function watch_server_processes()
    known = Set{Int}()
    while true
        processes = find_server_processes()
        foreach(offer_to_system, setdiff(processes, known))
        union!(known, processes)
        foreach(process -> something(read_memory(process), 0) > MEMORY_OF_A_SERVER_PROCESS && end_process(process), processes)
        sleep(0.1)
    end
end

"Whether the tests in Giulia get a fault as an edit. A fault of a list is in a copy of the project, and there `TestProgramTest` builds the server with it."
takes_edit(file, fault) = file == GIULIA_TESTS && !isempty(fault.text)

"""
A server without a fault. Its branch `tests` has the compiler with its tests, and its branch `server` the program of the server. Return the function that sends a
command to it.
"""
const get_giulia_server = OncePerProcess() do
    folder, program = joinpath(FOLDER, "giulia-tests"), first(TEST_PROGRAMS)
    process = start_new_server(mkpath(folder); server = get_built_server(), search_each = string(program.search_each))
    atexit(() -> foreach(end_process, find_server_processes()))
    errormonitor(@async watch_server_processes())
    send(arguments...; options...) = send_command(folder, arguments...; options...)
    # The edit with the whole server is a large one, and other work on the machine can slow it down.
    problems = [give_files(send, "server", list_files("server/groups"); limit = 120); give_files(send, program.branch, program.files)]
    answer = find_wrong_answer(send, program.branch, program)
    answer === nothing || push!(problems, answer)
    isempty(problems) || stop_command("$GIULIA_TESTS does not pass without a fault: $(first(problems))")
    return send
end

"Change the function of a fault in a new branch, which comes from another one. Return the answer of the edit."
function change_function(send, branch, from, fault)
    code, answer = send("branch", branch, from)
    code == 0 || error("the store makes no branch $branch")
    # The text of the first function of a file has the comment of the file, which an edit reads as the comment of a group.
    function_text = replace(fault.text, r"\A(#[^\n]*\n|\n)*" => "")
    code, answer = send("set", branch, "--from", read_program_number(answer); input = function_text)
    code == 0 && occursin("\"errors\": []", answer) || error("the store does not take the fault $(fault.number): $answer")
    return answer
end

"Call a function with a branch that has a fault, and delete the branch. A command that gets no answer in time is a fault that the tests found."
function with_fault_branch(action, send, fault, from)
    branch = "$from-$(fault.number)"
    try
        change_function(send, branch, from, fault)
        return action(branch)
    catch exception
        exception isa ErrorException && endswith(exception.msg, "got no answer in time") || rethrow()
        return "over the limit of a command", ""
    finally
        send("delete-branch", branch)
    end
end

"Find a fault with the tests in Giulia. Return which tests found it and their answer, or `nothing`."
function find_fault_in_giulia(fault)
    send = get_giulia_server()
    found = with_fault_branch(send, fault, "tests") do branch
        code, answer = send("test", branch)
        return code == 0 ? nothing : ("by the tests of the compiler", answer)
    end
    # Only the program of the tests has the files that take the place of a store. The server can have another function with the same name.
    found === nothing && match(r"compiler/\w+\.gl", fault.place).match in list_files("server/groups") || return found
    server_folder = joinpath(FOLDER, "server-$(fault.number)")
    try
        return find_fault_with_server(send, fault, mkpath(server_folder))
    finally
        rm(server_folder; recursive = true)
    end
end

"Find a fault with the tests of the language in a server that has the fault. The server gets its place in a folder."
function find_fault_with_server(send, fault, server_folder)
    found = with_fault_branch(send, fault, "server") do branch
        code, answer = send("write-seed", branch, joinpath(server_folder, "seed"))
        return code == 0 ? nothing : ("by the seed", answer)
    end
    found === nothing || return found
    server = joinpath(server_folder, "giulia")
    cp(get_built_server(), server)
    cp(joinpath(dirname(get_built_server()), "tools"), joinpath(server_folder, "tools"))
    # The tests of the compiler ran with the fault already. They take three times as long as the other programs, which test more of the machine code.
    for program in TEST_PROGRAMS[2:end]
        problem = find_first_problem(program, server)
        problem === nothing || return "by the server with $(program.branch)", problem
    end
    return nothing
end

"Run a program of tests in a server that has a fault. Return the first problem, or `nothing`. The server can also end, or give no answer."
find_first_problem(program, server) = mktempdir() do folder
    try
        with_new_server(folder; server, errors = devnull, search_each = string(program.search_each)) do send
            try
                problems = give_files(send, program.branch, program.files)
                return isempty(problems) ? find_wrong_answer(send, program.branch, program) : first(problems)
            finally
                # A process that loops without an end does not see that its server ended.
                foreach(end_process, find_server_processes(server))
            end
        end
    catch exception
        exception isa Union{ErrorException,Base.IOError} || rethrow()
        return exception.msg
    end
end

"""
Run the test files with a fault until one of them finds it. Return the name of this file, how its process ended and its output, or `nothing`. When `end_time`
comes first, return `missing`. `limits` has the limits of each file.
"""
function find_fault(fault, files, limits; end_time)
    project = fault.prepare()
    for file in files
        if takes_edit(file, fault)
            found = find_fault_in_giulia(fault)
            found === nothing || return file, found...
            continue
        end
        job = make_test_job(file, joinpath(FOLDER, "report-$(fault.number)-$(basename(file))"), fault.code_path; project, server = find_server(file, project))
        result = run_job(job; end_time, limits[file]...)
        result.fault == ENDED_BY_TIME && return missing
        isempty(result.fault) || return file, result.fault, result.output
    end
    return nothing
end

# The conditions in the source of the compiler.

const CONDITION_REASON = r"the caller broke the `requires` \d+ of the function in the slot (\d+)|the function in the slot (\d+) broke its `provides`"
# The same in an answer of the server, which names the method.
const NAMED_CONDITION_REASON = r"\"reason\": \"(?:the caller broke `[^`]*` of `([^`]*)`|`([^`]*)` broke its `)"

"""
The function of the compiler whose condition a test output names as broken, or `nothing`. The slot `n` is the function `count + 1 - n`. A function of the tests
is no function of the compiler.
"""
function find_condition_function(output)
    named = match(NAMED_CONDITION_REASON, output)
    named === nothing || return find_part(something(named[1], named[2])) === nothing ? nothing : something(named[1], named[2])
    found = match(CONDITION_REASON, output)
    found === nothing && return nothing
    return Compiler.PART_NAMES[length(Compiler.PART_NAMES) + 1 - parse(Int, something(found[1], found[2]))]
end

"The functions of the compiler that a function calls."
function find_called_functions(name)
    answer = Compiler.read_function_answer(COMPILER_PROGRAM, get_answer(COMPILER_PROGRAM, Compiler.ASK_FUNCTION, name))
    return Set(Compiler.get_text(COMPILER_PROGRAM.names, slot) for slot in answer.called_slots)
end

"""
Where the broken condition of a fault is: in the function with the fault, in one that calls it, in one that it calls, or in another one.
"""
function find_condition_role(fault_function, condition_function)
    condition_function == fault_function && return "in the function with the fault"
    fault_function in find_called_functions(condition_function) && return "in a function that calls it"
    condition_function in find_called_functions(fault_function) && return "in a function that it calls"
    return "in another function"
end

"""
Run each test file without a fault. Return the limits of each file with one, and how many processes can run at the same time. A fault that
makes a file much slower or much larger is found too. A listed fault runs in a copy of the project, so a copy also gives its limits: a test file can build
the server there, which needs more time and memory than its tests.
"""
function find_limits(files)
    # The tests in Giulia have the limits of their server, which checks them without a fault at its start.
    KIND == "listed" || GIULIA_TESTS in files && (get_giulia_server(); files = filter(!=(GIULIA_TESTS), files))
    isempty(files) && return Dict{String,NamedTuple}(), clamp(Int(Sys.free_memory()) ÷ MEMORY_OF_A_GIULIA_FAULT, 1, OPTIONS.processes)
    project = KIND == "listed" ? copy_project(0) : PROJECT
    results = run_jobs(result -> nothing, [make_test_job(file, joinpath(FOLDER, "report-$(basename(file))"); project, server = find_server(file, project)) for file in files];
                       process_count = OPTIONS.processes, time_limit = OPTIONS.limit, memory_limit = OPTIONS.memory * 2^20)
    for (; job, fault, output) in filter(result -> !isempty(result.fault), results)
        show_output(output)
        stop_command("$(job.name) does not pass without a fault: $fault")
    end
    limits = Dict(file => (; time_limit = min(OPTIONS.limit, 10 + ceil(Int, 5 * result.time)), memory_limit = min(OPTIONS.memory, 200 + 2 * result.memory ÷ 2^20) * 2^20)
                  for (file, result) in zip(files, results))
    # There is room for one process that reaches its limit.
    memory, memory_limit = maximum(result.memory for result in results) * 5 ÷ 4, maximum(limit.memory_limit for limit in values(limits))
    return limits, clamp((Int(Sys.free_memory()) - memory_limit) ÷ max(memory, 1) + 1, 1, OPTIONS.processes)
end

function show_fault((; number, place, old_lines, new_lines))
    println("fault $number was missed: $place")
    foreach(line -> println("  - ", line), old_lines)
    foreach(line -> println("  + ", line), new_lines)
end

const OPTIONS, ARGUMENTS = read_options(ARGS, (; in = join(CompilerInJulia.FILES, ','), only = "", seed = 1, processes = find_process_count(), limit = 60, memory = 3000,
                                          time = typemax(Int)))
const KIND = get(ARGUMENTS, 1, "")
const ONLY = something.(tryparse.(Int, split(OPTIONS.only, ','; keepempty = false)), 0)
# The count is not necessary when the command has the numbers of the faults.
const HAS_COUNT = KIND == "listed" || isempty(ONLY)
const FILES = ARGUMENTS[(HAS_COUNT ? 3 : 2):end]
const COUNT = KIND in ("random", "report") && HAS_COUNT ? something(tryparse(Int, get(ARGUMENTS, 2, "")), 0) : 1
KIND in ("random", "listed", "report") && COUNT > 0 && isempty(FILES) == (KIND == "report") ||
    stop_command("say `random <count>` or `listed <path>`, and the test files that must find the faults, or `report <count>`")
check_names(FILES)
const SOURCE_FILES = split(OPTIONS.in, ',')
const UNKNOWN_FILES = setdiff(SOURCE_FILES, CompilerInJulia.FILES)
isempty(UNKNOWN_FILES) || stop_command("the compiler has no file $(first(UNKNOWN_FILES)). Its files are $(join(CompilerInJulia.FILES, ", "))")
const LISTED_FAULTS = KIND == "listed" ? filter(fault -> isempty(ONLY) || fault.number in ONLY, read_listed_faults(ARGUMENTS[2])) : Fault[]
# A new file of the compiler needs its part.
issetequal(CompilerInJulia.FILES, reduce(vcat, first(files) for (_, files) in COMPILER_PARTS)) || error("the parts of the compiler are not its files")

"The random faults of the command in some files of the compiler. The same fault can come from two seeds, and counts once."
function make_random_faults(source_files)
    names = find_names(source_files)
    faults = [make_random_fault(seed, names) for seed in (isempty(ONLY) ? range(OPTIONS.seed; length = COUNT) : ONLY)]
    return unique(fault -> (fault.place, fault.new_lines), faults)
end

"""
Run test files with each fault, and print each fault that none of them found and the counts. After `share_end`, no other fault starts, and at `end_time` the faults that run
end without a result. Return how many faults have a result, and how many of them no test found.
"""
function test_faults(faults, files; share_end = Inf, end_time = Inf)
    process_count, results, start = 0, [], time()
    limits, process_count = find_limits(files)
    results = asyncmap(faults; ntasks = process_count) do fault
        time() < share_end || return missing
        result = find_fault(fault, files, limits; end_time)
        result === nothing && show_fault(fault)
        return result
    end
    fault_count, has_result = length(faults), .!ismissing.(results)
    faults, results = faults[has_result], results[has_result]
    missed_count = count(isnothing, results)
    println(length(faults), " different faults: ", length(faults) - missed_count, " found, ", missed_count, " missed, ", round(time() - start; digits = 1),
            " s with $process_count processes")
    length(faults) < fault_count && println("  the time ended before the other ", fault_count - length(faults), " of the ", fault_count, " faults")
    for file in files
        places = findall(result -> result !== nothing && first(result) == file, results)
        ends = [results[place][2] for place in places]
        print("  ", basename(file), " found ", length(ends), isempty(ends) ? "" : ": " * join(("$(count(==(text), ends)) $text" for text in sort!(unique(ends))), ", "))
        # A later file gets only the faults that the files before it missed, so the numbers say what these files can not see.
        println(file == first(files) || isempty(ends) ? "" : ". Their numbers: " * join((faults[place].number for place in places), ","))
    end
    # A random fault is in one function of the compiler, so its broken condition has a place in the calls.
    KIND == "listed" && return length(faults), missed_count
    roles = String[]
    for (fault, result) in zip(faults, results)
        result === nothing && continue
        condition_function = find_condition_function(result[3])
        condition_function === nothing && continue
        push!(roles, find_condition_role(replace(fault.place, r", compiler/[^,]*$" => ""), condition_function))
    end
    println(length(roles), " of the found faults end at a condition",
            isempty(roles) ? "" : ": " * join(("$(count(==(role), roles)) $role" for role in sort!(unique(roles))), ", "))
    return length(faults), missed_count
end

build_package()
# A build of the server needs as much memory as the helpers, so it ends before they load.
any(file -> find_server(file, PROJECT) !== nothing, KIND == "report" ? reduce(union, last(files) for (_, files) in COMPILER_PARTS) : FILES)
# These helpers read the whole compiler, which costs more than all checks of the command. So a wrong command ends before them.
load_helpers("CompilerFaults", "QuestionComparison", "TestPrograms")
const END_TIME = START_TIME + OPTIONS.time
if KIND == "report"
    parts_without_result = String[]
    # The seeds of a night are its date and four digits.
    for (index, (part, (source_files, test_files))) in enumerate(circshift(COMPILER_PARTS, -(OPTIONS.seed ÷ 10_000)))
        time() < END_TIME || (push!(parts_without_result, part); continue)
        println("## The faults in ", part, "\n\n```")
        # The parts after this one need their share of the time.
        share_end = time() + (END_TIME - time()) / (length(COMPILER_PARTS) - index + 1)
        has_result = first(test_faults(make_random_faults(source_files), test_files; share_end, end_time = END_TIME)) > 0
        println("```\n")
        has_result || push!(parts_without_result, part)
    end
    isempty(parts_without_result) || println("The time ended before the first result of ", join(parts_without_result, ", "), ".")
    exit(length(parts_without_result) < length(COMPILER_PARTS) ? 0 : 1)
else
    result_count, missed_count = test_faults(KIND == "random" ? make_random_faults(SOURCE_FILES) : LISTED_FAULTS, FILES; share_end = END_TIME, end_time = END_TIME)
    exit(result_count > 0 && missed_count == 0 ? 0 : 1)
end
