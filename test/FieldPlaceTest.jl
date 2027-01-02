# The places of the fields in the memory of a struct that can change and that has type parameters. The fields whose size does not depend on a type parameter stand first, so a code reads and
# writes them without the types in the braces. Each run is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun")

using Random: Xoshiro, shuffle

# ------------------------------------------------------------------------------------------------------------------------------- random structs

const PLACE_DEFINITIONS = """
    abstract type Item end
    struct Label <: Item
        size::Int8
        place::Int
    end
    struct Wrap{T}
        value::T
        size::Int8
    end
    mutable struct Slot{T} <: Item
        value::T
        size::Int8
    end
    function hide(value::Any)::Any
        return value
    end
    """

"A type for a type parameter, and the texts of two values of it."
const PLACE_VALUES = [("Int8", ["Int8(5)", "Int8(-7)"]), ("Int", ["11", "-12"]), ("Bool", ["true", "false"]), ("String", ["\"a\"", "\"bc\""]), ("Nothing", ["nothing", "nothing"]),
                      ("Float32", ["1.5f0", "2.5f0"]), ("Any", ["Int8(3)", "\"any\""]), ("Label", ["Label(Int8(1), 2)", "Label(Int8(3), 4)"]), ("Item", ["Label(Int8(5), 6)", "Slot{Int}(7, Int8(8))"]),
                      ("Vector{Int}", ["[1, 2]", "[3]"]), ("Union{Nothing,Int}", ["nothing", "9"]), ("Tuple{Int8,Int}", ["(Int8(1), 2)", "(Int8(3), 4)"])]

"""
The type of a field of a struct `S{T,S}`, and a function that gives the text of a value of it. The function gets the pairs of `PLACE_VALUES` for `T` and `S`, and which of the two values it takes.
"""
function make_place_field(random)
    plain, _ = PLACE_VALUES[rand(random, eachindex(PLACE_VALUES))]
    name = rand(random, ["T", "S"])
    get_pair(pairs) = pairs[name == "T" ? 1 : 2]
    return rand(random, [
        (plain, (pairs, which) -> Dict(PLACE_VALUES)[plain][which]),
        (plain, (pairs, which) -> Dict(PLACE_VALUES)[plain][which]),
        (name, (pairs, which) -> get_pair(pairs)[2][which]),
        (name, (pairs, which) -> get_pair(pairs)[2][which]),
        ("Vector{$name}", (pairs, which) -> "$(get_pair(pairs)[1])[$(get_pair(pairs)[2][which])]"),
        ("Union{Nothing,$name}", (pairs, which) -> which == 1 ? "nothing" : get_pair(pairs)[2][which]),
        ("Union{Nothing,Slot{$name}}", (pairs, which) -> which == 1 ? "nothing" : "Slot{$(get_pair(pairs)[1])}($(get_pair(pairs)[2][which]), Int8(1))"),
        ("Tuple{$name,Int8}", (pairs, which) -> "($(get_pair(pairs)[2][which]), Int8($which))"),
        ("Wrap{$name}", (pairs, which) -> "Wrap{$(get_pair(pairs)[1])}($(get_pair(pairs)[2][which]), Int8($which))"),
        ("Slot{$name}", (pairs, which) -> "Slot{$(get_pair(pairs)[1])}($(get_pair(pairs)[2][which]), Int8($which))")])
end

"""
The text of a program with random structs, and its calls. For each struct, an open code reads each field of an object, changes some of them, and an exact code then reads all fields. An open code
knows no type in the braces, or the first one, or it has type parameters of its own.
"""
function make_place_program(random, count)
    text, calls = PLACE_DEFINITIONS, String[]
    for number in 1:count
        name = "Holder$number"
        fields = [make_place_field(random) for _ in 1:rand(random, 1:6)]
        text *= "mutable struct $name{T,S}\n$(join("    x$place::$type\n" for (place, (type, _)) in enumerate(fields)))end\n"
        for place in eachindex(fields)
            text *= """
                function read_$(number)_$place(holder::$name)::Any
                    return holder.x$place
                end
                function read_first_$(number)_$place(holder::$name{Int8})::Any
                    return holder.x$place
                end
                function copy_$(number)_$(place)!(holder::$name, other::$name)
                    holder.x$place = other.x$place
                    return nothing
                end
                function copy_own_$(number)_$(place)!(holder::$name{T,S}, other::$name{T,S}) where {T,S}
                    holder.x$place = other.x$place
                    return nothing
                end
                """
        end
        for (first, second) in [rand(random, PLACE_VALUES, 2) for _ in 1:3]
            pairs = (first, second)
            type = "$name{$(first[1]),$(second[1])}"
            make_text(which) = "$type($(join((make(pairs, which) for (_, make) in fields), ", ")))"
            read = first[1] == "Int8" ? "read_first" : "read"
            reads = join(("repr($(read)_$(number)_$place(holder))" for place in eachindex(fields)), ", \" \", ")
            exact_reads = join(("repr(holder.x$place)" for place in eachindex(fields)), ", \" \", ")
            changes = join(("    $(rand(random, ["copy", "copy_own"]))_$(number)_$(place)!(holder, other)\n" for place in shuffle(random, collect(eachindex(fields)))[1:cld(end, 2)]))
            push!(calls, "run_holder_$(length(calls) + 1)()")
            text *= """
                function run_holder_$(length(calls))()
                    holder = $(make_text(1))
                    other = $(make_text(2))
                    text = string($reads)
                $changes    GC.gc()
                    return string(text, "; ", $exact_reads, "; ", repr(other.x1))
                end
                """
        end
    end
    return text, calls
