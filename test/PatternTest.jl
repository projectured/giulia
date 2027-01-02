# The regular expressions of the library: the patterns of the editor and random patterns give the results of stock Julia, also for texts with bytes that belong to no character.
# The comparison `patterns` of `run-comparisons.jl` takes more random patterns.

load_helpers("PatternComparison")

# Each pattern of the editor with a text that it finds. The first ones are those that the start of the editor needs.
const EDITOR_PATTERNS = [
    raw"^[A-Za-z_][A-Za-z0-9_]*$" => "item_1", raw"&(lt|gt|quot|apos|amp|#[0-9]+|#x[0-9A-Fa-f]+);" => "a &lt; b &#x4F; &#12;", raw"^[ \t]*[-*+][ \t]+(.*)$" => "  - an item", raw"^[ \t]*\d+[.)][ \t]+(.*)$" => " 12. an item",
    raw"^!!![ \t]+(\w+)(?:[ \t]+\"(.*)\")?[ \t]*$" => "!!! note \"A title\" ", raw"^(#{1,6})[ \t]+(.*?)[ \t]*#*[ \t]*$" => "## A heading ##", raw"^[ \t]*(`{3,})[ \t]*([^`]*)$" => "```` julia", raw"^([-*+])(?:(\s+)(.*))?$" => "-  item",
    raw"^(\d+|#)([.)])(?:(\s+)(.*))?$" => "#. item", raw"^:([^:\s][^:]*):(?:\s+(.*))?$" => ":field name: a value", raw"^(\w+)(?:\s+(.*))?$" => "word and more", raw"^participant\s+(\w+)(?:\s+as\s+(.+))?$" => "participant A as Alice",
    raw"^(\w+)\s*(-->>|->>|--x|-x|--\)|-\)|-->|->)\s*(\w+)\s*:\s*(.*)$" => "Alice-->>Bob: hello", raw"^[Nn]ote\s+(over|left of|right of)\s+(\w+)(?:\s*,\s*(\w+))?\s*:\s*(.*)$" => "Note over A, B: text",
    raw"^flowchart\s+(TD|TB|BT|LR|RL)$" => "flowchart LR", raw"^pie(\s+showData)?(?:\s+title\s+(.*))?$" => "pie showData title Pets", raw"<br\s*/?>" => "a<br />b<br>",
    raw"^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(\.\d+)?(Z|[+-]\d{2}:?\d{2})?$" => "2026-12-27T10:15:30.25+01:00", raw"^\s*\d+:\s+\+(\*?)\S+\s+(\d+)/\d+x(\d+)/\d+\+(-?\d+)\+(-?\d+)" => " 0: +*eDP-1 2880/344x1800/215+0+-20  eDP-1",
    raw"(?:^|\n)Xft\.dpi:\s*(\d+(?:\.\d+)?)" => "a: 1\nXft.dpi:\t192.5\n", raw"'color-scheme': <uint32 (\d+)>" => "{'color-scheme': <uint32 1>}", raw"'accent-color': <\(([-+\d.eE]+), ([-+\d.eE]+), ([-+\d.eE]+)\)>" => "'accent-color': <(0.2, 1e-3, 0.9)>",
    raw"\(\s*([^()]+?)\s*\)\s*$" => "Mean ( of all ) ", raw"^([A-Z]+)([1-9][0-9]*)$" => "AB12", raw"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@(?: (.*))?$" => "@@ -1,7 +2 @@ function f()", raw"queue capacity" => "the queue capacity", raw"33\.5" => "33.5",
    raw"(?<comment>#.*)|(?<string>\"(?:[^\"\\]|\\.)*\"?)|(?<char>'(?:[^'\\]|\\.)')|(?<operator>::|[&|<>=!+\-*/^%÷∈≤≥≠]+)|(?<symbol>:[A-Za-z_][A-Za-z0-9_!]*)|(?<number>\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|(?<word>[A-Za-z_][A-Za-z0-9_!]*)" =>
        "f(x::Int) = x ≤ 1.5e3 ? \"a\\\"b\" : :name # end", raw"^#{1,6}[ \t]+" => "### A", raw"^[ \t]*```" => "  ```julia", raw"^:?-+:?$" => ":---:", raw"^[ \t]*(`{3,})[ \t]*$" => " ``` ", raw"\s" => "a b\tc", raw"^>[ ]?" => "> quote",
    raw"^subgraph\s+(\w+)(.*)$" => "subgraph one [title]", raw"[\"\[\](){}|]" => "a[\"b\"]{c}", raw"^\w+" => "word more", raw"^state\s+\"([^\"]*)\"\s+as\s+(\w+)$" => "state \"a b\" as s1", raw"^note\s+(left|right)\s+of\s+(\w+)\s*:\s*(.*)$" => "note left of S : text",
    raw"^title(?:\s+(.*))?$" => "title  A title", raw"^\"([^\"]*)\"\s*:\s*(\S+)$" => "\"Dogs\" : 38.5", raw"^expects " => "expects a", raw"^\.\. _(.+):\s*$" => ".. _a target: ", raw"^\.\. \|([^|]+)\|\s+(.*)$" => ".. |name| image:: a.png",
    raw"^\.\. \[([^\]]+)\]\s*(.*)$" => ".. [CIT2002] A text", raw"^\.\. ([a-zA-Z0-9_+:.-]+)::\s*(.*)$" => ".. code-block:: julia", raw"^\s*:([^:\s][^:]*):(?:\s+(.*))?$" => "   :width: 200", raw"^(?:\.\.\s+)?([a-zA-Z0-9_+:.-]+)::\s*(.*)$" => ".. py:func:: f",
    raw"^([^(\s]+)(?:\(([^)]*)\))?$" => "name(a, b)", raw"^[a-zA-Z0-9_+.-]+$" => "a+b.c-d", raw"^(.*?)\s*<([^>]*)>$" => "A text <https://a.b>", raw"(?<=[a-z0-9])(?=[A-Z])" => "camelCaseName", raw"[^a-z0-9]+" => "A name: b", raw"^\d+\. " => "12. text",
    raw"\s+" => "a  b\n\tc", raw"^.*?(?<=[\w`)\]]{2})[.!?](?=\s+[A-Z`*_(\[])" => "It is so. The next one.", raw"\(.*" => "f(x) = 1", raw"\*\*Kind:\*\*\s*([a-z]+)" => "**Kind:** guide", raw"\*\*For:\*\*\s*([a-z, ]+?)\s*(?:·|$)" => "**For:** users, agents · x",
    raw"^\s*#+\s*" => " ## a", raw"^(.*?[.!?])(?=\s|$)" => "One v1.2 line. Two.", raw"([a-z0-9])([A-Z])" => "aBcD", raw"([A-Z]+)([A-Z][a-z])" => "HTTPServer", raw"[^A-Za-z0-9]+" => "a - b", raw"[/:\\]" => "C:\\a/b", raw"\n\s*\n" => "a\n \n\nb",
    raw"^(\S+?)\s*\.\.\s*(\S+)$" => "1 .. 10", raw"\s*\R\s*" => "a \r\n  b\nc", raw"\R" => "a\r\nb\rc\u2028", raw"\s*\n\s*" => "a \n\n b", raw"(?:\b[A-Za-z_][A-Za-z0-9_]*\.)+(?=[A-Za-z_])" => "Base.Threads.Atomic{Core.Int}", raw"Theme$" => "DarkTheme",
    raw"^(?:([A-Za-z][A-Za-z0-9+.\-]*):)?(?://([^/?#]*))?([^?#]*)(?:\?([^#]*))?(?:#(.*))?$" => "https://a.b:80/c/d?e=f&g#h\n", raw"^(.*)\.([^.\[\]]*)$" => "a.b[1].name", raw"^\.([^.\[\]]+)" => ".name[2]", raw"^\[([1-9][0-9]*)\]" => "[12].a",
    raw"^[A-Za-z][A-Za-z0-9+.\-]*:" => "file:/a", raw" \(\d+\)$" => "copy (12)", raw"[A-Za-z_][A-Za-z0-9_!]*\." => "Main.a!.b", raw"^#([0-9a-fA-F]{6})([0-9a-fA-F]{2})?$" => "#12aBcF80", raw"[A-Z][a-z0-9]*|[a-z0-9]+" => "makeHTMLText2",
    raw"(.+): (.+)" => "a: b: c", raw"\e\[[0-?]*[ -/]*[@-~]|\e\][^\a\e]*(?:\a|\e\\)|\e[()*+][0-9A-Za-z@]|\e[@-Z\\-_]" => "\e[1;31mred\e[0m \e]0;title\a \e(B \eM", raw"(?<=\.)\s" => "a. b.\nc", raw"\.so(\.|$)" => "libz.so.1 a.so",
    raw"built \d{4}-\d{2}-\d{2} \d{2}:\d{2} by ProjecturedBuilder" => "built 2026-12-27 10:15 by ProjecturedBuilder", raw"\(NEEDED\)\s+Shared library: \[([^\]]+)\]" => " (NEEDED)  Shared library: [libc.so.6]", raw"^(licen[cs]e|copying|notice)" => "LICENSE.md",
    raw"include\(\"\.\./\.\./\.\./(source/[^\"]+)\"\)" => "include(\"../../../source/a/B.jl\")", raw"\"fonts\"\s*:\s*\[\s*\"([^\"]+)\"" => "{\"fonts\": [ \"a.ttf\"]}", raw"(?im)^mcp-session-id:\s*(\S+)" => "a: b\r\nMcp-Session-Id: 12-ab\r\n", raw"[ (]" => "f (x)",
    raw"@init_(?:library|executable|file)_product\(\s*\w+\s*,\s*\"([^\"]+)\"" => "@init_library_product( libz, \"lib/libz.so\")", raw"(?m)^\s*([\d.]+) s\s+✓ (\S+)" => "  12.5 s  ✓ Package\n 3 s ✓ B", raw"(?m)^MEASUREMENT (.+): (\S+)$" => "a\nMEASUREMENT the time: 12\nb",
    raw"(?m)^\s*@compile_ahead\b" => "a\n  @compile_ahead begin", raw"(?m)^\s*@compile_ahead\s*$" => "@compile_ahead\n\nb", raw"^#=.*?=#\s*" => "#= note =#  a =#", raw"\)\s*#[^)]*$" => "f(x) # a note", raw"([(,]\s*)[A-Za-z_]\w*\s*=(?!=)" => "f(a = 1, b == 2, c=3)"]
