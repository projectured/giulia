"""
The compiler in the folder `compiler`, which is written in its own language. Here Julia runs its source. The package uses
this module only to make the machine code of the compiler.
"""
module CompilerInJulia

const FILES = ["Text", "TextTable", "FixedNames", "Token", "Node", "FloatBits", "Type", "Note", "Parser", "JuliaNames", "Reader", "Printer", "Field", "EmptyStore", "Question", "Layout", "Subtype", "Tuple", "Selection", "Keyword", "Closure",
               "LanguageMethod", "Checker", "ClosureCheck", "TupleCheck", "LlvmHelper", "LlvmText", "LlvmOperation", "LlvmTuple", "CFunction", "ScopedValue", "Description", "SelectionCode", "CodeText", "Request", "Place", "Use", "Condition", "Summary", "Cycle", "Thing", "NoStore", "Binder", "Edit", "ShownText", "SavedText", "Query",
               "Load", "WholeText", "Merge"]
const FOLDER = joinpath(dirname(@__DIR__), "compiler")

import ..add_condition_checks

# Each method checks its conditions, as the machine code of the compiler does at level 2. Julia keeps the `mapexpr` of an `include` in a table
# of the package, which a later `include` of the same statement can read only in the newest world.
foreach(file -> invokelatest(include, add_condition_checks, joinpath(FOLDER, file * ".gl")), FILES)

const SOURCE = join((read(joinpath(FOLDER, file * ".gl"), String) for file in FILES), "\n")

end
