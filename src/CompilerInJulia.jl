"""
The compiler in the folder `compiler`, which is written in its own language. Here Julia runs its source. The package uses
this module to make the machine code of the compiler, and to make each block of machine code from an object file.
"""
module CompilerInJulia

const FILES = ["Text", "TextTable", "NumberMap", "FixedNames", "Token", "Node", "FloatBits", "Type", "Note", "Parser", "JuliaNames", "Reader", "TypeParameter", "Printer", "Macro", "Field", "EmptyStore", "Question", "Layout", "Subtype", "BracesType", "TypeMatch", "Tuple", "NamedTuple", "Selection", "OpenField", "Keyword", "Closure",
               "CharacterClass", "LanguageText", "LanguageMethod", "LanguagePrint", "Checker", "StructStep", "ClosureCheck", "GeneralCheck", "TupleCheck", "ListCall", "LanguageError", "LlvmHelper", "LlvmText", "StructCheck", "LlvmOperation", "Val", "LlvmTuple", "OpenOperation", "FieldName", "FieldNumber", "OwnProperty", "OpenProperty", "TypeQuestion", "TypeCall", "MethodQuestion", "Signature", "Stop", "CFunction", "CMemory", "ScopedValue", "PlacedValue", "BlockValue", "Jump", "DottedCall", "Command", "PatternLiteral", "Description", "SelectionCode", "MadeType", "ArrayType", "CodeText", "Request", "Place", "Use", "Condition", "Summary", "Arena", "ComputedConstant", "Iteration", "JoinedLoop", "Task", "Random", "File", "Cause", "Restriction", "StructCondition", "PrecompileLine", "Cycle", "Circle", "Bound", "Thing", "NoStore", "Binder", "Edit", "ShownText", "SavedText", "Query", "NeededSlots", "ExactMessage",
               "Load", "WholeText", "Merge"]
const FOLDER = joinpath(dirname(@__DIR__), "compiler")
# The files of the server that take a block of machine code out of an object file. They are no part of the compiler.
const BLOCK_FILES = ["CodeBlock", "CallTable", "FrameSizes"]

import ..add_condition_checks

# The functions of the language for the arenas that the compiler calls (`Question.gl`). In Julia, a block is the call of its function.
run_in_arena(f) = f()
place_beside(owner, value) = value

# Each method checks its conditions, as the machine code of the compiler does at level 2. Julia keeps the `mapexpr` of an `include` in a table
# of the package, which a later `include` of the same statement can read only in the newest world.
foreach(file -> invokelatest(include, add_condition_checks, joinpath(FOLDER, file * ".gl")), FILES)
foreach(file -> invokelatest(include, add_condition_checks, joinpath(FOLDER, "..", "server", file * ".gl")), BLOCK_FILES)

const SOURCE = join((read(joinpath(FOLDER, file * ".gl"), String) for file in FILES), "\n")

end
