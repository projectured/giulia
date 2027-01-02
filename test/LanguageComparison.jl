# The random comparisons of the language: the reader with the parser of Julia, the printer with the reader, and the results of a program with
# those of stock Julia.

load_helpers("CallDepths", "Example", "JuliaReader", "KeptObjects", "LanguageRun", "LanguageText", "RandomEdit", "RandomLanguageProgram", "RandomMacro", "RandomProgram")

# The new reader knows more rules than the syntax. These are parts of the messages of these rules.
const LANGUAGE_RULES = r"^a name can not be in quotes; the number of a thing stands behind its name$|has the type `Union\{\}`, and no value has this type|in the braces of a type that only the run knows|`typeof` of a variable|is a value in braces, as in|a type parameter, and `typeof|before it has a value|so that it does not hide an exception|give the variable another name|can never run|two times|the function has (no|another) label|stands in no block that gives a value|starts with a jump into it|no jump leaves a `try`|a `finally` block has no `@label`|ends without|is a variable here|needs (a|one|two|\d) value|no loop is around|gives no value|no definition|nothing uses this value|can not be a name|Julia uses it|is a (type|function|value) of the language|there are two|number of values|C takes and gives|is the address of a value of C|empties the array|a local function|is a method of it, so it has the name|stands only at the start of the body|a name that no argument and no variable has|is a type parameter|can not be a type parameter|can name only the type parameters before it|can not be a limit|is no abstract type|nothing stands in braces behind|`Val` takes|without a value, or `Val|needs an argument that takes only structs|takes no method of a program here|names a struct of the program|of a struct with type parameters is not|write `object\[index\]` for|write `Vector\{T\}\(undef|a method of `Base|a whole number in the braces of a type is from"
# It also rejects some forms on purpose: a name with other letters than those of ASCII, a text or a character with other signs after `\\`, a
# symbol that is no `:name`, `const` before a new line, a name in parentheses after `for`, a bracket after the head of a construct in the same
# line, and a value right after a number or a text, which Julia reads as a product. A closure stands in no condition.
# A command has no pipe, no file, no folder of the user, no new line in a word and no byte that nobody sees. The variable of a `catch` stands in no parentheses.
# Before the `[` of a list from a rule stands a type and no call, as in `typeof(x)[y for y in z]`.
# A condition has one value and its level, and a declaration has the name of a fact and its values. `a:b:<(c)` is an error as `a:<(c)`, though Julia
# accepts it with its old parser after an error in the new one.
const FORM_RULES = r"only a type can stand before the `\[` of a list|write a keyword of a call as|as a number from 0 to 100, as in|write the code of a macro call as|write `@label name` as|write `@goto name` with|no shell reads a command|the text of a pattern holds no byte 0|is missing after the `catch`|write a closure after an operator in parentheses|(in|of|before a backtick in) a command|a command (has|can)|write a space between|when another letter, a digit|of a range in parentheses|holds no value: write|for the sign, or|outside of the text|write each argument as|write a function (as|inside)|an argument of a closure|hold no closure|hold no call with a dot|hold no `@isdefined`|takes no keyword|write the value before `\.\.\.` in parentheses|can change a variable of the list, and only the last one|no operator takes a list with|a name holds only the letters|a text has the form|a character has the form|a symbol has the form|write a loop (as|in a loop)|write a constant as|write a struct as|write each type in the braces here|missing before this bracket|missing after this text|write `\*` between|has one condition, and|the level of a condition is|is missing after the level|the values of a fact stand in parentheses|a fact without a value has no parentheses|without a name stands before|a function with a name is a statement|an element can get a value|each part of a tuple goes to|write `with\(|gives \w+ two values|write a scoped value as|write a task as|can not stand in an index|stand only between two values|the name of a field is no keyword|a text stands only above|right before a method|stands only right before a `for`|only at an argument of a method|write each field as|whole number of up to 64 bits as|each part of a tuple with names has a name|write `(Task|schedule|sleep|errormonitor|Base\.(Condition|isempty|_wait2))\(|takes no value|a method of the call of a value|write a method of a function|write what each value of a struct keeps as|with a list is not in the language|with a list, such as|write a list in a tuple with a|a part that repeats is the last one|a value is missing before `\.\.\.`|takes each other value of a call|with keywords from a value is not in the language|give its other keywords to a call|write a list of names behind|missing before this `\$`|write the call of a macro as|Julia gives a macro the values around|are the last part of the call of a macro|start another value of the macro|a `quote` in a `quote`|write a value in a `quote` as|in the line of the `\.` or of the `::` before it|holds no value of the macro|Julia reads a text above a statement|write the whole name as one value of the `quote`|Julia gives this `\$` to a `quote`|write a macro as|a macro can not have the name|write `test \\? value : other` with a space|write an assignment that gives its value here as|assigns no variable, and|makes no variable; write|makes a new variable of a function|a `local` is a statement, so|hold no block and no|the test of a `while` holds|a definition in the call of a macro is one of the program|write the restrictions of a method as"
# `in` and `isa` are no names, a keyword is no type, a name after a `.` has no `:` and stands after one new line at most, a product
# has its `*`, `!` and the `-` of one value stand in the line of the value, `!` stands before no list, no line in an array or a struct and no first field starts with an operator, no value follows an `end` directly,
# the parser of Julia loses the `@` of `@name...`, `x+=>` is no sum of `x` and the operator `=>`, an operator stands before no closure with a list in two parentheses, and `==` stands between its values, not before them, as Julia allows after another operator. `...` has no space in it. No name of a macro starts with a digit: Julia reads `@4(a, b)` as `4 * (a, b)`.
const STRICTER_TEXTS = r"@\d|\.\s+\.\.|\.\.\s+\.|(\b|\d)(in|isa)\b|@\w+\.\.\.|::(\s|#[^\n]*\n)*(baremodule|begin|break|const|continue|do|export|for|function|global|if|import|let|local|macro|module|quote|return|struct|try|using|while)\b|\.\s*(:|\n\s*\n)|([)\]}]|true|false)[\w(]|!\s*\n|[,(\[]\s*[-+]\s*\n|!\(.*,\s*\)|\bend\(|[-+!]\(\(.*,.*\)\)\s*->|\n\s*[-+*/÷%∘<>=!&|^$:~\\]|\n\s*\.\.|\bstruct\s+\w+(\{[^\n]*\})?(\s*<:\s*[\w.]+(\{[^\n]*\})?)?\s*(=>|[-+*/÷%∘~!&|^$:])|([-+*/÷%&|^]|<<|>>)=>|[-+*/÷%∘&|^]==\(|[\"']\(.*\) do\b|@\(|(^|\n)\(\s*@\w"
# A condition or a declaration is a statement of its own, so nothing follows it in its last line.
const CONDITION_IN_VALUE = r"\b(requires|provides|declares)(\(.*\)|(\(([^()]|(?3))*\)))[^\n;#]*[^\s;#)]"
# In Julia, an `if`, a `try` or a `let` at the start of a statement can be the first value of an operation, as in `if a … end + 1`. In the language, the statement ends there.
const OPERATOR_BEHIND_END = r"\bend[ \t\r]*[^\s;#)\]}]"
# The parser of Julia reads `(;;)` as a block without a statement. In the language, a block in parentheses has a last value.
const EMPTY_BLOCK = r"\(\s*;\s*;"
# After the comma of a condition stands its level.
const CONDITION_WITHOUT_LEVEL = r"\b(requires|provides)\(.*,\s*\)"
# A `,` stands between two facts of a `declares` and between two values of a fact, and Julia also takes a `;`.
const DECLARATION_WITH_SEMICOLON = r"\bdeclares\((?:[^();]|(\((?:[^()]|(?1))*\)))*(?:;|\((?:[^();]|(?1))*;)"

