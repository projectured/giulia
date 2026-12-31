# The report of the tests of Julia. It has no time and no order of the run, so two runs of one commit write the same text.

"The different values with their counts, the largest count first."
function count_values(values)
    counts = Dict{Any,Int}()
    foreach(value -> counts[value] = get(counts, value, 0) + 1, values)
    return sort!(collect(counts); by = pair -> (-pair[2], string(pair[1])))
end

write_number(number) = replace(string(number), r"(?<=\d)(?=(\d{3})+$)" => ",")
write_share(part, all) = all == 0 ? "" : string(round(100 * part / all; digits = 1), " %")
"A code in a row of a table."
write_code(text) = string("`` ", first(replace(text, "|" => "\\|"), 140), " ``")
write_place(row) = string(row.file, ".jl:", row.line)
count_result(rows, result) = count(row -> row.result == result, rows)

find_known_difference(row) = findfirst(entry -> entry.file == row.file && entry.check == row.check, KNOWN_DIFFERENCES)

"Write a table with its head and its rows, or nothing without a row. A column with a number stands right."
function print_table(output, head, rows)
    isempty(rows) && return
    println(output, "| ", join(head, " | "), " |")
    println(output, "|", join((first(rows)[index] isa Int ? "---:" : "---" for index in eachindex(head)), "|"), "|")
    foreach(row -> println(output, "| ", join((value isa Int ? write_number(value) : value for value in row), " | "), " |"), rows)
    println(output)
end

const SHOWN_REASONS = 60

function print_report(output, rows, commit, change = nothing)
    counted = filter(row -> row.class == "counts", rows)
    passed = count_result(counted, "passes")
    println(output, "# The tests of Julia in Giulia\n")
    println(output, "**The language: ", write_number(passed), " of ", write_number(length(counted)), " checks pass, ", write_share(passed, length(counted)), ".** Julia ", VERSION, ", Giulia ", commit, ".\n")
    println(output, write_number(count_result(counted, "refused")), " checks are refused, because Giulia does not have a feature, ", write_number(count_result(counted, "differs")),
        " give another result than in Julia, and ", write_number(count_result(counted, "fault")), " stop the server with a fault.\n")
    change === nothing || print_change(output, change, passed)

    faults = filter(row -> row.result == "fault", counted)
    println(output, "## Faults of the server: ", length(faults), "\n")
    print_table(output, ["Check", "Code", "Giulia"], [[write_place(row), write_code(row.check), row.message] for row in faults])
    differing = filter(row -> row.result == "differs", counted)
    unknown, known = filter(row -> find_known_difference(row) === nothing, differing), filter(row -> find_known_difference(row) !== nothing, differing)
    println(output, "## Differences without a known cause: ", length(unknown), "\n")
    print_table(output, ["Check", "Code", "Giulia"], [[write_place(row), write_code(row.check), row.message] for row in unknown])
    println(output, "## Differences with a known cause: ", length(known), "\n")
    print_table(output, ["Check", "Code", "Cause"], [[write_place(row), write_code(row.check), KNOWN_DIFFERENCES[find_known_difference(row)].cause] for row in known])

    println(output, "## The files\n")
    names = unique(row.file for row in rows)
    print_table(output, ["File", "Checks that count", "Pass", "Refused", "Differ", "Fault", "Share", "Not in the number"], map(names) do name
        own = filter(row -> row.file == name, counted)
        ["`$name.jl`", length(own), count_result(own, "passes"), count_result(own, "refused"), count_result(own, "differs"), count_result(own, "fault"), write_share(count_result(own, "passes"), length(own)),
            count(row -> row.file == name, rows) - length(own)]
    end)

    print_reasons(output, filter(row -> row.result == "refused", counted))
    print_refused_texts(output, filter(row -> row.class == "refused by Julia", rows))

    println(output, "## The checks that are not in the number\n")
    outside = filter(row -> row.class != "counts", rows)
    print_table(output, ["Class", "Checks"], [[class, count] for (class, count) in count_values(row.class for row in outside)])
    # the reason of a check that can not be cut is the answer of stock Julia, which only the record has
    print_table(output, ["Class", "Reason", "Checks"],
        [[class, reason, count] for ((class, reason), count) in count_values((row.class, first(split(row.reason, ": "))) for row in outside if row.class != "can not be cut")])
end

"What changed since the night before: the count, the checks that passed there and do not pass now, and each other lost check with its first night."
function print_change(output, change, passed)
    before = change.before
    difference = passed - count(has_passed, values(before.rows))
    count_text = difference == 0 ? "As many checks pass as" : string(write_number(abs(difference)), difference > 0 ? " more" : " fewer", " checks pass than")
    println(output, "## Since the night of ", before.date, "\n")
    println(output, count_text, " in the night of ", before.date, before.julia == string(VERSION) ? ".\n" : ", which had Julia $(before.julia) with other test files.\n")
    describe(row) = [write_place(row), write_code(row.check), first(replace(row.message, "|" => "\\|"), 200)]
    print_table(output, ["Passed in this night, and does not pass now", "Code", "Giulia"], map(describe, change.stopped))
    print_table(output, ["Passed in this night, and has no row now", "Code"], [[write_place(row), write_code(row.check)] for row in change.missing_rows])
    print_table(output, ["Passed in an earlier night, and does not pass now", "Code", "First night without a pass"], [[write_place(row), write_code(row.check), night] for (row, night) in change.older])
end

function print_reasons(output, refused)
    reasons = map(list_reasons, refused)
    alone = Dict(count_values(only(own) for own in reasons if length(own) == 1))
    counts = count_values(Iterators.flatten(reasons))
    println(output, "## The reasons for a refused check: ", length(counts), "\n")
    println(output, "The reader stops before the checker, so a check can have more reasons than this table shows. A count says how many checks wait there now, and not how many pass with the feature.\n")
    kinds = count_values(first(own).kind for own in reasons)
    println(output, "The kind of the first reason: ", join(("$kind $(write_number(count))" for (kind, count) in kinds), ", "), ".\n")
    shown = first(counts, SHOWN_REASONS)
    print_table(output, ["Kind", "Reason", "Plan", "Checks", "With no other reason", "Example"], map(shown) do (reason, count)
        example = refused[findfirst(own -> reason in own, reasons)]
        [reason.kind, replace(reason.name, "|" => "\\|"), find_plan(reason), count, get(alone, reason, 0), write_place(example)]
    end)
    println(output, "The plans: ", join(("$name is `$file.md`" for (name, file) in sort!(collect(PLAN_FILES))), ", "), ".\n")
    length(counts) > SHOWN_REASONS && println(output, length(counts) - SHOWN_REASONS, " more reasons stop at most ", last(counts[SHOWN_REASONS + 1]), " checks each.\n")
end

"The texts that Julia refuses. They are not in the share, because a language that refuses each text gets all of them right."
function print_refused_texts(output, rows)
    isempty(rows) && return
    asked = filter(row -> !isempty(row.program), rows)
    println(output, "## The texts that Julia refuses\n")
    println(output, "Giulia refuses ", count_result(asked, "refused"), " of ", length(asked), " texts too. They are not in the number. ", length(rows) - length(asked), " more texts can not be taken out of the file.\n")
    accepted = filter(row -> row.result != "refused", asked)
    print_table(output, ["Check", "Code"], [[write_place(row), write_code(row.check)] for row in accepted])
end
