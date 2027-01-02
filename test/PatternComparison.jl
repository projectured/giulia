# The regular expressions of the library, `library/pattern.gl` and `library/match.gl`: random patterns and the patterns of the editor, each with random texts, give in Giulia the matches, the prints and
# the errors of stock Julia. A pattern draws the texts that it can find, so most searches have a match.

load_helpers("PatternLibrary")

# A call has a pattern, its flags and its texts with a `\1` between them. The result has a `\2` between the results of the texts. A text with
# bytes that belong to no character has a `-` before it, and each other one a `+`: after an empty match, `eachmatch` of Julia goes on behind the next wrong byte and loses the matches before it, and the one of
# Giulia gives them.
const PATTERN_PROGRAM = """
    function describe_match(found::Union{Nothing,RegexMatch{String}})::String
        if found === nothing
            return "nothing"
        end
        texts = String[string(found.offset, " <", found.match, "> ", found.offsets, " ", found, " ", length(found), " ", keys(found))]
        for (group, capture) in enumerate(found)
            if capture === nothing
                push!(texts, string("nothing ", found[group] === nothing))
            else
                push!(texts, string("<", capture, "> ", capture.offset, " ", found[group] == capture))
            end
        end
        return join_texts(texts, "; ")
    end
    function describe_matches(pattern::Regex, text::String)::String
        texts = String[]
        for found in eachmatch(pattern, text)
            push!(texts, describe_match(found))
            if length(texts) > 40
                break
            end
        end
        return join_texts(texts, " / ")
    end
    function describe_error(call::F)::String where {F}
        try
            return call()
        catch exception
            if exception isa ErrorException
                return string("error: ", exception.msg)
            end
            rethrow()
        end
    end
    function run_search(pattern::Regex, text::String)::String
        size = ncodeunits(text)
        found = string(describe_match(match(pattern, text)), " ", occursin(pattern, text))
        if size == 0
            return found
        end
        first = thisind(text, 1 + div(size, 3))
        last = thisind(text, size - div(size, 5))
        return string(found, " | ", describe_match(match(pattern, SubString(text, first, last))), " | ", describe_match(match(pattern, text, first)))
    end
    function run_pattern(text::String)::String
        parts = split(text, '\\x01')
        pattern = make_expression(String(parts[1]), String(parts[2]))
        results = String[string(pattern, " ", pattern == make_expression(String(parts[1]), String(parts[2])))]
        for part in parts[3:end]
            content = String(chop(part; head = 1, tail = 0))
            push!(results, describe_error(() -> run_search(pattern, content)))
            if startswith(part, "+")
                push!(results, describe_error(() -> describe_matches(pattern, content)))
            else
                push!(results, "")
            end
        end
        return join_texts(results, "\\x02")
    end
    """
# PCRE2 without the parts of it that have other results than its own rules: its machine code finds no match of `(ab|b)\w{2}` in `xbcd`, one optimization finds none of `.+\R` in "ab\r", and another one leaves out
# places of a text with bytes that are no character when the pattern starts with `.*`. The search for the first possible place finds no match of `(abc|b\1*)` in "b". Without it PCRE2 needs much more time, so
# `NEEDS_EACH_PLACE` switches it off for one call.
const MAKE_EXACT_EXPRESSION = """
    const NEEDS_EACH_PLACE = Ref(false)
    function make_expression(pattern::String, flags::String)
        expression = Regex(pattern, flags)
        Base.PCRE.free_re(expression.regex)
        options = expression.compile_options | Base.PCRE.NO_AUTO_POSSESS | Base.PCRE.NO_DOTSTAR_ANCHOR
        expression.regex = Base.PCRE.compile(pattern, NEEDS_EACH_PLACE[] ? options | Base.PCRE.NO_START_OPTIMIZE : options)
        return expression
    end
    """

