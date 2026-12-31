# `VersionNumber`: the versions of programs and packages. Stock Julia runs the same calls with its own type.

using Random: Xoshiro

load_helpers("LibraryCalls")

const VERSION_LIBRARY = CALL_LIBRARY * read_groups("version.gl")

const VERSION_FUNCTIONS = """
    function describe_version(version::VersionNumber)::String
        fields = string(version.major, " ", version.minor, " ", version.patch, " ", version.prerelease, " ", version.build)
        return string(version, " ", repr(version), " ", fields, " ", hash(version), " ", hash(version, UInt64(7)))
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
    "1.0-99999999999999999999", "1.0-é", "1.0+é", "é", "1.0-\u017f", "1.0-\u212a", "1.0\n", "1.0\n\n", "1.0-rc1\n", "1.0-rc\n1", "1.0-\n", "1.0_1", "1.0+a+b", "1.0-RC1+B"]

const ORDERED_VERSIONS = ["1.0-", "1.0-0", "1.0-1", "1.0-1.2", "1.0-1.a", "1.0-10", "1.0-a", "1.0-a.0", "1.0-a.b", "1.0-ab", "1.0-rc1", "1.0", "1.0.0", "1.0+0", "1.0+1.1", "1.0+a", "1.0+a.1", "1.0-rc1+a", "1.0-rc1+",
                          "1.0+", "1.0.1", "1.1-a", "1.1", "2.0-", "0.9", "0.0.1", "∞"]

const VERSION_CALLS = [
    "VersionNumber(1, 7, 0)", "VersionNumber(1, 7)", "VersionNumber(1)", "VersionNumber(0x01, Int32(2), UInt64(3))", "VersionNumber(true)", "VersionNumber(-1)", "VersionNumber(1, -1)", "VersionNumber(1 << 40)",
    "VersionNumber(1, 2, 3, (\"rc\", 1))", "VersionNumber(1, 2, 3, (\"rc\",), (\"b\", 0x05))", "VersionNumber(1, 2, 3, (), (1,))", "VersionNumber(1, 2, 3, (\"\",))", "VersionNumber(1, 2, 3, (), (\"\",))",
    "VersionNumber(1, 2, 3, (\"\",), (\"\",))", "VersionNumber(1, 2, 3, (\"\", \"a\"))", "VersionNumber(1, 2, 3, (), (\"\", \"a\"))", "VersionNumber(1, 2, 3, (\"1\",))", "VersionNumber(1, 2, 3, (\"a.b\",))",
    "VersionNumber(1, 2, 3, (\"rc\\n\",))", "VersionNumber(1, 2, 3, (\"\\n\",))", "VersionNumber(1, 2, 3, (), (\"é\",))", "VersionNumber(1, 2, 3, (-1,))", "VersionNumber(1, 2, 3, (SubString(\"abc\", 2), true))",
    "VersionNumber((1, 2))", "VersionNumber((1, 2, 3, (\"rc\",)))", "VersionNumber(VersionNumber(1, 2))", "VersionNumber(SubString(\"a1.2\", 2))", "typemax(VersionNumber)", "typemin(VersionNumber)"]

"A text that looks like a version, from random parts."
function make_version_text(random)
    parts = ["0", "1", "2", "10", "a", "rc", "Z", "-", ".", ".", "+", "v", "é", "_", "\n"]
    start = join(rand(random, 0:3, rand(random, 1:3)), ".")
    return start * join(rand(random, parts, rand(random, 0:5)))
end

@testset "a version from a text, from numbers and from parts" begin
    random = Xoshiro(17)
    texts = [VERSION_TEXTS; [make_version_text(random) for _ in 1:400]]
    bodies = [["return read_versions($(repr(part)))" for part in Iterators.partition(texts, 50)]; ["return try_version(() -> $call)" for call in VERSION_CALLS]]
    @test compare_bodies(VERSION_LIBRARY, VERSION_FUNCTIONS, bodies) == []
end

@testset "the order of versions" begin
    random = Xoshiro(18)
    texts = filter(text -> tryparse(VersionNumber, text) !== nothing, [make_version_text(random) for _ in 1:200])
    @test length(texts) > 40
    bodies = ["return compare_versions($(repr(ORDERED_VERSIONS)))"; ["return compare_versions($(repr(part)))" for part in Iterators.partition(texts, 20)]]
    @test compare_bodies(VERSION_LIBRARY, VERSION_FUNCTIONS, bodies) == []
end
