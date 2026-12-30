# The seed: only the program of a server gives a seed, a build keeps each file of it whose bytes stay the same, and its numbers have no gap. A server from a seed with the tables of its calls takes samples of its processes.
# `CloneTest` starts a clone from the seed in git.

load_helpers("CloneUse")

# A server that makes two copies of its process, in the two ways of the server of Giulia, and then ends. Each copy ends by a signal. The second one does twice the work of the first one.
const SMALL_SERVER = """
    const SMALL_LIBC = "libc.so.6"
    struct ServerRound
        number::Int
    end
    function make_state()
        return ServerRound(1)
    end
    function make_line(size::Int)
        bytes = UInt8[]
        for index in 1:size
            push!(bytes, UInt8(97 + rem(index, 7)))
        end
        return bytes
    end
    function make_lines(count::Int)
        size = 0
        for round in 1:count
            size = size + length(make_line(100000))
        end
        return size
    end
    function run_first_copy()
        return make_lines(200) + 1
    end
    function run_second_copy()
        return make_lines(400) + 1
    end
    function end_copy(size::Int)
        ccall((:kill, SMALL_LIBC), Int32, (Int32, Int32), ccall((:getpid, SMALL_LIBC), Int32, ()), Int32(size - size + 9))
    end
    function wait_for_copy(process::Int32)
        status = [0]
        ccall((:waitpid, SMALL_LIBC), Int32, (Int32, Ptr{UInt8}, Int32), process, status, Int32(0))
        return status[1]
    end
    function advance(state::ServerRound)
        if state.number == 1
            process = ccall((:fork, SMALL_LIBC), Int32, ())
            if process == Int32(0)
                end_copy(run_first_copy())
            end
            wait_for_copy(process)
        elseif state.number == 2
            arguments = [0, 0, 0, 0, 17, 0, 0, 0, 0, 0, 0]
            process = Int32(ccall((:syscall, SMALL_LIBC), Int, (Int, Ptr{UInt8}, Int), 435, arguments, 88))
            if process == Int32(0)
                end_copy(run_second_copy())
            end
            wait_for_copy(process)
        else
            ccall((:_exit, SMALL_LIBC), Cvoid, (Int32,), Int32(0))
        end
        return ServerRound(state.number + 1)
    end
    """

"The code of each function of a seed by its slot. Without `sizes`, the size of the code stands before it. Else it is that of the function in `sizes`."
function read_seed_code(folder, sizes = nothing)
    code, table = read(joinpath(folder, "code")), read(joinpath(folder, "table"))
    entries = reinterpret(Int64, table[65:(64 + 16 * only(reinterpret(Int64, table[9:16])))])
    return Dict(map(1:2:length(entries)) do place
        offset = entries[place + 1]
        size = sizes === nothing ? only(reinterpret(UInt32, code[(offset - 7):(offset - 4)])) : length(sizes[entries[place]])
        return entries[place] => code[(offset + 1):(offset + size)]
    end)
end

