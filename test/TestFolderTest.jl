# The files of a test: a folder of its own whose names, times and numbers are the same in each run, and the end of a run that names another place.

load_helpers("Example", "FileComparison", "InstanceUse", "NewServerUse", "ServerUse")

const FOLDER_TEXT = """
    # The numbers that `stat` gives for a path: the device, the inode, the mode, the links, the user, the group, the device of a device, the size, the size of a
    # block, the blocks, and the seconds and the nanoseconds of the two times.
    function show_numbers(path::String)::String
        numbers = Vector{Int}(undef, 14)
        texts = [basename(path), string(call_system(:lstat, path, numbers))]
        for number in numbers
            push!(texts, string(number))
        end
        return join(texts, " ")
    end

    function use_folder(text::String)::String
        first_lines = [show_numbers("/tmp"), show_numbers(tempdir()), show_numbers(joinpath(tempdir(), "missing"))]
        folder = mktempdir()
        lines = [tempdir(), folder, mktempdir(; prefix = "other"), tempname(), tempname(folder; suffix = ".txt")]
        path = joinpath(folder, "a.txt")
        write(path, text)
        symlink("a.txt", joinpath(folder, "link"))
        push!(lines, show_numbers(folder))
        push!(lines, show_numbers(path))
        push!(lines, show_numbers(joinpath(folder, "link")))
        sleep(1)
        write(path, "")
        push!(lines, show_numbers(path))
        push!(lines, show_numbers(folder))                  # the write of a file that exists does not change its folder
        rm(path)
        push!(lines, show_numbers(folder))
        write(path, text)
        push!(lines, show_numbers(path))                    # a new file has a new inode
        mv(path, joinpath(folder, "b.txt"))
        push!(lines, show_numbers(joinpath(folder, "b.txt")))
        push!(lines, join(readdir(folder), ","))
        symlink("../jl_1/./b.txt", joinpath(folder, "second"))
        push!(lines, realpath(joinpath(folder, "..", "jl_1", "second")))
        push!(lines, realpath(string(folder, "/../")))
        return string(join(first_lines, "\\n"), "\\n", join(lines, "\\n"))
    end

    function open_path(path::String, flags::Int)::String
        return string(call_system(:open, path, flags, 420))
    end

    # The numbers of the open files are those of the test alone, and a file that has no name any more keeps its inode.
    function use_open_files(text::String)::String
        first = joinpath(tempdir(), "first")
        second = joinpath(tempdir(), "second")
        results = [open_path(first, 66), open_path(second, 66), string(call_system(:close, 3)), open_path(first, 0), string(call_system(:close, 3)), string(call_system(:close, 3))]
        for file in [0, 1, 2, 1003, -1]
            push!(results, string(call_system(:close, file)))
        end
        numbers = Vector{Int}(undef, 14)
        call_system(:fstat, 4, numbers)
        push!(results, string(numbers[2]))
        call_system(:pwrite, 4, "abcdef", -1)
        push!(results, string(call_system(:lseek, 4, -1), " ", call_system(:lseek, 4, 2), " ", call_system(:pread, 4, Vector{UInt8}(undef, 9), -1), " ", call_system(:lseek, 99, 0)))
        rm(second)
        write(second, text)
        push!(results, string(call_system(:fstat, 4, numbers), " ", numbers[2], " ", numbers[4]))
        push!(results, string(call_system(:stat, second, numbers), " ", numbers[2]))
        return join(results, ",")
    end

    # Make a link and ask what it leads to.
    function follow_link(text::String)::String
        path = joinpath(tempdir(), "link")
        symlink(text, path)
        if readlink(path) != text || !islink(path)
            return "no link"
        end
        return string(isdir(path), " ", ispath(path))
    end

    function make_in_link(text::String)::String
        symlink(text, joinpath(tempdir(), "link"))
        return mkdir(joinpath(tempdir(), "link", "folder"))
    end

    function write_to_link(text::String)::String
        symlink(text, joinpath(tempdir(), "link"))
        return string(write(joinpath(tempdir(), "link"), "text"))
    end

    # A test can delete its own folder, which `mkpath` makes again. The function names this folder and no other one, so that a fault of the run process, which gives
    # the test the files of the machine, deletes nothing there.
    function make_folder_again(text::String)::String
        folder = "/tmp/giulia-test"
        if tempdir() != folder
            return "the call has the files of the machine"
        end
        rm(folder)
        return string(ispath(folder), " ", mkpath(joinpath(folder, "b")), " ", join(readdir(folder), ","))
    end

    function make_link_file(text::String)::String
        mkdir(joinpath(tempdir(), "folder"))
        symlink("folder/made", joinpath(tempdir(), "link"))
        sleep(1)
        write(joinpath(tempdir(), "link"), text)
        return string(mtime(joinpath(tempdir(), "folder")) - mtime(tempdir()), " ", read(joinpath(tempdir(), "folder", "made"), String))
    end

    function write_to(text::String)::String
        return string(write(text, "text"))
    end

    function write_with_catch(text::String)::String
        try
            write(text, "text")
        catch exception
            return "caught"
        end
        return "written"
    end

    function ask_for_path(text::String)::String
        return string(isfile(text))
    end

    function find_place(text::String)::String
        return tempdir()
    end

    function find_folder(text::String)::String
        return pwd()
    end

    function write_without_end(text::String)::String
        call_system(:open, joinpath(tempdir(), "large"), 66, 420)
        bytes = zeros_of(1 << 26)
        while call_system(:pwrite, 3, bytes, 0) > 0
        end
        return "a full disk"
    end

    function zeros_of(count::Int)::Vector{UInt8}
        bytes = Vector{UInt8}(undef, count)
        bytes[1] = UInt8(0)
        return bytes
    end

    # Makes folders inside each other, with a file in the last one. Each step puts the folder `top` into a new one, so no path is long.
    function make_deep_folders(text::String)::String
        top = joinpath(tempdir(), "top")
        next = joinpath(tempdir(), "next")
        mkdir(top)
        write(joinpath(top, "a.txt"), text)
        for step in 1:parse(Int, text)
            mkdir(next)
            call_system(:rename, top, joinpath(next, "a"))
            call_system(:rename, next, top)
        end
        return string(isdir(joinpath(top, "a")), " ", isfile(joinpath(top, "a.txt")))
    end

    # Makes many folders in one folder, each with a folder without rights that has a file.
    function make_many_folders(text::String)::String
        for index in 1:parse(Int, text)
            inner = joinpath(tempdir(), "wide", string(index), "a")
            mkpath(inner)
            write(joinpath(inner, "b"), "text")
            chmod(inner, 0)
        end
        return string(length(readdir(joinpath(tempdir(), "wide"))))
    end

    # Ask for a file again and again with a path that has `..`, and count the answers that are an error.
    function ask_through_parent(text::String)::String
        write(joinpath(tempdir(), "a.txt"), text)
        mkdir(joinpath(tempdir(), "folder"))
        path = joinpath(tempdir(), "folder", "..", "a.txt")
        numbers = Vector{Int}(undef, 14)
        error_count = 0
        for step in 1:parse(Int, text)
            if call_system(:stat, path, numbers) < 0
                error_count = error_count + 1
            end
        end
        return string(error_count, " errors")
    end

    # Leaves a tree with a folder without rights, and ends in one of a few ways.
    function leave_files(text::String)::String
        inner = joinpath(mktempdir(), "a", "b")
        mkpath(inner)
        write(joinpath(inner, "c"), "text")
        chmod(inner, 0)
        if text == "error"
            error("too late")
        elseif text == "crash"
            ccall((:raise, LIBC), Int32, (Int32,), Int32(6))
        elseif text == "loop"
            count = 0
            while count >= 0
                count = rem(count + 1, 1000)
            end
        end
        return "done"
    end
    """

