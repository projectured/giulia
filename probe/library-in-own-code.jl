# Ten functions of the library of Julia in our own code: one simple function for each kind of value that the editor gives them. Each name
# differs from the name in Julia, so that both run in one process. library-against-julia.jl compares them with Julia.
#
# The own code uses only what the machine of Giulia gives, or what the plan gives the language:
#   - an array with room for some elements, `Vector{T}(undef, count)`, its length and its elements, and the part of the machine that gives it
#     more room (the section "The machine", which is `grow` of Machine.c in Giulia);
#   - the bytes of a text, a new text that the code fills before another code reads it, a text from bytes, and a part of a text without a
#     copy (`Base.raw_substring`);
#   - the C functions `memchr`, `memcmp` and `memcpy`;
#   - the bits of a character and of a float, and a tuple of floats that stays in the registers;
#   - the type that the compiler finds for a call (`Core.Compiler.return_type`).
# `@inbounds` stands where the loop itself proves the index. The compiler of Giulia must leave out the check at these places.
#
# A section starts with a line `# Library: <name>`. library-against-julia.jl counts the lines of code in each section.
#
# `get_character_start`, `get_next_index` and the order of `compute_sum` follow the rules of base/strings/string.jl and base/reduce.jl of
# Julia v1.14.0-beta2, under the MIT licence of Julia (THIRD-PARTY.md).

# Library: the machine

function get_room(items::Vector)
    return length(items.ref.mem) - Base.memoryrefoffset(items.ref) + 1
end

function set_length!(items::Vector, count::Int)
    setfield!(items, :size, (count,))
    return items
end

# Gives the array room for two times as many elements, as `grow` of Machine.c.
function grow_room!(items::Vector{T}) where {T}
    room = get_room(items)
    memory = Memory{T}(undef, room < 4 ? 8 : 2 * room)
    length(items) > 0 && unsafe_copyto!(memoryref(memory), items.ref, length(items))
    setfield!(items, :ref, memoryref(memory))
    return items
end

# An array of bytes that becomes a text without a copy, as `make_text` of the machine could give.
function make_text_bytes(count::Int)
    return Base.StringVector(count)
end

# A new text with room for `count` bytes, which the code fills before another code reads it.
function make_empty_text(count::Int)
    return Base._string_n(count)
end

function set_text_byte!(text::String, index::Int, byte::UInt8)
    GC.@preserve text unsafe_store!(pointer(text), byte, index)
    return text
end

function make_room!(items::Vector, count::Int)
    while get_room(items) < count
        grow_room!(items)
    end
    return items
end

function find_byte(text::String, byte::UInt8, start::Int)
    count = ncodeunits(text)
    start > count && return 0
    found = GC.@preserve text ccall(:memchr, Ptr{UInt8}, (Ptr{UInt8}, Cint, Csize_t), pointer(text) + start - 1, byte, count - start + 1)
    return found == C_NULL ? 0 : Int(found - pointer(text)) + 1
end

function has_bytes_at(text::String, index::Int, pattern::String)
    count = ncodeunits(pattern)
    index + count - 1 > ncodeunits(text) && return false
    return GC.@preserve text pattern ccall(:memcmp, Cint, (Ptr{UInt8}, Ptr{UInt8}, Csize_t), pointer(text) + index - 1, pointer(pattern), count) == 0
end

function copy_bytes!(bytes::Vector{UInt8}, at::Int, text::Union{String,SubString{String}}, first::Int, count::Int)
    count > 0 && GC.@preserve bytes text unsafe_copyto!(pointer(bytes) + at - 1, pointer(text) + first - 1, count)
    return bytes
end

function compare_bytes(a::String, b::String)
    count = min(ncodeunits(a), ncodeunits(b))
    order = GC.@preserve a b ccall(:memcmp, Cint, (Ptr{UInt8}, Ptr{UInt8}, Csize_t), pointer(a), pointer(b), count)
    return order != 0 ? Int(order) : ncodeunits(a) - ncodeunits(b)
end

# Library: push!

