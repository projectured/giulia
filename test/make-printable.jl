# Writes `runtime/Printable.h`: the code points from U+0080 on that `isprint` of Julia accepts, as ranges. Run it with the version of Julia
# that the tests compare with.

ranges = Tuple{UInt32,UInt32}[]
for code_point in 0x80:0x10ffff
    isprint(Char(code_point)) || continue
    if !isempty(ranges) && ranges[end][2] == code_point - 1
        ranges[end] = (ranges[end][1], code_point)
    else
        push!(ranges, (code_point, code_point))
    end
end
open(joinpath(dirname(@__DIR__), "runtime", "Printable.h"), "w") do file
    println(file, "// The code points from U+0080 on that Julia prints as they are in a text: ranges of the first and the last one.")
    println(file, "// `test/make-printable.jl` makes this file from `isprint` of Julia $(VERSION.major).$(VERSION.minor).")
    println(file, "static const uint32_t printable_ranges[][2] = {")
    for chunk in Iterators.partition(ranges, 6)
        println(file, "    ", join(("{0x$(string(first, base = 16)), 0x$(string(last, base = 16))}," for (first, last) in chunk), " "))
    end
    println(file, "};")
end
println(length(ranges), " ranges")
