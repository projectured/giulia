# The answers of the server in the language as values of JSON, for the tests and the comparison of the instances.

"""
Read a value of JSON from a text, from the place `place` on: an object, a list, a text, a whole number, `true`, `false` or `null`. Return the value and the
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
                    print(bytes, get(Dict('n' => '\n', 't' => '\t'), escape, escape))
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
    return (word == "true" ? true : word == "false" ? false : word == "null" ? nothing : parse(Int, word)), last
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
