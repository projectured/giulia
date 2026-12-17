"""
The compiler of Giulia, a small language whose syntax is a subset of Julia.

`read_definitions` makes definitions from a text. `check_program` finds the type of each
expression and the result type of each function, for a set of definitions. `compute_keys` gives
each function the key of its machine code. A `Store` holds the definitions, the programs, the branches
and the machine code on disk. `use_code!` makes the code that the store does not have, and
`run_tests` runs tests in a process of their own. `start_run!` starts a program that takes each edit while it
runs. `run_server` answers the commands of agents, which
`answer_request!` describes.
"""
module Giulia

include("Definition.jl")
include("Reader.jl")
include("Checker.jl")
include("CompileInput.jl")
include("LlvmText.jl")
include("Llvm.jl")
include("CodeBlock.jl")
include("Database.jl")
include("Store.jl")
include("Merge.jl")
include("CheckedProgram.jl")
include("Code.jl")
include("Runtime.jl")
include("TestRun.jl")
include("TestResults.jl")
include("Json.jl")
include("ProgramRun.jl")
include("Collect.jl")
include("Server.jl")
include("Commands.jl")
include("Explanation.jl")

export read_definitions, make_program, check_program, compute_keys, get_slot, is_valid, is_test
export open_store, close_store!, create_branch!, get_program, set_definitions!, delete_definition!, merge_branch!, use_code!, release_code!
export make_checked_program, build_runtime, run_tests, run_server

# Julia compiles the server when it builds the package, and not again in each process.
precompile(main, (Vector{String},))

end