const get_folder_program = OncePerProcess{CompiledProgram}(() -> compile_program(FILE_LIBRARY * "\n" * FOLDER_TEXT))
run_with_files(name, argument; options...) = only(run_calls(get_folder_program(), [name => argument]; has_test_clock = true, options...))

"Wait until a folder is empty, 10 s at most, and give the names in it."
function read_names_after(folder)
    timedwait(() -> isempty(readdir(folder)), 10.0; pollint = 0.01)
    return readdir(folder)
end

@testset "a test sees the same names, times and numbers in each run" begin
    first = run_with_files("use_folder", "text")
    @test split(first.text, '\n') == [
        "tmp 0 1 1 16877 1 0 0 0 4096 4096 8 1767225600 0 1767225600 0", "giulia-test 0 1 2 16877 1 0 0 0 4096 4096 8 1767225600 0 1767225600 0",
        "missing -2 0 0 0 0 0 0 0 0 0 0 0 0 0 0", "/tmp/giulia-test", "/tmp/giulia-test/jl_1", "/tmp/giulia-test/other2", "/tmp/giulia-test/jl_irSAMNbdLG",
        "/tmp/giulia-test/jl_1/jl_mRf0lxO3ht.txt", "jl_1 0 1 3 16832 1 0 0 0 4096 4096 8 1767225600 9000 1767225600 9000",
        "a.txt 0 1 4 33188 1 0 0 0 4 4096 8 1767225600 7000 1767225600 7000", "link 0 1 5 41471 1 0 0 0 5 4096 8 1767225600 8000 1767225600 8000",
        "a.txt 0 1 4 33188 1 0 0 0 0 4096 0 1767225601 11001 1767225601 11001", "jl_1 0 1 3 16832 1 0 0 0 4096 4096 8 1767225600 9000 1767225600 9000",
        "jl_1 0 1 3 16832 1 0 0 0 4096 4096 8 1767225601 12001 1767225601 12001", "a.txt 0 1 6 33188 1 0 0 0 4 4096 8 1767225601 15001 1767225601 15001",
        "b.txt 0 1 6 33188 1 0 0 0 4 4096 8 1767225601 15001 1767225601 15001", "b.txt,link", "/tmp/giulia-test/jl_1/b.txt", "/tmp/giulia-test"]
    # Another agent has another place for temporary files and other rights for a new file.
    mktempdir() do folder
        old_mask = @ccall umask(0o077::Cuint)::Cuint
        second = withenv(() -> run_with_files("use_folder", "text"), "TMPDIR" => folder)
        @ccall umask(old_mask::Cuint)::Cuint
        @test second.text == first.text
        @test read_names_after(folder) == []
    end
    @test run_with_files("use_open_files", "text").text == "3,4,0,3,0,-9,-9,-9,-9,-9,-9,1,6 2 4 -9,0 1 0,0 2"
    for (target, expected) in (("/tmp/giulia-test/x", "false false"), ("x", "false false"), (".", "true true"), ("..", "true true"), ("/", "true true"),
                               ("link", "IOError(\"stat(\\\"/tmp/giulia-test/link\\\"): too many symbolic links encountered (ELOOP)\", -40)"))
        @test (target, run_with_files("follow_link", target).text) == (target, expected)
    end
    @test run_with_files("make_folder_again", "").text == "false /tmp/giulia-test/b b"
    @test run_with_files("make_link_file", "text").text == "1.0000028610229492 text"
