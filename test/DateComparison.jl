# The days and the moments of the library, `library/date.gl`, with random numbers and texts: Giulia with the library and stock Julia with its package `Dates` give the same texts, and exceptions of the same types.

using Dates: Dates

load_helpers("LibraryCalls")

const DATE_LIBRARY = CALL_LIBRARY * read_groups("clock.gl", "date.gl")
const DATE_HEAD = """
    using Dates: Dates, AbstractDateTime, AbstractTime, Date, DateFormat, DatePeriod, DateTime, Day, Hour, Millisecond, Minute, Month, Period, Second, TimePeriod, TimeType, UTC, Week, Year
    using Dates: UTD, UTM, datetime2unix, day, dayofweek, days, daysinmonth, firstdayofweek, format, hour, isleapyear, millisecond, minute, month, now, second, totaldays, unix2datetime, value, year, yearmonthday
    # `format` writes the sign of a negative year since Julia 1.14.0-rc2. An older Julia gets this method, so that each Julia gives the texts of the newest one.
    format(Date(-4), "yyyy") == "-0004" || @eval function Dates.format(io, part::Dates.DatePart{'y'}, time)
        digits = string(abs(year(time)); pad = part.width)
        print(io, year(time) < 0 ? "-" : "", last(digits, part.width))
    end
    """

"The bodies with another result than in stock Julia. `functions` are the functions that they call. Julia writes a name of a package with its module, as `Dates.Date(\"2026-11-24\")`, and Giulia has no modules. The message of an `InexactError` has another form."
compare_dates(functions, bodies) = compare_bodies(DATE_LIBRARY, functions, bodies; julia_head = DATE_HEAD, forget = text -> replace(text, "Dates." => "", r"InexactError: .*" => "InexactError"))
"A body that joins the texts of a call for each value of a list. `names` are the names of a value in the call."
write_loop(call, names, list) = "lines = String[]\nfor $names in $list\n    push!(lines, $call)\nend\nreturn join(lines, \"\\n\")"

# A call has a line for each time: the kind of the line, and its arguments with a `\1` between them. The result has a `\2` between the results of the lines.
const DATE_PROGRAM = """
    function make_period(unit::Int, count::Int)::Period
        if unit == 1
            return Year(count)
        elseif unit == 2
            return Month(count)
        elseif unit == 3
            return Week(count)
        elseif unit == 4
            return Day(count)
        elseif unit == 5
            return Hour(count)
        elseif unit == 6
            return Minute(count)
        elseif unit == 7
            return Second(count)
        end
        return Millisecond(count)
    end

    function describe_time(time::T)::String where {T<:TimeType}
        return string(time, " ", repr(time), " ", value(time), " ", yearmonthday(time), " ", dayofweek(time), " ", firstdayofweek(time), " ", days(time))
    end

    function run_time(parts::Vector{Int})::String
        kind = parts[1]
        if kind == 1
            return describe_time(Date(parts[2], parts[3], parts[4]))
        elseif kind == 2
            moment = DateTime(parts[2], parts[3], parts[4], parts[5], parts[6], parts[7], parts[8])
            return string(describe_time(moment), " ", (hour(moment), minute(moment), second(moment), millisecond(moment)), " ", datetime2unix(moment), " ", unix2datetime(datetime2unix(moment)))
        elseif kind == 3
            day = Date(UTD(parts[2]))
            period = make_period(parts[3], parts[4])
            return string(day + period, " ", day - period, " ", period + day, " ", period)
        elseif kind == 4
            moment = DateTime(UTM(parts[2]))
            period = make_period(parts[3], parts[4])
            return string(moment + period, " ", moment - period, " ", period + moment, " ", repr(period))
        end
        one = DateTime(UTM(parts[2]))
        other = DateTime(UTM(parts[3]))
        day = Date(one)
        return string(one - other, " ", day - Date(other), " ", one < other, " ", one == other, " ", day < other, " ", day == other, " ", isless(other, day), " ", hash(day) == hash(DateTime(day)))
    end

    function run_time_text(kind::String, first::String, format_text::String)::String
        if kind == "write"
            moment = DateTime(UTM(parse(Int, first)))
            return string(format(moment, format_text), " ", format(Date(moment), format_text))
        elseif kind == "write moment"
            return format(DateTime(UTM(parse(Int, first))), format_text)
        elseif kind == "write with a form"
            form = DateFormat(format_text)
            return string(form, " ", format(DateTime(UTM(parse(Int, first))), form))
        elseif kind == "read day with a form"
            return string(Date(first, DateFormat(format_text)))
        elseif kind == "read moment with a form"
            return string(DateTime(first, DateFormat(format_text)))
        elseif kind == "read day"
            if format_text == ""
                return string(Date(first))
            end
            return string(Date(first, format_text))
        elseif format_text == ""
            return string(DateTime(first))
        end
        return string(DateTime(first, format_text))
    end

    function name_exception(exception)::String
        if exception isa ArgumentError
            return "ArgumentError"
        elseif exception isa InexactError
            return "InexactError"
        end
        return "another exception"
    end

    function run_times(text::String)::String
        results = String[]
        for line in split(text, '\\x02')
            try
                push!(results, run_time(Int[parse(Int, String(part)) for part in split(line, '\\x01')]))
            catch exception
                push!(results, name_exception(exception))
            end
        end
        return join(results, "\\x02")
    end

    function run_time_texts(text::String)::String
        results = String[]
        for line in split(text, '\\x02')
            parts = split(line, '\\x01')
            try
                push!(results, run_time_text(String(parts[1]), String(parts[2]), String(parts[3])))
            catch exception
                push!(results, name_exception(exception))
            end
        end
        return join(results, "\\x02")
    end
    """

