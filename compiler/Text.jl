# Bytes and texts. A text is built in a list of bytes, and one byte is handled as an `Int`.

function get_byte(text::String, index::Int)
    return Int(codeunit(text, index))
end

# The byte at a place, or -1 after the end of the text.
function peek_byte(text::String, index::Int)
    if index > ncodeunits(text)
        return -1
    end
    return Int(codeunit(text, index))
end

# Whether a byte is one of those in a text.
function is_byte_in(byte::Int, text::String)
    for index in 1:ncodeunits(text)
        if get_byte(text, index) == byte
            return true
        end
    end
    return false
end

function append_byte!(bytes::Vector{UInt8}, byte::Int)
    push!(bytes, UInt8(byte))
end

function append_text!(bytes::Vector{UInt8}, text::String)
    for index in 1:ncodeunits(text)
        push!(bytes, codeunit(text, index))
    end
end

function append_number!(bytes::Vector{UInt8}, number::Int)
    if number < 0
        append_byte!(bytes, 45)
    end
    # The digits come from a number that is not positive, because the smallest number has no positive one.
    rest = number
    if number > 0
        rest = 0 - number
    end
    digits = UInt8[]
    while rest < 0 || length(digits) == 0
        push!(digits, UInt8(48 - rem(rest, 10)))
        rest = div(rest, 10)
    end
    while length(digits) > 0
        push!(bytes, pop!(digits))
    end
end

function make_text(bytes::Vector{UInt8})
    return String(copy(bytes))
end

function make_number_text(number::Int)
    bytes = UInt8[]
    append_number!(bytes, number)
    return make_text(bytes)
end

function join_texts(texts::Vector{String}, separator::String)
    bytes = UInt8[]
    for index in 1:length(texts)
        if index > 1
            append_text!(bytes, separator)
        end
        append_text!(bytes, texts[index])
    end
    return make_text(bytes)
end

function combine_texts(texts::Vector{String})
    return join_texts(texts, "")
end

function get_text_part(text::String, first::Int, last::Int)
    bytes = UInt8[]
    for index in first:last
        push!(bytes, codeunit(text, index))
    end
    return make_text(bytes)
end

function starts_with(text::String, start::String)
    if ncodeunits(text) < ncodeunits(start)
        return false
    end
    for index in 1:ncodeunits(start)
        if codeunit(text, index) != codeunit(start, index)
            return false
        end
    end
    return true
end

# Whether one text comes before another one. The order is that of the bytes, as in Julia.
function is_before(text::String, other::String)
    for index in 1:ncodeunits(text)
        if index > ncodeunits(other)
            return false
        end
        if codeunit(text, index) != codeunit(other, index)
            return codeunit(text, index) < codeunit(other, index)
        end
    end
    return ncodeunits(text) < ncodeunits(other)
end

function sort_texts!(texts::Vector{String})
    for index in 2:length(texts)
        text = texts[index]
        place = index
        while place > 1 && is_before(text, texts[place - 1])
            texts[place] = texts[place - 1]
            place = place - 1
        end
        texts[place] = text
    end
end

function has_number(numbers::Vector{Int}, number::Int)
    for other in numbers
        if other == number
            return true
        end
    end
    return false
end

# Remove one entry. The order of the others can change.
function remove_number!(numbers::Vector{Int}, number::Int)
    for index in 1:length(numbers)
        if numbers[index] == number
            numbers[index] = numbers[length(numbers)]
            pop!(numbers)
            return
        end
    end
end
