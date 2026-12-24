# Can a stored form of the compiler start it on a machine without Julia? This probe compiles the compiler for each processor of the
# kind x86-64. It writes the machine code, and a request that compiles the source of the compiler. Then only the run process in C runs:
#
#   julia --project probe/start-without-julia.jl <folder>
#   cd <folder>
#   env -i ./giulia run-functions code < request > answer
#   tail -c $(stat -c %s expected) answer | cmp - expected
#
# `text` holds the same compiler as texts for LLVM, to compare the sizes of the two forms.
Base.Experimental.@compiler_options optimize = 0

using Giulia
using Giulia: Compiler, CompilerInJulia, CODE_MODEL_SMALL, OPTIMIZATION_LEVEL, RELOCATION_PIC, TARGET_TRIPLE, libllvm

const TESTS = joinpath(dirname(@__DIR__), "test")
include(joinpath(TESTS, "LanguageRun.jl"))

# The program of the compiler as an executable has the function `compile_text`, which compiles a whole program.
const COMPILE_TEXT = match(r"const COMPILE_TEXT = \"\"\"\n(.*?)\n    \"\"\""s, read(joinpath(TESTS, "CompilerExecutable.jl"), String))[1]
const SOURCE = CompilerInJulia.SOURCE * COMPILE_TEXT * "\n"

"Call a function with the LLVM object that makes code for each processor of the kind x86-64."
function with_general_machine(action::Function)
    machine = @ccall libllvm.LLVMCreateTargetMachine(Giulia.get_target()::Ptr{Cvoid}, TARGET_TRIPLE::Cstring, "x86-64"::Cstring, ""::Cstring,
                                                     OPTIMIZATION_LEVEL::Cint, RELOCATION_PIC::Cint, CODE_MODEL_SMALL::Cint)::Ptr{Cvoid}
    try
        return action(machine)
    finally
        @ccall libllvm.LLVMDisposeTargetMachine(machine::Ptr{Cvoid})::Cvoid
    end
end

# `compile_program` of the tests calls this function. Here it makes the general code.
make_block(llvm_text) = get!(() -> make_code_block(with_general_machine(machine -> compile_llvm_text(llvm_text, machine))), CODE_BLOCKS, llvm_text)

"The request of `runtime/FunctionRun.c` that calls one function of a program with one text."
function write_request(file::IO, program::CompiledProgram, name::String, argument::String)
    numbers = program.slot_numbers
    foreach(slot -> get!(() -> length(numbers) + 1, numbers, slot), keys(program.offsets))
    header = [length(numbers), length(program.offsets), 1, program.caller_offset, 60_000_000, 2^32]
    entries = [number for (slot, offset) in program.offsets for number in (numbers[slot], offset)]
    write(file, Int64[header; entries; numbers["$name(String)"]; ncodeunits(argument)], argument)
end

folder = mkpath(only(ARGS))
seconds = @elapsed program = compile_program(SOURCE)
result = only(run_calls(program, ["compile_text" => SOURCE]; memory_limit = 2^32))
result.outcome == Giulia.passed || error("the compiler did not compile itself: $(result.text)")
cp(program.code_path, joinpath(folder, "code"); force = true)
cp(TEST_RUNTIME(), joinpath(folder, "giulia"); force = true)
write(joinpath(folder, "text"), join(keys(CODE_BLOCKS), '\n'))
write(joinpath(folder, "expected"), result.text)
open(file -> write_request(file, program, "compile_text", SOURCE), joinpath(folder, "request"), "w")
println("$(length(CODE_BLOCKS)) blocks in $(round(seconds; digits = 1)) s on one core; ",
        join(("$name $(filesize(joinpath(folder, name))) bytes" for name in ("code", "text", "expected")), ", "))
