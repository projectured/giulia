# Runs one test file in this process, for `runtests.jl` and `run-faults.jl`:
#
#   julia --project test/run-test-file.jl <path of the test file> <path of the report> [<path of a fault>]
#
# It prints each test that does not pass. The report says which test runs now, and at the end, how many checks ran. With a fault, the first
# test that does not pass ends the process. The file of the fault holds machine code for some functions of the compiler, or nothing when the
# fault is in the sources.

include("Workers.jl")
watch_input()
include("Setup.jl")

const FILE_PATH, REPORT_PATH = ARGS
const HAS_FAULT = length(ARGS) == 3

"Give functions of the compiler the machine code of a file: the number of each function, and the size and the bytes of its code."
function load_fault(path)
    open(path) do file
        while !eof(file)
            index, size = read(file, Int), read(file, Int)
            Compiler.set_part_code!(index, only(Compiler.map_code([read(file, size)])))
        end
    end
end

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

Test.record(::FileTestSet, result::Test.Pass) = (Threads.atomic_add!(CHECK_COUNT, 1); result)

"A test that this machine can not run, as `@test_skip \"bwrap can not make a container here\"`, gives a line with its reason."
function Test.record(set::FileTestSet, result::Test.Broken)
    Threads.atomic_add!(CHECK_COUNT, 1)
    result.test_type === :skipped && println(SKIP_MARK, describe_names(set), ": ", result.orig_expr)
    return result
end

function Test.record(set::FileTestSet, result::Union{Test.Fail,Test.Error})
    Threads.atomic_add!(CHECK_COUNT, 1)
    Threads.atomic_add!(PROBLEM_COUNT, 1)
    println("  ", describe_names(set), ": ", basename(string(result.source.file)), ":", result.source.line)
    foreach(line -> println("  ", line), shorten_frames(sprint(show, result))[2:end])
    HAS_FAULT && @ccall _exit(1::Cint)::Cvoid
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

HAS_FAULT && load_fault(ARGS[3])
@testset FileTestSet "$(chopsuffix(basename(FILE_PATH), ".jl"))" begin
    include(abspath(FILE_PATH))
end
write(REPORT_PATH, "checks: $(CHECK_COUNT[])\n")
HAS_ENDED[] = true
exit(PROBLEM_COUNT[] == 0 ? 0 : 1)
