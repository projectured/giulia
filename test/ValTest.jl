# `Val`: `describe(::Val{:dark})` takes only `Val(:dark)`, and `K` of `describe(::Val{K}) where {K}` is the value in the braces. Each call is compared with stock Julia, with a value in the
# text and with a value that only the run knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText", "TypeParameterComparison")

const VAL_METHODS = """
    struct Label
        size::Int
    end
    struct Theme
        color::Val
        count::Int
    end
    function hide(value::Any)::Any
        return value
    end
    function keep(value::Symbol)::Symbol
        return value
    end
    function keep(value::Int)::Int
        return value
    end
    function keep(value::Bool)::Bool
        return value
    end
    function describe(::Val{:dark})
        return "the dark one"
    end
    function describe(::Val{:light})
        return "the light one"
    end
    function describe(::Val{3})
        return "three"
    end
    function describe(::Val{-3})
        return "three below zero"
    end
    function describe(::Val{true})
        return "yes"
    end
    function describe(value::Val)
        return "another one"
    end
    function describe(value)
        return "no Val"
    end
    function get_value(::Val{K}) where {K}
        return K
    end
    function show_value(::Val{K}) where {K}
        return string("(", K, ")")
    end
    function test_value(::Val{K}, value) where {K}
        return K === value
    end
    function make_again(::Val{K}) where {K}
        return string(describe(Val{K}()), ", ", describe(Val(K)))
    end
    function get_same(::Val{K}, ::Val{K}) where {K}
        return "same"
    end
    function get_same(::Val, ::Val)
        return "different"
    end
    function take_both(::Val{K}, ::Type{T}, value::T) where {K,T}
        return string(K, " ", T === Int, " ", value)
    end
    function take_both(::Val{:dark}, type, value::String)
        return "dark with a text"
    end
    function measure(value::Union{Nothing,Val{:dark},Val{3}})
        if value === nothing
            return "nothing"
        end
        return "one of two"
    end
    function count_down(value::Val{:dark}, count::Int)::String
        if count == 0
            return "end"
        end
        return count_down(value, count - 1)
    end
    function count_down(value::Val{K}, count::Int)::String where {K}
        if count == 0
            return string("end of ", K)
        end
        return count_down(Val(K), count - 1)
    end
    function fill_value(::Val{K}, count::Int = 2; mark::String = "x") where {K}
        return string(K, count, mark)
    end
    function read_message(run)
        try
            return run()
        catch exception
            io = IOBuffer()
            showerror(io, exception)
            return get_first_line(String(Base.take!(io)))
        end
    end
    function get_first_line(text::String)
        bytes = UInt8[]
        for index in 1:ncodeunits(text)
            if codeunit(text, index) == 10
                break
            end
            push!(bytes, codeunit(text, index))
        end
        return String(copy(bytes))
    end
    function only_dark(::Val{:dark})
        return "only dark"
    end
    function find_dark(values::Vector)
        for index in 1:length(values)
            if values[index] === Val(:dark)
                return index
            end
        end
        return 0
    end
    """

const HELD_VALUES = [":dark", ":light", ":other", "3", "-3", "0", "4", "true", "false"]

@testset "a `Val` selects its method, in the text and in the run" begin
    calls = String[]
    for value in HELD_VALUES, made in ("Val($value)", "Val{$value}()", "Val(keep($value))", "Val(hide($value))", "hide(Val($value))")
        append!(calls, ["describe($made)", "string(get_value($made))", "show_value($made)", "string(test_value($made, $value))", "string(test_value($made, hide(:dark)))", "make_again($made)",
                        "get_same($made, Val(:dark))", "get_same($made, hide(Val($value)))", "count_down($made, 3)", "fill_value($made)", "fill_value($made, 4; mark = \"z\")",
                        "take_both($made, Int, 1)", "take_both($made, hide(Int), hide(1))"])
    end
    append!(calls, ["describe(1)", "describe(hide(:dark))", "measure(nothing)", "measure(Val(:dark))", "measure(Val(3))", "measure(hide(Val(3)))", "measure(hide(nothing))",
                    "take_both(Val(:dark), Int, \"x\")", "take_both(hide(Val(:dark)), hide(Int), \"x\")"])
    @test find_call_differences(VAL_METHODS, calls) == []
end

