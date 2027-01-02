# A line `precompile` gives a method with type parameters an exact code for one list of types: which codes the lines give, and what the compiler says about a line that gives none. `GeneralCodeTest` has the calls
# of its own programs with such lines.

load_helpers("LineCallComparison")

const LINE_PROGRAM = """
    struct Cell{T}
        value::T
    end
    function hide(value::Any)::Any
        return value
    end
    function peek(cell::Cell{T}) where {T}
        return cell.value
    end
    function measure(cell::Cell{T}) where {T}
        return ncodeunits(cell.value)
    end
    function count_parts(parts::T) where {T}
        return length(parts)
    end
    function show_type(value::T) where {T}
        return string(T, " ", T[value])
    end
    function make_reader(value::T) where {T}
        return () -> (value, T)
    end
    function read_later(value)
        return string(make_reader(value)())
    end
    function find_later(cell::Cell{T}, place) where {T}
        return string(T, cell.value, place)
    end
    function take(count::Int, value::T; text::String = "x") where {T}
        return text
    end
    function increase(value::Int)
        return value + 1
    end
    function apply_later(compute::Function, cell::Cell{T}) where {T}
        return string(compute(cell.value))
    end
    function show_result(compute::F) where {F}
        return string(compute(1))
    end
    """

# Only the type parameters choose the code, so a line for one function gives a code to the calls with each function, also with a closure.
@testset "a line that names a function" begin
    lines = ["precompile(apply_later, (typeof(increase), Cell{Int}))\n"]
    for compute in ("increase", "hide(increase)", "hide(-)", "value -> 5", "hide(value -> value - 1)")
        @test compare_calls_with_lines(LINE_PROGRAM, lines, ["apply_later($compute, hide(Cell{Int}(1)))"]) == ([], ["apply_later(Function, Cell) where {Int}"])
    end
    @test compare_calls_with_lines(LINE_PROGRAM, lines, ["apply_later(length, hide(Cell{String}(\"a\")))"]) == ([], [])
    lines = ["precompile(show_result, (typeof(increase),))\n", "precompile(show_result, (typeof(-),))\n"]
    calls = ["show_result(hide(increase))", "show_result(hide(-))", "show_result(hide(value -> value))"]
    @test compare_calls_with_lines(LINE_PROGRAM, lines, calls) == ([], ["show_result(Any) where {Typeof {-}}", "show_result(Any) where {Typeof {increase}}"])
end

@testset "the exact codes that the lines give" begin
    list_codes(lines, calls) = compare_calls_with_lines(LINE_PROGRAM, lines, calls)
    @test list_codes([], ["string(peek(hide(Cell{Int}(1))))"]) == ([], [])
    calls = ["string(peek(hide(Cell{Int}(1))))", "string(peek(hide(Cell{Any}(1))))", "string(peek(hide(Cell{String}(\"x\"))))"]
    @test list_codes(["precompile(peek, (Cell{Int},))\n", "precompile(peek, (Cell{Any},))\n"], calls) == ([], ["peek(Cell) where {Any}", "peek(Cell) where {Int}"])
    # The keyword arguments are no part of the list, so the code for all of them takes the types of the line too.
    calls = ["take(1, hide(1))", "take(1, hide(1); text = \"y\")", "take(hide(1), hide(\"z\"))"]
    @test list_codes(["precompile(take, (Int, Int))\n"], calls) == ([], ["take(Int, Any) where {Int}", "take(Int, Any; text::String) where {Int}"])
    # Only the places with a type parameter choose the code, so a line serves each type of the other values, also where the call knows that no `Int` comes there.
    calls = ["find_later(hide(Cell{Int}(1)), hide(2))", "find_later(hide(Cell{Int}(1)), hide(\"a\"))", "find_later(hide(Cell{Int}(1)), \"b\")"]
    @test list_codes(["precompile(find_later, (Cell{Int}, Int))\n"], calls) == ([], ["find_later(Cell, Any) where {Int}"])
    @test list_codes(["precompile(find_later, (Cell{Int}, Int))\n"], calls[3:3]) == ([], ["find_later(Cell, Any) where {Int}"])