function push_item!(items::Vector{T}, item::T) where {T}
    count = length(items)
    if count == get_room(items)
        grow_room!(items)
    end
    set_length!(items, count + 1)
    @inbounds items[count + 1] = item
    return items
end

# Library: sum

function compute_sum(items::Vector{Int})
    total = 0
    for item in items
        total += item
    end
    return total
end

# The width of a row of floats. Julia has 8 with AVX-512 and 4 with AVX2, and Giulia has 8 on each processor (decision 10 of the plan).
const LANES = 8

# Julia adds a short list in its order, and a long one in halves, down to parts of at most 1,024 elements.
function compute_sum(items::Vector{Float64})
    count = length(items)
    count == 0 && return 0.0
    count >= 16 && return add_in_halves(items, 1, count)
    total = items[1]
    for index in 2:count
        total += items[index]
    end
    return total
end

function add_in_halves(items::Vector{Float64}, first::Int, last::Int)
    first == last && return items[first]
    last - first < 1024 && return add_in_lanes(items, first, last)
    middle = first + (last - first) >> 1
    return add_in_halves(items, first, middle) + add_in_halves(items, middle + 1, last)
end

# Adds in the order of the loop with `@simd` that LLVM makes for Julia: four rows of `LANES` floats, then one row of 4 floats, then one float
# after the other. A row ends as two halves that are added, until one float is left. A row is a tuple, so that it stays in the registers.
function add_in_lanes(items::Vector{Float64}, first::Int, last::Int)
    total = items[first] + items[first + 1]
    count = last - first - 1
    index = first + 2
    if count >= 4 * LANES
        zero = (-0.0, -0.0, -0.0, -0.0, -0.0, -0.0, -0.0, -0.0)
        row1 = (total, -0.0, -0.0, -0.0, -0.0, -0.0, -0.0, -0.0)
        row2 = zero
        row3 = zero
        row4 = zero
        for _ in 1:div(count, 4 * LANES)
            row1 = add_row(row1, items, index)
            row2 = add_row(row2, items, index + LANES)
            row3 = add_row(row3, items, index + 2 * LANES)
            row4 = add_row(row4, items, index + 3 * LANES)
            index += 4 * LANES
        end
        row = add_rows(row4, add_rows(row3, add_rows(row2, row1)))
        total = ((row[1] + row[5]) + (row[3] + row[7])) + ((row[2] + row[6]) + (row[4] + row[8]))
    end
    if count >= 4 && (count < 4 * LANES || count & (4 * LANES - 4) != 0)
        row = (total, -0.0, -0.0, -0.0)
        while index + 3 <= last
            row = @inbounds (row[1] + items[index], row[2] + items[index + 1], row[3] + items[index + 2], row[4] + items[index + 3])
            index += 4
        end
        total = (row[1] + row[3]) + (row[2] + row[4])
    end
    while index <= last
        total += items[index]
        index += 1
    end
    return total
end

function add_row(row::NTuple{8,Float64}, items::Vector{Float64}, index::Int)
    return @inbounds (row[1] + items[index], row[2] + items[index + 1], row[3] + items[index + 2], row[4] + items[index + 3],
                      row[5] + items[index + 4], row[6] + items[index + 5], row[7] + items[index + 6], row[8] + items[index + 7])
end

function add_rows(a::NTuple{8,Float64}, b::NTuple{8,Float64})
    return (a[1] + b[1], a[2] + b[2], a[3] + b[3], a[4] + b[4], a[5] + b[5], a[6] + b[6], a[7] + b[7], a[8] + b[8])
end

# Library: sort!

# An integer becomes a key with the same order: its bits with the highest bit changed.
function sort_items!(items::Vector{Int})
    count = length(items)
    count <= 20 && return sort_by_insertion!(items, 1, count)
    keys = Vector{UInt64}(undef, count)
    for index in 1:count
        @inbounds keys[index] = reinterpret(UInt64, items[index]) ⊻ 0x8000000000000000
    end
    sort_keys!(keys)
    for index in 1:count
        @inbounds items[index] = reinterpret(Int, keys[index] ⊻ 0x8000000000000000)
    end
    return items
