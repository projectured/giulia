"""
The compiler of Giulia, a small language whose syntax is a subset of Julia.

`read_definitions` makes definitions from a text. `check_program` finds the type of each
expression and the result type of each function, for a set of definitions.
"""
module Giulia

include("Definition.jl")
include("Reader.jl")
include("Checker.jl")

export read_definitions, make_program, check_program, get_slot, is_valid, is_test

end
