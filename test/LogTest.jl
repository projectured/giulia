# The log of the library: the texts of a `ConsoleLogger`, the loggers of a program, and the global logger. Stock Julia runs the same calls with its own functions of `Base.CoreLogging`.

load_helpers("LibraryCalls")

const LOG_LIBRARY = CALL_LIBRARY * read_groups("exception.gl", "file.gl", "path.gl", "environment.gl", "codeunits.gl", "write.gl", "task.gl", "stream.gl", "standard.gl", "log.gl")

# A line of the log is a macro in Julia, and `@logmsg` does there what `log_message` does here. Julia has no `LOG_PLACE`: its process has the place of the global logger, so the start of a program gives it the first logger again.
const LOG_IN_JULIA = """
    import Base.CoreLogging: min_enabled_level, shouldlog, catch_exceptions, handle_message
    using Base.CoreLogging: AbstractLogger, ConsoleLogger, SimpleLogger, NullLogger, LogLevel, BelowMinLevel, Debug, Info, Warn, Error, AboveMaxLevel, global_logger, with_logger, current_logger, @logmsg
    using Base.ScopedValues: ScopedValue, with
    const LOG_PLACE = ScopedValue(0)
    make_log_place() = (global_logger(ConsoleLogger(stderr, Info)); 1)
    const RECORD = Ref{Any}()
    function log_message(make_record, level, _module, group, id, file, line)
        @logmsg level (RECORD[] = make_record())[1] _module=_module _group=group _id=id _file=file _line=line RECORD[][2]...
        return nothing
    end
    """

const LOG_FUNCTIONS = """
    struct NoLabel <: Exception
        name::String
    end
    function Base.showerror(io::IO, exception::NoLabel)
        print(io, "there is no label ", exception.name)
    end
    function open_value(value)::Any
        return value
    end
    function describe_log(work::Function)::String
        kept = String[]
        computed = Int[]
        buffer = IOBuffer()
        with(LOG_PLACE => make_log_place()) do
            first = global_logger(ConsoleLogger(buffer))
            global_logger(KeepingLogger(kept, global_logger()))
            work(kept, computed, buffer)
            global_logger(first)
        end
        return string(kept, computed, String(take!(buffer)))
    end
    # The logger of ProjecturEd: it keeps each line, and gives it to the logger from before.
    struct KeepingLogger <: AbstractLogger
        kept::Vector{String}
        previous::AbstractLogger
    end
    function min_enabled_level(logger::KeepingLogger)::LogLevel
        return min_enabled_level(logger.previous)
    end
    function shouldlog(logger::KeepingLogger, level, _module, group, id)::Bool
        return shouldlog(logger.previous, level, _module, group, id)
    end
    function catch_exceptions(logger::KeepingLogger)::Bool
        return catch_exceptions(logger.previous)
    end
    function handle_message(logger::KeepingLogger, level, message, _module, group, id, file, line; values...)
        push!(logger.kept, string(level, " ", message, " ", length(values)))
        handle_message(logger.previous, level, message, _module, group, id, file, line; values...)
    end
    # Takes the lines of one group, and lets an exception out.
    struct GroupLogger <: AbstractLogger
        group::Symbol
        kept::Vector{String}
    end
    function min_enabled_level(logger::GroupLogger)::LogLevel
        return BelowMinLevel
    end
    function shouldlog(logger::GroupLogger, level, _module, group, id)::Bool
        return level >= Info && group === logger.group
    end
    function catch_exceptions(logger::GroupLogger)::Bool
        return false
    end
    function handle_message(logger::GroupLogger, level, message, _module, group, id, file, line; values...)
        push!(logger.kept, string(level, " ", _module, " ", group, " ", id, " ", file, " ", line, " ", message, " ", (; values...)))
    end
    function log_count(level, count::Int)
        log_message(level, :Main, :counts, :count_1, "count.jl", 7) do
            return ("the count is \$count", (; count = count, half = count / 2))
        end
    end
    function log_two_times(count::Int)
        log_message(Warn, :Main, :counts, :count_2, "count.jl", 8) do
            return ("only two times", (; count = count, maxlog = 2))
        end
    end
    # A line whose code counts how often the program computes it.
    function log_computed(level, computed::Vector{Int})
        log_message(level, :Main, :counts, :count_3, "count.jl", 9) do
            push!(computed, 1)
            return (string("computed ", length(computed)), (;))
        end
    end
    function log_failure(items::Vector{Int})
        log_message(Warn, :Main, :counts, :count_4, "count.jl", 10) do
            return (string("the item is ", items[9]), (;))
        end
    end
    """

