# The writes of each value into an output, and the `flush` of each output. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const OUTPUT_LIBRARY = join((CALL_LIBRARY, read_groups("path.gl", "file.gl", "task.gl", "stream.gl", "write.gl", "codeunits.gl")), "\n")
const OUTPUT_TEXT = """
# An output that keeps each byte that it gets.
mutable struct ByteList <: IO
    bytes::Vector{UInt8}
end

function Base.write(io::ByteList, byte::UInt8)
    push!(io.bytes, byte)
    return 1
end

# An output with a `flush` of its own.
mutable struct CountedOutput <: IO
    count::Int
end

function flush(io::CountedOutput)::Int
    io.count = io.count + 1
    return io.count
end

function flush_any(io::IO)
    return flush(io)
end

function write_any(io::IO, value)
    return write(io, value)
end

# Two list types of a program, with items of each type and with items that it computes.
struct KeptItems{T} <: AbstractVector{T}
    items::Vector{T}
end

size(kept::KeptItems) = (length(kept.items),)
Base.getindex(kept::KeptItems, place::Int) = kept.items[place]

struct Places <: AbstractVector{Int}
    count::Int
end

size(places::Places) = (places.count,)
Base.getindex(places::Places, place::Int) = 1000 * place

# The count and the bytes of a write into a buffer, into an own output and into a context, with a known and with an open type.
function describe_write(value)
    buffer = IOBuffer()
    list = ByteList(UInt8[])
    inner = IOBuffer()
    counts = [write(buffer, value), write(list, value), write(IOContext(inner, :compact => true), value), write_any(buffer, value), write_any(list, value)]
    return string(counts, take!(buffer), list.bytes, take!(inner))
end

function name_exception(action)
    try
        action()
    catch exception
        return sprint(showerror, exception)
    end
    return "no exception"
end
"""

# Lists for which the library has one method, whose items are numbers, characters or values of `Bool`.
const LIST_VALUES = ["KeptItems(UInt8[1, 200, 3])", "KeptItems(Int32[1, -2])", "KeptItems([1.5])", "KeptItems([true, false])", "KeptItems(['a', 'é', '€', '😀'])", "KeptItems(UInt8[])", "Places(3)", "Places(0)",
                     "[true, false, true]", "Bool[]", "['a', 'ÿ']", "view([true, false, true], 2:3)", "view(['a', 'é'], 2:2)", "view(KeptItems(Int16[1, 2, 3]), 2:3)"]
const WRITTEN_VALUES = ["'a'", "'é'", "'𝛼'", "Char(0)", ":name", "Symbol(\"a b\")", "true", "false", "0", "1", "-1", "typemax(Int)", "Int32(-5)", "Int16(300)", "Int8(-128)", "UInt64(1) << 63", "UInt32(70000)", "UInt16(65535)",
                        "UInt8(200)", "1.5", "-0.0", "1.5f0", "NaN32", "\"text\"", "\"\"", "UInt8[1, 2]", "UInt8[]", "[1, -2]", "Int[]", "[1.5f0, 2.5f0]", "[0.1, 0.2]", "Int32[1, 2]", "UInt16[1, 515]", "SubString(\"héllo\", 1, 3)",
                        "codeunits(\"héllo\")", "codeunits(SubString(\"héllo\", 1, 3))", "codeunits(\"\")", "view(UInt8[1, 2, 3], 2:3)", "view([1, -2, 3], [3, 1])", "view(UInt8[1], 2:1)",
                        "1:3", "0x01:0x04", "1:2:7", "3:2", LIST_VALUES...]

@testset "a write of each value gives the bytes of stock Julia" begin
    bodies = [write_body("describe_write($value)") for value in WRITTEN_VALUES]
    append!(bodies, ["io = IOBuffer()\n count = write(io, $values)\n return string(count, take!(io))" for values in
                     ("'a', \"b\"", "\"a\", 1, 'c'", "Int32(3), \"abc\", Int32(2), [1.0f0, 2.0f0]", "UInt8(1), UInt8(2), UInt8(3), UInt8(4)", "1.5, :a, true, \"x\", 'y', UInt8[1], SubString(\"abc\", 2, 3)")])
    append!(bodies, ["list = ByteList(UInt8[])\n count = write(list, 'a', \"bc\", 1)\n return string(count, list.bytes)"])
    append!(bodies, write_body.(["name_exception(() -> write(IOBuffer(), $list))" for list in ("[\"a\"]", "Any[1]", "Any[]", "KeptItems(Any[1])", "Union{Int,Nothing}[1]", "[:a]")]))
    @test compare_bodies(OUTPUT_LIBRARY, OUTPUT_TEXT, bodies; julia_head = "import Base: flush, size\n") == []
end

@testset "a `flush` of each output gives what it gives in stock Julia" begin
    bodies = write_body.(["flush(IOBuffer())", "flush_any(IOBuffer(\"abc\"))", "flush(ByteList(UInt8[]))", "flush_any(ByteList(UInt8[]))", "flush(CountedOutput(4))", "flush_any(CountedOutput(4))"])
    push!(bodies, "io = IOBuffer()\n write(io, \"abc\")\n flush(io)\n return string(position(io), bytesavailable(io), String(take!(io)))")
    @test compare_bodies(OUTPUT_LIBRARY, OUTPUT_TEXT, bodies; julia_head = "import Base: flush, size\n") == []
    # Only the language knows the output inside. Julia calls `flush` of this output.
    program = compile_program(OUTPUT_LIBRARY * "\n" * OUTPUT_TEXT * write_runs(write_body.(["name_exception(() -> $name(IOContext(IOBuffer(), :limit => true)))" for name in ("flush", "flush_any")])))
    @test [result.text for result in run_calls(program, ["run_1" => "", "run_2" => ""])] == fill("`flush` can not reach the output inside an `IOContext`; call it with this output", 2)
end
