# The proof with a large program and the measures of the executables: part 4 and the measures of section 9 of the plan
# `a-program-becomes-an-executable.md`. The large program is the compiler with `compile_text` of `SelfCompileTest.jl`, and the start function
# `compile_file`, which reads a file and writes what `compile_text` gives for its text.
#
#   julia --project probe/executable-measures.jl [<runs of the compiler>]
#
# Run it in a job with 8 cores, because the server compiles with each processor that its process can use. The time of a command is the time of the
# client `giulia`, from its start to its end, as for an agent.

include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("LanguageRun", "NewServerUse")

using Statistics: median

# The measures are those of a normal run, without the checks and the many searches of the memory that `Setup.jl` sets for the tests.
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL"))

const RUN_COUNT = parse(Int, get(ARGS, 1, "30"))
const COMPILE_TEXT = match(r"const COMPILE_TEXT = \"\"\"\n(.*?)\n    \"\"\""s, read(joinpath(dirname(@__DIR__), "test", "SelfCompileTest.jl"), String))[1]
const START = "compile_file(Vector{String})"

"The function that reads the input file. Measure 2 changes the text of its error, each time to a new one, so that the store has no code for it."
make_read_function(message) = """
    function read_input_file(path::String)
        file = ccall((:open, PROBE_LIBC), Int32, (Ptr{UInt8}, Int32), path, Int32(0))
        if file < Int32(0)
            error("$message")
        end
        part = UInt8[]
        for index in 1:65536
            push!(part, UInt8(0))
        end
        bytes = UInt8[]
        count = 1
        while count > 0
            count = ccall((:read, PROBE_LIBC), Int, (Int32, Ptr{UInt8}, Int), file, part, length(part))
            for index in 1:count
                push!(bytes, part[index])
            end
        end
        ccall((:close, PROBE_LIBC), Int32, (Int32,), file)
        if count < 0
            error("can not read the file")
        end
        return String(copy(bytes))
    end
    """

"The start function, and the functions of files that it needs."
const START_TEXT = """
    # group start.gl

    const PROBE_LIBC = "libc.so.6"

    function get_output_address(text::String)
        return ccall((:memcpy, PROBE_LIBC), Int, (Ptr{UInt8}, Ptr{UInt8}, Int), text, text, 0)
    end

    $(make_read_function("can not open the file"))
    function write_all_output(text::String)
        address = get_output_address(text)
        done = 0
        while done < ncodeunits(text)
            count = ccall((:write, PROBE_LIBC), Int, (Int32, Int, Int), Int32(1), address + done, ncodeunits(text) - done)
            if count <= 0
                error("can not write the output")
            end
            done = done + count
        end
        return done
    end

    function compile_file(arguments::Vector{String})::Int
        write_all_output(compile_text(read_input_file(arguments[1])))
        return 0
    end
    """

"The whole program for the store: each file of the compiler in a group of its own, then `compile_text` and the start function."
make_store_text() = join(("# group $file.gl\n" * read(joinpath(CompilerInJulia.FOLDER, "$file.gl"), String) for file in CompilerInJulia.FILES), "\n") *
                    "\n# group compile.gl\n\n" * COMPILE_TEXT * "\n" * START_TEXT

"Send a command, and return its answer and its time in milliseconds. An edit names the program that it changes, so the client asks nothing more."
function send_timed(folder, arguments...; input = "")
    answer = nothing
    time = @elapsed (answer = send_request(folder, collect(String, arguments), input))
    first(answer) == 0 || error("the command $(join(arguments, ' ')) failed: $(last(answer))")
    return last(answer), 1000 * time
end

"The number of the program of a branch, as `show` gives it."
read_branch_program(folder, branch) = something(match(r"^# program (\d+)", last(send_request(folder, ["show", branch]))), ("0",))[1]

read_program(answer) = parse(Int, match(r"\"program\": (\d+)", answer)[1])
read_compiled(answer) = parse(Int, match(r"\"compiled\": (\d+)", answer)[1])

"The median time of `count` runs of a file without arguments, from the start of its process to its end, in milliseconds."
function measure_process_time(path, count)
    times = Float64[]
    process, status = Ref{Cint}(0), Ref{Cint}(0)
    GC.@preserve path begin
        arguments, environment = Ptr{UInt8}[pointer(path), C_NULL], Ptr{UInt8}[C_NULL]
        for _ in 1:count
            start = time_ns()
            failure = ccall(:posix_spawn, Cint, (Ref{Cint}, Cstring, Ptr{Cvoid}, Ptr{Cvoid}, Ptr{Ptr{UInt8}}, Ptr{Ptr{UInt8}}),
                            process, path, C_NULL, C_NULL, arguments, environment)
            failure == 0 || error("posix_spawn gave $failure")
            ccall(:waitpid, Cint, (Cint, Ref{Cint}, Cint), process[], status, 0) == process[] || error("waitpid failed")
            push!(times, (time_ns() - start) / 1e6)
            status[] == 0 || error("$path ended with the status $(status[])")
        end
    end
    return median(times)
end

