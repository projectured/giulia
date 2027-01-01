# The comparison of a symbol in the text, such as `:size`, with a symbol that only the run knows. Its code compares the bytes of the name, as
# `write_name_comparison!` of `LlvmOperation.gl` writes it. Each program runs in Giulia and in stock Julia, and both give the same text.

load_helpers("SimpleForms")

"The written symbols, of 1 to 17 bytes. Some are the start of another one, and some have the first 8 bytes of another one."
const WRITTEN_NAMES = ["a", "ab", "abcdefg", "abcdefh", "abcdefgh", "abcdefgi", "abcdefghi", "abcdefghj", "abcdefghabcdefgh", "abcdefghabcdefgi", "abcdefghabcdefghi"]
"The texts of the symbols that only the run knows: also an empty one, and some with a space, with a sign that no one sees or with characters of more bytes."
const RUN_NAMES = [WRITTEN_NAMES; ["", "b", "é", "abcdef", "abcdefé", "ééééé", "😀😀", "abcdefghabcdefghij", "a b", "é\x01"]]
"Each comparison of a written symbol with each other symbol."
const NAME_BODIES = ["""
    for text in [$(join(repr.(RUN_NAMES), ", "))]
        name = Symbol(text)
        all = string(all, name == :$word, :$word == name, name === :$word, :$word === name, name != :$word, :$word !== name, " ")
    end""" for word in WRITTEN_NAMES]

"The text for LLVM of a function whose result is a condition about the symbol `name`."
function read_condition_code(condition)
    program = ask_about("function is_named(name::Symbol)\n    return $condition\nend")
    return Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, "is_named(Symbol)")).text
end

@testset "a comparison with a symbol in the text gives the result of stock Julia" begin
    @test find_wrong_forms(NAME_BODIES) == []
end

@testset "the code asks the run process for a symbol only when a long name has the same start and the same size" begin
    @test !contains(read_condition_code("name === :size || :abcdefgh == name || name != :width || :end !== name"), "@make_symbol(")
    @test contains(read_condition_code("name === :abcdefghi"), r"long_name\d+:\n[^:]*@make_symbol\(")
end
