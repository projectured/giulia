# The table of the measures in `measure/record.tsv`, the history of their results, and the rules that compare a result with its row. The plan is
# `plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md`, sections 4, 7 and 8.

using Dates: Dates, DateTime, now

"How far a new value can be from the record without a word: a share of the record in %, and at least a number of units."
struct MeasureStep
    share::Float64
    least::Float64
end

"One row of the table: one number about one piece of work, with its target."
struct MeasureRow
    name::String
    unit::String
    kind::Symbol
    limit::Union{Nothing,Float64}
    step::MeasureStep
    record::Union{Nothing,Float64}
    reason::String
end

"The table: the configuration of its records, its rows in their order, and the comment lines of its head."
mutable struct MeasureTable
    configuration::String
    rows::Vector{MeasureRow}
    comments::Vector{String}
end

"One result of a run: the value of one measure, the count of the runs, and the least and the largest of them."
struct MeasureResult
    name::String
    value::Float64
    run_count::Int
    least::Float64
    largest::Float64
end

MeasureResult(name, value) = MeasureResult(name, value, 1, value, value)

"A result of many runs: their median, with their count, the least and the largest."
function make_median_result(name, values)
    sorted = sort(collect(Float64, values))
    return MeasureResult(name, sorted[cld(length(sorted), 2)], length(sorted), first(sorted), last(sorted))
end

"A result of many runs whose value is the least of them, with their count and the largest."
make_least_result(name, values) = MeasureResult(name, minimum(values), length(values), minimum(values), maximum(values))

const TABLE_COLUMNS = ["measure", "unit", "kind", "limit", "step", "record", "reason"]
const CONFIGURATION_MARK = "# configuration\t"

"A number of the table, with `_` or `,` between the groups of digits, or an empty field."
read_table_number(text) = isempty(text) ? nothing : parse(Float64, replace(text, '_' => "", ',' => ""))

"A step of the table, such as `0.5 %`, `2 % 512` (2 %, and at least 512 units) or `0`."
function read_step(text)
    found = match(r"^\s*([0-9.]+)\s*%?\s*(?:([0-9_,.]+))?\s*$", text)
    found === nothing && error("the step `$text` has not the form `<share> %` or `<share> % <least>`")
    share = parse(Float64, found[1])
    least = found[2] === nothing ? 0.0 : something(read_table_number(found[2]))
    return MeasureStep(share, least)
end

function write_step(step::MeasureStep)
    share = step.share == round(step.share) ? string(round(Int, step.share)) : string(step.share)
    return step.least == 0 ? "$share %" : "$share % $(format_table_number(step.least))"
end

format_table_number(::Nothing) = ""
format_table_number(number::Real) = number == round(number) ? replace(string(round(Int, number)), r"(?<=\d)(?=(\d{3})+$)" => "_") : string(number)

"Read a table from a file, or from a stream that has its text."
function read_measure_table(path)
    configuration, rows, comments, has_head = "", MeasureRow[], String[], false
    for line in eachline(path)
        if startswith(line, CONFIGURATION_MARK)
            configuration = chopprefix(line, CONFIGURATION_MARK)
        elseif startswith(line, "#") || isempty(strip(line))
            push!(comments, line)
        elseif !has_head
            split(line, '\t') == TABLE_COLUMNS || error("the head of $path is not `$(join(TABLE_COLUMNS, ' '))`")
            has_head = true
        else
            fields = split(line, '\t')
            length(fields) == length(TABLE_COLUMNS) || error("the row `$line` of $path has not $(length(TABLE_COLUMNS)) fields")
            name, unit, kind, limit, step, record, reason = fields
            kind in ("exact", "time") || error("the kind of `$name` is `$kind`, and not `exact` or `time`")
            any(row -> row.name == name, rows) && error("the table has two rows `$name`")
            push!(rows, MeasureRow(name, unit, Symbol(kind), read_table_number(limit), read_step(step), read_table_number(record), reason))
        end
    end
    has_head || error("$path has no head")
    return MeasureTable(configuration, rows, comments)
end

function write_measure_table(path, table::MeasureTable)
    open(path, "w") do file
        foreach(line -> println(file, line), table.comments)
        println(file, CONFIGURATION_MARK, table.configuration)
        println(file, join(TABLE_COLUMNS, '\t'))
        for row in table.rows
            println(file, join([row.name, row.unit, string(row.kind), format_table_number(row.limit), write_step(row.step),
                                format_table_number(row.record), row.reason], '\t'))
        end
    end
end

find_row(table::MeasureTable, name) = findfirst(row -> row.name == name, table.rows)

"Whether a value is within the step of a reference."
function is_within_step(step::MeasureStep, reference, value)
    return abs(value - reference) <= max(abs(reference) * step.share / 100, step.least)
end

"How much worse than its record on `main` one land can make a row without the word of the owner, in %. Only the owner changes it."
const LAND_SHARE = 2.0

"How much worse a value is than a reference, in %."
compute_loss(reference, value) = value <= reference ? 0.0 : reference == 0 ? Inf : 100 * (value - reference) / reference

"""
Whether a value needs the word of the owner to become the record of a row: it is worse than the record on `main` by more than the step and by more than
`LAND_SHARE`, or by more than the step and over a limit that holds on `main`. The record on `main` counts, so the losses of one branch add up.
"""
function needs_owner_word(row::MeasureRow, main_record, value)
    (value <= main_record || is_within_step(row.step, main_record, value)) && return false
    return compute_loss(main_record, value) > LAND_SHARE || row.limit !== nothing && main_record <= row.limit < value
end

