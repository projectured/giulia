# Measures what conditions cost when the compiler checks them in its own code: count 3 of step 1 of the plan
# plan/pending/a-method-says-what-it-requires-and-provides.md. The conditions are written by hand as `if` and `error` in a copy of the
# checkout. Run this file in both checkouts. Both compile the source of the folder that the first argument names, so only the machine code
# of the compiler differs between the two runs.
#
# A compile has three parts:
#   read      the reader, the binder and `update_program!`
#   code      the questions that give the text for LLVM of each function, and the signatures
#   llvm      LLVM makes machine code of each text
# The first two parts run in the machine code of the compiler. LLVM is not a part of the compiler, so a check changes only the first two.
#
# Run: julia --project=<checkout> --startup-file=no probe/condition-costs.jl <folder with the files of the compiler> <count of runs>
using Giulia: Giulia

const COMPILER = Giulia.Compiler

median(values) = (sorted = sort(values); n = length(sorted); isodd(n) ? sorted[(n + 1) ÷ 2] : (sorted[n ÷ 2] + sorted[n ÷ 2 + 1]) / 2)

read_source(folder::String) = join((read(joinpath(folder, file * ".gl"), String) for file in Giulia.CompilerInJulia.FILES), "\n")

"The time in seconds of each part of one compile of `source`, and the time of `compile_compiler` for the same source."
function measure_compile(source::String)
    start = time_ns()
    program = COMPILER.make_program()
    reading = COMPILER.read_definitions(source, program.names)
    isempty(reading.error_lines) || error("the source has errors")
    get_text(definition) = String(codeunits(source)[definition.first:definition.last])
    foreach(definition -> COMPILER.set_definition!(program, definition.slot, get_text(definition)), reading.definitions)
    COMPILER.update_program!(program)
    read_end = time_ns()
    functions = filter(definition -> COMPILER.find_function_name(program, definition.slot) != 0, reading.definitions)
    slots = [program.names.texts[definition.slot] for definition in functions]
    numbers = Dict(slot => length(slots) + 1 - index for (index, slot) in enumerate(slots))
    texts = [Giulia.compute_llvm_text(COMPILER, program, definition.slot, numbers) for definition in functions]
    foreach(definition -> Giulia.compute_signature(COMPILER, program, definition), functions)
    code_end = time_ns()
    Giulia.with_target_machine(Giulia.GENERAL_PROCESSOR) do machine
        foreach(text -> Giulia.make_block(text, machine), texts)
    end
    llvm_end = time_ns()
    whole = @elapsed Giulia.compile_compiler(COMPILER, source)
    return (read = (read_end - start) / 1e9, code = (code_end - read_end) / 1e9, llvm = (llvm_end - code_end) / 1e9, whole = whole)
end

function main(folder::String, count::Int)
    source = read_source(folder)
    measure_compile(source)                                  # the first run compiles the Julia code of the package
    runs = [measure_compile(source) for _ in 1:count]
    for part in (:read, :code, :llvm, :whole)
        values = [getfield(run, part) for run in runs]
        println(rpad(part, 6), " median ", round(median(values); digits = 4), " s, range ", round(minimum(values); digits = 4), " to ",
                round(maximum(values); digits = 4), " s, ", count, " runs")
    end
    compiler = [run.read + run.code for run in runs]
    println("read + code median ", round(median(compiler); digits = 4), " s, range ", round(minimum(compiler); digits = 4), " to ",
            round(maximum(compiler); digits = 4), " s")
end

main(ARGS[1], parse(Int, ARGS[2]))
