# A fault of PCRE2 10.49, which stock Julia uses: the pattern `(abc|b\1*)` has the match "b" in the text "b", and `match` finds none. The repeat of the group can have no character, so the least length of a match is 1.
# PCRE2 computes 3 for it when it studies the pattern, and does not look at a shorter text. Without this optimization it finds the match. No other package is necessary: `julia probe/pcre-least-length.jl`.

const INFO_LEAST_LENGTH = 16                 # `PCRE2_INFO_MINLENGTH`

for source in (raw"(abc|b\1*)", raw"(abc|b\1?)", raw"(abc|b\1{0,2})", raw"(b\1*|abc)", raw"(abc|b)")
    pattern = Regex(source)
    exact_pattern = Regex(source, Base.DEFAULT_COMPILER_OPTS | Base.PCRE.NO_START_OPTIMIZE, Base.DEFAULT_MATCH_OPTS)
    least_length = Base.PCRE.info(pattern.regex, INFO_LEAST_LENGTH, UInt32)
    println(rpad(source, 16), "least length ", least_length, ", match in \"b\": ", rpad(repr(match(pattern, "b")), 26), "without the optimization: ", match(exact_pattern, "b"))
end
