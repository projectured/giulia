# `has_language_meaning` of the compiler says whether the language computes a call for values of some exact types. This test compares it with the two programs that compute the calls: the
# checker, which takes or refuses a call whose types it knows, and the run process, which computes a call or ends the run when only the run knows the types.

load_helpers("LanguageRun", "LanguageText")

"The types of the values, one for each kind that a rule names, and the values themselves as texts."
const MEANING_VALUES = ["Int" => "7", "Int8" => "Int8(-7)", "UInt8" => "UInt8(200)", "UInt64" => "reinterpret(UInt64, -2)", "Bool" => "true", "Float64" => "2.5", "Float32" => "1.5f0", "Char" => "'b'",
    "Symbol" => ":ab", "String" => "\"ab\"", "Nothing" => "nothing", "DataType" => "Int", "Ptr{Cvoid}" => "C_NULL", "Vector{Int}" => "[1, 2]", "Vector{UInt8}" => "UInt8[97, 98]",
    "Vector{Any}" => "make_items()", "Vector{String}" => "[\"a\", \"b\"]", "Vector{Bool}" => "[true, false]", "Tuple{Int,Int}" => "(1, 2)", "Tuple{Int,String}" => "(1, \"a\")",
    "@NamedTuple{size::Int}" => "(size = 1,)", "DivideError" => "DivideError()", "WeakRef" => "WeakRef(nothing)"]
const MEANING_TYPES = first.(MEANING_VALUES)

"Each call of a function of the language that has an operation, as the number of the function and the text of the call of `a`, `b` and `c`."
function list_meaning_calls()
    names = Compiler.make_names()
    calls = Tuple{Int,String,Int}[]
    for name in 1:length(names.texts), count in 1:3
        # The functions without an operation, such as `write` and `wait`, have rules of their own.
        Compiler.takes_methods(name) && !(Compiler.find_open_operation(name, count) in (0, Compiler.OPERATION_OTHER_COUNT)) || continue
        text = names.texts[name]
        count == 3 && text != "setindex!" && continue
        arguments = ("a", "b", "c")[1:count]
        call = text == "getindex" ? "a[b]" : text == "setindex!" ? "a[c] = b" : text in ("-", "!") && count == 1 ? "$(text)a" : Compiler.is_operator(name) ? "a $text b" : "$text($(join(arguments, ", ")))"
        push!(calls, (name, call, count))
    end
    return calls
end
list_meaning_types(count) = vec([collect(list) for list in Iterators.product(ntuple(_ -> MEANING_TYPES, count)...)])

"The number of a type. The compiler has another text for the type of a named tuple."
function get_type_number(names, type)
    type == "@NamedTuple{size::Int}" || return Compiler.get_number!(names, type)
    return Compiler.make_named_tuple_type(names, [Compiler.get_number!(names, "size")], Compiler.make_tuple_type(names, [Compiler.NAME_INT]))
end
has_meaning(names, name, types) = Compiler.has_language_meaning(names, name, [get_type_number(names, type) for type in types])
changes_value(call) = call in ("push!(a, b)", "a[c] = b")

"The calls that the checker refuses although the language computes them, each with the start of its message. The run process computes them for values of an open type, but the last value of a call needs a type that fits."
const REFUSED_CALLS = [
    ("Bool(a)", "`Bool(x)` of a number is not in the language; write `x != 0`"),
    ("Symbol(a)", "Symbol needs String"),
    ("a[b]", "an index needs Int"),
    ("a[c] = b", "the element is T"),
    ("codeunit(a, b)", "codeunit needs Int"),
    ("iterate(a)", "`iterate` needs an array, a text or a tuple, or a method of the program"),
    ("iterate(a, b)", "`iterate` needs an array, a text or a tuple, or a method of the program"),
    ("push!(a, b)", "this array needs T"),
    ("round(a, b)", "`round` needs a type of whole numbers first, such as `round(Int, x)`")]
shorten(message) = replace(message, r", (a|b) gives .*" => "", r"(the element is|this array needs) \w+" => s"\1 T")

"The errors of the functions `check_1`, `check_2` and so on of a program."
function find_check_errors(program)
    return Dict(parse(Int, match(r"check_(\d+)", slot)[1]) => message for (slot, _, message) in find_errors(program))
