# A program that writes its own executable with `build_program`: the file counts from run to run, a build that fails leaves it as it was, and `giulia build` gives the same bytes.

load_helpers("ProgramEditUse")

@testset "a program writes its own executable" begin
    mktempdir() do folder
        store, home = joinpath(folder, "store"), mkpath(joinpath(folder, "home"))
        path, start = joinpath(home, "counter"), "run_step(Vector{String})"
        build_from_prepared_store(store, path; branch = "prepared-tests", program = read_project_file("test/SelfBuildingProgram.gl"), start)
        # No server has the store open, and the working folder is not that of the store. So the short path is that of this folder.
        run_step(step, words...) = readlines(addenv(Cmd(`$path $step counter $words`; dir = home), "GIULIA_SEARCH_EACH" => "1000000", "GIULIA_SETTINGS" => "copy limit=3"))

        read_branches() = Dict(run_store_query(store, "SELECT name, program FROM branches"))
        names = keys(read_branches())
        sizes = Int[]
        for number in 0:3
            @test run_step("next") == [string(number)]
            push!(sizes, filesize(path))
        end
        # The part of the compiler comes from the file that runs, and only one time.
        @test allequal(sizes)
        # Each run goes on in the branch that the file came from.
        branch = "prepared-tests"
        @test keys(read_branches()) == names
        bytes = read(path)

        @test run_step("wrong") == ["refused"] && read(path) == bytes
        # Two builds in one run, and one of another process.
        @test run_step("build", branch, start, start) == ["built", "built"] && read(path) == bytes

        # Some processes write the same path at the same time, and each of them writes a whole file.
        tasks = [@async(run_step("build", branch, start)) for _ in 1:4]
        @test all(==(["built"]), fetch.(tasks)) && read(path) == bytes && readdir(home) == ["counter"]

        # The next build takes the file that a killed one left.
        write(path * ".new", zeros(UInt8, 2 * length(bytes)))
        @test run_step("build", branch, start) == ["built"] && read(path) == bytes && readdir(home) == ["counter"]

        with_new_server(store) do send
            @test first(send("build", branch, start, path * "-of-server"; limit = 120)) == 0
            @test read(path * "-of-server") == bytes
            send("branch", "broken", branch)
            send("set", "broken"; input = "function start_wrong()\n    return missing_word\nend")
            missing_folder = joinpath(home, "missing", "counter")
            for (name, text) in [("no-branch", start), (branch, "start_wrong()"), (branch, "describe_build(String, String, String)"), ("broken", "start_wrong()")]
                code, answer = send("build", name, text, path)
                @test code != 0 && first(run_step("build", name, text)) == chomp(answer)
            end
            @test first(readlines(`$path build $missing_folder $branch $start`)) == "{\"error\": \"can not write $missing_folder: No such file or directory\"}"
            @test read(path) == bytes && readdir(home) == ["counter", "counter-of-server"]

            # The store keeps the program of the file, because it knows the whole path of the file.
            @test first(send("collect"; limit = 120)) == 0
        end
        @test run_step("use") == ["42", "70"]

        # An edit of a person stays in the branch, and the program goes on from its own file in a new one.
        with_new_server(store) do send
            @test first(send("set", branch; input = "function get_number_of_person()\n    return 7\nend")) == 0
            @test first(send("delete-branch", "broken")) == 0
        end
        program = read_branches()[branch]
        @test run_step("next") == ["4"] && run_step("next") == ["5"]
        branches = read_branches()
        @test branches[branch] == program && setdiff(keys(branches), names) == Set(["counter-1"])

        # A file from `main` gets a branch of its own.
        run_store_query(store, "UPDATE branches SET program = $program WHERE name = 'main'")
        with_new_server(send -> (@test first(send("build", "main", start, path; limit = 120)) == 0), store)
        @test run_step("next") == ["70"] && run_step("next") == ["71"]
        branches = read_branches()
        @test branches["main"] == program && setdiff(keys(branches), names) == Set(["counter-1", "counter-2"])

        # The branch of the file is gone, as after a script that builds a program in a branch for one time.
        with_new_server(send -> (@test first(send("delete-branch", "counter-2")) == 0), store)
        @test run_step("next") == ["72"] && run_step("next") == ["73"]
        @test setdiff(keys(read_branches()), names) == Set(["counter-1", "counter-2"])
    end
end