const FLAGS_OF_PATTERNS = Dict(raw"<br\s*/?>" => "i", raw"(?:^|\n)Xft\.dpi:\s*(\d+(?:\.\d+)?)" => "i", raw"^(licen[cs]e|copying|notice)" => "i", raw"^(?:([A-Za-z][A-Za-z0-9+.\-]*):)?(?://([^/?#]*))?([^?#]*)(?:\?([^#]*))?(?:#(.*))?$" => "s")

"The text with a few changes: a character that goes away, that comes two times, that becomes another one, or a random byte."
function change_text(random, text)
    bytes = Vector{UInt8}(text)
    for _ in 1:rand(random, 0:3)
        isempty(bytes) && break
        place, change = rand(random, eachindex(bytes)), rand(random, 1:9)
        change <= 3 ? deleteat!(bytes, place) : change <= 5 ? insert!(bytes, place, bytes[place]) : change <= 8 ? splice!(bytes, place, codeunits(rand(random, LETTERS))) : (bytes[place] = rand(random, 0x02:0xff))
    end
    return String(bytes)
end

@testset "the patterns of the editor" begin
    random = MersenneTwister(1)
    calls = [make_pattern_call(pattern, get(FLAGS_OF_PATTERNS, pattern, ""), [text; "a line\n$text\nanother"; [change_text(random, text) for _ in 1:100]]) for (pattern, text) in EDITOR_PATTERNS]
    @test all(((pattern, text),) -> occursin(Regex(pattern, get(FLAGS_OF_PATTERNS, pattern, "")), text), EDITOR_PATTERNS)
    (; found, wrong, limited, different) = compare_pattern_calls(COMPILED_PATTERNS, STOCK_PATTERNS, calls)
    @test (; wrong, limited, different) == (; wrong = 0, limited = 0, different = 0)
    @test found > 10_000
