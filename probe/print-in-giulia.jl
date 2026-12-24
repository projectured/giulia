# Runs two executables of `print-in-giulia.sh` in the folder of today. It compares the print of symbols and texts in Giulia with `repr` of stock Julia, for each
# operator and for random texts. Then it measures the time of a print of a list with 3.2 million values: the C code prints it as an exception that no
# `catch` takes, and Julia prints it with `repr`.
using Random

struct Label
    number::Int
    name::String
end

struct Pair
    first::Any
    second::Any
end

function make_texts(rng)
    source = read(joinpath(@__DIR__, "..", "runtime", "SymbolText.h"), String)
    operators = [unescape_string(replace(found[1], "\\?" => "?")) for found in eachmatch(r"\{\"((?:[^\"\\]|\\.)*)\", (?:true|false|1|0)\}", source)]
    letters = [Char(code) for code in Iterators.flatten((33:126, 161:0x3000, 0xa000:0xa100, 0xe000:0xe010, 0xfe00:0xfeff, 0x1f300:0x1f700)) if isvalid(Char(code))]
    short = collect("ab1!_.+-=:\$\\\"\n\t\e")
    return unique(vcat(operators, [operator * suffix for operator in rand(rng, operators, 500) for suffix in ("′", "₁", "a")], string.(rand(rng, letters, 3000)),
                       [join(rand(rng, rand(rng, Bool) ? letters : short, rand(rng, 1:5))) for _ in 1:4000]))
end

function compare_texts(texts)
    differences = 0
    for part in Iterators.partition(texts, 500)
        lines = split(chomp(read(`./print_values $part`, String)), '\n')
        for (text, line) in zip(part, lines)
            expected = repr(Symbol(text)) * " " * repr(text)
            line == expected && continue
            differences += 1
            println(line, " in Giulia, ", expected, " in Julia")
        end
    end
    println(length(texts), " symbols and texts, ", differences, " differences")
end

make_value(kind, index) = kind == "number" ? index : kind == "label" ? Label(index, "abc") : kind == "symbol" ? :size : kind == "text" ? "a text of 24 characters." : Pair(index, "abc")

make_nested(kind, depth) = Any[depth == 1 ? make_value(kind, 1000000 + index) : make_nested(kind, depth - 1) for index in 1:20]

find_shortest_time(f) = minimum(@elapsed(f()) for _ in 1:3)

run_nested(kind, way) = run(pipeline(ignorestatus(`./print_nested $kind $way`); stdout = devnull, stderr = devnull))

function measure_kind(kind)
    empty = find_shortest_time(() -> run_nested(kind, "none"))
    values = make_nested(kind, 5)
    times = [find_shortest_time(() -> run_nested(kind, "c")) - empty, find_shortest_time(() -> run_nested(kind, "giulia")) - empty, find_shortest_time(() -> repr(values))]
    println(rpad(kind, 7), join((lpad(string(round(Int, time / 3.2e6 * 1e9)), 5) * " ns " * name for (time, name) in zip(times, ("in C", "in Giulia", "in stock Julia"))), ","))
end

compare_texts(make_texts(Xoshiro(1)))
foreach(measure_kind, ["number", "text", "symbol", "label", "pair"])
