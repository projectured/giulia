# A program of the language with a function for each rule that a test compares with stock Julia. The functions of `Text.jl` of the
# compiler belong to the program. A test calls each function that gets one text and whose name starts with `run_` or `fail_`.

const LIMIT = 10
const NEGATIVE = -7
const IS_ON = true
const GREETING = "héllo \"you\" \$name \\ \t end\r\n"
const EMPTY_TEXT = ""
const LIBC = "libc.so.6"

struct Nothing_In_It
end

struct Mixed
    small::UInt8
    number::Int
    flag::Bool
    middle::Int32
end

struct Nested
    mixed::Mixed
    name::String
    empty::Nothing_In_It
    numbers::Vector{Int}
end

mutable struct Counter
    count::Int
    flag::Bool
    last::UInt8
end

mutable struct Tree
    name::String
    children::Vector{Tree}
    counter::Counter
    nested::Nested
end

# ------------------------------------------------------------------------------------------------------------------- descriptions

function describe(number::Int)
    return make_number_text(number)
end

function describe(number::UInt8)
    return make_number_text(Int(number))
end

function describe(number::Int32)
    return make_number_text(Int(number))
end

function describe(number::UInt32)
    return make_number_text(Int(number))
end

function describe(number::UInt64)
    return combine_texts([make_number_text(Int(number >>> 1)), "*2+", make_number_text(Int(number & UInt64(1)))])
end

function describe(flag::Bool)
    if flag
        return "yes"
    end
    return "no"
end

function describe(text::String)
    return combine_texts(["<", text, ">"])
end

function describe(numbers::Vector{Int})
    texts = String[]
    for number in numbers
        push!(texts, describe(number))
    end
    return combine_texts(["[", join_texts(texts, " "), "]"])
end

function describe(mixed::Mixed)
    return join_texts([describe(mixed.small), describe(mixed.number), describe(mixed.flag), describe(mixed.middle)], "/")
end

function describe(nested::Nested)
    return join_texts([describe(nested.mixed), describe(nested.name), describe(nested.numbers)], "|")
end

function describe(counter::Counter)
    return join_texts([describe(counter.count), describe(counter.flag), describe(counter.last)], "~")
end

function read_number(text::String)
    number = 0
    for index in 1:ncodeunits(text)
        if codeunit(text, index) != UInt8(45)
            number = number * 10 + Int(codeunit(text, index)) - 48
        end
    end
    if ncodeunits(text) > 0 && codeunit(text, 1) == UInt8(45)
        return 0 - number
    end
    return number
end

# Writes down when a value is computed.
function note(log::Vector{UInt8}, number::Int)::Int
    append_number!(log, number)
    append_byte!(log, 46)
    return number
end

function note(log::Vector{UInt8}, flag::Bool, number::Int)::Bool
    append_number!(log, number)
    append_byte!(log, 46)
    return flag
end

function note(log::Vector{UInt8}, array::Vector{Int}, number::Int)::Vector{Int}
    append_number!(log, number)
    append_byte!(log, 46)
    return array
end

function note(log::Vector{UInt8}, counter::Counter, number::Int)::Counter
    append_number!(log, number)
    append_byte!(log, 46)
    return counter
end

# -------------------------------------------------------------------------------------------------------------- the order of work

function subtract(first::Int, second::Int, third::Int)
    return first - second - third
end

function run_order_of_values(text::String)
    log = UInt8[]
    subtract(note(log, 1), note(log, 2), note(log, 3))
    sum = note(log, 4) + note(log, 5) * note(log, 6) - note(log, 7)
    array = [note(log, 8), note(log, 9), sum]
    mixed = Mixed(UInt8(note(log, 10)), note(log, 11), note(log, true, 12), Int32(note(log, 13)))
    is_less = note(log, 14) < note(log, 15)
    shifted = note(log, 16) << note(log, 17)
    push!(note(log, array, 18), note(log, 19))
    quotient = div(note(log, 20), note(log, 21))
    return combine_texts([make_text(log), describe(array), describe(mixed), describe(is_less), describe(shifted), describe(quotient)])
end

function run_order_of_assignment(text::String)
    log = UInt8[]
    array = [1, 2, 3]
    note(log, array, 1)[note(log, 2)] = note(log, 3)
    counter = Counter(0, false, UInt8(0))
    note(log, counter, 4).count = note(log, 5)
    array[length(array)] = pop!(array)
    return combine_texts([make_text(log), describe(array), describe(counter)])
