# The days and the moments of the library, which Julia has in the package `Dates`: how to make, read, write, compare and move them. Stock Julia runs the same calls.

load_helpers("DateComparison")

"""
The functions that the bodies call. Each one gives a text, or the text of the exception. A body calls them for many values, because a function of its own for each value makes a large program.
"""
const DATE_FUNCTIONS = """
    function describe_time(t::T)::String where {T<:TimeType}
        return string(t, " ", repr(t), " ", (value(t), days(t), year(t), month(t), day(t), yearmonthday(t), dayofweek(t)), " ", firstdayofweek(t), " ", Date(t), " ", DateTime(t), " ", t isa AbstractDateTime)
    end

    function describe_moment(t::DateTime)::String
        return string(describe_time(t), " ", (hour(t), minute(t), second(t), millisecond(t), datetime2unix(t), t == Date(t)))
    end

    function describe_new_day(year::Int, month::Int, day::Int)::String
        try
            return describe_time(Date(year, month, day))
        catch exception
            return sprint(showerror, exception)
        end
    end

    function describe_new_moment(parts::Vector{Int})::String
        try
            return describe_moment(DateTime(parts[1], parts[2], parts[3], parts[4], parts[5], parts[6], parts[7]))
        catch exception
            return sprint(showerror, exception)
        end
    end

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

    function compare_periods(one::Period, periods::Vector{Period})::String
        results = String[]
        for other in periods
            try
                push!(results, string(one == other, " ", isequal(one, other) == (hash(one) == hash(other)), " ", one < other))
            catch exception
                push!(results, string("throws ", one == other))
            end
        end
        return join(results, ", ")
    end
    """
"The bodies with another result than in stock Julia. Julia writes a name of a package with its module, as `Dates.Date(\"2026-11-24\")`, and Giulia has no modules. The message of an `InexactError` has another form."
compare_dates(bodies) = compare_bodies(DATE_LIBRARY, DATE_FUNCTIONS, bodies; julia_head = DATE_HEAD, forget = text -> replace(text, "Dates." => "", r"InexactError: .*" => "InexactError"))
"A body that joins the texts of a call for each value of a list. `names` are the names of a value in the call."
write_loop(call, names, list) = "lines = String[]\nfor $names in $list\n    push!(lines, $call)\nend\nreturn join(lines, \"\\n\")"

# The first and the last days of a year, the 29th of February with and without a leap day, days before 1970, before the year 1 and after the year 9999, and days that do not exist.
const DAYS = [(1970, 1, 1), (2026, 11, 24), (2024, 2, 29), (2000, 2, 29), (1969, 12, 31), (1, 1, 1), (0, 12, 31), (0, 2, 29), (-5, 3, 1), (12345, 6, 7), (2026, 2, 29), (1900, 2, 29), (2026, 13, 1), (2026, 0, 1), (2026, 4, 31), (2026, 4, 0)]
const MOMENTS = [[2026, 1, 1, 0, 0, 0, 0], [2026, 1, 31, 23, 59, 59, 999], [2026, 11, 24, 24, 0, 0, 0], [2026, 12, 31, 24, 0, 0, 0], [2026, 11, 24, 24, 1, 0, 0], [2026, 1, 1, 25, 0, 0, 0], [2026, 1, 1, -1, 0, 0, 0], [2026, 1, 1, 0, 60, 0, 0],
                 [2026, 1, 1, 0, 0, 60, 0], [2026, 1, 1, 0, 0, 0, 1000], [1969, 12, 31, 23, 59, 59, 999], [0, 1, 1, 0, 0, 0, 1], [2026, 2, 30, 7, 0, 0, 0]]

const NEW_TIMES = [write_loop("describe_new_day(y, m, d)", "(y, m, d)", DAYS); write_loop("describe_new_moment(parts)", "parts", MOMENTS);
                   write_body.(["Date(2026), Date(2026, 7), DateTime(2026), DateTime(2026, 7, 3, 4)", "(isleapyear(1900), isleapyear(2000), isleapyear(2024), isleapyear(2026), isleapyear(-4))", "[daysinmonth(2026, m) for m in 1:12]",
                                "daysinmonth(2024, 2)", "totaldays(2026, 11, 24)", "Date(UTD(-1)), DateTime(UTM(-1)), Date(UTD(2.0)), UTM(5)", "Date(UTD(0.5))", "convert(DateTime, Date(2026)), convert(Date, DateTime(2026, 1, 1, 5))"])]