const LOG_LEVELS = ["BelowMinLevel", "LogLevel(-1500)", "Debug", "LogLevel(-1)", "Info", "LogLevel(5)", "Warn", "Error", "LogLevel(2500)", "AboveMaxLevel"]
const LOG_VALUES = ["1", "1.5", "\"text\"", "\"two\\nlines\"", ":name", "nothing", "true", "(1, \"a\")", "(a = 1,)", "1 => 2", "1:3", "Int", "NoLabel(\"x\")", "ErrorException(\"two\\nlines\")", "(NoLabel(\"x\"), Any[])", "KeyError(:a)", "UInt8(3)"]
"The body that writes lines with one logger and gives their text."
write_console_body(lines) = "buffer = IOBuffer()\nlogger = ConsoleLogger(buffer, BelowMinLevel)\n$lines\nreturn String(take!(buffer))"
const LOG_PLACES = ["nothing, :group, :id, \"file.jl\", 12", ":Main, :group, :id, nothing, nothing", ":Main, :group, :id, \"file.jl\", nothing", "nothing, nothing, nothing, nothing, nothing"]
const LOG_MESSAGES = ["\"\"", "\"one\\ntwo\"", "\"one\\n\"", "\"\\n\"", "\"one\\n\\ntwo\\n\\n\"", "5", ":name", "nothing", "\"aé€\""]

const CONSOLE_BODIES = [
    write_console_body("for level in [$(join(LOG_LEVELS, ", "))]\n    handle_message(logger, level, \"a message\", :Main, :group, :id, \"file.jl\", 12)\n    handle_message(logger, level, \"a message\", :Main, :group, :id, \"file.jl\", 12; count = 1)\nend");
    write_console_body(join(("handle_message(logger, Warn, \"a\", $place)" for place in LOG_PLACES), "\n"));
    write_console_body("for level in [Info, Error]\n" * join(("    handle_message(logger, level, $message, :Main, :group, :id, \"file.jl\", 12)\n" for message in LOG_MESSAGES)) * "end");
    [write_console_body("handle_message(logger, Warn, \"a\", :Main, :group, :id, \"file.jl\", 12; first = $value, second = open_value($value))") for value in LOG_VALUES];
    # The place of a line fits behind the text, or needs one column more.
    """
    buffer = IOBuffer()
    for column in [0, 25, 26, 27, 28, 29, 30, 31, 60, 200]
        logger = ConsoleLogger(buffer; right_justify = column)
        for level in [Info, Warn]
            for message in ["a", "one\\ntwo"]
                handle_message(logger, level, message, :Main, :group, :id, "file.jl", 12)
                handle_message(logger, level, message, :Main, :group, :id, "file.jl", 12; count = 1)
            end
        end
    end
    return String(take!(buffer))"""]

# A `SimpleLogger` writes each value as `print` does, and shows the place of each line. An exception in the code of a line leaves the call.
const SIMPLE_BODIES = [
    replace(CONSOLE_BODIES[1], "ConsoleLogger" => "SimpleLogger");
    replace(CONSOLE_BODIES[2], "ConsoleLogger" => "SimpleLogger");
    replace(CONSOLE_BODIES[3], "ConsoleLogger" => "SimpleLogger");
    replace(write_console_body(join(("handle_message(logger, Warn, \"a\", :Main, :group, :id, \"file.jl\", 12; first = $value)" for value in LOG_VALUES if value != "(NoLabel(\"x\"), Any[])"), "\n")), "ConsoleLogger" => "SimpleLogger");
    """
    buffer = IOBuffer()
    with_logger(SimpleLogger(buffer)) do
        log_two_times(1)
        log_two_times(2)
        log_two_times(3)
        log_count(Debug, 4)
        try
            log_failure([1])
        catch exception
            println(buffer, sprint(showerror, exception))
        end
        log_count(Info, 5)
    end
    return string(min_enabled_level(SimpleLogger()), min_enabled_level(SimpleLogger(5)), min_enabled_level(SimpleLogger(devnull, Error)), String(take!(buffer)))"""]

"The body that runs calls with a logger that keeps the lines, as the global one, and gives the kept lines and the written ones."
write_program_body(calls) = "return describe_log() do kept, computed, buffer\n    $(replace(calls, "\n" => "\n    "))\n    return nothing\nend"

