# The build of a program that took `run_code` from the branch `giulia-compiler`, and its new code: the names of the compiler do not meet those of the program. The build makes the machine code of the whole
# compiler, which needs more than half of the limit of the file. So the file starts after the merge, with a copy of the store that `RunCodeProgramTest` checks.

load_helpers("PreparedMerge")

"Texts of new code that call such a type: as a value in a list, as the type of a value, and as a function."
const TEXTS_WITH_UNUSED_TYPES = [
    "has_mark(count)" => "false"
    reduce(vcat, [["begin\n    kind = Any[$type][1]\n    kind(\"a\").text\nend" => "\"$word a\"", "typeof(Any[$type(\"b\")][1])(\"c\").text" => "\"$word c\"", "apply_all(kind -> kind(\"d\").text, [$type])" => "Any[\"$word d\"]",
                   "has_mark($type(name))" => "true"] for (type, word) in (("Tagged", "tag"), ("Checked", "checked"))])]

"Texts with a name of the compiler, and what the program gives: its own thing, or no thing."
const TEXTS_WITH_NAMES = ["get_text(Node(name), count)" => "\"pipe3\"", "Node(\"a\")" => "Node(\"a\")", "Node(name).name" => "\"pipe\"", "apply_all(x -> get_text(Node(name), x), [1, 2])" => "Any[\"pipe1\", \"pipe2\"]",
                          "TextTable(1)" => "! UndefVarError UndefVarError: `TextTable` not defined in global scope", "make_text(count)" => "! UndefVarError UndefVarError: `make_text` not defined in global scope",
                          "LIBC" => "! UndefVarError UndefVarError: `LIBC` not defined in global scope"]

@testset "a program with run_code from the branch giulia-compiler has its own names" begin
    mktempdir() do folder
        store, path = joinpath(folder, "store"), joinpath(folder, "run")
        with_merge_store(() -> copy_store(joinpath(MERGE_FOLDER, "files"), store))
        with_new_server(store; search_each = get_search_of_large_server()) do send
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
                @testset "new code calls a type whose constructor the file does not have" begin
                    for (text, value) in TEXTS_WITH_UNUSED_TYPES
                        @test (text, ask(text)) == (text, value * "\n")
                    end
                end
            end
        end
    end
end

@testset "each thing that the merge reads changes the key of its store" begin
    server_folder = dirname(get_server_program())
    key = compute_merge_key()
    @test key == compute_merge_key() && key == read_kept(MERGE_FOLDER, "key") && read_kept(MERGE_FOLDER, "problems") == ""
    @test key != withenv(compute_merge_key, "GIULIA_SETTINGS" => "copy limit=1")
    mktempdir() do folder
        for name in unique(["seed/source"; "parser/groups"; "parser/compiler-groups"; filter(!isempty, readlines(joinpath(server_folder, "parser", "compiler-groups")))])
            mkpath(dirname(joinpath(folder, name)))
            cp(joinpath(server_folder, name), joinpath(folder, name))
        end
        @test key == compute_merge_key(folder)
        for name in ("seed/source", "compiler/Parser.gl", "parser/RunCode.gl", "parser/groups")
            text = read(joinpath(folder, name), String)
            write(joinpath(folder, name), text * "\n")
            @test key != compute_merge_key(folder)
            write(joinpath(folder, name), text)
        end
    end
end
