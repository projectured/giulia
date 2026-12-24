# Measure 3 of the steps 2 to 7, 9 and 10 of the plan plan/pending/the-summary-of-a-method-holds-its-facts.md: a call of a method that declares a fact, or that can break the condition
# of a struct, at the safety level 2, against the same call at level 0. The limit is 2 times.
#
# At level 2, the code of a method that declares `no_outside_effect` keeps the word `active_declaration` of the machine, writes its own slot
# there, and writes the old value back at its end. The code of a method that declares `reads_only` also asks the machine for a number of the
# content of each argument, at its start and at its end. The code of a method that declares `ends` computes its measure, walks from the word
# of the machine for its group of methods to the record of the nearest call of the same method, compares the two measures, and keeps a record
# of its own in its frame. The code of a `while` with a measure computes the measure at each pass and compares it with that of the pass before. The code
# of a method that declares `throws_nothing` or `throws` keeps a record in its frame with the declared types, and only a throw reads it. The
# code of a method that declares `makes_nothing` or `makes` asks the machine for the bytes that the run took, at its start and at its end. The code of
# a method that can break the `maintains` of a struct puts the value into a list of the machine and calls the condition at its end. At level 0 the method has none of
# this code. The probe builds each program into executables at both levels, and a third executable at level 2 from the program without the `declares` and the `maintains`:
#
#   selects      the method declares `no_outside_effect` and calls a function with a value of an open type, so the call selects its method
#                when the program runs. This is the call for which a declaration counts, because the compiler can not say what it reaches.
#   leaf         the method declares `no_outside_effect`, computes a number and calls nothing.
#   same nested  the method of `selects` runs inside of a method that declares `same_result`, so each pass has two methods that declare.
#   number       the program asks for the number of a struct that can change, and declares nothing. The machine reads the word at each level.
#   reads small  the method declares `reads_only`, and its arguments are a value of an open type and a struct with two numbers.
#   reads first  the method declares `reads_only`, gets an array of 1,000 numbers, and reads one of them.
#   reads sum    the method declares `reads_only`, gets an array of 1,000 numbers, and adds them all.
#   ends self    the method declares `ends` and calls itself two times, so its calls are a tree. The record of the nearest call is one step away.
#   ends pair    two methods call each other, and one of them declares `ends`. At level 0 each call is the last work of its method.
#   ends far     a method that declares `ends` runs inside of 1 to 1,000 calls of another method that declares `ends`. The two methods are
#                in two groups, so the walk passes no record of these calls.
#   loop search  the `while` of a binary search in an array of 1,024 numbers declares `ends`, so a call has about 10 passes.
#   loop sum     the `while` that adds the 1,000 numbers of an array declares `ends`.
#   throws small the method declares `throws_nothing` and reads one number of an array. It is the smallest method that needs the declaration.
#   throws open  the method declares `throws_nothing` and calls a function with a value of an open type.
#   throws catch the method declares `throws, BoundsError`, and each second call throws one, which its caller catches.
#   makes small  the method declares `makes_nothing` and reads one number of an array, as the method of `throws small`.
#   makes open   the method declares `makes_nothing` and calls a function with a value of an open type.
#   depth self   the method of `ends self` declares a depth in the place of the measure.
#   bytes open   the method of `makes open` declares a number of bytes.
#   bytes copy   the method copies an array of 100 numbers, and declares its bytes with the length of the array.
#   keeps field  the method assigns a field of a list that its condition reads. The condition compares two numbers.
#   keeps array  the method changes an element of the array of the list.
#   keeps read   the method gives the array of the list to a method that only reads it, so it needs no check.
#   keeps made   each pass makes a value of a struct that can not change.
#   keeps loop   one call assigns the field of one list many times.
#   keeps given  the method assigns the field and then gives the list to a method that reads it, so the condition runs before this call and at the end.
#
# Run: julia --startup-file=no --project probe/declaration-costs.jl [<program> ...]
#
# With the names of some programs, such as `ends-self ends-far`, the probe runs only these.
#
# The probe works in /var/tmp/giulia-declaration-costs, and removes the folder at its end.

