# How long do one `push!` and one `popfirst!` take in Giulia and in stock Julia, for a queue of some items? Both run the same text of a program.
#
# The time of a pair is the difference of a call with 50,000,000 pairs and of a call with 10,000,000. Both have the start of a process, the growth
# of the queue and the first search for free memory, which need 1 ns for each pair in Julia when a call has 10,000,000 pairs. The least time of each
# call in all rounds counts, and the two systems take turns, because other work on the machine slows both. Stock Julia runs in a plain process of
# its own: in the process of the tests, the same text needs 3 times as long.
#
# Run: julia --startup-file=no --project probe/drop-first-items-times.jl
const IS_STOCK = ARGS == ["stock"]
const FEW_PAIRS, MANY_PAIRS, ROUNDS = 10_000_000, 50_000_000, 10
const COUNTS = (1, 10, 1000, 100_000)
# Each type of an item, its definition, a value of it that a number gives, and a number that a value of it gives.
const ITEMS = [("Int", "", "number", "item"),
               ("Pair2", "struct Pair2\nname::String\nvalue::Int\nend", "Pair2(\"name\", number)", "item.value"),
               ("Four", "struct Four\na::Int\nb::Int\nc::Int\nd::Int\nend", "Four(number, 1, 2, 3)", "item.a")]
# The text of an argument is the number of the items and the number of the pairs.
const PROGRAM = join(("""
    $definition
    function use_queue$(place)!(items::Vector{$type}, count::Int)
        sum = 0
        for number in 1:count
            push!(items, $make)
            item = popfirst!(items)
            sum = sum + $read
        end
        return sum
    end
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
        return make_number_text(use_queue$(place)!(items, parts[2]) + length(items))
    end
    """ for (place, (type, definition, make, read)) in enumerate(ITEMS)))

if IS_STOCK
    make_number_text(number) = string(number)
    Core.eval(Main, Meta.parseall(PROGRAM))
    call(name, text) = Base.invokelatest(Base.invokelatest(getglobal, Main, Symbol(name)), text)
else
    include(joinpath(@__DIR__, "..", "test", "Setup.jl"))
    load_helpers("LanguageComparison", "LanguageRun", "LanguageText")
    foreach(name -> delete!(ENV, name), ("GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY"))
    const COMPILED = compile_program(TEXT_FUNCTIONS * PROGRAM)
    function call(name, text)
        (result,) = run_calls(COMPILED, [name => text]; time_limit = 100.0, memory_limit = 2^32)
        result.outcome == Giulia.passed || error(result.text)
        return result.text
    end
end

"The sum of the results, which is the same in both systems, and for each type and each number of items the time with few pairs and with many, in seconds."
function measure_round()
    sum, times = 0, Float64[]
    for place in eachindex(ITEMS), count in COUNTS
        name = "run_queue$place"
        sum += parse(Int, call(name, "$count $FEW_PAIRS"))      # it also compiles the code in Julia, and Julia then has the memory for the next calls
        push!(times, @elapsed(call(name, "$count $FEW_PAIRS")), @elapsed(call(name, "$count $MANY_PAIRS")))
    end
    return [sum; times]
end

if IS_STOCK
    println(join(measure_round(), ' '))
else
    rounds = map(1:ROUNDS) do _
        stock = parse.(Float64, split(readchomp(`$(Base.julia_cmd()[1]) --startup-file=no $(@__FILE__) stock`)))
        measure_round() => stock
    end
    all(((own, stock),) -> own[1] == stock[1], rounds) || error("the two systems give other results")
    own, stock = map((first, last)) do side
        least = minimum(stack(side.(rounds)); dims = 2)
        return (least[3:2:end] - least[2:2:end]) / (MANY_PAIRS - FEW_PAIRS) * 1e9
    end
    println("type    items in the queue   Giulia ns   Julia ns   Giulia / Julia")
    for (index, (count, (type,))) in enumerate(Iterators.product(COUNTS, ITEMS))
        println(rpad(type, 8), lpad(count, 18), (lpad(round(value; digits = 2), 12) for value in (own[index], stock[index], own[index] / stock[index]))...)
    end
end
