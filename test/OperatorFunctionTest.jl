# The functions of the library for the operators of the parser of Julia: `isoperator` and `operator_precedence`. Stock Julia runs the same calls with its own functions.

load_helpers("LibraryCalls")

const OPERATOR_LIBRARY = CALL_LIBRARY * read_groups("operator.gl")

"The names that no loop of `write_name_body` makes."
const OPERATOR_NAMES = ["", "in", "isa", ".in", "where", "a b", "= +=", "-->", "<--", "<-->", ".-->", ".<-->", ">>>=", ".>>>=", "...", "....", "+%=", ".−%=", ".⊻=", "'ᵀ", "'ᵀa", "''", "×₁a", "in₁", "isa₁", "::₁", "//=₁", "<:₁", ".<:₁",
                        "\$₁", "-->₁", ".=>₁", "..₁", "..=", "₁+", "₁", ".₁", ".", "é+", ".é"]

"""
A text with the class of each name and with whether it is an operator, for the names that a loop makes. `first` and `last` are the code points of the last character, and `starts` are the texts before it.
The parser of stock Julia needs most of the time, so the names are those near the operators, and not all characters.
"""
write_name_body(starts, first, last) = """
    result = IOBuffer()
    for start in $starts
        for code in $first:$last
            if code < 55296 || code > 57343
                name = string(start, Char(code))
                class = operator_precedence(Symbol(name))
                is_known = isoperator(name)
                if class != 0 || is_known
                    print(result, name, " ", class, is_known, ";")
                end
            end
        end
    end
    return String(take!(result))"""

const SIGNS = "!\$%&'*+-./:<=>?@\\^|~a1−₁⋆"

@testset "the operators and their classes are those of the parser of Julia" begin
    pairs = repr([[""]; [string(sign) for sign in SIGNS]; [string(first, second) for first in SIGNS for second in "'.<=>₁"]])
    bodies = [write_name_body(pairs, 33, 126); write_name_body(repr([""]), 127, 11263); write_name_body(repr([""]), 65500, 65535); write_name_body(repr([""]), 128000, 129300);
              write_name_body(repr(["."]), 8000, 9000); write_name_body(repr(["+", "=", "<:", ".<:", "..", "'"]), 8240, 8352); write_name_body(repr(["+"]), 127, 1200);
              ["return string(operator_precedence(Symbol($(repr(name)))), isoperator($(repr(name))), isoperator(Symbol($(repr(name)))), isoperator(SubString($(repr("x" * name)), 2)))" for name in OPERATOR_NAMES]]
    @test [first(string(difference), 1500) for difference in compare_bodies(OPERATOR_LIBRARY, "", bodies; julia_head = "using Base: isoperator, operator_precedence\n")] == []
end