end

@testset "random patterns" begin
    (; found, wrong, other_texts, missing, different) = compare_patterns(MersenneTwister(1), 4000)
    @test (; other_texts, different) == (; other_texts = 0, different = 0)
    @test found > 30_000 && wrong > 100 && missing > 20
end

@testset "random patterns in the functions for texts" begin
    (; found, limited, different) = compare_pattern_texts(MersenneTwister(1), 300)
    @test different == 0 && limited < 10
    @test found > 3_000
end

# The lines of the editor with `replace` and `split`, and the ends of what a text with groups can have.
@testset "chosen calls of the functions for texts" begin
    make_call(pattern, change, texts...; flags = "", other = "b") = join([pattern, flags, other, change, "2", texts...], "\1")
    calls = [make_call(raw"([A-Z]+)([A-Z][a-z])", raw"\1 \2", "HTTPServerName"), make_call(raw"(?<=[a-z0-9])(?=[A-Z])", "_", "camelCaseName", "a"), make_call(raw"\s*\R\s*", " ", "a \r\n  b\nc", ""), make_call(raw"(?<=\.)\s", "", "One. Two. Three"),
             make_call("", raw"<\0>", "", "aé", "abab"), make_call("a*", raw"\0\0", "baac", "aaa"), make_call(raw"(a)|(b)", raw"[\1\2]", "abc"), make_call("(?<n>b)?", raw"\g<n>\g<1>\g<0>", "abc"), make_call(raw"\w+$", "", "one two", "one two\n"),
             make_call("a|ab", "", "ab", "xab"), make_call("^a", "", "aaa"; flags = "m"), make_call("k", raw"\u212a", "K\u212ak"; flags = "i"), make_call("(a)", raw"\\1\1\\", "a"), make_call("a", raw"\1", "a"), make_call("a", raw"\g<b>", "a"), make_call("a", raw"\x", "a"),
             make_call("x"^3, "", "x"^1000, "a"^300)]
    (; found, different) = compare_pattern_calls(COMPILED_PATTERN_TEXTS, EXACT_PATTERN_TEXTS, calls; first_text = 6, answers_of_text = 3)
    @test different == 0
    @test found > length(calls)