const get_date_program = OncePerProcess{CompiledProgram}(() -> compile_program(DATE_LIBRARY * "\n" * DATE_PROGRAM))
const get_date_module = OncePerProcess{Module}(() -> define_in_julia(DATE_HEAD * DATE_PROGRAM))

# The random times

const DAY_LENGTH = 86400000
"A year with days that a program has, or one far from them. Some are before 1970, before the year 1 and after the year 9999."
draw_year(random) = (choice = rand(random); choice < 0.6 ? rand(random, 1890:2110) : choice < 0.9 ? rand(random, -500:12000) : rand(random, (-4, 0, 1, 4, 100, 400, 1900, 1969, 1970, 2000, 9999, 10000)))
"The parts of a day that exists. Many are the first or the last day of a month, or the 29th of February."
function draw_day(random)
    year, month = draw_year(random), rand(random, 1:12)
    rand(random) < 0.2 && return Dates.isleapyear(year) ? (year, 2, 29) : (year, 2, 28)
    last = Dates.daysinmonth(year, month)
    return (year, month, rand(random) < 0.4 ? rand(random, (1, last)) : rand(random, 1:last))
end
draw_day_number(random) = Dates.value(Dates.Date(draw_day(random)...))
draw_moment_number(random) = DAY_LENGTH * draw_day_number(random) + (rand(random) < 0.3 ? rand(random, (0, 1, DAY_LENGTH - 1)) : rand(random, 0:DAY_LENGTH-1))
"One of the parts of a time with a wrong number in some cases."
spoil_part(random, parts) = rand(random) < 0.8 ? parts : ntuple(place -> rand(random) < 0.2 ? rand(random, (-1, 0, 13, 24, 25, 29, 30, 31, 32, 60, 1000)) : parts[place], length(parts))
draw_count(random) = rand(random) < 0.8 ? rand(random, -30:30) : rand(random, -5000:5000)

function draw_time_line(random)
    kind = rand(random, 1:5)
    kind == 1 && return (kind, spoil_part(random, draw_day(random))...)
    kind == 2 && return (kind, spoil_part(random, (draw_day(random)..., rand(random, 0:23), rand(random, 0:59), rand(random, 0:59), rand(random, 0:999)))...)
    kind == 3 && return (kind, draw_day_number(random), rand(random, 1:4), draw_count(random))
    kind == 4 && return (kind, draw_moment_number(random), rand(random, 1:8), draw_count(random))
    number = draw_moment_number(random)
    return (kind, number, rand(random) < 0.3 ? number : rand(random) < 0.5 ? DAY_LENGTH * div(number, DAY_LENGTH) : draw_moment_number(random))
