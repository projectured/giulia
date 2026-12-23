# The large program of the tasks for agents: the areas of the company around the shop, about 50 times the size of the shop.
#
# `agent-tasks/areas.txt` is the table of the areas, and `agent-tasks/area-parts.txt` has the text of their definitions. This file fills the names and the
# sample values of each area into the text. It computes the expected values of the tests from the sample values, and not with the text of the functions. The
# same table always gives the same program.

using Dates: Dates

"A field of a thing. `limit` is the number from which it is large. `has_share` says that functions take a percentage of it."
struct AreaField
    name::String
    kind::Symbol                             # `:text`, `:number`, `:amount`, `:day`, `:link` or `:customer`
    unit::String
    limit::Int
    has_share::Bool
end

"An area. A move is a verb and two states."
struct Area
    number::Int
    thing::String
    things::String
    letters::String
    is_person::Bool
    comments::Vector{String}
    fields::Vector{AreaField}
    states::Vector{String}
    moves::Vector{NTuple{3,String}}
end

"A definition of an area. `form_count` is the number of texts for it. `failing_call` ends with the error of the function."
struct AreaDefinition
    group::String
    name::String
    text::String
    form_count::Int
    failing_call::String
end

is_area_test(definition) = startswith(definition.name, "test_")

"""
What is different in a form of the areas. With a `currency`, `format_money` gets it as in the solution of the task 5-currency, and the tests use it. With
`has_number`, a customer has the names of 6-customer-number. With `has_error_names`, an error starts with the name of its function as in 8-error-names.
`changes` are the numbers of the functions, from 1 to 40, that have another text and do the same.
"""
Base.@kwdef struct AreaSettings
    currency::String = ""
    has_number::Bool = false
    has_error_names::Bool = false
    changes::UnitRange{Int} = 1:0
end

const AREA_CHANGE_COUNT = 40

# The table.

function read_areas(path = joinpath(@__DIR__, "agent-tasks", "areas.txt"))
    areas = Area[]
    for line in eachline(path)
        words = split(line)
        if isempty(words) || startswith(line, '#')
            continue
        elseif !startswith(line, ' ')
            push!(areas, Area(length(areas) + 1, words[1], words[2], words[3], "person" in words[4:end], [], [], [], []))
        elseif words[1] == "#"
            push!(areas[end].comments, strip(line))
        elseif words[1] == "states"
            append!(areas[end].states, words[2:end])
        elseif words[1] == "move"
            push!(areas[end].moves, (words[2], words[3], words[4]))
        else
            push!(areas[end].fields, read_area_field(words))
        end
    end
    return areas
end

function read_area_field(words)
    has_share, kind = last(words) == "part", length(words) == 1 ? :customer : Symbol(words[2])
    kind == :number && return AreaField(words[1], kind, words[3], parse(Int, words[4]), has_share)
    kind == :amount && return AreaField(words[1], kind, "cents", parse(Int, words[3]), has_share)
    return AreaField(words[1], kind, "", 0, false)
end

"The text of each part: a group, a subject, and the forms. A form is the text of a definition and a call that fails."
function read_area_parts(path = joinpath(@__DIR__, "agent-tasks", "area-parts.txt"))
    parts = @NamedTuple{group::Symbol, subject::Symbol, forms::Vector{String}, failing_call::String}[]
    for section in split(read(path, String), r"^=== "m)[2:end]
        head, body = split(section, '\n'; limit = 2)
        group, subject = Symbol.(split(head))
        for part in split(body, "\n\n"; keepempty = false)
            text, call = occursin("--- fails ", part) ? split(part, "\n--- fails ") : (part, "")
            push!(parts, (; group, subject, forms = [strip(form, '\n') for form in split(text, "\n--- or\n")], failing_call = strip(call)))
        end
    end
    return parts
end

# The sample values.