end

# A float becomes a key with the order of `isless`. Each `NaN` goes to the end, and the `NaN`s keep their order, as in Julia.
function sort_items!(items::Vector{Float64})
    length(items) <= 20 && return sort_by_insertion!(items, 1, length(items))
    keys = Vector{UInt64}(undef, length(items))
    others = Float64[]
    kept = 0
    for item in items
        if item != item
            push_item!(others, item)
        else
            kept += 1
            @inbounds keys[kept] = get_float_key(item)
        end
    end
    sort_keys!(set_length!(keys, kept))
    for index in 1:kept
        bits = @inbounds keys[index]
        @inbounds items[index] = reinterpret(Float64, bits >= 0x8000000000000000 ? bits & 0x7fffffffffffffff : ~bits)
    end
    for index in 1:length(others)
        @inbounds items[kept + index] = others[index]
    end
    return items
end

function sort_items!(items::Vector{String})
    count = length(items)
    count <= 20 && return sort_by_insertion!(items, 1, count)
    return sort_by_merge!(items, Vector{String}(undef, count), 1, count)
end

function is_before(a::T, b::T) where {T<:Union{Int,UInt64}}
    return a < b
end

function is_before(a::String, b::String)
    return compare_bytes(a, b) < 0
end

# The order of `isless`: -0.0 before 0.0, and each `NaN` after each other float.
function is_before(a::Float64, b::Float64)
    b != b && return a == a
    a != a && return false
    return get_float_key(a) < get_float_key(b)
end

function get_float_key(item::Float64)
    bits = reinterpret(UInt64, item)
    return bits >= 0x8000000000000000 ? ~bits : bits | 0x8000000000000000
end

function sort_by_insertion!(items::Vector{T}, first::Int, last::Int) where {T}
    for index in first + 1:last
        item = @inbounds items[index]
        place = index
        while place > first && is_before(item, @inbounds items[place - 1])
            @inbounds items[place] = items[place - 1]
            place -= 1
        end
        @inbounds items[place] = item
    end
    return items
end

# Keeps the order of equal elements, as the sort of Julia.
function sort_by_merge!(items::Vector{T}, scratch::Vector{T}, first::Int, last::Int) where {T}
    last - first < 20 && return sort_by_insertion!(items, first, last)
    middle = first + (last - first) >> 1
    sort_by_merge!(items, scratch, first, middle)
    sort_by_merge!(items, scratch, middle + 1, last)
    is_before(items[middle + 1], items[middle]) || return items
    for index in first:middle
        scratch[index] = items[index]
    end
    left = first
    right = middle + 1
    place = first
    while left <= middle
        if right <= last && is_before(items[right], scratch[left])
            items[place] = items[right]
            right += 1
        else
            items[place] = scratch[left]
            left += 1
        end
        place += 1
    end
    return items
end

# Sorts the keys by their distance from the smallest one: by a count when the distances are few, else by eleven bits in each pass, the lowest
# bits first. A pass for the bits that no distance has is left out.
function sort_keys!(keys::Vector{UInt64})
    count = length(keys)
    count <= 20 && return sort_by_insertion!(keys, 1, count)
    smallest = keys[1]
    largest = keys[1]
    for key in keys
        smallest = min(smallest, key)
        largest = max(largest, key)
    end
    for index in 1:count
        @inbounds keys[index] -= smallest
    end
    if largest - smallest < count
        sort_by_count!(keys, Int(largest - smallest))
    else
        sort_by_bits!(keys, largest - smallest)
    end
    for index in 1:count
        @inbounds keys[index] += smallest
    end
    return keys
end

function sort_by_count!(keys::Vector{UInt64}, largest::Int)
    counts = zeros(Int, largest + 1)
    for key in keys
        @inbounds counts[key + 1] += 1
    end
    place = 1
    for key in 0:largest
        for _ in 1:@inbounds counts[key + 1]
            @inbounds keys[place] = key
            place += 1
        end
    end
    return keys
end

