# The next character of an `IOBuffer`, also of bytes that are no UTF-8, and the moves in it with each type of a whole number. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const CHARACTER_LIBRARY = join((CALL_LIBRARY, read_groups("path.gl", "file.gl", "task.gl", "stream.gl", "write.gl")), "\n")
# Bytes that begin a character of one to four bytes, that continue one, and that are in no character.
const CHARACTER_TEXT = """
const TRIED_BYTES = UInt8[0x00, 0x41, 0x7f, 0x80, 0xa9, 0xbf, 0xc0, 0xc3, 0xdf, 0xe2, 0xef, 0xf0, 0xf7, 0xf8, 0xff]

# The bits of each character of a buffer, with the place behind it.
function show_characters(bytes::Vector{UInt8})
    io = IOBuffer(bytes)
    parts = String[]
    while !eof(io)
        next = peek(io, Char)
        character = read(io, Char)
        push!(parts, string(next === character, " ", reinterpret(UInt32, character), " ", position(io)))
    end
    return join(parts, ",")
end

function show_groups(count::Int)
    parts = String[]
    for first in TRIED_BYTES, second in TRIED_BYTES
        if count == 2
            push!(parts, string(show_characters([first]), ";", show_characters([first, second])))
        else
            for third in TRIED_BYTES
                push!(parts, show_characters([first, second, third, 0x80, 0x81]))
            end
        end
    end
    return join(parts, "\n")
end

function open_any(value)
    return IOBuffer(value)
end

function name_exception(action)
    try
        action()
    catch exception
        return sprint(showerror, exception)
    end
    return "no exception"
end

function read_characters(io)
    parts = Any[peek(io, Char), peek(io, UInt8), read(io, Char), position(io), read(io, Char), position(io), read(io, String), eof(io)]
    return string(parts, name_exception(() -> read(io, Char)), name_exception(() -> peek(io, Char)), position(io))
end

function move_in_buffer(io, place, count)
    seek(io, place)
    before = position(io)
    return string(before, " ", position(skip(io, count)))
end
"""

@testset "a character of a buffer is that of stock Julia, also with a wrong byte" begin
    bodies = write_body.(["show_groups(2)", "show_groups(3)", "read_characters(IOBuffer(\"é€ 😀\"))", "read_characters(IOBuffer(UInt8[0xf0, 0x9f, 0x41, 0xe2, 0x82]))", "read_characters(open_any(\"ab\"))"])
    append!(bodies, write_body.(["move_in_buffer(IOBuffer(\"abcdef\"), $place, $count)" for (place, count) in (("0x02", "Int32(3)"), ("0xffffffffffffffff", "Int8(-2)"), ("Int16(-4)", "0xffffffffffffffff"), ("3", "0x01"))]))
    # A buffer that got a write stands at its end, where no character is.
    push!(bodies, "io = IOBuffer()\n write(io, \"é\")\n failed = name_exception(() -> peek(io, Char))\n seek(io, 0)\n return string(failed, read(io, Char), position(io))")
    @test compare_bodies(CHARACTER_LIBRARY, CHARACTER_TEXT, bodies) == []
end
