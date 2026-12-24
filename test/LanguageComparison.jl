# The random comparisons of the language: the reader with the parser of Julia, the printer with the reader, and the results of a program with
# those of stock Julia.

load_helpers("CallDepths", "Example", "JuliaReader", "KeptObjects", "LanguageRun", "LanguageText", "RandomEdit", "RandomLanguageProgram", "RandomProgram")

# The new reader knows more rules than the syntax. These are parts of the messages of these rules.
const LANGUAGE_RULES = r"before it has a value|give the variable another name|can never run|two times|ends without|is a variable here|needs (a|one|two|\d) value|no loop is around|gives no value|no definition|nothing uses this value|can not be a name|Julia uses it|is a (type|function|value) of the language|there are two|number of values|C takes and gives|is the address of a value of C|empties the array|a local function|stands only at the start of the body|a name that no argument and no variable has|is a type parameter|can not be a type parameter|can name only the type parameters before it|can not be a limit|is no abstract type|nothing stands in braces behind|`Val` takes|without a value, or `Val|needs an argument that takes only structs|takes no method of a program here|names a struct of the program|of a struct with type parameters is not|write `object\[index\]` for|write `Vector\{T\}\(undef|a method of `Base"
# It also rejects some forms on purpose: a name with other letters than those of ASCII, a text or a character with other signs after `\\`, a
# symbol that is no `:name`, `const` before a new line, a name in parentheses after `for`, a bracket after the head of a construct in the same
# line, and a value right after a number or a text, which Julia reads as a product. A closure has only plain arguments, and stands in no condition.
# A condition has one value and its level, and a declaration has the name of a fact and its values. `a:b:<(c)` is an error as `a:<(c)`, though Julia
# accepts it with its old parser after an error in the new one.
const FORM_RULES = r"write a space between|when another letter, a digit|of a range in parentheses|holds no value: write|for the sign, or|outside of the text|write each argument as|write a function (as|inside)|an argument of a closure|hold no closure|takes no keyword|a name holds only the letters|a text has the form|a character has the form|a symbol has the form|write a loop as|write a constant as|write a struct as|write each type in the braces here|missing before this bracket|missing before `where`|missing after this text|write `\*` between|has one condition, and|the level of a condition is|is missing after the level|starts with the name of a fact|without a name stands before|a function with a name is a statement|an element can get a value|each part of a tuple goes to|write `with\(|gives \w+ two values|write a scoped value as|write a task as|write `(Task|schedule|sleep|errormonitor|Base\.(Condition|isempty|_wait2))\(|takes no value|a method of the call of a value|write a method of a function|write what each value of a struct keeps as"
# `in`, `isa` and `where` are no names, a keyword is no type, a name after a `.` has no `:` and stands after one new line at most, a product
# has its `*`, `!` and the `-` of one value stand in the line of the value, `!` stands before no list, no line in an array or a struct and no first field starts with an operator, no value follows an `end` directly,
# a number with a `-` has no index, an operator stands before no closure with a list in two parentheses, and `==` stands between its values, not before them, as Julia allows after another operator.
const STRICTER_TEXTS = r"\b(in|isa)\b|\.\s*where\b|(?<!\w)!\s*where\b|(?<![\w)\]}\"'!\s])\s*\bwhere\b|(\n|\b(return|if|elseif|else|while|begin|do|type|struct|function|const))\s*\bwhere\b|::(\s|#[^\n]*\n)*(baremodule|begin|break|const|continue|do|export|for|function|global|if|import|let|local|macro|module|quote|return|struct|try|using|while)\b|\.\s*(:|\n\s*\n)|\d[a-zA-Z_(]|([)\]}]|true|false)[\w(]|!\s*\n|[,(\[]\s*[-+]\s*\n|!\(.*,\s*\)|\bend\(|[-+!]\(\(.*,.*\)\)\s*->|\n\s*[-+*/÷%∘<>=!&|^$:~\\]|\n\s*\.\.|\bstruct\s+\w+(\{[^\n]*\})?\s*(=>|[-+*/÷%∘~!&|^$:])|-\d[\w.]*\[|[-+*/÷%∘&|^]==\(|[\"']\(.*\) do\b"
# A condition or a declaration is a statement of its own, so nothing follows it in its last line.
const CONDITION_IN_VALUE = r"\b(requires|provides|declares)(\(.*\)|(\(([^()]|(?3))*\)))[^\n;#]*[^\s;#)]"
# After the comma of a condition stands its level.
const CONDITION_WITHOUT_LEVEL = r"\b(requires|provides)\(.*,\s*\)"

# A variable can have the name of a question, and a call of it then calls this variable. The parser of Julia does not know the variables, so its tree has
# the question.
const HIDDEN_QUESTION = r"\b(hasmethod|invoke)\b(?!\()"

