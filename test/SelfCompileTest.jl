# The compiler accepts its own source. Its own machine code then compiles this source too, and gives the same as Julia, which runs the
# source itself. The first test uses the run process, so a fault of the machine code ends only this process.

load_helpers("LanguageRun", "LanguageText", "NewServerUse")

"""
Compile a program with the machine code that the build of the server made. A function of the compiler has the same text for LLVM there when its slots have the
numbers of the server, so only the other functions need LLVM. Return the program, and how many blocks came from the server.
"""
function compile_with_server_blocks(text)
    build = dirname(get_server_program())
    slot_numbers = Dict{String,Int}(slot => parse(Int, number) for (number, slot) in split.(readlines(joinpath(build, "slots")), ' '; limit = 2))
    # A new slot gets the number after the count of the slots, so each number up to the last one of the server needs a slot.
    foreach(number -> slot_numbers["no slot $number"] = number, setdiff(1:maximum(values(slot_numbers)), values(slot_numbers)))
    server_count = 0
    program = compile_program(text, slot_numbers) do llvm_text
        path = joinpath(build, "blocks", bytes2hex(Giulia.sha256(llvm_text)))
        isfile(path) || return make_stored_block(llvm_text)
        server_count += 1
        # The build keeps the code alone. The last two bytes are a table of the calls that has no rows in its two parts.
        code = read(path)
        return [reinterpret(UInt8, [length(code)]); code; 0x00; 0x00]
    end
    return program, server_count
end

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

# An update answers one layer of questions after the other.
"Check that no question of a program reads one of a later layer, and return the pairs of the kinds of a question and of its read."
function check_layers(program)
    get_kind(number) = program.questions[number].kind
    kinds = Set((question.kind, get_kind(read)) for question in program.questions for read in question.reads[1:2:end])
    @test all(((kind, read),) -> Compiler.get_layer(read) <= Compiler.get_layer(kind), kinds)
    return kinds
end

# The program with the machine code of the whole compiler. The first test frees its memory.
const COMPILER_PROGRAM, SERVER_COUNT = compile_with_server_blocks(CompilerInJulia.SOURCE * COMPILE_TEXT)

@testset "the compiler compiles itself" begin
    @test find_errors(COMPILER_PROGRAM.questions) == []
    # The functions that differ are those that reach the store, which only the server has.
    @test SERVER_COUNT > 0.8 * length(COMPILER_PROGRAM.offsets)
    # The last text has errors.
    texts = [CompilerInJulia.SOURCE, LANGUAGE_PROGRAM, "struct A\nx::\nend\nfunction f()\n return 1 +\nend\nfunction g()\nreturn h()\nend"]
    julia_module = Core.eval(CompilerInJulia, Expr(:toplevel, Meta.parse(COMPILE_TEXT), :(compile_text)))
    results = run_calls(COMPILER_PROGRAM, ["compile_text" => text for text in texts]; memory_limit = 2^32)
    @test [result.outcome for result in results] == fill(Giulia.passed, 3)
    @test [result.text for result in results] == [Base.invokelatest(julia_module, text) for text in texts]
    check_layers(COMPILER_PROGRAM.questions)
    # The next test makes a program of its own, because the summaries and the edits need another gigabyte, and one program for all of this goes over the limit of a test file.
    free_program!(COMPILER_PROGRAM.questions)
end

@testset "an edit of a body of the compiler computes only the summaries of the methods that reach it" begin
    program = ask_about(CompilerInJulia.SOURCE)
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
end
