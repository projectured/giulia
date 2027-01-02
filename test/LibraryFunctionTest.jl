# The library of Giulia, the program in the folder `library/`: a store loads it, a program takes it, and its functions give what those of Julia give.

load_helpers("GitUse", "LibraryComparison", "NewServerUse")

const LIST_WARNINGS = 6                      # the list of the store with the questions whose answer had a warning (`server/Store.gl`)

# A program that has a function with a name of the library.
const OWN_PROGRAM = """
function max(a::Int, b::Int)
    return 1000 * a + b
end

function test_own_max()
    return max(1, 2) == 1002
end
"""
"An own list, whose last index, length and loop come from the library."
const OWN_LIST = """
struct Steps <: AbstractVector{Int}
    count::Int
end

function size(steps::Steps)
    return (steps.count,)
end

function Base.getindex(steps::Steps, place::Int)::Int
    return 2 * place
end

function test_own_list()
    steps = Steps(4)
    text = ""
    for step in steps
        text = string(text, step, " ")
    end
    return steps[end] == 8 && steps[end - 1] == 6 && lastindex(steps) == 4 && [1, 2, 3][end] == 3 && text == "2 4 6 8 "
end
"""
"A program with an own method of `vcat`, which its brackets call before it has the library."
const JOINED_TRAIL = """
struct Trail
    steps::Vector{Int}
end

function Base.vcat(trail::Trail, step::Int)
    steps = copy(trail.steps)
    push!(steps, step)
    return Trail(steps)
end

function join_trail(trail::Trail, step::Int)
    return [trail; step]
end
"""
"The store keeps the brackets of a joined list and of a matrix, whose functions have their methods in the library, and a `parse` that selects its method in the run."
const JOINED_LISTS = """

function join_steps(steps::Vector{Int}, step::Int)
    lists = (steps, steps)
    return [steps; step; lists...]
end

function make_table(steps::Vector{Int})
    table = [row * column for row in steps, column in 1:2]
    return [table; 7 8]
end

function sum_table(table::Matrix{Int})
    total = 0
    for place in CartesianIndices(table)
        total = total + table[place]
    end
    return total
end

function read_kind(::Type{T}, text::String) where {T}
    return tryparse(T, text)
end

function test_matrix_forms()
    return make_table([1, 2]) == [1 2; 2 4; 7 8] && sum_table([1 2; 3 4]) == 10 && read_kind(Int8, "300") === nothing && read_kind(UInt8, "30") == 30
end

function move_steps!(steps::Vector{Int}, step::Int)
    steps[2:end] .= step
    steps .+= 1
    return abs.(steps .- 3) .* 2
end

function test_dotted_calls()
    return move_steps!([1, 5, 6], 7) == [2, 10, 10] && string.(["a", "b"], 1) == ["a1", "b1"] && (1:3) .+ 1 == 2:4 && ([1, 2] .== 2) == [false, true]
end

function test_joined_lists()
    return join_steps([1, 2], 3) == [1, 2, 3, 1, 2, 1, 2] && Any["a"; [1, 2]] == ["a", 1, 2] && reduce(vcat, [[1], [2, 3]]) == vcat(1, [2, 3])
end
"""
make_trail_test(steps) = "function test_joined_trail()\n    return join_trail(Trail([1, 2]), 3).steps == $steps\nend\n"
"Another meaning of the own method, which now calls the methods of the library."
const TURNED_TRAIL = """
function Base.vcat(trail::Trail, step::Int)
    return Trail([step; trail.steps])
end
"""

"The print of an open value reaches each `show` whose value the program can make, and all that these methods call."
const PRINTED_RANGES = """
    function print_places()::Int
        items = Any[2:3, "a"]
        println(items[1])
        return 0
    end

    function print_halves()::Int
        items = Any[0.5:0.5:1.5, "a"]
        println(items[1])
        return 0
    end
    """

"The end of a loop has an open type. A place of the loop is an `Int` all the same, so the item of an array has its exact type."
const OPEN_COUNTS = """
    struct CountedRow
        size::Int
    end

    function pick_row(rows::Vector{CountedRow}, count)
        for place in 1:count
            return rows[place]
        end
        return rows[1]
    end

    function print_rows()::Int
        count = Any[2, "a"][1]
        for place in 1:count
            println(place)
        end
        return pick_row([CountedRow(0)], count).size
    end
    """