# In a struct of a macro call, the text about a field stands in a line of its own.
const TEXT_BEFORE_FIELD = r"\"[ \t\r]+(#=.*?=#[ \t\r]*)?[\w\"]"

# The parser of Julia takes `a === :` at the end of a line only when a comment or the end of the text stands there. In the language, a value follows the `:`, or a `)`, a `]`, a `,` or a `;`.
const COLON_BEFORE_COMMENT = r":[ \t\r]*(#|$)"

# Behind `!` or `-`, Julia reads a quoted operator and the name after it as a product: `!:.size` is `(!:.) * size`. In the language, a product has its `*`, so the value ends before the name.
# Behind `if`, `elseif` or `while`, the quoted operator is the condition in Julia, and the name starts the block, as in `if:!is_empty(x)`.
const NAME_BEHIND_QUOTED_OPERATOR = r"([!-]|\b(if|elseif|while)\b)\s*:(\.\.?|[-+*/÷%∘<>=!&|^~]+)(?=[\p{L}_])"
const VALUE_ENDS_BEFORE_NAME = r"^(a new line or `;` is missing between two statements|(`,` or )?`\)` is missing|`:[^\w\s]+[\p{L}_].*`: this is not in the language)$"s
# In `if found && :!g(found)`, Julia ends the condition behind the quoted operator, and `g(found)` is the first statement of the block. In the language, a new line or a `;` ends a condition.
const CALL_BEHIND_QUOTED_OPERATOR = r"^`(:(?:\.\.?|[-+*/÷%∘<>=!&|^~]+)[\p{L}_][\w!]*\().*`: this is not in the language$"s

# Julia reads the points of `parts.. .` as one `...`, also with a new line or a comment between them. In the language, `...` has no gap.
const POINTS_WITH_GAP = r"\.(\s|#=.*?=#|#[^\n]*\n)+\.\.|\.\.(\s|#=.*?=#|#[^\n]*\n)+\."s
# In Julia, a new line between two `'` is a letter. In the language, a letter ends in its line, and this one is written `'\n'`.
const LETTER_WITH_NEW_LINE = "'\n'"

# A variable can have the name of a question, and a call of it then calls this variable. The parser of Julia does not know the variables, so its tree has
# the question.
const HIDDEN_QUESTION = r"\b(hasmethod|invoke)\b(?!\()"

# In a text or a command, `$in` and `$(in)` have one tree in Julia, and so have `$isa` and `$(isa)`. The language refuses only the first one of each two, so the
# tree does not say what the reader must do.
const OPERATOR_IN_TEXT = r"\$\([\s(]*(in|isa)[\s)]*\)"

"""
Whether a text has the head of a function that the parser of Julia reads in a wrong way. It looks a fixed number of tokens ahead, so its reading changes with the new lines before the first `)`.
A line with only a comment has such a new line too. With the third one, it reads a method such as `function (limit::AtLeast)(value::Int)` as a function without a name. With two of them behind one argument, as in
`function (x #= c =#` and a `)` in the next line, it takes a `(` at the start of a later line for the arguments of a method, and it refuses `(a, b) = x` there.
"""
function has_misread_method(text)
    kinds = [kind for (_, kind) in split_kinds(text) if !(kind in ("Whitespace", "Comment"))]
    return any(findall(==("function"), kinds)) do start
        get(kinds, start + 1, "") == "(" || return false
        depth, has_one_argument = 0, true
        for place in start+1:length(kinds)
            depth += (kinds[place] == "(") - (kinds[place] == ")")
            has_one_argument &= depth != 1 || !(kinds[place] in (",", ";"))
            depth == 0 || continue
            lines = place - 1 - something(findprev(!=("NewlineWs"), kinds, place - 1), 0)
            next = findnext(!=("NewlineWs"), kinds, place + 1)
            return next !== nothing && kinds[next] == "(" && (next == place + 1 ? lines >= 3 : lines == 2 && has_one_argument)
        end
        return false
    end
end

# Julia reads the call of a symbol such as `:for(x)` or `:+(x)`. Behind the `:`, the language has only a name.
const CALLED_SYMBOL = r"^`:[^\w\s(]+\(|^`:(baremodule|begin|break|const|continue|do|else|elseif|export|finally|catch|for|function|global|if|import|let|local|macro|module|quote|return|struct|try|using|while)\("

