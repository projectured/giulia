# `has_language_meaning` of the compiler says whether the language computes a call for values of some exact types. This test compares it with the two programs that compute the calls: the
# checker, which takes or refuses a call whose types it knows, and the run process, which computes a call or ends the run when only the run knows the types.

load_helpers("LanguageRun")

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
    ("String(a)", "write `String(copy(bytes))`, because `String(bytes)` empties the array in Julia"),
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

@testset "the run process computes a call for which the language computes something, and no other one" begin
    calls = [(name, call, count) for (name, call, count) in list_meaning_calls() if count < 3]
    errors = find_check_errors(ask_about(join("function check_$index(a::Any, b::Any)\n" * write_meaning_body(call) for (index, (_, call, _)) in enumerate(calls))))
    @test [calls[index][2] for index in sort!(collect(keys(errors)))] == ["Bool(a)", "String(a)"]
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
        return has_meaning(names, name, types) != refuses_values(result) || is_known_refusal(call, types, result.text) ? nothing : (call, types, result.text)
    end
    @test length(runs) > 10_000
    @test filter(!isnothing, different) == []
end
