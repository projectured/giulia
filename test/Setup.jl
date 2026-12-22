# What each process of the tests loads first: the packages, and the function that loads the helper files.

# Julia needs more time to optimize the code of the tests than this code needs to run.
Base.Experimental.@compiler_options optimize = 0

# Each worktree has a compiled file of the package in the same folder. Julia deletes the oldest ones when there are more than its limit, and the package then
# compiles again for 30 s and more. One file has 38 MB.
Base.MAX_NUM_PRECOMPILE_FILES[] = 40

using Giulia
using Giulia: CodeError, Compiler, CompilerInJulia, FunctionCheck, FunctionDefinition, MergeException, ReadException, Resolutions,
              StoreException, StructDefinition, check_slot!, find_ancestors, find_reached_slots, get_program_number, get_slot_number!,
              make_signature_input
using Random: MersenneTwister, shuffle
using Test

# Each run process of the tests searches for free memory after each 100 values, or after as many as were alive after the last search when
# this is more. Each search moves the values of each page that can move. Free pages get a pattern, and a check after each call that ends finds
# a value without a description that fits it.
ENV["GIULIA_CHECK_MEMORY"] = "1"
ENV["GIULIA_SEARCH_EACH"] = "100"
ENV["GIULIA_MOVE_ALL"] = "1"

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