# The tree of Julia does not show the parentheses around a definition such as `(area(box) = 1)`, which the language does not have.
const ENCLOSED_DEFINITION = r"^`\(.*the top level holds only"s
# Some of these definitions get another message, because their first word is no value.
const ENCLOSED_DEFINITION_TEXT = r"\((\s|#[^\n]*\n)*(const|mutable\s+struct|(abstract|primitive)\s+type)\b"

"Whether each message is about a quoted operator at the end of a condition, with a call behind it in the same line."
function ends_with_quoted_operator(text, messages)
    calls = [match(CALL_BEHIND_QUOTED_OPERATOR, message) for message in messages]
    return !isempty(calls) && all(call -> call !== nothing && any(line -> occursin(r"\b(if|elseif|while)\b", first(split(line, call[1]))) && occursin(call[1], line), split(text, '\n')), calls)
end

# In `a ~ items...`, the tree of Julia is that of `~(a, items...)`, which the language has. The language refuses a `~` between two values.
const TILDE_BEHIND_VALUE = r"^`.*~.*`: this is not in the language$|^(`,` or )?`\)` is missing$"s
const LIST_BESIDE_TILDE = r"\.\.\.\s*~|[\w\])}\"'] *~[^\n]*\.\.\."

is_stricter(text, messages) = occursin(STRICTER_TEXTS, text) || any(message -> occursin(LANGUAGE_RULES, message) || occursin(FORM_RULES, message), messages) ||
                              any(message -> occursin(CALLED_SYMBOL, message) && endswith(message, "this is not in the language"), messages) ||
                              occursin(LIST_BESIDE_TILDE, text) && any(message -> occursin(TILDE_BEHIND_VALUE, message), messages) ||
                              any(message -> occursin(ENCLOSED_DEFINITION, message), messages) || occursin(ENCLOSED_DEFINITION_TEXT, text) ||
                              (occursin(CONDITION_IN_VALUE, text) || occursin(OPERATOR_BEHIND_END, text)) && any(contains("is missing between two statements"), messages) ||
                              occursin(OPERATOR_BEHIND_END, text) && any(==("`,` or `)` is missing"), messages) ||
                              occursin(COLON_BEFORE_COMMENT, text) && any(==("a value is missing before `:`"), messages) ||
                              occursin(EMPTY_BLOCK, text) && any(contains("a value is missing before `;`"), messages) ||
                              occursin(CONDITION_WITHOUT_LEVEL, text) && any(contains("a value is missing before `)`"), messages) ||
                              occursin(DECLARATION_WITH_SEMICOLON, text) && any(contains("a `declares`"), messages) ||
                              occursin(TEXT_BEFORE_FIELD, text) && any(contains("is missing between two statements"), messages) ||
                              occursin(NAME_BEHIND_QUOTED_OPERATOR, text) && any(contains(VALUE_ENDS_BEFORE_NAME), messages) ||
                              occursin(POINTS_WITH_GAP, text) && any(contains(r"^(a value is missing before `\.\.?`|the name of a field is missing after `\.`)$"), messages) ||
                              occursin(LETTER_WITH_NEW_LINE, text) && any(contains("this letter in quotes has no end"), messages) ||
                              ends_with_quoted_operator(text, messages)
find_messages(text) = Compiler.read_definitions(text, Compiler.make_names()).error_messages

"""
Read texts with the new reader and with the parser of Julia. Return how many texts both accept with equal trees, both reject, only the
new reader rejects because of a rule of the language, and how many differ. A text that the parser of Julia reads in a wrong way counts in none of them.
"""
function compare_readers(texts)
    accepted = rejected = stricter = different = 0
    for text in texts
        expected = JuliaReader.describe_definitions(text)
        result = try
            describe_definitions(text, expected)
        catch exception
            exception isa ErrorException || rethrow()
            different += 1
            println("The new reader fails: $(exception.msg)\n$text\n")
            continue
        end
        if result !== nothing && expected != result && any(definition -> has_run_type(definition.tree), Compiler.read_definitions(text, Compiler.make_names()).definitions)
            # The new reader knows the variables, so it knows that the braces of the type can hold each value.
            expected = JuliaReader.describe_definitions(text; has_run_braces = true)
        end
        if expected === nothing && result === nothing
            rejected += 1
        elseif expected !== nothing && result !== nothing && (expected == result || occursin(HIDDEN_QUESTION, text))
            accepted += 1
        elseif expected !== nothing && result === nothing && is_stricter(text, find_messages(text))
            stricter += 1
        elseif result === nothing || !has_misread_method(text) && !occursin(OPERATOR_IN_TEXT, text)
            different += 1
            println("The readers differ:\n$text\nthe parser of Julia: $expected\nthe new reader: $result\n$(join(find_messages(text), '\n'))\n")
        end
    end
    return (; accepted, rejected, stricter, different)
end