"An own dictionary and an own set. Only the run knows the types of the values, so each call can take each method of the library."
const OWN_COLLECTIONS = """
struct Table{K,V} <: AbstractDict{K,V}
    entries::Dict{K,V}
end

function Base.length(table::Table)
    return length(table.entries)
end

function Base.iterate(table::Table)
    return iterate(table.entries)
end

function Base.iterate(table::Table, state)
    return iterate(table.entries, state)
end

function get(table::Table, key, default)
    return get(table.entries, key, default)
end

struct Names <: AbstractSet{Symbol}
    items::Set{Symbol}
end

function Base.length(names::Names)
    return length(names.items)
end

function Base.iterate(names::Names)
    return iterate(names.items)
end

function Base.iterate(names::Names, state)
    return iterate(names.items, state)
end

function Base.in(item, names::Names)
    return item in names.items
end

function make_collections()::Vector{Any}
    entries = Dict(:a => 1, :b => 2)
    return Any[Table{Symbol,Int}(entries), entries, Names(Set([:a, :b])), Set([:a, :b]), 3, "a"]
end

function count_entries(table)::Int
    total = 0
    for key in keys(table)
        total = total + 1
    end
    for value in values(table)
        total = total + value
    end
    for entry in pairs(table)
        total = total + entry.second
    end
    return total
end

function test_own_reads()
    items = make_collections()
    for place in 1:2
        table = items[place]
        if count_entries(table) != 8 || !haskey(table, :a) || haskey(table, :c) || table[:b] != 2 || !(:a in keys(table)) || !((:a => 1) in table) || (:a => 2) in table
            return false
        end
        if collect(keys(table)) != [:a, :b] || collect(values(table)) != [1, 2] || length(collect(table)) != 2 || isempty(table) || !(2 in values(table))
            return false
        end
    end
    names = items[3]
    return collect(names) == [:a, :b] && Set(names) == names && union(names, [:c]) == Set([:a, :b, :c]) && !isempty(names)
end

function test_own_equality()
    values = make_collections()
    for first in 1:6
        for second in 1:6
            same = first == second || first <= 2 && second <= 2 || first in (3, 4) && second in (3, 4)
            if (values[first] == values[second]) != same || isequal(values[first], values[second]) != same
                return false
            end
            if same && hash(values[first]) != hash(values[second])
                return false
            end
        end
    end
    return true
end
"""
"Loops that add `step` for each item. Only the run knows the type of the value of the first one, so it can take each `iterate` of the library. The second one takes that for the matches of a pattern."
make_loops(step) = """
@noinline function hide_type(value)::Any
    return value
end

function measure_open(value)
    size = 0
    for item in hide_type(value)
        size = size + $step
    end
    return size
end

function measure_matches(text::String)
    size = 0
    for found in eachmatch(Regex("[a-z]*"), text)
        size = size + $step
    end
    return size
end

function test_open_loop()
    return measure_open([1, 2, 3]) == $(3 * step) && measure_open(eachmatch(Regex("[a-z]*"), "ab cd")) == $(4 * step)
end

function test_match_loop()
    return measure_matches("ab cd") == $(4 * step)
end
"""
"""
Writes into a list whose type only the run knows, so each write can take each `setindex!`: that of the program for its own list, and that of the library for a view. The list of a view can be a view too.
"""
const OPEN_WRITES = """
struct Row <: AbstractVector{Int}
    cells::Vector{Int}
end

function size(row::Row)
    return (length(row.cells),)
end

function Base.getindex(row::Row, place::Int)::Int
    return row.cells[place]
end

function Base.setindex!(row::Row, value::Int, place::Int)
    row.cells[place] = value
    return row
end

function write_open(items, value, place::Int)
    hide_type(items)[place] = value
    return nothing
end

function test_open_write()
    cells = [1, 2, 3, 4]
    row = Row(cells)
    part = view(row, 2:4)
    write_open(row, 9, 1)
    write_open(part, 7, 1)
    write_open(view(part, 2:3), 8, 2)
    return cells == [9, 7, 3, 8] && part == [7, 3, 8]
end
"""
"An edit that calls the function `max` of the program, that of the library, and other functions of the library."
make_mixed_test(own, other) = """
function test_mixed()
    return $own(1, 2) == 1002 && $other(1, 2) == 2 && startswith("hanoi", "ha") && join(["a", "b"], ", ") == "a, b"
end

# A kind of value that the library can not take yet is an error, and never a wrong result: the bytes 192 and 128
# are a character with the code point 0, whose UTF-8 is one byte.
function test_character_without_text()
    character = String(copy([UInt8(192), UInt8(128)]))[1]
    try
        repeat(character, 2)
    catch exception
        return exception isa ErrorException
    end
    return false
end
"""