using Giulia

const ROOT = dirname(@__DIR__)
const WORK = "/var/tmp/giulia-declaration-costs"
const RUN_COUNT = 9

median(values) = (sorted = sort(values); n = length(sorted); isodd(n) ? sorted[(n + 1) ÷ 2] : (sorted[n ÷ 2] + sorted[n ÷ 2 + 1]) / 2)

"Start the server of a program `giulia` on a new store, give `action` a function that sends a command, and stop the server."
function with_server(action, giulia::String, store::String)
    rm(store; recursive = true, force = true)
    mkpath(store)
    process = open(pipeline(`$giulia start $store`; stderr = joinpath(WORK, "server-errors")))
    startswith(readline(process), "The server is ready.") || error("the server did not start: $(read(joinpath(WORK, "server-errors"), String))")
    function send(arguments...; input = "")
        answer = IOBuffer()
        client = run(pipeline(ignorestatus(`$(joinpath(store, "giulia")) $arguments`); stdin = IOBuffer(input), stdout = answer))
        return client.exitcode, String(take!(answer))
    end
    try
        return action(send)
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

"Build the function `run_loop` of a program into an executable at a level, and return its path."
function build_executable(giulia::String, name::String, program::String, level::Int)
    path = joinpath(WORK, name)
    with_server(giulia, joinpath(WORK, "store-$name")) do send
        number = match(r"^# program (\d+)", last(send("show", "main")))[1]
        code, answer = send("set", "main", "--from", number; input = program)
        code == 0 || error("the program of $name was refused: $answer")
        code, answer = send("build", "main", "run_loop(Vector{String})", path, "--safety", string(level))
        code == 0 || error("the build of $name failed: $answer")
    end
    return path
end

# The count of the arguments is in each bound and in each value, so LLVM can not compute the loop when it compiles.
const SELECTS = """
    abstract type Source end
    struct Fixed <: Source
        number::Int
    end
    struct Scaled <: Source
        scale::Int
    end
    function read_source(source::Fixed)
        return source.number
    end
    function read_source(source::Scaled)
        return source.scale * 2
    end
    function read_declared(source::Source)
        declares(no_outside_effect)
        return read_source(source)
    end
    function run_loop(arguments::Vector{String})::Int
        sources = Source[]
        push!(sources, Fixed(1 + length(arguments)))
        push!(sources, Scaled(2))
        total = 0
        for index in 1:(100000000 + length(arguments))
            total = total + read_declared(sources[1 + rem(index, 2)])
        end
        return rem(total, 200)
    end
    """

const SAME_NESTED = replace(SELECTS, "function run_loop" => """
    function read_same(source::Source)
        declares(same_result)
        return read_declared(source)
    end
    function run_loop""", "total + read_declared(" => "total + read_same(")

const NUMBER = """
    mutable struct Tally
        total::Int
    end
    function run_loop(arguments::Vector{String})::Int
        tally = Tally(length(arguments))
        for index in 1:(200000000 + length(arguments))
            tally.total = tally.total + Int(objectid(tally) & UInt64(1))
        end
        return rem(tally.total, 200)
    end
    """

const LEAF = """
    function get_share(part::Int, whole::Int)
        declares(no_outside_effect)
        return part * 100 + whole
    end
    function run_loop(arguments::Vector{String})::Int
        total = 0
        count = length(arguments)
        for index in 1:(200000000 + count)
            total = total + get_share(rem(index, 50 + count), 100 - count)
        end
        return rem(total, 200)
    end
    """