end

@testset "a path of another place ends the run, and no `catch` takes this end" begin
    reason(call, rest) = "a test has no effect outside of the program unless it declares `outside_effect`, and its run called `$call`$rest"
    for (name, argument, expected) in (
        ("write_to", "/tmp/other", reason("open", " with the path /tmp/other")), ("write_to", "a.txt", reason("open", " with the path $(pwd())/a.txt")),
        ("write_with_catch", "/tmp/giulia-testing/a", reason("open", " with the path /tmp/giulia-testing/a")),
        ("ask_for_path", "/dev/null", reason("getmode", " with the path /dev/null, which the kernel makes at each read")),
        ("write_to", "/tmp/giulia-test/../other/../x", reason("open", " with the path /tmp/other/../x")),
        ("follow_link", "/proc/self/root", reason("getmode", " with the path /proc/self/root, which the kernel makes at each read")),
        ("make_in_link", "..", reason("mkdir", " with the path /tmp/folder")), ("write_to_link", "/tmp/other", reason("open", " with the path /tmp/other")),
        ("write_without_end", "", "a test can write 1 GB into its files, and this run wrote more"))
        result = run_with_files(name, argument)
        @test (name, result.outcome, result.text) == (name, Giulia.stopped, expected)
    end
end

@testset "a question about another place goes to the machine" begin
    ask(name, argument) = (result = run_with_files(name, argument); (result.outcome, result.text))
    @test ask("find_folder", "") == (Giulia.passed, pwd())
    @test ask("ask_for_path", "/etc/passwd") == ask("ask_for_path", "/tmp/giulia-test/../../etc/passwd") == ask("ask_for_path", "Project.toml") == (Giulia.passed, "true")
    @test ask("ask_for_path", "/etc/none") == ask("ask_for_path", "/tmp/giulia-test/etc/passwd") == ask("ask_for_path", "none") == (Giulia.passed, "false")
    # A link of the test can lead to the machine.
    for (target, expected) in ("/etc/passwd" => "false true", "../../../../etc/" => "true true", "/etc/none" => "false false")
        @test (target, ask("follow_link", target)) == (target, (Giulia.passed, expected))
    end