# Tokens from the whole syntax of Julia.
const JULIA_TOKENS = [
    EXTRA_TOKENS; "[ ] { } ; : && || ! -> => \" ' 0x1 1.5 2_0 1__2 007 # #= =# for while begin do in isa where @m \$ ? += ... .. .+ -- % / ^ <= != === mutable" |> split;
    "abstract type const _ ` \\ | ~ let try module quote global <: |> & a! a!=b 1e5 2f 3x \"a\" 'c' break import macro .x ::Int ÷ é .= () [1] // << > :a (x,)" |> split;
    "\n# c\n"; "\r"; "\t"; "end end"; "9223372036854775808"; "-9223372036854775808"; "- 1"; "x ? 1 : 2";
    "for x in" ; "while x"; "for i in 1:2"; "break"; "continue"; "\"\""; "\"\\n\""; "\"\\\$\\\\\""; "\"a\$b\""; "\"\"\"a\"\"\""; "\"é\\x\""; "'a'"; "x[1]"; "x[1] ="; "x.y ="; "Int[]";
    "Vector{Int}[]"; "[1, 2]"; "[x -1]"; "[x - 1]"; "Vector{"; "Ptr{UInt8}"; "Ptr{Cvoid}"; "Ptr{Ptr{State}}(x)"; "C_NULL"; "Cint"; "Cdouble(x)"; "const x ="; "mutable struct"; "xor"; "push!(x, 1)"; "error(\"a\")";
    "x -> x"; "x ->"; "() -> 1"; "(x, y)"; "((x, y),) ->"; "x, y ="; "(1, 2)"; "for (x, y) in"; "Tuple{Int,Int}"; "NTuple{4,Int}"; "(x, y) ->"; "f(x) do y"; "do\n"; "do x, y\n"; "function (x)"; "function g(x)"; "where {T}"; "where {T, S<:Item}"; "where T"; "{T}"; "{T, S<:Item}"; "{<:Item}"; "<:"; "::T"; "T"; "Box{T}"; "Box{Int}(x)"; "function Box{T}(x) where {T}"; "function Box{Int}("; "Val{:a}"; "Val{:a}()"; "Type{T}"; "new{T}(x)"; "const A = Int"; "const A = Box{Int}"; "<: Base{T}"; "abstract type A{T} end"; "T[]"; "struct A{T}"; "g(x) ="; "x.f(1)"; "f(1)(2)"; "x::Int"; "begin\n";
    ">>>"; "<<"; ">>"; "!="; "!x"; "x:y"; "ccall((:f, L), Int, (Int,), 1)"; "(:f, L)"; "(Int,)"; "end"; "function f()"; "return";
    "\"\$"; "\$("; "\$a"; "\"\$(a)b\""; "\"\$a \$(b + 1)\""; "string(";
    "x[]"; "x[1, 2]"; "x[] ="; "x[1, 2] ="; "Base.length"; "Base.:(==)"; "Base.:+"; "function Base.length(x::State)"; "function Base.:(==)(x::State, y::State)";
    "@async"; "@async f(x)"; "@async(x)"; "@async begin\n"; "@async x, y"; "(@async f(x))"; "@spawn"; "Threads.@spawn"; "Base.Condition"; "Base.Condition()"; "::Base.Condition"; "Task(f)"; "wait(x)"; "function Base.wait(x::State)";
    "quote\n"; "quote a end"; ":(x)"; ":("; ":(x = 1)"; "\$x"; "\$(x...)"; "\$(x + 1)"; "@m x"; "@m x y"; "@m(x, 1)"; "@m begin\n"; "@m struct A\n x::Int = 1\nend"; "macro m(x)\n"; "macro m end";
    "maintains(State, x -> x.position > 0)"; "maintains("; "precompile(f, (State, Int))"; "precompile(State, (Vector{Int},))"; "precompile(f, ())"; "precompile(f, (typeof(f), typeof(string)))"; "::typeof(f)"; "::Vector{typeof(+)}"; "::typeof(x)"; "Box{typeof(f)}(x)"; "precompile("]

"""
Read `count` random programs, as many programs with macros, and ten times as many random changes of texts. Both readers must accept each program without macros, and nine of ten with
macros, because a random `quote` can hold a form that the language does not have.
"""
function compare_random_texts(random, count)
    programs = compare_readers(make_random_program(random) for _ in 1:count)
    macros = compare_readers(make_macro_text(random) for _ in 1:count)
    macros.accepted >= 0.9count || println("The readers accept only $(macros.accepted) of $count programs with macros")
    literals = compare_readers(make_literal_text(random) for _ in 1:count)
    long_definitions = filter(text -> ncodeunits(text) > 200 && !startswith(text, "const"), read_compiler_definitions())
    sources = [split_tokens(text) for text in [split(EXAMPLE, "\n\n"); long_definitions; repeat([split_definitions(CLOSURE_PROGRAM); split_definitions(TUPLE_PROGRAM); split_definitions(TYPE_PARAMETER_PROGRAM); split_definitions(JOINED_TEXT_PROGRAM); split_definitions(TASK_PROGRAM); split_definitions(MAINTAINED_PROGRAM); split_definitions(MACRO_PROGRAM); split_definitions(COMMAND_PROGRAM)], 10)]]
    (; accepted, rejected, stricter, different) = compare_readers(mutate(random, rand(random, sources); extra_tokens = JULIA_TOKENS) for _ in 1:10count)
    return (; accepted, rejected, stricter, different = different + count - programs.accepted + macros.different + (macros.accepted < 0.9count) + literals.different, macros = macros.accepted, literals = literals.accepted)
end

"A reading as values that Julia compares: the comment of the text, and each definition with its notes."
function describe_reading(reading)
    describe(note) = (note.node, note.kind, note.text)
    # The printer finds a note by its node and its kind, so the order of the notes of two nodes has no meaning.
    sort_notes(notes) = sort(map(describe, notes); by = note -> note[1:2])
    return reading.comment, [(describe_node(reading.names, definition.tree), sort_notes(definition.notes)) for definition in reading.definitions]
end

read_text(text) = Compiler.read_definitions(text, Compiler.make_names())

# A new line is possible after these tokens.
const BREAK_TOKENS = [",", "+", "-", "*", "<", ">", "<=", ">=", "==", "!=", "&&", "||", "&", "|", "<<", ">>", ">>>", "÷", "%", "∘", "|>", "->"]

# The kinds of the token at each end of a text.
const QUOTES = ("\"", "\"\"\"")
# The kinds of the tokens before a name. In the code for a macro, a `$(…)` can be this name, and a name has no place for a new line.
const NAME_STARTS = ("struct", "type", "::", "<:")

"The tokens of a text, each with its kind as a text, such as `Comment`, `String`, `(` or `\"`."
split_kinds(text) = [(String(codeunits(text)[token.range]), string(JuliaSyntax.kind(token))) for token in JuliaSyntax.tokenize(text)]

