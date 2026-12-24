# The functions and the type of the language that stock Julia does not have. Each module of a program gets them, so that the program runs in stock Julia too.

using Giulia: ConditionError, DeclarationError, add_condition_checks

"What the programs printed in stock Julia since the last `take_printed`."
const PRINTED = IOBuffer()

print_in_memory(values...) = print(PRINTED, values...)
print_in_memory(io::IO, values...) = print(io, values...)
print_line_in_memory(values...) = println(PRINTED, values...)
print_line_in_memory(io::IO, values...) = println(io, values...)
take_printed() = String(take!(PRINTED))

"""
Give a module of a program the type `ConditionError`, a `print` and a `println` that write to `PRINTED` without an `IO`, and `fix_address!` and `free_address!` with a list of its own. Julia does not move a value, so a fix only keeps the value
alive. The list lives as long as the module, and a run of the machine starts with an empty list. Only a program that does not free what it fixes
sees this difference. `ScopedValue` and `with` are names of a module of Julia that a program does not name.
"""
function add_language_functions!(julia_module::Module)
    fixed = IdDict{Any,Int}()
    function fix_address!(value)
        fixed[value] = get(fixed, value, 0) + 1
        return nothing
    end
    function free_address!(value)
        count = get(fixed, value, 0)
        count == 0 && error("`free_address!` of a value that is not fixed")
        if count == 1
            delete!(fixed, value)
        else
            fixed[value] = count - 1
        end
        return nothing
    end
    Core.eval(julia_module, :(const fix_address! = $fix_address!))
    Core.eval(julia_module, :(const free_address! = $free_address!))
    Core.eval(julia_module, :(const print = $print_in_memory))
    Core.eval(julia_module, :(const println = $print_line_in_memory))
    Core.eval(julia_module, :(const ConditionError = $ConditionError))
    Core.eval(julia_module, :(using Base.ScopedValues: ScopedValue, with))
    Core.eval(julia_module, :(import Random))
    return julia_module
end