# Each use of a `Ref`, also in calls of C. In stock Julia the program has the `Ref` of Julia. KEEPER is the library of `KEEPER_SOURCE`.
const REFERENCE_PROGRAM = """
    const LIBC = "libc.so.6"
    const LIBM = "libm.so.6"

    struct Rect
        x::Cint
        y::Cint
        width::Cint
        height::Cint
    end

    struct Holder
        names::Ref{Union{Nothing,Vector{String}}}
    end

    mutable struct Box
        value::Int
    end

    function make_rect(x::Int)
        return Rect(Cint(x), Cint(2), Cint(3), Cint(4))
    end

    function describe(rect::Rect)
        return join_texts([describe(rect.x), describe(rect.y), describe(rect.width), describe(rect.height)], " ")
    end

    function run_values(text::String)
        number = Ref{Cint}(0)
        number[] = 5
        count = Ref(1)
        count[] = count[] + ncodeunits(text)
        other = Ref{Any}(nothing)
        other[] = 3
        name = Ref{Union{Nothing,String}}(nothing)
        name[] = text
        rect = Ref(make_rect(1))
        rect[] = make_rect(count[])
        parts = [describe(number[]), describe(count[]), describe(other[] === 3), describe(name[] == text), describe(rect[]), describe(Ref{Ptr{Cvoid}}(C_NULL)[] == C_NULL)]
        return join_texts(parts, ",")
    end

    # The value gets the type of the place, or the exception of Julia.
    function run_changes(text::String)
        parts = String[]
        for number in [0, 1, -1, 127, 128, 255, 256, 2147483647, 2147483648]
            small = Ref{UInt8}(7)
            middle = Ref{Cint}(7)
            try
                middle[] = number
                small[] = number
            catch exception
                push!(parts, describe(exception isa InexactError))
            end
            float = Ref{Float64}(0.5)
            float[] = number
            push!(parts, join_texts([describe(small[]), describe(middle[]), describe(float[])], " "))
        end
        try
            Ref{Cint}(3)[] = 2.5
        catch exception
            push!(parts, describe(exception isa InexactError))
        end
        return join_texts(parts, ",")
    end

    function add_one!(count::Ref{Int})
        count[] = count[] + 1
        return nothing
    end

    function count_tokens(; tokens::Ref{Int} = Ref(0))
        tokens[] = tokens[] + 2
        return tokens[]
    end

    function run_uses(text::String)
        count = Ref(0)
        add = () -> add_one!(count)
        add()
        add()
        add_one!(count)
        holder = Holder(Ref{Union{Nothing,Vector{String}}}(nothing))
        holder.names[] = [text]
        # The place takes a function of its own that names a variable of this method.
        later = Ref{Any}(nothing)
        later[] = () -> length(text)
        same = count
        parts = [describe(count[]), describe(length(holder.names[]::Vector{String})), describe(count_tokens()), describe(count_tokens(tokens = Ref(3))), describe(same === count),
                 describe(Ref(3) === Ref(3)), describe(count isa Ref), describe(count isa Ref{Int}), describe(count isa Ref{Cint}),
                 describe((later[]::Function)()::Int)]
        return join_texts(parts, ",")
    end

    # C writes into each kind of value, for a `Ptr` of its type and for a `Ptr{Cvoid}`.
    function run_c(text::String)
        exponent = Ref{Cint}(0)
        fraction = ccall((:frexp, LIBM), Cdouble, (Cdouble, Ptr{Cint}), 40.0 + Float64(ncodeunits(text)), exponent)
        whole = Ref{Cdouble}()
        rest = ccall((:modf, LIBM), Cdouble, (Cdouble, Ptr{Cvoid}), 2.75, whole)
        ending = Ref{Ptr{UInt8}}(Ptr{UInt8}(C_NULL))
        number = ccall((:strtol, LIBC), Clong, (Ptr{UInt8}, Ptr{Ptr{UInt8}}, Cint), text, ending, Cint(10))
        first = Ref(make_rect(1))
        second = Ref{Rect}()
        ccall((:memcpy, LIBC), Ptr{Cvoid}, (Ptr{Rect}, Ptr{Cvoid}, Csize_t), second, first, Csize_t(16))
        first[] = make_rect(9)
        ccall((:memset, LIBC), Ptr{Cvoid}, (Ptr{Cvoid}, Cint, Csize_t), first, Cint(1), Csize_t(8))
        parts = [describe(fraction), describe(exponent[]), describe(rest), describe(whole[]), describe(number), describe(unsafe_string(ending[])), describe(first[]), describe(second[])]
        return join_texts(parts, ",")
    end

    mutable struct Owner
        number::Ref{Cint}
    end

    # The short-lived boxes put the owner into another page than the `Ref`.
    @noinline function make_owner(count::Int)
        number = Ref{Cint}(3)
        for index in 1:count
            boxes = [Box(index)]
        end
        return Owner(number)
    end

    @noinline function give_number(owner::Owner)
        ccall((:keep_number, KEEPER), Cvoid, (Ptr{Cint},), owner.number)
        return nothing
    end

    # C keeps the address while the program makes 2 MB of short-lived values. In the tests, each search for free memory moves each page that can move. A page
    # with a value whose address is on the stack does not move, so only the owner is there.
    function run_kept(text::String)
        owner = make_owner(5000)
        give_number(owner)
        sum = 0
        for index in 1:20000
            boxes = [Box(index), Box(2 * index)]
            sum = sum + boxes[2].value - boxes[1].value
        end
        ccall((:write_kept_number, KEEPER), Cvoid, (Cint,), Cint(77))
        return join_texts([describe(owner.number[]), describe(sum)], ",")
    end

    # An empty `Ref` can wait in a field or in a constant of the program until a later write. Only a read before this write throws.
    struct Waiting
        names::Ref{Vector{String}}
        count::Ref{Int}
    end

    function read_first_name(waiting::Waiting)
        try
            return waiting.names[][1]
        catch exception
            return describe(exception isa UndefRefError)
        end
    end

    function run_no_value(text::String)
        waiting = Waiting(Ref{Vector{String}}(), Ref{Int}(3))
        open = Ref{Any}()
        parts = [read_first_name(waiting), describe(isassigned(waiting.names)), describe(isassigned(waiting.count)), describe(isassigned(open)), describe(isassigned(Ref(text)))]
        waiting.names[] = [text, "b"]
        open[] = 7
        push!(parts, read_first_name(waiting), describe(isassigned(waiting.names)), describe(isassigned(open)), describe(open[]::Int), describe(isassigned(Ref{Rect}())))
        # Stock Julia has another word for the type, and the same one for the field without a value.
        push!(parts, describe(endswith(sprint(show, Ref{String}()), "{String}(#undef)")))
        return join_texts(parts, ",")
    end
    """
