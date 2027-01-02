# The days and the moments of the library, which Julia has in the package `Dates`: how to make, compare and move them. Stock Julia runs the same calls. `DateTextTest` has the texts with a format.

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

const COMPARED_TIMES = ["a = Date(2026, 11, 24)\nb = Date(1950, 1, 2)\nc = DateTime(2026, 11, 24)\ne = DateTime(2026, 11, 24, 0, 0, 0, 1)\n" * write_body(call) for call in (
    "(a == b, a == c, c == a, a == e, a != b, isequal(a, c), hash(a) == hash(c), a === Date(2026, 11, 24))", "(a < b, b < a, a < c, a < e, e > a, a <= c, isless(b, e))", "[string(x) for x in sort([a, b])], [string(x) for x in sort([e, c])]",
    "Union{Date,DateTime}[a, e]", "Any[a, e, Day(1)]", "[repr(x) for x in [c, e]]", "length(Dict(a => 1, b => 2, Date(2026, 11, 24) => 3)), Dict(a => 1)[Date(2026, 11, 24)]",
    "(a isa Union{Date,DateTime}, Date <: TimeType, DateTime <: TimeType, a isa AbstractTime)", "(a, c, nothing)", "a in [b, a], findfirst(==(a), [b, a]), length(unique([a, b, a]))")]
const SECONDS_SINCE_1970 = [write_body.("unix2datetime($seconds)" for seconds in ("0", "1782475200", "-1", "1782475200.9999", "-0.5", "-1.0005", "1.0e9", "NaN", "Inf"));
                            write_body.("datetime2unix(DateTime($call))" for call in ("1970", "2026, 6, 26, 12, 0, 0, 5", "1969, 12, 31, 23, 59, 59, 999"))]

@testset "days, moments and periods" begin
    @test compare_dates(DATE_FUNCTIONS, [NEW_TIMES; MANY_DAYS; MOVES; COMPARED_TIMES; SECONDS_SINCE_1970]) == []
end

# The library has methods for each period and for each day, such as `print(io::IO, period::P) where {P<:Period}`. A value of another type goes to the other methods of the same functions, also when only the
# run knows its type. A `Val` has no type for such a `P`.
const OTHER_VALUES = "Any[Val(2), Val(:dark), Val(true), Day(1), Date(2026), DateTime(2026), 3, \"a\", nothing]"
const MIXED_CALLS = [write_loop(call, "one", OTHER_VALUES) for call in ("string(one)", "repr(one)", "string(hash(one) == hash(one))", "string([one == other for other in $OTHER_VALUES])", "string([isequal(one, other) for other in $OTHER_VALUES])")]

@testset "values that are no days and no periods, in the functions that the library has for them" begin
    @test compare_dates(DATE_FUNCTIONS, MIXED_CALLS) == []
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
