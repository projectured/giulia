# The answer of a small merge as a test expects it.

"""
The fields of the answer that say what a small merge did. `only` has the result of each named definition, or `nothing` with `--known`, and `missing_things` and
`differ` have the users of each thing.
"""
function make_report(; only = nothing, missing_things = [], with_used = length(missing_things), differ = [], source_tests = [], new_methods = [], deleted = [],
                     still_open = 0)
    make_list(texts) = "[$(join(texts, ", "))]"
    make_names(names) = make_list(repr.(names))
    make_uses(things) = make_list("{\"definition\": \"$name\", \"used_by\": $(make_names(users))}" for (name, users) in things)
    results = only === nothing ? "" : "\"only\": $(make_list("{\"definition\": \"$name\", \"result\": \"$result\"}" for (name, result) in only)), "
    known = only === nothing ? "\"new_methods\": $(make_names(new_methods)), \"deleted\": $(make_names(deleted)), " : ""
    return "$results\"missing\": $(make_uses(missing_things)), \"with_used\": $with_used, \"differ\": $(make_uses(differ)), " *
           "\"source_tests\": $(make_names(source_tests)), $(known)\"still_open\": $still_open"
end

"The part of an answer that `make_report` makes, or the whole answer when it has no such part."
read_report(answer) = (found = match(r"^\{\"program\": \d+, (.*?), \"changes\": ", answer); found === nothing ? answer : found[1])