@testset "a `Val` as a value: `===`, a field, an array and the print" begin
    calls = String[]
    for value in HELD_VALUES, made in ("Val($value)", "Val(hide($value))", "hide(Val($value))")
        append!(calls, ["string($made)", "repr($made)", "string($made === Val(:dark))", "string($made === Val($value))", "string($made === hide(3))", "string($made isa Val)", "string(isbits($made))",
                        "string(ismutable($made))", "describe(Theme(Val($value), 1).color)", "string(Theme(Val($value), 1) === Theme(Val(:dark), 1))"])
    end
    append!(calls, ["string(find_dark(Any[1, Val(:light), Val(:dark)]))", "string(find_dark(Val[Val(:light), Val(3)]))", "repr(Any[Val(:dark), Val(3)])", "repr(Val[Val(:dark), Val(true)])",
                    "string(hide(1) isa Val)", "string(hide(:dark) isa Val)"])
    @test find_call_differences(VAL_METHODS, calls) == []
end

"Methods whose symbols are no names."
const SIGN_METHODS = """
    function find(::Val{Symbol("git+file")}, text::String)
        return "git"
    end
    function find(::Val{Symbol("end")}, text::String)
        return "a word of the language"
    end
    function find(::Val{Symbol("in")}, text::String)
        return "an operator that is a word"
    end
    function find(::Val{Symbol("==")}, text::String)
        return "an operator"
    end
    function find(::Val{Symbol("a b (c); :d")}, text::String)
        return "signs"
    end
    function find(::Val{Symbol("")}, text::String)
        return "empty"
    end
    function find(::Val{Symbol("dark")}, text::String)
        return "a name"
    end
    function find(::Val, text::String)
        return "another one"
    end
    function find_scheme(scheme::String)
        return find(Val(Symbol(scheme)), scheme)
    end
    function take_minus(::Val{Symbol("x-y")})
        return "minus"
    end
    """
const SIGN_TEXTS = ["git+file", "end", "in", "==", "+", "<:", "||", "true", "a b (c); :d", "", "dark", "http", "git+files"]

@testset "a symbol in the braces of a `Val` can have a text that is no name" begin
    calls = String[]
    for text in SIGN_TEXTS
        append!(calls, ["find_scheme(\"$text\")", "find(Val{Symbol(\"$text\")}(), \"\")", "find(hide(Val(Symbol(\"$text\"))), \"\")", "string(get_value(Val{Symbol(\"$text\")}()))", "repr(Val{Symbol(\"$text\")}())",
                        "string(Val{Symbol(\"$text\")}() === Val(Symbol(\"$text\")))"])
    end
    append!(calls, ["find(Val(:dark), \"\")", "find(Val{:dark}(), \"\")", "string(Val{Symbol(\"dark\")}() === Val(:dark))", "take_minus(hide(Val(Symbol(\"x-y\"))))", "string(hasmethod(take_minus, Tuple{Val{Symbol(\"x-y\")}}))",
                    "string(hasmethod(take_minus, Tuple{Val{Symbol(\"x+y\")}}))", "read_message(() -> take_minus(hide(Val(Symbol(\"x+y\")))))"])
    @test find_call_differences(VAL_METHODS * SIGN_METHODS, calls) == []
end

@testset "a call that no method takes names the value" begin
    texts = ["only_dark(hide(Val(:light)))" => "only_dark(::Val{:light})", "only_dark(Val(hide(3)))" => "only_dark(::Val{3})", "only_dark(hide(Val(true)))" => "only_dark(::Val{true})",
             "only_dark(hide(1))" => "only_dark(::Int64)"]
    text, runs = make_call_program(VAL_METHODS, ["read_message(() -> $call)" for (call, _) in texts])
    @test [result.text for result in run_calls(compile_program(text), runs)] == ["MethodError: no method matching $shown" for (_, shown) in texts]
end

