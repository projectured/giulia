# `max` and `min` of an `Int` and a signaling NaN give the number in stock Julia, on a processor with AVX-512. The text of `max` in Julia says that a NaN wins, and two floats give NaN.
#
# The cause is LLVM. When one value of `llvm.maximum` can never be a NaN, as an `Int` that became a float, its machine code looks at the other one with `vfpclasssd` and the mask 3, which finds
# only a quiet NaN. The mask 131 would find both kinds. This program gives 17.0 four times with Julia 1.12.7, 1.14.0-beta2.37 and 1.14.0-rc1. With the same text for LLVM, the versions 20, 21, 23.0
# and 23.1.4 are wrong at level 2 for `skylake-avx512`, `icelake-server`, `sapphirerapids`, `znver4` and `znver5`, and right for `x86-64`, `haswell`, `znver2` and `znver3`.
#
#   julia --startup-file=no probe/max-of-a-signaling-nan.jl
@noinline ask(test, a, b) = test(a, b)
const SIGNALING = reinterpret(Float64, 0x7ff0000000000001)
for test in (max, min)
    println(test, " of an Int and a signaling NaN: ", ask(test, 17, SIGNALING), " and ", ask(test, SIGNALING, 17), "; of two floats: ", ask(test, 17.0, SIGNALING), "; with a quiet NaN: ", ask(test, 17, NaN))
end