const SAMPLE_COUNT = 5
const SAMPLE_TEXTS = ["Linden", "North", "Seven", "Copper", "Meadow", "Garnet", "Willow"]
const SAMPLE_WORDS = ["Old", "Small", "Blue", "Second", "Long", "Quiet", "Green", "Round"]
const SAMPLE_PEOPLE = ["Ada Lind", "Boris Stern", "Carla Wolf", "Dario Rossi", "Eva Blum", "Finn Bauer", "Greta Moser"]
# The customers of `make_sample_customers`: their codes, names and countries.
const SAMPLE_CUSTOMERS = ["K1" => ("Anna Berg", :AT), "K2" => ("Bruno Klein", :DE), "K3" => ("Clara Holz", :AT), "K4" => ("David Roth", :IT)]

"A thing of `make_sample_...`. A day is a `Dates.Date`, and an amount is a number of cents."
struct SampleThing
    code::String
    name::String
    values::Vector{Any}
    state::String
end

function make_sample_thing(area, index, areas)
    name = area.is_person ? SAMPLE_PEOPLE[mod1(index + area.number, length(SAMPLE_PEOPLE))] :
           "$(SAMPLE_WORDS[mod1(3 * index + area.number, length(SAMPLE_WORDS))]) $(replace(area.thing, '_' => ' '))"
    values = Any[make_sample_value(field, index, area.number + place, areas) for (place, field) in enumerate(area.fields)]
    # The first three things have the three states, so each move has a thing that can do it and one that can not.
    return SampleThing("$(area.letters)$index", name, values, area.states[mod1(index + area.number, 3)])
end

function make_sample_value(field, index, shift, areas)
    field.kind == :text && return SAMPLE_TEXTS[mod1(div(index, 2) * 3 + shift, length(SAMPLE_TEXTS))]
    field.kind == :day && return Dates.Date(2026, 1, 12) + Dates.Day(37 * mod(3 * index + shift, 7) + index)
    field.kind == :customer && return first(SAMPLE_CUSTOMERS[mod1(index * index + shift, 4)])
    field.kind == :link && return "$(get_area(areas, field.name).letters)$(mod1(2 * index + shift, 3))"
    number = max(1, div(field.limit * (5, 10, 16, 8, 12)[mod1(index + shift, 5)], 10))
    return field.kind == :amount ? number + 37 * index : number
end

get_area(areas, thing) = areas[findfirst(area -> area.thing == thing, areas)]

make_sample_things(area, areas) = [make_sample_thing(area, index, areas) for index in 1:SAMPLE_COUNT]

"The line from which the program reads a thing."
write_sample_line(thing, area) = join([thing.code; thing.name; [write_sample_value(value, field) for (value, field) in zip(thing.values, area.fields)]; thing.state], ';')

write_sample_value(value, field) = field.kind == :amount ? write_cents(value) : string(value)
write_cents(amount) = "$(div(amount, 100)).$(lpad(rem(amount, 100), 2, '0'))"

"A value as a function `show_...` of the program shows it."
show_sample_value(value, field) = field.kind == :amount ? "$(write_cents(value)) EUR" : "$value $(field.unit)"

compute_sample_share(value, field) = div(value * (value >= field.limit ? LARGE_PERCENT : SMALL_PERCENT) + 50, 100)
const LARGE_PERCENT, SMALL_PERCENT = 12, 7

# The names and values that stand for the words in braces in a part.

to_words(name) = replace(name, '_' => ' ')
to_type(name) = join(uppercasefirst(word) for word in split(name, '_'))
add_article(word) = "$(first(word) in "aeio" ? "an" : "a") $word"
write_code_day(day) = "Date($(Dates.year(day)), $(Dates.month(day)), $(Dates.day(day)))"
write_shown_name(thing) = "$(thing.name) ($(thing.code))"

