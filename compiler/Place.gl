# The keys that order the things of a group. A key is a text of digits and small letters, and the order is that of the bytes. Between two
# keys there is always another one, so a thing can move without a new key for any other thing. No key ends with a `0`.

const KEY_DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
const KEY_BASE = 36

function get_key_digit(key::String, index::Int)
    byte = get_byte(key, index)
    if is_digit(byte)
        return byte - 48
    end
    return byte - 87
end

# A key between two others, where `low` is before `high`. The empty text is the start for `low`, and the end for `high`.
function make_middle_key(low::String, high::String)
    bytes = UInt8[]
    has_end = high != ""
    index = 1
    while true
        low_digit = 0
        if index <= ncodeunits(low)
            low_digit = get_key_digit(low, index)
        end
        high_digit = KEY_BASE
        if has_end
            high_digit = get_key_digit(high, index)
        end
        if high_digit - low_digit > 1
            push!(bytes, codeunit(KEY_DIGITS, low_digit + div(high_digit - low_digit, 2) + 1))
            return make_text(bytes)
        end
        push!(bytes, codeunit(KEY_DIGITS, low_digit + 1))
        # After a digit that is lower than the one of `high`, each text is before `high`.
        has_end = has_end && high_digit == low_digit
        index = index + 1
    end
end

# The things that one edit adds to the end of a group have one start for their keys. So they stay together when two agents add to the
# same group, and their branches are merged. The start has a number, and then two digits by chance.
const START_SIZE = 4
const CHANCE_SIZE = 2
const COUNT_SIZE = 3
const START_COUNT = 45360                    # how many keys with three more digits have one start

# Write a number with some digits. Return whether it fits.
function append_key_digits!(bytes::Vector{UInt8}, number::Int, size::Int)
    digits = UInt8[]
    rest = number
    for index in 1:size
        push!(digits, codeunit(KEY_DIGITS, rem(rest, KEY_BASE) + 1))
        rest = div(rest, KEY_BASE)
    end
    while length(digits) > 0
        push!(bytes, pop!(digits))
    end
    return rest == 0
end

# The start of the keys after all others. `key` is the last one of the group, or "".
function make_key_start(key::String, chance::Int)
    number = 0
    for index in 1:START_SIZE
        number = number * KEY_BASE
        if index <= ncodeunits(key)
            number = number + get_key_digit(key, index)
        end
    end
    bytes = UInt8[]
    if !append_key_digits!(bytes, number + 1, START_SIZE)
        return make_middle_key(key, "")
    end
    append_key_digits!(bytes, chance, CHANCE_SIZE)
    return make_text(bytes)
end

# The key of the thing with a number from 1 to `START_COUNT`. Each multiple of 36 is left out, because no key ends with a `0`.
function make_counted_key(start::String, count::Int)
    bytes = UInt8[]
    append_text!(bytes, start)
    append_key_digits!(bytes, count + div(count - 1, KEY_BASE - 1), COUNT_SIZE)
    return make_text(bytes)
end