@testset "the seed" begin
    @testset "only the program of a server gives a seed" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = "function wrap(position::Int)\n    return position\nend\n")) == 0
                code, answer = send("write-seed", "main", joinpath(folder, "seed"))
                @test code == 1
                @test contains(answer, "make_state")
                @test !isdir(joinpath(folder, "seed"))
            end
        end
    end

    @testset "a server with the tables of its calls writes the samples of each of its processes" begin
        mktempdir() do folder
            with_new_server(joinpath(folder, "store")) do send
                # The seed of a server names the code that makes a block.
                for name in ("Llvm", "CodeBlock", "CallTable", "FrameSizes")
                    @test first(send("set", "main", "server/$name.gl"; input = "function get_$(lowercase(name))()\n    return 1\nend\n")) == 0
                end
                @test first(send("set", "main"; input = SMALL_SERVER)) == 0
                servers = [mkpath(joinpath(folder, name)) for name in ("normal", "profiled")]
                foreach(server -> cp(Giulia.build_runtime(joinpath(ROOT_FOLDER, "build", "giulia")), joinpath(server, "giulia")), servers)
                normal, profiled = joinpath.(servers, "seed")
                @test first(send("write-seed", "main", normal)) == 0
                @test first(send("write-seed", "main", profiled, "--profile")) == 0
                @test !isfile(joinpath(normal, "slots"))
                code = read_seed_code(profiled)
                @test length(code) >= 8 && read_seed_code(normal, code) == code
                # Start a server that ends without a request, and return its exit code and its errors.
                run_server(server, settings...) = begin
                    errors = joinpath(folder, "errors")
                    process = open(pipeline(ignorestatus(addenv(`$(joinpath(server, "giulia")) start $(mktempdir(folder))`, settings...)); stderr = errors))
                    with_time_limit(() -> read(process, String), process)
                    wait(process)
                    return process.exitcode, read(errors, String)
                end
                samples = joinpath(folder, "samples")
                code, errors = run_server(first(servers), "GIULIA_PROFILE" => samples)
                @test code != 0 && contains(errors, "a profile needs the code that `giulia write-seed --profile` writes")
                code, errors = run_server(last(servers), "GIULIA_PROFILE" => "samples")
                @test code != 0 && contains(errors, "must be a whole path")
                @test !ispath(samples)
                for (setting, first_fields) in ("GIULIA_MEMORY_PROFILE" => r"\"taken_bytes\": \d+, \"unknown\": 0, ", "GIULIA_PROFILE" => r"\"processor_ms\": \d+, \"waiting_ms\": \d+, \"where\": {[^}]*\"unknown\": 0}, ")
                    samples = joinpath(folder, setting)
                    @test run_server(last(servers), setting => samples) == (0, "")
                    code, errors = run_server(last(servers), setting => samples)
                    @test code != 0 && contains(errors, "File exists")
                    code, answer = send("profile", samples)
                    @test code == 0
                    @test contains(answer, r"^{\"program\": 6, \"processes\": [23], \"samples\": \d+, " * first_fields * r"\"methods\": \[{\"method\": \"make_line\(Int\)\", ")
                    # The first copy goes on in the middle of `advance`, and the second one too.
                    answer = last(send("profile", samples, "--all"))
                    shares = [parse(Int, only(match(Regex("{\"method\": \"$name\", \"own\": \\d+, \"with_calls\": (\\d+)}"), answer).captures)) for name in ("run_first_copy\\(\\)", "run_second_copy\\(\\)", "advance\\(ServerRound\\)")]
                    @test shares[1] in 23:43 && shares[2] in 57:77 && shares[3] >= 98
                end
                @test startswith(last(send("profile", normal)), "usage:")
                @test first(send("set", "main"; input = "function make_state()\n    return ServerRound(3)\nend\n")) == 0
                @test first(send("profile", samples)) == 0
            end
            # Another store has another program with this number, or none.
            with_new_server(mkpath(joinpath(folder, "other"))) do send
                for number in 1:6
                    send("set", "main"; input = "function get_$number()\n    return $number\nend\n")
                end
                @test last(send("profile", joinpath(folder, "GIULIA_PROFILE"))) == "{\"error\": \"this store does not have the program of these samples\"}\n"
            end
        end
    end

    @testset "a build in an old folder gives the functions of the compiler numbers without a gap, and the other ones keep theirs" begin
        mktempdir() do folder
            path, first_server = joinpath(folder, "slots"), Giulia.FIRST_SERVER_SLOT
            write(path, "1 a()\n3 b()\n9 c()\n$first_server d()\n$(first_server + 1) e()\n$(first_server + 7) f()\n")
            numbers = Giulia.number_slots!(path, ["a()", "b()", "c()", "e()", "f()"], Set(["a()", "b()", "c()", "e()"]))
            @test (numbers["a()"], numbers["b()"], sort([numbers["c()"], numbers["e()"]]), numbers["f()"]) == (1, 3, [2, 4], first_server)
            @test Giulia.number_slots!(path, ["f()", "e()", "c()", "b()", "a()"], Set(["a()", "b()", "c()", "e()"])) == numbers
        end
    end
    @testset "a build keeps a file with the same bytes, and a process that has another one open keeps the old bytes" begin
        mktempdir() do folder
            path = joinpath(realpath(folder), "code")
            Giulia.write_file!(path, UInt8[1, 2])
            open(path) do file
                Giulia.write_file!(path, UInt8[1, 2])
                @test readlink("/proc/self/fd/$(reinterpret(Cint, fd(file)))") == path
                Giulia.write_file!(path, UInt8[3])
                @test read(file) == [1, 2] && read(path) == [3]
            end
        end
    end
end
