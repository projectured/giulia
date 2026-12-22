# The time of each set of tests in some test files, for the cuts of step 1 of the plan `the-tests-stay-short-and-github-does-the-heavy-work.md`:
#
#   julia --project probe/test-set-times.jl CloneTest SeedTest
#
# Each file runs alone in a process of its own, one after the other, with the settings that `runtests.jl` gives it. The answer has a line for
# each set of tests with its time and its share of the file. The sets inside a set are indented, down to the third level.

include(joinpath(dirname(@__DIR__), "test", "Workers.jl"))
include(joinpath(dirname(@__DIR__), "test", "TestFiles.jl"))

using Test

const PROJECT = dirname(@__DIR__)
const DEPTH_LIMIT = 3

"A set of tests that keeps its time, the sets inside it, and the count of its checks that did not pass."
mutable struct TimedTestSet <: Test.AbstractTestSet
    name::String
    start::Float64
    seconds::Float64
    children::Vector{TimedTestSet}
    problem_count::Int
end

TimedTestSet(name::AbstractString; options...) = TimedTestSet(name, time(), 0.0, TimedTestSet[], 0)

Test.record(set::TimedTestSet, child::TimedTestSet) = push!(set.children, child)
Test.record(set::TimedTestSet, result::Union{Test.Fail,Test.Error}) = (set.problem_count += 1; result)
Test.record(::TimedTestSet, result::Test.Result) = result

function Test.finish(set::TimedTestSet)
    set.seconds = time() - set.start
    Test.get_testset_depth() > 0 && Test.record(Test.get_testset(), set)
    return set
end

"Print a line for a set and for each set inside it, down to `DEPTH_LIMIT`."
function show_set(set, whole, depth = 1)
    problems = set.problem_count == 0 ? "" : ", $(set.problem_count) checks did not pass"
    println("  "^depth, rpad(first(set.name, 90), 92 - 2 * depth), lpad(round(set.seconds; digits = 1), 7), " s", lpad(round(Int, 100 * set.seconds / whole), 5),
            " %", problems)
    depth < DEPTH_LIMIT && foreach(child -> show_set(child, whole, depth + 1), set.children)
end

if first(ARGS, 1) == ["--file"]
    include(joinpath(PROJECT, "test", "Setup.jl"))
    const NAME = ARGS[2]
    const ROOT = @testset TimedTestSet "$NAME" begin
        include(joinpath(PROJECT, "test", "$NAME.jl"))
    end
    println(NAME, ": ", round(ROOT.seconds; digits = 1), " s in its sets of tests")
    foreach(child -> show_set(child, ROOT.seconds), ROOT.children)
else
    build_package()
    for name in ARGS
        name in FILES_WITHOUT_COPIES ? (ENV["GIULIA_SETTINGS"] = "copy limit=0") : delete!(ENV, "GIULIA_SETTINGS")
        seconds = @elapsed run(ignorestatus(`$(make_julia_command(PROJECT)) $(@__FILE__) --file $name`))
        println(name, ": ", round(seconds; digits = 1), " s for the whole process\n")
    end
end
