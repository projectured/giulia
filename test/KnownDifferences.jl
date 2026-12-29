# The differences of the random comparisons whose cause a plan names already. A round with only such differences is not red, so a red round shows something new. The testing guide says
# when a line comes into `known-differences.tsv` and when it goes away.

using Dates: Date

struct KnownDifference
    cause::String                            # a short name, which the output of a round has
    fault::Int                               # the number of the fault in the plans
    kinds::Vector{String}
    pattern::Regex                           # finds one place in the output of a round for each difference
    date::Date                               # when the line came into the file
    example::String                          # an output with one difference of this cause
    other::String                            # a similar output with another cause, in which the pattern finds nothing
end

"The lines of the file. A line that starts with `#` is a comment, and the first other line has the names of the columns."
function read_known_differences(path = joinpath(@__DIR__, "known-differences.tsv"))
    lines = filter(line -> !isempty(line) && !startswith(line, '#'), readlines(path))
    return map(lines[2:end]) do line
        cause, fault, kinds, date, pattern, example, other = split(line, '\t')
        return KnownDifference(cause, parse(Int, fault), split(kinds, ' '), Regex(pattern, "m"), Date(date), replace(example, "\\n" => '\n'), replace(other, "\\n" => '\n'))
    end
end

"""
The names of the known causes of a round of a comparison, or none when a difference has no known cause. The round has `difference_count` differences, and it printed `text`. Each place
of the text counts for one cause, so the patterns must find as many places as there are differences.
"""
function find_known_causes(known::Vector{KnownDifference}, kind, text, difference_count)
    causes, place_count = String[], 0
    for difference in known
        kind in difference.kinds && occursin(difference.pattern, text) || continue
        push!(causes, difference.cause)
        place_count += count(difference.pattern, text)
        text = replace(text, difference.pattern => "")
    end
    return place_count >= difference_count > 0 ? causes : String[]
end

"The line that tells that a round has only known causes. `.github/report-known-causes.sh` counts these lines."
show_known_causes(kind, seed, causes) = println("known cause ", join(causes, ", "), ": ", kind, ", seed ", seed)