const READS_SMALL = """
    abstract type Source end
    struct Fixed <: Source
        number::Int
    end
    struct Scaled <: Source
        scale::Int
    end
    mutable struct Tally
        total::Int
        calls::Int
    end
    function read_source(source::Fixed, tally::Tally)
        return source.number + tally.total
    end
    function read_source(source::Scaled, tally::Tally)
        return source.scale * 2 + tally.calls
    end
    function read_declared(source::Source, tally::Tally)
        declares(reads_only)
        return read_source(source, tally)
    end
    function run_loop(arguments::Vector{String})::Int
        sources = Source[]
        push!(sources, Fixed(1 + length(arguments)))
        push!(sources, Scaled(2))
        tally = Tally(1, 2)
        total = 0
        for index in 1:(20000000 + length(arguments))
            total = total + read_declared(sources[1 + rem(index, 2)], tally)
        end
        return rem(total, 200)
    end
    """

"A program whose method gets an array of 1,000 numbers and does the work of `body` with it, in a loop of `count` calls."
make_array_program(body::String, count::Int) = """
    abstract type Source end
    struct Fixed <: Source
        number::Int
    end
    struct Scaled <: Source
        scale::Int
    end
    function read_source(source::Fixed)
        return source.number
    end
    function read_source(source::Scaled)
        return source.scale * 2
    end
    function read_declared(numbers::Vector{Int}, source::Source)
        declares(reads_only)
    $body
    end
    function run_loop(arguments::Vector{String})::Int
        sources = Source[]
        push!(sources, Fixed(1 + length(arguments)))
        push!(sources, Scaled(2))
        numbers = Int[]
        for index in 1:1000
            push!(numbers, index + length(arguments))
        end
        total = 0
        for index in 1:($count + length(arguments))
            total = rem(total + read_declared(numbers, sources[1 + rem(index, 2)]), 1000000)
        end
        return rem(total, 200)
    end
    """

const READS_FIRST = make_array_program("    return numbers[1] + read_source(source)", 2000000)
const READS_SUM = make_array_program("    sum = read_source(source)\n    for number in numbers\n        sum = sum + number\n    end\n    return sum", 2000000)

const ENDS_SELF = """
    function count_nodes(depth::Int)::Int
        declares(ends, measure = depth)
        if depth <= 1
            return 1
        end
        return count_nodes(depth - 1) + count_nodes(depth - 2) + 1
    end
    function run_loop(arguments::Vector{String})::Int
        total = 0
        for index in 1:(1000 + length(arguments))
            total = rem(total + count_nodes(22 + length(arguments)), 1000000)
        end
        return rem(total, 200)
    end
    """

const ENDS_PAIR = """
    function is_even(number::Int)::Bool
        declares(ends, measure = number)
        if number == 0
            return true
        end
        return is_odd(number - 1)
    end
    function is_odd(number::Int)::Bool
        if number == 0
            return false
        end
        return is_even(number - 1)
    end
    function run_loop(arguments::Vector{String})::Int
        total = 0
        for index in 1:(4000000 + length(arguments))
            if is_even(40 + rem(index, 7) + length(arguments))
                total = total + 1
            end
        end
        return rem(total, 200)
    end
    """

const ENDS_FAR = """
    function walk_down(depth::Int, value::Int)::Int
        declares(ends, measure = depth)
        if depth <= 0
            return read_leaf(value)
        end
        return rem(walk_down(depth - 1, value) + read_leaf(depth), 1000000)
    end
    function read_leaf(value::Int)::Int
        declares(ends, measure = 1)
        return value * 2 + 1
    end
    function run_loop(arguments::Vector{String})::Int
        total = 0
        for index in 1:(100000 + length(arguments))
            total = rem(total + walk_down(1000 + length(arguments), index), 1000000)
        end
        return rem(total, 200)
    end
    """

const LOOP_SEARCH = """
    function find_place(values::Vector{Int}, value::Int)
        low = 1
        high = length(values)
        while low < high
            declares(ends, measure = high - low)
            middle = div(low + high, 2)
            if values[middle] < value
                low = middle + 1
            else
                high = middle
            end
        end
        return low
    end
    function run_loop(arguments::Vector{String})::Int
        values = Int[]
        for index in 1:1024
            push!(values, index * 3)
        end
        total = 0
        for index in 1:(4000000 + length(arguments))
            total = rem(total + find_place(values, rem(index * 7919, 3072)), 1000000)
        end
        return rem(total, 200)
    end
    """