end

@testset "nothing stays of the files of a test, however its run ends" begin
    for (way, outcome) in (("", Giulia.passed), ("error", Giulia.stopped), ("crash", Giulia.crashed), ("loop", Giulia.time_over))
        mktempdir() do folder
            result = withenv(() -> run_with_files("leave_files", way; time_limit = 0.3), "TMPDIR" => folder)
            @test (way, result.outcome) == (way, outcome)
            @test read_names_after(folder) == []
        end
    end
end

"Call a function while this process, and each process that it starts, can have only a count of open files, as under a service."
function with_open_file_limit(action, count)
    set_limit(limit) = run(`prlimit --pid $(getpid()) --nofile=$limit:`)
    old_limit = strip(read(`prlimit --pid $(getpid()) --nofile --output SOFT --noheadings`, String))
    set_limit(count)
    try
        return action()
    finally
        set_limit(old_limit)
    end
end

@testset "the files of a test go away at any depth and in any number, with few open files" begin
    for (name, argument, expected) in (("make_deep_folders", "1100", "true false"), ("make_deep_folders", "5000", "true false"), ("make_many_folders", "2000", "2000"))
        mktempdir() do folder
            result = with_open_file_limit(() -> withenv(() -> run_with_files(name, argument), "TMPDIR" => folder), 256)
            @test (name, result.outcome, result.text) == (name, Giulia.passed, expected)
            @test (name, read_names_after(folder)) == (name, [])
        end
    end
end

# A process that renames a file without a pause, and says when it does so. It ends with the test, and after a minute in each case.
const RENAME_PROGRAM = """
    function rename_without_pause(first, second)
        write(first, "")
        end_time = time() + 60
        round = 0
        while time() < end_time
            for step in 1:1000
                @ccall rename(first::Cstring, second::Cstring)::Cint
                @ccall rename(second::Cstring, first::Cstring)::Cint
            end
            round += 1
            round == 1 && println("ready")
        end
    end
    rename_without_pause(joinpath(ARGS[1], "first"), joinpath(ARGS[1], "second"))
    """

@testset "a path with `..` leads to its place while another process renames files" begin
    mktempdir() do folder
        process = open(`$(Base.julia_cmd()) --startup-file=no -e $RENAME_PROGRAM $folder`)
        try
            @test readline(process) == "ready"
            @test run_with_files("ask_through_parent", "200000").text == "0 errors"
            @test process_running(process)
        finally
            kill(process, Base.SIGKILL)
            wait(process)
        end
    end
end

@testset "`tempdir` is that of stock Julia for the same variables" begin
    for variables in (("TMPDIR" => "/var/tmp/", "TMP" => "/usr"), ("TMPDIR" => nothing, "TMP" => "/usr"), ("TMPDIR" => "/",), ("TMPDIR" => "/usr//",),
                      ("TMPDIR" => nothing, "TMP" => nothing, "TEMP" => nothing, "TEMPDIR" => nothing))
        withenv(variables...) do
            @test only(run_calls(get_folder_program(), ["find_place" => ""])).text == tempdir()
        end
    end
end

const SAVE_PROGRAM = """
    function save_names(folder::String, names::Vector{String})::Int
        path = joinpath(folder, "names.txt")
        write(path, join(names, "\\n"))
        return filesize(path)
    end

    function make_long(name::String)::String
        return string(name, " Smith")
    end

    function test_save()
        folder = mktempdir()
        is_saved = save_names(folder, ["Ann", make_long("Bob")]) == 13 && read(joinpath(folder, "names.txt"), String) == "Ann\\nBob Smith"
        return is_saved && readdir(folder) == ["names.txt"] && filemode(joinpath(folder, "names.txt")) == 33188
    end
    """