# Days from the year -300 to the year 4000 with a step that meets each day of the month, and moments on them. The sum of the letters shows each other text.
const MANY_DAYS = """
    sum = 0
    for number in -110000:29:1461000
        day = Date(UTD(number))
        (y, m, d) = yearmonthday(day)
        moment = DateTime(UTM(86400000 * number + 3599001 * mod(number, 24)))
        if Date(y, m, d) != day || Date(string(day)) != day || value(DateTime(day)) != 86400000 * number || DateTime(string(moment)) != moment
            return string(day)
        end
        parts = string((y, m, d, dayofweek(day), hour(moment), minute(moment), second(moment), millisecond(moment)))
        moved = string(day + Month(mod(number, 50) - 25), moment - Year(mod(number, 7)), day + Week(3), moment + Hour(number))
        for letter in string(parts, moved)
            sum = mod(31 * sum + Int(letter), 1000000007)
        end
    end
    return string(sum)
    """

const MOVED_DAYS = "[Date(2026, 1, 31), Date(2024, 2, 29), Date(2026, 12, 31), Date(1969, 3, 30), Date(0, 1, 31)]"
const DAY_PERIODS = ["Year(1)", "Year(-1)", "Year(4)", "Month(1)", "Month(-1)", "Month(13)", "Month(-25)", "Month(0)", "Week(1)", "Week(-6)", "Day(1)", "Day(-400)"]
const CLOCK_PERIODS = ["Hour(25)", "Minute(-1)", "Second(86401)", "Millisecond(-1)"]
# `Week(typemax(Int))` has no count of days. A count of months and one of days have no order, and Julia throws another exception there.
const COMPARED_PERIODS = "Period[Year(1), Year(0), Month(12), Month(-1), Week(1), Week(0), Day(7), Hour(168), Minute(1), Second(60), Millisecond(60000), Millisecond(60001)]"
const MOVES = [[write_loop("string(day + $period, \" \", day - $period, \" \", $period + day)", "day", MOVED_DAYS) for period in DAY_PERIODS];
               [write_loop("string(DateTime(day) + $period, \" \", DateTime(day) + Millisecond(3723004) - $period, \" \", $period + DateTime(day))", "day", MOVED_DAYS) for period in [DAY_PERIODS; CLOCK_PERIODS]];
               write_body.(["Date(2026, 3, 1) - Date(2024, 2, 29)", "DateTime(2026) - DateTime(2025, 12, 31, 23)", "(Month(3), value(Hour(5)), Second(2.0), Day(3) isa DatePeriod, Hour(3) isa TimePeriod)", "Second(2.5)",
                            "[(string(period), repr(period)) for period in $COMPARED_PERIODS]", "Week(1) == Day(7), Year(1) > Month(11), Hour(1) < Minute(61), length(unique(Period[Week(1), Day(7), Hour(1)]))"]);
               write_loop("compare_periods(one, $COMPARED_PERIODS)", "one", COMPARED_PERIODS)]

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

const COMPARED_TIMES = ["a = Date(2026, 11, 24)\nb = Date(1950, 1, 2)\nc = DateTime(2026, 11, 24)\ne = DateTime(2026, 11, 24, 0, 0, 0, 1)\n" * write_body(call) for call in (
    "(a == b, a == c, c == a, a == e, a != b, isequal(a, c), hash(a) == hash(c), a === Date(2026, 11, 24))", "(a < b, b < a, a < c, a < e, e > a, a <= c, isless(b, e))", "[string(x) for x in sort([a, b])], [string(x) for x in sort([e, c])]",
    "Union{Date,DateTime}[a, e]", "Any[a, e, Day(1)]", "[repr(x) for x in [c, e]]", "length(Dict(a => 1, b => 2, Date(2026, 11, 24) => 3)), Dict(a => 1)[Date(2026, 11, 24)]",
    "(a isa Union{Date,DateTime}, Date <: TimeType, DateTime <: TimeType, a isa AbstractTime)", "(a, c, nothing)", "a in [b, a], findfirst(==(a), [b, a]), length(unique([a, b, a]))")]