function sort_by_bits!(keys::Vector{UInt64}, largest::UInt64)
    count = length(keys)
    source = keys
    target = Vector{UInt64}(undef, count)
    counts = Vector{Int}(undef, 2048)
    shift = 0
    while shift < 64 - leading_zeros(largest)
        fill!(counts, 0)
        for key in source
            @inbounds counts[(key >> shift) & 0x7ff + 1] += 1
        end
        place = 1
        for digit in 1:2048
            number = @inbounds counts[digit]
            @inbounds counts[digit] = place
            place += number
        end
        for key in source
            digit = (key >> shift) & 0x7ff + 1
            @inbounds target[counts[digit]] = key
            @inbounds counts[digit] += 1
        end
        sorted = target
        target = source
        source = sorted
        shift += 11
    end
    source === keys || unsafe_copyto!(keys, 1, source, 1, count)
    return keys
end

# Library: map

function map_items(f, items::Vector{T}) where {T}
    R = Core.Compiler.return_type(f, Tuple{T})
    isconcretetype(R) || error("map_items has no code for a function whose result has no exact type")
    result = Vector{R}(undef, length(items))
    for index in 1:length(items)
        @inbounds result[index] = f(items[index])
    end
    return result
end

# Library: filter

function filter_items(f, items::Vector{T}) where {T}
    result = Vector{T}(undef, length(items))
    kept = 0
    for item in items
        if f(item)
            kept += 1
            @inbounds result[kept] = item
        end
    end
    return set_length!(result, kept)
end

# Library: findfirst

function find_first(f, items::Vector{T}) where {T}
    for index in 1:length(items)
        if f(@inbounds items[index])
            return index
        end
    end
    return nothing
end

function find_first(pattern::String, text::String)
    return find_text(text, pattern, 1)
end

# Library: texts

# The index of the character that holds the byte at `index`, as `thisind` of Julia.
function get_character_start(text::String, index::Int)
    count = ncodeunits(text)
    (index == 0 || index == count + 1) && return index
    1 <= index <= count || throw(BoundsError(text, index))
    (codeunit(text, index) & 0xc0 == 0x80 && index > 1) || return index
    byte = codeunit(text, index - 1)
    0xc0 <= byte <= 0xf7 && return index - 1
    (byte & 0xc0 == 0x80 && index > 2) || return index
    byte = codeunit(text, index - 2)
    0xe0 <= byte <= 0xf7 && return index - 2
    (byte & 0xc0 == 0x80 && index > 3) || return index
    byte = codeunit(text, index - 3)
    0xf0 <= byte <= 0xf7 && return index - 3
    return index
end

function is_character_start(text::String, index::Int)
    return 1 <= index <= ncodeunits(text) && get_character_start(text, index) == index
end

# The index after the character at `index`, as `nextind` of Julia.
function get_next_index(text::String, index::Int)
    index == 0 && return 1
    count = ncodeunits(text)
    1 <= index <= count || throw(BoundsError(text, index))
    lead = codeunit(text, index)
    0x80 <= lead <= 0xf7 || return index + 1
    if lead < 0xc0
        start = get_character_start(text, index)
        start >= index && return index + 1
        index = start
        lead = codeunit(text, index)
        (lead < 0x80 || lead >= 0xf8) && return index + 1
    end
    index += 1
    index > count && return index
    codeunit(text, index) & 0xc0 == 0x80 || return index
    index += 1
    (index > count || lead < 0xe0) && return index
    codeunit(text, index) & 0xc0 == 0x80 || return index
    index += 1
    (index > count || lead < 0xf0) && return index
    return codeunit(text, index) & 0xc0 == 0x80 ? index + 1 : index
end

function get_previous_index(text::String, index::Int)
    0 < index <= ncodeunits(text) + 1 || throw(BoundsError(text, index))
    while index > 1
        index -= 1
        is_character_start(text, index) && return index
    end
    return index - 1
end

function get_last_index(text::String)
    return get_character_start(text, ncodeunits(text))
end

