# The printer writes a definition as a text. The reader makes the same tree and the same notes of this text, the printer then writes the same bytes, and Julia
# reads the same program. The form of each definition is in the tests of `PrinterTest.gl`.

load_helpers("LanguageComparison", "LanguageText")

@testset "the printed texts of the compiler, of the language, and of random programs" begin
    sources = [read(joinpath(CompilerInJulia.FOLDER, file * ".gl"), String) for file in CompilerInJulia.FILES]
    @test compare_printed([CLOSURE_PROGRAM; TUPLE_PROGRAM; NAMED_TUPLE_PROGRAM; TYPE_PARAMETER_PROGRAM; TASK_PROGRAM; MAINTAINED_PROGRAM; LANGUAGE_PROGRAM; sources]) ==
          (; accepted = length(sources) + 7, different = 0)
    result = compare_printed(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test result.different == 0
    @test result.accepted > 1000
    # A small round. The comparison `printer` of `run-comparisons.jl` does the large rounds, with new seeds. The texts come from the source of the
    # compiler, so each change of it gives other ones: ten seeds gave 79 to 116 accepted texts.
    result = compare_random_prints(MersenneTwister(21), 16)
    @test result.different == 0
    @test result.accepted > 50
end

@testset "the texts of `LanguageText.gl` are those of `LanguageText.jl`" begin
    is_helper(definition) = occursin(r"^function (make_lines|make_text_of_bytes)\("m, definition)
    helpers = filter(is_helper, split_definitions(read(joinpath(@__DIR__, "Reading.gl"), String)))
    texts = define_in_julia(join([TEXT_FUNCTIONS; helpers; read(joinpath(@__DIR__, "LanguageText.gl"), String)], "\n\n"); is_interpreted = true)
    make(name) = Base.invokelatest(Base.invokelatest(getglobal, texts, name))
    programs = [:make_closure_program => CLOSURE_PROGRAM, :make_type_parameter_program => TYPE_PARAMETER_PROGRAM, :make_joined_text_program => JOINED_TEXT_PROGRAM,
                :make_tuple_program => TUPLE_PROGRAM, :make_task_program => TASK_PROGRAM, :make_named_tuple_program => NAMED_TUPLE_PROGRAM,
                :make_maintained_program => MAINTAINED_PROGRAM]
    for (name, program) in programs
        @test make(name) == program
    end
    @test symdiff(make(:make_pieces), PIECES) == []
    @test symdiff(make(:make_places), PLACES) == []
end
