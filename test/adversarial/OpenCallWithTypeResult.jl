# Fault 331, found on main 216c65c21. A function has the result type `Type{Int}`, and another function calls it with a value whose type is open. The result type `Type{Int}` is a known limit, and its error is
# clear: "the type Type{Int} is not in the language yet". In a store that took two versions of the library by the command `load`, the edit ends with "a fault in the server: the index 1 is outside, the number of
# elements is 0" in place of this error, and nothing of the edit is in the program.
#
# - The two versions `eb57c3bbd` and 216c65c21 are enough. A `load` of the folder of the library with its whole history gives the fault too, and this is the usual way to get the library.
# - With one version by `load`, or with both versions as texts by `set`, the error is the clear one. A call with a known type also has the clear error.
# - A result type `Val{:plan}` has the same fault.
#
# The result type has no layout yet, and the code of the open call reads this layout. The compiler makes this code only in a walk over all functions, which starts when a code from an older version still has an error.
#
# In stock Julia each program gives `true`, which the first test set checks. So the test accepts two answers: the tests of the program pass, or the error names the type. A fault in the server is never correct.
# The test takes the old version from the history of this repository, and a copy without this history skips the test:
#
#   julia --project test/runtests.jl test/adversarial/OpenCallWithTypeResult.jl

load_helpers("GitUse", "LibraryComparison", "NewServerUse")

const TYPE_RESULT_PROGRAMS = [
    ("an open call of a function with the result type Type{Int}", """
        function get_kind(value::Int)::Type{Int}
            return Int
        end

        function use_kind(item)
            return get_kind(item)
        end

        function test_kind()
            return use_kind(1) === Int
        end
        """),
    ("an open call of a function with the result type Type{String}", """
        function get_kind(value::String)::Type{String}
            return String
        end

        function use_kind(item)
            return get_kind(item)
        end

        function test_kind()
            return use_kind("plan") === String
        end
        """),
    ("an open call of a function with the result type Val{:plan}", """
        function get_kind(value::Int)::Val{:plan}
            return Val(:plan)
        end

        function use_kind(item)
            return get_kind(item)
        end

        function test_kind()
            return use_kind(1) === Val(:plan)
        end
        """),
    ("a call with a known type", """
        function get_kind(value::Int)::Type{Int}
            return Int
        end

        function test_kind()
            return get_kind(1) === Int
        end
        """)]

@testset "stock Julia: $title" for (title, text) in TYPE_RESULT_PROGRAMS
    space = Module()
    include_string(space, text)
    @test Base.invokelatest(getglobal(space, :test_kind))
end

# A version of the library before some of its functions came.
const OLD_VERSION = "eb57c3bbd1be251b7cfc2bea9778396143195e82"
const REPOSITORY = dirname(LIBRARY_FOLDER)
const HAS_OLD_VERSION = success(ignorestatus(pipeline(`git -C $REPOSITORY cat-file -e $OLD_VERSION:library`; stderr = devnull)))

"Put the old version of the library into a folder."
function copy_old_version(folder)
    archive = joinpath(folder, "old.tar")
    git(REPOSITORY, "archive", "-o", archive, OLD_VERSION, "library")
    run(`tar -x -f $archive -C $folder`)
    rm(archive)
end

"Give each program to a store that has the library, and look at the answer of the edit."
function check_type_results(folder, send)
    @test first(send("load", joinpath(folder, "library"), "library")) == 0
    for (index, (title, text)) in enumerate(TYPE_RESULT_PROGRAMS)
        @testset "$title" begin
            send("branch", "kind-$index", "library")
            answer = last(send("set", "kind-$index", "kind.gl", "--all"; input = text))
            @test !contains(answer, "a fault in the server")
            passed = contains(last(send("test", "kind-$index", "--all")), "\"passed\": 1, \"problems\": []")
            @test passed || contains(answer, "is not in the language yet")
        end
    end
end

@testset "a function with a type as its result, in a store with $title of the library" for (title, has_old_version) in (("one version", false), ("two versions", true))
    if has_old_version && !HAS_OLD_VERSION
        @test_skip "the history of this repository does not have the old version of the library"
        continue
    end
    mktempdir() do folder
        git(folder, "init", "-q", "-b", "main")
        if has_old_version
            copy_old_version(folder)
            commit_folder(folder)
            rm(joinpath(folder, "library"); recursive = true)
        end
        cp(LIBRARY_FOLDER, joinpath(folder, "library"))
        commit_folder(folder)
        mktempdir(store -> with_new_server(send -> check_type_results(folder, send), store))
    end
end