# The functions for texts that take a pattern. A call has a pattern, its flags, a second pattern, a text that names groups, a limit and the texts, with a `\1` between them. An answer has more than one result, with a `\3` between them.
const PATTERN_TEXT_PROGRAM = """
    function describe_call(call::F)::String where {F}
        try
            return string(call())
        catch exception
            if exception isa ErrorException
                return string("error: ", exception.msg)
            elseif exception isa ArgumentError
                return string("argument: ", exception.msg)
            end
            rethrow()
        end
    end
    function describe_parts(parts::Vector{SubString{String}})::String
        texts = String[]
        for part in parts
            push!(texts, string("<", part, ">"))
        end
        return join_texts(texts, "")
    end
    function run_text_functions(pattern::Regex, text::S, limit::Int)::String where {S}
        size = ncodeunits(text)
        middle = thisind(text, 1 + div(size, 2))
        results = String[
            describe_call(() -> string(findfirst(pattern, text), " ", findnext(pattern, text, middle), " ", findnext(pattern, text, size + 1))),
            describe_call(() -> string(findall(pattern, text), " ", findall(pattern, text; overlap = true))),
            describe_call(() -> string(count(pattern, text), " ", count(pattern, text; overlap = true))),
            describe_call(() -> string(startswith(text, pattern), " <", chopprefix(text, pattern), ">")),
            describe_call(() -> string(endswith(text, pattern), " <", chopsuffix(text, pattern), ">")),
            describe_call(() -> string(describe_parts(split(text, pattern)), " ", describe_parts(split(text, pattern; limit, keepempty = false)))),
            describe_call(() -> string(describe_parts(collect(eachsplit(text, pattern))), " ", describe_parts(collect(eachsplit(text, pattern; limit, keepempty = false))))),
            describe_call(() -> replace(text, pattern => "<->")),
            describe_call(() -> replace(text, pattern => '#'; count = limit)),
            describe_call(() -> replace(text, pattern => part -> string("[", length(part), "]")))]
        return join_texts(results, "\\x03")
    end
    function run_replacements(pattern::Regex, other::Regex, change::SubstitutionString{String}, text::S, limit::Int)::String where {S}
        results = String[
            describe_call(() -> replace(text, pattern => change)),
            describe_call(() -> replace(text, "a" => change)),
            describe_call(() -> replace(text, pattern => change, 'a' => "_", other => SubstitutionString("<\\\\0>"); count = 2 * limit + 1))]
        return join_texts(results, "\\x03")
    end
    function run_pattern(text::String)::String
        parts = split(text, '\\x01')
        pattern = make_expression(String(parts[1]), String(parts[2]))
        other = make_expression(String(parts[3]), "")
        change = SubstitutionString(String(parts[4]))
        limit = parse(Int, String(parts[5]))
        results = String[string(repr(change), " ", change, " ", length(change), " ", ncodeunits(change))]
        for part in parts[6:end]
            content = String(part)
            first = thisind(content, 1 + div(ncodeunits(content), 4))
            last = thisind(content, ncodeunits(content) - div(ncodeunits(content), 5))
            push!(results, run_text_functions(pattern, content, limit))
            push!(results, run_replacements(pattern, other, change, content, limit))
            push!(results, string(run_text_functions(pattern, SubString(content, first, last), limit), "\\x03", run_replacements(pattern, other, change, SubString(content, first, last), limit)))
        end
        return join_texts(results, "\\x02")
    end
    """

"Literals between three quotes and literals with more than one line."
const PATTERN_LITERALS = ["r\"\"\"a \"b\" c\"\"\"", "r\"\"\"^([a-z]+) [ ]+   # 1. word\n    ([0-9]+)   # 2. number\n    \"\"\"x", "r\"\"\"\n    a\n      b\\n\n    \"\"\"", "r\"a\n    b\"",
                          "r\"[a-z] # one\n    \\d\"x", "r\"\"\"\\\"c\\\\\\\\\"\"\"", "r\"\"\"\"a\" \"\"\"", "r\"\"\"\n    \"\"\"", "r\"\"\"(A) \$x|\\\$\"\"\"i"]
const LITERAL_PROGRAM = join("run_literal_$index(text::String)::String = describe_match(match($literal, text))\n" for (index, literal) in enumerate(PATTERN_LITERALS))