"""
The lines of code that are too long and have a place for a new line. The code in a text and in a name has none, and the names in `for (a, b) in values` stay together. The target of
an assignment has a place only when the target itself is too long, because the value after it is on its own. A line `precompile` has none: its list of types
stays in one line, as the text of a type does.
"""
function find_wrong_lines(text)
    wrong_lines, line, has_place, previous = String[], "", false, ""
    open_signs = String[]                    # the quotes and the parentheses around the token, and a `name` for the parentheses of a name
    last_kinds = ["", ""]                    # of the last two tokens that are no space
    for (token, kind) in [split_kinds(text); ("\n", "NewlineWs")]
        kind == "Comment" && continue
        has_place = token != "in" && (has_place || previous in BREAK_TOKENS && token == " " && !any(sign -> sign in QUOTES || sign == "name", open_signs))
        previous = token
        if kind == "=" && isempty(open_signs) && length(line) <= Compiler.LINE_LIMIT
            has_place = false
        end
        if kind in QUOTES && !isempty(open_signs) && last(open_signs) == kind || kind == ")" && !isempty(open_signs)
            pop!(open_signs)
        elseif kind in QUOTES || kind == "("
            push!(open_signs, kind == "(" && last_kinds[1] in NAME_STARTS && last_kinds[2] == "\$" ? "name" : kind)
        end
        kind in ("Whitespace", "NewlineWs") || (last_kinds = [last_kinds[2], kind])
        parts = split(token, '\n')
        line *= parts[1]
        for part in parts[2:end]
            has_place && length(rstrip(line)) > Compiler.LINE_LIMIT && !startswith(line, "precompile(") && push!(wrong_lines, line)
            line, has_place = part, false
        end
    end
    return wrong_lines
end

find_comment_words(text) = sort!([String(word.match) for (token, kind) in split_kinds(text) if kind == "Comment" for word in eachmatch(r"\bc\d+\b", token)])

"Whether the parser of Julia reads the same program in two texts. The printer can write a local function as `g(x) = …` or as `function g(x) … end`."
has_same_description(text, printed) = JuliaReader.describe_definitions(text; has_values = true) == JuliaReader.describe_definitions(printed; has_values = true)

# The compiler knows these macros of Julia, so their code is code of the function around them. Julia writes a text above a definition as a call of `@doc`.
const LANGUAGE_MACROS = [GlobalRef(Core, Symbol("@doc")); Expr(:., :Base, QuoteNode(Symbol("@propagate_inbounds")));
                         map(Symbol, ["@async", "@inline", "@inbounds", "@noinline", "@nospecialize", "@simd"])]

"The form of each function in code for a macro, in the tree of the parser of Julia: `function`, `->`, `do`, or `=` for one with a name. The order of the values in a call can change, so the words are in the order of the alphabet."
list_function_forms(text) = sort!(add_function_forms!(String[], Meta.parseall(text), false))

function add_function_forms!(forms, value, is_in_macro_code)
    value isa QuoteNode && return add_function_forms!(forms, value.value, true)
    value isa Expr || return forms
    # The value of a `$` is code of the function around the `quote`.
    is_in_macro_code = value.head !== :$ && (is_in_macro_code || value.head === :quote || value.head === :macrocall && !(value.args[1] in LANGUAGE_MACROS))
    if is_in_macro_code && (value.head in (:->, :do) || value.head === :function && length(value.args) == 2)
        push!(forms, string(value.head))
    elseif is_in_macro_code && value.head === :(=)
        head = value.args[1]
        while Meta.isexpr(head, (:where, :(::)))
            head = head.args[1]
        end
        Meta.isexpr(head, :call) && push!(forms, string(value.head))
    end
    foreach(part -> add_function_forms!(forms, part, is_in_macro_code), value.args)
    return forms
end

"What is wrong with the printed form of a text, or `nothing`. The reader accepts the text."
function find_printer_fault(text)
    reading = read_text(text)
    printed = Compiler.print_definitions(reading)
    result = read_text(printed)
    isempty(result.error_lines) || return "the reader rejects the printed text: $(first(result.error_messages))"
    describe_reading(reading) == describe_reading(result) || return "the tree or the notes are others"
    Compiler.print_definitions(result) == printed || return "the bytes are others"
    has_misread_method(text) || has_same_description(text, printed) || return "Julia reads another program"
    list_function_forms(text) == list_function_forms(printed) || return "a function in code for a macro has another form"
    find_comment_words(text) == find_comment_words(printed) || return "a comment is lost, or there two times"
    isempty(find_wrong_lines(printed)) || return "a line is too long: $(first(find_wrong_lines(printed)))"
    return nothing
end

"Print each text that the reader accepts. Return how many it accepts, and how many have a fault in their printed form."
function compare_printed(texts)
    accepted = different = 0
    for text in texts
        isempty(read_text(text).error_lines) || continue
        accepted += 1
        fault = find_printer_fault(text)
        fault === nothing && continue
        different += 1
        println("The printer has a fault: $fault\n$text\n")
    end
    return (; accepted, different)
end

# The starts of the lines of a random `"""…"""`, and what its lines hold.
const LONG_TEXT_STARTS = ["", "  ", "    ", "      ", "\t"]
const LONG_TEXT_PARTS = ["", " ", "a", "b c", "\"", "\"\"", "\\n", "\\\"", "\\\$", "\\x41", "é", "\\\\", "\$x", "\$(x)", "\$(f(x))", "\$(f(x,\n    2))", "\$(\"q \$x\")", "\$(\"\"\"\n   w\n  \$x\"\"\")", "\$x!=", "'", "#", "\$(x)é"]

"A method with a random `\"\"\"…\"\"\"` in it, which can hold values and end inside of a line."
function make_long_text_method(random)
    lines = [string(rand(random, LONG_TEXT_STARTS), join(rand(random, LONG_TEXT_PARTS, rand(random, 0:4)))) for _ in 1:rand(random, 1:6)]
    value = string("\"\"\"", join(lines, '\n'), "\"\"\"")
    return string("function f(x)\n", replace(rand(random, [" return @", " y = @", " f(1, @)", " if x\n  y = @\n end"]), "@" => value), "\nend")
end

