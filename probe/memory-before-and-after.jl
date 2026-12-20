# Measures 4 and 10 of section 12 of plan/pending/the-program-gets-its-memory-back.md, in one checkout of Giulia. Run it first in a checkout
# of 27c014c, which writes the source of its compiler into the file, and then in a checkout of now, which reads it:
#
#   git worktree add --detach /var/tmp/giulia-before-memory 27c014c
#   julia --project=/var/tmp/giulia-before-memory probe/memory-before-and-after.jl /var/tmp/giulia-before-memory old-source.gl times.txt
#   julia --project=. probe/memory-before-and-after.jl . old-source.gl times.txt
#
# Measure 4 is the run of `compile_text` of SelfCompileTest.jl, with the compiler of 27c014c as the program and its source as the text, in a
# run process with the normal start. Measure 10 is `compile_compiler` of the same source. Each is the median of 7.
const ROOT, SOURCE_FILE, OUTPUT = ARGS
include(joinpath(ROOT, "test", "Setup.jl"))
foreach(name -> delete!(ENV, name), ("GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY"))
load_helpers("LanguageRun", "LanguageText")
isfile(SOURCE_FILE) || write(SOURCE_FILE, Giulia.CompilerInJulia.SOURCE)
const OLD_SOURCE = read(SOURCE_FILE, String)
const COMPILE_TEXT = """
    function compile_text(text::String)
        program = make_program()
        reading = read_definitions(text, program.names)
        bytes = UInt8[]
        for index in 1:length(reading.error_lines)
            append_number_field!(bytes, reading.error_lines[index])
            append_field!(bytes, reading.error_messages[index])
        end
        for definition in reading.definitions
            set_definition!(program, definition.slot, get_text_part(text, definition.first, definition.last))
        end
        update_program!(program)
        for definition in reading.definitions
            append_field!(bytes, get_text(program.names, definition.slot))
            if find_function_name(program, definition.slot) == 0
                append_field!(bytes, ask(program, ASK_LAYOUT, definition.slot))
            else
                append_field!(bytes, ask(program, ASK_CODE, definition.slot))
            end
        end
        return make_text(bytes)
    end
    """
program = compile_program(OLD_SOURCE * COMPILE_TEXT)
(first_result,) = run_calls(program, ["compile_text" => OLD_SOURCE]; time_limit = 300.0, memory_limit = 2^32)
first_result.outcome == Giulia.passed || error("measure 4: $(first_result.outcome) $(first(first_result.text, 300))")
run_times = map(1:7) do _
    seconds = @elapsed (result,) = run_calls(program, ["compile_text" => OLD_SOURCE]; time_limit = 300.0, memory_limit = 2^32)
    result.text == first_result.text || error("measure 4: another result")
    seconds
end
Giulia.compile_compiler(Giulia.Compiler, OLD_SOURCE)
compile_times = [@elapsed Giulia.compile_compiler(Giulia.Compiler, OLD_SOURCE) for _ in 1:7]
open(OUTPUT, "a") do file
    println(file, ROOT, ": measure 4, the run of compile_text: ", join(round.(sort(run_times); digits = 3), " "), " s, median ",
            round(sort(run_times)[4]; digits = 3), "; the hash of its result ", bytes2hex(Giulia.sha256(first_result.text))[1:16])
    println(file, ROOT, ": measure 10, compile_compiler: ", join(round.(sort(compile_times); digits = 2), " "), " s, median ",
            round(sort(compile_times)[4]; digits = 2))
end
