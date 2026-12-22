# A program whose tests use the standard files of their process: the output with `write` and with `puts`, and the input with `read`.
const OUTPUT_PROGRAM = """
const LIBC = "libc.so.6"

function write_text(text::String)
    return ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(1), text, ncodeunits(text))
end

function compute_size(text::String)
    return write_text(text)
end

function test_write()
    declares(outside_effect)
    return compute_size("hello from a test\\n") == 18
end

function test_puts()
    declares(outside_effect)
    return ccall((:puts, LIBC), Int32, (Ptr{UInt8},), "hello from a test") >= Int32(0) && ccall((:fflush, LIBC), Int32, (Ptr{Cvoid},), C_NULL) == Int32(0)
end

function test_read()
    declares(outside_effect)
    return ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(0), "        ", 8) == 0
end

function test_plain()
    return 1 + 1 == 2
end
"""