end

function run_choices(text::String)
    log = UInt8[]
    flags = [true, false]
    for first in flags
        for second in flags
            for third in flags
                one = note(log, first, 1) && note(log, second, 2) || note(log, third, 3)
                other = note(log, first, 4) || note(log, second, 5) && note(log, third, 6)
                if !one && (other || note(log, third, 7)) || one != other
                    append_byte!(log, 63)
                end
                append_text!(log, describe(one))
                append_text!(log, describe(other))
            end
        end
    end
    return make_text(log)
end

# ------------------------------------------------------------------------------------------------------------------------- loops

function run_ranges(text::String)
    bytes = UInt8[]
    for index in 3:1
        append_text!(bytes, "never")
    end
    for index in -2:2
        append_number!(bytes, index)
        index = index * 100
        append_number!(bytes, index)
    end
    for index in 9223372036854775805:9223372036854775807
        append_number!(bytes, index)
    end
    for index in (-9223372036854775807 - 1):-9223372036854775807
        append_number!(bytes, index)
    end
    last = 3
    for index in 1:last
        last = 10
        append_number!(bytes, last + index)
    end
    return make_text(bytes)
end

function run_hidden_variables(text::String)
    bytes = UInt8[]
    index = 50
    for index in 1:2
        for index in 7:8
            append_number!(bytes, index)
        end
        append_number!(bytes, index)
    end
    append_number!(bytes, index)
    for index in [5, 6]
        append_number!(bytes, index)
    end
    append_number!(bytes, index)
    return make_text(bytes)
end

function run_jumps(text::String)
    bytes = UInt8[]
    count = 0
    while true
        count = count + 1
        if count == 2
            continue
        elseif count > 6
            break
        end
        for index in 1:5
            if index == count
                continue
            elseif index > 3
                break
            end
            append_number!(bytes, count * 10 + index)
            append_byte!(bytes, 32)
        end
        while count < 4
            count = count + 1
            if rem(count, 2) == 0
                continue
            end
            break
        end
    end
    return make_text(bytes)
end

function find_first(numbers::Vector{Int}, limit::Int)
    for number in numbers
        while true
            if number > limit
                return number
            end
            break
        end
    end
    return -1
end

function count_down(number::Int)
    while true
        if number <= 0
            return number
        end
        number = number - 3
    end
end

function run_returns(text::String)
    numbers = [3, 5, 8, 13]
    return describe([find_first(numbers, 4), find_first(numbers, 100), find_first(Int[], 0), count_down(10), count_down(-5)])
end

function run_changed_arrays(text::String)
    grown = [1, 2, 3]
    visited = Int[]
    for number in grown
        push!(visited, number)
        if length(grown) < 20
            push!(grown, number * 2)
            push!(grown, number + 100)
        end
    end
    shrunk = [1, 2, 3, 4, 5]
    for number in shrunk
        push!(visited, 0 - number)
        pop!(shrunk)
    end
    replaced = [1, 2]
    for number in replaced
        replaced = [9, 9, 9, 9]
        push!(visited, number)
    end
    return combine_texts([describe(grown), describe(visited), describe(shrunk), describe(replaced)])
end

# ------------------------------------------------------------------------------------------------------------- structs and arrays

function change!(counter::Counter)
    counter.count = counter.count + 1
    counter.flag = !counter.flag
    counter.last = UInt8(255)
end

function make_nested(name::String)
    return Nested(Mixed(UInt8(250), -1, true, Int32(-2147483648)), name, Nothing_In_It(), [1, 2])
end

function run_structs(text::String)
    counter = Counter(1, false, UInt8(7))
    same = counter
    change!(same)
    tree = Tree("root", Tree[], counter, make_nested("inside"))
    push!(tree.children, Tree("leaf", [Tree("deep", Tree[], Counter(5, true, UInt8(1)), make_nested(""))], counter, tree.nested))
    tree.children[1].children[1].counter.count = 77
    tree.children[1].counter.count = tree.children[1].counter.count + 40
    tree.children[1].name = "other"
    push!(tree.nested.numbers, 3)
    kept = tree.nested
    tree.nested = make_nested("new")
    tree.nested.numbers[2] = 22
    return join_texts([describe(counter), describe(tree.children[1].children[1].counter), tree.children[1].name, describe(kept), describe(tree.nested),
                       describe(tree.children[1].nested)], "; ")
