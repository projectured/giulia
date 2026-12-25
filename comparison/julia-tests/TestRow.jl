# One check of a test file of Julia as a row of a table. A file has the rows, so that the process that cuts the checks can give them to the comparison,
# and so that a run can compare its rows with those of an earlier run.

"""
- `file`, `line`: the test file without its folder and its `.jl`, and the line of the check.
- `class`, `reason`: `counts`, or why the check is not in the number.
- `level`: how much of the file the program has ([`cut_check`](@ref)), or 0 for a check that is not in the number.
- `check`, `program`: the text of the check in the file, and the program that Giulia gets.
- `result`, `message`: what Giulia did with the program, and what it said.
"""
mutable struct TestRow
    const file::String
    const line::Int
    const class::String
    const reason::String
    const level::Int
    const check::String
    const program::String
    result::String
    message::String
end
TestRow(file, line, class, reason, level, check, program) = TestRow(file, line, class, reason, level, check, program, "", "")

"The text of a check in one line."
join_lines(text) = String(strip(replace(text, r"\s+" => " ")))

"Write rows into a file, each one with its key as the first field. A field has its line ends and tabs as `\\n` and `\\t`."
function write_rows(path, rows, keys = fill("", length(rows)))
    open(path, "w") do output
        println(output, join(["key"; map(string, collect(fieldnames(TestRow)))], '\t'))
        for (key, row) in zip(keys, rows)
            println(output, join([key; [escape_string(string(getfield(row, name))) for name in fieldnames(TestRow)]], '\t'))
        end
    end
end

"The rows of a file, without their keys."
function read_rows(path)
    return map(readlines(path)[2:end]) do line
        values = map(unescape_string, split(line, '\t')[2:end])
        TestRow((type === Int ? parse(Int, value) : String(value) for (type, value) in zip(fieldtypes(TestRow), values))...)
    end
end