"The words of an area, which each of its parts can use."
function make_area_words(area, areas)
    things = make_sample_things(area, areas)
    measure_place = findfirst(field -> field.kind in (:number, :amount), area.fields)
    measure = area.fields[measure_place]
    make_row(thing) = "$(rpad(write_shown_name(thing), 34))$(lpad(show_sample_value(thing.values[measure_place], measure), 16))  $(thing.state)"
    count_state(state) = count(thing -> thing.state == state, things)
    new_thing = make_sample_thing(area, SAMPLE_COUNT + 1, areas)
    words = Dict{String,Any}(
        "thing" => area.thing, "things" => area.things, "Type" => to_type(area.thing), "THING" => uppercase(area.thing),
        "word" => to_words(area.thing), "Word" => uppercasefirst(to_words(area.thing)), "a_word" => add_article(to_words(area.thing)),
        "words" => to_words(area.things), "Words" => uppercasefirst(to_words(area.things)),
        "struct_fields" => join((write_struct_field(field, area) for field in area.fields), '\n'),
        "state_list" => "`:$(area.states[1])`, `:$(area.states[2])` or `:$(area.states[3])`",
        "part_count" => length(area.fields) + 3, "read_values" => write_read_values(area), "write_values" => write_write_values(area),
        "sample_lines" => join(("\"$(write_sample_line(thing, area))\"" for thing in things), ",\n$(' '^(29 + length(area.thing)))"),
        "new_line" => write_sample_line(new_thing, area), "new_code" => new_thing.code, "count" => SAMPLE_COUNT, "next_count" => SAMPLE_COUNT + 1,
        "last_count" => SAMPLE_COUNT - 1, "measure" => measure.name, "Measure_word" => uppercasefirst(to_words(measure.name)))
    for (index, thing) in enumerate(things)
        merge!(words, Dict("code_$index" => thing.code, "name_$index" => thing.name, "line_$index" => write_sample_line(thing, area), "row_$index" => make_row(thing)))
    end
    for (index, state) in enumerate(area.states)
        merge!(words, Dict("state_$index" => state, "count_$index" => count_state(state), "state_row_$index" => "$(rpad(state, 12))$(lpad(count_state(state), 6))"))
    end
    return words, things, make_row
end

function write_struct_field(field, area)
    type = field.kind in (:number, :amount) ? "Int" : field.kind == :day ? "Date" : "String"
    comment = field.kind in (:number, :amount) ? field.unit : field.kind in (:link, :customer) ? "the code of the $(to_words(field.name))" : ""
    return rstrip(rpad("    $(field.name)::$type", 45) * (isempty(comment) ? "" : "# $comment"))
end

function write_read_values(area)
    readers = Dict(:number => "parse_number", :amount => "parse_money", :day => "parse_date")
    fields = [haskey(readers, field.kind) ? "$(readers[field.kind])(parts[$(place + 2)])" : "parts[$(place + 2)]" for (place, field) in enumerate(area.fields)]
    return wrap_values(["parts[1]"; "parts[2]"; fields; "read_$(area.thing)_state(parts[$(length(area.fields) + 3)])"], length("    return $(to_type(area.thing))("))
end

function write_write_values(area)
    function write_field(field)
        value = "$(area.thing).$(field.name)"
        field.kind == :number && return "make_number_text($value)"
        field.kind == :day && return "show_date($value)"
        field.kind == :amount && return "join_texts([make_number_text(div($value, 100)), \".\", make_two_digits(rem($value, 100))], \"\")"
        return value
    end
    return wrap_values(["$(area.thing).code"; "$(area.thing).name"; write_field.(area.fields); "show_$(area.thing)_state($(area.thing).state)"], length("    return join_texts(["))
end

"Values with commas between them. A new line starts below the first value, `indent` characters from the left."
function wrap_values(values, indent)
    lines = [""]
    for value in values
        isempty(lines[end]) || indent + length(lines[end]) + length(value) < 120 || push!(lines, "")
        lines[end] *= isempty(lines[end]) ? value : " $value"
        value === values[end] || (lines[end] *= ",")
    end
    return join(lines, "\n$(' '^indent)")
