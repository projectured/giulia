# The answers of the server in the language as values of JSON, and the text of a value that an answer shows, for the tests and the comparison of the
# instances.

"""
Read a value of JSON from a text, from the place `place` on: an object, a list, a text, a number, `true`, `false` or `null`. Return the value and the
place after it.
"""
function read_json_value(text, place = 1)
    place = something(findnext(!isspace, text, place), place)
    character = text[place]
    if character == '{' || character == '['
        is_object = character == '{'
        values = is_object ? Dict{String,Any}() : Any[]
        place = something(findnext(!isspace, text, place + 1), place + 1)
        while text[place] != (is_object ? '}' : ']')
            if is_object
                key, place = read_json_value(text, place)
                place = findnext(==(':'), text, place) + 1
                values[key], place = read_json_value(text, place)
            else
                value, place = read_json_value(text, place)
                push!(values, value)
            end
            place = something(findnext(!isspace, text, place), place)
            text[place] == ',' && (place = something(findnext(!isspace, text, place + 1), place + 1))
        end
        return values, place + 1
    elseif character == '"'
        bytes = IOBuffer()
        place += 1
        while text[place] != '"'
            if text[place] == '\\'
                escape = text[place + 1]
                if escape == 'u'
                    print(bytes, Char(parse(Int, text[place+2:place+5]; base = 16)))
                    place += 6
                else
                    print(bytes, get(Dict('n' => '\n', 't' => '\t', 'r' => '\r', 'b' => '\b', 'f' => '\f'), escape, escape))
                    place += 2
                end
            else
                print(bytes, text[place])
                place = nextind(text, place)
            end
        end
        return String(take!(bytes)), place + 1
    end
    last = something(findnext(in(",]} \n"), text, place), ncodeunits(text) + 1)
    word = text[place:prevind(text, last)]
    return (word == "true" ? true : word == "false" ? false : word == "null" ? nothing : @something tryparse(Int, word) parse(Float64, word)), last
end

"The answer of a command as JSON, with its exit code as `code`."
function read_json_answer((code, text))
    answer = first(read_json_value(text))
    answer isa AbstractDict || error("the answer is no object: $text")
    answer["code"] = code
    return answer
end

"Send a command and read its answer as JSON."
ask_json(send, arguments...; input = "") = read_json_answer(send(arguments...; input))

"""
The text that the answer of a request shows of a print: the whole print when it has at most 10,000 bytes, and else its first 5,000 bytes,
` ⋯ n bytes ⋯ ` and its last 4,950 bytes. The start ends before a character that it does not hold whole, and the end starts at the first byte of a
character.
"""
function cut_answer_text(text::String)
    total = ncodeunits(text)
    total <= 10_000 && return text
    start_end = find_start_end(text)
    end_start = total - 4_950 + 1
    while end_start <= total && is_continuation(codeunit(text, end_start))
        end_start += 1
    end
    between = end_start - start_end - 1
    return String(codeunits(text)[1:start_end]) * " ⋯ $between bytes ⋯ " * String(codeunits(text)[end_start:total])
end

"The place of the last byte of the start that the answer shows of a print of more than 10,000 bytes."
function find_start_end(text::String)
    start_end = 5_000
    while start_end > 0 && is_continuation(codeunit(text, start_end + 1))
        start_end -= 1
    end
    return start_end
end

is_continuation(byte::UInt8) = byte & 0xc0 == 0x80