@testset "`hasmethod` with a `Val` whose value is a variable" begin
    questions = """
        function asks_dark(name::Symbol)
            return hasmethod(only_dark, Tuple{Val{name}})
        end
        function asks_value(value)
            return hasmethod(only_dark, Tuple{Val{value}})
        end
        function asks_type(value)
            return hasmethod(only_dark, Tuple{typeof(value)})
        end
        function asks_parameter(::Val{K}) where {K}
            return hasmethod(only_dark, Tuple{Val{K}})
        end
        function asks_describe(name::Symbol)
            return hasmethod(describe, Tuple{Val{name}})
        end
        """
    calls = String["string(hasmethod(only_dark, Tuple{Val{:dark}}))", "string(hasmethod(only_dark, Tuple{Val{:light}}))", "string(asks_type(1))"]
    for value in (":dark", ":light")
        append!(calls, ["string(asks_dark($value))", "string(asks_describe($value))"])
    end
    for value in HELD_VALUES
        append!(calls, ["string(asks_value($value))", "string(asks_type(Val($value)))", "string(asks_parameter(Val($value)))", "string(asks_parameter(hide(Val($value))))"])
    end
    @test find_call_differences(VAL_METHODS * questions, calls) == []
end

const ASKED_METHODS = """
    function take_sized(::Val{K}, size::Int) where {K}
        return K
    end
    function take_dark(::Val{:dark}, size::Int)
        return size
    end
    function take_three(::Val{3}, size::Int)
        return size
    end
    function take_true(::Val{true}, size::Int)
        return size
    end
    function take_val(value::Val, size::Int)
        return size
    end
    function take_each(value, size)
        return size
    end
    function take_same(::Val{K}, ::Val{K}) where {K}
        return K
    end
    function take_type(::Type{T}, size::Int) where {T}
        return size
    end
    function take_label(::Type{Label}, size::Int)
        return size
    end
    function take_list(::Type{T}, items::Vector{Union{Nothing,T}}) where {T}
        return length(items)
    end
    function take_limited(::Type{T}, items::Vector{<:Integer}) where {T<:Integer}
        return length(items)
    end
    function take_equal(::Type{T}, value::T) where {T}
        return value
    end
    function take_kind(::Type{T}) where {T}
        return "each"
    end
    function take_kind(::Type{Label})
        return "Label"
    end
    function take_theme(theme::Val)
        return "each"
    end
    function take_theme(theme::Val{:dark})
        return "dark"
    end
    function take_mixed(::Val{:dark}, size::Int)
        return 1
    end
    function take_mixed(::Val{K}, size) where {K}
        return 2
    end
    function take_mixed(::Type{T}, size::Int) where {T}
        return 3
    end
    function take_mixed(value, size::String)
        return 4
    end
    """

@testset "`hasmethod` with a written type beside `typeof` of a value of an open type" begin
    types = ["Val{:dark}", "Val{:light}", "Val{3}", "Val{-3}", "Val{true}", "Val", "Val{name}", "Val{K}", "Type", "DataType", "UnionAll", "Int", "Any"]
    questions = ["hasmethod($name, Tuple{$pair})" for name in ("take_sized", "take_dark", "take_three", "take_true", "take_val", "take_each", "take_same", "take_type", "take_label", "take_mixed")
                 for type in types for pair in ("$type, typeof(value)", "typeof(value), $type")]
    # With known types only, the compiler or the run process answers.
    append!(questions, ["hasmethod($name, Tuple{$type, $other})" for name in ("take_sized", "take_dark", "take_val", "take_same", "take_type") for type in types for other in ("Int", "Val", "Val{:dark}")])
    append!(questions, ["hasmethod($name, Tuple{$type, $other})" for name in ("take_list", "take_limited", "take_equal") for type in ("DataType", "Type", "typeof(value)")
                        for other in ("Vector{Nothing}", "Vector{Union{Nothing,Int}}", "Vector{Int}", "Int")])
    append!(questions, ["hasmethod($name, Tuple{$type})" for name in ("take_kind", "take_theme") for type in ("typeof(value)", "DataType", "Type", "Val", "Val{:dark}")])
    definitions = join("function ask_$index(value, name::Symbol, ::Val{K}) where {K}\n    return $question\nend\n" for (index, question) in enumerate(questions))
    calls = ["string(ask_$index(hide($value), :light, Val(:dark)))" for (index, question) in enumerate(questions)
             for value in (contains(question, "value") ? ("1", "\"a\"", "Val(:dark)", "Val(3)", "Label") : ("1",))]
    differences = find_call_differences(VAL_METHODS * ASKED_METHODS * definitions, calls)
    @test [(questions[parse(Int, match(r"ask_(\d+)", call)[1])], call, result) for (call, result) in differences] == []
end

