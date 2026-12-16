# The compiler accepts its own source. Its own machine code then compiles this source too, and gives the same as Julia, which runs the
# source itself.

const COMPILER_SOURCE = join((read(joinpath(NewCompiler.FOLDER, file * ".jl"), String) for file in NewCompiler.FILES), "\n")

# Compiles a whole program. The result holds the errors, and the text for LLVM of each function.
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

@testset "the compiler compiles itself" begin
    program = compile_program(COMPILER_SOURCE * COMPILE_TEXT)
    @test find_errors(program.questions) == []
    # The last text has errors.
    texts = [COMPILER_SOURCE, LANGUAGE_PROGRAM, "struct A\nx::\nend\nfunction f()\n return 1 +\nend\nfunction g()\nreturn h()\nend"]
    julia_module = Core.eval(NewCompiler, Expr(:toplevel, Meta.parse(COMPILE_TEXT), :(compile_text)))
    results = run_calls(program, ["compile_text" => text for text in texts]; memory_limit = 2^32)
    @test [result.outcome for result in results] == fill(Giulia.passed, 3)
    @test [result.text for result in results] == [Base.invokelatest(julia_module, text) for text in texts]
end