end

"The words of a field."
function make_field_words(area, place, things, make_row)
    field, values = area.fields[place], [thing.values[place] for thing in things]
    words = Dict{String,Any}("field" => field.name, "FIELD" => uppercase(field.name), "field_word" => to_words(field.name),
                             "Field_word" => uppercasefirst(to_words(field.name)), "a_field_word" => add_article(to_words(field.name)))
    if field.kind == :text
        merge!(words, Dict("text_2" => values[2], "same_codes" => join((thing.code for (thing, value) in zip(things, values) if value == values[2]), ' ')))
    elseif field.kind in (:number, :amount)
        largest, shares = argmax(values), [compute_sample_share(value, field) for value in values]
        merge!(words, Dict("limit" => field.limit, "limit_comment" => "", "unit" => field.unit, "total" => sum(values), "mean" => div(sum(values), length(values)),
                           "large_count" => count(>=(field.limit), values), "small_count" => count(<=(field.limit), values),
                           "largest_code" => things[largest].code, "largest_name" => things[largest].name, "largest_shown" => show_sample_value(values[largest], field),
                           "shown_1" => show_sample_value(values[1], field), "share_1" => shares[1], "share_total" => sum(shares),
                           "mean_share" => div(sum(shares), length(shares)),
                           "large_share_codes" => join((thing.code for (thing, share) in zip(things, shares) if share >= div(sum(shares), length(shares))), ' '),
                           "largest_share_code" => things[argmax(shares)].code, "large_percent" => LARGE_PERCENT, "small_percent" => SMALL_PERCENT))
    elseif field.kind == :day
        # The third day is before the middle, so a report has a line.
        middle = sort(values)[3]
        early = findall(<(middle), values)
        merge!(words, Dict("middle_day" => write_code_day(middle), "early_count" => length(early), "early_line_count" => length(early) + 1,
                           "early_row" => "$(values[first(early)]) $(write_shown_name(things[first(early)]))", "first_code" => things[argmin(values)].code,
                           "before_day_1" => write_code_day(values[1] - Dates.Day(9))))
    elseif field.kind == :customer
        customer, (name, _) = SAMPLE_CUSTOMERS[findfirst(customer -> first(customer) == values[1], SAMPLE_CUSTOMERS)]
        customer_count = count(==(customer), values)
        merge!(words, Dict("customer_1" => customer, "customer_name_1" => name, "customer_count" => customer_count, "customer_line_count" => customer_count + 1,
                           "country_count" => count(value -> last(Dict(SAMPLE_CUSTOMERS)[value]) == :AT, values),
                           "free_customer_count" => length(SAMPLE_CUSTOMERS) - length(unique(values))))
    end
    return words
end

"The words of a field with a thing of another area."
function make_link_words(area, place, things, make_row, areas)
    field = area.fields[place]
    link, values = get_area(areas, field.name), [thing.values[place] for thing in things]
    linked_things = make_sample_things(link, areas)
    same = findall(==(values[1]), values)
    measure = findfirst(field -> field.kind in (:number, :amount), area.fields)
    return merge!(make_field_words(area, place, things, make_row),
                  Dict("link" => link.thing, "links" => link.things, "Link" => to_type(link.thing), "link_word" => to_words(link.thing),
                       "a_link_word" => add_article(to_words(link.thing)), "link_words" => to_words(link.things), "link_code_1" => values[1],
                       "link_code_4" => linked_things[4].code, "link_count" => length(same), "link_line_count" => length(same) + 1,
                       "link_total" => sum(things[index].values[measure] for index in same), "free_link_count" => SAMPLE_COUNT - length(unique(values)),
                       "link_name_1" => linked_things[findfirst(thing -> thing.code == values[1], linked_things)].name, "link_row" => make_row(things[1])))
end

