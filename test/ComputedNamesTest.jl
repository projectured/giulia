# `NamedTuple{names}(values)`: a tuple whose names only the run knows, as the themes and the projections of an editor make them. Each call is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const COMPUTED_NAMES = """
    struct Style
        size::Int
        note::Any
    end
    struct Held
        options::NamedTuple
        name::Symbol
    end
    function hide(value::Any)::Any
        return value
    end
    function name_one(name::Symbol, value)
        return NamedTuple{(name,)}((value,))
    end
    function name_many(names, values)
        return NamedTuple{names}(values)
    end
    function constrain(name::Symbol, value)
        if value === nothing
            return NamedTuple()
        end
        return NamedTuple{(name,)}((value,))
    end
    function show_tuple(options::NamedTuple)::String
        text = string(options, " ", length(options))
        for part in options
            text = string(text, " ", part)
        end
        return text
    end
    function show_one(name::Symbol, value)::String
        options = NamedTuple{(name,)}((value,))
        return string(options, " ", getfield(options, name) === value, " ", options[1] === value, " ", isdefined(options, name), " ", isdefined(options, :other), " ", options isa NamedTuple)
    end
    function show_two(first::Symbol, second::Symbol, value, other)::String
        options = NamedTuple{(first, second)}((value, other))
        return string(options, " ", options[first] === value, " ", options[second] === other)
    end
    function show_many(names, values)::String
        return show_tuple(NamedTuple{names}(values))
    end
    function show_constrained(name::Symbol, value)::String
        return show_tuple(constrain(name, value))
    end
    function show_joined(name::Symbol, value)::String
        options = (size = 1, note = "a")
        joined = (; options..., NamedTuple{(name,)}((value,))...)
        return string(show_tuple(joined), " ", joined.size, " ", joined.note)
    end
    function take_keywords(; size = 1, note = nothing)
        return string(size, " ", note)
    end
    function show_keywords(name::Symbol, value)::String
        return take_keywords(; NamedTuple{(name,)}((value,))...)
    end
    function show_equal(name::Symbol, value)::String
        options = NamedTuple{(name,)}((value,))
        return string(options == (size = 1,), " ", options === NamedTuple{(name,)}((value,)), " ", options isa @NamedTuple{size::Int}, " ", hide(options) == hide((size = value,)))
    end
    function show_held(name::Symbol, value)::String
        held = Held(NamedTuple{(name,)}((value,)), name)
        kept = Any[NamedTuple{(held.name,)}((held.options[1],)), held.options]
        return string(held.options, " ", kept[1] === kept[2], " ", length(kept))
    end
    function show_loop(names, value)::String
        text = ""
        for name in names
            options = NamedTuple{(name, :last)}((value, name))
            text = string(text, options, options.last)
        end
        return text
    end
    function show_order(names)::String
        steps = String[]
        options = NamedTuple{note(steps, "names", names)}(note(steps, "values", (1, 2)))
        return string(options, steps[1], length(steps))
    end
    function note(steps::Vector{String}, step::String, value)
        push!(steps, step)
        return value
    end
    """
const NAMED_VALUES = ["1", "2.5", "\"x\"", "nothing", "true", "'a'", ":name", "UInt8(7)", "Style(1, \"a\")", "[1]", "Any[1, \"x\"]", "(1, \"b\")", "(a = 1,)", "Int"]

@testset "a tuple gets a name that only the run knows" begin
    calls = ["$name($hide($part), $hide($value))" for name in ("show_one", "show_constrained", "show_joined", "show_held") for part in (":size", ":note", ":_b1", ":push!") for value in NAMED_VALUES for hide in ("", "hide")]
    append!(calls, ["show_keywords($part, $value)" for part in (":size", ":note") for value in NAMED_VALUES])
    append!(calls, ["show_equal($part, $value)" for part in (":size", ":note") for value in ("1", "2", "1.0", "\"x\"", "hide(1)")])
    append!(calls, ["show_two($first, $second, $value, $(reverse(NAMED_VALUES)[place]))" for (first, second) in ((":a", ":b"), (":b", ":a"), (":a", ":a")) for (place, value) in enumerate(NAMED_VALUES)])
    @test find_call_differences(COMPUTED_NAMES, calls) == []
end

@testset "a tuple gets a list of names that only the run knows" begin
    lists = ["(1, 2)", "(1, \"x\")", "[1, 2]", "Any[1, nothing]", "\"ab\"", "(a = 1, b = 2)", "(b = 1, c = 3, a = \"x\")", "()", "(1,)", "(1, 2, 3)", "5", "'a'", "(;)", "Int[]"]
    names = ["(:a, :b)", "(:b, :a)", "(:a,)", "()", "(:a, :a)", "(:a, :b, :c)", "(:a, 1)", "(1, :a)", "(\"a\",)", "5", ":a", "(a = :b,)"]
    calls = ["show_many($hide($name), $other($list))" for name in names for list in lists for (hide, other) in (("", ""), ("hide", "hide"), ("", "hide"), ("hide", ""))]
    append!(calls, ["show_loop([:a, :b, :a], 1)", "show_loop([:a, :last], 1)", "show_loop([:x, :y, :z], hide(\"a\"))", "show_order((:a, :b))", "show_order((:a, :a))", "show_order((:a, 1))", "show_order(hide((:a,)))"])
    @test find_call_differences(COMPUTED_NAMES, calls) == []
end

@testset "a print of a tuple with a name that is no word" begin
    names = ["a b", "1", "end", "", "x.y", "+", "=>", "é", "日", "a\\nb", "true", "Int", "@a", "a!", "\\\"", "#", "var", ":", "...", "..", ".", "\\\$", "\\\$=", "\\\\", "a\\\\", "a\\\\b", "a\\\\\\\"b", "&&", ".&&", "||", "=", "==", ".=",
             ".+", ".:=", ":=", "::", "'", "a'", "!", "?", "->", "-->", ".->", "+₁", "÷=", "⊻=", ".⊻=", "⊻", "<:", ">>>=", "nothing", "public", "where", "in", "isa", "mutable", "function", "begin", "a.b", "1a", "a1", "_", "\\u301"]
    calls = ["string($show(NamedTuple{(Symbol(\"$name\"), :last)}((1, \"x\"))))" for name in names for show in ("", "repr", "hide")]
    append!(calls, ["string(getfield(NamedTuple{(Symbol(\"$name\"),)}((1,)), Symbol(\"$name\")))" for name in names])
    # The name of the type stands in the text of an exception, and there an operator is no plain name.
    append!(calls, ["show_type_error(NamedTuple{(Symbol(\"$name\"), :last)}((1, \"x\")))" for name in names])
    program = COMPUTED_NAMES * """
        function show_type_error(value)::String
            try
                return string(hide(value)::Int)
            catch exception
                io = IOBuffer()
                showerror(io, exception)
                return String(Base.take!(io))
            end
        end
        """
    @test find_call_differences(program, calls) == []
end

# The library for Giulia. Stock Julia has its own functions.
const MERGE_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]), "\n")
const MERGED = COMPUTED_NAMES * """
    struct Address
        scheme::String
        host::Union{Nothing,String}
        path::String
    end
    # The functions of an editor that use the form.
    function with_object_field(object::NamedTuple, name::Symbol, value)
        return merge(object, NamedTuple{(name,)}((value,)))
    end
    function find_pieces(address::Address)
        return NamedTuple{(:scheme, :host, :path)}((address.scheme, address.host, address.path))
    end
    function change_piece(address::Address, piece::Symbol, value)::String
        pieces = merge(find_pieces(address), NamedTuple{(piece,)}((value,)))
        if piece === :path && value !== nothing && pieces.host === nothing
            pieces = merge(pieces, (; host = ""))
        end
        return string(pieces, " ", pieces.host === nothing, " ", length(pieces))
    end
    function read_theme(names, theme, changes...)
        values = Any[]
        for name in names
            if haskey(theme, name)
                push!(values, theme[name])
            else
                push!(values, nothing)
            end
        end
        return merge(NamedTuple{names}(values), changes...)
    end
    """

"The calls of a program with the library whose result is not that of stock Julia."
function find_merge_differences(calls)
    text, runs = make_call_program(MERGED, calls)
    @test find_errors(ask_about(MERGE_LIBRARY * text)) == []
    return [calls[parse(Int, chopprefix(call, "run_"))] => (expected, result.text) for ((call, _), expected, result) in find_differences(text, runs; known_text = MERGE_LIBRARY)]
end

@testset "merge of tuples with names" begin
    tuples = ["(a = 1, b = 2)", "(b = 3,)", "(c = \"x\", a = nothing)", "(;)", "NamedTuple()", "constrain(:b, 5)", "constrain(:d, nothing)", "name_many((:b, :a), [1, 2])"]
    calls = ["string($call, \" \", typeof($call))" for first in tuples[1:4] for call in ["merge($first)"; ["merge($first, $other)" for other in tuples[1:4]]]]
    append!(calls, ["string(merge($hide($first), $hide($other)))" for first in tuples for other in tuples for hide in ("", "hide")])
    append!(calls, ["string(merge($first, $second, $third))" for first in tuples[1:6] for second in tuples[2:4] for third in tuples[3:7]], ["string(merge($(join(tuples, ", "))))", "string(merge(Dict(:a => 1), Dict(:b => 2))[:b])"])
    append!(calls, ["string(with_object_field((a = 1, b = \"b\"), $name, $value))" for name in (":a", ":b", ":c") for value in NAMED_VALUES])
    append!(calls, ["change_piece(Address(\"http\", $host, \"/a\"), $piece, $value)" for host in ("nothing", "\"h\"") for piece in (":scheme", ":host", ":path", ":port") for value in ("nothing", "\"x\"", "8080")])
    append!(calls, ["string(read_theme((:a, :b), (a = 1, c = 2)))", "string(read_theme((:b, :a), (a = 1, b = 2), (b = 5, d = 1)))", "string(read_theme((), (;), (;)))"])
    # A list of pairs behind a tuple with names. Its last value wins for a name that it has two times.
    pairs_of = ["Dict(:b => 2)", "[:b => 2, :a => 3, :b => 4]", "Any[:d => nothing, (:a, 5)]", "Any[]", "()"]
    append!(calls, ["string(merge($hide($first), $hide($others)))" for first in tuples[1:4] for others in pairs_of for hide in ("", "hide")])
    @test find_merge_differences(calls) == []
end

@testset "wrong names and wrong counts give the exceptions of Julia" begin
    program = COMPUTED_NAMES * """
        function show_exception(names, values)::String
            try
                return string(NamedTuple{names}(values))
            catch exception
                if exception isa ErrorException
                    return exception.msg
                elseif exception isa TypeError
                    io = IOBuffer()
                    showerror(io, exception)
                    return String(Base.take!(io))
                end
                return string(typeof(exception))
            end
        end
        """
    calls = ["show_exception($names, $values)" for names in ("(:a, :a)", "(:b, :a, :b)", "(:a, 1)", "(1, :a)", "(:a, :a, 1)", "(1, :a, :a)", "(:a, nothing)", "(:a,)", "()", ":a", "5", "(a = :b,)") for values in ("(1, 2)", "[1]", "()", "\"abc\"")]
    # The field `func` of the exception is `typeassert`, and in Julia it is `NamedTuple`.
    drop_place(text) = replace(text, r"in NamedTuple, in names?, |in typeassert, " => "")
    text, runs = make_call_program(program, calls)
    results = run_calls(compile_program(text), runs)
    in_julia = define_in_julia(text)
    @test [call => result.text for (call, run, result) in zip(calls, runs, results) if drop_place(result.text) != drop_place(run_in_julia(in_julia, run...)[2])] == []
end

@testset "a name that the values do not have throws, and a name with a comma ends the run" begin
    calls = ["show_many((:a, :c), (a = 1, b = 2))", "show_one(Symbol(\"a,b\"), 1)"]
    @test last.(find_call_differences(COMPUTED_NAMES, calls)) ==
          ["a part of a tuple with the name `a,b` is not in the language yet, because the name has a comma"]
end

@testset "a statement can make a tuple that nobody uses" begin
    forms = ["NamedTuple{(:a, :b)}((1, 2))", "NamedTuple{names}(values)", "NamedTuple()", "Tuple(values)", "Tuple([1, 2])"]
    definitions = join("function make_$index(names, values)\n $form\n return $index\nend\n" for (index, form) in enumerate(forms))
    calls = ["string(make_$index(hide($names), hide($values)))" for index in eachindex(forms) for (names, values) in (("(:a, :b)", "(1, 2)"), ("(:a, :a)", "(1, 2)"), ("(:a, :b)", "(1,)"))]
    @test find_call_differences(COMPUTED_NAMES * definitions, calls) == []
end

@testset "a wrong form of the names is an error" begin
    messages(line, arguments = "names, values") = unique(last.(find_errors(ask_about("function run($arguments)\n return $line\nend"))))
    read_messages(line) = [last(split(text, "`: "; limit = 2)) for text in unique(CompilerInJulia.read_definitions("function run(names, values)\n return $line\nend", CompilerInJulia.make_names()).error_messages)]
    form = "`NamedTuple{names}` needs one list with the values, as in `NamedTuple{names}((3, 4))`"
    for (line, expected) in ("NamedTuple{names}()" => form, "NamedTuple{names}(1, 2)" => form, "NamedTuple{names}(; a = 1)" => form, "NamedTuple(values)" => CompilerInJulia.NAMED_TUPLES_ARE)
        @test (line, read_messages(line)) == (line, [expected])
    end
    @test messages("NamedTuple{names}((1,))", "names::Symbol") == ["`NamedTuple{names}` needs a tuple of symbols, names gives Symbol"]
    @test messages("NamedTuple{(names,)}((1,))", "names::Int") == ["`NamedTuple{names}` needs a tuple of symbols, the value gives Tuple{Int}"]
    @test messages("NamedTuple{(:a,)}(values)", "values::Nothing") == ["the list of `NamedTuple{names}` needs a tuple, a pair, an array, a text, a character or a number, values gives Nothing"]
end
