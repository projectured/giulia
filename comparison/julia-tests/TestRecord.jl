# The record of a night, and what changed since the night before. A night keeps two files beside its report: `record.tsv` with a row for each check, and `night.tsv` with the version of Julia, the date,
# and the first night of each lost check, which is a check that passed in an earlier night and does not pass now.

"""
- `julia`, `date`: the version of Julia and the day of the night.
- `rows`: the row of each key.
- `lost`: the keys of the lost checks, each one with the first night in which it did not pass.
"""
struct NightRecord
    julia::String
    date::String
    rows::Dict{String,TestRow}
    lost::Dict{String,String}
end

"""
- `before`: the record of the night before.
- `stopped`, `missing_rows`: the checks that passed there and do not pass now, and those that have no row now.
- `older`: each other lost check, with the first night in which it did not pass.
- `lost`: the keys of the lost checks of this night, as in its record.
"""
struct NightChange
    before::NightRecord
    stopped::Vector{TestRow}
    missing_rows::Vector{TestRow}
    older::Vector{Pair{TestRow,String}}
    lost::Dict{String,String}
end

"The keys of the rows: the file, and the hash of the program or of the check. So a check that moves in its file keeps its key."
function make_keys(rows)
    counts = Dict{String,Int}()
    return map(rows) do row
        key = string(row.file, "-", first(bytes2hex(sha1(isempty(row.program) ? row.check : row.program)), 12))
        counts[key] = get(counts, key, 0) + 1
        counts[key] == 1 ? key : string(key, "-", counts[key])
    end
end

function write_night(folder, rows, julia, date, lost)
    keys = make_keys(rows)
    write_rows(joinpath(folder, "record.tsv"), rows, keys)
    open(joinpath(folder, "night.tsv"), "w") do output
        println(output, "julia\t", julia, "\ndate\t", date)
        foreach(key -> haskey(lost, key) && println(output, key, '\t', lost[key]), keys)
    end
end

"The record in a folder, or `nothing` when the folder has none."
function read_night(folder)
    path = joinpath(folder, "night.tsv")
    isfile(path) || return nothing
    (_, julia), (_, date), lost... = split.(readlines(path), '\t')
    rows = read_rows(joinpath(folder, "record.tsv"))
    return NightRecord(julia, date, Dict(zip(make_keys(rows), rows)), Dict(String(key) => String(night) for (key, night) in lost))
end

"""
Find for each key of the night before the key of the same check today. The program of a check changes when the tool cuts it in another way, and then the check has another key. So a check without its key
is the first one with the same text in the same file that no other key has.
"""
function match_keys(before, rows, keys)
    places = Dict{Tuple{String,String},Vector{String}}()
    today = Set(keys)
    foreach(((key, row),) -> haskey(before.rows, key) || push!(get!(places, (row.file, row.check), String[]), key), zip(keys, rows))
    old_keys = sort!(collect(Base.keys(before.rows)); by = key -> (before.rows[key].file, before.rows[key].line, key))
    return Dict(map(old_keys) do key
        found = key in today ? [key] : get(places, (before.rows[key].file, before.rows[key].check), String[])
        key => isempty(found) ? nothing : popfirst!(found)
    end)
end

has_passed(row) = row.class == "counts" && row.result == "passes"

"Compare the rows of today with the night before. A check that a person called one about the implementation is not lost."
function compare_with_night(before, rows, date)
    keys = make_keys(rows)
    by_key, matches = Dict(zip(keys, rows)), match_keys(before, rows, keys)
    stopped, missing_rows, older, lost = TestRow[], TestRow[], Pair{TestRow,String}[], Dict{String,String}()
    for (old_key, key) in sort!(collect(matches); by = first)
        old = before.rows[old_key]
        if key === nothing || !(by_key[key].class in ("counts", "implementation"))
            has_passed(old) && push!(missing_rows, old)
        elseif by_key[key].class == "counts" && !has_passed(by_key[key])
            if has_passed(old)
                push!(stopped, by_key[key])
                lost[key] = date
            elseif haskey(before.lost, old_key)
                lost[key] = before.lost[old_key]
                push!(older, by_key[key] => lost[key])
            end
        end
    end
    get_place(row) = (row.file, row.line)
    return NightChange(before, sort!(stopped; by = get_place), sort!(missing_rows; by = get_place), sort!(older; by = pair -> get_place(first(pair))), lost)
end

"The checks that passed in the night before, and that Giulia refuses now. One that gives another result than in Julia is red without the night before."
list_refused_rows(change) = filter(row -> row.result == "refused", change.stopped)

"The checks without a row now, for a version of Julia. Another version has other test files, so there a check can go away."
list_missing_rows(change, julia) = change.before.julia == julia ? change.missing_rows : TestRow[]