end

@testset "a type parameter as a value in the exact code of a line" begin
    types = ["Int", "Cell{Any}", "Vector{Any}", "Cell{Tuple{Int,Int}}", "Nothing"]
    values = ["1", "Cell{Any}(1)", "Any[1]", "Cell{Tuple{Int,Int}}((1, 2))", "nothing"]
    lines = ["precompile($name, ($type,))\n" for name in ("show_type", "make_reader") for type in types]
    differences, codes = compare_calls_with_lines(LINE_PROGRAM, lines, ["$name(hide($value))" for name in ("show_type", "read_later") for value in values])
    @test differences == []
    @test filter(startswith(r"show_type|make_reader"), codes) == sort!(["$name(Any) where {$type}" for name in ("show_type", "make_reader") for type in types])
end

# The code of a line makes a closure with a type of its own, so the caller can not take the type of the closure from the general code.
@testset "a closure from the exact code of a line" begin
    definitions = """
        struct Holder{F}
            read::F
        end
        function make_simple(value::T) where {T}
            return () -> T
        end
        function make_holder(value::T) where {T}
            return Holder(() -> T)
        end
        function make_pair(value::T) where {T}
            return (() -> T, 1)
        end
        function make_choice(value::T) where {T}
            return value === 1 ? (() -> T) : (() -> (T, 1))
        end
        function make_nested(value::T) where {T}
            return () -> make_simple(hide(value))
        end
        function make_named(value::T; text = "a") where {T}
            return () -> (T, text)
        end
        """
    makers = ["make_simple", "make_holder", "make_pair", "make_choice", "make_nested", "make_named"]
    lines = ["precompile($maker, (Int,))\n" for maker in makers]
    calls = ["string($call)" for value in ("1", "2", "\"a\"") for call in ("make_simple(hide($value))()", "make_holder(hide($value)).read()", "make_pair(hide($value))[1]()", "make_choice(hide($value))()", "make_nested(hide($value))()()", "make_named(hide($value))()", "make_named(hide($value); text = \"b\")()")]
    differences, codes = compare_calls_with_lines(LINE_PROGRAM * definitions, lines, calls)
    @test differences == []
    @test filter(startswith("make_"), codes) == sort!(["make_named(Any; text::Any) where {Int}"; ["$maker(Any) where {Int}" for maker in makers]])
end

# No argument gives the type parameter a type, so the code of the line has none for it, and the run finds none.
@testset "a line for a method whose type parameter has no type" begin
    definitions = "function get_length(text::String) where {P<:Int}\n    return ncodeunits(text)\nend\n"
    @test compare_calls_with_lines(LINE_PROGRAM * definitions, ["precompile(get_length, (String,))\n"], ["string(get_length(hide(\"ab\")))"]) == ([], ["get_length(String) where {_}"])
end