"""
Whether a text has a method such as `function (limit::AtLeast)(value::Int)` that the parser of Julia reads as a function without a name. It looks a fixed number of tokens
ahead, so its reading changes with the third new line before the first `)`. A line with only a comment has such a new line too.
"""
function has_misread_method(text)
    kinds = [kind for (_, kind) in split_kinds(text) if !(kind in ("Whitespace", "Comment"))]
    return any(findall(==("function"), kinds)) do start
        get(kinds, start + 1, "") == "(" || return false
        depth = 0
        for place in start+1:length(kinds)
            depth += (kinds[place] == "(") - (kinds[place] == ")")
            depth == 0 && return get(kinds, place + 1, "") == "(" && place > 3 && all(==("NewlineWs"), kinds[place-3:place-1])
        end
        return false
    end
end

# In the same way, a pair such as `DEPTH => 2` is no value of a variable with the name `with`.
const HIDDEN_WITH = r"\bwith\b(?!\()"

# Julia reads the call of a symbol such as `:for(x)` or `:+(x)`. Behind the `:`, the language has only a name.
const CALLED_SYMBOL = r"^`:[^\w\s(]+\(|^`:(baremodule|begin|break|const|continue|do|else|elseif|export|finally|catch|for|function|global|if|import|let|local|macro|module|quote|return|struct|try|using|while)\("

# Julia reads a sign in parentheses behind a `:` as a symbol, such as `:(=)`. For a sign that is no value, the reader misses a value.
const SIGN_SYMBOL = r":\(\s*[^\w\s()\[\]{}\"'#,;]+\s*\)"

"""
Whether the new reader refuses a text because of a symbol such as `:(=)`. With the symbol `:a` in its place, Julia must accept the text, and the new reader must give the
same tree or be stricter for another reason. So another fault in the same text stays a difference.
"""
function has_sign_symbol(text)
    named = replace(text, SIGN_SYMBOL => ":a")
    expected = named == text ? nothing : JuliaReader.describe_definitions(named)
    return expected !== nothing && (describe_definitions(named) == expected || is_stricter(named, find_messages(named)))
end

is_stricter(text, messages) = occursin(STRICTER_TEXTS, text) || any(message -> occursin(LANGUAGE_RULES, message) || occursin(FORM_RULES, message), messages) ||
                              any(message -> occursin(CALLED_SYMBOL, message) && endswith(message, "this is not in the language"), messages) ||
                              occursin(CONDITION_IN_VALUE, text) && any(contains("is missing between two statements"), messages) ||
                              occursin(HIDDEN_WITH, text) && any(contains("=> "), messages) && any(contains("the operators are"), messages) ||
                              occursin(CONDITION_WITHOUT_LEVEL, text) && any(contains("a value is missing before `)`"), messages) ||
                              any(contains("a value is missing before `"), messages) && has_sign_symbol(text)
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
            describe_definitions(text)
        catch exception
            exception isa ErrorException || rethrow()
            different += 1
            println("The new reader fails: $(exception.msg)\n$text\n")
            continue
        end
        if expected === nothing && result === nothing
            rejected += 1
        elseif expected !== nothing && (expected == result || result !== nothing && occursin(HIDDEN_QUESTION, text))
            accepted += 1
        elseif expected !== nothing && result === nothing && is_stricter(text, find_messages(text))
            stricter += 1
        elseif result === nothing || !has_misread_method(text)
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
    "maintains(State, x -> x.position > 0)"; "maintains("]

"""
Read `count` random programs, and ten times as many random changes of texts. Both readers must accept each program.
"""
function compare_random_texts(random, count)
    programs = compare_readers(make_random_program(random) for _ in 1:count)
    long_definitions = filter(text -> ncodeunits(text) > 200 && !startswith(text, "const"), read_compiler_definitions())
    sources = [split_tokens(text) for text in [split(EXAMPLE, "\n\n"); long_definitions; repeat([split_definitions(CLOSURE_PROGRAM); split_definitions(TUPLE_PROGRAM); split_definitions(TYPE_PARAMETER_PROGRAM); split_definitions(JOINED_TEXT_PROGRAM); split_definitions(TASK_PROGRAM); split_definitions(MAINTAINED_PROGRAM)], 10)]]
    (; accepted, rejected, stricter, different) = compare_readers(mutate(random, rand(random, sources); extra_tokens = JULIA_TOKENS) for _ in 1:10count)
    return (; accepted, rejected, stricter, different = different + count - programs.accepted)
end

"A reading as values that Julia compares: the comment of the text, and each definition with its notes."
function describe_reading(reading)
    describe(note) = (note.node, note.kind, note.text)
    return reading.comment, [(describe_node(reading.names, definition.tree), map(describe, definition.notes)) for definition in reading.definitions]
