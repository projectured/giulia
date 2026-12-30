# The files: `call_system` of the language, and the functions of the library for files compared with stock Julia.

load_helpers("FileComparison", "ServerUse")

# Each function of `call_system`, also those that the library does not use. `text` is an empty folder.
const SYSTEM_TEXT = TEXT_FUNCTIONS * """
    function add_result!(results::Vector{String}, result::Int)
        push!(results, make_number_text(result))
    end

    function use_open_file(text::String)::String
        results = String[]
        path = combine_texts([text, "/file"])
        file = call_system(:open, path, 66, 420)
        add_result!(results, call_system(:pwrite, file, "0123456789", 0))
        add_result!(results, call_system(:pwrite, file, UInt8[65, 0, 66], 8))
        add_result!(results, call_system(:pwrite, file, "end", -1))
        bytes = Vector{UInt8}(undef, 6)
        add_result!(results, call_system(:pread, file, bytes, 7))
        push!(results, String(copy(bytes)))
        add_result!(results, length(bytes))
        push!(bytes, UInt8(33))
        push!(results, String(copy(bytes)))
        add_result!(results, call_system(:pread, file, bytes, 100))
        add_result!(results, length(bytes))
        add_result!(results, call_system(:ftruncate, file, 4))
        add_result!(results, call_system(:futimens, file))
        numbers = Vector{Int}(undef, 14)
        add_result!(results, call_system(:fstat, file, numbers))
        add_result!(results, numbers[8])
        rest = Vector{UInt8}(undef, 10)
        add_result!(results, call_system(:pread, file, rest, -1))
        push!(results, String(copy(rest)))
        add_result!(results, call_system(:close, file))
        add_result!(results, call_system(:close, file))
        return join_texts(results, ",")
    end

    function use_paths(text::String)::String
        results = String[]
        first = combine_texts([text, "/first"])
        second = combine_texts([text, "/second"])
        add_result!(results, call_system(:mkdir, first, 511))
        add_result!(results, call_system(:mkdir, first, 511))
        add_result!(results, call_system(:symlink, "first", second))
        names = Vector{UInt8}(undef, 5)
        add_result!(results, call_system(:scandir, text, names))
        add_result!(results, length(names))
        names = Vector{UInt8}(undef, 100)
        add_result!(results, call_system(:scandir, text, names))
        push!(results, String(copy(names)))
        target = Vector{UInt8}(undef, 5)
        add_result!(results, call_system(:readlink, second, target))
        push!(results, String(copy(target)))
        add_result!(results, call_system(:readlink, first, target))
        numbers = Vector{Int}(undef, 14)
        add_result!(results, call_system(:lstat, second, numbers))
        add_result!(results, div(numbers[3], 4096))
        add_result!(results, call_system(:stat, second, numbers))
        add_result!(results, div(numbers[3], 4096))
        add_result!(results, call_system(:unlink, second))
        add_result!(results, call_system(:rename, first, second))
        add_result!(results, call_system(:chmod, second, 448))
        add_result!(results, call_system(:rmdir, second))
        add_result!(results, call_system(:stat, second, numbers))
        name_with_zero = String(copy(UInt8[97, 0, 98]))
        add_result!(results, call_system(:unlink, name_with_zero))
        add_result!(results, call_system(:rename, second, name_with_zero))
        return join_texts(results, ",")
    end

    # An answer for an array that is too small says how much it needs.
    function use_small_array(text::String)::String
        few = Vector{Int}(undef, 3)
        results = String[]
        add_result!(results, call_system(:stat, text, few))
        add_result!(results, length(few))
        bytes = Vector{UInt8}(undef, 0)
        add_result!(results, call_system(:mkdtemp, "/tmp/XXXXXX", bytes))
        count = call_system(:getcwd, bytes)
        folder = Vector{UInt8}(undef, count)
        if call_system(:getcwd, folder) == count && length(folder) == count && length(bytes) == 0
            push!(results, "folder")
        end
        return join_texts(results, ",")
    end
    """

@testset "a call of the system" begin
    program = compile_program(SYSTEM_TEXT)
    names = ["use_open_file", "use_paths", "use_small_array"]
    call_all(call) = mktempdir(folder -> [(mkdir(joinpath(folder, name)); call(name, joinpath(folder, name))) for name in names])
    given = call_all((name, folder) -> only(run_calls(program, [name => folder])).text)
    @test given == ["10,3,3,4,7A\0B,4,7A\0B!,0,0,0,0,0,4,1,3,0,-9",
                    "0,-17,0,13,5,13,first\0second\0,5,first,-22,0,10,0,4,0,0,0,0,-2,-4096,-4096", "14,3,11,folder"]
    # The tests of the library stand on the `call_system` of stock Julia.
    julia_module = define_in_julia(SYSTEM_TEXT)
    @test given == call_all((name, folder) -> Base.invokelatest(() -> getglobal(julia_module, Symbol(name))(folder)))
