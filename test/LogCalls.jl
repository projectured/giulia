# The library, the functions and the levels that the tests of the log use, and what stock Julia needs for the same calls.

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

# Julia writes the module before the name of a type that `Base` does not export.
forget_module(text) = replace(text, "Base.CoreLogging." => "")