const LOOP_SUM = """
    function sum_values(values::Vector{Int})
        total = 0
        index = 1
        while index <= length(values)
            declares(ends, measure = length(values) - index)
            total = total + values[index]
            index = index + 1
        end
        return total
    end
    function run_loop(arguments::Vector{String})::Int
        values = Int[]
        for index in 1:(1000 + length(arguments))
            push!(values, index)
        end
        total = 0
        for index in 1:(300000 + length(arguments))
            values[1] = index
            total = rem(total + sum_values(values), 1000000)
        end
        return rem(total, 200)
    end
    """

const THROWS_SMALL = """
    function read_value(values::Vector{Int}, index::Int)
        declares(throws_nothing)
        return values[index]
    end
    function run_loop(arguments::Vector{String})::Int
        values = Int[]
        for index in 1:(1000 + length(arguments))
            push!(values, index)
        end
        total = 0
        for index in 1:(200000000 + length(arguments))
            total = total + read_value(values, 1 + rem(index, 1000))
        end
        return rem(total, 200)
    end
    """

const THROWS_OPEN = replace(SELECTS, "declares(no_outside_effect)" => "declares(throws_nothing)")

const THROWS_CATCH = """
    function read_value(values::Vector{Int}, index::Int)
        declares(throws, BoundsError)
        return values[index]
    end
    function read_or_zero(values::Vector{Int}, index::Int)
        try
            return read_value(values, index)
        catch
            return 0
        end
    end
    function run_loop(arguments::Vector{String})::Int
        values = Int[]
        for index in 1:(1000 + length(arguments))
            push!(values, index)
        end
        total = 0
        for index in 1:(4000000 + length(arguments))
            total = total + read_or_zero(values, 1 + rem(index, 2) * 5000)
        end
        return rem(total, 200)
    end
    """

const MAKES_SMALL = replace(THROWS_SMALL, "declares(throws_nothing)" => "declares(makes_nothing)")

const MAKES_OPEN = replace(SELECTS, "declares(no_outside_effect)" => "declares(makes_nothing)")

const DEPTH_SELF = replace(ENDS_SELF, "measure = depth" => "depth = 30")

const BYTES_OPEN = replace(SELECTS, "declares(no_outside_effect)" => "declares(makes, bytes = 64)")

const BYTES_COPY = """
    function copy_values(values::Vector{Int})::Vector{Int}
        declares(makes, bytes = 8 * length(values) + 48)
        return copy(values)
    end
    function run_loop(arguments::Vector{String})::Int
        values = Int[]
        for index in 1:(100 + length(arguments))
            push!(values, index)
        end
        total = 0
        for index in 1:(10000000 + length(arguments))
            total = total + copy_values(values)[1 + rem(index, 100)]
        end
        return rem(total, 200)
    end
    """

const KEEPS_START = """
    mutable struct List
        items::Vector{Int}
        count::Int
    end
    maintains(List, list -> list.count <= length(list.items))
    struct Span
        first::Int
        last::Int
    end
    maintains(Span, span -> span.first <= span.last)
    function make_list(size::Int)
        items = Int[]
        for index in 1:size
            push!(items, index)
        end
        return List(items, 0)
    end
    function read_item(items::Vector{Int}, index::Int)
        return items[index]
    end
    """

"A program that does a step for each pass of a loop with a list of 1,000 numbers. `definitions` holds the method of the step."
make_keeps_program(definitions::String, step::String, count::Int) = KEEPS_START * definitions * """
    function run_loop(arguments::Vector{String})::Int
        list = make_list(1000 + length(arguments))
        total = 0
        for index in 1:($count + length(arguments))
            total = total + $step
        end
        return rem(total, 200)
    end
    """

