# Runs one test file in this process, for `runtests.jl`:
#
#   julia --project test/run-test-file.jl <path of the test file> <path of the report>
#
# It prints each test that does not pass. The report says which test runs now, and at the end, how many checks ran.

# A line of input asks where each task is, also one that waits. The end of the input is the end of the command that started this process, and
# then nobody needs this process and those that it started.
Threads.@spawn begin
    while !eof(stdin)
        readline(stdin)
        @ccall jl_print_task_backtraces(false::Cint)::Cvoid
    end
    @ccall kill(0::Cint, 9::Cint)::Cint
end

include("Setup.jl")

const FILE_PATH, REPORT_PATH = ARGS
const FRAME_LIMIT = 8

# Tests can run in more than one thread.
const CHECK_COUNT, PROBLEM_COUNT = Threads.Atomic{Int}(0), Threads.Atomic{Int}(0)

"A set of tests that prints its problems at once. `names` holds its name after the names of the sets around it, and the first one is the file."
struct FileTestSet <: Test.AbstractTestSet
    names::Vector{String}
end

function FileTestSet(name::AbstractString; options...)
    outer = Test.get_testset_depth() == 0 ? String[] : Test.get_testset().names
    return show_test(FileTestSet([outer; name]))
end

"Write into the report which test runs now."
show_test(set) = (write(REPORT_PATH, "test: ", describe_names(set), "\n"); set)

describe_names((; names)) = length(names) == 1 ? "outside of a set of tests" : join(names[2:end], ", ")

Test.record(::FileTestSet, result::Union{Test.Pass,Test.Broken}) = (Threads.atomic_add!(CHECK_COUNT, 1); result)

function Test.record(set::FileTestSet, result::Union{Test.Fail,Test.Error})
    Threads.atomic_add!(CHECK_COUNT, 1)
    Threads.atomic_add!(PROBLEM_COUNT, 1)
    println("  ", describe_names(set), ": ", basename(string(result.source.file)), ":", result.source.line)
    text, frames = split_frames(sprint(show, result))
    foreach(line -> println("  ", line), [text; frames])
    return result
end

function Test.finish(set::FileTestSet)
    Test.get_testset_depth() == 0 || show_test(Test.get_testset())
    return set
end

"The text of a test that does not pass, without its first line, and the calls that are not of Julia itself, each in one line."
function split_frames(text)
    lines = split(text, '\n')[2:end]
    start = something(findfirst(line -> strip(line) == "Stacktrace:", lines), length(lines) + 1)
    frames = String[]
    for index in start+1:length(lines)-1
        call, place = match(r"^\s*\[\d+\] (.*)$", lines[index]), match(r"^\s*@ .*/([^/]+\.jl:\d+)", lines[index+1])
        call === nothing || place === nothing || occursin(r"/share/julia/|run-test-file", lines[index+1]) ||
            push!(frames, "  in $(first(call[1], 100)) at $(place[1])")
    end
    return lines[1:start-1], first(frames, FRAME_LIMIT)
end

# A test file that ends this process did not pass, also when it says that all is well.
const HAS_ENDED = Ref(false)
atexit() do
    HAS_ENDED[] && return
    println("  the test file ended its process")
    @ccall _exit(1::Cint)::Cvoid
end

@testset FileTestSet "$(chopsuffix(basename(FILE_PATH), ".jl"))" begin
    include(abspath(FILE_PATH))
end
write(REPORT_PATH, "checks: $(CHECK_COUNT[])\n")
HAS_ENDED[] = true
exit(PROBLEM_COUNT[] == 0 ? 0 : 1)