"""
The problems of a new value of a row in a run of a mode, `exact` or `times`, by the rules of section 7 of the plan. A smaller value is better. Each
problem of an exact run stops a land: an exact row without a record, an exact value that is better or worse than its record by more than its step,
and an exact value over the limit of a row that has no reason. An exact run judges no time, because its few runs under load do not give one, and it
compares no record of another configuration. A run of the times judges each value by its limit. `main_record` is the record of the row on `main`.
"""
function find_problems(row::MeasureRow, value; mode::String, is_same_configuration::Bool = true, main_record = row.record)
    mode in ("exact", "times") || error("the mode `$mode` is not `exact` or `times`")
    problems = String[]
    is_judged = mode == "times" || row.kind == :exact
    if is_judged && row.limit !== nothing && value > row.limit && isempty(row.reason)
        push!(problems, "over its limit $(format_table_number(row.limit)) $(row.unit), and the row has no reason")
    end
    if mode == "exact" && is_same_configuration && row.kind == :exact
        if row.record === nothing
            push!(problems, "no record yet: write it with `record`")
        elseif !is_within_step(row.step, row.record, value)
            if value < row.record
                push!(problems, "better than its record $(format_table_number(row.record)) by more than its step: write the new record with `record`")
            else
                push!(problems, "worse than its record $(format_table_number(row.record)) by more than its step: correct the change, or write the record with " *
                                (needs_owner_word(row, main_record, value) ? "the word of the owner and `record --reason --owner`" : "`record --reason`"))
            end
        end
    end
    return problems
end

"""
The row with the value of a result as its record. A worse value than the record by more than the step needs a reason, and also the word of the owner when
`needs_owner_word` says so. A time row keeps no record, so for it only a reason changes.
"""
function make_recorded_row(row::MeasureRow, value, reason; main_record = row.record, has_owner_word = false)
    if row.kind == :time
        reason === nothing && error("`$(row.name)` is a time, so it has no record; give a reason with `--reason`")
        return MeasureRow(row.name, row.unit, row.kind, row.limit, row.step, nothing, reason)
    end
    is_worse = row.record !== nothing && value > row.record && !is_within_step(row.step, row.record, value)
    is_worse && reason === nothing && error("`$(row.name)` is worse than its record by more than its step; a new record needs `--reason`")
    is_worse && !has_owner_word && needs_owner_word(row, main_record, value) &&
        error("`$(row.name)` gets worse than on `main` by $(format_loss(compute_loss(main_record, value))). A loss of more than $(format_loss(LAND_SHARE)), or one " *
              "over a limit that holds on `main`, needs the word of the owner, and then `--owner`")
    return MeasureRow(row.name, row.unit, row.kind, row.limit, row.step, value, something(reason, row.reason))
end

format_loss(share) = "$(round(share; digits = 2)) %"

"The record on `main` of a row, or its own record when `main` has no record of it."
function find_main_record(main_table::MeasureTable, row::MeasureRow)
    index = find_row(main_table, row.name)
    return index === nothing || main_table.rows[index].record === nothing ? row.record : main_table.rows[index].record
end

"One line for each record that is worse than the one on `main`, for the report of the land."
function describe_worse_records(table::MeasureTable, main_table::MeasureTable)
    lines = String[]
    for row in table.rows
        row.record === nothing && continue
        main_record = find_main_record(main_table, row)
        row.record > main_record || continue
        push!(lines, "$(row.name): $(format_table_number(main_record)) -> $(format_table_number(row.record)) $(row.unit), " *
                     "$(format_loss(compute_loss(main_record, row.record))) worse$(needs_owner_word(row, main_record, row.record) ? ", with the word of the owner" : "")")
    end
    return lines
end

# The history: one line for each result of each run, outside of git.

const HISTORY_COLUMNS = ["time", "commit", "branch", "mode", "measure", "value", "runs", "least", "largest", "load", "configuration"]

get_history_folder() = get(ENV, "GIULIA_MEASURES_HOME", joinpath(homedir(), ".local", "state", "giulia-measures"))
get_history_path() = joinpath(get_history_folder(), "history.tsv")

"One line of the history: what a run of a commit gave for one measure."
struct HistoryLine
    time::DateTime
    commit::String
    branch::String
    mode::String
    measure::String
    value::Float64
    run_count::Int
    least::Float64
    largest::Float64
    load::Float64
    configuration::String
end

function add_history_lines!(path, lines)
    mkpath(dirname(path))
    is_new = !isfile(path)
    open(path, "a") do file
        is_new && println(file, join(HISTORY_COLUMNS, '\t'))
        for line in lines
            println(file, join([Dates.format(line.time, "yyyy-mm-ddTHH:MM:SS"), line.commit, line.branch, line.mode, line.measure, line.value, line.run_count,
                                line.least, line.largest, round(line.load; digits = 2), line.configuration], '\t'))
        end
    end
end

function read_history(path)
    isfile(path) || return HistoryLine[]
    lines = HistoryLine[]
    for (index, text) in enumerate(eachline(path))
        index == 1 && continue
        fields = split(text, '\t')
        length(fields) == length(HISTORY_COLUMNS) || continue
        time, commit, branch, mode, measure, value, run_count, least, largest, load, configuration = fields
        push!(lines, HistoryLine(DateTime(time), commit, branch, mode, measure, parse(Float64, value), parse(Int, run_count), parse(Float64, least),
                                 parse(Float64, largest), parse(Float64, load), configuration))
    end
    return lines
end

"The newest line of the history of a measure for a commit in a mode, or `nothing`."
function find_newest_line(history, measure, commit, mode)
    found = filter(line -> line.measure == measure && line.commit == commit && line.mode == mode, history)
    return isempty(found) ? nothing : found[argmax([line.time for line in found])]
end