const KEEPS_FIELD = make_keeps_program("""
    function set_count!(list::List, count::Int)
        list.count = count
        return count
    end
    """, "set_count!(list, rem(index, 1000))", 100_000_000)

const KEEPS_ARRAY = make_keeps_program("""
    function set_item!(list::List, index::Int)
        list.items[index] = index
        return index
    end
    """, "set_item!(list, 1 + rem(index, 1000))", 100_000_000)

const KEEPS_READ = make_keeps_program("""
    function give_item(list::List, index::Int)
        return read_item(list.items, index)
    end
    """, "give_item(list, 1 + rem(index, 1000))", 100_000_000)

const KEEPS_MADE = make_keeps_program("""
    function get_size(span::Span)
        return span.last - span.first
    end
    """, "get_size(Span(rem(index, 1000), 1000))", 200_000_000)

const KEEPS_GIVEN = make_keeps_program("""
    function read_next(list::List, index::Int)
        return list.items[index]
    end
    function give_list!(list::List, index::Int)
        list.count = index - 1
        return read_next(list, index)
    end
    """, "give_list!(list, 1 + rem(index, 1000))", 100_000_000)

const KEEPS_LOOP = make_keeps_program("""
    function set_counts!(list::List, count::Int)
        for index in 1:count
            list.count = rem(index, 1000)
        end
        return list.count
    end
    """, "set_counts!(list, 10000)", 10_000)

remove_declaration(program::String) = replace(program, r"^ *(declares|maintains)\([^\n]*\)\n"m => "")

"The median and the range of the runs of each executable of a program, in turns: level 2, level 0, and level 2 without the declaration."
function compare_levels(giulia::String, name::String, program::String)
    paths = [build_executable(giulia, "$name-level-2", program, 2), build_executable(giulia, "$name-level-0", program, 0),
             build_executable(giulia, "$name-without", remove_declaration(program), 2)]
    times = [Float64[] for _ in paths]
    for _ in 1:RUN_COUNT, index in eachindex(paths)
        push!(times[index], @elapsed run(ignorestatus(`$(paths[index])`)))
    end
    return [(median(values), extrema(values)) for values in times]
end

format_time((middle, (low, high))) = "$(round(middle; digits = 3)) s ($(round(low; digits = 3)) to $(round(high; digits = 3)))"

function run_measure()
    mkpath(WORK)
    try
        giulia = Giulia.build_server(joinpath(WORK, "build"))
        for (name, program) in (("selects", SELECTS), ("leaf", LEAF), ("same-nested", SAME_NESTED), ("number", NUMBER),
                                ("reads-small", READS_SMALL), ("reads-first", READS_FIRST), ("reads-sum", READS_SUM),
                                ("ends-self", ENDS_SELF), ("ends-pair", ENDS_PAIR), ("ends-far", ENDS_FAR), ("loop-search", LOOP_SEARCH), ("loop-sum", LOOP_SUM),
                                ("throws-small", THROWS_SMALL), ("throws-open", THROWS_OPEN), ("throws-catch", THROWS_CATCH),
                                ("makes-small", MAKES_SMALL), ("makes-open", MAKES_OPEN),
                                ("depth-self", DEPTH_SELF), ("bytes-open", BYTES_OPEN), ("bytes-copy", BYTES_COPY),
                                ("keeps-field", KEEPS_FIELD), ("keeps-array", KEEPS_ARRAY), ("keeps-read", KEEPS_READ), ("keeps-made", KEEPS_MADE), ("keeps-loop", KEEPS_LOOP),
                                ("keeps-given", KEEPS_GIVEN))
            isempty(ARGS) || name in ARGS || continue
            level_2, level_0, without = compare_levels(giulia, name, program)
            println("$name: level 2 ", format_time(level_2), ", level 0 ", format_time(level_0), ", level 2 without the declaration ", format_time(without),
                    "; level 2 against level 0: ", round(first(level_2) / first(level_0); digits = 2), " times")
        end
    finally
        rm(WORK; recursive = true, force = true)
    end
end

run_measure()