@testset "the compiler knows that files are an effect of a method, and that a test has files of its own" begin
    errors_of(text) = [(slot, line, message) for (slot, line, message) in find_errors(ask_about(FILE_LIBRARY * "\n" * SAVE_PROGRAM * text))]
    warnings_of(text) = [warning.message for warning in check_program(make_program(FILE_LIBRARY * "\n" * SAVE_PROGRAM * text))["test_f()"].warnings]
    @test errors_of("") == []
    @test errors_of("function f()\n declares(no_outside_effect)\n return save_names(\"\", String[])\nend") ==
          [("f()", 3, "save_names(String, Vector{String}) can have an effect outside of the program, and the method declares `no_outside_effect`")]
    @test errors_of("function f()\n declares(same_result)\n return save_names(\"\", String[])\nend") ==
          [("f()", 3, "save_names(String, Vector{String}) can give another result each time, and the method declares `same_result`")]
    @test errors_of("function f(x::Int)\n requires(call_system(:ftruncate, x, 0) == 0)\n return x\nend") ==
          [("f(Int)", 2, "a `requires` keeps `no_outside_effect` of `condition`, and `call_system` has an effect outside of the program")]
    # A C function is the stronger effect, also behind a file and a print. A task of the test has the files of the test.
    c_call = "ccall((:getppid, LIBC), Int32, ()) == 1"
    @test only(errors_of("function test_f()\n println(1)\n save_names(\"\", String[])\n return $c_call\nend"))[2:3] ==
          (4, "a test keeps `no_outside_effect` of `test` unless it declares `outside_effect`, and `ccall((:getppid, LIBC))` has an effect outside of the program")
    @test errors_of("function test_f()\n println(1)\n return fetch(@async save_names(mktempdir(), String[]))::Int == 0\nend") == []
    # The statement of a test with files says that it means the files of the machine.
    @test warnings_of("function test_f()\n declares(outside_effect)\n println(1)\n return save_names(\"/tmp\", String[]) == 0\nend") == []
    @test warnings_of("function test_f()\n return save_names(\"/tmp\", String[]) == 0\nend") == []
end

@testset "`explain` finds a difference deep in the files of a test, with few open files" begin
    program = """
        function make_deep(text::String)::Int
            call_system(:mkdir, "/tmp/giulia-test/top", 511)
            call_system(:open, "/tmp/giulia-test/top/a.txt", 66, 420)
            call_system(:pwrite, 3, text, 0)
            call_system(:close, 3)
            call_system(:mkdir, "/tmp/giulia-test/locked", 511)
            call_system(:mkdir, "/tmp/giulia-test/locked/a", 511)
            call_system(:chmod, "/tmp/giulia-test/locked", 384)
            for step in 1:600
                call_system(:mkdir, "/tmp/giulia-test/next", 511)
                call_system(:rename, "/tmp/giulia-test/top", "/tmp/giulia-test/next/a")
                call_system(:rename, "/tmp/giulia-test/next", "/tmp/giulia-test/top")
            end
            return 1
        end

        function test_deep()
            count = make_deep("Ann")
            path = "/tmp/giulia-test/top"
            for step in 1:600
                path = string(path, "/a")
            end
            return count == 1 && call_system(:getsize, string(path, "/a.txt")) == 3
        end
        """
    # `make_deep` gives the same number in the new version, and only the file differs. The names in the folder `locked` can be read, but nobody can open what
    # they name.
    new_program = replace(program, ", text, 0)" => ", \"Anne\", 0)")
    mktempdir() do place
        with_open_file_limit(256) do
            withenv("TMPDIR" => mkdir(joinpath(place, "temporary"))) do
                with_new_server(mkdir(joinpath(place, "store"))) do send
                    @test send("set", "main"; input = program)[1] == 0
                    @test contains(send("test", "main")[2], "\"passed\": 1")
                    @test send("set", "main"; input = new_program)[1] == 0
                    send("test", "main")
                    code, answer = send("explain", "main", "test_deep()")
                    @test code == 0
                    found = first(read_json_value(answer))["first_difference"]
                    @test get(found, "place", "") == "/tmp/giulia-test/top$("/a"^600)/a.txt, at byte 4"
                end
            end
            @test read_names_after(joinpath(place, "temporary")) == []
        end
    end
end