end
write_meaning_body(call) = "    $(changes_value(call) ? call : "return " * call)\nend\n"

@testset "the checker takes a call for which the language computes something, and no other one" begin
    rows = [(name, call, types) for (name, call, count) in list_meaning_calls() for types in list_meaning_types(count) if count < 3 || types[2] in ("Int", "String")]
    texts = map(enumerate(rows)) do (index, (_, call, types))
        arguments = join(("$variable::$type" for (variable, type) in zip(("a", "b", "c"), types)), ", ")
        return "function check_$index($arguments)\n" * write_meaning_body(call)
    end
    program = ask_about(join(texts))
    errors = find_check_errors(program)
    @test [(call, types) for (index, (name, call, types)) in enumerate(rows) if !haskey(errors, index) && !has_meaning(program.names, name, types)] == []
    refused = [(call, shorten(errors[index])) for (index, (name, call, types)) in enumerate(rows) if haskey(errors, index) && has_meaning(program.names, name, types)]
    @test sort!(unique(refused)) == REFUSED_CALLS
end

"Whether the run process computes nothing for a call. An index that is no number throws the exception of the method of Julia that takes each index."
refuses_values(result) = result.exception in ("LimitError", "MethodError") || startswith(result.text, "invalid index: ")

"Whether the run process refuses a call that has a meaning, because Julia compares a weak reference by its value, which only the checker does, because an element does not fit, or because of the state of `iterate`."
function is_known_refusal(call, types, text)
    return "WeakRef" in types && call in ("a == b", "a != b", "isequal(a, b)", "hash(a, b)") || call == "push!(a, b)" && occursin(r"change.* a value of", text) || call == "iterate(a, b)" && types[1] == "Char"
end

"""
Whether a call takes the low bits of a number or of a character, as `rem(300, Int8)`. The second value is the type of the result, and the types of the two values do not say which one it is, so
`has_language_meaning` gives no. `LowBitsTest` compares the results with stock Julia.
"""
takes_low_bits(call, types) = call == "rem(a, b)" && types[2] == "DataType" && types[1] in ("Int", "Int8", "UInt8", "UInt64", "Bool", "Char")

@testset "the run process computes a call for which the language computes something, and no other one" begin
    calls = [(name, call, count) for (name, call, count) in list_meaning_calls() if count < 3]
    errors = find_check_errors(ask_about(join("function check_$index(a::Any, b::Any)\n" * write_meaning_body(call) for (index, (_, call, _)) in enumerate(calls))))
    @test [calls[index][2] for index in sort!(collect(keys(errors)))] == ["Bool(a)"]
    calls = [call for (index, call) in enumerate(calls) if !haskey(errors, index)]
    choose(lines) = join("    if number == $index\n        $line\n    end\n" for (index, line) in enumerate(lines))
    text = """
        function make_items()
            items = Any[]
            push!(items, 1)
            push!(items, "a")
            return items
        end
        function make_value(number::Int)::Any
        $(choose(["return $value" for (_, value) in MEANING_VALUES]))    return nothing
        end
        function compute(number::Int, a::Any, b::Any)
        $(choose([changes_value(call) ? call : "x_$index = $call" for (index, (_, call, _)) in enumerate(calls)]))    return
        end
        function run_call(text::String)
            numbers = [0]
            for index in 1:ncodeunits(text)
                byte = Int(codeunit(text, index))
                if byte == 44
                    push!(numbers, 0)
                else
                    numbers[length(numbers)] = numbers[length(numbers)] * 10 + byte - 48
                end
            end
            compute(numbers[1], make_value(numbers[2]), make_value(numbers[3]))
            return "done"
        end
        """
    program = compile_program(text)
    runs = [(index, a, b) for (index, (_, _, count)) in enumerate(calls) for a in eachindex(MEANING_TYPES) for b in 1:(count == 2 ? length(MEANING_TYPES) : 1)]
    results = run_calls(program, ["run_call" => join(run, ",") for run in runs]; time_limit = 60.0)
    names = program.questions.names
    different = map(zip(runs, results)) do ((index, a, b), result)
        name, call, count = calls[index]
        types = MEANING_TYPES[[a, b][1:count]]
        return (has_meaning(names, name, types) || takes_low_bits(call, types)) != refuses_values(result) || is_known_refusal(call, types, result.text) ? nothing : (call, types, result.text)
    end
    @test length(runs) > 10_000
    @test filter(!isnothing, different) == []