# The run selects a code of a line without the types in a tuple, so it knows only `Tuple` for the `T` of a value `(1, 2)`. A code for `Tuple` would show another type than Julia where the method uses `T` itself.
@testset "a line for a tuple" begin
    types = ["Tuple{Int,Int}", "@NamedTuple{a::Int}"]
    write_lines(name) = ["precompile($name, ($type,))\n" for type in types]
    calls = ["string(count_parts(hide($value)))" for value in ("(1, 2)", "(3, \"b\", 4)", "(a = 1,)", "(b = \"c\", d = 2)")]
    definitions = "function read_part(value::T)::T where {T}\n    return value\nend\n"
    lines = [write_lines("count_parts"); write_lines("read_part")]
    @test compare_calls_with_lines(LINE_PROGRAM * definitions, lines, calls) == ([], ["count_parts(Any) where {NamedTuple}", "count_parts(Any) where {Tuple}"])
    program = ask_about(LINE_PROGRAM * definitions * join([lines; write_lines("show_type")]))
    expected = "a call that has the tuple as a value of an open type, such as `Any`, runs the general code in place of this one, because the run selects such a code without the types in a tuple"
    slots = String.(split(get_answer(program, Compiler.ASK_METHODS, "precompile"), '\n'))
    @test length(slots) == 6 && all(slot -> read_function(program, slot).warning_messages == (contains(slot, "count_parts") ? [] : [expected]), slots)
    @test get_answer(program, Compiler.ASK_LINE_CALLS, "count_parts(Any)") == "count_parts(NamedTuple{:a,Tuple{Int}})\n count_parts(NamedTuple)\ncount_parts(Tuple{Int,Int})\n count_parts(Tuple)"
    # An error in another function blocks the code for the types of the run, here because `==` of two values of open types can run this function. The line has no warning about it.
    compare(body) = ask_about("struct Box\n    size::Int\nend\nfunction Base.:(==)(one::Box, other::Box)\n$(body)    return one.size == other.size\nend\n" *
                              "function is_same(value::T) where {T}\n    return string(value == value)\nend\nprecompile(is_same, (Tuple{Int,Int},))\n")
    for (body, calls) in ("" => "is_same(Tuple{Int,Int})\n is_same(Tuple)", "    missing_function()\n" => "is_same(Tuple{Int,Int})")
        program = compare(body)
        @test first.(find_errors(program)) == (body == "" ? [] : ["==(Box, Box)"])
        @test read_function(program, "precompile(is_same, Tuple{Int,Int})").warning_messages == []
        @test get_answer(program, Compiler.ASK_LINE_CALLS, "is_same(Any)") == calls
    end
    # A tuple inside another type, and a tuple in a place that is no type parameter, give the code.
    lines = ["precompile(peek, (Cell{Tuple{Int,Int}},))\n", "precompile(find_later, (Cell{Int}, Tuple{Int,Int}))\n"]
    calls = ["string(peek(hide(Cell{Tuple{Int,Int}}((1, 2)))))", "find_later(hide(Cell{Int}(1)), hide((1, 2)))"]
    @test compare_calls_with_lines(LINE_PROGRAM, lines, calls) == ([], ["find_later(Cell, Any) where {Int}", "peek(Cell) where {Tuple{Int,Int}}"])
end

