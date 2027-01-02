# The command `load` of the server in the language: it brings the programs of a git repository into another store.

load_helpers("Example", "GitUse", "NewServerUse", "NewStoreUse")

@testset "load in the server in the language" begin
    @testset "load brings the programs of a git repository into another store" begin
        with_new_stores(2) do folder, (one, other)
            save(message = "edit") = (ask_text(one, "save", "main", folder); commit_folder(folder, message))
            ask_text(one, "set", "main"; input = EXAMPLE), ask_text(one, "set", "main", "model/other.gl"; input = "# Others.\n\n# One.\nconst OTHER = 1")
            first = save()
            @test replace(ask_text(other, "load", folder, "main"), r"\"errors\": \[.*\]" => "…") == """{"branch": "main", "program": 2, "commits": 1, …, "blocked_count": 0}\n"""
            @test has_same_main(one, other)
            # Each later commit is one edit. A branch that does not exist is made, and a commit can have a name.
            ask_text(one, "set", "main"; input = "const OTHER = 2"), save()
            ask_text(one, "rename", "main", "State", "Body"), save("rename")
            @test contains(ask_text(other, "load", folder, "main"), "\"program\": 4, \"commits\": 2")
            @test has_same_main(one, other)
            @test contains(ask_text(other, "load", folder, "old", first), "\"branch\": \"old\", \"program\": 2, \"commits\": 0") && contains(ask_text(other, "show", "old"), "State")
            @test contains(ask_text(other, "load", folder, "old", "HEAD~1"), "\"program\": 3, \"commits\": 0")
            # A commit that the program has already changes nothing.
            @test contains(ask_text(other, "load", folder, "main", "HEAD~2"), "\"program\": 4, \"commits\": 0")
            # Git takes an edit back. Its program has the files of an old one, and it was made from the new one.
            git(folder, "revert", "--no-edit", "HEAD")
            @test contains(ask_text(other, "load", folder, "main"), "\"program\": 5, \"commits\": 1") && contains(ask_text(other, "show", "main"), "State")
        end
        # One side gives `wrap` another name, and the other side writes a new call of it, in another file.
        with_new_stores(2) do folder, (one, other)
            ask_text(one, "set", "main", "a.gl"; input = "function wrap(x::Int)\n return rem(x, 100)\nend"), ask_text(one, "set", "main", "b.gl"; input = "function use()\n return wrap(5)\nend")
            ask_text(one, "save", "main", folder), commit_folder(folder), ask_text(other, "load", folder, "main")
            git(folder, "checkout", "-q", "-b", "other")
            ask_text(one, "rename", "main", "wrap", "turn"), ask_text(other, "set", "main", "c.gl"; input = "function use_again()\n return wrap(7)\nend")
            ask_text(other, "save", "main", folder), commit_folder(folder), git(folder, "checkout", "-q", "main")
            ask_text(one, "save", "main", folder), commit_folder(folder)
            @test contains(git(folder, "merge", "other"; is_refused = true), "conflict in $(Giulia.HASH_FILE)")
            @test ask_text(one, "load", folder, "theirs", "MERGE_HEAD") == make_load_answer(5, 2; branch = "theirs")
            @test ask_text(one, "load", folder, "main", "MERGE_HEAD") == string("{\"error\": \"the branch main has edits that the commit does not have; load the commit into another ",
                                                                         "branch, and bring the two together with `giulia merge`\"}\n")
            ask_text(one, "merge", "theirs", "main")
            @test contains(ask_text(one, "show", "main", "use_again"), "turn(7)")
            ask_text(one, "save", "main", folder), commit_folder(folder, "merge")
            @test contains(ask_text(other, "load", folder, "main"), "\"commits\": 3") && has_same_main(one, other)
            @test ask_text(one, "load", folder, "main") == make_load_answer(6, 2)
        end
        # The things of the second parent of a merge of git keep their places.
        with_new_stores(2) do folder, (one, other)
            ask_text(one, "set", "main"; input = "const A = 1\nconst E = 1"), ask_text(one, "save", "main", folder), commit_folder(folder), ask_text(other, "load", folder, "main")
            git(folder, "checkout", "-q", "-b", "other"), ask_text(other, "set", "main", "other.gl"; input = "struct P\n x::Int\nend"), ask_text(other, "move", "main", "A", "other.gl")
            ask_text(other, "save", "main", folder), commit_folder(folder), git(folder, "checkout", "-q", "main")
            ask_text(one, "set", "main"; input = "const B = 1\nconst C = 1\nconst D = 1"), ask_text(one, "save", "main", folder), commit_folder(folder)
            ask_text(one, "load", folder, "theirs", "other"), ask_text(one, "merge", "theirs", "main")
            git(folder, "merge", "other"; is_refused = true), ask_text(one, "save", "main", folder), commit_folder(folder, "merge")
            ask_text(other, "load", folder, "merged")
            answer = ask_text(other, "merge", "merged", "main")
            @test contains(answer, "\"change\": \"renumbered\"") && !contains(answer, "moved") && has_same_main(one, other)
        end
    end

    @testset "a file with the text of another version is refused with its first other line" begin
        with_new_stores(2) do folder, (one, other)
            long = "s"^300
            for (name, number) in zip(["a.gl", "b.gl", "c.gl", "d.gl", "e.gl"], 1:5)
                ask_text(one, "set", "main", name; input = "const ONE$number = 1\n\nconst TWO$number = 2\n\nconst LONG$number = \"$long é $long\"")
            end
            ask_text(one, "save", "main", folder), commit_folder(folder), ask_text(other, "load", folder, "main")
            # Another version of Giulia can write such a text. `write_hash` gives the files their right hash. The files have small digits behind each name, which the answer leaves out here.
            function refuse_change(names, change)
                for name in names
                    path = joinpath(folder, name)
                    text = read(path, String)
                    @test text != replace(text, change)
                    write(path, replace(text, change))
                end
                write_hash(folder), commit_folder(folder)
                answer = ask_text(other, "load", folder, "main")
                git(folder, "reset", "-q", "--hard", "HEAD~1")
                return replace(only(match(r"^{\"error\": \"the files of the commit \w+ are no program: (.*)\"}\n$", answer).captures), "\\n" => "\n", "\\\"" => "\"", r"[₀-₉]+" => "")
            end
            describe(name, number) = "$name, line 2: the file has `const TWO$number  =  2`, this version writes `const TWO$number = 2`"
            start = "another program would come from "
            wide = r"^(const TWO\d[₀-₉]*) = "m => s"\1  =  "
            @test refuse_change(["c.gl"], wide) == start * describe("c.gl", 3)
            @test refuse_change(["a.gl", "b.gl", "c.gl"], wide) == start * join([describe("a.gl", 1), describe("b.gl", 2), describe("c.gl", 3)], "\n")
            @test refuse_change(["a.gl", "b.gl", "c.gl", "d.gl", "e.gl"], wide) == start * join([describe("a.gl", 1), describe("b.gl", 2), describe("c.gl", 3), "and 2 more"], "\n")
            # The file ends with other lines than the text of this version.
            @test refuse_change(["a.gl"], r"\n$" => "") == start * "a.gl: only the end of its last line is another one"
            @test refuse_change(["a.gl"], r"\n$" => "\n\n\n") == start * "a.gl, line 4: the file has ``, this version writes no such line"
            # A long line has a part around the first other letter, and no letter is cut.
            answer = refuse_change(["a.gl"], "$long é $long\"" => "$long é $long\"  ")
            @test startswith(answer, start * "a.gl, line 3: the file has `…sss") && isvalid(answer) && ncodeunits(answer) < 600 && contains(answer, "s\"  `, this version writes `…") && endswith(answer, "s\"`")
            answer = refuse_change(["a.gl"], r"^(const LONG1[₀-₉]*) = "m => s"\1  = ")
            @test startswith(answer, start * "a.gl, line 3: the file has `const LONG1  = \"ss") && isvalid(answer) && endswith(answer, "sss…`") && ncodeunits(answer) < 600
        end
    end

    @testset "load gives a commit with the files of its parent the program of this parent" begin
        with_new_stores(2) do folder, (one, other)
            files = joinpath(folder, "library")
            save_edit(text) = (ask_text(one, "set", "main"; input = text), ask_text(one, "save", "main", files), commit_folder(folder))
            change_other_file(text) = (write(joinpath(folder, "README.md"), text); commit_folder(folder))
            # The first commits do not have the folder.
            change_other_file("first"), change_other_file("second")
            save_edit("const A = 1")
            unchanged = [change_other_file("text $number") for number in 1:3]
            # One side changes the program, and the other side another file. The merge has the files of the first side, and its second parent an older program.
            git(folder, "checkout", "-q", "-b", "side"), write(joinpath(folder, "side.md"), "side"), commit_folder(folder), git(folder, "checkout", "-q", "main")
            save_edit("const A = 2")
            git(folder, "merge", "-q", "--no-edit", "side")
            @test ask_text(other, "load", files, "main") == make_load_answer(3, 9) && has_same_main(one, other)
            for commit in unchanged
                @test ask_text(other, "load", files, "old", commit) == make_load_answer(2, 0; branch = "old")
            end
            # A commit whose files are no program is in the list `skipped`, and so is each later commit with the same files.
            path = joinpath(files, "main.gl")
            text = read(path, String)
            write(path, replace(text, "2" => "3"))
            faulty = [commit_folder(folder), change_other_file("fourth")]
            write(path, text)
            commit_folder(folder), change_other_file("fifth")
            answer = ask_text(other, "load", files, "main")
            found = collect(eachmatch(r"\"commit\": \"(\w+)\", \"error\": \"the files of the commit (\w+)( [^\"]+)\"", answer))
            @test contains(answer, "\"program\": 3, \"commits\": 4") && getindex.(found, 1) == getindex.(found, 2) == faulty && allequal(getindex.(found, 3))
        end
    end

    @testset "load refuses files that are no program, and skips them in an older commit" begin
        with_new_stores(2) do folder, (one, other)
            function refuse(arguments...)
                answer = other("load", arguments...)
                return answer[1] == 0 ? "good: $(answer[2])" : replace(answer[2], folder => "<folder>", r"\b[0-9a-f]{40}\b" => "<commit>")
            end
            mktempdir(path -> (@test contains(refuse(path, "main"), "not a git repository")))
            @test contains(refuse(joinpath(folder, "none"), "main"), "No such file or directory")
            @test refuse(folder, "main") == "{\"error\": \"git says about <folder>: \"}\n" && contains(refuse(folder, "main", "-x"), "-x is no name of a commit")
            write(joinpath(folder, "README.md"), "#"), commit_folder(folder)
            @test refuse(folder, "main") == "{\"error\": \"the commit HEAD has no program in <folder>: the file `hash` is missing\"}\n"
            ask_text(one, "set", "main"; input = "const A = 1"), ask_text(one, "save", "main", folder), commit_folder(folder)
            # A person changed a file. The next save takes this back, so the commits behind it are good.
            path = joinpath(folder, "main.gl")
            text = read(path, String)
            write(path, replace(text, "1" => "2"))
            bad = commit_folder(folder)
            @test refuse(folder, "main") == string("{\"error\": \"the files of the commit <commit> do not fit to its file `hash`; only `giulia save` writes files that a program can ",
                                                   "come from\"}\n")
            write(path, text), ask_text(one, "set", "main"; input = "const B = 1"), ask_text(one, "save", "main", folder), commit_folder(folder)
            @test ask_text(other, "load", folder, "main") == string("""{"branch": "main", "program": 3, "commits": 4, "errors": [], "blocked_count": 0, "skipped": [{"commit": "$bad", """,
                "\"error\": \"the files of the commit $bad do not fit to its file `hash`; only `giulia save` writes files that a program can come from\"}]}\n")
            @test has_same_main(one, other)
            # Files with the right hash that fit to no program.
            for (name, old, new, fault) in (("main.gl", "B", "B₁", "main.gl has a definition of"), ("main.gl", "const B", "const B + ", "main.gl, line 2: "),
                                            ("numbers", "\n", "x\n", "numbers has a wrong line: "), ("numbers", r"^\d+"m => "7", "", "numbers has a wrong line: "),
                                            ("main.gl", " = 1", "  =  1", "another program would come from main.gl, line 1: the file has `"))
                path = joinpath(folder, name)
                text = read(path, String)
                write(path, old isa Pair ? replace(text, old) : replace(text, old => new)), write_hash(folder), commit_folder(folder)
                @test contains(refuse(folder, "main"), fault)
                git(folder, "reset", "-q", "--hard", "HEAD~1")
            end
            @test ask_text(other, "load", folder, "main") == make_load_answer(3, 0)
            # The program files of a folder in the repository. The five commits are new for it, and only the last one has a program there.
            ask_text(one, "save", "main", joinpath(folder, "one")), commit_folder(folder)
            @test ask_text(other, "load", joinpath(folder, "one"), "one") == make_load_answer(3, 5; branch = "one")
        end
    end

    @testset "a copy of load that gets SIGKILL stops the load, and the store keeps each program whole" begin
        with_new_stores(1) do files, (one,)
            mktempdir() do folder
                server = start_new_server(folder)
                try
                    other(arguments...; input = "") = send_command(folder, arguments...; input)
                    # 300 functions make the write of a commit long enough to find it. Only the copy for a commit writes into the store in this load.
                    make_program(value) = join("function work_$index(x::Int)\n    return x + $(index == 1 ? value : index)\nend\n" for index in 1:300)
                    fault = r"^\{\"error\": \"a fault in the server: the process of the commit [0-9a-f]{40} ended with the signal 9\"\}\n$"
                    # A kill that came too late leaves the commits loaded, so each try has a new commit.
                    answer = (0, "")
                    for value in 1:20
                        ask_text(one, "set", "main"; input = make_program(value)), ask_text(one, "save", "main", files), commit_folder(files)
                        request = @async send_request(folder, ["load", files, "main"])
                        kill_first_writer(folder, 2, getpid(server), request)
                        answer = fetch(request)
                        occursin(fault, last(answer)) && break
                    end
                    @test occursin(fault, last(answer))
                    @test first(other("load", files, "main")) == 0
                    @test has_same_main(one, other)
                finally
                    kill(server, Base.SIGKILL)
                    wait(server)
                end
            end
        end
    end
end
