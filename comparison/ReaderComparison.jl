# The reader of the compiler against the parser of Julia: both accept the same texts, and give the same trees. And two methods have one slot exactly when Julia finds
# that the types of their arguments are equal.

foreach(load_test_definitions, ("RandomMacro", "RandomOperation", "RandomProgram", "SlotComparison"))
load_test_definitions("Example", "EXAMPLE")
load_test_definitions("RandomEdit", "EXTRA_TOKENS", "split_tokens", "mutate")
load_test_definitions("LanguageText", "split_definitions", "CLOSURE_PROGRAM", "TYPE_PARAMETER_PROGRAM", "MAINTAINED_PROGRAM", "MACRO_PROGRAM", "JOINED_TEXT_PROGRAM", "TUPLE_PROGRAM", "TASK_PROGRAM", "NAMED_TUPLE_PROGRAM", "LIST_CALL_PROGRAM", "COMMAND_PROGRAM", "PIECES", "PLACES", "LITERAL_PARTS", "REFUSED_LITERAL_PARTS", "LITERAL_FLAGS", "LITERAL_PLACES", "make_literal_text")
load_test_definitions("RuleTexts")
load_test_definitions("JuliaReader", "JuliaReader", "describe_definitions", "has_value_mark", "has_short_method_in_code", "HAS_SHORT_METHODS", "describe_trees", "describe_node", "describe_listed_type", "is_run_type", "has_run_type", "describe_run_part", "describe_asked_type", "describe_closure_block", "describe_last_statement", "describe_choice", "find_only_block", "describe_path", "describe_float")
load_test_definitions("LanguageComparison", "LANGUAGE_RULES", "FORM_RULES", "STRICTER_TEXTS", "CONDITION_IN_VALUE", "CONDITION_WITHOUT_LEVEL", "DECLARATION_WITH_SEMICOLON", "TEXT_BEFORE_FIELD", "COLON_BEFORE_COMMENT", "NAME_BEHIND_QUOTED_OPERATOR", "VALUE_ENDS_BEFORE_NAME", "HIDDEN_QUESTION", "OPERATOR_IN_TEXT", "OPERATOR_BEHIND_END", "EMPTY_BLOCK", "CALLED_SYMBOL", "ENCLOSED_DEFINITION", "ENCLOSED_DEFINITION_TEXT",
                       "split_kinds", "has_misread_method", "find_messages", "CALL_BEHIND_QUOTED_OPERATOR", "ends_with_quoted_operator", "POINTS_WITH_GAP", "LETTER_WITH_NEW_LINE", "TILDE_BEHIND_VALUE", "LIST_BESIDE_TILDE", "is_stricter", "JULIA_TOKENS", "compare_random_texts", "describe_reading", "read_text", "BREAK_TOKENS", "QUOTES",
                      "NAME_STARTS", "find_wrong_lines", "find_comment_words", "has_same_description", "LANGUAGE_MACROS", "list_function_forms", "add_function_forms!", "find_printer_fault", "compare_printed")

"The files of the compiler, in the order of its groups."
list_compiler_files() = filter(startswith("compiler/"), readlines(joinpath(ROOT_FOLDER, "test", "groups")))

"The text of each definition of the compiler."
const read_compiler_definitions = OncePerProcess{Vector{String}}(() -> ask_compiler("definitions", [read(joinpath(ROOT_FOLDER, file), String) for file in list_compiler_files()]))

"""
Read texts with the compiler and with the parser of Julia. Return how many texts both accept with equal trees, both reject, only the compiler rejects because of a rule
of the language, and how many differ. A text that the parser of Julia reads in a wrong way counts in none of them.
"""
function compare_readers(texts)
    texts = collect(String, texts)
    accepted = rejected = stricter = misread = different = 0
    for (text, answer) in zip(texts, ask_compiler("trees", texts))
        trees = Compiler.read_trees(answer)
        messages = trees === nothing ? last(Compiler.read_errors(answer)) : String[]
        expected = JuliaReader.describe_definitions(text)
        result = trees === nothing ? nothing : describe_trees(Compiler.NAMES, trees, expected)
        if result !== nothing && expected != result && any(has_run_type, trees)
            # The compiler knows the variables, so it knows that the braces of the type can hold each value.
            expected = JuliaReader.describe_definitions(text; has_run_braces = true)
            result = describe_trees(Compiler.NAMES, trees, expected)
        end
        if expected === nothing && result === nothing
            rejected += 1
        elseif expected !== nothing && (expected == result || result !== nothing && occursin(HIDDEN_QUESTION, text))
            accepted += 1
        elseif expected !== nothing && result === nothing && is_stricter(text, messages)
            stricter += 1
        elseif result !== nothing && (has_misread_method(text) || occursin(OPERATOR_IN_TEXT, text))
            misread += 1
        else
            different += 1
            println("The readers differ:\n$text\nthe parser of Julia: $expected\nthe compiler: $result\n$(join(messages, '\n'))\n")
        end
    end
    accepted + rejected + stricter + misread + different == length(texts) || error("the compiler gave no answer for a text")
    return (; accepted, rejected, stricter, different)
end

find_slot(signature) = only(ask_compiler("slots", ["function $signature\n return 1\nend"]))

function compare_chosen_readers()
    load_test_definitions("ReaderComparisonTest", "the reader agrees with the parser of Julia")
    load_test_definitions("RandomReaderTest", "two methods with type parameters have one slot when their types are equal in Julia")
    return nothing
end