"The highest version of the C library that a file needs."
function find_highest_glibc(path)
    versions = [VersionNumber(found[1]) for found in eachmatch(r"GLIBC_(\d+\.\d+(?:\.\d+)?)", read(`objdump -T $path`, String))]
    return maximum(versions)
end

show_result(name, value, limit, holds) = println(rpad(name, 52), rpad(value, 34), rpad(limit, 14), holds ? "holds" : "DOES NOT HOLD")

function measure_executables()
    mktempdir() do folder
        input = joinpath(folder, "compiler.gl")
        write(input, CompilerInJulia.SOURCE)
        server_time = @elapsed (server = start_new_server(folder))
        try
            # Measure 3 and 4: a file that only gives a number, on a branch of its own.
            send_timed(folder, "branch", "zero", "main")
            first(send_command(folder, "set", "zero"; input = "function give_zero()::Int\n    return 0\nend\n")) == 0 || error("the set of give_zero failed")
            zero = joinpath(folder, "zero")
            send_timed(folder, "build", "zero", "give_zero()", zero)

            # Measure 1: the compiler in a new store.
            answer, set_time = send_timed(folder, "set", "main", "--from", read_branch_program(folder, "main"); input = make_store_text())
            program = read_program(answer)
            compiler = joinpath(folder, "compile")
            answer, build_time = send_timed(folder, "build", "main", START, compiler)
            first_compiled = read_compiled(answer)

            # Part 4 and measure 5: the file against the code of the tests.
            compiled = compile_program(CompilerInJulia.SOURCE * COMPILE_TEXT)
            expected = only(run_calls(compiled, [("compile_text", CompilerInJulia.SOURCE)]; memory_limit = 2^32))
            expected.outcome == Giulia.passed || error("the code of the tests gave $(expected.outcome): $(expected.text)")
            output = read(`$compiler $input`, String)
            file_times, test_times = Float64[], Float64[]
            for _ in 1:RUN_COUNT
                push!(file_times, 1000 * @elapsed read(`$compiler $input`))
                push!(test_times, 1000 * @elapsed run_calls(compiled, [("compile_text", CompilerInJulia.SOURCE)]; memory_limit = 2^32))
            end

            # Measure 2: a build after an edit of one function that the start function reaches, and a build without an edit.
            kept_times, edit_times, build_times, edit_compiled = Float64[], Float64[], Float64[], Int[]
            for index in 1:RUN_COUNT
                push!(kept_times, last(send_timed(folder, "build", "main", START, compiler)))
                message = "can not open the file, edit $index"
                answer, time = send_timed(folder, "set", "main", "--from", string(program); input = make_read_function(message))
                program = read_program(answer)
                push!(edit_times, time)
                answer, time = send_timed(folder, "build", "main", START, compiler)
                push!(build_times, time)
                push!(edit_compiled, read_compiled(answer))
            end

            println("the server starts in a new store in $(round(server_time; digits = 2)) s; the store has $(round(filesize(joinpath(folder, "store.sqlite")) / 2^20; digits = 1)) MB")
            println("the file of the compiler has $(filesize(compiler)) bytes; its output has $(ncodeunits(output)) bytes\n")
            println(rpad("", 52), rpad("found", 34), rpad("limit", 14))
            show_result("part 4: the same bytes as the code of the tests", output == expected.text ? "equal" : "DIFFERENT", "equal", output == expected.text)
            show_result("1. first build of the compiler (set + build)", "$(round(Int, set_time)) + $(round(Int, build_time)) ms, $first_compiled compiled",
                        "2,000 ms", set_time + build_time <= 2000)
            show_result("2. build after an edit of one function", "$(round(median(build_times); digits = 1)) ms, $(median(edit_compiled)) compiled",
                        "50 ms", median(build_times) <= 50)
            println(rpad("   the set of this edit", 52), round(median(edit_times); digits = 1), " ms")
            println(rpad("   a build without an edit", 52), round(median(kept_times); digits = 1), " ms")
            show_result("3. size of a file that only gives a number", "$(filesize(zero)) bytes", "60,000 bytes", filesize(zero) <= 60_000)
            zero_time, true_time = measure_process_time(zero, 1000), measure_process_time("/bin/true", 1000)
            show_result("4. start to end of this file, median of 1,000", "$(round(zero_time; digits = 3)) ms (/bin/true $(round(true_time; digits = 3)) ms)",
                        "1 ms", zero_time <= 1)
            ratio = median(file_times) / median(test_times)
            show_result("5. the compiler as a file, median of $RUN_COUNT",
                        "$(round(Int, median(file_times))) ms against $(round(Int, median(test_times))) ms", "5 % slower", ratio <= 1.05)
            println(rpad("   the file against the code of the tests", 52), round(100 * (ratio - 1); digits = 1), " %")
            version = find_highest_glibc(get_runtime_path())
            show_result("6. the highest version of the C library", "GLIBC_$version", "2.35", version <= v"2.35")
        finally
            kill(server, Base.SIGKILL)
            wait(server)
        end
    end
end

measure_executables()
