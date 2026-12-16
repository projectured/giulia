# Puts some texts and numbers into one text, and reads them again. Each part is its size, a `:` and its bytes.

function append_field!(bytes::Vector{UInt8}, text::String)
    append_number!(bytes, ncodeunits(text))
    append_byte!(bytes, 58)
    append_text!(bytes, text)
end

function append_number_field!(bytes::Vector{UInt8}, number::Int)
    append_field!(bytes, make_number_text(number))
end

function read_field!(reader::TextReader)
    first = reader.place
    while get_byte(reader.text, reader.place) != 58
        reader.place = reader.place + 1
    end
    size = read_integer(reader.text, first, reader.place - 1)
    first = reader.place + 1
    reader.place = first + size
    return get_text_part(reader.text, first, first + size - 1)
end

function read_number_field!(reader::TextReader)
    text = read_field!(reader)
    return read_integer(text, 1, ncodeunits(text))
end