end

# Each match needs the `.` of `a.b`, which the text does not have. After 1,000 tries the library looks for such a text that each match needs, so it finds that there is no match. PCRE2 goes on to its limit of 10,000,000 steps.
@testset "a search that stops at the limit of the steps in only one of the two" begin
    call = join([raw"(?:(?:\w)+)*\R\s\Qa.b\E", "i", "b", "<>", "2", "ab"^30], "\1")
    (; answers, limited, different) = compare_pattern_calls(COMPILED_PATTERN_TEXTS, EXACT_PATTERN_TEXTS, [call]; first_text = 6, answers_of_text = 3)
    @test (; answers, limited, different) == (; answers = 4, limited = 3, different = 0)
    parts = split(only(run_calls(COMPILED_PATTERN_TEXTS, ["run_pattern" => call])).text, '\2')
    @test startswith(parts[2], "nothing nothing nothing\3") && !contains(parts[2], LIMIT_TEXT)
    @test has_equal_results("a\3$LIMIT_TEXT\3c", "a\3b\3c") && has_equal_results("a\3b", "a\3$LIMIT_TEXT")
    @test !has_equal_results("a\3$LIMIT_TEXT\3c", "a\3b\3d") && !has_equal_results("a\3b", "a") && !has_equal_results("a", "b")
end