end

"The groups of the library with the methods for calls without a meaning in the language, and the groups that they need."
const MEANING_LIBRARY = join(map(read_library_group, ["text.gl", "substring.gl", "order.gl", "range.gl", "list.gl", "array.gl", "number.gl", "function.gl", "character.gl", "output.gl"]), "\n")

"""
Whether a call ends as in stock Julia, but with the message of the compiler. For lists with items of known types, the code of a library method has the types of the items, so the compiler
says at the comparison that they have no order. Stock Julia throws a `MethodError` there.
"""
is_known_order_error((call, (_, _, exception), result)) = exception == "MethodError" && startswith(result.text, "`isless` needs two numbers or two characters, it gets ")

"Values of each kind that has an order, and values without one."
const ORDERED_VALUES = [["(1, 2)", "(1, 3)", "(1,)", "()", "(1.0,)", "(NaN,)", "(-0.0,)", "(0.0,)", "(1, \"a\")", "((1, 2), 3)", "(\"a\", 1)"], ["\"\"", "\"a\"", "\"ab\"", "\"é\""], [":a", ":b"],
    ["[1, 2]", "[1, 3]", "Int[]", "[1.0]", "[\"a\", \"b\"]"], ["1", "-0.0", "0.0", "NaN"], ["'b'"], ["nothing"]]

@testset "the library has the methods that the language does not have, and a call without a method is an error as in stock Julia" begin
    calls = [(is_open, a, b) for is_open in (false, true) for (group, values) in enumerate(ORDERED_VALUES) for (other_group, others) in enumerate(ORDERED_VALUES) for a in values, b in others
             if is_open || group == other_group && group < 7]
    text = """
        function hide(value)::Any
            return value
        end
        function hide_text(value)::Union{Int,String,Symbol,Nothing}
            return value
        end
        function compare_known(a::A, b::B) where {A, B}
            return string(a < b, " ", a <= b, " ", a > b, " ", a >= b, " ", isless(a, b))
        end
        function compare_open(a::Any, b::Any)
            return string(a < b, " ", a <= b, " ", a > b, " ", a >= b, " ", isless(a, b))
        end
        function compare_texts(a::Union{Int,String,Symbol,Nothing}, b::Union{Int,String})
            return string(a < b, " ", a <= b, " ", b > a, " ", b >= a, " ", isless(a, b))
        end
        function run_places(text::String)
            items, places = [10, 20, 30], [3, 1, 3]
            count = 0
            for index in eachindex((1, "a", 2))
                count = count + index
            end
            return string(items[places], hide(items)[places], items[hide(places)]::Vector{Int}, hide(items)[hide(places)], hide(items)[hide(2)], [text, "b"][hide([2, 1])], count, " ",
                          length(eachindex(hide((1, 2)))))
        end
        function run_texts(text::String)
            return string(compare_texts(hide_text("a"), hide_text(text)::String), compare_texts(hide_text("c"), "b"), compare_texts(1, 2))
        end
        function fail_texts(text::String)
            return compare_texts(hide_text(:a), text)
        end
        function fail_index(text::String)
            return hide([1, 2])[hide(text)]
        end
        function describe_end(call::F)::String where {F}
            try
                return string(call())
            catch exception
                return sprint(showerror, exception)
            end
        end
        function run_wrong_places(text::String)
            place = parse(Int, text)
            items, others, places = [1, 2, 3], Any["a", 2], [1, place]
            return join([describe_end(() -> items[places]), describe_end(() -> hide(others)[hide(places)]), describe_end(() -> (4:7)[places]), describe_end(() -> hide(4:7)[hide(place)]), describe_end(() -> checkbounds(items, places)),
                         describe_end(() -> items[place:(place + 1)]), describe_end(() -> checkbounds(items, place:(place + 1))), describe_end(() -> items[eachindex(1:place)]),
                         describe_end(() -> checkbounds(items, eachindex(1:place))), describe_end(() -> items[1:2:place]), describe_end(() -> checkbounds(items, 1:2:place)), describe_end(() -> checkbounds(items, place)),
                         describe_end(() -> hide((1, "a"))[place])], "; ")
        end
        function fail_write(text::String)
            hide([1, 2])[hide([1, 2])] = 3
            return "no"
        end
        """ * join("function run_$index(text::String)\n    return compare_$(is_open ? "open" : "known")($a, $b)\nend\n" for (index, (is_open, a, b)) in enumerate(calls))
    names = [["run_$index" => "" for index in eachindex(calls)]; "run_places" => "a"; "run_texts" => "b"; "run_texts" => "a"; "fail_texts" => "b"; "fail_index" => "a"; ["run_wrong_places" => place for place in ("-1", "0", "2", "3", "9")]]
    for is_direct in (false, true)
        @test filter(!is_known_order_error, find_differences(compile_program(string(MEANING_LIBRARY, text); is_direct), text, names)) == []
    end