end

const FORMAT_CODES = ["yyyy", "yyyy", "y", "yy", "YYYY", "mm", "mm", "m", "dd", "dd", "d", "u", "HH", "HH", "H", "MM", "MM", "M", "SS", "SS", "S", "s", "sss"]
const DAY_CODES = filter(code -> first(code) in "yYmdu", FORMAT_CODES)
const FORMAT_SIGNS = ["-", "-", ":", " ", "T", "/", ".", "", "", "é", "\\d", "\\\\", ", "]
draw_format(random, codes) = join(rand(random, codes) * rand(random, FORMAT_SIGNS) for _ in 1:rand(random, 1:6))
"The number of the formats of a round, of a day and of a moment each."
const FORMAT_COUNT = 25
const TEXT_CHARACTERS = collect("0123456789-:T .Zé+J")

"A text with one character less, more, or another one in some cases."
function spoil_text(random, text)
    (isempty(text) || rand(random) < 0.7) && return text
    characters = collect(text)
    place, choice = rand(random, eachindex(characters)), rand(random, 1:3)
    choice == 1 ? deleteat!(characters, place) : choice == 2 ? insert!(characters, place, rand(random, TEXT_CHARACTERS)) : (characters[place] = rand(random, TEXT_CHARACTERS))
    return String(characters)
end

"A line with a time and a format, or with a text. `day_formats` and `moment_formats` are the formats that it can have."
function draw_time_text_line(random, day_formats, moment_formats)
    number, choice = draw_moment_number(random), rand(random, 1:8)
    moment = Dates.DateTime(Dates.UTM(number))
    choice == 1 && return ("write", number, rand(random, day_formats))
    choice == 2 && return ("write moment", number, rand(random, moment_formats))
    choice == 3 && return (rand(random, ("read day", "read moment")), spoil_text(random, string(rand(random, Bool) ? moment : Dates.Date(moment))), "")
    choice == 6 && return ("write with a form", number, rand(random, moment_formats))
    format = rand(random, choice in (4, 7) ? day_formats : moment_formats)
    kind = (choice in (4, 7) ? "read day" : "read moment") * (choice > 5 ? " with a form" : "")
    return (kind, spoil_text(random, Dates.format(moment, format)), format)
end

"Run `count` random lines of each kind in Giulia and in stock Julia, and return the number of the lines, and of those with another result."
function compare_random_dates(random, count)
    different = 0
    # Stock Julia compiles code of its own for each format, about 50 ms, so many lines share one.
    day_formats, moment_formats = ([draw_format(random, codes) for _ in 1:FORMAT_COUNT] for codes in (DAY_CODES, FORMAT_CODES))
    for (name, draw) in ("run_times" => draw_time_line, "run_time_texts" => random -> draw_time_text_line(random, day_formats, moment_formats))
        lines = [draw(random) for _ in 1:count]
        text = join((join(line, '\x01') for line in lines), '\x02')
        answer = only(run_calls(get_date_program(), [name => text]))
        answer.outcome == Giulia.passed || error("the call of $name ends with $(answer.text)")
        date_module = get_date_module()
        # Julia writes the name of a type with its module.
        expected = split(replace(Base.invokelatest(() -> getglobal(date_module, Symbol(name))(text)), "Dates." => ""), '\x02')
        given = split(answer.text, '\x02')
        length(expected) == length(given) == count || error("a line of $name has no result")
        differences = findall(expected .!= given)
        different += length(differences)
        for place in first(differences, 5)
            println("$name of $(lines[place]) gives $(repr(given[place])) in Giulia, and $(repr(expected[place])) in Julia")
        end
    end
    return (; calls = 2 * count, different)
end