# The lines between three quotes lose their common spaces before the pattern is read, and a pattern between two quotes keeps the spaces of its lines.
@testset "a literal of a pattern with more than one line" begin
    texts = ["a \"b\" c", "ab  12", "a\n  b\n\n", "a\n    b", "a1", "\"c\\", "\"a\" ", "", "a \$"]
    calls = ["run_literal_$index" => text for index in eachindex(PATTERN_LITERALS) for text in texts]
    results = [(result.outcome, result.text) for result in run_calls(COMPILED_PATTERNS, calls)]
    @test [call => result for (call, result) in zip(calls, results) if result != run_in_julia(STOCK_PATTERNS, call...)[1:2]] == []
    @test Set(name for ((name, _), (_, text)) in zip(calls, results) if text != "nothing") == Set(first.(calls))
end

# Places where the engine or PCRE2 had a fault, and the ends of what a pattern can have.
@testset "chosen patterns" begin
    calls = [("a*?", "", ["aaa", ""]), ("(?:a|)*?", "", ["aab"]), (raw"(ab|b)\w{2}", "", ["xbcd", "abcd"]), (raw".+\R", "", ["ab\r", "ab\r\n"]), (raw"(abc|b\1*)", "", ["b", "ab"]), (raw"(\S{0,2}){1,3}(\.|.)*+b", "", ["a"^200 * "b" * "a"^100]), ("(a|b)+c", "", ["ab"^20_000 * "c"]),
             ("(?:a?){3}?b", "", ["aab"]), (raw"^a$", "m", ["a\na\n", "\na", "a\r\na"]), (raw"a$", "", ["a\n", "a\n\n"]), (raw"a\Z|b\z", "", ["a\n", "b\n", "b"]), (raw"(?<=a|bc)(?<!xa)\w", "", ["xab bcd"]), (raw"(a)?(b)?\2", "", ["abb", "b"]),
             ("k", "i", ["K\u212a"]), ("[^k]", "i", ["K\u212aa"]), ("ß", "i", ["ẞ"]), (raw"\bé\B", "", ["é éa"]), (raw"a b # note", "x", ["ab"]), (raw"[ab]\"\\", "", ["b\"\\"]), ("", "", ["", "aé"]), (raw"(?i)a(?-i)b", "", ["Ab AB"]), (raw"\x{1F600}|\u00e9|\101|\e", "", ["😀éA\e"]),
             ("(a{1,2}){2,3}", "", ["aaaaaaa"]), ("(?>a+)b|a", "", ["aaab", "aaa"]), ("(?<x>a)(b)(?<y>c)?", "", ["ab"]),
             (raw"(*CRLF)^((?>(?>Proxy-)?Authorization|(?>Set-)?Cookie): ).+$", "mi", ["Host: a\r\nCookie: b\nc\r\n\r\n", "Cookie: b\n", "x\nCookie: b"]), (raw"(*CRLF).+$", "m", ["a\rb\nc\r\nd", "\r\n\r\n"]), (raw"(*CR)^.$", "m", ["a\rb\nc\r\n"]), (raw"(*ANYCRLF)^.*$", "m", ["a\rb\nc\r\nd\u2028e"]),
             (raw"(*ANY)^.*$", "m", ["a\vb\u2028c\r\nd"]), (raw"(*NUL)^.$", "m", ["a\0b\nc"]), (raw"(*LF)a$", "", ["a\n", "a\r\n"]), (raw"(*UTF8)(*CRLF)a\Z", "", ["a\r\n", "a\n"]), (raw"(*BSR_ANYCRLF)\R", "", ["\v\r\n\u2028\r"]), ("(*CRLF)a # b\nc\r\nd", "x", ["ad"]),
             (raw"(*CRLF)[^\r]", "", ["\r\n\r\na"]), (raw"(*CRLF)[^\ra]", "", ["\r\n"]), (raw"(*ANYCRLF)\s$", "", ["\r\n"]), (raw"(*ANYCRLF)^\s*[^\r\n]+", "m", ["a\r\nb"])]
    (; found, different, line_starts) = compare_pattern_calls(COMPILED_PATTERNS, EXACT_PATTERNS, [make_pattern_call(call...) for call in calls])
    @test different == line_starts == (startswith(read_pcre_version(), "10.50") ? 1 : 0)
    @test found > length(calls)
end

