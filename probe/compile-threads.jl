# Shows that LLVM makes machine code on many threads at the same time, and that the bytes do not depend on the number
# of threads. Each thread has a target machine of its own. Run: julia --threads=auto --project probe/compile-threads.jl
push!(LOAD_PATH, "@stdlib")
using Giulia
using Giulia: compile_llvm_text, make_code_block, make_compile_input, with_target_machine, write_llvm_function
using Random

include(joinpath(dirname(@__DIR__), "test", "RandomProgram.jl"))

"The LLVM texts of the functions of random programs."
function make_texts(count)
    texts, random = String[], MersenneTwister(5)
    while length(texts) < count
        program = make_program(make_random_program(random; function_count = 10))
        checks = check_program(program)
        numbers = Dict(slot => number for (number, slot) in enumerate(sort!(collect(keys(program.definitions)))))
        append!(texts, [write_llvm_function(make_compile_input(program, checks, slot), numbers)
                        for (slot, check) in checks if check isa Giulia.FunctionCheck && is_valid(check)])
    end
    return texts
end

function compile_texts(texts, thread_count)
    blocks, next_index = Vector{Vector{UInt8}}(undef, length(texts)), Threads.Atomic{Int}(1)
    @sync for _ in 1:thread_count
        Threads.@spawn with_target_machine() do machine
            while (index = Threads.atomic_add!(next_index, 1)) <= length(texts)
                blocks[index] = make_code_block(compile_llvm_text(texts[index], machine))
            end
        end
    end
    return blocks
end

const TEXTS = make_texts(3000)
compile_texts(TEXTS[1:20], 2)                          # Julia compiles the functions above
const BLOCKS = compile_texts(TEXTS, 1)
for thread_count in filter(<=(Threads.nthreads()), [1, 4, 8, 16, 32])
    time = @elapsed blocks = compile_texts(TEXTS, thread_count)
    println(length(TEXTS), " functions, ", thread_count, " threads: ", round(time; digits = 2), " s, equal bytes: ", blocks == BLOCKS)
end
