# `strftime` and `TmStruct` of the library, which Julia has in the module `Base.Libc`: a time as a text in the time zone of the machine. Stock Julia runs the same calls in the same zones.

load_helpers("LibraryCalls")

const CLOCK_FORMATS = ["%H:%M:%S", "%Y-%m-%d %H:%M", "%d %b", "%A %B %j %Z %z %%", "%c", "é %x €", "", "%Y"^40]
# The start of the count, a day in the summer, the last second of a year, a time before the start, the two hours at each end of the summer time of the year 2026, and a time after the year 2286.
const CLOCK_TIMES = ["0", "1782475200", "1767225599.9", "-1.5", "1774746000", "1774749600.0", "1792890000", "1792893600", "1.0e10"]
const CLOCK_CALLS = [["strftime($(repr(format)), $time)" for format in CLOCK_FORMATS for time in CLOCK_TIMES];
                     ["strftime(0)", "strftime(\"%H\", NaN)", "TmStruct(0).hour, TmStruct(1782475200).mday", "strftime(\"%H:%M\", TmStruct(1782475200.5))"]]

@testset "a time as a text in the zone $zone" for zone in ("UTC", "Europe/Budapest", "America/New_York")
    withenv("TZ" => zone) do
        @ccall tzset()::Cvoid
        @test compare_bodies(CALL_LIBRARY * read_groups("clock.gl"), "", write_body.(CLOCK_CALLS); julia_head = "using Base.Libc: strftime, TmStruct\n") == []
    end
end

# A test keeps its result only when nothing outside of the program changes it. The time zone is outside of the program, so the calls of the C library here have no mark that they are pure.
@testset "no call of the C library for a time is pure" begin
    text = read_library_group("clock.gl")
    @test [name[1] for name in eachmatch(r"ccall\(\(:(\w+), LIBC\)", text)] == ["localtime_r", "setlocale", "wcsftime"]
    @test !contains(text, "_is_pure")
end
