# What the definitions of the folder `test` use of the package of `src/`: the checks of the conditions in a program that stock Julia runs, and the ends of a run.

module Giulia

include("../src/ConditionChecks.jl")

@enum TestOutcome passed failed stack_full time_over stopped crashed

end

using .Giulia: ConditionError, DeclarationError, add_condition_checks
