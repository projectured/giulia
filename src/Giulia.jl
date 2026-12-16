"""
The compiler of Giulia, a small language whose syntax is a subset of Julia.

`read_definitions` makes definitions from a text. `check_program` finds the type of each
expression and the result type of each function, for a set of definitions. `compute_keys` gives
each function the key of its machine code. A `Store` holds the definitions, the programs and the
branches on disk.
"""
module Giulia

include("Definition.jl")
include("Reader.jl")
include("Checker.jl")
include("CompileInput.jl")
include("Database.jl")
include("Store.jl")
include("Merge.jl")

export read_definitions, make_program, check_program, compute_keys, get_slot, is_valid, is_test
export open_store, close_store!, create_branch!, get_program, set_definitions!, delete_definition!, merge_branch!

end
