# The changes of a value into another one by the name of its new type or by a keyword: `String(value)` of a symbol, of characters and of a text.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const CONVERSION_LIBRARY = join(map(read_library_group, ["conversion.gl", "array.gl", "function.gl", "text.gl", "number.gl", "character.gl"]), "\n")

"""
A program that calls `String` with values of known and of open types: a symbol, a text, an array of characters, a struct and a struct below `AbstractString` with a method of the program, and
values that `String` does not take.
"""
const TEXT_PROGRAM = """
    struct Name
        text::String
    end
    function Base.String(name::Name)
        return string("<", name.text, ">")
    end
    struct Path <: AbstractString
        text::String
    end
    function Base.String(path::Path)::String
        return path.text
    end
    function hide(value)::Any
        return value
    end
    function make_text(value::Any)
        return String(value)
    end
    function make_general(value::T) where {T}
        return String(value)
    end
    function take_text(value::AbstractString)::String
        return String(value)
    end
    function choose(value::Union{String,Symbol})::String
        return String(value)
    end
    function try_call(call::F)::String where {F}
        try
            return string(call())
        catch exception
            return string("throws ", nameof(typeof(exception)))
        end
    end
    function run_texts(text::String)::String
        name = Symbol(text)
        characters = Char[]
        for character in text
            push!(characters, character)
        end
        parts = [String(name), String(text), String(characters), String(Name(text)), String(Path(text)), String(string("a", text))]
        for value in Any[name, text, characters, Name(text), Path(text), 'c', 3, nothing, [1], ["a"], (1, 2)]
            push!(parts, try_call(() -> make_text(value)))
            push!(parts, try_call(() -> String(value)))
            push!(parts, try_call(() -> make_general(value)))
        end
        push!(parts, string(make_general(name), make_general(text), take_text(text), take_text(Path(text)), choose(text), choose(name)))
        push!(parts, string(String(text) === text, String(name) == text, ncodeunits(String(name))))
        push!(parts, join_texts(collect_texts(text), "|"))
        return join_texts(parts, "; ")
    end
    function collect_texts(text::String)
        bytes = UInt8[]
        for index in 1:ncodeunits(text)
            push!(bytes, codeunit(text, index))
        end
        first = String(copy(bytes))
        return [first, String(first), String(String(copy(bytes)))]
    end
    """

@testset "`String(value)` gives the text that stock Julia gives" begin
    calls = ["run_texts" => text for text in ("", "a", "héllo", "x y\n", "𝛼", "a\u0301|")]
    for is_direct in (false, true)
        @test find_differences(compile_program(string(CONVERSION_LIBRARY, "\n", TEXT_FUNCTIONS, TEXT_PROGRAM); is_direct), TEXT_FUNCTIONS * TEXT_PROGRAM, calls) == []
    end
end

find_first_errors(text) = last.(find_errors(ask_about(text)))

@testset "a method of `String` takes what the language has no text for" begin
    make_method(argument) = "function Base.String(value::$argument)::String$(contains(argument, "T") ? " where {T}" : "")\n return \"a\"\nend"
    for argument in ("Symbol", "Char", "Int", "Vector{Char}", "Vector{Symbol}", "Vector{Int}")
        @test find_first_errors(make_method(argument)) == []
    end
    # The language has a meaning for a text and for bytes, and a value of these types can be one of them.
    for argument in ("String", "Vector{UInt8}", "Any", "AbstractString", "Vector{T}", "Union{Symbol,String}", "Vector{Vector{Char}}")
        @test only(find_messages(make_method(argument))) |> endswith("; a method of `String` can also take a symbol, a number, a character, or an array of them that is no array of bytes")
    end
end

@testset "a value without a method has a reason" begin
    # Without the library, the compiler refuses the call.
    for (argument, type) in ("Symbol" => "Symbol", "Vector{Char}" => "Vector{Char}", "Int" => "Int", "Union{Symbol,Char}" => "Union{Char,Symbol}")
        @test only(find_first_errors("function f(value::$argument)\n return String(value)\nend")) |> startswith("there is no method String($type); `String(value)` needs a method of the program")
    end
    # The language has the text of a text and of bytes, so the run decides for a value that can be one of them.
    for argument in ("String", "Vector{UInt8}", "Any", "AbstractString", "Union{String,Vector{UInt8}}", "Union{Symbol,String}")
        @test find_first_errors("function f(value::$argument)\n return String(value)\nend") == []
    end
    # With another method, only the run knows that no method takes the value.
    program = compile_program("""
        struct Name
            text::String
        end
        function Base.String(name::Name)::String
            return name.text
        end
        function make_text(value::Any)::String
            return String(value)
        end
        function run_value(text::String)
            for value in Any[Symbol("b"), ['c'], 1.5]
                if string(typeof(value)) == text
                    return make_text(value)
                end
            end
            return make_text(Name(make_text(text)))
        end
        """)
    results = run_calls(program, ["run_value" => text for text in ("Symbol", "Vector{Char}", "Float64", "a")])
    @test [result.exception for result in results[1:3]] == ["LimitError", "LimitError", "MethodError"]
    @test results[1].text == "Giulia has no `String` of `Symbol` yet, and Julia has one"
    @test (results[4].outcome, results[4].text) == (Giulia.passed, "a")
end

@testset "the compiler knows the type of the text, and that the text of a text makes nothing" begin
    program = ask_about("$CONVERSION_LIBRARY\n" * """
        function name_symbol(name::Symbol)
            return String(name)
        end
        function keep_text(text::String)
            return String(text)
        end
        function name_value(value)
            return String(value)
        end
        """)
    @test find_errors(program) == []
    slots = ["name_symbol(Symbol)", "keep_text(String)", "name_value(Any)"]
    @test [string(get_answer(program, Compiler.ASK_RESULT_TYPE, slot)) for slot in slots] == ["String", "String", "String"]
    read_facts(slot) = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    @test read_facts("keep_text(String)").thrown == [] && read_facts("name_symbol(Symbol)").thrown == []
    @test [read_facts(slot).values[Compiler.FACT_MAKES_NOTHING] == Compiler.FACT_YES for slot in slots] == [false, true, false]
end
