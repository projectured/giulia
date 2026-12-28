# The file `origins` of a program in git: a small merge that goes through git starts the next merge where it starts in one store.

load_helpers("NewStoreUse")

make_text(name, value) = "function $name(x::Int)\n    return x + $value\nend\n"
const START = make_text("wrap", 1) * make_text("size", 1) * "struct State\n    value::Int\nend\nfunction Base.length(state::State)\n    return 1\nend\n"

"""
Call a function with the commands of an agent for some stores that share a git repository. Each branch is also a branch of git. `ask` sends a command to a store, `commit`
saves a branch of a store and commits it, also with the commits of other branches as parents, and `load` brings a branch of git into a store. `read_file` gives a file
of the last commit of a branch, or "". `stores` gets the folders of the stores.
"""
function with_shared_branches(action, count; stores = String[])
    with_new_stores(count; stores) do folder, servers
        ask(store, arguments...; input = "") = String(chomp(last(servers[store](arguments...; input))))
        exists(branch) = git(folder, "branch", "--list", branch) != ""
        read_file(branch, name) = git(folder, "ls-tree", "--name-only", branch, name) == "" ? "" : git(folder, "show", "$branch:$name") * "\n"
        function commit(store, branch, parents...; start = "main")
            exists("main") && git(folder, "checkout", "-q", (exists(branch) ? (branch,) : ("-b", branch, start))...)
            answer = ask(store, "save", branch, folder)
            startswith(answer, "{\"program\"") || error(answer)
            git(folder, "add", "-A")
            tree = git(folder, "write-tree")
            words = exists("main") ? [word for parent in ("HEAD", parents...) for word in ("-p", git(folder, "rev-parse", parent))] : String[]
            git(folder, "reset", "-q", "--soft", git(folder, "commit-tree", tree, words..., "-m", branch))
            return answer
        end
        load(store, branch) = ask(store, "load", folder, branch, branch)
        action(ask, commit, load, read_file, folder)
    end
end

read_hash(read_file, branch) = chomp(read_file(branch, "hash"))
is_good(answer) = startswith(answer, "{\"program\"") && !contains(answer, "\"conflicts\"")
show_wrap(ask, store, branch) = match(r"function wrap.*?return (.*?)\n"s, ask(store, "show", branch))[1]

"The lines of the file `origins` with the name of each definition in the program in the place of its number."
function name_lines(read_file, branch)
    numbers = Dict(match[1] => match[2] for match in eachmatch(r"^(\S.*?) ([a-z][a-z0-9]{9})( .*)?$"m, read_file(branch, "numbers")))
    return [haskey(numbers, word) ? (word, hash) : ("?", hash) for (word, hash) in split.(split(read_file(branch, "origins"), '\n'; keepempty = false), r" (?=[0-9a-f]{64}$)")]
end