const KEEPER_SOURCE = """
    static int *kept;
    void keep_number(int *number) { kept = number; }
    void write_kept_number(int number) { *kept = number; }
    """

@testset "the library" begin
    @testset "a `Ref` gives what that of Julia gives, also in a call of C" begin
        mktempdir() do folder
            write(joinpath(folder, "keeper.c"), KEEPER_SOURCE)
            keeper = joinpath(folder, "keeper.so")
            run(`cc -shared -fPIC -o $keeper $(joinpath(folder, "keeper.c"))`)
            text = "$(DESCRIPTION_FUNCTIONS)const KEEPER = \"$keeper\"\n$REFERENCE_PROGRAM"
            program = compile_program("$(read_library_group("reference.gl"))\n$text")
            calls = [name => argument for name in ("run_values", "run_changes", "run_uses", "run_c", "run_kept", "run_no_value") for argument in ("", "12 and more")]
            @test find_differences(program, text, calls) == []
            @test all(result -> result.outcome == Giulia.passed, run_calls(program, calls))
            # `Ref{T}()` has only zeros here. In Julia it has any bytes.
            empty = compile_program("$(read_library_group("reference.gl"))\n$text\nfunction run_zeros(text::String)\n return join_texts([describe(Ref{Rect}()[]), describe(Ref{Float64}()[])], \",\")\nend\n")
            @test only(run_calls(empty, ["run_zeros" => ""])).text == "0 0 0 0,0*2+0"
        end
    end

    @testset "each function has a comparison, and gives what the function of Julia gives" begin
        @test allunique(describe_call.(LIBRARY_CALLS))
        @test symdiff(list_library_methods(), describe_call.(LIBRARY_CALLS)) == []
        result = compare_library_calls(MersenneTwister(1), 100)
        @test result.different == 0
        characters = compare_characters()
        @test !characters.is_different && characters.changes > 3000
        @test result.calls == 100 * length(LIBRARY_CALLS) && result.thrown > 50
    end

    @testset "`$name` of an `Int` and a NaN is NaN, also for a signaling one" for name in ("max", "min")
        for types in (["Int", "Float64"], ["Float64", "Int"]), bits in (0x7ff0000000000001, 0xfff0000000000001, 0x7ff8000000000000)
            number = findfirst(call -> call.name == name && call.argument_types == types, LIBRARY_CALLS)
            values = map(type -> type == "Int" ? 17 : reinterpret(Float64, bits), Tuple(types))
            @test isnan(only(read_results(only(run_calls(get_library_program(), ["run_$number" => write_arguments([values])])).text)))
        end
    end

    @testset "`prevpow` is right for the numbers beside each power, also where the one of Julia overflows" begin
        pairs = [(base, number) for base in (3, 8, 10, 1000) for power in 1:62 for number in big(base)^power .+ (-1:1) if number <= typemax(Int)]
        append!(pairs, [(base, typemax(Int)) for base in (2, 3, 8, 128, 2^21, typemax(Int) - 1, typemax(Int))])
        find_power(base, number) = maximum(big(base)^power for power in 0:62 if big(base)^power <= number)
        text = join(("push!(powers, prevpow($base, $number))" for (base, number) in pairs), "\n")
        program = compile_program("$(read_library_group("number.gl"))\nfunction run_powers(text::String)\n powers = Int[]\n $text\n return string(powers)\nend")
        @test only(run_calls(program, ["run_powers" => ""])).text == string(Int[find_power(base, number) for (base, number) in pairs])
    end
    @testset "`isodd` and `iseven` answer for each type of a whole number, also when only the run knows the type" begin
        types = (Bool, Int8, Int16, Int32, Int, UInt8, UInt16, UInt32, UInt64)
        numbers = Any[number for type in types for number in [typemin(type); typemax(type); type === Bool ? type[] : type.(1:4); type <: Signed ? type.(-4:-1) : type[]]]
        # The language reads the smallest `Int` only as a difference, and `repr` of a number without a sign has the digits that give its type.
        write_whole(number) = number isa Union{Bool,Unsigned} ? repr(number) : number === typemin(Int) ? "(-$(typemax(Int)) - 1)" : "$(number isa Int ? "Int" : typeof(number))($number)"
        text = join(("push!(answers, isodd($number))\n push!(answers, iseven($number))" for number in write_whole.(numbers)), "\n ")
        program = compile_program("""
            $(read_library_group("number.gl"))
            function run_known(text::String)
             answers = Bool[]
             $text
             return string(answers)
            end
            function run_open(text::String)
             answers = Bool[]
             for number in Any[$(join(write_whole.(numbers), ", "))]
              push!(answers, isodd(number))
              push!(answers, iseven(number))
             end
             return string(answers)
            end
            """)
        expected = string(Bool[ask(number) for number in numbers for ask in (isodd, iseven)])
        @test [answer.text for answer in run_calls(program, ["run_known" => "", "run_open" => ""])] == [expected, expected]
    end
    @testset "a store loads the library, and a program with a function of an equal name takes it" begin
        mktempdir() do folder
            git(folder, "init", "-q", "-b", "main")
            cp(LIBRARY_FOLDER, joinpath(folder, "library"))
            commit_folder(folder)
            mktempdir() do store
                with_new_server(store; seed = 1) do send
                    ask(arguments...; input = "") = last(send(arguments...; input))
                    @test ask("load", joinpath(folder, "library"), "library") == make_load_answer(2, 1; branch = "library")
                    # Each edit reads the callers of each code with a warning, also of one that nothing calls. So a warning in the library makes each small edit beside it dearer.
                    @test run_store_query(store, "SELECT texts.text FROM lists JOIN texts ON texts.number = lists.item / $KIND_ROOM WHERE lists.list = $LIST_WARNINGS") == []
                    # The folder has what `giulia save` writes.
                    ask("save", "library", joinpath(folder, "library"))
                    @test git(folder, "status", "--porcelain") == ""

                    ask("set", "main"; input = OWN_PROGRAM)
                    @test contains(ask("set", "main"; input = JOINED_TRAIL), "\"errors\": []")
                    constructor = "function Set(text::String)\n return Set{Char}(text)\nend\n\nfunction test_letters()\n return length(Set(\"abca\")) == 3\nend\n"
                    @test contains(ask("set", "main"; input = constructor), "a function can not have the name Set, because Julia uses it")
                    answer = ask("merge", "library", "main")
                    names = match(r"\"same_names\": \[\[\"(max[₀-₉]+)\", \"(max[₀-₉]+)\"\]\]", answer)
                    @test contains(answer, "\"errors\": []") && names !== nothing
                    # A name that means two functions is an error, and with its number it is one of them.
                    @test contains(ask("set", "main"; input = make_mixed_test("max", "max")), "more than one thing has the name max: $(names[1]), $(names[2])")
                    own = match(r"return (max[₀-₉]+)", ask("show", "main", "test_own_max"))[1]
                    other = only(setdiff(names, [own]))
                    @test contains(ask("set", "main"; input = make_mixed_test(own, other)), "\"tests\": {\"passed\": 3, \"problems\": [], \"blocked\": []")
                    # A struct of the library takes a constructor of the program.
                    @test contains(ask("set", "main"; input = constructor), "\"tests\": {\"passed\": 4, \"problems\": [], \"blocked\": []")
                    # `items[end]` of an own list calls `Base.lastindex`, which the library has.
                    @test contains(ask("set", "main"; input = OWN_LIST), "\"tests\": {\"passed\": 5, \"problems\": [], \"blocked\": []")
                    # The second edit changes the body of each loop.
                    @testset "loops with the step $step" for step in (1, 10)
                        @test contains(ask("set", "main"; input = make_loops(step)), "\"tests\": {\"passed\": 7, \"problems\": [], \"blocked\": []")
                    end
                    @test contains(ask("set", "main"; input = OPEN_WRITES), "\"tests\": {\"passed\": 8, \"problems\": [], \"blocked\": []")
                    @test contains(ask("set", "main"; input = OWN_COLLECTIONS), "\"tests\": {\"passed\": 10, \"problems\": [], \"blocked\": []")
                    @test contains(ask("set", "main"; input = JOINED_LISTS), "\"tests\": {\"passed\": 13, \"problems\": [], \"blocked\": []")
                    # The merge joined the methods of `vcat` of both programs in one function. A change of one method reaches the brackets that call it.
                    @test contains(ask("set", "main"; input = make_trail_test("[1, 2, 3]")), "\"tests\": {\"passed\": 14, \"problems\": [], \"blocked\": []")
                    @test contains(ask("set", "main"; input = TURNED_TRAIL * make_trail_test("[3, 1, 2]")), "\"tests\": {\"passed\": 14, \"problems\": [], \"blocked\": []")
                    @test contains(ask("show", "main", "join_steps"), "return [steps; step; lists...]")
                    @test all(line -> contains(ask("show", "main", "make_table"), line), ["    table = [row * column for row in steps, column in 1:2]", "    return [table; 7 8]"])

                    # A range of whole numbers brings no function of the ranges with items of the type `Float64` into the file.
                    answer = ask("set", "main"; input = PRINTED_RANGES * "\n" * OPEN_COUNTS)
                    @test contains(answer, "\"errors\": []")
                    @test contains(answer, "{\"slot\": \"pick_row(Vector{CountedRow}, Any)\", \"change\": \"added\", \"version\": 1, \"result\": {\"old\": null, \"new\": \"CountedRow\"}")
                    @testset "the file of $name" for (name, text, has_floats) in (("print_places", "2:3\n", false), ("print_rows", "1\n2\n", false), ("print_halves", "0.5:0.5:1.5\n", true))
                        path = joinpath(folder, name)
                        @test first(send("build", "main", "$name()", path)) == 0
                        @test read(`$path`, String) == text
                        @test contains(read(path, String), "make_step_range") == has_floats
                    end
                end
            end
        end
    end
end
