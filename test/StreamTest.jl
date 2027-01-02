# The files that stay open: the functions of `library/stream.gl` compared with stock Julia, and the cases where stock Julia depends on its buffer or is wrong.

load_helpers("StreamComparison", "LibraryCalls")

@testset "random actions on open files give what those of Julia give" begin
    result = compare_streams(MersenneTwister(1), 40, 60)
    @test result.different == 0
    @test result.thrown > 300
end

const FIXED_TEXT = """
    struct Shelf
        count::Int
    end

    # A program adds a method to a function of the library.
    function peek(shelf::Shelf)::Int
        return shelf.count
    end

    function use_peek(path::String)::String
        write(path, "ab")
        file = open(path)
        results = string(peek(file), " ", peek(file), " ", position(file), " ", read(file, String), " ", peek(Shelf(7)))
        try
            peek(file)
        catch exception
            results = string(results, " ", exception isa EOFError)
        end
        close(file)
        return results
    end

    # The position stays, and the part that was read before goes away.
    function use_truncate(path::String)::String
        write(path, "0123456789")
        file = open(path, "r+")
        first = String(read(file, 6))
        truncate(file, 3)
        second = string(position(file), " ", eof(file), " ", filesize(file))
        write(file, "x")
        seekstart(file)
        text = read(file, String)
        close(file)
        try
            truncate(file, 0)
        catch exception
            second = string(second, " ", describe_failure(exception))
        end
        return string(first, " ", second, " ", replace_zeros(text), " ", eof(file), " ", readline(file), ".")
    end

    function replace_zeros(text::String)::String
        bytes = UInt8[]
        for index in 1:ncodeunits(text)
            push!(bytes, max_byte(codeunit(text, index)))
        end
        return String(copy(bytes))
    end

    function max_byte(byte::UInt8)::UInt8
        if byte == UInt8(0)
            return UInt8(95)
        end
        return byte
    end

    # A byte from 128 on goes away without `keep`, also behind the first part of the file.
    function use_large_byte(path::String)::String
        open(path, "w") do file
            for number in 1:40000
                write(file, UInt8(97))
            end
            write(file, UInt8[200, 98])
        end
        file = open(path)
        bytes = readuntil(file, UInt8(200))
        rest = read(file)
        seek(file, 39999)
        kept = readuntil(file, UInt8(200); keep = true)
        close(file)
        return string(length(bytes), " ", length(rest), " ", rest[1], " ", length(kept))
    end

    # A read after the end finds what came later, and a write is in the file at once.
    function use_growing_file(path::String)::String
        written = open(path, "w")
        read_file = open(path)
        results = string(readline(read_file), eof(read_file))
        println(written, "one")
        results = string(results, " ", readline(read_file), " ", eof(read_file))
        print(written, "two")
        results = string(results, " ", peek(read_file), " ", read(read_file, String), " ", repr(written) == string("IOStream(<file ", path, ">)"))
        close(written)
        close(read_file)
        return results
    end

    function use_folder(path::String)::String
        mkdir(path)
        file = open(path)
        results = string(length(read(file)), " ", eof(file))
        close(file)
        try
            open(path, "w")
        catch exception
            results = string(results, " ", describe_failure(exception) == string("SystemError opening file ", repr(path), " 21"))
        end
        return results
    end

    # A mark and a call that throws. The file closes in each case.
    function use_call(path::String)::String
        kept = IOStream[]
        results = ""
        try
            open(path, "w+") do file
                push!(kept, file)
                print(file, "one two")
                mark(seek(file, 4))
                results = string(read(file, String), " ", reset(file), " ", read(file, String))
                throw(ArgumentError("stop"))
            end
        catch exception
            results = string(results, " ", describe_failure(exception))
        end
        return string(results, " ", isopen(kept[1]), " ", read(path, String))
    end

    # The example of the document of the library, and a function that takes each `IO`.
    function copy_long_lines(from::String, to::String)
        open(to, "w") do output
            open(from) do input
                while !eof(input)
                    line = readline(input)
                    if ncodeunits(line) > 80
                        println(output, line)
                    end
                end
            end
        end
    end

    function show_size(io::IO, name::String, size::Int)
        return println(io, name, ": ", size)
    end

    function use_example(path::String)::String
        long = repeat("ab", 50)
        write(path, string("short\n", long, "\nx\n"))
        copy_long_lines(path, string(path, "2"))
        open(string(path, "2"), "a") do file
            show_size(file, "size", 3)
        end
        return string(read(string(path, "2"), String) == string(long, "\nsize: 3\n"))
    end

    # A test can have 1,000 open files.
    function use_many_files(path::String)::String
        write(path, "x")
        files = IOStream[]
        failure = ""
        while failure == "" && length(files) < 1100
            try
                push!(files, open(path))
            catch exception
                failure = describe_failure(exception)
            end
        end
        for file in files
            close(file)
        end
        file = open(path)
        text = read(file, String)
        close(file)
        return string(failure == string("SystemError opening file ", repr(path), " 24"), " ", length(files), " ", text)
    end

    # The names of two pipes, with a space between them.
    function use_pipes(paths::String)::String
        names = read_fields(paths)
        input = open(names[1])
        results = string(readline(input), "|", peek(input), "|", String(read(input, 2)), "|", readuntil(input, "ee"; keep = true), "|", read(input, String), "|", eof(input))
        try
            seek(input, 0)
        catch exception
            results = string(results, "|", describe_failure(exception))
        end
        close(input)
        open(names[2], "w") do output
            print(output, "a", 1)
            write(output, UInt8[10, 98])
        end
        return results
    end
    """

