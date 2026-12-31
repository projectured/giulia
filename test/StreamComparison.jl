# Random actions on files that stay open, compared with stock Julia. The actions open two files again and again, one small and one with more bytes than a read takes at a
# time, and read, write and move in them. The log has the result or the exception of each action with the position after it, and at the end the bytes of both files.

load_helpers("FileComparison")

const STREAM_LIBRARY = join((FILE_LIBRARY, "struct EOFError <: Exception\nend", read_library_file("stream.gl")), "\n")

const STREAM_ACTION_TEXT = """
    function describe_stream_failure(exception)::String
        if exception isa EOFError
            return "EOFError"
        elseif exception isa InexactError
            return "InexactError"
        end
        return describe_failure(exception)
    end

    # A short text, or the size of a long one with a number that depends on each byte.
    function describe_text(text::String)::String
        if ncodeunits(text) < 60
            return text
        end
        sum = 0
        for index in 1:ncodeunits(text)
            sum = (sum * 31 + Int(codeunit(text, index))) % 1000003
        end
        return string(ncodeunits(text), " bytes, ", sum)
    end

    function describe_bytes(bytes::Vector{UInt8})::String
        return describe_text(String(copy(bytes)))
    end

    function describe_lines(lines::Vector{String})::String
        return string(length(lines), " lines: ", describe_text(join(lines, "|")))
    end

    function describe_state(stream::IOStream)::String
        if isopen(stream)
            return string(" @", position(stream))
        end
        return " closed"
    end

    function open_with_keywords(path::String, number::Int)::IOStream
        if number == 0
            return open(path; read = true)
        elseif number == 1
            return open(path; write = true, create = false)
        elseif number == 2
            return open(path; read = false, write = true, truncate = false)
        elseif number == 3
            return open(path; read = true, write = true, create = true)
        elseif number == 4
            return open(path; truncate = true, read = true)
        elseif number == 5
            return open(path; read = false)
        elseif number == 6
            return open(path; append = true, truncate = true)
        end
        return open(path; read = true, truncate = false, append = false)
    end

    # Julia keeps a byte from 128 on at the end of a `readuntil` without `keep`, when its buffer did not have the byte before.
    function find_plain_byte(text::String)::UInt8
        return codeunit(text, 1) & UInt8(127)
    end

    function read_stream(stream::IOStream, name::String, number::Int, text::String)::String
        if name == "eof"
            return string(eof(stream))
        elseif name == "peek"
            return string(Int(peek(stream)))
        elseif name == "peek a character" && isopen(stream)
            return string(reinterpret(UInt32, peek(stream, Char)), " ", position(stream))
        elseif name == "read a character"
            return string(reinterpret(UInt32, read(stream, Char)))
        elseif name == "read"
            return describe_text(read(stream, String))
        elseif name == "read bytes"
            return describe_bytes(read(stream))
        elseif name == "read a part"
            return describe_bytes(read(stream, number))
        elseif name == "readline"
            return describe_text(readline(stream))
        elseif name == "readline with its end"
            return describe_text(readline(stream; keep = true))
        elseif name == "readlines"
            return describe_lines(readlines(stream))
        elseif name == "readlines with ends"
            return describe_lines(readlines(stream; keep = true))
        elseif name == "readuntil a byte"
            return describe_bytes(readuntil(stream, find_plain_byte(text)))
        elseif name == "readuntil with a byte"
            return describe_bytes(readuntil(stream, find_plain_byte(text); keep = true))
        elseif name == "readuntil a character"
            return describe_text(readuntil(stream, 'é'))
        elseif name == "readuntil a text"
            return describe_text(readuntil(stream, text))
        end
        return describe_text(readuntil(stream, text; keep = true))
    end

    function move_in_stream(stream::IOStream, name::String, number::Int)::String
        if name == "seek"
            return string(seek(stream, number) === stream)
        elseif name == "seekstart"
            seekstart(stream)
        elseif name == "seekend"
            seekend(stream)
        elseif !isopen(stream)
            # What Julia gives for a position in a closed file depends on what is left of its last read.
            return "closed"
        elseif name == "skip"
            # In a file that is only open for writes, Julia reads the bytes that wait in its buffer after a `skip` to a place before them.
            flush(stream)
            skip(stream, number)
        elseif name == "mark"
            return string(mark(stream), " ", ismarked(stream))
        elseif name == "reset"
            return string(reset(stream), " ", ismarked(stream))
        elseif name == "unmark"
            return string(unmark(stream), " ", ismarked(stream))
        end
        return "moved"
    end

    # After a read, `truncate` of Julia to a size before the position leaves a wrong size of its buffer, and later reads give bytes from outside of it, also in a closed file.
    # At the start of the file it is right. For a number below 0, Julia throws and keeps the lock of the file.
    function truncate_stream(stream::IOStream, size::Int)::String
        if !isopen(stream)
            return "closed"
        end
        place = position(stream)
        seekstart(stream)
        try
            return string(truncate(stream, size) === stream)
        finally
            seek(stream, place)
        end
    end

    function change_stream(stream::IOStream, name::String, number::Int, text::String)::String
        if name == "write"
            return string(write(stream, text))
        elseif name == "write a byte"
            return string(write(stream, codeunit(text, 1)))
        elseif name == "write bytes"
            return string(write(stream, UInt8[1, 0, 255]))
        elseif name == "print"
            print(stream, text, number, 'é', 1.5, :symbol)
        elseif name == "println"
            println(stream, number)
        elseif name == "truncate"
            return truncate_stream(stream, max(number, 0))
        elseif name == "flush"
            flush(stream)
        elseif name == "close"
            close(stream)
        elseif name == "filesize"
            flush(stream)
            return string(filesize(stream))
        end
        return string(isopen(stream), " ", isreadable(stream), " ", iswritable(stream))
    end

    # The stream after the action. The text of an action that opens a file is its mode.
    function use_stream(stream::IOStream, kind::String, name::String, path::String, number::Int, text::String, lines::Vector{String})::IOStream
        if kind == "open"
            flush(stream)
            if number % 2 == 0
                close(stream)
            end
            if name == "open with keywords"
                opened = open_with_keywords(path, number)
            else
                opened = open(path, text)
            end
            push!(lines, string(name, " ", text, describe_state(opened)))
            return opened
        elseif kind == "look"
            flush(stream)
            push!(lines, string(name, ": ", describe_text(read(path, String))))
        elseif kind == "call"
            flush(stream)
            result = open(path, "r+") do inner
                return string(readline(inner), " ", write(inner, text), " ", position(inner))
            end
            push!(lines, string(name, ": ", describe_text(result), " ", ispath(path)))
            if isopen(stream)
                # What Julia finds after a write of another open file depends on its buffer. A `seek` forgets it.
                seek(stream, position(stream))
            end
        elseif kind == "read"
            push!(lines, string(name, ": ", read_stream(stream, name, number, text), describe_state(stream)))
        elseif kind == "move"
            push!(lines, string(name, " ", number, ": ", move_in_stream(stream, name, number), describe_state(stream)))
        else
            push!(lines, string(name, ": ", change_stream(stream, name, number, text), describe_state(stream)))
        end
        return stream
    end

    # The text has a folder, and then the kind, the name, the path, the number and the text of each action.
    function run_stream_actions(text::String)::String
        fields = read_fields(text)
        small = joinpath(fields[1], "small")
        large = joinpath(fields[1], "large")
        write(small, "one\\r\\ntwo\\n\\n\\xffé four\\r\\nfive")
        open(large, "w") do file
            for number in 1:6000
                println(file, "line ", number, " é")
            end
        end
        lines = String[]
        stream = open(small)
        place = 2
        while place < length(fields)
            try
                stream = use_stream(stream, fields[place], fields[place + 1], joinpath(fields[1], fields[place + 2]), parse(Int, fields[place + 3]), fields[place + 4], lines)
            catch exception
                push!(lines, string(fields[place + 1], ": ", describe_stream_failure(exception)))
            end
            place = place + 5
        end
        close(stream)
        push!(lines, string(describe_text(read(small, String)), " ", describe_text(read(large, String))))
        return join(lines, "\\n")
    end
    """

