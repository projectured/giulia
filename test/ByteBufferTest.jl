# An `IOBuffer` of a text or of bytes, its reads, and the writes of each value into an output. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const BUFFER_LIBRARY = join((CALL_LIBRARY, read_groups("path.gl", "file.gl", "task.gl", "stream.gl", "write.gl")), "\n")
const BUFFER_TEXT = """
# An output that keeps each byte that it gets.
mutable struct ByteList <: IO
    bytes::Vector{UInt8}
end

function Base.write(io::ByteList, byte::UInt8)
    push!(io.bytes, byte)
    return 1
end

function open_any(value)
    return IOBuffer(value)
end

function write_any(io::IO, value)
    return write(io, value)
end

# The count and the bytes of a write into a buffer, into an own output and into a context, with a known and with an open type.
function describe_write(value)
    buffer = IOBuffer()
    list = ByteList(UInt8[])
    inner = IOBuffer()
    counts = [write(buffer, value), write(list, value), write(IOContext(inner, :compact => true), value), write_any(buffer, value), write_any(list, value)]
    return string(counts, take!(buffer), list.bytes, take!(inner))
end

# The buffer of a `SubString` has another type in Julia.
function describe_buffer(io)
    return string(position(io), " ", eof(io), " ", isreadable(io), " ", iswritable(io))
end

function read_all(io::IOBuffer)
    parts = Any[describe_buffer(io), read(io, UInt8), readline(io), read(io, 3), readuntil(io, 'x'), describe_buffer(io), readline(io; keep = true), read(io, String), read(io), describe_buffer(io),
                read(seekstart(io), String), peek(seek(io, 2)), describe_buffer(skip(io, 1)), describe_buffer(skip(io, -100)), describe_buffer(skip(io, 100)), describe_buffer(seekend(io)),
                describe_buffer(seek(io, -5)), describe_buffer(seek(io, 500)), take!(io), describe_buffer(io)]
    return string(parts)
end

function name_exception(action)
    try
        action()
    catch exception
        return sprint(showerror, exception)
    end
    return "no exception"
end

function write_twice(first, last)
    io = IOBuffer()
    write(io, first)
    seek(io, 1)
    count = write(io, last)
    described = describe_buffer(io)
    rest = read(io, String)
    write(io, "end")
    return string(count, described, rest, io.ptr, String(take!(io)), describe_buffer(io), io.ptr, io.writable)
end

function read_after_print(value)
    io = IOBuffer()
    print(io, value, "|")
    show(io, value)
    println(io)
    before = read(io, String)
    seekstart(io)
    return string(before, "#", collect(eachline(io)), position(io))
end
"""

const WRITTEN_VALUES = ["'a'", "'é'", "'𝛼'", "Char(0)", ":name", "Symbol(\"a b\")", "true", "false", "0", "1", "-1", "typemax(Int)", "Int32(-5)", "Int16(300)", "Int8(-128)", "UInt64(1) << 63", "UInt32(70000)", "UInt16(65535)",
                        "UInt8(200)", "1.5", "-0.0", "1.5f0", "NaN32", "\"text\"", "\"\"", "UInt8[1, 2]", "UInt8[]", "[1, -2]", "Int[]", "[1.5f0, 2.5f0]", "[0.1, 0.2]", "Int32[1, 2]", "UInt16[1, 515]", "SubString(\"héllo\", 1, 3)"]
const READ_TEXTS = ["", "a", "one\ntwo\nthree", "héllo\r\nwörld x yes\r\n\n end\n", "x\n\nx\nx", "a longer text with more than one hundred bytes, so that a read of three bytes is only a part of it\nand a second line x\n"]

@testset "a write of each value gives the bytes of stock Julia" begin
    bodies = [write_body("describe_write($value)") for value in WRITTEN_VALUES]
    append!(bodies, ["io = IOBuffer()\n count = write(io, $values)\n return string(count, take!(io))" for values in
                     ("'a', \"b\"", "\"a\", 1, 'c'", "Int32(3), \"abc\", Int32(2), [1.0f0, 2.0f0]", "UInt8(1), UInt8(2), UInt8(3), UInt8(4)", "1.5, :a, true, \"x\", 'y', UInt8[1], SubString(\"abc\", 2, 3)")])
    append!(bodies, ["list = ByteList(UInt8[])\n count = write(list, 'a', \"bc\", 1)\n return string(count, list.bytes)"])
    @test compare_bodies(BUFFER_LIBRARY, BUFFER_TEXT, bodies) == []
end

@testset "a buffer of a text or of bytes gives what stock Julia reads" begin
    # These reads need a byte, so the empty text is not among them.
    bodies = [write_body("read_all($make($(repr(text))))") for text in READ_TEXTS[2:end] for make in ("IOBuffer", "open_any")]
    ways = ["collect(eachline(@))", "collect(eachline(@; keep = true))", "readlines(@)", "read(@, String)", "read(@)", "describe_buffer(@)", "take!(@)", "readuntil(@, \"o\")", "readuntil(@, UInt8(110))"]
    readers = join(("\nfunction $name($value)\n    return string(Any[$(join(replace.(ways, "@" => made), ", "))])\nend\n" for (name, value, made) in
                    (("read_text", "text::String", "IOBuffer(text)"), ("read_bytes", "bytes::Vector{UInt8}", "IOBuffer(bytes)"), ("read_open", "value", "open_any(value)"))))
    for text in repr.(READ_TEXTS)
        append!(bodies, write_body.(["read_text($text)", "read_bytes(take!(IOBuffer($text)))", "read_open($text)", "read_open(SubString($text, 1))", "read_open(take!(IOBuffer($text)))"]))
    end
    append!(bodies, write_body.(["name_exception(() -> read(IOBuffer(\"\"), UInt8))", "name_exception(() -> peek(IOBuffer(\"\")))", "name_exception(() -> write(IOBuffer(\"abc\"), \"d\"))", "name_exception(() -> write(IOBuffer(\"abc\"), UInt8(1)))",
                                 "name_exception(() -> write(IOBuffer(\"abc\"), UInt8[1]))", "name_exception(() -> write(IOBuffer(\"abc\"), 1))", "name_exception(() -> print(IOBuffer(\"abc\"), 1))", "read(IOBuffer(\"abcdefg\"), Int32)",
                                 "name_exception(() -> read(IOBuffer(\"abc\"), Int32))", "write_twice(\"abcdef\", \"XY\")", "write_twice(\"ab\", \"XYZ\")", "write_twice(\"ab\", UInt8(67))", "write_twice(\"abcdef\", UInt8[65, 66])",
                                 "write_twice(\"abcdef\", 'é')", "write_twice(\"\", \"ab\")", "read_after_print(1.5)", "read_after_print(\"a\\nb\")", "read_after_print([1, 2])"]))
    append!(bodies, ["io = IOBuffer(\"abc\")\n first = take!(io)\n push!(first, UInt8(1))\n return string(first, read(io, String), take!(io))",
                     "io = IOBuffer(\"ab\")\n read(io, UInt8)\n try\n  read(io, Int32)\n catch exception\n  return string(typeof(exception), position(io))\n end\n return \"\""])
    @test compare_bodies(BUFFER_LIBRARY, BUFFER_TEXT * readers, bodies) == []
end
