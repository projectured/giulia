# A program that edits itself with `edit_program`: its versions are those of `giulia set`, its edits go into the branch of its file or into one that the caller names, and no edit of another agent goes away.

load_helpers("ProgramEditUse")

get_step(value) = "function get_step()\n    return $value\nend"
list_branch_names(send) = [found[1] for found in eachmatch(r"\"branch\": \"([^\"]+)\"", last(send("branches")))]

@testset "a program edits itself" begin
    mktempdir() do folder
        first_store, path = joinpath(folder, "first"), joinpath(folder, "editor")
        stores = [joinpath(folder, name) for name in ("store", "same", "other")]
        # The program edits the store of its build.
        build_from_prepared_store(stores[1], path)
        copy_store(stores[1], first_store)
        renew_stores() = foreach(store -> (rm(store; recursive = true, force = true); copy_store(first_store, store)), stores)
        renew_stores()

        @testset "the branch of a program" begin
            with_new_server(stores[1]) do send
                processes = [start_editing(path) for _ in 1:3]
                refused = edit!(processes[1], "function get_step()\n    return missing_name\nend")
                @test refused.kind == "refused" && contains(refused.text, "there is no variable or constant missing_name")
                @test edit!(processes[1], "function get_step(").kind == "refused"
                @test list_branch_names(send) == ["main", "prepared-tests", "server"]                    # a refused edit leaves no branch
                made = [edit!(processes[index], get_step(index)) for index in 1:2]
                @test [(edit.kind, edit.text) for edit in made] == [("version", "server"), ("version", "editor-1")]       # the file came from the branch `server`, and only one process finds its program there
                @test contains(edit!(processes[3], "# branch editor-1\n" * get_step(3)).text, "the branch editor-1 exists")
                @test contains(edit!(processes[3], "# branch server\n" * get_step(3)).text, "the branch server has other edits than the file of this program")
                @test edit!(processes[3], "# branch gradient\n" * get_step(3)).text == "gradient"
                @test contains(edit!(processes[3], "# branch other\n" * get_step(4)).text, "the edits of this program are in the branch gradient, and not in other")
                @test edit!(processes[3], get_step(4)).text == "gradient"
                @test list_branch_names(send) == ["editor-1", "gradient", "main", "prepared-tests", "server"]

                # Another agent changes the same definition. The conflict has the number that takes its edits into the version of the program.
                @test first(send("set", "gradient"; input = get_step(5) * "\n\nfunction use_step()\n    return get_step() + 1\nend")) == 0
                conflict = edit!(processes[3], get_step(6))
                @test conflict.kind == "refused" && contains(conflict.text, "\"conflicts\"") && contains(conflict.text, "return 5")
                merged = edit!(processes[3], "function get_more()\n    return 1\nend")
                @test merged.kind == "version" && merged.merged == merged.version + 1 && isempty(merged.taken)
                taken = edit!(processes[3], "# from $(match(r"\"program\": (\d+)", conflict.text)[1])\n" * get_step(6))
                @test taken.kind == "version" && taken.merged == 0 && taken.taken == ["get_step()", "use_step()"]
                @test find_branch_program(send, "gradient") == taken.version

                # The use in another definition has the error, and an edit of both has none.
                @test contains(edit!(processes[3], get_step("\"a\"")).text, "`+` needs two numbers")
                @test edit!(processes[3], get_step("\"a\"") * "\n\nfunction use_step()\n    return join_texts([get_step()], \"b\")\nend").kind == "version"
                @test first(send("branch-settings", "gradient", "tests=no-worse")) == 0
                @test contains(edit!(processes[3], get_step("\"c\"")).text, "the branch gradient has the setting `tests`")
                @test all(==(0), stop_editing.(processes))
            end
        end
        renew_stores()
        @testset "the functions that an edit modifies" begin
            with_new_server(stores[1]) do send
                editing = start_editing(path)
                # The program does not have the function `get_step`, so its code waits for the first call.
                @test edit!(editing, get_step(1)).modified == []
                read_text = only(part for part in split_definitions(PREPARED_EDITING_PROGRAM) if startswith(part, "function read_edit_text"))
                other = replace(read_text, "byte[1] != 4" => "byte[1] != 4 && get_step() == 1")
                first_edit = edit!(editing, other)
                @test first_edit.kind == "version" && first_edit.modified == ["read_edit_text()"]
                # The program still runs its first version, so a function that has its first text again is not modified.
                @test edit!(editing, read_text).modified == []
                @test edit!(editing, get_step(2)).modified == []
                @test edit!(editing, other).modified == ["read_edit_text()"]
                run_store_query(stores[1], "UPDATE builds SET has_readers = 0")
                @test contains(edit!(editing, get_step(3)).text, "no list of what the code of this program read")
                @test stop_editing(editing) == 0
            end
        end
        renew_stores()
        # The compiler of the program is that of the server, so the answers of the server hold in it. The new `answer_save` asks for the facts of functions that use `find_byte`, and none of these facts changes.
        @testset "an edit computes what giulia set computes" begin
            count_records(store) = only(only(run_store_query(store, "SELECT MAX(number) FROM records")))
            list_computed(store, first) = Set(run_store_query(store, "SELECT texts.text, question % $KIND_ROOM FROM records JOIN texts ON texts.number = question / $KIND_ROOM WHERE records.number > ?", first))
            find_definition(file, name) = only(part for part in split_definitions(read_project_file(file)) if startswith(part, "function $name("))
            changes = [("compiler/Edit.gl", "find_byte", "    return 0" => "    size = 0\n    return size"),
                       ("server/SaveAnswer.gl", "answer_save", "    if bound.unlisted_thing != 0" => "    is_refused = bound.unlisted_thing != 0\n    if is_refused")]
            text = join((replace(find_definition(file, name), change) for (file, name, change) in changes), "\n\n")
            contains(text, "size = 0") && contains(text, "is_refused = ") || error("the two functions have other texts now")
            counts = count_records.(stores[1:2])
            with_new_server(stores[2]) do send
                editing = start_editing(path)
                @test edit!(editing, text).kind == "version" && stop_editing(editing) == 0
                @test first(send("set", SERVER_BRANCH; input = text)) == 0
            end
            own, expected = list_computed.(stores[1:2], counts)
            @test !isempty(own) && isempty(setdiff(own, expected)) || (println(length(own), " answers, and `giulia set` computes ", length(expected)); false)
        end
        renew_stores()
        @testset "each version is that of giulia set" begin
            faults = []
            counts, _ = compare_program_edits(MersenneTwister(1), 40, path, stores; base = SERVER_BRANCH, show_fault = (text...) -> push!(faults, string(text...)))
            @test isempty(faults)
            @test counts["versions"] > 15 && counts["refused"] > 5
            # A program does not know which functions of the compiler made an answer, so each record names the whole compiler.
            numbers = [row[1] for row in run_store_query(stores[1], "SELECT number FROM texts WHERE text = ?", "$WHOLE_COMPILER\n")]
            @test length(numbers) == 1
        end
        renew_stores()
        @testset "no edit of another agent goes away" begin
            counts = compare_agents(MersenneTwister(1), 15, path, stores[1]; base = SERVER_BRANCH)
            @test counts["lost"] == 0 && counts["agent"] >= 15 && counts["program"] >= 15
        end
    end
end