@testset "the cases where stock Julia depends on its buffer" begin
    program = compile_program(join((STREAM_LIBRARY, ACTION_TEXT, FIXED_TEXT), "\n"))
    call(name, argument; options...) = only(run_calls(program, [name => argument]; options...)).text
    expected = ["use_peek" => "97 97 0 ab 7 true", "use_truncate" => "012345 6 true 3 SystemError truncate 9 012___x true .", "use_large_byte" => "40000 1 98 2",
                "use_growing_file" => "true one true 116 two true", "use_folder" => "0 true true", "use_call" => "two 4 two ArgumentError stop false one two", "use_example" => "true"]
    mktempdir() do folder
        @test [call(name, joinpath(folder, name)) for (name, _) in expected] == last.(expected)
        input, output = joinpath(folder, "input"), joinpath(folder, "output")
        run(`mkfifo $input $output`)
        writer = run(pipeline(`printf 'one\ntwo three\nfour'`, `sh -c 'cat > "$1"' sh $input`); wait = false)
        reader = open(`cat $output`)
        @test call("use_pipes", "$input\1$output\1") == "one|116|tw|o three|\nfour|true|SystemError seek 29"
        @test read(reader, String) == "a1\nb"
        wait(writer)
    end
    # The same in a test, which has a folder of its own.
    @test [call(name, "/tmp/giulia-test/$name"; has_test_clock = true) for (name, _) in expected] == last.(expected)
    @test call("use_many_files", "/tmp/giulia-test/a"; has_test_clock = true) == "true 1000 x"
end

const TEMPORARY_TEXT = """
    # The name, the permission and the stream of a new file. The stream reads what it wrote.
    function use_new_file(folder::String)::String
        path, file = mktemp(folder)
        name = basename(path)
        results = string(dirname(path) == folder, " ", startswith(name, "jl_"), " ", length(name), " ", filesize(path), " ", Int(filemode(path)) & 511, " ", startswith(repr(file), "IOStream(<fd "),
                         " ", isreadable(file), " ", iswritable(file))
        print(file, "one two")
        seek(file, 4)
        results = string(results, " ", read(file, String), " ", position(file))
        close(file)
        other, second = mktemp(folder; cleanup = false)
        close(second)
        third, last_file = mktemp()
        close(last_file)
        return string(results, " ", read(path, String), " ", other != path, " ", length(readdir(folder)) > 1, " ", dirname(third) == tempdir(), " ", isfile(third))
    end

    # The file goes away after the call, also when the call throws, closes the stream or removes the file.
    function use_file_of_call(folder::String)::String
        paths = String[]
        results = mktemp(folder) do path, file
            push!(paths, path)
            write(file, "abc")
            flush(file)
            return string(filesize(path), " ", isopen(file))
        end
        try
            mktemp(folder) do path, file
                push!(paths, path)
                throw(ArgumentError("stop"))
            end
        catch exception
            results = string(results, " ", describe_failure(exception))
        end
        mktemp(folder) do path, file
            push!(paths, path)
            close(file)
            rm(path)
        end
        for path in paths
            results = string(results, " ", ispath(path))
        end
        return results
    end

    function use_wrong_folder(folder::String)::String
        results = String[]
        write(joinpath(folder, "file"), "x")
        for name in ["missing", "file", string("a", Char(0), "b")]
            try
                mktemp(joinpath(folder, name))
            catch exception
                push!(results, describe_failure(exception))
            end
        end
        return join(results, "|")
    end
    """