end

@testset "the functions for files give what those of Julia give" begin
    result = compare_files(MersenneTwister(1), 40, 40)
    @test result.different == 0
    @test result.thrown > 300
end

@testset "the text of a `SystemError` is that of Julia for each number" begin
    text = """
        function describe_exception(exception::Exception)::String
            io = IOBuffer()
            showerror(io, exception)
            return String(Base.take!(io))
        end

        function describe_numbers(prefix::String)::String
            lines = String[]
            numbers = [99999, 2147483647, -2147483648]
            for number in -3:140
                push!(numbers, number)
            end
            for number in numbers
                push!(lines, describe_exception(SystemError(prefix, Int32(number), nothing)))
            end
            return join(lines, "\\n")
        end

        function describe_values(prefix::String)::String
            lines = String[]
            for value in Any["more", 5, 1.5, :name, 'c', "", (1, "a"), nothing]
                push!(lines, describe_exception(SystemError(prefix, Int32(2), value)))
                push!(lines, describe_exception(SystemError(prefix, Int32(41), value)))
            end
            return join(lines, "\\n")
        end
        """
    program = compile_program(FILE_LIBRARY * "\n" * text)
    julia_module = define_in_julia(text)
    for (name, count) in ("describe_numbers" => 147, "describe_values" => 16), prefix in ("opening file \"a\"", "")
        given = split(only(run_calls(program, [name => prefix])).text, '\n')
        expected = split(Base.invokelatest(() -> getglobal(julia_module, Symbol(name))(prefix)), '\n')
        @test length(given) == length(expected) == count
        @test filter(pair -> pair[1] != pair[2], collect(zip(given, expected))) == []
    end
end

# The random calls reach these cases only at times.
@testset "a name in a folder without the right to write, and a move whose start goes away with the old target" begin
    make_tree = [("mkdir", "a", ""), ("write", "a/c", "x"), ("write", "b", "x")]
    for (actions, expected) in (
        ([make_tree; ("chmod", "a", ""); ("tempname", "a", "")], "tempname: true true false"),
        ([make_tree; ("mv with force", "a/../b", "a")], "mv with force: IOError copyfile: no such file or directory (ENOENT) -2"),
        ([make_tree; ("mv with force", "a/c", "a")], "mv with force: ArgumentError 'FOLDER/a' contains 'FOLDER/a/c', so it cannot be removed before moving."))
        logs = run_three_ways(actions)
        @test allequal(logs)
        @test split(first(logs), '\n')[length(actions)] == expected
    end
end

@testset "the errors of a call of the system" begin
    ask(value) = ask_about("function f(n::Int, text::String, bytes::Vector{UInt8})\n $value\n return n\nend")
    find_message(value) = last(only(find_errors(ask(value))))
    for value in ("x = call_system()", "x = call_system(text)", "x = call_system(:fork)", "x = call_system(\"open\", text, 0, 0)", "x = call_system(:ope, text, 0, 0)")
        @test_throws "write `call_system(:name, values...)` with a function of Linux" ask(value)
    end
    @test_throws "`call_system(:open, …)` takes 3 values behind the name" ask("x = call_system(:open, text)")
    @test_throws "`call_system(:getcwd, …)` takes 1 values behind the name" ask("x = call_system(:getcwd)")
    @test occursin("`call_system(:open, …)` needs String, ", find_message("x = call_system(:open, n, 0, 0)"))
    @test occursin("`call_system(:open, …)` needs Int, ", find_message("x = call_system(:open, text, 0, text)"))
    @test occursin("`call_system(:pread, …)` needs Vector{UInt8}, ", find_message("x = call_system(:pread, n, text, 0)"))
    @test find_errors(ask("x = call_system(:pwrite, n, text, 0) + call_system(:pwrite, n, bytes, 0)")) == []
end

@testset "the compiler knows what a call of the system can do" begin
    find_messages(body) = map(last, find_errors(ask_about("function f(n::Int, bytes::Vector{UInt8})\n $body\n return n\nend")))
    outside, memory = "`call_system` has an effect outside of the program", "`call_system` changes the memory of the run"
    for (word, body, reason) in (
        ("no_outside_effect", "x = call_system(:pwrite, n, bytes, 0)", outside), ("no_outside_effect", "x = call_system(:pread, n, bytes, 0)", nothing), ("same_result", "x = call_system(:close, n)", "`call_system` can give another result each time"),
        ("reads_only", "x = call_system(:close, n)", memory), ("reads_only", "x = call_system(:pwrite, n, bytes, 0)", nothing),
        ("reads_only", "x = call_system(:pread, n, bytes, 0)", memory), ("ends", "x = call_system(:close, n)", "`call_system` can wait for the outside"),
        ("throws_nothing", "x = call_system(:close, n)", nothing), ("makes_nothing", "x = call_system(:close, n)", nothing))
        @test (word, body, find_messages("keeps($word)\n $body")) == (word, body, reason === nothing ? [] : ["`f(Int, Vector{UInt8})` keeps `$word`, and $reason"])
    end
    @test find_messages("requires(call_system(:close, n) == 0)\n") == ["a `requires` keeps `reads_only` of `condition`, and $memory"]
    @test find_messages("requires(call_system(:ftruncate, n, 0) == 0)\n") == ["a `requires` keeps `no_outside_effect` of `condition`, and $outside"]