find_link_place(area) = findfirst(field -> field.kind == :link, area.fields)

"The words for each area that a thing reaches over its link, up to four areas together."
function make_chain_words(area, place, things, make_row, areas)
    chain, words = [get_area(areas, area.fields[place].name)], Dict{String,Any}[]
    codes = [thing.values[place] for thing in things]
    while length(chain) < 3 && find_link_place(chain[end]) !== nothing
        next_place, linked_things = find_link_place(chain[end]), make_sample_things(chain[end], areas)
        codes = [linked_things[findfirst(thing -> thing.code == code, linked_things)].values[next_place] for code in codes]
        push!(chain, get_area(areas, chain[end].fields[next_place].name))
        others = chain[2:end]
        push!(words, merge!(make_link_words(area, place, things, make_row, areas),
                            Dict("far" => chain[end].thing, "far_code" => codes[1], "far_count" => count(==(codes[1]), codes),
                                 "far_parameters" => join(("$(other.things)::$(to_type(other.thing))List" for other in others), ", "),
                                 "far_arguments" => join((other.things for other in others), ", "),
                                 "far_samples" => join(("make_sample_$(other.things)()" for other in others), ", "))))
    end
    return words
end

"The words of a move. `from_code` can do it, and `other_code` can not."
function make_move_words((verb, from, to), things)
    return Dict{String,Any}("verb" => verb, "from" => from, "to" => to, "from_count" => count(thing -> thing.state == from, things),
                            "from_code" => things[findfirst(thing -> thing.state == from, things)].code,
                            "other_code" => things[findfirst(thing -> thing.state != from, things)].code)
end

"The subjects of an area, each one with its words."
function list_area_subjects(area, areas)
    area_words, things, make_row = make_area_words(area, areas)
    subjects = Tuple{Symbol,Dict{String,Any}}[(:area, area_words)]
    for (place, field) in enumerate(area.fields)
        if field.kind == :link
            push!(subjects, (:link, make_link_words(area, place, things, make_row, areas)))
            append!(subjects, ((:chain, words) for words in make_chain_words(area, place, things, make_row, areas)))
            continue
        end
        words = make_field_words(area, place, things, make_row)
        field.kind in (:number, :amount) || (push!(subjects, (field.kind, words)); continue)
        append!(subjects, [(:number, words), (field.kind == :amount ? :amount : :count, words)])
        field.has_share && push!(subjects, (:part, words))
    end
    append!(subjects, ((:state, Dict{String,Any}("state" => state)) for state in area.states))
    append!(subjects, ((:move, make_move_words(move, things)) for move in area.moves))
    return [(subject, merge(area_words, words)) for (subject, words) in subjects]
end

# The program.

fill_words(text, words) = replace(text, r"\{(\w+)\}" => found -> string(words[found[2:(end-1)]]))

const DEFINED_NAME = r"^(?:function|const|mutable struct) ([\w{}]+!?)"m

"The definitions of all areas in a form."
function make_area_definitions(settings = AreaSettings())
    areas, parts = read_areas(), read_area_parts()
    changed = choose_changed_names(areas, parts, settings.changes)
    definitions = write_area_definitions(areas, parts, changed)
    isempty(settings.currency) || (definitions = add_currency(definitions, settings.currency))
    settings.has_number && (definitions = map(definition -> change_text(definition, rename_customer), definitions))
    settings.has_error_names && (definitions = map(definition -> change_text(definition, text -> name_error(text, definition.name)), definitions))
    return definitions
end

change_text(definition, change) = AreaDefinition(definition.group, definition.name, change(definition.text), definition.form_count, change(definition.failing_call))