@testset "a line and the errors of its method" begin
    # A step that stops the run in the exact code: the general code throws the exception of Julia, and it walks over a number, as Julia does.
    definitions = """
        function count_items(cell::Cell{T}) where {T}
            count = 0
            for item in cell.value
                count = count + 1
            end
            return count
        end
        function try_measure(cell)
            try
                return string(measure(cell))
            catch exception
                return string(typeof(exception))
            end
        end
        """
    lines = ["precompile($name, (Cell{$type},))\n" for name in ("measure", "count_items") for type in ("Int", "String")]
    calls = ["try_measure(hide(Cell{Int}(1)))", "try_measure(hide(Cell{String}(\"abc\")))", "string(count_items(hide(Cell{Int}(1))))", "string(count_items(hide(Cell{String}(\"abc\"))))"]
    @test compare_calls_with_lines(LINE_PROGRAM * definitions, lines, calls) == ([], ["count_items(Cell) where {String}", "measure(Cell) where {String}"])
    program = ask_about(LINE_PROGRAM * definitions * join(lines))
    list_warnings(slot) = read_function(program, slot).warning_messages
    @test list_warnings("precompile(count_items, Cell{Int})") == list_warnings("precompile(measure, Cell{Int})") ==
          ["the code for these types has a step that stops the run, so a call that selects its method in the run keeps the general code"]
    @test list_warnings("precompile(count_items, Cell{String})") == list_warnings("precompile(measure, Cell{String})") == []
    # An error of the method blocks the line, as it blocks each caller.
    program = ask_about(LINE_PROGRAM * "function broken(cell::Cell{T}) where {T}\n    return missing_function(cell)\nend\nprecompile(broken, (Cell{Int},))\n")
    @test first.(find_errors(program)) == ["broken(Cell)"]
    @test program.names.texts[read_function(program, "precompile(broken, Cell{Int})").obstacles] == ["broken(Cell)"]
    @test get_answer(program, Compiler.ASK_LINE_CALLS, "broken(Cell)") == ""
    # With a written result type, the caller of a function with an error is not blocked, and neither is the line. The function has the error, and the line has no warning about it.
    program = ask_about(LINE_PROGRAM * "function broken(value::Int)\n    return missing_function(value)\nend\nfunction describe(cell::Cell{T})::String where {T}\n    return broken(cell.value)\nend\n" *
                        "precompile(describe, (Cell{Int},))\n")
    @test first.(find_errors(program)) == ["broken(Int)"]
    line = read_function(program, "precompile(describe, Cell{Int})")
    @test line.result_type != 0 && isempty(line.warning_messages)
    @test get_answer(program, Compiler.ASK_LINE_CALLS, "describe(Cell)") == ""
    # The same holds for an error in the method of the line itself.
    program = ask_about(LINE_PROGRAM * "function describe(cell::Cell{T})::String where {T}\n    missing_function(1)\n    return \"a\"\nend\nprecompile(describe, (Cell{Int},))\n")
    @test first.(find_errors(program)) == ["describe(Cell)"]
    line = read_function(program, "precompile(describe, Cell{Int})")
    @test line.result_type != 0 && isempty(line.warning_messages)
    # Without an error in the program, the line keeps its warning, also when it is a call of another function that takes no value of these types.
    program = ask_about(LINE_PROGRAM * "function take_text(text::String)\n    return text\nend\nfunction describe(cell::Cell{T})::String where {T}\n    return take_text(cell.value)\nend\n" *
                        "precompile(describe, (Cell{Int},))\nprecompile(describe, (Cell{String},))\n")
    @test find_errors(program) == []
    @test read_function(program, "precompile(describe, Cell{Int})").warning_messages ==
          ["the code for these types has a step that stops the run, so a call that selects its method in the run keeps the general code"]
    @test read_function(program, "precompile(describe, Cell{String})").warning_messages == []
end

@testset "at most $(Compiler.LINE_CODE_LIMIT) lines give a method an exact code" begin
    types = ["Int", "Int8", "Int16", "Int32", "UInt64", "UInt8", "UInt16", "UInt32", "Float64", "Float32", "Bool", "Char", "String", "Symbol", "Nothing", "Vector{Int}", "Vector{String}"]
    values = ["1", "Int8(1)", "Int16(1)", "Int32(1)", "UInt64(1)", "UInt8(1)", "UInt16(1)", "UInt32(1)", "1.5", "1.5f0", "true", "'a'", "\"x\"", ":a", "nothing", "[1]", "[\"x\"]"]
    definitions = """
        function hide(value::Any)::Any
            return value
        end
        function pair(first::T, second::S) where {T,S}
            return first isa T && second isa S
        end
        """
    lines = ["precompile(pair, ($first, $second))\n" for first in types for second in types]
    program = ask_about(definitions * join(lines))
    slots = split(get_answer(program, Compiler.ASK_METHODS, "precompile"), '\n')
    @test length(slots) == length(lines) > Compiler.LINE_CODE_LIMIT
    warnings = [read_function(program, String(slot)).warning_messages for slot in slots]
    @test all(isempty, warnings[1:Compiler.LINE_CODE_LIMIT])
    expected = "pair(Any, Any) has 289 lines `precompile`, and at most 256 of them give it a code; this line gives none, so its calls run the general code"
    @test all(==([expected]), warnings[Compiler.LINE_CODE_LIMIT+1:end])
    calls = ["string(pair(hide($first), hide($second)))" for first in values for second in values]
    differences, codes = compare_calls_with_lines(definitions, lines, calls)
    @test differences == []
    @test length(codes) == Compiler.LINE_CODE_LIMIT
end
