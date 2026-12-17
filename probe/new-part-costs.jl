# What do the number before each value and the chain of the calls cost code that throws nothing?
#
# The compiler compiles itself with four forms of its own machine code: as it is, with the chain, with the number, and with both. The chain is a register
# that holds the frame of the function, so that each frame has the address of the frame before it. The number takes 8 bytes before each value that the
# code makes, and one store. The time is that of the code of the compiler alone, without LLVM. Run: julia --project probe/new-part-costs.jl
using Giulia
using Giulia: Compiler, CompilerInJulia, GENERAL_PROCESSOR, compute_llvm_text, make_block, with_target_machine
using Statistics: median

const SOURCE = CompilerInJulia.SOURCE
function replace_once(text, pair)
    count(first(pair), text) == 1 || error("the text has `", first(pair), "` ", count(first(pair), text), " times")
    return replace(text, pair)
end
keep_text(text) = text
add_chain(text) = replace_once(text, "{ nounwind " => "{ nounwind \"frame-pointer\"=\"all\" ")
function add_number(text)                                      # `@allocate` is in the text of a function that makes a value
    occursin("define internal ptr @allocate(", text) || return text
    text = replace_once(text, "  %large = add i64 %size, 7\n" => "  %large = add i64 %size, 15\n")
    text = replace_once(text, "  ret ptr %memory\n" => "  store i64 7, ptr %memory\n  %late = getelementptr i8, ptr %memory, i64 8\n  ret ptr %late\n")
    return replace_once(text, "  ret ptr %next\n" => "  store i64 7, ptr %next\n  %value = getelementptr i8, ptr %next, i64 8\n  ret ptr %value\n")
end
const FORMS = ["as it is" => keep_text, "with the chain" => add_chain, "with the number" => add_number, "with both" => add_chain ∘ add_number]

"The texts for LLVM of all functions of the compiler, and the memory that the work took."
function compile_source()
    program = Compiler.make_program()
    reading = Compiler.read_definitions(SOURCE, program.names)
    foreach(definition -> Compiler.set_definition!(program, definition.slot, String(codeunits(SOURCE)[definition.first:definition.last])), reading.definitions)
    Compiler.update_program!(program)
    numbers = Dict(name => length(Compiler.PART_NAMES) + 1 - index for (index, name) in enumerate(Compiler.PART_NAMES))
    slots = [definition.slot for definition in reading.definitions if Compiler.find_function_name(program, definition.slot) != 0]
    return [compute_llvm_text(Compiler, program, slot, numbers) for slot in slots], Giulia.CompilerMemory.get_used_size(getfield(program, :region))
end

const TEXTS, _ = compile_source()
const ADDRESSES = map(FORMS) do (name, change)
    blocks = with_target_machine(machine -> map(text -> make_block(change(text), machine), TEXTS), GENERAL_PROCESSOR)
    println(name, ": ", length(blocks), " functions, ", sum(length, blocks), " bytes of machine code")
    return Compiler.map_code(blocks)
end

const TIMES = [Float64[] for _ in FORMS]
const ROUND_COUNT = parse(Int, get(ARGS, 1, "40"))
for round in 1:ROUND_COUNT, form in circshift(1:length(FORMS), round)
    foreach(index -> Compiler.set_part_code!(index, ADDRESSES[form][index]), eachindex(TEXTS))
    GC.gc(false); start = time_ns()
    texts, size = compile_source()
    push!(TIMES[form], (time_ns() - start) / 1e6)
    texts == TEXTS || error("the texts of `", first(FORMS[form]), "` differ")
    round == 1 && println(first(FORMS[form]), ": ", Base.round(size / 2^20; digits = 1), " MB of memory")
end
for (form, (name, _)) in enumerate(FORMS)
    ratios = TIMES[form] ./ TIMES[1]                           # of the same round
    println(rpad(name, 18), "median ", Base.round(median(TIMES[form]); digits = 1), " ms, least ", Base.round(minimum(TIMES[form]); digits = 1), " ms; against the first form ",
            Base.round(100 * (median(ratios) - 1); digits = 1), " % (median), ", Base.round(100 * (minimum(TIMES[form]) / minimum(TIMES[1]) - 1); digits = 1), " % (least)")
end