compile_patterns(; settings...) = compile_program(string(PATTERN_LIBRARY, TEXT_FUNCTIONS, MAKE_EXPRESSION, PATTERN_PROGRAM, LITERAL_PROGRAM); starts = RUN_FUNCTIONS, settings...)
compile_pattern_texts(; settings...) = compile_program(string(PATTERN_LIBRARY, TEXT_FUNCTIONS, MAKE_EXPRESSION, PATTERN_TEXT_PROGRAM); starts = RUN_FUNCTIONS, settings...)
const STOCK_PATTERNS = define_in_julia(string(TEXT_FUNCTIONS, MAKE_EXPRESSION, PATTERN_PROGRAM, LITERAL_PROGRAM))
const EXACT_PATTERNS = define_in_julia(string(TEXT_FUNCTIONS, MAKE_EXACT_EXPRESSION, PATTERN_PROGRAM))
const EXACT_PATTERN_TEXTS = define_in_julia(string(TEXT_FUNCTIONS, MAKE_EXACT_EXPRESSION, PATTERN_TEXT_PROGRAM))

"The text of a search that has too many ways."
const LIMIT_TEXT = "error: PCRE.exec error: match limit exceeded"
"The start of the error for a form of Julia that the library does not have."
const MISSING_FORM = "Giulia has no "

# The random patterns

"An item of a random pattern: its text, and a function that draws a text which the item finds in most cases."
struct PatternItem
    text::String
    draw::Function
end

const SMALL_ITEMS = [("a", ["a"]), ("b", ["b"]), ("ab", ["ab"]), ("k", ["k", "K", "\u212a"]), ("é", ["é", "É"]), ("0", ["0"]), (" ", [" "]), ("-", ["-"]), ("\\.", ["."]), ("\\n", ["\n"]), ("\\x41", ["A", "a"]), (".", ["a", "é", "\r", "😀"]),
                     ("\\w", ["a", "Z", "_", "9", "é", "日"]), ("\\W", [" ", "-", "÷"]), ("\\d", ["0", "7", "٣"]), ("\\D", ["a", "."]), ("\\s", [" ", "\t", "\n", "\u85", "\u2028"]), ("\\S", ["a", "é", "."]), ("\\R", ["\n", "\r\n", "\r", "\u2028"]),
                     ("[ab]", ["a", "b"]), ("[^a]", ["b", "\n", "é", "😀"]), ("[a-k]", ["c", "k", "K"]), ("[^\\s:]", ["a", "é", "-"]), ("[\\w-]", ["a", "-", "é"]), ("[é-ü]", ["é", "ö", "Ö"]), ("[0-9]", ["3"]), ("[]a]", ["]", "a"]), ("[^\"\\\\]", ["a", "é"]),
                     ("[[:alpha:]_]", ["a", "é", "_"]), ("[^[:lower:]]", ["A", "0"]), ("[\\W\\d]", ["1", " "]), ("\\Qa.b\\E", ["a.b"]),
                     ("[\\Qa-k]\\E0]", ["a", "-", "]", "0"]), ("[a-\\Qk.\\E]", ["c", "k", "."]), ("[^\\Q^a\\E-c\\E]", ["d", "é", "-"])]
const PLACES = ["^", "\$", "\\b", "\\B", "\\A", "\\z", "\\Z", "(?i)", "(?m)", "(?s)", "(?<=a)", "(?<!a)", "(?<=\\s|ab)", "(?<![\\w!])", "(?=b)", "(?!b)", "(?=.*a)", "(?!\\d+)", "(?#a note)", "(?<=(?:ab){2}|^)"]
const REPEATS = [("*", 0:4), ("+", 1:4), ("?", 0:1), ("{2}", 2:2), ("{1,3}", 1:3), ("{,2}", 0:2), ("{2,}", 2:4)]
const LETTERS = ["a", "b", "ab", "k", "A", "K", "0", "9", " ", "\t", "\n", "\r", "_", "-", ".", ":", "\"", "\\", "(", "]", "é", "ß", "÷", "日", "٣", "\u2028", "\u212a", "😀"]
draw_letters(random, limit) = join(rand(random, LETTERS, rand(random, 0:limit)))

