# `VersionNumber`: the versions of programs and packages. Stock Julia runs the same calls with its own type.

using Random: Xoshiro

load_helpers("LibraryCalls")

const VERSION_LIBRARY = CALL_LIBRARY * read_groups("version.gl")

const VERSION_FUNCTIONS = """
    function describe_version(version::VersionNumber)::String
        fields = string(version.major, " ", version.minor, " ", version.patch, " ", version.prerelease, " ", version.build)
        return string(version, " ", repr(version), " ", fields)
    end
    function try_version(make::F)::String where {F}
        try
            return describe_version(make())
        catch exception
            return string(typeof(exception), ": ", sprint(showerror, exception))
        end
    end
    function read_versions(texts::Vector{String})::String
        return join([try_version(() -> VersionNumber(text)) for text in texts], "\\n")
    end
    function compare_versions(texts::Vector{String})::String
        versions = [VersionNumber(text) for text in texts]
        answers = String[]
        for a in versions, b in versions
            push!(answers, string(a < b, a <= b, a == b, isequal(a, b), isless(a, b), cmp(a, b), hash(a) == hash(b)))
        end
        return string(join(answers, "\\n"), sort(versions), minimum(versions), maximum(versions))
    end
    """

const VERSION_TEXTS = [
    "1.7.0", "1.7", "1", "v1.7", "V1", "v", "", " 1.0", "1.0 ", "1.0.0.0", "1.", "1.a", ".1", "1..2", "01.02.03", "4294967295", "4294967296", "99999999999.a!", "∞", "4294967295.4294967295.4294967295+",
    "1.0-", "1.0+", "1.0-+", "1.0-+x", "1.0+x", "1.0-rc1", "1.0rc1", "1rc1.2", "1.0-rc.1", "1.0-1", "1.0--1", "1.0-01", "1.0-rc.01+win.64", "1.0-rc1-", "1.0+a..b", "1.0-a.", "1.0-.a", "1.0+1.a",
    "1.0-99999999999999999999", "1.0-é", "1.0+é", "é", "1.0\n", "1.0\n\n", "1.0-rc1\n", "1.0-rc\n1", "1.0-\n", "1.0_1", "1.0+a+b", "1.0-RC1+B"]

const ORDERED_VERSIONS = ["1.0-", "1.0-0", "1.0-1", "1.0-1.2", "1.0-1.a", "1.0-10", "1.0-a", "1.0-a.0", "1.0-a.b", "1.0-ab", "1.0-rc1", "1.0", "1.0.0", "1.0+0", "1.0+1.1", "1.0+a", "1.0+a.1", "1.0-rc1+a", "1.0-rc1+",
                          "1.0+", "1.0.1", "1.1-a", "1.1", "2.0-", "0.9", "0.0.1", "∞"]

const VERSION_CALLS = [
    "VersionNumber(1, 7, 0)", "VersionNumber(1, 7)", "VersionNumber(1)", "VersionNumber(0x01, Int32(2), UInt64(3))", "VersionNumber(true)", "VersionNumber(-1)", "VersionNumber(1, -1)", "VersionNumber(1 << 40)",
    "VersionNumber(1, 2, 3, (\"rc\", 1))", "VersionNumber(1, 2, 3, (\"rc\",), (\"b\", 0x05))", "VersionNumber(1, 2, 3, (), (1,))", "VersionNumber(1, 2, 3, (\"\",))", "VersionNumber(1, 2, 3, (), (\"\",))",
    "VersionNumber(1, 2, 3, (\"\",), (\"\",))", "VersionNumber(1, 2, 3, (\"\", \"a\"))", "VersionNumber(1, 2, 3, (), (\"\", \"a\"))", "VersionNumber(1, 2, 3, (\"1\",))", "VersionNumber(1, 2, 3, (\"a.b\",))",
    "VersionNumber(1, 2, 3, (), (\"é\",))", "VersionNumber(1, 2, 3, (-1,))", "VersionNumber(1, 2, 3, (SubString(\"abc\", 2), true))",
    "VersionNumber((1, 2))", "VersionNumber((1, 2, 3, (\"rc\",)))", "VersionNumber(VersionNumber(1, 2))", "VersionNumber(SubString(\"a1.2\", 2))", "typemax(VersionNumber)", "typemin(VersionNumber)"]

