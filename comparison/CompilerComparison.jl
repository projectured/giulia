# The compiler as machine code and the source of the compiler in stock Julia give the same answers. So the compiler compiles itself without a fault.

include_comparison("PrinterComparison")

const JULIA_OUTPUT = IOBuffer()

"The compiler and the driver in stock Julia, and its open program. Each method checks its conditions."
const get_julia_compiler = OncePerProcess{Tuple{Module,Ref{Any}}}() do
    compiler = Module(:CompilerInJulia)
    Core.eval(compiler, :(const print = (values...) -> Base.print($JULIA_OUTPUT, values...)))
    # Stock Julia has no arenas, so a value there has its place as each other one.
    Core.eval(compiler, :(run_in_arena(f; search_after = 0) = f(); place_beside(owner, value) = value))
    for file in [list_compiler_files(); DRIVER_GROUP]
        path = joinpath(ROOT_FOLDER, file)
        foreach(expression -> Core.eval(compiler, add_condition_checks(expression)), Meta.parseall(read(path, String); filename = path).args)
    end
    return compiler, Ref{Any}(Base.invokelatest(() -> compiler.make_program()))
end

"Ask the compiler in stock Julia, as `ask_compiler` asks the process."
function ask_compiler_in_julia(question, texts)
    compiler, program = get_julia_compiler()
    program[] = Base.invokelatest(() -> compiler.answer_comparison_texts(program[], question, texts))
    println(JULIA_OUTPUT, "end")
    return read_answers(IOBuffer(take!(JULIA_OUTPUT)))
end

"Whether both compilers give the same answers to a question. It prints the first other one."
function has_same_answers(question, texts)
    answers, julia_answers = ask_compiler(question, texts), ask_compiler_in_julia(question, texts)
    answers == julia_answers && return true
    place = findfirst(index -> get(answers, index, nothing) != get(julia_answers, index, nothing), 1:max(length(answers), length(julia_answers)))
    println("The answers to `$question` differ at $place:\n", get(answers, place, "no answer"), "\nin stock Julia:\n", get(julia_answers, place, "no answer"), '\n')
    return false
end

"""
Whether both compilers read, print and check a program in the same way, and make the same layout of each type and the same text for LLVM of each function. The reader
can refuse the text.
"""
function compiles_equally(text)
    is_equal = has_same_answers("trees", [text]) && has_same_answers("program", [text])
    slots = first.(split.(ask_compiler("program", [text]), '\n'))
    slots == [""] && return is_equal
    questions = ["$(endswith(slot, ')') ? Compiler.ASK_CODE : Compiler.ASK_LAYOUT) $slot" for slot in slots]
    return is_equal && all(question -> has_same_answers(question, [text]), ("definitions", "slots", "notes", "prints")) && has_same_answers("answers", questions)
end

"The source of the compiler, the program of the language, and a text with errors."
function compare_chosen_compilers()
    @test has_same_answers("names", String[])
    @test compiles_equally(join((read(joinpath(ROOT_FOLDER, file), String) for file in list_compiler_files()), '\n'))
    @test compiles_equally(LANGUAGE_PROGRAM)
    @test compiles_equally("struct A\nx::\nend\nfunction f()\n return 1 +\nend\nfunction g()\nreturn h()\nend")
end

"Compare both compilers for `count` random programs of the language, and their readers for a hundred times as many random changes of the definitions of the compiler."
function compare_compilers(random, count)
    different = Base.count(_ -> !compiles_equally(TEXT_FUNCTIONS * first(make_language_program(random))), 1:count)
    definitions = read_compiler_definitions()
    changed = [mutate(random, split_tokens(rand(random, definitions)); extra_tokens = JULIA_TOKENS) for _ in 1:100count]
    return (; programs = count, texts = 100count, different = different + !has_same_answers("trees", changed))
end