function draw_item(random, depth)
    choice = rand(random, 1:100)
    if depth == 0 || choice <= 20
        text, samples = rand(random, SMALL_ITEMS)
        return PatternItem(text, () -> rand(random, samples))
    elseif choice <= 45
        first, second = draw_item(random, depth - 1), draw_item(random, depth - 1)
        return PatternItem(first.text * second.text, () -> first.draw() * second.draw())
    elseif choice <= 65
        # One character or a group can stand before a repeat, and `ab*` repeats only the `b`.
        item, (sign, counts), kind = draw_item(random, depth - 1), rand(random, REPEATS), rand(random, ("", "", "", "?", "+"))
        is_group = length(item.text) > 1
        return PatternItem(string(is_group ? rand(random, ("(", "(?:")) : "", item.text, is_group ? ")" : "", sign, kind), () -> join(item.draw() for _ in 1:rand(random, counts)))
    elseif choice <= 80
        first, second = draw_item(random, depth - 1), draw_item(random, depth - 1)
        return PatternItem(string(rand(random, ("(", "(", "(?:", "(?<n>", "(?>")), first.text, "|", second.text, ")"), () -> rand(random, Bool) ? first.draw() : second.draw())
    elseif choice <= 92
        item, place = draw_item(random, depth - 1), rand(random, PLACES)
        return PatternItem(rand(random) < 0.7 ? place * item.text : item.text * place, item.draw)
    elseif choice <= 96
        item = draw_item(random, depth - 1)
        return PatternItem("($(item.text))\\1", () -> repeat(item.draw(), 2))
    end
    item = draw_item(random, depth - 1)
    return PatternItem(string(rand(random, ("(?i:", "(?s-m:", "(?x: ", "(?=", "(?!")), item.text, ")"), item.draw)
end

"A part of a pattern that is wrong, or that changes how the pattern reads its rest."
const WRONG_PARTS = ["(", ")", "[", "]", "+", "**", "{3,1}", "{1", "\\", "(?", "(?<", "(?<1>a)", "(?z)", "[z-a]", "[a-\\d]", "[[:foo:]]", "\\y", "\\8", "\\x{110000}", "(?<=a+)", "a{65536}", "\\K", "\\p{L}", "(?R)", "(?|a|b)", "(*UTF)"]

"A random text for an item: letters, or what the item finds between letters. Some texts have a byte that belongs to no character, and some are long."
function draw_pattern_text(random, item::PatternItem)
    choice = rand(random)
    choice < 0.15 && return draw_letters(random, 12)
    choice < 0.18 && return join(rand(random, rand(random, (["a", "b"], ["a", "a", "k", "é"], ["a"])), rand(random, 30:200)))
    text = join(string(rand(random, Bool) ? draw_letters(random, 3) : "", item.draw()) for _ in 1:rand(random, 1:3)) * draw_letters(random, 2)
    (rand(random) < 0.9 || isempty(text)) && return text
    bytes = Vector{UInt8}(text)
    bytes[rand(random, eachindex(bytes))] = rand(random, 0x80:0xff)
    return String(bytes)
end

make_pattern_call(pattern, flags, texts) = join([pattern; flags; [string(isvalid(text) ? "+" : "-", text) for text in texts]], "\1")

"Words at the start of a pattern that say what ends a line."
const LINE_WORDS = ["(*CRLF)", "(*ANYCRLF)", "(*ANY)", "(*CR)", "(*LF)", "(*NUL)", "(*UTF)(*CRLF)", "(*BSR_ANYCRLF)"]

"A call for a random pattern with some texts."
function draw_pattern_call(random, text_count)
    item = draw_item(random, 3)
    text = item.text
    if rand(random) < 0.15
        text = string(rand(random, LINE_WORDS), text)
    end
    if rand(random) < 0.08
        place = rand(random, 0:length(text))
        text = string(first(text, place), rand(random, WRONG_PARTS), chop(text; head = place, tail = 0))
    end
    flags = rand(random, ("", "", "", "i", "m", "s", "x", "im", "sx"))
    return make_pattern_call(text, flags, [draw_pattern_text(random, item) for _ in 1:text_count])
end

"Texts of `replace` that name groups. Some of them are wrong."
const CHANGES = [raw"<\0>", raw"\1", raw"\2|", raw"\g<n>!", raw"\g<1>-\g<0>", raw"\\ \n\x41\u00e9", "é", "a\"\n", raw"a\0b\1c", raw"\\0", raw"\U1f600", raw"\g0", raw"\g<", raw"\g<>", raw"\g<n", raw"\g<x>", raw"\9", raw"\101", raw"\x", raw"\u", raw"\q", "\\"]