@testset "an `invoke` with a `Val` and a value of an open type" begin
    definitions = """
        function call_known(mark::Val, size)
            return invoke(take_mixed, Tuple{typeof(mark), typeof(size)}, mark, size)
        end
        function call_sized(mark, size)
            return invoke(take_sized, Tuple{typeof(mark), typeof(size)}, mark, size)
        end
        function call_whole(size)
            return invoke(take_val, Tuple{Val, typeof(size)}, Val(:dark), size)
        end
        """
    calls = ["string($call)" for call in ("call_known(Val(:dark), hide(1))", "call_known(Val(:light), hide(1))", "call_sized(hide(Val(:dark)), hide(1))", "call_whole(hide(1))")]
    @test find_call_differences(VAL_METHODS * ASKED_METHODS * definitions, calls) == []
    # The run process selects by the value itself, so these calls would get the method for `Val{:dark}` or for `Type{Label}`.
    for (call, method) in ("invoke(take_dark, Tuple{Val, typeof(size)}, Val(:dark), size)" => "take_dark(Val{:dark}, Int)",
                           "invoke(take_theme, Tuple{Val}, Val(:dark))" => "take_theme(Val{:dark})",
                           "invoke(take_kind, Tuple{typeof(size)}, size)" => "take_kind(Type)",
                           "invoke(take_type, Tuple{DataType, typeof(size)}, Label, size)" => "take_type(Type, Int)",
                           "invoke(take_label, Tuple{typeof(size), Int}, size, 1)" => "take_label(Type{Label}, Int)")
        messages = [message for (_, _, message) in find_errors(ask_about(VAL_METHODS * ASKED_METHODS * "function f(size)\n    return $call\nend\n"))]
        @test messages == ["the `invoke` of $method, for a `Val` without its value or for the type of a type, such as `DataType`, is not in the language yet: " *
                           "a later part of step 4 of plan/pending/a-call-selects-its-method-when-the-program-runs.md gives it"]
    end
end

@testset "an `invoke` with a written `Val`" begin
    definitions = """
        function name_mark(mark::Val, size)
            return "each mark"
        end
        function name_mark(::Val{:dark}, size::Int)
            return "dark"
        end
        function name_mark(::Val{:dark}, size)
            return "dark with each size"
        end
        function name_mark(::Val{3}, size)
            return "three"
        end
        function call_dark(mark, size)
            return invoke(name_mark, Tuple{Val{:dark},Any}, mark, size)
        end
        function call_three(mark::Val, size::Int)
            return invoke(name_mark, Tuple{Val{3},Int}, mark, size)
        end
        function call_light(mark, size)
            return invoke(name_mark, Tuple{Val{:light},Int}, mark, size)
        end
        function call_known(size)
            return string(invoke(name_mark, Tuple{Val{:dark},Int}, Val(:dark), 1), ", ", invoke(name_mark, Tuple{Val{:dark},Any}, Val(:dark), size), ", ",
                          invoke(name_mark, Tuple{Val{true},Any}, Val(true), size), ", ", invoke(take_sized, Tuple{Val{-3},Int}, Val(-3), 1))
        end
        function name_failure(action::Function)
            try
                return action()
            catch exception
                return string(exception isa TypeError, exception isa MethodError)
            end
        end
        """
    calls = ["call_known(hide(1))", "call_known(\"a\")", "call_dark(Val(:dark), 1)", "call_dark(hide(Val(:dark)), hide(1))", "call_three(Val(3), 1)", "call_light(hide(Val(:light)), 1)",
             # The value is another `Val`, or it is none.
             "name_failure(() -> call_dark(Val(:light), 1))", "name_failure(() -> call_dark(hide(Val(3)), 1))", "name_failure(() -> call_dark(hide(1), 1))", "name_failure(() -> call_three(Val(4), 1))",
             "name_failure(() -> call_light(hide(Val(:light)), \"a\"))", "name_failure(() -> call_light(hide(\"light\"), 1))"]
    program, runs = make_call_program(VAL_METHODS * ASKED_METHODS * definitions, ["string($call)" for call in calls])
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(program, runs; settings...) == []
    end
    messages = [last(error) for error in find_errors(ask_about(VAL_METHODS * ASKED_METHODS * definitions * "function f()\n    return invoke(name_mark, Tuple{Val{:dark},Int}, Val(:light), 1)\nend\n"))]
    @test messages == ["the `invoke` needs Val{:dark} here, Val gives Val{:light}"]
