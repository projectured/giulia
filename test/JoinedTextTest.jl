# The calls of `error` and `Symbol` with no value, with one value and with many values, which take the text that `string` makes of the values. Stock Julia runs the same program.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const JOINED_TEXT_TYPES = """
    struct Row
        size::Int
    end
    mutable struct Counter
        total::Int
    end
    # Its `show` changes the counter, so the text of a call says when the prints run.
    struct Noisy
        counter::Counter
    end
    function Base.show(io::IO, noisy::Noisy)
        noisy.counter.total += 1
        return print(io, "noisy", noisy.counter.total)
    end
    @noinline function hide(value)
        return Any[value][1]
    end
    function add!(counter::Counter)::Int
        counter.total += 10
        return counter.total
    end
    function choose(size::Int)::Int
        return size > 0 ? size : error("no size ", size)
    end
    """

"The values of a call, as a program writes them."
const JOINED_VALUES = ["", "1", "\"a\"", ":a", "nothing", "'c'", "1.5", "[1, 2]", "(1, \"a\")", "Row(2)", "Row", "hide(\"a\")", "hide(3)", "hide([1])", "SubString(\"abc\", 2)", "\"a \", 1", ":a, :_b", "\"a\", 'b', 1.5, nothing, :c, text",
                       "hide(:a), \"_\", hide(3)", "Row(1), \" is \", Row", "[1, 2], (1, \"a\")", "(\"a\", 1)...", "\"b\", (\"a\", 1)..."]

const JOINED_BODIES = [
    # The language does not know that a call with `...` never comes back.
    [endswith(values, "...") ? "error($values)\nreturn \"1\"" : "error($values)" for values in JOINED_VALUES];
    # `Symbol(value)` with one value of another type is not in the language.
    ["return repr(Symbol($values))" for values in [["\"a\"", "[1, 2], (1, \"a\")"]; JOINED_VALUES[findfirst(==("\"a \", 1"), JOINED_VALUES):end]]];
    ["return string(choose(3))", "return string(choose(-3))", "length(text) == 0 || error(\"no \", text)\nreturn \"1\"",
     "for i in 1:3\n    i == 2 && error(\"row \", i)\nend\nreturn \"1\"",
     "counter = Counter(0)\nnoisy = Noisy(counter)\nerror(noisy, \" \", add!(counter), \" \", noisy)",
     "counter = Counter(0)\nnoisy = Noisy(counter)\nreturn repr(Symbol(noisy, \" \", add!(counter), \" \", noisy))",
     "return repr(Symbol(\"f\", 2) === :f2)", "return repr(map(i -> Symbol(\"s\", i), [1, 2]))"]]

@testset "error and Symbol make their text from many values as stock Julia does" begin
    @test compare_bodies(CALL_LIBRARY, JOINED_TEXT_TYPES, JOINED_BODIES) == []
end
