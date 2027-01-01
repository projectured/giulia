# A program takes `run_code` from the branch `giulia-compiler`, as a person does it. The merge checks the whole compiler with its new names. `RunCodeBuildTest` builds the program after this merge, and there the
# names of the compiler do not meet those of the program. The other checks of `run_code` stand in `RunCodeTest` and `RunCodeStoreTest`, which take the compiler from the prepared store.

load_helpers("CompilerMerge")

@testset "a program takes run_code from the branch giulia-compiler" begin
    mktempdir() do store
        # Only the server searches less often. The program with the new code has the settings of the tests.
        with_new_server(store; search_each = get_search_of_large_server()) do send
            (code, answer), merged = merge_compiler(send)
            @test code == 0 && contains(answer, "there is no function or struct run_code; `giulia merge giulia-compiler <branch> --only run_code parse_code --with-used` brings it into a branch")
            @test has_good_merge(merged)
            has_good_merge(merged) || (println(last(merged)); return)
            # `ParseCodeTest` checks the same number in the branch `giulia-parser`. So a program can take things from both branches.
            @test read_struct_number(store, find_branch_program(send, "giulia-compiler"), "Code") == "~mpczwxw0sc"
        end
    end
end

@testset "the files of the branch giulia-compiler" begin
    read_paths(name) = readlines(joinpath(dirname(@__DIR__), name))
    @test read_paths("parser/compiler-groups") == [read_paths("server/groups"); filter(startswith("parser/"), read_paths("parser/groups")); "parser/NewCode.gl"; "parser/RunCode.gl"; "parser/VersionState.gl"; "parser/ProgramVersion.gl";
                                                      "parser/VersionNames.gl"; "parser/ProgramChange.gl"; "parser/ProgramEdit.gl"; "parser/ProgramQuestion.gl"; "parser/ProgramBuild.gl"]
end
