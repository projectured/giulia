# A fault of Julia 1.14.0-beta2.37: the process ends with "Unreachable reached" and the signal 4. Julia 1.12.7 prints `1`.
#
#   julia --startup-file=no probe/read-a-computed-name.jl
#
# The function makes a tuple with a name that is an argument, and reads the part by this name. `getfield(tuple, :x)` in place of `tuple.x` has the same fault.
# A read by place, `tuple[1]`, has none, and also `NamedTuple{(:x,)}((1,)).x` with the name in the text has none.
#
# The same fault ended a test process for `for name in (:x, :y, :z)` over a tuple of symbols, so `test/ComputedNamesTest.jl` takes an array of symbols there.

read_part(name) = NamedTuple{(name,)}((1,)).x

println(VERSION, " ", read_part(:x))
