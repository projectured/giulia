# How long do one `push!` and one `popfirst!` take in Giulia and in stock Julia, for a queue of some items? Both run the same text of a program.
#
# The time of a pair is the difference of a call with many pairs and of a call with none, so it has no start of a process. The least of 5 calls counts.
#
# Run: julia --startup-file=no --project probe/drop-first-items-times.jl
include(joinpath(@__DIR__, "..", "test", "Setup.jl"))
load_helpers("LanguageComparison", "LanguageRun", "LanguageText")
foreach(name -> delete!(ENV, name), ("GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY"))

const PAIRS = 100_000_000
# Each type of an item, its definition, a value of it that a number gives, and a number that a value of it gives.
const ITEMS = [("Int", "", "number", "item"),
               ("Pair2", "struct Pair2\nname::String\nvalue::Int\nend", "Pair2(\"name\", number)", "item.value"),
               ("Four", "struct Four\na::Int\nb::Int\nc::Int\nd::Int\nend", "Four(number, 1, 2, 3)", "item.a")]
const PROGRAM = join(("""
    $definition
    function run_queue$place(text::String)
        parts = [0, 0]
        part = 1
        for index in 1:ncodeunits(text)
            byte = Int(codeunit(text, index))
            if byte == 32
                part = 2
            else
                parts[part] = parts[part] * 10 + byte - 48
            end
        end
        items = $type[]
        for number in 1:parts[1]
            push!(items, $make)
        end
        sum = 0
        for number in 1:parts[2]
            push!(items, $make)
            item = popfirst!(items)
            sum = sum + $read
        end
        return make_number_text(sum + length(items))
    end
    """ for (place, (type, definition, make, read)) in enumerate(ITEMS)))

"The least time of a pair in ns, from the time of a call with a text."
find_time(call, count, pairs) = (find_least(text) = minimum(_ -> @elapsed(call(text)), 1:5); (find_least("$count $pairs") - find_least("$count 0")) / pairs * 1e9)

const COMPILED, IN_JULIA = compile_program(TEXT_FUNCTIONS * PROGRAM), define_in_julia(PROGRAM; known = TEXT_MODULE)
function call_giulia(name, text)
    (result,) = run_calls(COMPILED, [name => text]; time_limit = 100.0, memory_limit = 2^32)
    result.outcome == Giulia.complete || error(result.text)
    return result.text
end
call_julia(name, text) = Base.invokelatest(Base.invokelatest(getglobal, IN_JULIA, Symbol(name)), text)

println("type    items in the queue   Giulia ns   Julia ns   Giulia / Julia")
for (place, (type,)) in enumerate(ITEMS), count in (0, 1, 10, 1000, 100_000)
    name = "run_queue$place"
    call_giulia(name, "$count 1000") == call_julia(name, "$count 1000") || error("another result")
    own, julia = find_time(text -> call_giulia(name, text), count, PAIRS), find_time(text -> call_julia(name, text), count, PAIRS)
    println(rpad(type, 8), lpad(count, 18), lpad(round(own; digits = 2), 12), lpad(round(julia; digits = 2), 11), lpad(round(own / julia; digits = 2), 17))
end