end

function run_arrays(text::String)
    mixed = Mixed[]
    flags = Bool[]
    empties = [Nothing_In_It()]
    lists = [Int[], [1]]
    bytes = UInt8[]
    for index in 1:40
        push!(mixed, Mixed(UInt8(index), index * index, rem(index, 3) == 0, Int32(0 - index)))
        push!(flags, rem(index, 5) < 2)
        push!(empties, Nothing_In_It())
        push!(lists, [index, length(lists)])
        push!(lists[1], index)
    end
    mixed[2] = mixed[40]
    flags[7] = !flags[7]
    empties[3] = empties[1]
    same = lists[3]
    other = copy(lists)
    deep = copy(lists[3])
    same[1] = 1000
    push!(deep, -1)
    push!(other, Int[])
    sum = 0
    for one in mixed
        if one.flag
            sum = sum + one.number - Int(one.middle) + Int(one.small)
        end
    end
    for flag in flags
        append_text!(bytes, describe(flag))
    end
    last = pop!(mixed)
    return join_texts([describe(sum), describe(mixed[2]), describe(last), make_text(bytes), describe(length(empties)), describe(lists[3]), describe(other[3]),
                       describe(deep), describe(length(lists)), describe(length(other)), describe(lists[1])], "; ")
end

function run_large_arrays(text::String)
    numbers = Int[]
    small = UInt8[]
    texts = String[]
    for index in 1:100000
        push!(numbers, index * index)
        push!(small, UInt8(rem(index, 256)))
        if rem(index, 100) == 0
            push!(texts, make_number_text(index))
        end
    end
    other = copy(numbers)
    while length(numbers) > 10
        pop!(numbers)
    end
    push!(numbers, 5)
    sum = 0
    for index in 1:length(other)
        sum = xor(sum * 3, other[index] + Int(small[index]))
    end
    return join_texts([describe(sum), describe(numbers), describe(ncodeunits(combine_texts(texts))), describe(other[11])], "; ")
end

# -------------------------------------------------------------------------------------------------------------------------- texts