describe_wrong_version(text) = "ArgumentError: ArgumentError: invalid version string: $text"
describe_large_number(digits) = "OverflowError: OverflowError: overflow parsing $(repr(digits))"

# Julia 1.14.0-rc2 reads a version without a regular expression (JuliaLang/julia#65834), and Giulia follows it. An older Julia gives another answer for five kinds of calls, so these have
# a fixed answer here, and each other call has the answer of the Julia that runs. The kinds are:
# - a text with `ſ` or with the sign of Kelvin, or with a digit of another script
# - a text with a character of more than one byte before the first `+`. The new code of Julia cuts this character and throws a StringIndexError. Here it is a wrong text like each other one.
# - a text with a number that is too large and with another fault: the build comes first, then the numbers, then the pre-release
# - a part with a new line at its end
const CHANGED_TEXTS = [
    [text => describe_wrong_version(text) for text in ["1.0-\u017f", "1.0-\u212a", "1.0+\u212a", "1.0\u017f", "1.\u0661", "1.0-\u0661", "\u0661+a", "1.0é+a", "é+", "1.0-é+a", "1.0-a\u212a+b", "1é+1+1"]];
    ["4294967296_" => describe_large_number("4294967296"), "4294967296é" => describe_large_number("4294967296"), "1.4294967296é" => describe_large_number("4294967296"),
     "1.0_+99999999999999999999" => describe_large_number("99999999999999999999"), "4294967296+99999999999999999999" => describe_large_number("99999999999999999999")]]
const CHANGED_CALLS = [
    "VersionNumber(1, 2, 3, ($(repr(part)),))" => "ArgumentError: ArgumentError: invalid pre-release identifier: $(repr(part))" for part in ["rc\n", "\n", "\u212a", "a\u017f"]]
const CHANGED_BUILDS = [
    "VersionNumber(1, 2, 3, (), ($(repr(part)),))" => "ArgumentError: ArgumentError: invalid build identifier: $(repr(part))" for part in ["b\n", "\n", "\u212a"]]

# In Giulia the call gives its own answer, and in stock Julia the fixed one.
const CHANGED_IN_GIULIA = """
    function give_changed(make::F, answer::String)::String where {F}
        return try_version(make)
    end
    """
const CHANGED_IN_JULIA = "give_changed(make, answer) = answer\n"

"Whether a character of more than one byte stands before the first `+` of a text."
function has_wide_character_before_plus(text)
    plus = findfirst('+', text)
    return plus !== nothing && plus > 1 && !isascii(text[prevind(text, plus)])
end

"A text that looks like a version, from random parts."
function make_version_text(random)
    parts = ["0", "1", "2", "10", "a", "rc", "Z", "-", ".", ".", "+", "v", "é", "_", "\n"]
    start = join(rand(random, 0:3, rand(random, 1:3)), ".")
    return start * join(rand(random, parts, rand(random, 0:5)))
end

@testset "a version from a text, from numbers and from parts" begin
    random = Xoshiro(17)
    texts = [VERSION_TEXTS; [make_version_text(random) for _ in 1:400]]
    wide_texts = filter(has_wide_character_before_plus, texts)
    @test length(wide_texts) > 3
    changed_calls = ["VersionNumber($(repr(text)))" => answer for (text, answer) in [CHANGED_TEXTS; [text => describe_wrong_version(text) for text in wide_texts]]]
    bodies = [["return read_versions($(repr(part)))" for part in Iterators.partition(setdiff(texts, wide_texts), 50)]; ["return try_version(() -> $call)" for call in VERSION_CALLS];
              ["return give_changed(() -> $call, $(repr(answer)))" for (call, answer) in [changed_calls; CHANGED_CALLS; CHANGED_BUILDS]]]
    @test compare_bodies(VERSION_LIBRARY * CHANGED_IN_GIULIA, VERSION_FUNCTIONS, bodies; julia_head = CHANGED_IN_JULIA) == []
end

@testset "the order of versions" begin
    random = Xoshiro(18)
    texts = filter(text -> !has_wide_character_before_plus(text) && tryparse(VersionNumber, text) !== nothing, [make_version_text(random) for _ in 1:200])
    @test length(texts) > 40
    bodies = ["return compare_versions($(repr(ORDERED_VERSIONS)))"; ["return compare_versions($(repr(part)))" for part in Iterators.partition(texts, 20)]]
    @test compare_bodies(VERSION_LIBRARY, VERSION_FUNCTIONS, bodies) == []
end
