# The sets of restrictions that the assistant wrote for 50 methods of the compiler, and what the facts say about them: the probe of step 1 of the plan
# plan/pending/a-function-keeps-a-set-of-restrictions.md. It measures the assumption that an agent knows which set is enough for a method.
#
# The 50 methods are a sample of the 1,241 methods of the compiler program: `randperm(Xoshiro(20261222), 1241)[1:50]` over the methods in the order
# of the files of `src/CompilerInJulia.jl`, at the commit 6cd621e. The list below names them, so the sample does not depend on the generator.
#
# The assistant wrote each set from the comment above the method, its name and its arguments, without its body and without a fact, and committed the
# sets before the comparison. It used one rule for `reads_only`: a name without `!` changes no argument, as the naming rules say.

const N, E, X, R = "no_outside_effect", "ends", "exact_types", "reads_only"

"The file, the slot and the set of each method."
const SETS = [
    ("WholeText", "is_covered(WholeEdit, Int)",                              [N, E, X, R]),
    ("Checker", "check_result!(FunctionChecker, Node)",                    [N, E, X]),
    ("Question", "make_program()",                                          [N, E, X, R]),
    ("CFunction", "is_c_slot(TextTable, Int)",                               [N, E, X, R]),
    ("Subtype", "remove_type(Program, Int, Int)",                          [N, E, X, R]),
    ("LlvmText", "write_request_code(FunctionChecker, RequestLayout)",      [N, E, X, R]),
    ("Selection", "make_selected_name(TextTable, Int, Vector{Int})",         [N, E, X, R]),
    ("Summary", "compute_fact(Program, Int, Int)",                         [N, E, X, R]),
    ("Query", "add_lines_with!(FoundTexts, Int, String, String)",        [N, E, X]),
    ("Layout", "read_name_field!(TextReader, Program)",                   [N, E, X]),
    ("Checker", "leave_scope!(FunctionChecker, Int)",                      [N, E, X]),
    ("NoStore", "has_answer_text(Program, Int)",                           [N, E, X, R]),
    ("LlvmText", "write_range_loop!(LlvmWriter, Node)",                     [N, E, X]),
    ("Token", "is_name_start(Int)",                                      [N, E, X, R]),
    ("Reader", "read_notes!(Reading, Vector{Token})",                     [N, E, X]),
    ("Keyword", "find_made_method(Program, Int)",                          [N, E, X, R]),
    ("Printer", "end_line!(Printer)",                                      [N, E, X]),
    ("LlvmText", "use_helper!(LlvmWriter, Int)",                            [N, E, X]),
    ("LlvmText", "get_type_number!(LlvmWriter, Int)",                       [N, E, X]),
    ("Token", "skip_quoted!(Lexer)",                                     [N, E, X]),
    ("Checker", "add_winner_warning!(FunctionChecker, Node, Int, String)", [N, E, X]),
    ("NoStore", "find_input(Program, Int, Int)",                           [N, E, X, R]),
    ("Reader", "check_variable_name!(Reading, Int, Int)",                 [N, E, X]),
    ("Checker", "find_new_type!(FunctionChecker, Node)",                   [N, E, X]),
    ("Node", "is_endless(Node)",                                        [N, E, X, R]),
    ("Summary", "read_fact_run_change(String)",                            [N, E, X, R]),
    ("Parser", "get_letter_size(String, Int, Int)",                       [N, E, X, R]),
    ("Summary", "add_value_bits!(FactSolution, Int, Int)",                 [N, E, X]),
    ("Checker", "add_scope_name!(FunctionChecker, Int, Int)",              [N, E, X]),
    ("Question", "compute_answer!(Program, Int)",                           [N, E, X]),
    ("CodeText", "add_caller!(ModuleWriter, Int)",                          [N, E, X]),
    ("SavedText", "print_group(BoundProgram, Int, Vector{Int}, Bool)",       [N, E, X, R]),
    ("Keyword", "get_body_slot(TextTable, Int, Vector{Node})",             [N, E, X, R]),
    ("Text", "append_text!(Vector{UInt8}, String)",                     [N, E, X]),
    ("Parser", "is_block_start(Parser)",                                  [N, E, X, R]),
    ("Type", "is_basic_type(Int)",                                      [N, E, X, R]),
    ("Edit", "has_short_number(String)",                                [N, E, X, R]),
    ("Thing", "name_new_thing!(BoundProgram, Int, Int)",                 [N, E, X]),
    ("CFunction", "check_c_argument!(FunctionChecker, Node, Int)",           [N, E, X]),
    ("Parser", "parse_prefix!(Parser)",                                   [N, E, X]),
    ("CFunction", "write_c_function(Program, Int)",                          [N, E, X, R]),
    ("TextTable", "make_text_table()",                                       [N, E, X, R]),
    ("LlvmText", "write_writes_end!(LlvmWriter)",                           [N, E, X]),
    ("Parser", "read_quoted_text!(String, Int, Int, Vector{UInt8})",      [N, E, X]),
    ("Printer", "print_call!(Printer, Node, Int)",                         [N, E, X]),
    ("Parser", "is_block_end(Token)",                                     [N, E, X, R]),
    ("Question", "get_question!(Program, Int, Int)",                        [N, E, X]),
    ("LlvmText", "has_data(FunctionChecker, Int)",                          [N, E, X, R]),
    ("Reader", "check_loop!(PathReader, Node, Vector{Bool})",             [N, E, X]),
    ("Summary", "has_outside_effect(Summary)",                             [N, E, X, R]),
]
