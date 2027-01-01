# A program takes `run_code` from the branch `giulia-compiler`, as a person does it, and the names of the compiler do not meet those of the program.
# The merge checks the whole compiler with its new names, and the build makes all its machine code, so the start of the program needs nearly the whole limit of the file. The other checks of `run_code`
# stand in `RunCodeTest` and `RunCodeStoreTest`, which take the compiler from the prepared store.

load_helpers("RunCodePrograms")

"The compiler has a struct and a function with these names too."
const NAMES_OF_COMPILER = """
    struct Node
        name::String
    end

    function get_text(node::Node, count::Int)
        return string(node.name, count)
    end
    """

"Texts with a name of the compiler, and what the program gives: its own thing, or no thing."
const TEXTS_WITH_NAMES = ["get_text(Node(name), count)" => "\"pipe3\"", "Node(\"a\")" => "Node(\"a\")", "Node(name).name" => "\"pipe\"", "apply_all(x -> get_text(Node(name), x), [1, 2])" => "Any[\"pipe1\", \"pipe2\"]",
                          "TextTable(1)" => "! UndefVarError UndefVarError: `TextTable` not defined in global scope", "make_text(count)" => "! UndefVarError UndefVarError: `make_text` not defined in global scope",
                          "LIBC" => "! UndefVarError UndefVarError: `LIBC` not defined in global scope"]

@testset "a program takes run_code from the branch giulia-compiler" begin
    mktempdir() do folder
        store, path = joinpath(folder, "store"), joinpath(folder, "run")
        mkdir(store)
        # Only the server searches less often. The program with the new code has the settings of the tests.
        with_new_server(store; search_each = get_search_of_large_server()) do send
            code, answer = send("set", "main"; input = "$RUN_CODE_PROGRAM\n$NAMES_OF_COMPILER", limit = 120)
            @test code == 0 && contains(answer, "there is no function or struct run_code; `giulia merge giulia-compiler <branch> --only run_code parse_code --with-used` brings it into a branch")
            code, answer = send("merge", "giulia-compiler", "main", "--only", "run_code", "parse_code", "parse_written_code", "convert_julia_code", "--with-used"; limit = 120)
            @test code == 0 && contains(answer, "\"errors\": []") && contains(answer, "\"blocked_count\": 0")
            code == 0 || (println(answer); return)
            # `ParseCodeTest` checks the same number in the branch `giulia-parser`. So a program can take things from both branches.
            @test read_struct_number(store, find_branch_program(send, "giulia-compiler"), "Code") == "~mpczwxw0sc"
            code, answer = send("build", "main", "answer_texts()", path; limit = 120)
            @test code == 0
            code == 0 || (println(answer); return)
            run_code_program(path) do ask
                @testset "the names of the compiler are not those of the program" begin
                    for (text, value) in TEXTS_WITH_NAMES
                        @test (text, ask(text)) == (text, value * "\n")
                        @test ask("count + 1") == "4\n"
                    end
                end
            end
        end
    end
end

@testset "the files of the branch giulia-compiler" begin
    read_paths(name) = readlines(joinpath(dirname(@__DIR__), name))
    @test read_paths("parser/compiler-groups") == [read_paths("server/groups"); filter(startswith("parser/"), read_paths("parser/groups")); "parser/NewCode.gl"; "parser/RunCode.gl"; "parser/VersionState.gl"; "parser/ProgramVersion.gl";
                                                      "parser/ProgramChange.gl"; "parser/ProgramEdit.gl"; "parser/ProgramQuestion.gl"; "parser/ProgramBuild.gl"]
end