end

read_text(text) = Compiler.read_definitions(text, Compiler.make_names())

# A new line is possible after these tokens.
const BREAK_TOKENS = [",", "+", "-", "*", "<", ">", "<=", ">=", "==", "!=", "&&", "||", "&", "|", "<<", ">>>", "÷", "%", "∘", "|>"]

"The tokens of a text, each with its kind as a text, such as `Comment`, `String`, `(` or `\"`."
split_kinds(text) = [(String(codeunits(text)[token.range]), string(JuliaSyntax.kind(token))) for token in JuliaSyntax.tokenize(text)]

"""
The lines of code that are too long and have a place for a new line. The code in a text has none, and the names in `for (a, b) in values` stay together. The target of
an assignment has a place only when the target itself is too long, because the value after it is on its own.
"""
function find_wrong_lines(text)
    wrong_lines, line, has_place, previous = String[], "", false, ""
    open_signs = String[]                    # the quotes and the parentheses around the token
    for (token, kind) in [split_kinds(text); ("\n", "NewlineWs")]
        kind == "Comment" && continue
        has_place = token != "in" && (has_place || previous in BREAK_TOKENS && token == " " && !("\"" in open_signs))
        previous = token
        if kind == "=" && isempty(open_signs) && length(line) <= Compiler.LINE_LIMIT
            has_place = false
        end
        if kind == "\"" && !isempty(open_signs) && last(open_signs) == "\"" || kind == ")" && !isempty(open_signs)
            pop!(open_signs)
        elseif kind in ("\"", "(")
            push!(open_signs, kind)
        end
        parts = split(token, '\n')
        line *= parts[1]
        for part in parts[2:end]
            has_place && length(rstrip(line)) > Compiler.LINE_LIMIT && push!(wrong_lines, line)
            line, has_place = part, false
        end
    end
    return wrong_lines
end

find_comment_words(text) = sort!([String(word.match) for (token, kind) in split_kinds(text) if kind == "Comment" for word in eachmatch(r"\bc\d+\b", token)])

