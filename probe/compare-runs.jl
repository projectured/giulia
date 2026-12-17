# What does it cost to find the first call that gives another result in a second run of a test?
#
# A report of a fault runs a test two times: in the last program that passed, and in the program that fails. Only the calls of the
# functions that changed can make a difference. So the report must compare what each call of a changed function gave: its result, and
# each change of the memory. The probe runs the compiler, as a test of the compiler does, and takes each of its functions as the one that
# changed. It counts for three ways:
#   1. at each return, read all memory that the call can reach from its arguments and its result
#   2. during the call, write down each place that the call changes, and read only these places
#   3. stop both runs with copies of the process and search for the first point where the memory differs; each step reads all memory
# Run: julia --startup-file=no probe/compare-runs.jl

const FOLDER = joinpath(@__DIR__, "..", "compiler")
const FILES = ["Text", "TextTable", "FixedNames", "Token", "Node", "Parser", "JuliaNames", "Reader", "Field", "Question", "Layout",
               "Checker", "LlvmHelper", "LlvmText", "LlvmOperation", "CFunction", "CodeText"]
const SOURCE = join((read(joinpath(FOLDER, "$file.jl"), String) for file in FILES), "\n")

# For each function of the compiler: its name, the calls that are not inside of another call of it, how many are open now, the writes
# into memory during them, and the bytes that the sampled calls reach.
const NAMES = String[]
const CALLS, OPEN, WRITES, STARTS, REACHED, SAMPLES = (Int[] for _ in 1:6)
const ALL_WRITES, ALL_CALLS = Ref(0), Ref(0)
const SAMPLED_CALLS = Dict{Tuple{Int,Int},Nothing}()      # a function with the number of a call

function enter!(index)
    ALL_CALLS[] += 1
    (OPEN[index] += 1) == 1 || return
    CALLS[index] += 1
    STARTS[index] = ALL_WRITES[]
end

function leave!(index, values)
    (OPEN[index] -= 1) == 0 || return
    WRITES[index] += ALL_WRITES[] - STARTS[index]
    haskey(SAMPLED_CALLS, (index, CALLS[index])) || return
    REACHED[index] += Base.summarysize(values)
    SAMPLES[index] += 1
end

count_write!() = (ALL_WRITES[] += 1; nothing)

add_counts(other) = other
function add_counts(expression::Expr)
    if expression.head === :(=) && Meta.isexpr(expression.args[1], (:., :ref))
        return Expr(:block, :($count_write!()), expression)
    elseif expression.head === :call && expression.args[1] in (:push!, :pop!)
        return Expr(:block, :($count_write!()), expression)
    end
    return Expr(expression.head, map(add_counts, expression.args)...)
end

const COMPILER = Module(:Compiler)
for expression in Meta.parseall(SOURCE).args
    if Meta.isexpr(expression, :function)
        head, body = expression.args
        call = Meta.isexpr(head, :(::)) ? head.args[1] : head
        push!(NAMES, string(call))
        foreach(numbers -> push!(numbers, 0), (CALLS, OPEN, WRITES, STARTS, REACHED, SAMPLES))
        index, inner = length(NAMES), Symbol(call.args[1], :_inner)
        names = [Meta.isexpr(argument, :(::)) ? argument.args[1] : argument for argument in call.args[2:end]]
        Core.eval(COMPILER, Expr(:function, Expr(:call, inner, call.args[2:end]...), add_counts(body)))
        Core.eval(COMPILER, Expr(:function, call, quote
            $enter!($index)
            result = $inner($(names...))
            $leave!($index, ($(names...), result))
            return result
        end))
    else
        Core.eval(COMPILER, expression)
    end
end

Core.eval(COMPILER, quote
    function compile_text(text::String)
        program = make_program()
        reading = read_definitions(text, program.names)
        for definition in reading.definitions
            set_definition!(program, definition.slot, get_text_part(text, definition.first, definition.last))
        end
        update_program!(program)
        return program
    end
end)

compile_text(text) = Base.invokelatest(COMPILER.compile_text, text)

get_quantile(values, part) = sort(values)[clamp(ceil(Int, part * length(values)), 1, length(values))]
show_numbers(values, unit, scale) = join(("$name $(round(value / scale; sigdigits = 2)) $unit"
    for (name, value) in ("median" => get_quantile(values, 0.5), "90 %" => get_quantile(values, 0.9), "largest" => maximum(values))), ", ")

function report(name, text, sample_count)
    reset!() = (foreach(numbers -> fill!(numbers, 0), (CALLS, OPEN, WRITES, STARTS, REACHED, SAMPLES)); ALL_WRITES[] = ALL_CALLS[] = 0)
    empty!(SAMPLED_CALLS)
    reset!()
    compile_text(text)
    used = findall(>(0), CALLS)
    for index in used, sample in 1:sample_count
        SAMPLED_CALLS[index, cld(CALLS[index] * (2sample - 1), 2sample_count)] = nothing
    end
    reset!()
    program = compile_text(text)
    memory = Base.summarysize(program)
    read_bytes = [CALLS[index] * REACHED[index] / SAMPLES[index] for index in used]
    println("\n$name: $(ALL_CALLS[]) calls of $(length(used)) functions, $(ALL_WRITES[]) writes; the data at the end has $(round(memory / 1e6; digits = 1)) MB")
    println("  calls of the changed function, without those inside of another one:  ", show_numbers(CALLS[used], "", 1))
    println("  1. bytes to read at all returns:                                     ", show_numbers(read_bytes, "MB", 1e6))
    println("  2. places to write down and to compare:                              ", show_numbers(WRITES[used], "thousand", 1e3))
    println("     the same for a fault in the function that gives the most of them: ", NAMES[used[argmax(WRITES[used])]])
    println("  3. bytes to read in all steps of the search:                         ", show_numbers([ceil(log2(CALLS[index] + 1)) * memory for index in used], "MB", 1e6))
    worst = partialsortperm(read_bytes, 1:min(5, length(used)); rev = true)
    println("  the functions where way 1 reads the most: ", join(("$(split(NAMES[used[place]], '(')[1]) $(round(read_bytes[place] / 1e9; sigdigits = 2)) GB" for place in worst), ", "))
end

include(joinpath(@__DIR__, "..", "test", "Example.jl"))
report("a compile of the example with 8 functions", EXAMPLE, 8)
report("a compile of the reader of words", join((read(joinpath(FOLDER, "$file.jl"), String) for file in ("Text", "TextTable", "Token", "FixedNames")), "\n"), 2)
report("a compile of the compiler", SOURCE, 1)