function run_texts(text::String)
    bytes = [UInt8(104), UInt8(0), UInt8(255)]
    made = String(copy(bytes))
    push!(bytes, UInt8(1))
    texts = ["", EMPTY_TEXT, GREETING, "hello", "hellp", "hell", made, "a
b"]
    result = UInt8[]
    for one in texts
        append_number!(result, ncodeunits(one))
        for other in texts
            append_text!(result, describe(one == other))
            append_text!(result, describe(one != other))
        end
    end
    append_text!(result, GREETING)
    append_number!(result, length(bytes))
    append_number!(result, Int(codeunit(made, 3)))
    return make_text(result)
end

function run_constants(text::String)
    return join_texts([describe(LIMIT + NEGATIVE), describe(IS_ON && LIMIT == 10), EMPTY_TEXT, describe(ncodeunits(GREETING)), describe([LIMIT, NEGATIVE])], ",")
end

# ------------------------------------------------------------------------------------------------------------------------ numbers

function run_wrapped_numbers(text::String)
    largest = 9223372036854775807
    return join_texts([describe(largest + 1), describe(largest * largest), describe(-2 - largest - 1), describe(UInt8(200) + UInt8(100)), describe(UInt8(3) - UInt8(5)),
                       describe(UInt8(16) * UInt8(17)), describe(Int32(2147483647) + Int32(1)), describe(UInt32(0) - UInt32(1)), describe(UInt64(0) - UInt64(1))], ",")
end

function run_flags(text::String)
    bytes = UInt8[]
    for first in [true, false]
        append_text!(bytes, describe(!first))
        append_number!(bytes, Int(first))
        append_number!(bytes, Int(UInt8(first)))
        for second in [true, false]
            append_text!(bytes, describe(first & second))
            append_text!(bytes, describe(first | second))
            append_text!(bytes, describe(xor(first, second)))
            append_text!(bytes, describe(first == second))
            append_text!(bytes, describe(first != second))
        end
    end
    return make_text(bytes)
end

# ------------------------------------------------------------------------------------------------------------------------ the end

function fail_index(text::String)
    values = [1, 2, 3]
    return describe(values[read_number(text)])
end

function fail_new_element(text::String)
    values = [true, false]
    values[read_number(text)] = true
    return describe(values[1])
end

function fail_byte(text::String)
    return describe(codeunit("abc", read_number(text)))
end

function fail_empty_array(text::String)
    values = [5]
    for index in 1:read_number(text)
        pop!(values)
    end
    return "complete"
end

function fail_error(text::String)
    if text != ""
        error(text)
    end
    return "no error"
end

function stop_with(number::Int)::Int
    error(combine_texts(["number ", describe(number)]))
end

# Julia computes the new value before the array and the index, and the object of a field before its new value.
function fail_in_order(text::String)
    values = [1]
    counters = [Counter(0, false, UInt8(0))]
    number = read_number(text)
    if number == 1
        values[stop_with(1)] = stop_with(2)
    elseif number == 2
        values[5] = stop_with(2)
    elseif number == 3
        counters[stop_with(1)].count = stop_with(2)
    elseif number == 4
        push!([stop_with(1)], stop_with(2))
    elseif number == 5
        values[2] = values[3]
    elseif number == 6
        counters[7].count = values[3]
    elseif number == 7
        return describe(div(stop_with(1), 0))
    elseif number == 8
        return describe(number == 8 || stop_with(1) == 2)
    elseif number == 9
        return describe(number == 8 && stop_with(1) == 2)
    end
    return describe(values)
end

function go_deep(depth::Int)::Int
    if depth == 0
        return 0
    end
    return go_deep(depth - 1) + 1
end

# LLVM can make a loop from a simple recursion. The division prevents this.
function go_deep_without_end(depth::Int)::Int
    return div(go_deep_without_end(depth + 1), 2) + depth
end

function run_deep_calls(text::String)
    return describe(go_deep(10000))
end

function fail_deep_calls(text::String)
    return describe(go_deep_without_end(1))
end

# ------------------------------------------------------------------------------------------------------------------- C functions

function get_c_length(text::String)
    return ccall((:strlen, LIBC), Int, (Ptr{UInt8},), text)
end

function run_c_functions(text::String)
    bytes = [UInt8(1), UInt8(2), UInt8(3), UInt8(4)]
    start = ccall((:memset, LIBC), Ptr{UInt8}, (Ptr{UInt8}, Int32, Int), bytes, Int32(65), 3)
    same = ccall((:memchr, LIBC), Ptr{UInt8}, (Ptr{UInt8}, Int32, Int), bytes, Int32(4), 4)
    nowhere = ccall((:memchr, LIBC), Ptr{UInt8}, (Ptr{UInt8}, Int32, Int), bytes, Int32(5), 4)
    numbers = [1, 2]
    ccall((:memcpy, LIBC), Cvoid, (Ptr{UInt8}, Ptr{UInt8}, UInt64), numbers, [-5, 6], UInt64(8))
    negative = ccall((:abs, LIBC), Int32, (Int32,), Int32(-5)) - Int32(9)
    upper = ccall((:toupper, LIBC), Int32, (Int32,), Int32(104))
    quotient = ccall((:labs, LIBC), Int, (Int,), -9223372036854775807)
    order = ccall((:strcmp, LIBC), Int32, (Ptr{UInt8}, Ptr{UInt8}), "abc", "abd") < Int32(0)
    address = ccall((:strchr, LIBC), Ptr{UInt8}, (Ptr{UInt8}, Int32), GREETING, Int32(34))
    return join_texts([make_text(bytes), describe(Int(same) - Int(start)), describe(Int(nowhere)), describe(numbers), describe(negative), describe(upper),
                       describe(quotient), describe(order), describe(get_c_length(GREETING)), describe(get_c_length("")), describe(get_c_length(address)),
                       describe(address == nowhere), describe(nowhere == nowhere)], ",")
end

function get_c_length(address::Ptr{UInt8})
    return ccall((:strlen, LIBC), UInt32, (Ptr{UInt8},), address)
end

function run_c_calls_in_loops(text::String)
    sum = 0
    for word in ["a", "bcd", "", text]
        sum = sum * 10 + get_c_length(word)
        ccall((:srand, LIBC), Cvoid, (UInt32,), UInt32(sum))
    end
    return describe(sum)
end