function write_area_definitions(areas, parts, changed)
    definitions = AreaDefinition[]
    for area in areas
        subjects = list_area_subjects(area, areas)
        for (group, ending) in (:data => "", :rules => "_rules", :reports => "_reports"), (subject, words) in subjects
            for (place, part) in enumerate(parts)
                part.group == group && part.subject == subject || continue
                name = fill_words(match(DEFINED_NAME, part.forms[1])[1], words)
                # Two areas, and two fields of an area, have different forms of a function.
                form = 7 * area.number + place + length(definitions) + (name in changed)
                push!(definitions, AreaDefinition("$(area.thing)$ending.gl", name, fill_words(part.forms[mod1(form, length(part.forms))], words),
                                                  length(part.forms), fill_words(part.failing_call, words)))
            end
        end
    end
    return definitions
end

"The names of the changed functions. They are spread over all areas."
function choose_changed_names(areas, parts, changes)
    isempty(changes) && return Set{String}()
    names = [definition.name for definition in write_area_definitions(areas, parts, Set{String}()) if definition.form_count > 1]
    return Set(names[div(number * length(names), AREA_CHANGE_COUNT)] for number in changes)
end

rename_customer(text) = replace(text, r"\bget_customer\(((?:[^()]|\(\))*)\)\.code" => s"find_customer(\1).number", r"\bget_customer\(" => "find_customer(",
                                r"\bcustomer\.code\b" => "customer.number")

name_error(text, name) = replace(text, "error(join_texts([\"" => "error(join_texts([\"$name: ")

"Give `format_money`, and each function that reaches it, the currency as the last argument. The tests give this currency and expect it."
function add_currency(definitions, currency)
    called = [Set(String(found[1]) for found in eachmatch(r"(\w+!?)\(", definition.text)) for definition in definitions]
    reached = Set(["format_money"])
    while true
        callers = [definition.name for (definition, names) in zip(definitions, called) if !is_area_test(definition) && !isdisjoint(names, reached)]
        issubset(callers, reached) && break
        union!(reached, callers)
    end
    return map(definitions, called) do definition, names
        isdisjoint(names, reached) && return definition
        is_area_test(definition) || return change_text(definition, text -> add_last_arguments(text, reached, "currency"))
        return change_text(definition, text -> replace(add_last_arguments(text, reached, "\"$currency\""), " EUR" => " $currency"))
    end
end

"Add an argument at the end of each call of the functions with these names, and a parameter in their own definitions."
function add_last_arguments(text, names, argument)
    for found in reverse(collect(eachmatch(r"(function )?\b(\w+!?)\(", text)))
        found[2] in names || continue
        place = find_closing_place(text, found.offset + ncodeunits(found.match) - 1)
        text = string(text[1:prevind(text, place)], ", ", found[1] === nothing ? argument : "currency::String", text[place:end])
    end
    return text
end

"The place of the parenthesis that closes the one at `start`. A text between quotes does not count."
function find_closing_place(text, start)
    depth, in_quotes = 0, false
    for place in start:ncodeunits(text)
        character = Char(codeunit(text, place))
        character == '"' && (in_quotes = !in_quotes)
        in_quotes || (depth += (character == '(') - (character == ')'))
        depth == 0 && !in_quotes && return place
    end
    error("a parenthesis is open at the end")
end

"The files of the areas, three for each one."
function make_area_files(settings = AreaSettings())
    comments = Dict(area.thing => join(area.comments, '\n') for area in read_areas())
    files = Pair{String,String}[]
    for definition in make_area_definitions(settings)
        if isempty(files) || first(files[end]) != definition.group
            thing = replace(definition.group, r"(_rules|_reports)?\.gl$" => "")
            comment = endswith(definition.group, "_rules.gl") ? "# The rules for the $(to_words(find_things_name(thing)))." :
                      endswith(definition.group, "_reports.gl") ? "# The reports about the $(to_words(find_things_name(thing)))." : comments[thing]
            push!(files, definition.group => comment * "\n")
        end
        files[end] = definition.group => "$(last(files[end]))\n$(definition.text)\n"
    end
    return files
end

find_things_name(thing) = get_area(read_areas(), thing).things