end

const COMPARISON_NAMES = ["==", "!=", "<", "<=", ">", ">="]

"A type of a program with an order of its own."
const ORDERED_TYPE = """
    struct Size
        width::Int
    end
    function Base.isless(a::Size, b::Size)::Bool
        return a.width < b.width
    end
    """

"Whether an error says that a comparison takes no call with one value or with three values."
is_count_error(name, message) = startswith(message, "there is no method $name(") || message == "the operator `$name` as a value takes no 3 values in the language yet" ||
    name == "isless" && (message == "`isless` needs 2 values" || startswith(message, "there is no isless("))

@testset "without the library, a comparison with one value or with three values is an error of the program" begin
    bodies = ["one = NAME(a)\n    return 1", "compare = NAME\n    return compare(a)", "compare = NAME\n    return compare(a, b, c)"]
    rows = vec(collect(Iterators.product([COMPARISON_NAMES; "isless"], ["Int", "String", "Size", "Any"], bodies)))
    checks = ["function check_$index(a::$type, b::$type, c::$type)\n    $(replace(body, "NAME" => name))\nend\n" for (index, (name, type, body)) in enumerate(rows)]
    errors = find_check_errors(ask_about(ORDERED_TYPE * join(checks)))
    @test [(row, get(errors, index, "")) for (index, row) in enumerate(rows) if !is_count_error(row[1], get(errors, index, ""))] == []
end

@testset "with the library, a comparison with one value is a function as in stock Julia" begin
    values = ["3" => "[1, 3, 5]", "\"b\"" => "[\"a\", \"b\", \"c\"]", "(1, 2)" => "[(1, 1), (1, 2), (2, 0)]", "2.5" => "[1.0, 2.5, 0.0 / 0.0]", "Size(2)" => "[Size(1), Size(2), Size(3)]"]
    calls = vec(["string(filter($name($value), $items))" for name in COMPARISON_NAMES, (value, items) in values])
    text = ORDERED_TYPE * join("function run_$index(text::String)\n    return $call\nend\n" for (index, call) in enumerate(calls))
    @test find_differences(compile_program(MEANING_LIBRARY * text), text, ["run_$index" => "" for index in eachindex(calls)]) == []
end