"What is wrong with the printed form of a text, or `nothing`. The reader accepts the text."
function find_printer_fault(text)
    reading = read_text(text)
    printed = Compiler.print_definitions(reading)
    result = read_text(printed)
    isempty(result.error_lines) || return "the reader rejects the printed text: $(first(result.error_messages))"
    describe_reading(reading) == describe_reading(result) || return "the tree or the notes are others"
    Compiler.print_definitions(result) == printed || return "the bytes are others"
    has_misread_method(text) || JuliaReader.describe_definitions(text) == JuliaReader.describe_definitions(printed) || return "Julia reads another program"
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
Print `count` random programs, these programs with another layout, and twenty times as many definitions of the compiler with another
layout. The reader must accept each random program.
"""
function compare_random_prints(random, count)
    programs = [first(make_language_program(random)) for _ in 1:count]
    definitions = [read_compiler_definitions(); repeat([split_definitions(CLOSURE_PROGRAM); split_definitions(TUPLE_PROGRAM); split_definitions(TYPE_PARAMETER_PROGRAM); split_definitions(JOINED_TEXT_PROGRAM); split_definitions(TASK_PROGRAM); split_definitions(MAINTAINED_PROGRAM)], 20)]
    changed_texts = [[change_layout(random, program) for program in programs]; [change_layout(random, rand(random, definitions)) for _ in 1:20count]]
    printed, changed = compare_printed(programs), compare_printed(changed_texts)
    return (; changed.accepted, different = printed.different + changed.different + count - printed.accepted)
end

const TEXT_MODULE = define_in_julia(TEXT_FUNCTIONS)
# The same functions with the check of the objects of the arguments and of the calls that wait.
const CHECKED_TEXT_MODULE = define_in_julia(TEXT_FUNCTIONS; change = expression -> add_depth_check(expression, add_kept_check))

"""
Run `count` random programs of the whole language, each one with or without direct code, and compare each call with stock Julia. Also compare the
selections of the methods of the families of each program with stock Julia. A call that stops because the language does not have an operation of Julia counts as `limited`. Each run also proves two facts of the methods: a method that makes no value declares it, and one whose bytes the compiler knows declares them, its machine code takes no memory, and stock Julia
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
        limits = filter(((_, _, result),) -> is_no_winner(program_module, result), differences)
        no_winner += length(limits)
        missing_operations = filter(((_, _, result),) -> is_missing_operation(program_module, result), differences)
        limited += length(missing_operations)
        differences = setdiff(differences, limits, missing_operations)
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
Whether a call stops for two methods without a winner where stock Julia can select a method: a list of exact types fits the types of the call
and both methods, and `which` of Julia finds a winner for it, which can be a third method. This is the limit of section 4 of the plan of the
selection: for some pairs of methods, only Julia finds a winner. Julia then continues its run, so its outcome tells nothing. Where Julia finds no
winner for each such list, it stops at the same call, and the outcomes must be the same.
"""
is_no_winner(program_module, result::CallResult) = result.outcome == Giulia.stopped && is_no_winner(program_module, result.text)

function is_no_winner(program_module, reason::AbstractString)
    found = match(r"^the call (\w+)\((.*)\) fits (.+?\)) and (.+\)) with the types of its values, and none of them accepts fewer types$", reason)
    found === nothing && return false
    return Base.invokelatest() do
        function_value = getglobal(program_module, Symbol(found[1]))
        named = Set(normalize_signature.(found.captures[3:4]))
        pair = [method for method in methods(function_value) if write_julia_signature(found[1], method) in named]
        length(pair) == 2 || error("stock Julia has not the two methods of the text: $reason")
        call_types = [Core.eval(program_module, Meta.parse(type)) for type in split_top_level(first(split(found[2], ';')))]
        # The list lacks some exact types, such as those of named tuples. A type of the call stands for them: what both methods accept has one winner.
        choices = [[filter(type -> type <: call_type, list_exact_types(program_module)); call_type] for call_type in call_types]
        # Only the methods that have a keyword take part in a call with keywords.
        find_winner(types) = contains(found[2], ';') ? which(Core.kwcall, Tuple{NamedTuple,typeof(function_value),types...}) : which(function_value, Tuple{types...})
        for types in Iterators.product(choices...)
            signature = Tuple{typeof(function_value),types...}
            all(method -> signature <: method.sig, pair) || continue
            winner = try
                find_winner(types)
            catch exception
                exception isa ErrorException || rethrow()
                nothing
            end
            winner === nothing || return true
        end
        return false
    end
end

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
    found = match(r"^the call of a value of the type (.+) would select its method by the types in a tuple, which is not in the language yet$", reason)
    if found !== nothing
        # The struct has two methods or more, and one of them has a tuple.
        places = [fieldtypes(Base.unwrap_unionall(match.method.sig))[2:end] for match in Base._methods_by_ftype(Tuple{get_type(found[1]),Vararg{Any}}, -1, Base.get_world_counter())]
        return any(types -> any(type -> typeintersect(type, Tuple) !== Union{} && type !== Any, types) && count(other -> length(other) == length(types), places) > 1, places)
    end
    found = match(r"^Giulia has no `([^`]+)` of `([^`]+)`(?: and `([^`]+)`)?( with \d+ values?)? yet, and Julia has one$", reason)
    found === nothing && return false
    function_value = get_type(found[1] == "Symbol" ? "Symbol" : "Base.:($(found[1]))")
    # The text names only the first one of more than two values.
    found[4] === nothing || return any(method -> length(fieldtypes(method.sig)) > 2 || method.isva, methods(function_value))
    return has_method(function_value, (get_type(type) for type in found.captures[2:3] if type !== nothing)...)
end

"The exact types of the values of a program of the generator: those with a description, its structs, and the types of the language that a value of an open type can have."
function list_exact_types(program_module)
    types = Any[Nothing, Int, String, Bool, Float64, Symbol, Vector{Int}, Vector{String}, Tuple{}, @NamedTuple{}]
    isdefined(program_module, :describe) && append!(types, filter(isconcretetype, [fieldtype(method.sig, 2) for method in methods(program_module.describe)]))
    for name in names(program_module; all = true)
        value = getglobal(program_module, name)
        value isa DataType && isconcretetype(value) && !(value <: Function) && parentmodule(value) === program_module && push!(types, value)
    end
    return unique(types)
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
    exact_types = [[found[1] for found in eachmatch(r"^(?:mutable )?struct (S\d+)"m, text)]; "Int"; "String"; "Nothing";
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
the settings of the tests: a search after each 100 values, each move, and the check. The third one searches after each value, and the fourth one
at each check of the code, or after as many as values were alive after the last search when this is more. The fifth one is the normal start.
"""
const MEMORY_SETTINGS = (
    ("no search", ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => nothing)),
    ("the tests", ("GIULIA_SEARCH_EACH" => "100", "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1")),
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
            is_equal && (is_same(expected, results_of_call[1]) || is_no_winner(program_module, results_of_call[1]) || is_missing_operation(program_module, results_of_call[1])) && continue
            different += 1
            given = join(("$name: $(result.outcome) $(repr(result.text))" for ((name, _), result) in zip(MEMORY_SETTINGS, results_of_call)), ", ")
            println("The call $call gives $given, and stock Julia $expected, in the program:\n$text\n")
        end
    end
    return (; calls, different, limited)
end
