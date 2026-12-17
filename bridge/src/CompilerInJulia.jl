"""
The compiler in the folder `compiler`, which is written in its own language. Here Julia runs its source. The bridge uses this
module only to make the machine code of the compiler.
"""
module CompilerInJulia

const FILES = ["Text", "TextTable", "FixedNames", "Token", "Node", "Note", "Parser", "JuliaNames", "Reader", "Printer", "Field", "Question", "Layout",
               "Checker", "LlvmHelper", "LlvmText", "LlvmOperation", "CFunction", "CodeText"]
const FOLDER = joinpath(@__DIR__, "..", "..", "compiler")

foreach(file -> include(joinpath(FOLDER, file * ".jl")), FILES)

const SOURCE = join((read(joinpath(FOLDER, file * ".jl"), String) for file in FILES), "\n")

end
