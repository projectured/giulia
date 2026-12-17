# What each process of the tests loads first: the packages, and the function that loads the helper files.

# Julia needs more time to optimize the code of the tests than this code needs to run.
Base.Experimental.@compiler_options optimize = 0

using Giulia
using Giulia: CodeError, Compiler, CompilerInJulia, FunctionCheck, FunctionDefinition, MergeException, ReadException, Resolutions,
              StoreException, StructDefinition, check_slot!, find_ancestors, find_reached_slots, get_program_number, get_slot_number!,
              make_signature_input
using Random: MersenneTwister, shuffle
using Test

const LOADED_HELPERS = Set{String}()

"""
Load the helper files that this process does not have yet. A test file or a helper file starts with the names of the helpers that
it uses. No file uses a test file.
"""
function load_helpers(names...)
    for name in names
        name in LOADED_HELPERS && continue
        push!(LOADED_HELPERS, name)
        include(joinpath(@__DIR__, "$name.jl"))
    end
end
