"""
The store and the server of Giulia, a language whose syntax is a subset of Julia.

The compiler in the folder `compiler` is written in the language itself. When Julia builds this package, it runs the source of the
compiler one time. This run compiles the compiler, and the package uses the machine code that it gave.

`read_definitions` makes definitions from a text. `make_checked_program` finds the types of a program and gives each function the key
of its machine code. A `Store` holds the definitions, the programs, the branches and the machine code on disk. `use_code!` makes the
code that the store does not have, and `run_tests` runs tests in a process of their own. `start_run!` starts a program that takes each
edit while it runs. `run_server` answers the commands of agents, which `answer_request!` describes.
"""
module Giulia

using Base.ScopedValues: ScopedValue, with
using SHA: sha256
using Libdl: Libdl

include("Definition.jl")
include("Runtime.jl")
include("Library.jl")
include("Llvm.jl")
include("ConditionChecks.jl")
include("CompilerInJulia.jl")
include("CompilerCode.jl")
include("CompilerMemory.jl")
include("Compiler.jl")
include("Reader.jl")
include("Program.jl")
include("Questions.jl")
include("Database.jl")
include("CheckedProgram.jl")
include("Json.jl")
include("AnswerList.jl")
include("Edit.jl")
include("Store.jl")
include("Merge.jl")
include("Code.jl")
include("TestRun.jl")
include("TestResults.jl")
include("ProgramRun.jl")
include("Collect.jl")
include("Server.jl")
include("Save.jl")
include("Git.jl")
include("Load.jl")
include("LostField.jl")
include("Commands.jl")
include("Query.jl")
include("Explanation.jl")
include("ServerBuild.jl")

export read_definitions, make_program, check_program, compute_keys, get_slot, is_valid, is_test
export open_store, close_store!, create_branch!, get_program, set_definitions!, delete_definition!, merge_branch!, use_code!, release_code!
export make_checked_program, build_runtime, run_tests, run_server

# Julia compiles the server when it builds the package, and not again in each process.
precompile(main, (Vector{String},))

end