# Each piece comes between two tokens. `cN` is a word of its own.
const LAYOUT_PIECES = [" ", "  ", "\n", "\n\n", "\n\n\n", " # cN\n", "# cN\n", "#cN\n", "\n# cN\n", "\n\n# cN\n\n", "\n  # cN\n  #   cN\n", "\n# cN\n\n# cN\n",
    " #= cN =# ", "#=cN=#", "\n#= cN\n     cN\n=#\n", " #= cN\n\n cN =#", ";", " ; # cN\n", "\n#\n", " #\n", "# cN  \n", "\n# cN\n#\n# cN\n", " #= cN #= cN =# =# # cN\n"]

"The same program with another layout: some new comments, lines and spaces, and other digits of some numbers."
function change_layout(random, text)
    tokens = split_tokens(text)
    count = 0
    make_piece() = replace(rand(random, LAYOUT_PIECES), "cN" => _ -> "c$(count += 1)")
    for _ in 1:rand(random, 1:8)
        insert!(tokens, rand(random, 1:length(tokens)+1), make_piece())
        place = rand(random, eachindex(tokens))
        tokens[place] == "\n" && (tokens[place] = make_piece() * "\n")
        occursin(r"^\d\d+$", tokens[place]) && (tokens[place] = rand(random, (tokens[place][1:1] * "_" * tokens[place][2:end], "0" * tokens[place])))
    end
    return join(tokens)
end

"""
Print `count` random programs, these programs with another layout, twenty times as many definitions of the compiler with another layout, and ten times as many programs with macros,
each one with and without another layout. The reader must accept each random program without macros. Then read and print ten times as many random `\"\"\"…\"\"\"`.
"""
function compare_random_prints(random, count)
    programs = [first(make_language_program(random)) for _ in 1:count]
    macros = [make_macro_text(random) for _ in 1:10count]
    definitions = [read_compiler_definitions(); repeat([split_definitions(CLOSURE_PROGRAM); split_definitions(TUPLE_PROGRAM); split_definitions(TYPE_PARAMETER_PROGRAM); split_definitions(JOINED_TEXT_PROGRAM); split_definitions(TASK_PROGRAM); split_definitions(MAINTAINED_PROGRAM); split_definitions(MACRO_PROGRAM); split_definitions(COMMAND_PROGRAM)], 20)]
    changed_texts = [[change_layout(random, program) for program in programs]; [change_layout(random, rand(random, definitions)) for _ in 1:20count]]
    printed, changed = compare_printed(programs), compare_printed(changed_texts)
    printed_macros = compare_printed([macros; [change_layout(random, text) for text in macros]])
    long_texts = [make_long_text_method(random) for _ in 1:10count]
    read_texts, printed_texts = compare_readers(long_texts), compare_printed(long_texts)
    different = printed.different + changed.different + count - printed.accepted + printed_macros.different + read_texts.different + printed_texts.different
    return (; changed.accepted, different, macros = printed_macros.accepted, long_texts = printed_texts.accepted)
end

const TEXT_MODULE = define_in_julia(TEXT_FUNCTIONS)
# The same functions with the check of the objects of the arguments and of the calls that wait.
const CHECKED_TEXT_MODULE = define_in_julia(TEXT_FUNCTIONS; change = expression -> add_depth_check(expression, add_kept_check))

"""
Run `count` random programs of the whole language, each one with or without direct code, and compare each call with stock Julia. Also compare the
selections of the methods of the families of each program with stock Julia. `divide_differences` says which calls count as `no_winner` and `limited`. Each run also proves two facts of the methods: a method that makes no value declares it, and one whose bytes the compiler knows declares them, its machine code takes no memory, and stock Julia
checks what the result and the objects of the arguments hold after each call. The calls that wait in stock Julia are never more than the depth that the compiler finds. After them, `count` programs of objects get the check of the
objects too, and a quarter as many programs with cycles of calls that of the depth.
"""
function compare_language_programs(random, count)
    calls = different = no_winner = limited = selections = made_nothing = checked = kept = results = fresh = exact_depths = made_bytes = 0
    for _ in 1:count
        text, runs = make_language_program(random)
        program_calls = [run => argument for run in runs for argument in ("", "héllo")]
        program = ask_about(TEXT_FUNCTIONS * text)
        check = start_kept_check!(slot -> Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)), (slot, result) -> list_result_objects(program, slot, result))
        depths = start_depth_check!(slot -> only(read_call_depths(program, [slot])))
        declared_text, declared, with_bytes = declare_made_bytes(program, text)
        made_bytes += with_bytes
        memory = find_memory_differences(program)
        different += length(memory)
        isempty(memory) || println("The code takes memory where the fact says that it does not, or the other way round: ", join(memory, ", "), "\nin the program:\n$text\n")
        differences = find_differences(declared_text, program_calls; known_text = TEXT_FUNCTIONS, known = CHECKED_TEXT_MODULE, is_interpreted = true,
                                       time_limit = 0.02, change = expression -> add_depth_check(expression, add_kept_check), is_direct = rand(random, Bool))
        made_nothing, checked, kept, results = made_nothing + declared, checked + sum(values(check.calls); init = 0), kept + check.kept, results + check.results
        fresh += check.fresh
        different += length(check.faults)
        isempty(check.faults) || println("The objects differ from the summary: ", join(unique(check.faults), '\n'), "\nin the program:\n$text\n")
        exact_depths += depths.exact
        different += length(depths.faults)
        isempty(depths.faults) || println("The calls go deeper than the compiler says: ", join(depths.faults, '\n'), "\nin the program:\n$text\n")
        calls += length(program_calls)
        program_module = define_in_julia(text; known = TEXT_MODULE, is_interpreted = true)
        divided = divide_differences(text, differences, program_module; known_text = TEXT_FUNCTIONS, known = TEXT_MODULE)
        no_winner += divided.no_winner
        limited += divided.limited
        differences = divided.differences
        different += length(differences)
        isempty(differences) || println("These calls differ: ", join(differences, '\n'), "\nin the program:\n$text\n")
        counts = compare_selections(random, program, text, program_module)
        selections += counts.compared
        no_winner += counts.no_winner
        different += counts.different
    end
    objects = compare_kept_objects(random, count)
    cycles = compare_call_depths(random, cld(count, 4))
    return (; calls, different = different + objects.different + cycles.different, no_winner, limited, selections, made_nothing, made_bytes, checked = checked + objects.checked,
            kept = kept + objects.kept, results = results + objects.results, fresh = fresh + objects.fresh, objects.caught, objects.references, objects.scoped, objects.tasks,
            exact_depths = exact_depths + cycles.exact, refused_calls = cycles.refused)