const SECONDS_SINCE_1970 = [write_body.("unix2datetime($seconds)" for seconds in ("0", "1782475200", "-1", "1782475200.9999", "-0.5", "-1.0005", "1.0e9", "NaN", "Inf"));
                            write_body.("datetime2unix(DateTime($call))" for call in ("1970", "2026, 6, 26, 12, 0, 0, 5", "1969, 12, 31, 23, 59, 59, 999"))]

@testset "days, moments, periods and their texts" begin
    @test compare_dates([NEW_TIMES; MANY_DAYS; MOVES; WRITTEN_TIMES; READ_TIMES; COMPARED_TIMES; SECONDS_SINCE_1970]) == []
end

# The library has methods for each period and for each day, such as `print(io::IO, period::P) where {P<:Period}`. A value of another type goes to the other methods of the same functions, also when only the
# run knows its type. A `Val` has no type for such a `P`.
const OTHER_VALUES = "Any[Val(2), Val(:dark), Val(true), Day(1), Date(2026), DateTime(2026), 3, \"a\", nothing]"
const MIXED_CALLS = [write_loop(call, "one", OTHER_VALUES) for call in ("string(one)", "repr(one)", "string(hash(one) == hash(one))", "string([one == other for other in $OTHER_VALUES])", "string([isequal(one, other) for other in $OTHER_VALUES])")]

@testset "values that are no days and no periods, in the functions that the library has for them" begin
    @test compare_dates(MIXED_CALLS) == []
end

# `format` and `value` are common names. A program with functions of its own with these names calls its own ones, and the functions of the library stay beside them.
const OWN_FUNCTIONS = """
    struct Box
        value::Int
    end

    function format(x::Int)::String
        return "own"
    end

    function value(box::Box)::Int
        return box.value
    end
    """
"The bodies with another result than in Julia, and their results in Giulia."
const OTHER_RESULTS = ["return string(Year(1) < Day(1))" => "throws ArgumentError: a count of months and a count of days have no order: `1 year` and `1 day`",
                       "return string(Week(typemax(Int)) == Day(1))" => "throws OverflowError: the period `9223372036854775807 weeks` is too long for a comparison with `1 day`",
                       (body => "throws ArgumentError: the library has no code `E` for a time; use y, Y, m, u, d, H, M, S or s, or write `\\E` for the letter" for body in ("return format(Date(2026), \"E d\")", "return string(Date(\"Monday\", \"E\"))"))...,
                       "return format(Date(2026), DateFormat(\"E d\"))" => "throws ArgumentError: the library has no code `E` for a time; use y, Y, m, u, d, H, M, S or s, or write `\\E` for the letter",
                       "return format(Date(2026), \"HH\")" => "throws ArgumentError: a `Date` has no value for the code `H` of a time; use a `DateTime`",
                       # Julia leaves out the type of the array here.
                       "return string([Date(2026)], \" \", [Hour(3)])" => "Date[Date(\"2026-01-01\")] Hour[Hour(3)]",
                       "return string(format(5), \" \", value(Box(7)), \" \", format(Date(2026, 1, 2), \"yyyy-mm-dd\"), \" \", value(Day(3)))" => "own 7 2026-01-02 3"]

@testset "the results that differ from Julia, a program with its own `format` and `value`, and the clock" begin
    program = compile_program(DATE_LIBRARY * "\n" * OWN_FUNCTIONS * write_runs([map(first, OTHER_RESULTS); "return string(now(UTC))"; "return string(now())"]))
    run_body(place) = only(run_calls(program, ["run_$place" => ""])).text
    @test [run_body(place) for place in eachindex(OTHER_RESULTS)] == map(last, OTHER_RESULTS)
    for (place, get_now) in enumerate((() -> Dates.now(Dates.UTC), Dates.now))
        earliest = get_now()
        moment = Dates.DateTime(run_body(length(OTHER_RESULTS) + place))
        @test earliest - Dates.Second(1) <= moment <= get_now() + Dates.Second(1)
    end
end

@testset "random days, moments and texts" begin
    @test compare_random_dates(MersenneTwister(20261224), 2000).different == 0
end