@testset "the file `origins`" begin
    @testset "a merge of another store starts from what came with a small merge" begin
        with_shared_branches(2) do ask, commit, load, read_file, folder
            ask(1, "set", "main"; input = START), commit(1, "main")
            @test read_file("main", "origins") == ""
            load(2, "main"), ask(2, "branch", "alice", "main")
            ask(2, "set", "alice"; input = make_text("wrap", 2) * make_text("size", 9) * "function Base.length(state::State)\n    return 2\nend"), commit(2, "alice")
            @test read_file("alice", "origins") == ""

            # The library takes two definitions, and then it changes one of them.
            load(1, "alice"), ask(1, "merge", "alice", "main", "--only", "wrap", "length")
            @test contains(commit(1, "main"), "\"written\": [\"hash\", \"main.gl\", \"origins\"]")
            # The function `wrap` and its method, the other method, and the group of the two.
            patterns = (r"^(\d+) \w{10}$"m, r"^(\d+\(Int\)) "m, r"^(length\(\d+\)) "m, r"^(\d+) \w{10} main\.gl$"m)
            words = [match(pattern, read_file("main", "numbers"))[1] for pattern in patterns]
            @test read_file("main", "origins") == join(sort!(["$word $(read_hash(read_file, "alice"))\n" for word in words]))
            @test read(setenv(`sh -c "sha256sum *.gl numbers origins | sort -k 2 | sha256sum"`, "LC_ALL" => "C", "PATH" => ENV["PATH"]; dir = folder), String)[1:64] == read_hash(read_file, "main")
            ask(1, "set", "main"; input = make_text("wrap", 3))
            @test contains(commit(1, "main"), "\"written\": [\"hash\", \"main.gl\"], \"deleted\": []")

            # Alice gets the edit without a question, and keeps her own ones.
            load(2, "main")
            @test ask(2, "merge", "main", "alice", "--only", "size") |> contains("\"result\": \"alice has a newer version\"")
            answer = ask(2, "merge", "main", "alice")
            @test is_good(answer) && contains(answer, "\"changes\": [{\"slot\": \"wrap(Int)\", \"change\": \"changed\"")
            @test show_wrap(ask, 2, "alice") == "x + 3" && contains(ask(2, "show", "alice"), "x + 9")
            # A merge of all definitions takes the place of the entries for some.
            commit(2, "alice", "main"), load(1, "alice"), ask(1, "merge", "alice", "main")
            @test read_file("alice", "origins") == "" && show_wrap(ask, 1, "main") == "x + 3"
        end
    end

    @testset "a line names the nearest program that git has" begin
        # A `collect` changes no file.
        for collects in (false, true)
            with_shared_branches(1) do ask, commit, load, read_file, folder
                collect() = collects && @test contains(ask(1, "collect"), "\"kept\"")
                ask(1, "set", "main"; input = START), commit(1, "main")
                foreach(branch -> ask(1, "branch", branch, "main"), ("alice", "bob", "carol"))
                # Git has only the start behind the program of Alice, and this is behind that of Bob for all definitions.
                ask(1, "set", "alice"; input = make_text("wrap", 2)), collect()
                ask(1, "merge", "alice", "bob", "--only", "wrap"), collect(), commit(1, "bob")
                @test read_file("bob", "origins") == ""
                # Now git has an older program of Alice, and then the last one.
                commit(1, "alice"), ask(1, "set", "alice"; input = make_text("wrap", 3)), ask(1, "merge", "alice", "bob", "--only", "wrap"), collect()
                ask(1, "set", "bob"; input = make_text("size", 4)), collect(), commit(1, "bob")
                old_hash = read_hash(read_file, "alice")
                @test unique(last.(name_lines(read_file, "bob"))) == [old_hash]
                commit(1, "alice")
                # A program that git has always gets the same files. The next one gets a line with the nearer program.
                @test contains(commit(1, "bob"), "\"written\": [], \"deleted\": []")
                ask(1, "set", "bob"; input = make_text("size", 5)), collect(), commit(1, "bob")
                @test unique(last.(name_lines(read_file, "bob"))) == [read_hash(read_file, "alice")] != [old_hash]
                # Carol takes the function from Bob. His program has the entry about that of Alice, so one line is enough.
                ask(1, "merge", "bob", "carol", "--only", "wrap"), collect(), commit(1, "carol")
                @test unique(last.(name_lines(read_file, "carol"))) == [read_hash(read_file, "bob")]
            end
        end
    end

    @testset "a method that takes a symbol whose text is no name" begin
        with_shared_branches(2) do ask, commit, load, read_file, folder
            method(text, value) = "function open_item(::Val{Symbol(\"$text\")}, place::Int)\n    return $value\nend\n"
            texts = ["test-book", "a) b"]
            ask(1, "set", "main"; input = join(method.(texts, 1))), commit(1, "main")
            @test contains(load(2, "main"), "\"errors\": []")
            ask(2, "branch", "alice", "main"), ask(2, "set", "alice"; input = join(method.(texts, 2))), commit(2, "alice")
            @test contains(load(1, "alice"), "\"errors\": []")
            ask(1, "merge", "alice", "main", "--only", "open_item(Val{Symbol(\"a) b\")}, Int)"), commit(1, "main")
            # The lines of the function and of the group stand beside that of the method.
            @test first.(name_lines(read_file, "main")) == ["1", match(r"""^(\d+\(Val\{Symbol\("a\) b"\)\}, Int\)) """m, read_file("main", "numbers"))[1], "2"]
            @test contains(load(2, "main"), "\"errors\": []") && occursin(chomp(method("a) b", 2)), ask(2, "show", "main")) && occursin(chomp(method("test-book", 1)), ask(2, "show", "main"))
        end
    end

    @testset "a load brings the program of a line later" begin
        with_shared_branches(2) do ask, commit, load, read_file, folder
            ask(1, "set", "main"; input = START), commit(1, "main")
            foreach(branch -> ask(1, "branch", branch, "main"), ("alice", "bob"))
            ask(1, "set", "alice"; input = make_text("wrap", 2)), ask(1, "set", "alice", "new.gl"; input = make_text("fresh", 1)), commit(1, "alice")
            ask(1, "merge", "alice", "bob", "--only", "wrap", "fresh"), commit(1, "bob")
            ask(1, "set", "bob"; input = make_text("wrap", 3)), commit(1, "bob")
            # The other store writes the same files, also when it does not have the program of Alice.
            load(2, "bob"), ask(2, "branch", "own", "bob"), ask(2, "set", "own"; input = make_text("size", 2)), commit(2, "own"; start = "bob")
            @test read_file("own", "origins") == read_file("bob", "origins") != ""
            load(2, "alice")
            @test is_good(ask(2, "merge", "own", "alice")) && show_wrap(ask, 2, "alice") == "x + 3"
        end
        with_shared_branches(2) do ask, commit, load, read_file, folder
            ask(1, "set", "main"; input = START), commit(1, "main")
            foreach(branch -> ask(1, "branch", branch, "main"), ("alice", "bob"))
            ask(1, "set", "alice", "new.gl"; input = make_text("fresh", 1) * make_text("other", 1)), commit(1, "alice")
            ask(1, "merge", "alice", "bob", "--only", "fresh"), commit(1, "bob")
            ask(1, "set", "alice"; input = make_text("size", 2)), commit(1, "alice")
            ask(1, "merge", "alice", "bob"), commit(1, "bob", "alice")
            # One load brings the program of Alice before the one that has a line about it. So the new function has its place from there, and it did not move.
            load(2, "bob"), git(folder, "branch", "before", "bob~1"), load(2, "before")
            @test contains(load(2, "alice"), "\"commits\": 0")
            @test !contains(ask(2, "compare", "before", "alice"), "moved")
        end
    end

    @testset "a definition that went away" begin
        with_shared_branches(2) do ask, commit, load, read_file, folder
            ask(1, "set", "main"; input = START), commit(1, "main")
            foreach(branch -> ask(1, "branch", branch, "main"), ("alice", "bob"))
            ask(1, "delete", "alice", "wrap"), commit(1, "alice")
            ask(1, "merge", "alice", "bob", "--only", "wrap"), commit(1, "bob")
            # The program has no small number for it, so the line has the long one. The group of the definition stays.
            long_numbers = [match[1] for match in eachmatch(r"^\d+(?:\(Int\))? (\w{10})$"m, read_file("main", "numbers")) if !contains(read_file("bob", "numbers"), match[1])]
            words = ["~" .* long_numbers; match(r"^(\d+) \w{10} main\.gl$"m, read_file("bob", "numbers"))[1]]
            @test read_file("bob", "origins") == join(sort!(["$word $(read_hash(read_file, "alice"))\n" for word in words])) && length(long_numbers) == 2
            load(2, "bob"), ask(2, "branch", "own", "bob"), ask(2, "set", "own"; input = make_text("size", 2)), commit(2, "own"; start = "bob")
            @test read_file("own", "origins") == read_file("bob", "origins")
        end
        with_shared_branches(2) do ask, commit, load, read_file, folder
            ask(1, "set", "main"; input = START), commit(1, "main")
            foreach(branch -> ask(1, "branch", branch, "main"), ("alice", "bob"))
            ask(1, "set", "alice"; input = make_text("size", 2)), commit(1, "alice")
            ask(1, "delete", "bob", "wrap"), ask(1, "merge", "alice", "bob"), commit(1, "bob", "alice")
            # Bob has all edits of Alice, so a definition that comes back from her gets no line. It did not move in the other store either.
            ask(1, "merge", "alice", "bob", "--only", "wrap", "--replace"), commit(1, "bob")
            @test read_file("bob", "origins") == ""
            load(2, "bob"), load(2, "alice")
            @test contains(ask(2, "compare", "alice", "bob"), "\"changes\": []")
        end
    end

    # The first program of a line can also have places of its parent, and it can be newer than the program that moved the definition.
    @testset "a definition that both parents of a merge deleted comes back to its newest place" begin
        stores = String[]
        with_shared_branches(2; stores) do ask, commit, load, read_file, folder
            make_constants(names, value) = join("const $name = $value\n" for name in names)
            save(branch; start = "main") = (commit(1, branch; start), load(2, branch))
            edit(branch, names, value; start = "main") = (ask(1, "set", branch; input = make_constants(names, value)), save(branch; start))
            branch(name, source) = foreach(store -> ask(store, "branch", name, source), 1:2)
            ask(1, "set", "main", "other.gl"; input = make_constants(("LEFT", "RIGHT"), 1)), edit("main", ["START$index" for index in 1:9], 1)
            # `main` and then `first` go on with their lines, so each other branch starts one. That of `copied` takes the small change of `first` that added `BACK`.
            branch("first", "main"), edit("main", ["START1"], 2), edit("first", ["BACK"], 1; start = "main~1")
            branch("moved", "first"), branch("copied", "first"), edit("first", ["START2"], 2)
            ask(1, "move", "moved", "BACK", "other.gl", "LEFT"), save("moved"; start = "first~1")
            edit("copied", ["START$index" for index in 3:8], 2; start = "first~1")
            branch("both", "moved"), ask(1, "set", "both"; input = make_constants(["START9"], 2))
            foreach(name -> (ask(1, "delete", name, "BACK"), save(name)), ("moved", "copied"))
            commit(1, "both", "moved"; start = "copied")
            @test contains(load(2, "both"), "\"commits\": 1, \"errors\": []")
            # The programs of the other store that gave `BACK` a place or took it away: `first`, `moved`, `copied`, the two that deleted it, and the merge.
            versions = only.(run_store_query(stores[2], "SELECT version FROM changes WHERE part = 2 AND thing IN (SELECT thing FROM changes WHERE part = 2 AND version = 0) ORDER BY program"))
            @test versions == versions[[1, 2, 1, 4, 4, 2]] && allunique(versions[[1, 2, 4]])
        end
    end

    @testset "the lines of an entry that waits" begin
        stores = String[]
        with_shared_branches(2; stores) do ask, commit, load, read_file, folder
            ask(1, "set", "main"; input = START), commit(1, "main")
            foreach(branch -> ask(1, "branch", branch, "main"), ("alice", "bob", "carol"))
            ask(1, "set", "alice"; input = make_text("wrap", 2)), commit(1, "alice")
            foreach(branch -> ask(1, "merge", "alice", branch, "--only", "wrap"), ("bob", "carol"))
            ask(1, "set", "bob"; input = make_text("size", 3)), commit(1, "bob"), ask(1, "set", "carol"; input = make_text("fresh", 1)), commit(1, "carol")
            # Two programs wait for the program of Alice. A program made from both has each line one time.
            load(2, "bob"), load(2, "carol"), load(2, "main"), ask(2, "merge", "carol", "bob"), commit(2, "bob", "carol")
            @test read_file("bob", "origins") == read_file("carol", "origins") != ""
            # The program of Bob is nearer than that of Alice, and his entry says where he got the definition.
            ask(2, "merge", "bob", "main", "--only", "wrap"), commit(2, "main")
            @test unique(last.(name_lines(read_file, "main"))) == [read_hash(read_file, "bob")]
            # A commit with the lines of its parent makes no new entry.
            count_waiting() = only(only(run_store_query(stores[2], "SELECT COUNT(*) FROM waiting_origins")))
            # Each program that the two tables name has its row in `kept`, so each `collect` keeps it.
            list_programs(query) = only.(run_store_query(stores[2], "SELECT DISTINCT program FROM $query ORDER BY 1"))
            @test list_programs("kept WHERE reason = 'origins'") == list_programs("saved_origins") && issubset(list_programs("waiting_origins"), list_programs("saved_origins"))
            ask(1, "set", "carol"; input = make_text("size", 4)), commit(1, "carol")
            count = count_waiting()
            @test load(2, "carol") |> contains("\"commits\": 1") && read_file("carol", "origins") != "" && count_waiting() == count > 0
        end
    end

    # An older version of Giulia skips the table of the entries that wait. When it loads the program of one, the entry still waits.
    @testset "a store that an older server used" begin
        with_shared_branches(1) do ask, commit, load, read_file, folder
            ask(1, "set", "main"; input = START), commit(1, "main")
            foreach(branch -> ask(1, "branch", branch, "main"), ("alice", "bob"))
            ask(1, "set", "alice"; input = make_text("wrap", 2)), commit(1, "alice")
            ask(1, "merge", "alice", "bob", "--only", "wrap"), ask(1, "set", "bob"; input = make_text("wrap", 3)), commit(1, "bob")
            mktempdir() do store
                read_rows(query) = Tuple.(run_store_query(store, query))
                entries = with_new_server(store) do send
                    foreach(branch -> send("load", folder, branch, branch), ("bob", "alice"))
                    read_rows("SELECT * FROM origins ORDER BY 1, 2, 3")
                end
                @test count(entry -> entry[3] != 0, entries) > 1 && isempty(read_rows("SELECT * FROM waiting_origins"))
                read_rows("INSERT INTO waiting_origins SELECT saves.hash, origins.program, texts.text FROM origins JOIN saves ON saves.program = origins.origin
                    JOIN texts ON texts.number = origins.definition")
                read_rows("DELETE FROM origins WHERE definition != 0")
                with_new_server(store) do send
                    @test read_rows("SELECT * FROM origins ORDER BY 1, 2, 3") == entries && isempty(read_rows("SELECT * FROM waiting_origins"))
                    @test is_good(String(last(send("merge", "bob", "alice")))) && contains(last(send("show", "alice")), "return x + 3")
                end
            end
        end
    end

    @testset "a load into a branch whose edit was taken back" begin
        with_shared_branches(2) do ask, commit, load, read_file, folder
            ask(1, "set", "main"; input = START), commit(1, "main")
            foreach(branch -> ask(1, "branch", branch, "main"), ("alice", "bob"))
            ask(1, "set", "alice"; input = make_text("wrap", 2)), commit(1, "alice"), ask(1, "merge", "alice", "bob", "--only", "wrap"), commit(1, "bob")
            load(2, "bob"), ask(2, "set", "bob"; input = make_text("size", 5)), commit(2, "bob")
            # Bob goes back to the files of the parent of this commit, which have lines.
            foreach(value -> ask(1, "set", "bob"; input = make_text("size", value)), (6, 1))
            @test contains(load(1, "bob"), "\"errors\": []") && contains(ask(1, "show", "bob"), "x + 5")
        end
    end

    @testset "two programs with the same files" begin
        with_shared_branches(2) do ask, commit, load, read_file, folder
            ask(1, "set", "main"; input = START), commit(1, "main")
            foreach(branch -> ask(1, "branch", branch, "main"), ("alice", "bob"))
            ask(1, "set", "alice"; input = make_text("wrap", 2)), commit(1, "alice")
            ask(1, "merge", "alice", "bob", "--only", "wrap"), commit(1, "bob")
            # Now Bob has all edits of Alice, and so her files. The commit does not say where they came from.
            ask(1, "set", "bob"; input = make_text("size", 2)), ask(1, "merge", "alice", "bob"), ask(1, "set", "bob"; input = make_text("size", 1)), commit(1, "bob")
            @test read_hash(read_file, "bob") == read_hash(read_file, "alice") && read_file("bob~1", "origins") != ""
            # The program that waits for these files can not be made from a program that was made from it. So its entry waits, and the next program has the line.
            load(2, "bob"), ask(2, "branch", "own", "bob"), ask(2, "set", "own"; input = make_text("size", 3)), commit(2, "own"; start = "bob")
            @test unique(last.(name_lines(read_file, "own"))) == [read_hash(read_file, "alice")]
            load(2, "alice")
            ask(2, "set", "alice"; input = make_text("wrap", 4))
            @test is_good(ask(2, "merge", "alice", "bob")) && show_wrap(ask, 2, "bob") == "x + 4"
        end
    end

    @testset "a file that no save wrote" begin
        with_shared_branches(2) do ask, commit, load, read_file, folder
            ask(1, "set", "main"; input = START), commit(1, "main"), ask(1, "branch", "alice", "main")
            ask(1, "set", "alice"; input = make_text("wrap", 2)), commit(1, "alice"), ask(1, "merge", "alice", "main", "--only", "wrap"), commit(1, "main")
            path = joinpath(folder, "origins")
            lines = readlines(path; keep = true)
            for text in ("", join(reverse(lines)), lines[1] * join(lines), "wrap $(read_hash(read_file, "alice"))\n", "~" * lines[1], chop(lines[1]; tail = 2) * "\n",
                         replace(lines[1], r"\S\n" => "x\n"), "no line\n")
                write(path, text)
                hash = read(setenv(`sh -c "sha256sum *.gl numbers origins | sort -k 2 | sha256sum"`, "LC_ALL" => "C", "PATH" => ENV["PATH"]; dir = folder), String)[1:64]
                write(joinpath(folder, "hash"), "$hash\n"), git(folder, "commit", "-q", "-a", "-m", "wrong")
                @test contains(load(2, "main"), "are no program: the file `origins` has lines that no `giulia save` writes\"}")
            end
        end
    end
end
