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
    is_missing_name(name, list) = startswith(list, "(a =") && name == "(:a, :b, :c)" || list == "(;)" && occursin(r"^\(:[ab]", name) && !occursin("1", name) && name != "(:a, :a)"
    calls = ["show_many($hide($name), $other($list))" for name in names for list in lists if !is_missing_name(name, list) for (hide, other) in (("", ""), ("hide", "hide"), ("", "hide"), ("hide", ""))]
    append!(calls, ["show_loop([:a, :b, :a], 1)", "show_loop([:a, :last], 1)", "show_loop([:x, :y, :z], hide(\"a\"))", "show_order((:a, :b))", "show_order((:a, :a))", "show_order((:a, 1))", "show_order(hide((:a,)))"])
    @test find_call_differences(COMPUTED_NAMES, calls) == []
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

@testset "a name that the values do not have, and a name with a comma, end the run" begin
    calls = ["show_many((:a, :c), (a = 1, b = 2))", "show_one(Symbol(\"a,b\"), 1)"]
    @test last.(find_call_differences(COMPUTED_NAMES, calls)) ==
          ["no part of the tuple has the name c, its names are a,b", "a part of a tuple with the name `a,b` is not in the language yet, because the name has a comma"]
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