const TRUNCATE_LIBRARY = join((CALL_LIBRARY, read_groups("path.gl", "file.gl", "task.gl", "stream.gl", "write.gl", "codeunits.gl", "standard.gl", "environment.gl")), "\n")
const TRUNCATE_TEXT = """
    function describe_buffer(io)
        return string(position(io), " ", eof(io), " ", bytesavailable(io))
    end
    function name_exception(action)
        try
            action()
        catch exception
            return sprint(showerror, exception)
        end
        return "no exception"
    end
    function open_value(value)::Any
        return value
    end

    # A stream that gives its parts one after the other. The program has no `write` of it.
    mutable struct PartStream <: IO
        parts::Vector{String}
    end

    function eof(stream::PartStream)
        return isempty(stream.parts)
    end

    function readavailable(stream::PartStream)
        return Vector{UInt8}(popfirst!(stream.parts))
    end

    # The writes of a stream into a stream: the count of the bytes of each one, and then all bytes.
    function write_streams()
        output = IOBuffer()
        counts = Int[]
        started = IOBuffer("-rest")
        read(started, UInt8)
        append!(counts, [write(output, IOBuffer("bytes ")), write(output, started), write(output, PartStream(["one", "", " two"])), write(output, devnull)])
        for value in (IOBuffer(" more "), PartStream(["three"]), devnull, UInt8[1, 2], Int16[258], 1:2, Float32[], "units")
            push!(counts, write(open_value(output), open_value(value)))
        end
        path, file = mktemp()
        push!(counts, write(file, IOBuffer(repeat("line\\n", 20000))))
        close(file)
        input = open(path)
        line = readline(input)
        push!(counts, write(output, open_value(input)))
        close(input)
        rm(path)
        bytes = take!(output)
        return string(counts, " ", bytes[1:40], " ", length(bytes), " ", sum(bytes), " ", line, " ", position(output))
    end
    """

# The place in the buffer is before the new end, at it, behind it, and behind the old end.
@testset "`truncate` of a buffer and the write of a stream into another one give the bytes and the place that they give in stock Julia" begin
    bodies = ["""io = IOBuffer()
        write(io, "abcdef")
        seek(io, $place)
        same = truncate(io, $size) === io
        described = describe_buffer(io)
        write(io, "XY")
        return string(same, described, take!(io))""" for place in (0, 3, 6) for size in (0, 2, 3, 6, 8)]
    append!(bodies, ["io = IOBuffer()\n write(io, \"abc\")\n truncate(io, 0)\n write(io, \"é\", 'b')\n print(io, 12)\n return string(position(io), String(take!(io)))",
                     "io = IOBuffer()\n truncate(io, 2)\n return string(describe_buffer(io), take!(io))",
                     "return name_exception(() -> truncate(IOBuffer(), -1))", "return name_exception(() -> truncate(IOBuffer(\"abc\"), 1))"])
    # `unsafe_read` writes the bytes that the stream has before it throws an `EOFError`.
    append!(bodies, ["""io = IOBuffer("abcd")
        read(io, UInt8)
        place = ccall((:malloc, LIBC), Ptr{UInt8}, (Int,), 6)
        for index in 1:6
            unsafe_store!(place, 0x2e, index)
        end
        described = name_exception(() -> unsafe_read(io, place, $count))
        for index in 1:6
            described = string(described, " ", unsafe_load(place, index))
        end
        return string(described, " ", describe_buffer(io))""" for count in ("0", "2", "0x03", "5")])
    push!(bodies, "return write_streams()")
    @test compare_bodies(TRUNCATE_LIBRARY, TRUNCATE_TEXT, bodies; julia_head = "import Base: eof, readavailable\nconst LIBC = \"libc.so.6\"\n") == []
end

@testset "a new file that nobody needs later" begin
    program = compile_program(join((STREAM_LIBRARY, ACTION_TEXT, TEMPORARY_TEXT), "\n"))
    in_julia = define_in_julia("const IOError = Base.IOError\n" * ACTION_TEXT * TEMPORARY_TEXT)
    names = ["use_new_file", "use_file_of_call", "use_wrong_folder"]
    mktempdir() do folder
        paths = map(name -> joinpath(folder, name), [names; names .* "_in_julia"])
        foreach(mkdir, paths)
        expected = [replace(Base.invokelatest(getfield(in_julia, Symbol(name)), path), path => "folder") for (name, path) in zip(names, paths[4:6])]
        @test expected == ["true true 9 0 384 true true true two 7 one two true true true true", "3 true ArgumentError stop false false false",
                           "SystemError mktemp 2|SystemError mktemp 20|ArgumentError embedded NULs are not allowed in C strings: \"folder/a\\0b/jl_XXXXXX\""]
        @test [replace(only(run_calls(program, [name => path])).text, path => "folder") for (name, path) in zip(names, paths)] == expected
        # The same in a test, which has a folder of its own.
        @test [replace(only(run_calls(program, [name => "/tmp/giulia-test"]; has_test_clock = true)).text, "/tmp/giulia-test" => "folder") for name in names] == expected
    end
end