"A call of the functions for texts, with a random pattern. All texts are right: with a byte that belongs to no character, a search of Julia can start behind this byte, also when it must start at the start of the text."
function draw_pattern_text_call(random, text_count)
    item, other = draw_item(random, 3), draw_item(random, 1)
    texts = filter(isvalid, [draw_pattern_text(random, item) for _ in 1:text_count])
    return join([item.text; rand(random, ("", "", "", "i", "m", "s", "x")); other.text; rand(random, CHANGES[1:(rand(random) < 0.8 ? 11 : end)]); string(rand(random, 0:3)); texts], "\1")
end

"""
Whether an answer of the library has the results of stock Julia. A result can be the limit of the steps in only one of the two, because each engine counts its own steps: PCRE2
stops where the library finds in fewer steps that there is no match, and the other way round. All other results of such an answer are still equal.
"""
function has_equal_results(stock, own)
    stock_results, own_results = split(stock, '\3'), split(own, '\3')
    return length(stock_results) == length(own_results) && all(((first, second),) -> first == second || LIMIT_TEXT in (first, second), zip(stock_results, own_results))
end

"The answer of a module with `MAKE_EXACT_EXPRESSION` to a call that looks for a match at each place of a text."
function search_each_place(program_module, call)
    program_module.NEEDS_EACH_PLACE[] = true
    try
        return run_in_julia(program_module, "run_pattern", call)
    finally
        program_module.NEEDS_EACH_PLACE[] = false
    end
end

"The name of the cause in `known-differences.tsv` for a difference that only the line start of PCRE2 10.50 makes."
const LINE_START_CAUSE = "line-start-of-pcre2-10.50"

"The version of the PCRE2 that stock Julia uses, such as `10.49 2026-10-21`."
function read_pcre_version()
    bytes = zeros(UInt8, 64)
    ccall((:pcre2_config_8, Base.PCRE.PCRE_LIB), Cint, (UInt32, Ptr{UInt8}), 11, bytes)  # 11 is `PCRE2_CONFIG_VERSION`
    return GC.@preserve bytes unsafe_string(pointer(bytes))
end

"""
A pattern with another form for each `^` that finds the start of a line, or `nothing` when the pattern has none or when its first word does not set the line ends to `(*ANY)` or `(*ANYCRLF)`.
In PCRE2, `\\v` finds one character of each line end of `(*ANY)`.
"""
function write_line_starts(pattern, flags)
    word = match(r"^(?:\(\*UTF8?\))?\(\*(ANY|ANYCRLF)\)", pattern)
    word === nothing && return nothing
    line_start = string(raw"(?:\A|(?<=\v)", word[1] == "ANY" ? "" : raw"(?<![\x0b\x0c\x85\u2028\u2029])", raw"(?!\z))")
    text, modes, count = word.match, ['m' in flags], 0
    # The parts of a pattern that can have a `^` which finds no line start, the parts that change the flag `m`, and each other character.
    for part in eachmatch(r"\\Q.*?(?:\\E|$)|\\.|\[\^?\]?(?:\[:\^?\w+:\]|\\.|[^\]\\])*\]|\(\?#[^)]*\)|\(\?([a-z]*)(?:-([a-z]*))?([:)])|."s, SubString(pattern, ncodeunits(word.match) + 1))
        if part[3] !== nothing
            part[3] == ":" && push!(modes, modes[end])
            modes[end] = (modes[end] || 'm' in part[1]) && !('m' in something(part[2], ""))
        elseif startswith(part.match, '(') && !startswith(part.match, "(?#")
            push!(modes, modes[end])
        elseif part.match == ")"
            length(modes) > 1 && pop!(modes)
        end
        is_line_start = part.match == "^" && modes[end]
        count += is_line_start
        text = string(text, is_line_start ? line_start : part.match)
    end
    return count == 0 ? nothing : text
end

"""
The cause of a difference in the answer `own` of Giulia for the place `place` of a call, or `""`. PCRE2 10.50 finds no line start directly behind a line end when a search starts there and the line ends are those of `(*ANY)` or
`(*ANYCRLF)` ([issue 1209](https://github.com/PCRE2Project/pcre2/issues/1209)). The difference has this cause when stock Julia gives the answer of Giulia for the same pattern with its line starts in another form.
"""
function find_pattern_cause(program_module, call, place, own; version = read_pcre_version())
    pattern, flags, rest = split(call, '\1'; limit = 3)
    other_pattern = startswith(version, "10.50") && place > 1 && isdefined(program_module, :NEEDS_EACH_PLACE) ? write_line_starts(pattern, flags) : nothing
    other_pattern === nothing && return ""
    outcome, text = search_each_place(program_module, join([other_pattern, flags, rest], '\1'))
    return outcome == Giulia.passed && has_equal_results(split(text, '\2')[place], own) ? LINE_START_CAUSE : ""
