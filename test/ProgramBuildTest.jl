# A program that writes its own executable with `build_program`: the file counts from run to run, a build that fails leaves it as it was, and `giulia build` gives the same bytes.

load_helpers("ProgramEditUse")

"Whether a process ends in some seconds after one Ctrl-C. The signal comes when the process used no time of a processor for 0.3 s, so it waits then."
function ends_with_stop(process, seconds)
    read_time() = (words = split(last(split(read("/proc/$(getpid(process))/stat", String), ") ")), " "); parse(Int, words[12]) + parse(Int, words[13]))
    time = -10
    while process_running(process) && read_time() > time + 1
        time = read_time()
        sleep(0.3)
    end
    kill(process, Base.SIGINT)
    return timedwait(() -> process_exited(process), seconds; pollint = 0.05) == :ok
end

"The pages of a file that are in the memory of the system, by their numbers from 1."
function list_pages_in_memory(path)
    size = filesize(path)
    marks = zeros(UInt8, cld(size, 4096))
    open(path) do file
        address = ccall(:mmap, Ptr{UInt8}, (Ptr{Cvoid}, Csize_t, Cint, Cint, Cint, Int64), C_NULL, size, 1, 1, fd(file), 0)
        ccall(:mincore, Cint, (Ptr{UInt8}, Csize_t, Ptr{UInt8}), address, size, marks) == 0 || error("can not ask for the pages of $path")
        ccall(:munmap, Cint, (Ptr{UInt8}, Csize_t), address, size)
    end
    return findall(isodd, marks)
end

"Takes the pages of a file out of the memory of the system, as they go when other programs need the memory. The file system must be on a disk."
function drop_pages(path)
    open(path) do file
        ccall(:fsync, Cint, (Cint,), fd(file)) == 0 || error("can not write $path to the disk")
        ccall(:posix_fadvise, Cint, (Cint, Int64, Int64, Cint), fd(file), 0, 0, 4)
    end
end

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

        # A start asks for the whole code at once when the file is only on the disk. This run ends at once, so it uses a small part of the compiler in its file.
        mktempdir("/var/tmp") do disk_folder
            copy = cp(path, joinpath(disk_folder, "counter"))
            @test timedwait(() -> (drop_pages(copy); isempty(list_pages_in_memory(copy))), 20; pollint = 0.1) == :ok
            @test readlines(`$copy end counter`) == []
            # The last 16 bytes of the file name the place of its list, and the words 6 and 7 of the list are the place and the size of the code.
            list = only(reinterpret(Int, bytes[end-15:end-8]))
            code_place, code_size = reinterpret(Int, bytes[list+41:list+56])
            pages = code_place÷4096+1:cld(code_place + code_size, 4096)
            @test timedwait(() -> issubset(pages, list_pages_in_memory(copy)), 20; pollint = 0.1) == :ok
        end

        @test run_step("wrong") == ["refused"] && read(path) == bytes
        # Two builds in one run, and one of another process.
        @test run_step("build", branch, start, start) == ["built", "built"] && read(path) == bytes

        # Some processes write the same path at the same time, and each of them writes a whole file.
        tasks = [@async(run_step("build", branch, start)) for _ in 1:4]
        @test all(==(["built"]), fetch.(tasks)) && read(path) == bytes && readdir(home) == ["counter"]

        # The next build takes the file that a killed one left.
        write(path * ".new", zeros(UInt8, 2 * length(bytes)))
        @test run_step("build", branch, start) == ["built"] && read(path) == bytes && readdir(home) == ["counter"]

        # A build makes its unfinished file itself, so another thing with this name ends the build and stays as it is.
        other, new_path = joinpath(folder, "other"), path * ".new"
        refusal = "{\"error\": \"can not write $path: $new_path is not a plain file of this user with one name\"}"
        write(other, "text")
        symlink(other, new_path)
        @test run_step("build", branch, start) == [refusal, ""] && read(other, String) == "text"
        rm(new_path; force = true)
        @test read(path) == bytes && readdir(home) == ["counter"]

        # One Ctrl-C stops a build that waits for another one.
        open(new_path, "w") do lock
            ccall(:flock, Cint, (Cint, Cint), fd(lock), 2)
            process = run(pipeline(Cmd(`$path build counter $branch $start`; dir = home); stdout = devnull, stderr = devnull); wait = false)
            has_ended = ends_with_stop(process, 20)
            has_ended || kill(process, Base.SIGKILL)
            @test has_ended
        end
        rm(new_path; force = true)
        @test run_step("hook", branch, start) == ["built"] && read(path) == bytes && readdir(home) == ["counter"]
        @test run_step("picture", branch, start) == ["built true"] && read(path) == bytes

        # The store is not at its place. The first call of a process says so too.
        mv(store, store * "-moved")
        reason = "{\"error\": \"new code can not run: there is no store in $store, which built this program\"}"
        @test run_step("build", branch, start) == [reason, ""] && read(path) == bytes
        mv(store * "-moved", store)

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
