# Writes an answer as JSON. The fields keep the order of the named tuple.

write_json(io::IO, value::Union{Int,Bool}) = print(io, value)
write_json(io::IO, ::Nothing) = print(io, "null")

function write_json(io::IO, text::AbstractString)
    print(io, '"')
    for character in text
        if character in ('"', '\\')
            print(io, '\\', character)
        elseif character == '\n'
            print(io, "\\n")
        elseif character < ' ' || !isvalid(character)
            print(io, isvalid(character) ? "\\u" * string(UInt32(character); base = 16, pad = 4) : "\\ufffd")
        else
            print(io, character)
        end
    end
    print(io, '"')
end

function write_json(io::IO, values::AbstractVector)
    print(io, '[')
    for (index, value) in enumerate(values)
        index == 1 || print(io, ", ")
        write_json(io, value)
    end
    print(io, ']')
end

function write_json(io::IO, fields::NamedTuple)
    print(io, '{')
    for (index, (name, value)) in enumerate(pairs(fields))
        print(io, index == 1 ? "\"" : ", \"", name, "\": ")
        write_json(io, value)
    end
    print(io, '}')
end
