# The compiler accepts its own source. Its own machine code then compiles this source too, and gives the same as Julia, which runs the
# source itself. The first test uses the run process, so a fault of the machine code ends only this process.

load_helpers("LanguageRun", "LanguageText")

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
        for index in 1:length(reading.definitions)
            set_definition!(program, reading.definitions[index].slot, get_read_definition_text(reading, index))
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
    program = compile_program(CompilerInJulia.SOURCE * COMPILE_TEXT)
    @test find_errors(program.questions) == []
    # The last text has errors.
    texts = [CompilerInJulia.SOURCE, LANGUAGE_PROGRAM, "struct A\nx::\nend\nfunction f()\n return 1 +\nend\nfunction g()\nreturn h()\nend"]
    julia_module = Core.eval(CompilerInJulia, Expr(:toplevel, Meta.parse(COMPILE_TEXT), :(compile_text)))
    results = run_calls(program, ["compile_text" => text for text in texts]; memory_limit = 2^32)
    @test [result.outcome for result in results] == fill(Giulia.passed, 3)
    @test [result.text for result in results] == [Base.invokelatest(julia_module, text) for text in texts]
end

# The package has the machine code that the compiler gave when Julia ran its source. The compiler runs with this code everywhere in the
# tests, so they are tests of this code.
@testset "the result of the compiler compiles the compiler to the same bytes" begin
    expected, result = Compiler.CODE, Giulia.compile_compiler(Compiler, CompilerInJulia.SOURCE)
    @test result.slots == expected.slots
    @test [slot for (slot, one, other) in zip(expected.slots, expected.blocks, result.blocks) if one != other] == []
    @test result.callers == expected.callers
end

@testset "a fault of the machine code of the compiler is an error in Julia" begin
    names = Compiler.make_names()
    count = length(names.texts)
    @test_throws ErrorException("the index 0 is outside, the number of elements is $count") Compiler.get_text(names, 0)
    @test Compiler.get_text(names, count) == names.texts[count]
    @test_throws ErrorException("a value can not hold a value of another region") Compiler.make_program().names = names
end
