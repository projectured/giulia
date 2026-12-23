# The limit of an answer, and the lists of an answer that share its room, such as the changes and the errors of an edit.

"The largest number of characters of the entries in an answer. The answer says how many entries it left out."
const ANSWER_LIMIT = 10_000

"The limit that the words of a command give. `--all` takes it away."
read_answer_limit(words::Vector{String}) = "--all" in words ? typemax(Int) : ANSWER_LIMIT

"One list of an answer. An entry can have a short form, which has the number of some names in place of the names."
struct AnswerList
    entries::Vector
    short_entries::Vector
end

AnswerList(entries::Vector) = AnswerList(entries, [])

"The characters of an entry, with the two between it and the next one."
measure_entry(entry) = length(sprint(write_json, entry)) + 2

measure_entries(entries::Vector) = sum(measure_entry, entries; init = 0)

"""
What an answer shows of each of its lists, with at most `limit` characters together, and the number of the entries that it leaves out of each list. A list that
needs less than an equal part of the room is complete, and the others share the rest. A list that is not complete then shows its short entries.
"""
function share_room(lists::NamedTuple, limit::Int)
    all_entries = Vector[list.entries for list in lists]
    sizes = map(measure_entries, all_entries)
    is_short = (sizes .> divide_room(sizes, limit)) .& [!isempty(list.short_entries) for list in lists]
    all_entries[is_short] = [list.short_entries for list in lists][is_short]
    sizes[is_short] = map(measure_entries, all_entries[is_short])
    shown = map(take_entries, all_entries, divide_room(sizes, limit))
    names = NamedTuple{keys(lists)}
    return names(Tuple(shown)), names(Tuple(length.(all_entries) .- length.(shown)))
end

"The room of each list, from the sizes of all of them."
function divide_room(sizes::Vector{Int}, limit::Int)
    rooms, rest, open_places = copy(sizes), limit, collect(eachindex(sizes))
    while !isempty(open_places)
        part = div(rest, length(open_places))
        small_places = filter(place -> sizes[place] <= part, open_places)
        if isempty(small_places)
            rooms[open_places] .= part
            break
        end
        rest -= sum(sizes[small_places])
        setdiff!(open_places, small_places)
    end
    return rooms
end

"The first entries of a list that fit into a room."
take_entries(entries::Vector, room::Int) = entries[1:count(<=(room), cumsum(map(measure_entry, entries)))]

"The field that says how many entries of each list are not in the answer."
function describe_left_out(left_out::NamedTuple)
    counts = NamedTuple(name => count for (name, count) in pairs(left_out) if count > 0)
    return isempty(counts) ? (;) : (; left_out = counts)
end

"A field with some names when their list fits into a room, and otherwise with their number. The rest of the room comes with it."
function describe_names_or_count(name::Symbol, names::Vector, room::Int)
    size = length(sprint(write_json, names))
    size > room && return (; Symbol(name, "_count") => length(names)), room
    return (; name => names), room - size
end