@testset "a difference from the line start of PCRE2 10.50 has a name, and no other difference has it" begin
    # The pattern with another form of its line starts gives what the pattern itself gives, when PCRE2 finds each line start. So the answers of Giulia take the place of those of stock Julia here.
    random, checked = MersenneTwister(1), 0
    for _ in 1:600
        pattern, flags, texts... = split(draw_pattern_call(random, 8), '\1')
        pattern = string(rand(random, ("(*ANY)", "(*ANYCRLF)")), rand(random, ("^", "(?:^|b)", "\\s*^")), replace(pattern, r"^(\(\*\w+\))+" => ""))
        flags = 'm' in flags ? flags : string(flags, 'm')
        other = write_line_starts(pattern, flags)
        other === nothing && continue
        call, other_call = join([pattern, flags, texts...], '\1'), join([other, flags, texts...], '\1')
        (outcome, text), (other_outcome, other_text) = search_each_place(EXACT_PATTERNS, call), search_each_place(EXACT_PATTERNS, other_call)
        outcome == other_outcome == Giulia.passed || continue
        checked += 1
        startswith(read_pcre_version(), "10.50") && continue
        # A text with a `-` has bytes that belong to no character, and PCRE2 looks behind no such byte. Each text has two answers.
        @test all(startswith(texts[(place + 1) ÷ 2], '-') || has_equal_results(answer, other_answer) for (place, (answer, other_answer)) in enumerate(zip(split(text, '\2')[2:end], split(other_text, '\2')[2:end])))
    end
    @test checked > 300
    line_start = raw"(?:\A|(?<=\v)(?!\z))"
    @test write_line_starts(raw"(*ANY)^a[^b]\^\Q^\E(?-m)^(?m:^)^", "m") == "(*ANY)$(line_start)a[^b]\\^\\Q^\\E(?-m)^(?m:$line_start)^"
    @test write_line_starts("(*ANY)(?m)^|(a(?-m)b|^)^", "") == "(*ANY)(?m)$line_start|(a(?-m)b|^)$line_start"
    @test all(isnothing, (write_line_starts("^a", "m"), write_line_starts("(*CRLF)^a", "m"), write_line_starts("(*ANY)^a", ""), write_line_starts("(*ANY)[^a]", "m")))
    # The answers that stock Julia with PCRE2 10.50 and Giulia gave for the same call.
    call = make_pattern_call(raw"(*ANYCRLF)^.*$", "m", ["a\rb\nc\r\nd\u2028e"])
    own = "1 <a> Int64[] RegexMatch(\"a\") 0 Any[] true | 1 <c> Int64[] RegexMatch(\"c\") 0 Any[] | 5 <c> Int64[] RegexMatch(\"c\") 0 Any[]"
    find_cause(own; call = call, place = 2, version = "10.50 2026-12-01") = find_pattern_cause(EXACT_PATTERNS, call, place, own; version)
    @test find_cause(own) == LINE_START_CAUSE
    @testset "$name" for (name, cause) in ("PCRE2 has another version" => find_cause(own; version = "10.49 2026-10-21"), "a match begins at another place" => find_cause(replace(own, "5 <c>" => "4 <c>")),
            "a match has another group" => find_cause(replace(own, "0 Any[] true" => "1 [1] true")), "the print of the pattern differs" => find_cause(own; place = 1), "the pattern has no line start" => find_cause(own; call = replace(call, "^" => "")),
            "the line ends are those of Julia" => find_cause(own; call = replace(call, "(*ANYCRLF)" => "")))
        @test cause == ""
    end
end

@testset "a wrong pattern has the text and the offset of stock Julia" begin
    patterns = ["(a", "a)", "[a", "[z-a]", raw"[a-\d]", raw"[\w-a]", "[[:alpha:]-z]", raw"[\w-\x{110000}]", raw"[\w-\Qa\E]", "[[:foo:]]", "[:alpha:]", "[[.a.]]", "*a", "a**", "a{3,1}", "a{65536}", "(?", "(?z)", "(?<", "(?<>a)", "(?<1>a)", "(?<a", "(?<a>b)(?<a>c)", "(?<=a+)", "(?<=a|b*)c", "\\", "a\\", raw"\y", raw"(a)\2", raw"\x{110000}",
                "[a\\", "(?i", "(?#a", "((?:a)", "a|*"]
    (; wrong, other_texts, different) = compare_pattern_calls(COMPILED_PATTERNS, STOCK_PATTERNS, [make_pattern_call(pattern, "", [""]) for pattern in patterns])
    @test (; wrong, other_texts, different) == (; wrong = length(patterns), other_texts = 0, different = 0)