# The bytes of a character lie in its 32 bits from the highest byte down, as in Julia.
function count_bytes(character::Char)
    bits = reinterpret(UInt32, character)
    bits & 0x00ffffff == 0 && return 1
    bits & 0x0000ffff == 0 && return 2
    bits & 0x000000ff == 0 && return 3
    return 4
end

function get_byte(character::Char, number::Int)
    return UInt8((reinterpret(UInt32, character) >> (32 - 8 * number)) & 0xff)
end

function get_character(text::String, index::Int)
    bits = UInt32(0)
    for number in 1:get_next_index(text, index) - index
        bits |= UInt32(codeunit(text, index + number - 1)) << (32 - 8 * number)
    end
    return reinterpret(Char, bits)
end

function make_part(text::String, first::Int, last::Int)
    first <= last || return @inbounds Base.raw_substring(text, 1, 0)
    return @inbounds Base.raw_substring(text, first, get_next_index(text, last) - first)
end

# The first index from `start` on where the character starts, or 0.
function find_character(text::String, character::Char, start::Int)
    count = ncodeunits(text)
    start == count + 1 && return 0
    1 <= start <= count || throw(BoundsError(text, start))
    is_character_start(text, start) || throw(StringIndexError(text, start))
    first = get_byte(character, 1)
    (first < 0x80 || first >= 0xf8) && return find_byte(text, first, start)
    bytes = count_bytes(character)
    index = find_byte(text, first, start)
    while index != 0
        if is_character_start(text, index) && get_next_index(text, index) - index == bytes && has_character_at(text, index, character, bytes)
            return index
        end
        index = find_byte(text, first, index + 1)
    end
    return 0
end

function has_character_at(text::String, index::Int, character::Char, bytes::Int)
    for number in 2:bytes
        codeunit(text, index + number - 1) == get_byte(character, number) || return false
    end
    return true
end

# The first place from `start` on where the bytes of `pattern` are, or 0.
function find_bytes(text::String, pattern::String, start::Int)
    count = ncodeunits(text)
    (start < 1 || start > count + 1) && throw(BoundsError(codeunits(text), start))
    ncodeunits(pattern) == 0 && return start
    (count == 0 || start - 1 > count - ncodeunits(pattern)) && return 0
    first = codeunit(pattern, 1)
    index = find_byte(text, first, start)
    while index != 0
        has_bytes_at(text, index, pattern) && return index
        index = find_byte(text, first, index + 1)
    end
    return 0
end

# The place of the first `pattern` from `start` on, as `findnext` of Julia: a pattern of one character is found as a character, a longer one
# as bytes.
function find_text(text::String, pattern::String, start::Int)
    last = get_last_index(pattern)
    if last == 1
        index = find_character(text, get_character(pattern, 1), start)
    else
        if ncodeunits(pattern) > 0 && 1 <= start <= ncodeunits(text)
            is_character_start(text, start) || throw(StringIndexError(text, start))
        end
        index = find_bytes(text, pattern, start)
    end
    ncodeunits(pattern) == 0 && return index:index - 1
    return index >= 1 ? (index:index + last - 1) : nothing
end

function find_separator(text::String, separator::String, start::Int)
    return find_text(text, separator, start)
end

function find_separator(text::String, separator::Char, start::Int)
    index = find_character(text, separator, start)
    return index == 0 ? nothing : index:index
end

# Library: split

function split_text(text::String, separator::Union{Char,String})
    parts = SubString{String}[]
    count = ncodeunits(text)
    start = 1
    found = find_separator(text, separator, 1)
    while found !== nothing && first(found) <= count
        next = get_next_index(text, last(found))
        if start < next
            push_item!(parts, make_part(text, start, get_previous_index(text, first(found))))
            start = next
        end
        found = find_separator(text, separator, next <= first(found) ? get_next_index(text, first(found)) : next)
    end
    push_item!(parts, make_part(text, start, get_last_index(text)))
    return parts
end

# Library: join

