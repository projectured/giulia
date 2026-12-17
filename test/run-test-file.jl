# Runs one test file in this process, for `runtests.jl`:
#
#   julia --project test/run-test-file.jl <path of the test file> <path of the report>
#
# It prints each test that does not pass. The report says which test runs now, and at the end, how many checks ran.

include("Workers.jl")
watch_input()
include("Setup.jl")

const FILE_PATH, REPORT_PATH = ARGS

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
    foreach(line -> println("  ", line), shorten_frames(sprint(show, result))[2:end])
    return result
end

function Test.finish(set::FileTestSet)
    Test.get_testset_depth() == 0 || show_test(Test.get_testset())
    return set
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
