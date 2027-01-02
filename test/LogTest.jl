# The texts that the loggers of the library write, and the levels of the log. Stock Julia runs the same calls with its own functions of `Base.CoreLogging`.

load_helpers("LibraryCalls", "LogCalls")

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

const LEVEL_BODIES = ["result = \"\"\nfor level in [$(join(LOG_LEVELS, ", "))]\n    result = string(result, level, repr(level), LogLevel(level) === level, level < Warn, level == Info, level <= Error, level.level, \";\")\nend\nreturn result";
                      "return string(sort([Warn, Debug, Error, Info]), min_enabled_level(NullLogger()), min_enabled_level(ConsoleLogger(IOBuffer(), 5)), shouldlog(NullLogger(), Error, :Main, :group, :id), catch_exceptions(NullLogger()))";
                      "handle_message(NullLogger(), Error, \"a\", :Main, :group, :id, \"file.jl\", 1)\nreturn \"\""]

@testset "the lines of a `ConsoleLogger` and of a `SimpleLogger` have the text of stock Julia" begin
    @test compare_bodies(LOG_LIBRARY, LOG_FUNCTIONS, [CONSOLE_BODIES; SIMPLE_BODIES; LEVEL_BODIES]; julia_head = LOG_IN_JULIA, forget = forget_module) == []
end