end

@testset "a type parameter is never the type of a `Val`, as `Val{:dark}` in Julia" begin
    definitions = """
        struct Holder{T}
            value::T
        end
        function compare_types(value::T, other::T) where {T}
            return "equal types"
        end
        function compare_types(value, other)
            return "others"
        end
        function count_items(items::Vector{T}, value::T) where {T}
            return length(items)
        end
        """
    for call in ("compare_types(Val(:dark), Val(:light))", "compare_types((Val(:dark), 1), (Val(:light), 1))", "Holder(Val(:dark))", "Holder((Val(3), 1))")
        text, _ = make_call_program(VAL_METHODS * definitions, ["string($call)"])
        @test [message for (_, _, message) in find_errors(ask_about(text))] ==
              ["a type parameter that is the type of a `Val`, as `T` of `f(x::T)`, is not in the language yet; write `x::Val` or `x` in the method"]
    end
    # In braces, the type is `Val` itself.
    calls = ["string(count_items(Val[Val(:dark), Val(3)], Val(:light)))", "string(Holder{Val}(Val(:dark)).value === Val(:dark))", "compare_types(Val(:dark), 1)"]
    @test find_call_differences(VAL_METHODS * definitions, calls) == []
end

@testset "a method whose type parameter has a limit takes no `Val` that is not below it" begin
    methods = """
        abstract type Span end
        struct Day <: Span
            count::Int
        end
        struct Frame{S}
            value::S
        end
        function name_plain(place::Int, value::P) where {P<:Span}
            return "a span"
        end
        function name_plain(place::Int, value::Any)
            return "other"
        end
        function name_union(value::P) where {P<:Union{Span,Int}}
            return "a span or a number"
        end
        function name_union(value::Any)
            return "other"
        end
        function name_braces(value::P) where {S, P<:Frame{S}}
            return string("a frame of ", S)
        end
        function name_braces(value::P) where {S, P<:Union{Vector{S},Frame{S}}}
            return string("a list of ", S)
        end
        function name_braces(value::Any)
            return "other"
        end
        function name_second(value::P, other::Q) where {P<:Span, Q<:P}
            return "two spans"
        end
        function name_second(value::Any, other::Any)
            return "other"
        end
        function name_dark(value::P) where {P<:Val{:dark}}
            return "the dark one"
        end
        function name_dark(value::Any)
            return "other"
        end
        function name_tuple(value::P) where {P<:Tuple{Int,Int}}
            return "two numbers"
        end
        function name_tuple(value::Any)
            return "other"
        end
        """
    values = ["Val(2)", "Val(:light)", "Val(true)", "Day(1)", "3", "Frame(1)", "Frame(Day(1))", "[1, 2]", "nothing"]
    calls = ["$start$value))" for start in ("name_plain(1, hide(", "name_union(hide(", "name_braces(hide(") for value in values]
    append!(calls, ["name_second(hide($first), hide($second))" for first in ("Day(1)", "Val(2)") for second in ("Day(1)", "Val(2)", "3")])
    append!(calls, ["name_dark(hide(Val(:light)))", "name_dark(hide(3))", "name_tuple(hide((Val(2), 1)))", "name_tuple(hide((1, Val(2))))"])
    @test find_call_differences(VAL_METHODS * methods, calls) == []
    # A `Val` below the limit still has no type for the type parameter.
    for call in ("name_dark(hide(Val(:dark)))", "name_top(hide(Val(2)))", "name_kept(hide(Val(2)))", "name_all(hide(Val(2)))")
        text, runs = make_call_program(VAL_METHODS * methods * """
            function name_top(value::P) where {P<:Union{Int,Val}}
                return "a number or a Val"
            end
            function name_kept(value::P) where {S, P<:Union{Vector{S},Val{S}}}
                return "a list or a Val"
            end
            function name_all(value::P) where {P}
                return "each"
            end
            """, [call])
        @test only(find_differences(text, runs))[3].text == "a type parameter that is the type of a `Val` is not in the language yet"
    end
end

@testset "random methods with `Val` select as in stock Julia" begin
    differences, counts = compare_val_selections(Xoshiro(1), 50)
    @test differences == []
    @test counts["a call"] > 300 && counts["no winner"] + counts["no winner in the run"] < counts["a call"] ÷ 10
end