function join_texts(items::Vector{T}, separator::String) where {T<:Union{String,SubString{String}}}
    count = 0
    for item in items
        count += ncodeunits(item)
    end
    count += max(length(items) - 1, 0) * ncodeunits(separator)
    bytes = make_text_bytes(count)
    at = 1
    for index in 1:length(items)
        if index > 1
            copy_bytes!(bytes, at, separator, 1, ncodeunits(separator))
            at += ncodeunits(separator)
        end
        item = items[index]
        copy_bytes!(bytes, at, item, 1, ncodeunits(item))
        at += ncodeunits(item)
    end
    return String(bytes)
end

function join_texts(items::Vector{Int}, separator::String)
    return join_texts(map_items(make_string, items), separator)
end

# Library: replace

function replace_text(text::String, change::Pair{String,String})
    return replace_pattern(text, change.first, change.second)
end

function replace_text(text::String, change::Pair{Char,Char})
    return replace_pattern(text, change.first, change.second)
end

function find_change(text::String, pattern::Union{Char,String}, start::Int)
    found = find_separator(text, pattern, start)
    return found === nothing ? (ncodeunits(text) + 2:0) : found
end

# As `replace` of Julia with one pair: an empty pattern is found before each character and at the end, but not right after another one.
function replace_pattern(text::String, pattern::Union{Char,String}, replacement::Union{Char,String})
    after = ncodeunits(text) + 1
    found = find_change(text, pattern, 1)
    first(found) > after && return text
    bytes = make_text_bytes(0)
    index = 1
    while first(found) <= after
        if index == 1 || index <= last(found)
            append_bytes!(bytes, text, index, first(found) - index)
            append_bytes!(bytes, replacement)
        end
        if last(found) < first(found)
            index = first(found)
            first(found) == after && break
            next = get_next_index(text, first(found))
        else
            index = next = get_next_index(text, last(found))
        end
        if first(found) < next
            found = find_change(text, pattern, next)
        end
    end
    if index <= get_last_index(text)
        append_bytes!(bytes, text, index, get_next_index(text, get_last_index(text)) - index)
    end
    return String(bytes)
end

function append_bytes!(bytes::Vector{UInt8}, text::String, first::Int, count::Int)
    used = length(bytes)
    make_room!(bytes, used + count)
    set_length!(bytes, used + count)
    return copy_bytes!(bytes, used + 1, text, first, count)
end

function append_bytes!(bytes::Vector{UInt8}, text::String)
    return append_bytes!(bytes, text, 1, ncodeunits(text))
end

function append_bytes!(bytes::Vector{UInt8}, character::Char)
    for number in 1:count_bytes(character)
        push_item!(bytes, get_byte(character, number))
    end
    return bytes
end

# Library: string

const DIGIT_PAIRS = "00010203040506070809101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899"
const POWERS_OF_TEN = [UInt64(10)^power for power in 0:19]

function make_string(number::Int)
    rest = number < 0 ? reinterpret(UInt64, 0 - number) : reinterpret(UInt64, number)
    count = count_digits(rest) + (number < 0 ? 1 : 0)
    text = make_empty_text(count)
    index = count
    while rest >= 100
        pair = 2 * Int(rem(rest, 100)) + 1
        rest = div(rest, 100)
        set_text_byte!(text, index, codeunit(DIGIT_PAIRS, pair + 1))
        set_text_byte!(text, index - 1, codeunit(DIGIT_PAIRS, pair))
        index -= 2
    end
    if rest >= 10
        pair = 2 * Int(rest) + 1
        set_text_byte!(text, index, codeunit(DIGIT_PAIRS, pair + 1))
        set_text_byte!(text, index - 1, codeunit(DIGIT_PAIRS, pair))
    else
        set_text_byte!(text, index, UInt8('0') + UInt8(rest))
    end
    number < 0 && set_text_byte!(text, 1, UInt8('-'))
    return text
end

# 1,233 / 4,096 is a little more than log10(2), so the guess from the bits is right or one too large.
function count_digits(number::UInt64)
    number < 10 && return 1
    guess = (1233 * (64 - leading_zeros(number | 1))) >> 12 + 1
    return guess - (number < @inbounds(POWERS_OF_TEN[guess]) ? 1 : 0)
end
