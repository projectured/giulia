# Functions that write many items into an array that is there, or that make an array of zeros: `copyto!` with places and a count, `map!` and `zeros`. Each call gives in Giulia what it gives in stock Julia.

load_helpers("MatrixPrograms")

"The arrays that get items, and those that give them. `items` and `others` are their names in a body."
const COPY_PAIRS = ["[1, 2, 3, 4, 5]" => "[10, 20, 30, 40]", "[1, 2, 3, 4, 5]" => "items", "[1.5, 2.5, 3.5]" => "[1, 2, 3]", "Any[1, text]" => "[text, \"b\", \"c\"]", "[1, 2, 3, 4, 5]" => "view(items, 1:4)", "[1, 2, 3, 4, 5]" => "view(items, [5, 1, 1, 2])",
                    "view([1, 2, 3, 4, 5], 2:5)" => "items.parent", "view([1, 2, 3, 4, 5], 2:5)" => "items", "[1, 2, 3]" => "7:12", "UInt8[1, 2, 3, 4]" => "codeunits(\"wxyz\")", "falses(4)" => "trues(3)", "trues(4)" => "items", "make_matrix(2, 3)" => "[7, 8, 9]", "[1, 2, 3, 4]" => "make_matrix(2, 3)",
                    "make_matrix(2, 3)" => "view(items, 2, :)", "hide([1, 2, 3])" => "hide([7, 8, 9])", "[1, 2, 3]" => "hide([7.0, 8.5, 9.0])"]

"The places and the counts of the calls: eight for a part of the array or for no item, then those outside, and one with values that only the run knows."
const COPY_PLACES = ["1, others, 1, 3", "2, others, 1, 2", "1, others, 2, 2", "3, others, 1, 1", "UInt64(2), others, UInt64(1), UInt64(2)", "Int32(1), others, UInt8(2), 0x02", "1, others, 1, 0", "0, others, 0, 0", "1, others, 1, -1", "0, others, 1, 1", "1, others, 0, 1", "2, others, 1, 5", "1, others, 3, 3",
                     "9, others, 1, 1", "1, others, 9, 1", "UInt8(9), others, 1, 1", "1, others, 1, typemax(UInt64)", "1, others, 1, typemax(Int)", "hide(1), others, hide(1), hide(2)"]

"The calls of `map!` and of `zeros`."
const MAP_CALLS = split_calls("""
    map!(x -> 2x, items, items)
    map!(x -> 2x, items, [7, 8])
    map!(x -> 2x, items, 1:9)
    map!(x -> x / 2, items, items)
    map!(x -> x / 2, zeros(3), items)
    map!(string, Vector{String}(undef, 4), items)
    map!(string, Vector{Any}(undef, 4), [1.5, nothing, text])
    map!(-, items, items, [1, 1, 1, 1])
    map!(-, items, [1, 1], items)
    map!((x, y) -> x * y, zeros(5), items, [0.5, 1.0, 1.5, 2.0, 2.5])
    map!(bswap, UInt32[1, 2], UInt32[1, 2])
    map!(x -> x > 2, falses(4), items)
    map!(x -> 2x, make_matrix(2, 2), items)
    map!(x -> 2x, items, make_matrix(2, 3))
    map!(x -> 2x, view(items, 2:3), items)
    map!(x -> x + 1, view(items, 2:4), view(items, 1:3))
    map!(x -> 2x, items, Int[])
    map!(hide(x -> 2x), hide(items), hide(items))
    map!(x -> error("no value"), items, items)
    """)
const ZERO_TYPES = ["", "Float64, ", "Int, ", "Int32, ", "UInt8, ", "UInt64, ", "Float32, ", "Bool, ", "Int8, ", "UInt16, ", "hide(Float32), ", "hide(Int), ", "hide(Money), "]

const MONEY_TYPE = """
    struct Money
        amount::Int
    end
    zero(::Type{Money}) = Money(0)
    """

@testset "`copyto!` with places, `map!` and `zeros` are as in stock Julia" begin
    library = string(MATRIX_LIBRARY, "\n", read_groups("codeunits.gl", "copying.gl"))
    # One body has all places for a pair of arrays, because each body is a function of its own.
    write_copy(to, from, places) = "items = $to\nothers = $from\ntry\n    result = copyto!(items, $places)\n    push!(parts, string(items, result === items))\ncatch exception\n    push!(parts, sprint(showerror, exception))\nend\n"
    # The error of a call that writes into flags names another place in Julia.
    get_places(to) = occursin(r"^(true|false)s", to) ? [COPY_PLACES[1:8]; COPY_PLACES[end]] : COPY_PLACES
    copies = ["parts = String[]\n$(join(write_copy(to, from, places) for places in get_places(to)))return join(parts, \"; \")" for (to, from) in COPY_PAIRS]
    maps = ["items = [1, 2, 3, 4]\nresult = $call\nreturn string(result, eltype(result), items)" for call in MAP_CALLS]
    zeros = ["return string($(join(("zeros($type$count), typeof(zeros($type$count))" for count in ("3", "0", "UInt64(4)", "Int32(2)", "0x01", "hide(2)")), ", \" \", ")))" for type in ZERO_TYPES]
    @test compare_matrix_bodies([copies; maps; zeros]; library, text = MATRIX_TYPES * MONEY_TYPE) == []
end