end

@testset "a run breaks a declaration at the calls of the system that the compiler names" begin
    # The compiler does not know which function `action` is, so only the run can see the call.
    values = [("open", "path, 0, 0"), ("openread", "path"), ("close", "99"), ("pread", "99, bytes, 0"), ("pwrite", "99, bytes, 0"), ("pwrite", "99, path, 0"), ("ftruncate", "99, 0"),
              ("futimens", "99"), ("stat", "path, numbers"), ("lstat", "path, numbers"), ("fstat", "99, numbers"), ("getmode", "path"), ("getlinkmode", "path"), ("getsize", "path"),
              ("scandir", "path, bytes"), ("readlink", "path, bytes"), ("realpath", "path, bytes"), ("getcwd", "bytes"), ("mkdir", "path, 448"), ("rmdir", "path"),
              ("unlink", "path"), ("rename", "path, path"), ("symlink", "path, path"), ("chmod", "path, 448"), ("mkdtemp", "path, bytes"), ("getrandom", "bytes"), ("tempdir", "bytes"),
              ("poll", "99, 1"), ("write", "99, path, 0"), ("write", "99, bytes, 0"), ("print_error", "path"), ("peekinput", "bytes"), ("skipinput", "0"),
              ("fflush", ""), ("outputfile", "1"), ("lseek", "99, 0"), ("exit", "0")]
    text = join("""
        function call_$place(path::String)::String
            bytes = Vector{UInt8}(undef, 100)
            numbers = Vector{Int}(undef, 14)
            return string(call_system($(join([":$name"; filter(!isempty, [arguments])], ", "))) != 1000000)
        end
        function quiet_$place(path::String)::String
            return run_quietly(call_$place, path)
        end
        function equal_$place(path::String)::String
            return run_equally(call_$place, path)
        end
        function still_$place(path::String)::String
            return run_still(call_$place, path)
        end
        """ for (place, (name, arguments)) in enumerate(values)) * """
        function run_quietly(action::Function, path::String)::String
            declares(no_outside_effect)
            return action(path)::String
        end
        function run_equally(action::Function, path::String)::String
            declares(same_result)
            return action(path)::String
        end
        function run_still(action::Function, path::String)::String
            declares(reads_only)
            return action(path)::String
        end
        """
    program = compile_program(text; safety_level = 2)
    # Here the compiler knows the function. The calls that change files or reach the outside have an effect outside, and the others change the memory of the run. A wait does both.
    find_refused(word) = [slot in Set(first.(find_errors(ask_about(text * join("function keep_$place(path::String)::String\n declares($word)\n return call_$place(path)\nend\n"
                                                                             for place in eachindex(values)))))) for slot in ["keep_$place(String)" for place in eachindex(values)]]
    has_effect, changes_run = find_refused("no_outside_effect"), find_refused("reads_only")
    names = first.(values)
    @test unique(names[has_effect]) == ["open", "pwrite", "ftruncate", "futimens", "mkdir", "rmdir", "unlink", "rename", "symlink", "chmod", "mkdtemp", "poll", "write", "print_error", "peekinput",
                                        "skipinput", "fflush", "outputfile", "exit"]
    @test names[changes_run] == filter(!in(names[has_effect]), names)
    # What other tasks change during a wait is not known, as for a `sleep`. So the compiler takes the declaration, and the run ends at the call.
    changes_run[names .== "poll"] .= true
    for has_test_clock in (false, true)
        # No path of the calls exists.
        run_all(kind) = [result.text for result in run_calls(program, ["$(kind)_$place" => "/tmp/giulia-test/none/XXXXXX" for place in eachindex(values)]; has_test_clock)]
        @test run_all("quiet") == map(is_refused -> is_refused ? "`run_quietly(Function, String)` declares `no_outside_effect`, and its run called the function `call_system`" : "true", has_effect)
        # `exit` changes no memory. It ends the run where nothing refuses it.
        @test run_all("still") == map((is_refused, name) -> is_refused ? "`run_still(Function, String)` declares `reads_only`, and its run changed the memory of the run with `call_system`" :
                                                            name == "exit" ? "`exit(0)` ended the run" : "true", changes_run, names)
        @test unique(run_all("equal")) == ["`run_equally(Function, String)` declares `same_result`, and its run called the function `call_system`"]
    end
end
