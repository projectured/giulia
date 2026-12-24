# What the definitions of the folder `test` use of the package of `src/`: the checks of the conditions in a program that stock Julia runs, and the ends of a run.

module Giulia

include("../src/ConditionChecks.jl")

@enum TestOutcome passed failed stack_full time_over stopped crashed

"The text of each file below a folder, by its path from there."
read_folder(folder) = Dict(relpath(joinpath(root, file), folder) => read(joinpath(root, file), String) for (root, _, files) in walkdir(folder) for file in files)

end

using .Giulia: ConditionError, DeclarationError, add_condition_checks