end

"""
Divide the calls that differ from stock Julia: `differences` has those that show a fault, `no_winner` counts the stops for two methods without a winner, and `limited` those for
something that the language does not have yet. An instance makes no type that the code of its run does not name, and an executable makes it. So each call that stops for such a type
runs again in an executable, and its difference there counts too. `program_module` has the program in stock Julia, and `known` the functions of `known_text`.
"""
function divide_differences(text, differences, program_module; known_text = "", known = nothing)
    refused = filter(((_, _, result),) -> is_type_refusal(result), differences)
    limited = filter(((_, _, result),) -> is_missing_operation(program_module, result), differences)
    no_winner = filter(((_, _, result),) -> is_no_winner(result), differences)
    counts = (; differences = setdiff(differences, refused, limited, no_winner), no_winner = length(no_winner), limited = length(refused) + length(limited))
    isempty(refused) && return counts
    again = find_differences(text, first.(refused); known_text, known, is_interpreted = true, time_limit = 0.02, is_direct = true)
    others = divide_differences(text, again, program_module; known_text, known)
    return (; differences = [counts.differences; others.differences], no_winner = counts.no_winner + others.no_winner, limited = counts.limited + others.limited)
end

"Whether an instance stops a call because the call needs a type that the code of its run does not name, and the program of the instance can change."
is_type_refusal(result::CallResult) = result.outcome == Giulia.stopped && endswith(result.text, " in a run whose program can change, is not in the language yet")

"""
Whether a call stops because the language does not have an operation of Julia for the types of its values, and stock Julia has a method for these types, as the
reason says. Julia then continues its run, so its outcome tells nothing.
"""
is_missing_operation(program_module, result::CallResult) = result.outcome == Giulia.stopped && is_missing_operation(program_module, result.text)

function is_missing_operation(program_module, reason::AbstractString)
    get_type(text) = Core.eval(program_module, Meta.parse(text))
    has_method(function_value, types...) = Base.invokelatest(hasmethod, function_value, Tuple{types...})
    found = match(r"^Giulia does not change a value of `(.+)` into `(.+)` yet, and Julia does$", reason)
    found === nothing || return has_method(convert, Type{get_type(found[2])}, get_type(found[1]))
    found = match(r"^Giulia has no call of typeof\((.+)\) with (\d+) values? yet, and Julia has one$", reason)
    found === nothing || return has_method(getglobal(Base, Symbol(found[1])), fill(Any, parse(Int, found[2]))...)
    # Two methods can differ in the types of the parts of a tuple, and only the run knows the type of a part.
    contains(reason, r"^the selection of .+ for a value of the type (Named)?Tuple\{.+\} is not in the language yet: a later part of step 4 of plan/pending/a-call-selects-its-method-when-the-program-runs\.md gives it$") && return true
    # The type parameter `T` of `first_type(pair::Tuple{T,Int}) where {T}` for `((1, 2), 3)` (language.md, "Tuples").
    reason == "a type parameter as a type, when its value is a tuple in the place of an open type, is not in the language yet" && return true
    found = match(r"^Giulia has no `([^`]+)` of `([^`]+)`(?: and `([^`]+)`)?( with \d+ values?)? yet, and Julia has one$", reason)
    found === nothing && return false
    function_value = get_type(found[1] == "Symbol" ? "Symbol" : "Base.:($(found[1]))")
    # The text names only the first one of more than two values.
    found[4] === nothing || return any(method -> length(fieldtypes(method.sig)) > 2 || method.isva, methods(function_value))
    return has_method(function_value, (get_type(type) for type in found.captures[2:3] if type !== nothing)...)
end

"""
Compare the selection of the compiler with stock Julia for the methods of the families of a program, with some lists of exact types. For each
list, the answer of `ASK_SELECTION` must name the method that `which` of Julia gives, no method when Julia finds none, and two methods or more
when Julia finds two without a winner. Where Julia finds a winner and the compiler two methods without one, among them the winner of Julia, the
list counts as a `no_winner`, the limit of section 4 of the plan of the selection.
"""
function compare_selections(random, program, text, program_module)
    compared = no_winner = different = 0
    families = Dict(found[1] => length(collect(eachmatch(r"\ba\d+\b", found[2]))) for found in eachmatch(r"^function (h\d+)\((.*)\)::"m, text))
    isempty(families) && return (; compared, no_winner, different)
    # Each type of a struct with type parameters has its own description.
    exact_types = [[found[1] for found in eachmatch(r"^(?:mutable )?struct (S\d+)"m, text)]; "Int"; "String"; "Nothing"; occursin("Union{Missing,", text) ? ["Missing"] : String[];
                   [found[1] for found in eachmatch(r"^function describe\(value::(P\d.*), depth::Int\)"m, text)]]
    for (name, argument_count) in sort!(collect(families))
        for _ in 1:8
            types = [rand(random, exact_types) for _ in 1:argument_count]
            call = "$name($(join(write_slot_type.(types), ", ")))"
            selected = Set(normalize_signature.(filter(!isempty, split(get_answer(program, Compiler.ASK_SELECTION, call), '\n'))))
            winner, fitting = find_julia_selection(program_module, name, types)
            compared += 1
            expected = winner === nothing ? Set{String}() : Set([write_julia_signature(name, winner)])
            if selected == expected || winner === nothing && !isempty(fitting) && length(selected) > 1
                continue
            elseif winner !== nothing && length(selected) > 1 && only(expected) in selected
                no_winner += 1
            else
                different += 1
                println("The selection for $call differs: the compiler gives $(sort!(collect(selected))), stock Julia $(sort!(collect(expected))) of ",
                        "$(sort!([write_julia_signature(name, method) for method in fitting])), in the program:\n$text\n")
            end
        end
    end
    return (; compared, no_winner, different)