const PROGRAM_BODIES = write_program_body.([
    ["log_count($level, 3)" for level in LOG_LEVELS if level != "AboveMaxLevel"];
    "log_two_times(1)\nlog_two_times(2)\nlog_two_times(3)\nlog_count(Warn, 4)";
    ["log_computed($level, computed)\nlog_computed(Error, computed)" for level in ("Debug", "Info")];
    # A `with_logger` stands before the global logger, also for a task that starts in it, and the global logger can change in it.
    "with_logger(NullLogger()) do\n    log_computed(Error, computed)\n    push!(kept, string(typeof(current_logger()), typeof(global_logger())))\nend\nlog_count(Warn, 1)";
    "with_logger(ConsoleLogger(buffer, Error)) do\n    log_count(Warn, 1)\n    log_count(Error, 2)\n    wait(@async log_count(Error, 3))\n    global_logger(NullLogger())\n    log_count(Error, 4)\nend\nlog_count(Error, 5)";
    "wait(@async log_count(Warn, 1))";
    "only = GroupLogger(:counts, kept)\nwith_logger(only) do\n    log_count(Info, 1)\n    log_count(LogLevel(-1), 2)\nend\nwith_logger(GroupLogger(:others, kept)) do\n    log_count(Info, 3)\nend";
    # An exception in the code of a line becomes a line, or leaves the call when the logger says so. The next lines work again.
    "with_logger(GroupLogger(:counts, kept)) do\n    try\n        log_failure([1])\n    catch exception\n        push!(kept, sprint(showerror, exception))\n    end\n    log_count(Info, 1)\nend"])

const LEVEL_BODIES = ["result = \"\"\nfor level in [$(join(LOG_LEVELS, ", "))]\n    result = string(result, level, repr(level), LogLevel(level) === level, level < Warn, level == Info, level <= Error, level.level, \";\")\nend\nreturn result";
                      "return string(sort([Warn, Debug, Error, Info]), min_enabled_level(NullLogger()), min_enabled_level(ConsoleLogger(IOBuffer(), 5)), shouldlog(NullLogger(), Error, :Main, :group, :id), catch_exceptions(NullLogger()))";
                      "handle_message(NullLogger(), Error, \"a\", :Main, :group, :id, \"file.jl\", 1)\nreturn \"\""]

# Julia writes the module before the name of a type that `Base` does not export.
forget_module(text) = replace(text, "Base.CoreLogging." => "")

@testset "the lines of a `ConsoleLogger` and of a `SimpleLogger` have the text of stock Julia" begin
    @test compare_bodies(LOG_LIBRARY, LOG_FUNCTIONS, [CONSOLE_BODIES; SIMPLE_BODIES; LEVEL_BODIES]; julia_head = LOG_IN_JULIA, forget = forget_module) == []
end

@testset "a program changes the global logger and the logger of a call, and makes its own loggers" begin
    @test compare_bodies(LOG_LIBRARY, LOG_FUNCTIONS, PROGRAM_BODIES; julia_head = LOG_IN_JULIA, forget = forget_module) == []
end

@testset "an exception in the code of a line becomes a line of the log" begin
    program = compile_program(LOG_LIBRARY * LOG_FUNCTIONS * write_runs([write_program_body("log_failure([1])\nlog_count(Warn, 1)")]))
    text = only(run_calls(program, ["run_1" => ""])).text
    @test startswith(text, "[\"Error Exception while generating log record in module Main at count.jl:10 1\", \"Warn the count is 1 2\"]")
    @test contains(text, "BoundsError: attempt to access 1-element Vector{Int64} at index [9]")
end

@testset "a run has its own global logger, and a program without a place for it can not change it" begin
    program = compile_program(LOG_LIBRARY * LOG_FUNCTIONS * write_runs([
        write_program_body("push!(kept, string(typeof(global_logger())))\nlog_two_times(1)\nlog_two_times(1)\nlog_two_times(1)"),
        "return string(typeof(global_logger()), min_enabled_level(global_logger()), typeof(current_logger()))",
        "global_logger(NullLogger())\nreturn \"\"",
        "buffer = IOBuffer()\nwith_logger(ConsoleLogger(buffer)) do\n    log_two_times(1)\nend\nreturn String(take!(buffer))"]))
    texts = [result.text for result in run_calls(program, ["run_$index" => "" for index in (1, 1, 2, 3, 4)])]
    @test texts[1] == texts[2] && startswith(texts[1], "[\"KeepingLogger\", \"Warn only two times 2\", \"Warn only two times 2\"]")
    @test texts[3] == "ConsoleLoggerInfoConsoleLogger"
    @test texts[4] == "throws this program has no place for a global logger; give it one at the start, with `with(LOG_PLACE => make_log_place()) do`"
    @test texts[5] == "┌ Warning: only two times\n│   count = 1\n└ @ Main count.jl:8\n"
end
