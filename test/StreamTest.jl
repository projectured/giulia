# The files that stay open: the functions of `library/stream.gl` compared with stock Julia, and the cases where stock Julia depends on its buffer or is wrong.

load_helpers("StreamComparison")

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