# Methods for values for which Julia computes nothing either: the head, the body, the calls that select it, and the values `a`, `b` and `c` of the calls.
const OTHER_METHODS = [
    ("Base.length(x::Symbol)::Int", "return ncodeunits(string(x))", ["length(a)"], [":abc"]),
    ("Base.length(x::Nothing)::Int", "return 0", ["length(a)"], ["nothing"]),
    ("Base.getindex(x::Symbol, place::Int)::Char", "return string(x)[place]", ["a[b]"], [":abc", "2"]),
    ("Base.getindex(x::Symbol, name::String)::String", "return string(x, name)", ["a[b]"], [":abc", "\"d\""]),
    ("Base.setindex!(x::Symbol, value::Int, place::Int)", "requires_place(string(x, value), place)", ["write_place(a, b, c)"], [":abc", "2", "7"]),
    ("Base.push!(x::Symbol, value::Int)::String", "return string(x, value)", ["push!(a::Symbol, b)"], [":abc", "2"]),
    ("Base.pop!(x::Symbol)::String", "return string(x)", ["pop!(a)"], [":abc"]),
    ("Base.:-(x::Symbol)::String", "return string(\"minus \", x)", ["-a"], [":abc"]),
    ("Base.:-(x::Symbol, y::Symbol)::String", "return string(x, \" minus \", y)", ["a - b"], [":abc", ":d"]),
    ("Base.:+(x::Nothing, y::Any)::String", "return string(\"nothing plus \", y)", ["a + b"], ["nothing", "1"]),
    ("Base.:*(x::Symbol, y::Tuple)::Int", "return length(y)", ["a * b"], [":abc", "(1, 2)"]),
    ("Base.:/(x::Symbol, y::Float64)::Float64", "return y / 2", ["a / b"], [":abc", "3.0"]),
    ("Base.div(x::Symbol, y::Int)::Int", "return y", ["div(a, b)", "a ÷ b"], [":abc", "3"]),
    ("Base.:&(x::Float64, y::Float64)::Float64", "return x * y", ["a & b"], ["1.5", "2.0"]),
    ("Base.:<<(x::Symbol, y::Int)::Int", "return y", ["a << b"], [":abc", "3"]),
    ("Base.:^(x::Symbol, y::Int)::Int", "return y", ["a ^ b"], [":abc", "3"]),
    ("Base.:!(x::Symbol)::String", "return string(\"not \", x)", ["!a"], [":abc"]),
    ("Base.sqrt(x::Symbol)::String", "return string(\"root \", x)", ["sqrt(a)"], [":abc"]),
    ("Base.isless(x::Symbol, y::Int)::Bool", "return ncodeunits(string(x)) < y", ["isless(a, b)", "a < b", "b > a", "a <= b", "b >= a"], [":abc", "4"]),
    ("Base.:<(x::Symbol, y::Nothing)::Bool", "return true", ["a < b", "b > a"], [":abc", "nothing"]),
    ("Base.:<=(x::Symbol, y::Float64)::Bool", "return true", ["a <= b", "b >= a"], [":abc", "4.0"]),
    ("Base.iterate(x::Symbol, place::Int = 1)::Union{Nothing,Tuple{Char,Int}}", "place > 3 && return nothing\n return (string(x)[place], place + 1)", ["iterate(a)", "iterate(a, 2)", "join_items(a)"], [":abc"]),
    ("Base.codeunit(x::Symbol, place::Int)::UInt8", "return codeunit(string(x), place)", ["codeunit(a, b)"], [":abc", "2"]),
    ("Base.ncodeunits(x::Symbol)::Int", "return ncodeunits(string(x))", ["ncodeunits(a)"], [":abc"]),
    ("Base.copy(x::Symbol)::String", "return string(x)", ["copy(a)"], [":abc"]),
    ("Base.Int(x::Symbol)::Int", "return ncodeunits(string(x))", ["Int(a)"], [":abc"]),
    ("Base.Float64(x::Nothing)::Float64", "return 0.0", ["Float64(a)"], ["nothing"]),
    ("Base.lastindex(x::Symbol)::Int", "return 3", ["lastindex(a)"], [":abc"])]

# This set is the last one, because stock Julia gets the methods too.
@testset "a method of each function takes values for which nothing computes the call" begin
    functions = String[]
    for (_, _, calls, values) in OTHER_METHODS, call in calls, change in (identity, value -> "hide($value)", value -> "hide($value)::Union{Symbol,Nothing,Int,Float64,String,Tuple}")
        push!(functions, "function run_$(length(functions) + 1)(text::String)\n    $(join(["a", "b", "c"][1:length(values)], ", ")) = $(join(change.(values), ", "))\n    return string($call)\nend\n")
    end
    text = """
        function hide(value)::Any
            return value
        end
        function requires_place(text::String, place::Int)
            throw(ArgumentError(string(text, " has no place ", place)))
        end
        function write_place(items::A, place::B, value::C) where {A, B, C}
            items[place] = value
            return "written"
        end
        function join_items(items::T)::String where {T}
            found = ""
            for item in items
                found = string(found, item, ".")
            end
            return found
        end
        """ * join("function $head\n $body\nend\n" for (head, body, _, _) in OTHER_METHODS) * join(functions)
    for is_direct in (false, true)
        @test find_differences(text, ["run_$index" => "" for index in eachindex(functions)]; is_direct) == []
    end
end
