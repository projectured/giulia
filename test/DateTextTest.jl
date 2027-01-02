# The texts of the days and the moments of the library: `format`, and how a program reads a text with a format, as a text and as a `DateFormat`. Stock Julia runs the same calls.

load_helpers("DateComparison")

"The functions that the bodies call. Each one gives a text, or the text of the exception."
const DATE_TEXT_FUNCTIONS = """
    function read_day(text::String, form::String)::String
        try
            if form == ""
                return string(Date(text))
            end
            return string(Date(text, form))
        catch exception
            return sprint(showerror, exception)
        end
    end

    function read_moment(text::String, form::String)::String
        try
            if form == ""
                return string(DateTime(text))
            end
            return string(DateTime(text, form))
        catch exception
            return sprint(showerror, exception)
        end
    end

    function read_day_with_form(text::String, form::String)::String
        try
            return string(Date(text, DateFormat(form)))
        catch exception
            return sprint(showerror, exception)
        end
    end

    function read_moment_with_form(text::String, form::String)::String
        try
            return string(DateTime(text, DateFormat(form)))
        catch exception
            return sprint(showerror, exception)
        end
    end
    """

const FORMATS = ["yyyy-mm-dd", "d u HH:MM", "d u", "HH:MM", "yyyy", "yyyy-mm", "yyyy-mm-ddTHH:MM:SS", "yyyymmdd", "HHMMSS", "y-m-d", "yy", "YY", "YYYYYY", "mmm", "S.s", "S.ss", "S.sss", "S.ssss", "sss", "\\d\\a\\y d", "\\\\ d", "", "é d ü",
                 "yyyy-mm-dd HH:MM", "yyyy y", "\\dd", "d\\"]
const FORMAT_MOMENTS = ["DateTime(2026, 1, 2, 3, 4, 5, 60)", "DateTime(2026, 11, 24, 23, 59, 59, 7)", "DateTime(-5, 3, 1)", "DateTime(12345, 6, 7, 0, 0, 0, 500)"]

const WRITTEN_TIMES = [[write_loop("string(format($moment, form), \" \", DateFormat(form), \" \", format($moment, DateFormat(form)))", "form", repr(FORMATS)) for moment in FORMAT_MOMENTS]; write_body("format(Date(2026, 1, 2), \"yyyy-mm-dd u d\")");
                       "a = DateFormat(\"yyyy-mm-dd\")\nb = DateFormat(SubString(\"yyyy-mm-dd HH\", 1, 10))\nc = DateFormat(\"yyyy\")\n" *
                       write_body("(a == b, a == c, isequal(a, b), hash(a) == hash(b)), a, repr(b), [format(Date(2026, m), c) for m in 1:2], Date(\"2026-11-24\", a), Dict(a => 1)[b], a isa DateFormat")]

const MOMENT_TEXTS = ["2026-10-22T07:12:00", "2026-13-22T07:12:00", "yesterday", "2026-10-22", "2026-10-22T07", "2026-10-22T", "2026-10-22T07:12:00Z", "2026-10-22T07:12:00.5", "2026-10-22T07:12:00.1234", "2026-10-22T07:12:00.1230",
                      "2026-2-3T4:5:6", "2026-002-3", "", "2026", "-2026-01-01", "+2026-01-01", "-", "20é6-01-01", "2026-10-22 07:12:00", "2026-02-29", "99999999999999999999-01-01", "2026-10-22T24:00:00", "2026-10-22T24:00:01", "２０２６"]
const TEXTS_AND_FORMATS = [[("22 Oct 2026", "d u y"), ("22 oct 2026", "d u y"), ("22 October 2026", "d u y"), ("22 é 2026", "d u y"), ("20261022", "yyyymmdd"), ("2026102", "yyyymmdd"), ("202610220", "yyyymmdd"), ("Oct22", "uuudd"), ("7:5", "H:M"),
                           ("7;5", "H:M"), ("1.5", "S.s"), ("1.05", "S.s"), ("1.0505", "S.s"), ("1.0500", "S.s"), ("10512", "SSsss"), ("day 5", "\\d\\a\\y d"), ("dau 5", "\\d\\a\\y d"), ("5é7", "déH"), ("5", "d d"), ("5 6", "d d"), ("+5-1", "y-m"),
                           ("1 2", "m m")]; [(text, "yyyy-mm-ddTHH:MM:SS") for text in MOMENT_TEXTS]; [(text, "") for text in MOMENT_TEXTS]]

const READ_TIMES = [[write_loop("string($name(text, form), \" | \", $(name)_with_form(text, form))", "(text, form)", repr(TEXTS_AND_FORMATS)) for name in ("read_moment", "read_day")]; write_body("DateTime(rstrip(\"2026-10-22T07:12:00Z\", 'Z'), \"yyyy-mm-ddTHH:MM:SS\")")]

@testset "the texts of days and moments with a format" begin
    @test compare_dates(DATE_TEXT_FUNCTIONS, [WRITTEN_TIMES; READ_TIMES]) == []
end

@testset "random days, moments and texts" begin
    @test compare_random_dates(MersenneTwister(20261224), 2000).different == 0
end