end

@testset "an open code reads and writes the fields of random structs as an exact code does" begin
    text, calls = make_place_program(Xoshiro(1), 25)
    @test find_call_differences(text, calls) == []
end

# ------------------------------------------------------------------------------------------------------------- the code without a search

const FIXED_PLACE_PROGRAM = PLACE_DEFINITIONS * """
    mutable struct Cell{T} <: Item
        value::T
        size::Int8
        values::Vector{T}
        next::Union{Nothing,Cell{T}}
        pair::Tuple{T,Int}
        place::Int
        # The fields `values` and `next` stay without a value. A number without a value would be random in Julia, so `place` gets one.
        function Cell{T}(value) where {T}
            cell = new{T}(value, 1)
            cell.place = 6
            return cell
        end
        function Cell{T}(value, values, pair) where {T}
            return new{T}(value, 2, values, nothing, pair, 4)
        end
    end
    function add_places(cell::Cell)
        cell.place = cell.place + cell.size
        cell.size = 100
        return cell.place
    end
    function count_values(cell::Cell)
        return length(cell.values)
    end
    function set_size!(cell::Cell, size::Any)
        cell.size = size
        return cell.size
    end
    function catch_name(compute::Function)
        try
            return string(compute())
        catch exception
            if exception isa UndefRefError
                return "undefined"
            elseif exception isa InexactError
                return "inexact"
            elseif exception isa MethodError
                return "no method"
            end
            return "another"
        end
    end
    function run_places()
        small, wide = Cell{Int8}(Int8(1), Int8[1, 2], (Int8(1), 3)), Cell{Tuple{Int,Int8}}((1, Int8(2)), Tuple{Int,Int8}[], ((3, Int8(4)), 5))
        return string(add_places(small), " ", add_places(wide), " ", count_values(small), " ", count_values(wide), " ", repr(small.pair), " ", repr(wide.pair), " ", wide.size)
    end
    function run_undefined()
        cell = Cell{Any}(nothing)
        return string(catch_name(() -> count_values(cell)), " ", catch_name(() -> add_places(cell)))
    end
    function run_wrong()
        cell = Cell{Int8}(Int8(1), Int8[], (Int8(1), 3))
        return string(catch_name(() -> set_size!(cell, 300)), " ", catch_name(() -> set_size!(cell, "a")), " ", catch_name(() -> set_size!(cell, 7.0)), " ", cell.size)
    end
    """

@testset "a field before those whose size depends on a type parameter needs no search" begin
    @test find_call_differences(FIXED_PLACE_PROGRAM, ["run_places()", "run_undefined()", "run_wrong()"]) == []
    program = compile_program(FIXED_PLACE_PROGRAM * """
        mutable struct Full{T}
            value::T
            size::Int8
            values::Vector{T}
            next::Union{Nothing,Full{T}}
        end
        function read_all(cell::Cell)::Any
            return (cell.place, cell.size, cell.values, cell.next)
        end
        function read_all(full::Full)::Any
            return (full.size, full.values, full.next)
        end
        function read_value(cell::Cell)::Any
            return cell.value
        end
        """)
    questions = program.questions
    list_searches(slot) = (code = Compiler.read_code(questions, get_answer(questions, Compiler.ASK_CODE, slot)); filter(startswith("field "), questions.names.texts[code.slots]))
    @test list_searches("add_places(Cell)") == []
    @test list_searches("read_all(Full)") == []
    @test list_searches("read_all(Cell)") == ["field values", "field next"]      # the names for the `UndefRefError`
    @test list_searches("read_value(Cell)") == ["field value"]
end

@testset "the order of the fields in memory" begin
    program = ask_about(PLACE_DEFINITIONS * """
        mutable struct Sorted{T,S}
            a::T
            b::Int8
            c::Union{Nothing,T}
            d::Union{Nothing,Vector{T}}
            e::Tuple{Int8,S}
            f::Slot{T}
            g::Wrap{T}
            h::AbstractVector{S}
            i::Union{T,Nothing,Int}
        end
        struct Fixed{T}
            a::T
            b::Int8
        end
        mutable struct Plain
            a::Any
            b::Int8
        end
        """)
    list_names(type) = (layout = Compiler.ask_layout(program, Compiler.get_number!(program.names, type));
                        join(chopprefix.(program.names.texts[layout.field_names[Compiler.list_memory_order(layout)]], "~")))
    @test [list_names(type) for type in ("Sorted", "Sorted{Int8,Any}", "Sorted{Nothing,Vector{Int}}", "Fixed{Int}", "Plain")] == ["bdfhiaceg", "bdfhiaceg", "bdfhiaceg", "ab", "ab"]
    layout = Compiler.ask_layout(program, Compiler.get_number!(program.names, "Sorted{Int8,Any}"))
    @test [Compiler.get_memory_place(layout, field) for field in Compiler.list_memory_order(layout)] == 1:9
end

@testset "the bytes of a struct follow the order in memory" begin
    program = ask_about("""
        mutable struct Padded{T}
            a::T
            b::Int8
            c::Int
        end
        function make_small()
            Padded{Int8}(Int8(1), Int8(2), 3)
            return nothing
        end
        function make_wide()
            Padded{Int}(1, Int8(2), 3)
            return nothing
        end
        """)
    # The number of the type needs 8 bytes. Then `b` is at 0, `c` at 8 and `a` at 16. In the order of the text, the fields of `Padded{Int8}` need 16 bytes and not 24.
    @test read_made_bytes(program, ["make_small()", "make_wide()"]) == [32, 32]
end