end

"""
Compare the calls with stock Julia. `first_text` is the place of the first text in a call, and each text has `answers_of_text` answers. Return the number of the patterns and of the answers, where a text has one for `match` and one for `eachmatch`, of the answers with a match, of the patterns that both refuse, of those that both refuse with different texts, of those with
a form that the library does not have, of the answers with a stop at the limit of the steps in only one of the two and of the calls that end at the limit of the time and are slow in Julia too, of the differences, and of those of them that only the line start of PCRE2 10.50 makes. The first differences are in the output. A pattern with two faults is refused with
different texts, because the library can name the other one.
"""
function compare_pattern_calls(program, program_module, calls; first_text = 3, answers_of_text = 2)
    patterns, answers, found, wrong, other_texts, missing, limited, different, line_starts = 0, 0, 0, 0, 0, 0, 0, 0, 0
    function report(call, stock, own, cause = "")
        different += 1
        line_starts += cause == LINE_START_CAUSE
        (different <= 10 || !isempty(cause)) && println(repr(split(call, '\1')[1:2]), "\n  stock Julia: ", replace(stock, '\3' => " | "), "\n  Giulia:      ", replace(own, '\3' => " | "), isempty(cause) ? "" : "\n  the cause: $cause")
    end
    for (call, result) in zip(calls, run_calls(program, ["run_pattern" => call for call in calls]; time_limit = 60.0))
        julia_time = @elapsed (outcome, stock_text, exception) = run_in_julia(program_module, "run_pattern", call)
        patterns += 1
        if outcome == result.outcome == Giulia.passed && program_module !== STOCK_PATTERNS && !all(splat(has_equal_results), zip(split(stock_text, '\2'), split(result.text, '\2')))
            outcome, stock_text, exception = search_each_place(program_module, call)
        end
        if startswith(result.text, MISSING_FORM)
            missing += 1
        elseif result.outcome == Giulia.time_over && julia_time > 1
            # Repeats in repeats, such as `(((?:\w){2,}){2,})\1`, need very many steps in each engine, and PCRE2 ends many of these searches at its limit of the steps.
            limited += 1
        elseif outcome != Giulia.passed || result.outcome != Giulia.passed
            is_wrong_in_both = outcome == result.outcome && all(startswith("PCRE compilation error: "), (stock_text, result.text))
            is_wrong_in_both ? (wrong += 1; other_texts += stock_text != result.text) : report(call, "$outcome $stock_text", "$(result.outcome) $(result.text)")
        else
            parts = split(call, '\1')
            for (place, (stock, own)) in enumerate(zip(split(stock_text, '\2'), split(result.text, '\2')))
                answers += 1
                found += contains(stock, '<')
                stock != own && has_equal_results(stock, own) && (limited += 1; continue)
                stock == own || report(call, string(repr(place == 1 ? parts[3:(first_text - 1)] : parts[first_text + (place - 2) ÷ answers_of_text]), " ", stock), own, find_pattern_cause(program_module, call, place, own))
            end
        end
    end
    return (; patterns, answers, found, wrong, other_texts, missing, limited, different, line_starts)
end

const COMPILED_PATTERNS = compile_patterns()
const COMPILED_PATTERN_TEXTS = compile_pattern_texts()
compare_pattern_texts(random, count) = compare_pattern_calls(COMPILED_PATTERN_TEXTS, EXACT_PATTERN_TEXTS, [draw_pattern_text_call(random, 6) for _ in 1:count]; first_text = 6, answers_of_text = 3)
compare_patterns(random, count) = compare_pattern_calls(COMPILED_PATTERNS, EXACT_PATTERNS, [draw_pattern_call(random, 8) for _ in 1:count])

"A round of the kind `patterns`: the searches with some random patterns, and the functions for texts with some others."
compare_pattern_round(random, search_count, text_count) = map(+, compare_patterns(random, search_count), compare_pattern_texts(random, text_count))
