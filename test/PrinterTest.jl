# The printer has its tests in `PrinterTest.gl`. The comparison `printer` of the folder `comparison` compares it with the parser of Julia.

load_helpers("LanguageRun", "LanguageText")

@testset "the texts of `LanguageText.gl` are those of `LanguageText.jl`" begin
    is_helper(definition) = occursin(r"^function (make_lines|make_text_of_bytes)\("m, definition)
    helpers = filter(is_helper, split_definitions(read(joinpath(@__DIR__, "Reading.gl"), String)))
    texts = define_in_julia(join([TEXT_FUNCTIONS; helpers; read(joinpath(@__DIR__, "LanguageText.gl"), String)], "\n\n"); is_interpreted = true)
    make(name) = Base.invokelatest(Base.invokelatest(getglobal, texts, name))
    programs = [:make_closure_program => CLOSURE_PROGRAM, :make_type_parameter_program => TYPE_PARAMETER_PROGRAM, :make_joined_text_program => JOINED_TEXT_PROGRAM,
                :make_tuple_program => TUPLE_PROGRAM, :make_task_program => TASK_PROGRAM, :make_named_tuple_program => NAMED_TUPLE_PROGRAM, :make_list_call_program => LIST_CALL_PROGRAM,
                :make_maintained_program => MAINTAINED_PROGRAM, :make_macro_program => MACRO_PROGRAM, :make_command_program => COMMAND_PROGRAM]
    for (name, program) in programs
        @test make(name) == program
    end
    @test symdiff(make(:make_pieces), PIECES) == []
    @test symdiff(make(:make_places), PLACES) == []
end
