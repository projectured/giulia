# The loggers of a program: the global logger, the logger of a call, and own loggers. Stock Julia runs the same calls with its own functions of `Base.CoreLogging`.

load_helpers("LanguageRun", "LibraryCalls", "LogCalls")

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