end

# In a set, each character between `\Q` and `\E` stands for itself, also `]`, `-` and `^`. A `\E` alone and a `\Q` right before a `\E` say nothing.
@testset "the sets with quoted parts are those of stock Julia" begin
    parts = ["a", "c", "-", "]", "^", raw"\Q", raw"\E", raw"\w", "[:alpha:]"]
    sets = ["[$(join(set))]" for count in 1:3 for set in Iterators.product(ntuple(_ -> parts, count)...)]
    chosen = [raw"(?<n>[(-\Qa.b\E)*|[]a]\W)", raw"[\Qa.b\E]+", raw"[a-\Qcx\E]+", raw"[\x41-\QD\E]+", raw"[+\Q--\E/]+", raw"[\Q\d\E]+", raw"[\Q\\E]+", raw"[\Qa\Q\E]+", raw"[\Q[:alpha:]\E]+", raw"[[:\Qalpha\E:]]", raw"[\Qa\E-\Qd\E-\Ex]+", raw"[^\Q\E\E\Q^]\E]+",
              raw"[\w-\E\ud800]", raw"[\w-\Q\ud800\E]", raw"[\w-\E\A]", raw"[\Qé\E-ü]+", raw"[a-\Q", raw"[a-\Qc", raw"[\Qa\E", raw"[\Q", raw"[\E"]
    random = MersenneTwister(1)
    longer = ["[$(join(rand(random, parts, rand(random, 4:7))))]" for _ in 1:600]
    calls = [make_pattern_call(pattern, flags, ["a-c ]^.b xQE\\ [:lph] +,/ ABCD 09_ éöü"]) for (pattern, flags) in [chosen .=> ""; sets .=> ""; longer .=> rand(random, ("", "i", "x"), length(longer))]]
    (; patterns, wrong, other_texts, missing, different) = compare_pattern_calls(COMPILED_PATTERNS, STOCK_PATTERNS, calls)
    @test (; patterns, other_texts, missing, different) == (; patterns = length(calls), other_texts = 0, missing = 0, different = 0)
    @test 100 < wrong < length(calls) ÷ 2
end

@testset "a form that the library does not have is an error" begin
    forms = [raw"\K" => raw"\K", raw"a\p{L}" => raw"\p", raw"\X" => raw"\X", raw"\h" => raw"\h", raw"\N" => raw"\N", raw"\G" => raw"\G", "(?R)" => "(?R", "(?1)" => "(?1", "(?|a|b)" => "(?|", "(*SKIP)a" => "(*SKIP)", "a(*CRLF)" => "(*", "(*CRLF" => "(*", "(?*a)" => "(?*", "(?<*a)" => "(?<*", "(a)(?(1)b)" => "(?(", "[[:punct:]]" => "[:punct:]"]
    results = run_calls(COMPILED_PATTERNS, ["run_pattern" => make_pattern_call(pattern, "", ["a"]) for (pattern, form) in forms])
    @test [result.text for result in results] == ["Giulia has no `$form` in a pattern" for (pattern, form) in forms]
    @test all(result -> result.exception == "ErrorException", results)
end

# PCRE2 counts other steps, so it can end such a search with a result.
@testset "a search with very many ways ends with the text of PCRE2" begin
    (result,) = run_calls(COMPILED_PATTERNS, ["run_pattern" => make_pattern_call(raw"(\w*?)*-b", "", ["a"^40 * " -b"])]; time_limit = 60.0)
    @test split(result.text, '\2')[2:end] == [LIMIT_TEXT, LIMIT_TEXT]
end