const STREAM_ACTIONS = Dict(
    "open" => ["open", "open", "open", "open with keywords"], "look" => ["look"], "call" => ["open for a call"],
    "read" => ["eof", "peek", "peek a character", "read a character", "read a character", "read", "read bytes", "read a part", "read a part", "read a part", "readline", "readline", "readline with its end", "readlines", "readlines with ends",
               "readuntil a byte", "readuntil with a byte", "readuntil a character", "readuntil a text", "readuntil with a text"],
    "move" => ["seek", "seek", "seekstart", "seekend", "skip", "skip", "mark", "reset", "unmark"],
    "change" => ["write", "write", "write a byte", "write bytes", "print", "println", "truncate", "flush", "close", "filesize", "state"])
const STREAM_KINDS = [fill("open", 3); "look"; "call"; fill("read", 10); fill("move", 6); fill("change", 8)]
const OPEN_MODES = ["r", "r", "r+", "r+", "r+", "w", "w+", "w+", "a", "a+", "x", ""]
const STREAM_TEXTS = ["a", "\n", "two", "é", "\r\n", "line 3", "ne", "nne", " é\nline", "more\nlines\n", "\xff", repeat("long ", 9000)]

const get_stream_program = OncePerProcess{CompiledProgram}(() -> compile_program(STREAM_LIBRARY * "\n" * ACTION_TEXT * STREAM_ACTION_TEXT))
# In stock Julia, a method of `Base.write` for two texts takes the place of the one of Julia in the whole process. The type of a stream belongs to the module.
const get_stream_library_module = OncePerProcess{Module}() do
    library = replace(STREAM_LIBRARY, "function Base.write(path" => "function write(path")
    own_write = "function write(stream::IOStream, value)\n return Base.write(stream, value)\nend\n"
    return define_in_julia(join((library, own_write, ACTION_TEXT, STREAM_ACTION_TEXT), "\n"))
