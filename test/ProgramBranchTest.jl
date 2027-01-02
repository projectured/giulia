# The branch of a program that writes its own executable with `build_program`: it goes on in the branch of its file, also in `main`, and in a new branch after an edit of a person.

load_helpers("ProgramEditUse")

@testset "the branch of a program that writes its own executable" begin
    mktempdir() do folder
        store, home = joinpath(folder, "store"), mkpath(joinpath(folder, "home"))
        path, start, branch = joinpath(home, "counter"), "run_step(Vector{String})", "prepared-tests"
        build_from_prepared_store(store, path; branch, program = read_project_file("test/SelfBuildingProgram.gl"), start)
        run_step(step) = readlines(addenv(Cmd(`$path $step counter`; dir = home), "GIULIA_SEARCH_EACH" => "1000000", "GIULIA_SETTINGS" => "copy limit=3"))
        read_branches() = Dict(run_store_query(store, "SELECT name, program FROM branches"))
        names = keys(read_branches())
        # This run puts the number 70 into the branch, and the file stays as it is.
        @test run_step("use") == ["42", "70"]

        # An edit of a person stays in the branch, and the program goes on from its own file in a new one.
        with_new_server(store) do send
            @test first(send("set", branch; input = "function get_number_of_person()\n    return 7\nend")) == 0
        end
        program = read_branches()[branch]
        @test run_step("next") == ["0"] && run_step("next") == ["1"]
        branches = read_branches()
        @test branches[branch] == program && setdiff(keys(branches), names) == Set(["counter-1"])

        # A file from `main` goes on there.
        run_store_query(store, "UPDATE branches SET program = $program WHERE name = 'main'")
        with_new_server(send -> (@test first(send("build", "main", start, path; limit = 120)) == 0), store)
        @test run_step("next") == ["70"] && run_step("next") == ["71"]
        branches = read_branches()
        @test branches["main"] > program && setdiff(keys(branches), names) == Set(["counter-1"])
        # An edit of a person in `main` stays there too.
        edit_main(value) = with_new_server(send -> (@test first(send("set", "main"; input = "function get_number_of_person()\n    return $value\nend")) == 0), store)
        edit_main(8)
        program = read_branches()["main"]
        @test run_step("next") == ["72"] && run_step("next") == ["73"]
        branches = read_branches()
        @test branches["main"] == program && setdiff(keys(branches), names) == Set(["counter-1", "counter-2"])

        # The branch of the file is gone, as after a script that builds a program in a branch for one time.
        with_new_server(send -> (@test first(send("delete-branch", "counter-2")) == 0), store)
        @test run_step("next") == ["74"] && run_step("next") == ["75"]
        @test setdiff(keys(read_branches()), names) == Set(["counter-1", "counter-2"])

        # Of two files with the same bytes, the one that runs gives its name to a new branch.
        with_new_server(store) do send
            for name in ("first", "second", "third")
                @test first(send("build", "main", start, joinpath(home, name); limit = 120)) == 0
            end
        end
        edit_main(9)
        @test readlines(Cmd(`$(joinpath(home, "second")) next second`; dir = home)) == ["72"]
        @test setdiff(keys(read_branches()), names) == Set(["counter-1", "counter-2", "second-1"])
    end
end
