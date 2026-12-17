# Gives each different text a number: 1, 2, 3, … in the order in which the texts come. Two texts are
# equal when their numbers are equal, and a number never changes.

mutable struct TextTable
    texts::Vector{String}
    places::Vector{Int}          # the number of the text at the place of its hash, or 0; the length is a power of 2
end

function make_text_table()
    return TextTable(String[], make_zeros(64))
end

function make_zeros(count::Int)
    numbers = Int[]
    for index in 1:count
        push!(numbers, 0)
    end
    return numbers
end

# The hash of Fowler, Noll and Vo, with a last step that brings the high bits down.
function compute_text_hash(text::String)
    hash = UInt64(1469598103934665603)
    for index in 1:ncodeunits(text)
        hash = xor(hash, UInt64(codeunit(text, index))) * UInt64(1099511628211)
    end
    return xor(hash, hash >>> 32)
end

# The place of a text in `places`: the one that holds its number, or the free one where it belongs.
function find_place(table::TextTable, text::String)
    place = Int(compute_text_hash(text) & UInt64(length(table.places) - 1)) + 1
    while table.places[place] != 0 && table.texts[table.places[place]] != text
        place = place + 1
        if place > length(table.places)
            place = 1
        end
    end
    return place
end

# The number of a text, or 0 when the table does not have it.
function find_number(table::TextTable, text::String)
    return table.places[find_place(table, text)]
end

function get_number!(table::TextTable, text::String)
    place = find_place(table, text)
    if table.places[place] == 0
        push!(table.texts, text)
        table.places[place] = length(table.texts)
        if 2 * length(table.texts) > length(table.places)
            # The table grows at any time, so it calls no function that would be in the record of only some answers.
            size = 4 * length(table.places)
            table.places = Int[]
            for place in 1:size
                push!(table.places, 0)
            end
            for number in 1:length(table.texts)
                table.places[find_place(table, table.texts[number])] = number
            end
        end
        return length(table.texts)
    end
    return table.places[place]
end

function get_text(table::TextTable, number::Int)
    return table.texts[number]
end
