"""
The store and the server of the prototype with the new compiler. The package has the name and the interface of the
prototype, so the same tests run with both compilers. When Julia builds the package, it runs the source of the new compiler one time.
This run compiles the compiler, and the package uses the machine code that it gave.
"""
module Giulia

const PROTOTYPE = joinpath(@__DIR__, "..", "..", "src")

"The name that an expression of the top level defines, or `nothing`."
function find_defined_name(expression)
    expression isa Symbol && return expression
    expression isa Expr || return nothing
    expression.head === :macrocall && return find_defined_name(last(expression.args))          # a text before a definition
    expression.head === :struct && return find_defined_name(expression.args[2])
    expression.head in (:abstract, :function, :const, :(=), :call, :(::), :where, :(<:)) && return find_defined_name(expression.args[1])
    return nothing
end

"Include only the definitions with some names from a file of the prototype."
function include_only(file, names...)
    path = joinpath(PROTOTYPE, file)
    include_dependency(path)
    for expression in Meta.parseall(read(path, String); filename = path).args
        find_defined_name(expression) in names && Core.eval(@__MODULE__, expression)
    end
end
include_all(file) = include(joinpath(PROTOTYPE, file))

using SHA: sha256
using Libdl: Libdl

include_all("Definition.jl")
include_all("Runtime.jl")
include_all("Llvm.jl")
include_all("CodeBlock.jl")
include("CompilerInJulia.jl")
include("CompilerCode.jl")
include("CompilerMemory.jl")
include("NewCompiler.jl")
include("ReaderBridge.jl")
include_only("Checker.jl", :Program, :make_program, :Check, :StructCheck, :FunctionCheck, :is_valid)
include("CheckerBridge.jl")
include_only("CompileInput.jl", :find_reached_slots, :collect_structs!)
include_only("LlvmText.jl", :find_struct, :SignatureInput, :make_signature_input)
include_all("Database.jl")
include_all("Store.jl")
include_all("Merge.jl")
include_only("CheckedProgram.jl", :find_obstacles, :find_error_slot, :find_callers)
include("CodeBridge.jl")
include_only("Code.jl", :find_code, :add_code!, :round_to_alignment, :find_free_places, :remove_damaged_code!, :use_code!, :use_sources!, :add_offset!, :release_code!, :start_works)
include_all("TestRun.jl")
include_all("TestResults.jl")
include_all("Json.jl")
include_all("ProgramRun.jl")
include_all("Collect.jl")
include_all("Server.jl")
include_all("Commands.jl")
include("Explanation.jl")

export read_definitions, make_program, check_program, compute_keys, get_slot, is_valid, is_test
export open_store, close_store!, create_branch!, get_program, set_definitions!, delete_definition!, merge_branch!, use_code!, release_code!
export make_checked_program, build_runtime, run_tests, run_server

# Julia compiles the server when it builds the package, and not again in each process.
precompile(main, (Vector{String},))

end
