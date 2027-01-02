# An edit of the compiler computes only the summaries that it can change, and a fault of the machine code of the compiler is an error in Julia. The comparison
# `compiler` of the folder `comparison` compares the compiler as machine code with its source in stock Julia.

load_helpers("LanguageRun", "LanguageText")

# An update answers one layer of questions after the other.
"Check that no question of a program reads one of a later layer, and return the pairs of the kinds of a question and of its read."
function check_layers(program)
    get_kind(number) = program.questions[number].kind
    kinds = Set((question.kind, get_kind(read)) for question in program.questions for read in question.reads[1:2:end])
    @test all(((kind, read),) -> Compiler.get_layer(read) <= Compiler.get_layer(kind), kinds)
    return kinds
end

@testset "no question of a program with the whole language reads one of a later layer" begin
    program = ask_about(LANGUAGE_PROGRAM)
    for slot in list_all_methods(program), kind in (Compiler.ASK_CODE, Compiler.ASK_SUMMARY)
        get_answer(program, kind, slot)
    end
    kinds = check_layers(program)
    @test (Compiler.ASK_BODY, Compiler.ASK_CLOSURE) in kinds && (Compiler.ASK_CYCLES, Compiler.ASK_CALLS) in kinds
    # The next test needs its memory for the program of the whole compiler.
    free_program!(program)
end

@testset "an edit of a body of the compiler computes only the summaries of the methods that reach it" begin
    program = move_program!(ask_about_large(CompilerInJulia.SOURCE))
    methods = list_all_methods(program)
    ask_summaries() = foreach(slot -> get_answer(program, Compiler.ASK_SUMMARY, slot), methods)
    ask_summaries()
    "The methods that reach a method through calls, with the method itself."
    function find_reaching(target)
        callers = Dict{String,Vector{String}}()
        for slot in methods, callee in split(get_answer(program, Compiler.ASK_CALLS, slot), '\n'; keepempty = false)
            push!(get!(callers, callee, String[]), slot)
        end
        found, waiting = Set([target]), [target]
        while !isempty(waiting)
            for caller in get(callers, pop!(waiting), String[])
                caller in found || (push!(found, caller); push!(waiting, caller))
            end
        end
        return found
    end
    "Give a method another text, and return the methods whose summary the compiler computed again."
    function edit(slot, text)
        empty!(program.computed)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
        ask_summaries()
        return Set(program.names.texts[question.name] for question in program.questions[program.computed] if question.kind == Compiler.ASK_SUMMARY)
    end
    kinds = check_layers(program)
    @test (Compiler.ASK_BODY, Compiler.ASK_RESULT_TYPE) in kinds && (Compiler.ASK_CYCLES, Compiler.ASK_GROUP_CALLS) in kinds
    for slot in ("has_object(Int, Int)", "append_byte!(Vector{UInt8}, Int)")
        text = Compiler.PART_TEXTS[findfirst(==(slot), Compiler.PART_NAMES)]
        reaching = find_reaching(slot)
        @test 100 < length(reaching) < length(methods) - 100
        # The method changes the memory of the run now, so each method that reaches it can get a new summary, and no other method.
        computed = edit(slot, replace(text, r"\n    (?=\S)" => "\n    GC.gc()\n    "; count = 1))
        @test slot in computed && issubset(computed, reaching) && length(computed) > 100
        @test Compiler.read_fact_run_change(get_answer(program, Compiler.ASK_READS_ONLY, slot))
        # The first text again: each answer of the first program is known, so no summary has a new computation.
        @test isempty(edit(slot, text))
    end
end

@testset "a fault of the machine code of the compiler is an error in Julia" begin
    names = Compiler.make_names()
    count = length(names.texts)
    @test_throws ErrorException("the index 0 is outside, the number of elements is $count") Compiler.get_text(names, 0)
    @test Compiler.get_text(names, count) == names.texts[count]
    @test_throws ErrorException("a value can not hold a value of another region") Compiler.make_program().names = names
    # The text of an `error(...)` in the source of the compiler.
    message = "this version of Giulia can not read the definition `const A = 1` of the program: it is not one definition"
    @test_throws ErrorException(message) Compiler.read_source(Compiler.make_program(), "const A = 1\n\nconst B = 2")
end