"The process under a server that runs the tests. Its copies end with it."
find_run_process(process) = first(found.id for found in list_process_tree(getpid(process)) if contains(found.command, "run-tests"))

@testset "a server keeps the result of a test with files, and both servers explain its end" begin
    long_name = replace(SAVE_PROGRAM, "\" Smith\"" => "\" Smyth\"")
    # Here `save_names` gives the same number, and only the files differ after it.
    write_line = "write(path, join(names, \"\\n\"))\n"
    in_file(edit) = replace(SAVE_PROGRAM, write_line => edit)
    expected = [("names.txt, at byte 4", "b\"Ann\\nBob Smith\"", "b\"Ann;Bob Smith\"") => in_file("write(path, join(names, \";\"))\n"),
                ("names.txt", "mode 0o644", "mode 0o600") => in_file(write_line * "chmod(path, 384)\n"),
                ("more", "nothing", "a folder") => in_file(write_line * "mkdir(joinpath(folder, \"more\"))\n"),
                ("names.txt", "a file", "nothing") => in_file("path = joinpath(folder, \"others.txt\")\n" * write_line)]
    # The same files in another way are no difference.
    in_two_steps = in_file("write(path, \"\")\n" * write_line)
    # The first comment of the library is that of a group.
    library = replace(FILE_LIBRARY, r"\A(#.*\n)+\n" => "")
    ask_all(ask) = [(@test(contains(ask("set", "main"; input = library * "\n" * text), "\"errors\": []")); ask("test", "main"); ask("explain", "main", "test_save()")) for text in [SAVE_PROGRAM; long_name; last.(expected); in_two_steps]]
    julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
    mktempdir() do place
        folder = mkdir(joinpath(place, "store"))
        temporary = mkdir(joinpath(place, "temporary"))
        withenv("TMPDIR" => temporary) do
            process = start_new_server(folder)
            send(arguments...; options...) = last(send_command(folder, arguments...; options...))
            try
                answers = ask_all(send)
                @test answers == julia_answers
                @test contains(answers[1], "\"outcome\": \"passed\"")
                difference(answer) = (found = first(read_json_value(answer))["first_difference"]; (found["call"], found["before"], found["now"]))
                @test difference(answers[2]) == ("make_long(\"Bob\")", "\"Bob Smith\"", "\"Bob Smyth\"")
                find_file_place(answer) = (found = first(read_json_value(answer))["first_difference"]; (found["place"], found["before"], found["now"], first(split(found["call"], '('))))
                for (index, ((place, before, now), _)) in enumerate(expected)
                    @test find_file_place(answers[2 + index]) == ("/tmp/giulia-test/jl_1/$place", before, now, "save_names")
                end
                @test contains(last(answers), "\"outcome\": \"passed\"")
                send("set", "main"; input = SAVE_PROGRAM)        # the store has a result of this program
                @test contains(send("test", "main"), "\"ran\": []")
                # A test that declares the effect uses the files of the machine.
                real = mkdir(joinpath(place, "real"))
                text = "function test_real()\n declares(outside_effect)\n return save_names(\"$real\", [\"Ann\"]) == 3 && tempdir() == \"$temporary\"\nend\n"
                @test contains(send("set", "main"; input = text), "\"errors\": []")
                @test contains(send("test", "main"), "\"passed\": ") && read(joinpath(real, "names.txt"), String) == "Ann"
                @test contains(send("test", "main"), "\"can_be_old_count\": 1") && contains(send("test", "main", "--again-outside"), "\"ran\": [\"test_real()\"]")
                @test read_names_after(temporary) == filter(startswith("jl_"), readdir(temporary))
                # A test that never ends has its folder until someone kills its run process.
                text = "function test_loop()\n folder = mktempdir()\n while isdir(folder)\n end\n return true\nend\n"
                task = Threads.@spawn send("set", "main"; input = text)
                has_folder() = any(startswith("giulia-"), readdir(temporary))
                @test timedwait(has_folder, 20.0; pollint = 0.002) == :ok
                ccall(:kill, Cint, (Cint, Cint), find_run_process(process), 9)
                fetch(task)
                @test timedwait(() -> !has_folder(), 10.0; pollint = 0.01) == :ok
            finally
                kill(process, Base.SIGKILL)
                wait(process)
            end
        end
    end
end