end
const get_stream_base_module = OncePerProcess{Module}(() -> define_in_julia("const IOError = Base.IOError\n" * ACTION_TEXT * STREAM_ACTION_TEXT))

function draw_stream_actions(random, count)
    return map(1:count) do _
        kind = rand(random, STREAM_KINDS)
        name = rand(random, STREAM_ACTIONS[kind])
        path = rand(random) < 0.05 ? rand(random, ["missing/x", "new"]) : rand(random, ["small", "large"])
        number = kind == "open" ? rand(random, 0:7) : rand(random) < 0.7 ? rand(random, 0:40) : rand(random, [-1, -5, 32767, 32768, 32769, 50000, 90000, rand(random, 0:100000)])
        (kind, name, path, string(number), kind == "open" ? rand(random, OPEN_MODES) : rand(random, STREAM_TEXTS))
    end
end

function run_streams_in_giulia(text; options...)
    result = only(run_calls(get_stream_program(), ["run_stream_actions" => text]; options...))
    return result.outcome == Giulia.passed ? result.text : "the run ends: $(result.text)"
end
run_streams_in_module(julia_module) = text -> Base.invokelatest(() -> julia_module.run_stream_actions(text))

"The logs of a list of actions: that of the functions of Julia, that of the library in stock Julia, that of Giulia, and that of a test of Giulia."
function run_streams(actions)
    logs = map(call -> run_in_folder(call, actions), (run_streams_in_module(get_stream_base_module()), run_streams_in_module(get_stream_library_module()), run_streams_in_giulia))
    return (logs..., run_in("/tmp/giulia-test", text -> run_streams_in_giulia(text; has_test_clock = true), actions))
end

"Run `count` random lists of actions in each way. Return the number of the actions, of those that throw, and of the lists with a difference."
function compare_streams(random, count, action_count)
    actions = thrown = different = 0
    for _ in 1:count
        drawn = draw_stream_actions(random, action_count)
        logs = run_streams(drawn)
        actions += action_count
        thrown += Base.count(r"^[^:\n]+: (IOError|SystemError|ArgumentError|EOFError|InexactError)"m, first(logs))
        different += show_difference(drawn, ("Julia", "Julia with the library", "Giulia", "a test of Giulia"), logs)
    end
    return (; actions, thrown, different)
end