end

"""
The method that stock Julia selects for a call of a function of a module with values of some types, or `nothing`, and the methods that fit the
call. The module is newer than the world of the caller.
"""
function find_julia_selection(program_module, name, types)
    return Base.invokelatest() do
        get_type(type) = Core.eval(program_module, Meta.parse(type))
        function_value, signature = getglobal(program_module, Symbol(name)), Tuple{get_type.(types)...}
        winner = try
            which(function_value, signature)
        catch exception
            exception isa ErrorException || rethrow()
            nothing
        end
        # `methods` with the types of a call gives no method when the call fits two methods without a winner.
        return winner, [method for method in methods(function_value) if Tuple{typeof(function_value),signature.parameters...} <: method.sig]
    end
end

"The text of the slot of a method of stock Julia, as the compiler writes it, with the members of a union in the order of their names."
function write_julia_signature(name, method)
    function write_type(type)
        type === Int && return "Int"
        type === Tuple{} && return "Tuple{}"
        type === Tuple && return "Tuple"
        type isa Core.TypeofVararg && return "Vararg{$(write_type(type.T))}"
        type isa Union && return "Union{$(join(sort!(write_type.(Base.uniontypes(type))), ","))}"
        type isa DataType && type <: Vector && return "Vector{$(write_type(eltype(type)))}"
        type isa TypeVar && return "<:$(write_type(type.ub))"
        if type <: NamedTuple && type !== NamedTuple
            names, parts = Base.unwrap_unionall(type).parameters
            return "NamedTuple{$(join([map(repr, names)...; write_type(parts)], ","))}"
        end
        parts = type isa DataType ? write_type.(type.parameters) : String[]
        return isempty(parts) ? string(nameof(type)) : "$(nameof(type)){$(join(parts, ","))}"
    end
    return "$name($(join(write_type.(fieldtypes(method.sig)[2:end]), ", ")))"
end

"The text of an exact type of a program as it stands in a slot: `P1{NamedTuple{:a,Tuple{Int}}}` for `P1{@NamedTuple{a::Int}}`."
function write_slot_type(type)
    contains(type, "@NamedTuple{") || return type
    parts = strip.(get_braces_parts(type))
    startswith(type, "@NamedTuple{") || return "$(first(split(type, '{'))){$(join(write_slot_type.(parts), ","))}"
    names, types = first.(split.(parts, "::"; limit = 2)), [contains(part, "::") ? last(split(part, "::"; limit = 2)) : "Any" for part in parts]
    return "NamedTuple{$(join([":" .* names; "Tuple{$(join(write_slot_type.(types), ","))}"], ","))}"
end

"The text of the slot of a method, with the members of a union in the order of their names."
function normalize_signature(text)
    found = match(r"^([^(]*)\((.*)\)$", strip(text))
    found === nothing && return String(strip(text))
    function normalize_type(type)
        type = String(strip(type))
        contains(type, '{') || return type
        parts = normalize_type.(get_braces_parts(type))
        startswith(type, "Union{") && sort!(parts)
        return "$(first(split(type, '{'))){$(join(parts, ","))}"
    end
    return "$(found[1])($(join(normalize_type.(split_top_level(found[2])), ", ")))"
end

"""
The settings of the run process for the proof of the search. With the first one, a search starts only when the memory is full. The second one has
the settings of the tests: a search after each 100 values, each move, and the check. The third one does the same with three threads in each search. The
fourth one searches after each value, and the fifth one at each check of the code, or after as many as values were alive after the last search when this is
more. The sixth one is the normal start.
"""
const MEMORY_SETTINGS = (
    ("no search", ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => nothing)),
    ("the tests", ("GIULIA_SEARCH_EACH" => "100", "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1")),
    ("three threads", ("GIULIA_SEARCH_THREADS" => "3", "GIULIA_SEARCH_EACH" => "100", "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1")),
    ("each value", ("GIULIA_SEARCH_EACH" => "1", "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1")),
    ("each check", ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1")),
    ("normal start", ("GIULIA_SEARCH_EACH" => nothing, "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => nothing)))

"""
Run `count` random programs of the whole language, each one with or without direct code, in each setting of `MEMORY_SETTINGS`. Each call must give the
same in each setting, and the result of stock Julia. A call that reaches a limit of its run in one setting is not compared.
"""
function compare_memory_settings(random, count)
    calls = different = limited = 0
    for _ in 1:count
        text, runs = make_language_program(random)
        program_calls = [run => argument for run in runs for argument in ("", "héllo")]
        program = compile_program(TEXT_FUNCTIONS * text; is_direct = rand(random, Bool))
        results = [withenv(() -> run_calls(program, program_calls; time_limit = 0.02), settings...) for (_, settings) in MEMORY_SETTINGS]
        program_module = define_in_julia(text; known = TEXT_MODULE, is_interpreted = true)
        for (index, call) in enumerate(program_calls)
            calls += 1
            results_of_call = [results_of_setting[index] for results_of_setting in results]
            if any(has_reached_limit, results_of_call)
                limited += 1
                continue
            end
            expected = run_in_julia(program_module, call...)
            is_equal = all(result -> (result.outcome, result.text) == (results_of_call[1].outcome, results_of_call[1].text), results_of_call)
            is_equal && (is_same(expected, results_of_call[1]) || is_no_winner(results_of_call[1]) || is_missing_operation(program_module, results_of_call[1])) && continue
            different += 1
            given = join(("$name: $(result.outcome) $(repr(result.text))" for ((name, _), result) in zip(MEMORY_SETTINGS, results_of_call)), ", ")
            println("The call $call gives $given, and stock Julia $expected, in the program:\n$text\n")
        end
    end
    return (; calls, different, limited)
end
