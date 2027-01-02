# The random comparison of the library of Giulia, the program in the folder `library/`. Each kind of call gets random arguments and runs in three
# ways: in Giulia with the code of the library, in stock Julia with the same code, and in stock Julia with its own functions. The three results
# must be equal, also the type of an exception. Random programs of the whole language also call the functions of the library.

load_helpers("DateComparison", "LanguageComparison", "LanguageRun", "LanguageText", "MatrixComparison", "RandomLanguageProgram")

const LIBRARY_FOLDER = joinpath(dirname(@__DIR__), "library")

# These groups have no functions for texts and numbers. `TaskLibraryTest` has the groups of the tasks, `FileTest` and `StreamTest` have those of the files, `LibraryOutsideTest` has the standard streams and the environment, `ProcessTest` has the commands and the programs, `SocketTest` has the connections, `MonitorTest` has the watched folders, `LibraryFunctionTest` has `Ref`,
# `SignTest` has `|>`, `ArrayLibraryTest`, `CollectionLibraryTest`, `ListLibraryTest` and `RangeLibraryTest` have the functions for arrays, `SetLibraryTest`, `SetUseTest` and `JoinedSetTest` have the sets, `PairTest` and `DictionaryUseTest` have the pairs and the dictionaries,
# `ShowErrorTest` has the output, `TextPartTest` has the parts of a text, `SmallFunctionTest` has `strip`, `replace`, `sum` and the others of their groups, `OrderFunctionTest` has `foldl`, `sort` and `isuppercase`, `CollectionFunctionTest` has the functions for values of any type, `TypeFunctionTest` has the functions that take a type. `ConversionTest` has `String` and
# `MissingLibraryTest` has `missing` and its functions.
# `PowerTest` has `^`, `log10` and `exp10`, and `AngleFunctionTest` has the angles, `log` and `cbrt`: these are functions of Julia that the comparison would replace. `TextFunctionTest`, `ListPartTest`, `FlagListTest`, `IteratorFunctionTest`,
# `DeepCopyTest`, `EncodingFunctionTest`, `ClockTest`, `FloatRangeTest`, `LogTest`, `LogProgramTest` and `VersionNumberTest` have the groups that their names say, `CodeValueTest` has the values for code, `GraphemeTest` has the letters of more than one character and the normal forms, and `MethodQuestionTest` has the methods that `which` gives.
# `PatternTest` has the regular expressions. `DateComparison` has the days and the moments, and a round of this comparison runs its random calls. The same holds for `MatrixComparison` with the matrices.
# `CartesianIndexTest` has the places of a matrix, `DottedCallTest` has the calls with a dot, and `NumberBaseTest` and `OpenNumberTextTest` have `parse` and `tryparse`.
# `ArrayAddressTest` has the address of an array.
# `ThreadTest` has the storage of a task and the threads: `library/storage.gl` needs the dictionaries, which this comparison does not have.
const OTHER_GROUPS = ("library/pointer.gl", "library/generator.gl", "library/task.gl", "library/file.gl", "library/stream.gl", "library/standard.gl", "library/environment.gl", "library/command.gl", "library/pipe.gl", "library/process.gl", "library/address.gl", "library/socket.gl", "library/monitor.gl", "library/channel.gl", "library/asyncmap.gl", "library/storage.gl", "library/thread.gl", "library/reference.gl", "library/missing.gl", "library/function.gl", "library/array.gl", "library/list.gl", "library/range.gl", "library/floatrange.gl", "library/order.gl", "library/fold.gl", "library/set.gl", "library/joinedset.gl", "library/pair.gl", "library/dictionary.gl", "library/output.gl", "library/some.gl", "library/conversion.gl", "library/power.gl", "library/substring.gl", "library/type.gl", "library/trim.gl", "library/search.gl", "library/sum.gl", "library/pattern.gl", "library/match.gl", "library/replacement.gl",
                      "library/grapheme.gl", "library/normalform.gl", "library/codeunits.gl", "library/eachsplit.gl", "library/trigonometry.gl", "library/view.gl", "library/deepcopy.gl", "library/iterator.gl", "library/iteratorsize.gl", "library/flags.gl", "library/exception.gl", "library/clock.gl", "library/date.gl", "library/encoding.gl", "library/operator.gl", "library/write.gl", "library/log.gl", "library/matrix.gl", "library/similar.gl", "library/copying.gl", "library/cartesian.gl", "library/dotted.gl", "library/parse.gl", "library/version.gl", "library/method.gl", "library/core.gl", "library/largenumber.gl")

"The text of each group with functions for texts and numbers, by its name, without the small numbers that `giulia save` writes behind the names."
read_library_groups() = Dict(name => replace(text, r"[₀-₉]+" => "") for (name, text) in Giulia.read_folder(LIBRARY_FOLDER) if endswith(name, ".gl") && !(name in OTHER_GROUPS))
const LIBRARY_TEXT = join((text for (_, text) in sort!(collect(read_library_groups()))), "\n")
"The same text for stock Julia. Its methods of these functions are those of functions of the module, so they do not take the place of the methods of Julia."
const LIBRARY_IN_JULIA = replace(LIBRARY_TEXT, r"^function Base\.(isapprox|nand|nor)\("m => s"function \1(")

# The random arguments

const TEXT_PIECES = ["a", "b", "ab", "A", "Z", ",", ", ", " ", "\n", "0", "9", "é", "É", "ß", "ǅ", "Σ", "日", "\u301", "€", "😀", "\xc3", "\xa9", "\xe2\x82", "\xff", "\xf0\x9f", "\xe9", "\xc0\x80", "\xc1\x81", "\0"]
const PATH_PIECES = ["/", "/", "/", ".", "..", "a", "b.c", ".d", "é", "//", "/../", "/./"]
const SPECIAL_NUMBERS = [0, 1, -1, 2, -2, typemax(Int), typemin(Int), typemax(Int) - 1, typemin(Int) + 1]
const SPECIAL_FLOATS = [0.0, -0.0, Inf, -Inf, NaN, -NaN, 0.5, -0.5, 1.0, -1.0, 1.5, 2.5, -2.5, floatmin(Float64), floatmax(Float64), -floatmax(Float64), nextfloat(0.0),
                        prevfloat(-0.0), 0.49999999999999994, 4503599627370495.5, 4503599627370497.0, 9007199254740993.0, 1.0e308, -1.0e-308]

draw_pieces(random, limit) = join(rand(random, TEXT_PIECES, rand(random, 0:limit)))
draw_text(random) = draw_pieces(random, rand(random) < 0.9 ? 12 : 200)
draw_pattern(random) = draw_pieces(random, 3)
draw_character(random) = first(rand(random, TEXT_PIECES))
"A text whose characters all have a code point in most cases, because one without a code point has no other case and is an error."
draw_cased_text(random) = rand(random) < 0.2 ? draw_text(random) : join(draw_any_case(random) for _ in 1:rand(random, 0:20))
draw_any_case(random) = Char(rand(random) < 0.5 ? rand(random, 0:0x7f) : rand(random) < 0.9 ? rand(random, 0:0x24ff) : rand(random, 0:0x10ffff))
draw_texts(random) = [draw_pieces(random, 4) for _ in 1:rand(random, rand(random) < 0.9 ? (0:5) : (0:60))]

function draw_number(random)
    choice = rand(random)
    return choice < 0.6 ? rand(random, -20:20) : choice < 0.8 ? rand(random, SPECIAL_NUMBERS) : rand(random, Int) >> rand(random, 0:62)
end

function draw_float(random)
    choice = rand(random)
    choice < 0.3 && return rand(random, SPECIAL_FLOATS)
    choice < 0.35 && return reinterpret(Float64, 0x7ff0000000000001 | rand(random, UInt64) & 0x800fffffffffffff)
    choice < 0.45 && return reinterpret(Float64, rand(random, UInt64))
    choice < 0.6 && return rand(random, -20:20) / 2
    return randn(random) * 10.0^rand(random, -5:17)
end

# LLVM 20 to 23 has a fault on a processor with AVX-512: `max` and `min` of an `Int` and a signaling NaN give the number in stock Julia, and Giulia gives NaN
# (probe/max-of-a-signaling-nan.jl). So a NaN beside an `Int` is a quiet one here, and `LibraryFunctionTest` has the signaling one.
function draw_quiet_float(random)
    value = draw_float(random)
    return isnan(value) ? reinterpret(Float64, reinterpret(UInt64, value) | 0x0008000000000000) : value
end

# A part of a text, so that a search and a comparison of the ends find something. It can start or end in the middle of a character.
function draw_part(random, text)
    (ncodeunits(text) == 0 || rand(random) < 0.3) && return draw_pattern(random)
    first = rand(random, 1:ncodeunits(text))
    return String(codeunits(text)[first:min(ncodeunits(text), first + rand(random, 0:6))])
end

"The start or the end of a text with some bytes, or another text."
function draw_end(random, text, is_start)
    rand(random) < 0.3 && return draw_pattern(random)
    count = min(ncodeunits(text), rand(random) < 0.9 ? rand(random, 0:6) : ncodeunits(text))
    return String(is_start ? codeunits(text)[1:count] : codeunits(text)[end-count+1:end])
end

"A name of a file with parts that have a meaning. Each part can be any text."
draw_path(random) = join(rand(random) < 0.1 ? draw_pattern(random) : rand(random, PATH_PIECES) for _ in 1:rand(random, 0:9))

draw_character_of(random, text) = isempty(text) || rand(random) < 0.4 ? draw_character(random) : rand(random, collect(text))
draw_place(random, text) = rand(random) < 0.05 ? draw_number(random) : rand(random, -1:ncodeunits(text)+2)
"A character of the pieces, or one of any code point."
draw_any_character(random) = rand(random, Bool) ? draw_character(random) : Char(rand(random) < 0.5 ? rand(random, 0:0x24ff) : rand(random, 0:0x10ffff))
"The size and the text of a pad. A text without a width is an error."
draw_pad(random) = (rand(random, -2:30), rand(random) < 0.1 ? "\u301" : draw_pattern(random))
"Two floats that are nearly equal in most cases."
draw_near_floats(random) = (first = draw_float(random); (first, rand(random) < 0.2 ? draw_float(random) : first * (1 + randn(random) * 10.0^rand(random, -17:-6))))
draw_near_numbers(random) = (first = draw_number(random); (first, rand(random) < 0.2 ? draw_number(random) : first + rand(random, -1:1)))
"A character with a code point that has these bytes. The language can not read the bytes of another character yet."
draw_valid_character(random) = rand(random, ['a', ',', ' ', '\n', '\0', '\x7f', '\u80', 'é', '\u7ff', '\u800', '€', '\uffff', '\U10000', '😀', '\U10ffff'])

"""
A kind of call: the function, the types of its arguments, the type of its result, and a function that draws random arguments. `is_short` says that
a call with any values ends soon, so that a random program can make it.
"""
struct LibraryCall
    name::String
    argument_types::Vector{String}
    result_type::String
    draw::Function
    is_short::Bool
end

LibraryCall(name, argument_types, result_type, draw; is_short = true) = LibraryCall(name, argument_types, result_type, draw, is_short)

with_text(draw) = random -> (text = draw_text(random); draw(random, text))
draw_numbers(count) = random -> ntuple(_ -> draw_number(random), count)
"Floats of which some are equal, as the ends of a range often are."
draw_floats(count) = random -> (first = draw_float(random); (first, ntuple(_ -> rand(random) < 0.1 ? first : draw_float(random), count - 1)...))
make_number_call(name, count) = LibraryCall(name, fill("Int", count), "Int", draw_numbers(count))
make_float_call(name, count) = LibraryCall(name, fill("Float64", count), "Float64", draw_floats(count))

const LIBRARY_CALLS = [
    LibraryCall("isempty", ["String"], "Bool", random -> (draw_pattern(random),)),
    LibraryCall("thisind", ["String", "Int"], "Int", with_text((random, text) -> (text, draw_place(random, text)))),
    LibraryCall("nextind", ["String", "Int"], "Int", with_text((random, text) -> (text, draw_place(random, text)))),
    LibraryCall("nextind", ["String", "Int", "Int"], "Int", with_text((random, text) -> (text, draw_place(random, text), rand(random) < 0.9 ? rand(random, -1:9) : draw_number(random)))),
    LibraryCall("prevind", ["String", "Int"], "Int", with_text((random, text) -> (text, draw_place(random, text)))),
    LibraryCall("isvalid", ["String", "Int"], "Bool", with_text((random, text) -> (text, draw_place(random, text)))),
    LibraryCall("isvalid", ["String"], "Bool", random -> (rand(random, Bool) ? draw_text(random) : draw_pattern(random),)),
    LibraryCall("isvalid", ["Char"], "Bool", random -> (draw_any_character(random),)),
    LibraryCall("sizeof", ["String"], "Int", random -> (draw_text(random),)),
    LibraryCall("startswith", ["String", "String"], "Bool", with_text((random, text) -> (text, draw_end(random, text, true)))),
    LibraryCall("startswith", ["String", "Char"], "Bool", with_text((random, text) -> (text, isempty(text) || rand(random, Bool) ? draw_character(random) : first(text)))),
    LibraryCall("endswith", ["String", "String"], "Bool", with_text((random, text) -> (text, draw_end(random, text, false)))),
    LibraryCall("endswith", ["String", "Char"], "Bool", with_text((random, text) -> (text, isempty(text) || rand(random, Bool) ? draw_character(random) : last(text)))),
    (LibraryCall(name, ["String"], "Char", random -> (draw_pattern(random),)) for name in ("first", "last", "only"))...,
    (LibraryCall(name, ["String", "Int"], "String", with_text((random, text) -> (text, rand(random) < 0.9 ? rand(random, -1:9) : draw_number(random)))) for name in ("first", "last"))...,
    LibraryCall("occursin", ["String", "String"], "Bool", with_text((random, text) -> (draw_part(random, text), text))),
    LibraryCall("occursin", ["Char", "String"], "Bool", with_text((random, text) -> (draw_character_of(random, text), text))),
    LibraryCall("isletter", ["Char"], "Bool", random -> (draw_any_character(random),)),
    LibraryCall("isspace", ["Char"], "Bool", random -> (rand(random, Bool) ? rand(random, "\t\n\v\r \u85\ua0\u1680\u180e\u2000\u200a\u200b\u2028\u2029\u202f\u205f\u3000") : draw_any_character(random),)),
    LibraryCall("isprint", ["Char"], "Bool", random -> (rand(random, Bool) ? rand(random, "\t\n\v\r \u85\ua0\u1680\u180e\u2000\u200a\u200b\u2028\u2029\u202f\u205f\u3000") : draw_any_character(random),)),
    LibraryCall("titlecase", ["Char"], "Char", random -> (rand(random, Bool) ? Char(rand(random, 0x1c0:0x200)) : draw_any_character(random),)),
    LibraryCall("uppercasefirst", ["String"], "String", random -> (draw_cased_text(random),)),
    LibraryCall("codepoint", ["Char"], "UInt32", random -> (draw_any_character(random),)),
    # In Julia the result is a `SubString`, so no random program makes this call.
    (LibraryCall("textwidth", [type], "Int", random -> (draw(random),)) for (type, draw) in (("Char", draw_any_character), ("String", draw_text)))...,
    (LibraryCall(name, [type], type, random -> (draw(random),)) for name in ("lowercase", "uppercase") for (type, draw) in (("Char", draw_any_character), ("String", draw_cased_text)))...,
    (LibraryCall(name, ["String", "Int"], "String", random -> (draw_text(random), rand(random, -2:30)); is_short = false) for name in ("lpad", "rpad"))...,
    (LibraryCall(name, ["String", "Int", "String"], "String", random -> (draw_text(random), draw_pad(random)...); is_short = false) for name in ("lpad", "rpad"))...,
    (LibraryCall(name, ["String", "Int", "Char"], "String", random -> (draw_text(random), rand(random, -2:30), draw_valid_character(random)); is_short = false) for name in ("lpad", "rpad"))...,
    LibraryCall("isdigit", ["Char"], "Bool", random -> (rand(random, Bool) ? rand(random, '*':'?') : draw_character(random),)),
    LibraryCall("join", ["Vector{String}"], "String", random -> (draw_texts(random),)),
    LibraryCall("join", ["Vector{String}", "String"], "String", random -> (draw_texts(random), draw_pattern(random))),
    LibraryCall("join", ["Vector{String}", "Char"], "String", random -> (draw_texts(random), draw_valid_character(random))),
    LibraryCall("join", ["Vector{String}", "String", "String"], "String", random -> (draw_texts(random), draw_pattern(random), draw_pattern(random))),
    LibraryCall("repeat", ["String", "Int"], "String", random -> (text = draw_pattern(random); (text, rand(random, isempty(text) ? SPECIAL_NUMBERS : -2:9))); is_short = false),
    LibraryCall("repeat", ["Char", "Int"], "String", random -> (draw_valid_character(random), rand(random, -2:9)); is_short = false),
    (LibraryCall(name, ["String"], "Bool", random -> (draw_path(random),)) for name in ("isabspath", "isdirpath"))...,
    (LibraryCall(name, ["String"], "String", random -> (draw_path(random),)) for name in ("dirname", "basename", "normpath"))...,
    (LibraryCall(name, ["String"], "Tuple{String,String}", random -> (draw_path(random),); is_short = false) for name in ("splitdir", "splitext"))...,
    LibraryCall("splitpath", ["String"], "Vector{String}", random -> (draw_path(random),); is_short = false),
    (LibraryCall("joinpath", fill("String", count), "String", random -> ntuple(_ -> draw_path(random), count)) for count in 2:6)...,
    LibraryCall("joinpath", ["Vector{String}"], "String", random -> ([draw_path(random) for _ in 1:rand(random, 0:7)],)),
    (make_number_call(name, 2) for name in ("max", "min", "fld", "cld", "mod", "mod1", "fld1"))...,
    # For each base but 2, Julia computes the power with a logarithm that can round up, so `prevpow(8, typemax(Int))` is negative there. `LibraryFunctionTest` has the large numbers.
    LibraryCall("prevpow", ["Int", "Int"], "Int", random -> rand(random, Bool) ? (2, draw_number(random)) : (draw_number(random), rand(random, -2:rand(random, (20, 2^20, 2^40))))),
    (make_number_call(name, 3) for name in ("max", "min", "clamp"))...,
    (make_number_call(name, 1) for name in ("abs", "sign"))...,
    (make_float_call(name, 2) for name in ("max", "min", "mod"))...,
    (make_float_call(name, 3) for name in ("max", "min", "clamp"))...,
    (make_float_call(name, 1) for name in ("abs", "sign", "floor", "ceil"))...,
    (LibraryCall(name, ["Int"], "Bool", draw_numbers(1)) for name in ("isodd", "iseven"))...,
    (LibraryCall(name, types, "Float64", draw) for name in ("max", "min") for (types, draw) in ((["Int", "Float64"], random -> (draw_number(random), draw_quiet_float(random))), (["Float64", "Int"], random -> (draw_quiet_float(random), draw_number(random)))))...,
    LibraryCall("divrem", ["Int", "Int"], "Tuple{Int,Int}", draw_numbers(2)),
    LibraryCall("ndigits", ["Int"], "Int", random -> (rand(random, Bool) ? draw_number(random) : rand(random, (1, -1)) * (10^rand(random, 0:18) - rand(random, 0:1)),)),
    LibraryCall("clamp", ["Float64", "Int", "Int"], "Float64", random -> (draw_float(random), draw_number(random), draw_number(random))),
    LibraryCall("mod", ["Float64", "Int"], "Float64", random -> (draw_float(random), draw_number(random))),
    LibraryCall("mod", ["Int", "Float64"], "Float64", random -> (draw_number(random), draw_float(random))),
    make_float_call("copysign", 2),
    make_float_call("eps", 1),
    LibraryCall("nextfloat", ["Float64", "Int"], "Float64", random -> (draw_float(random), rand(random, Bool) ? rand(random, -3:3) : draw_number(random))),
    (LibraryCall(name, [type], "Bool", random -> (draw(random),)) for name in ("signbit",) for (type, draw) in (("Int", draw_number), ("Float64", draw_float)))...,
    LibraryCall("isapprox", ["Float64", "Float64"], "Bool", draw_near_floats),
    LibraryCall("isapprox", ["Int", "Int"], "Bool", draw_near_numbers),
    LibraryCall("isapprox", ["Int", "Float64"], "Bool", random -> (number = draw_number(random); (number, Float64(number) * (1 + randn(random) * 10.0^rand(random, -17:-6))))),
    LibraryCall("isapprox", ["Float64", "Int"], "Bool", random -> (number = draw_number(random); (Float64(number) * (1 + randn(random) * 10.0^rand(random, -17:-6)), number))),
    LibraryCall("cmp", ["String", "String"], "Int", with_text((random, text) -> (text, rand(random, Bool) ? draw_end(random, text, true) : draw_text(random)))),
    LibraryCall("isascii", ["String"], "Bool", random -> (rand(random, Bool) ? draw_text(random) : join(rand(random, "ab,\x7f", 5)),)),
    (LibraryCall(name, ["Char"], "Bool", random -> (draw_any_character(random),)) for name in ("isuppercase", "islowercase", "isascii", "isxdigit", "isnumeric"))...]

describe_call(call::LibraryCall) = "$(call.name)($(join(call.argument_types, ", ")))"

"""
The kinds of calls that the library has a method for, by the heads of its methods. A type below `AbstractString` counts as `String`, and `PartFunctionTest` has the parts of texts. A helper has no function
that Julia exports, `OrderFunctionTest`, `TypeFunctionTest` and `TextFunctionTest` have the methods for a number of each type `N`, `NumberRangeTest` has those for a place of
another whole number of the type `I`, and `PartFunctionTest` has those with a function of the type `F`. `CollectionFunctionTest` has the methods for a value of any type `V`, those for items of the type `I`, those with a `Float32`, and the keywords. `GeneratorTest` has the methods of `max` and `min` with the type `V` and with a `Float32`.
"""
function list_library_methods()
    heads = eachmatch(r"^function (\w+)\(([^()]*)\)(.*(?:\n.*<:.*)*)"m, LIBRARY_IN_JULIA)
    write_type(argument, limits) = replace(first(split(last(split(argument, "::")), " = ")), r"\b[A-Z]\b" => letter -> occursin("$letter<:AbstractString", limits) ? "String" : letter)
    methods = [(name, split(first(split(arguments, ";")), r",\s+"), limits) for (name, arguments, limits) in heads]
    typed_methods = [(name, write_type.(arguments, limits)) for (name, arguments, limits) in methods if all(contains("::"), arguments)]
    return unique("$name($(join(types, ", ")))" for (name, types) in typed_methods if Base.isexported(Base, Symbol(name)) && !(last(types) in ("I", "N")) && !(first(types) in ("F", "I", "V")) && !("Float32" in types))
end

# A program in the language that reads the arguments of many calls from one text, makes the calls, and writes the results into one text.
# `run_<n>` makes the calls of the kind n.

const DRIVER_FUNCTIONS = """
mutable struct ArgumentReader
    text::String
    place::Int
end

function read_bits!(reader::ArgumentReader)
    bits = UInt64(0)
    for index in 0:7
        bits = bits << 8 | UInt64(codeunit(reader.text, reader.place + index))
    end
    reader.place = reader.place + 8
    return bits
end

function read_int!(reader::ArgumentReader)
    return reinterpret(Int, read_bits!(reader))
end

function read_float!(reader::ArgumentReader)
    return reinterpret(Float64, read_bits!(reader))
end

function read_string!(reader::ArgumentReader)
    count = read_int!(reader)
    bytes = UInt8[]
    for index in 1:count
        push!(bytes, codeunit(reader.text, reader.place + index - 1))
    end
    reader.place = reader.place + count
    return String(copy(bytes))
end

function read_char!(reader::ArgumentReader)
    text = read_string!(reader)
    return text[1]
end

function read_strings!(reader::ArgumentReader)
    texts = String[]
    for index in 1:read_int!(reader)
        push!(texts, read_string!(reader))
    end
    return texts
end

function write_bits!(bytes::Vector{UInt8}, bits::UInt64)
    for index in 0:7
        push!(bytes, UInt8(bits >>> (56 - 8 * index) & UInt64(255)))
    end
end

function write_result!(bytes::Vector{UInt8}, value::Bool)
    push!(bytes, UInt8(1))
    if value
        push!(bytes, UInt8(1))
    else
        push!(bytes, UInt8(0))
    end
end

function write_result!(bytes::Vector{UInt8}, value::Int)
    push!(bytes, UInt8(2))
    write_bits!(bytes, reinterpret(UInt64, value))
end

function write_result!(bytes::Vector{UInt8}, value::UInt32)
    push!(bytes, UInt8(9))
    write_bits!(bytes, UInt64(value))
end

function write_result!(bytes::Vector{UInt8}, value::Float64)
    push!(bytes, UInt8(3))
    write_bits!(bytes, reinterpret(UInt64, value))
end

function write_text!(bytes::Vector{UInt8}, text::String)
    write_bits!(bytes, UInt64(ncodeunits(text)))
    for index in 1:ncodeunits(text)
        push!(bytes, codeunit(text, index))
    end
end

function write_result!(bytes::Vector{UInt8}, value::String)
    push!(bytes, UInt8(4))
    write_text!(bytes, value)
end

function write_result!(bytes::Vector{UInt8}, texts::Vector{String})
    push!(bytes, UInt8(7))
    write_bits!(bytes, UInt64(length(texts)))
    for text in texts
        write_text!(bytes, text)
    end
end

function write_result!(bytes::Vector{UInt8}, pair::Tuple{String,String})
    push!(bytes, UInt8(8))
    write_text!(bytes, pair[1])
    write_text!(bytes, pair[2])
end

function write_result!(bytes::Vector{UInt8}, pair::Tuple{Int,Int})
    push!(bytes, UInt8(10))
    write_bits!(bytes, reinterpret(UInt64, pair[1]))
    write_bits!(bytes, reinterpret(UInt64, pair[2]))
end

function write_result!(bytes::Vector{UInt8}, value::Char)
    if Char(Int(value)) != value
        error("the bytes of the character are not the UTF-8 of its code point")
    end
    push!(bytes, UInt8(6))
    write_bits!(bytes, UInt64(Int(value)))
end

function write_exception!(bytes::Vector{UInt8}, exception)
    push!(bytes, UInt8(5))
    if exception isa BoundsError
        write_text!(bytes, "BoundsError")
    elseif exception isa StringIndexError
        write_text!(bytes, "StringIndexError")
        write_bits!(bytes, reinterpret(UInt64, exception.index))
    elseif exception isa DivideError
        write_text!(bytes, "DivideError")
    elseif exception isa ArgumentError
        write_text!(bytes, "ArgumentError")
    elseif exception isa MethodError
        write_text!(bytes, "MethodError")
    elseif exception isa InexactError
        write_text!(bytes, "InexactError")
    elseif exception isa DomainError
        write_text!(bytes, "DomainError")
    elseif exception isa ErrorException
        write_text!(bytes, "ErrorException")
    else
        write_text!(bytes, "another exception")
    end
end

function describe_characters(text::String)::String
    bytes = UInt8[]
    is_letter = false
    is_space = false
    width = -1
    lower = 0
    upper = 0
    for code in 0:2097151
        character = Char(code)
        new_lower = Int(lowercase(character)) - code
        new_upper = Int(uppercase(character)) - code
        if isletter(character) != is_letter || isspace(character) != is_space || textwidth(character) != width || new_lower != lower || new_upper != upper
            is_letter = isletter(character)
            is_space = isspace(character)
            width = textwidth(character)
            lower = new_lower
            upper = new_upper
            write_bits!(bytes, UInt64(code))
            write_result!(bytes, is_letter)
            write_result!(bytes, is_space)
            write_result!(bytes, width)
            write_result!(bytes, lower)
            write_result!(bytes, upper)
        end
    end
    return String(copy(bytes))
end
"""

const READERS = Dict("Int" => "read_int!", "Float64" => "read_float!", "String" => "read_string!", "Char" => "read_char!", "Vector{String}" => "read_strings!")

function make_driver(number, call::LibraryCall)
    names = ["a$place" for place in eachindex(call.argument_types)]
    reads = join(("            $name = $(READERS[type])(reader)\n" for (name, type) in zip(names, call.argument_types)))
    return """
        function run_$number(text::String)::String
            reader = ArgumentReader(text, 1)
            bytes = UInt8[]
            while reader.place <= ncodeunits(text)
        $(reads)            try
                    write_result!(bytes, $(call.name)($(join(names, ", "))))
                catch exception
                    write_exception!(bytes, exception)
                end
            end
            return String(copy(bytes))
        end
        """
end

const DRIVER_TEXT = DRIVER_FUNCTIONS * join((make_driver(number, call) for (number, call) in enumerate(LIBRARY_CALLS)), "\n")

"The library and the drivers in Giulia. Each process of the comparison compiles them one time."
const get_library_program = OncePerProcess{CompiledProgram}(() -> compile_program(LIBRARY_TEXT * "\n" * DRIVER_TEXT))
"The drivers in stock Julia, with the code of the library or with the functions of Julia."
const get_own_module = OncePerProcess{Module}(() -> define_in_julia(LIBRARY_IN_JULIA * "\n" * DRIVER_TEXT))
const get_base_module = OncePerProcess{Module}(() -> define_in_julia(DRIVER_TEXT))

write_argument(io, value::Int) = write(io, hton(value))
write_argument(io, value::Float64) = write(io, hton(reinterpret(UInt64, value)))
write_argument(io, value::String) = (write(io, hton(ncodeunits(value))); write(io, value))
write_argument(io, value::Char) = write_argument(io, string(value))
write_argument(io, values::Vector{String}) = (write(io, hton(length(values))); foreach(value -> write_argument(io, value), values))
write_arguments(calls) = (io = IOBuffer(); foreach(arguments -> foreach(value -> write_argument(io, value), arguments), calls); String(take!(io)))

"The result of a call that threw: the type of the exception, and the index of a `StringIndexError`."
struct ThrownException
    name::String
    index::Int
end

read_counted_text(io) = String(read(io, ntoh(read(io, Int))))

function read_result(io)
    kind = read(io, UInt8)
    kind == 1 && return read(io, UInt8) == 1
    kind == 2 && return ntoh(read(io, Int))
    kind == 3 && return reinterpret(Float64, ntoh(read(io, UInt64)))
    kind == 4 && return read_counted_text(io)
    kind == 6 && return Char(ntoh(read(io, Int)))
    kind == 7 && return [read_counted_text(io) for _ in 1:ntoh(read(io, Int))]
    kind == 8 && return (read_counted_text(io), read_counted_text(io))
    kind == 9 && return UInt32(ntoh(read(io, UInt64)))
    kind == 10 && return (ntoh(read(io, Int)), ntoh(read(io, Int)))
    name = read_counted_text(io)
    return ThrownException(name, name == "StringIndexError" ? ntoh(read(io, Int)) : 0)
end

function read_results(text)
    io = IOBuffer(text)
    results = Any[]
    while !eof(io)
        push!(results, read_result(io))
    end
    return results
end

# Two `NaN`s are equal, because no compiler promises the bits of a `NaN` that an operation makes (decision 9 of the plan of the values).
is_same_result(a, b) = a === b || a isa Union{Tuple,Vector} && a == b || a isa Float64 && b isa Float64 && isnan(a) && isnan(b)

"""
Make `count` random calls of each kind in the three ways. Return the number of the calls, of those that throw, of those whose results differ,
and of those whose results are a `NaN` with other bits than in Julia.
"""
function compare_library_calls(random, count)
    arguments = [[call.draw(random) for _ in 1:count] for call in LIBRARY_CALLS]
    texts = map(write_arguments, arguments)
    answers = run_calls(get_library_program(), ["run_$number" => text for (number, text) in enumerate(texts)])
    calls = different = thrown = other_nan_bits = 0
    for (number, call) in enumerate(LIBRARY_CALLS)
        run_module(julia_module) = read_results(Base.invokelatest(() -> getglobal(julia_module, Symbol("run_$number"))(texts[number])))
        answers[number].outcome == Giulia.passed || error("the calls of $(describe_call(call)) end with $(answers[number].text)")
        expected, own, given = run_module(get_base_module()), run_module(get_own_module()), read_results(answers[number].text)
        length(expected) == length(own) == length(given) == count || error("a call of $(describe_call(call)) has no result")
        differences = [index for index in 1:count if !is_same_result(expected[index], own[index]) || !is_same_result(expected[index], given[index])]
        calls += count
        thrown += Base.count(result -> result isa ThrownException, expected)
        other_nan_bits += Base.count(index -> expected[index] isa Float64 && isnan(expected[index]) && expected[index] !== given[index], 1:count)
        different += length(differences)
        for index in first(differences, 3)
            println("$(describe_call(call)) of $(arguments[number][index]) gives $(repr(given[index])) in Giulia, $(repr(own[index])) in Julia with this code, ",
                    "and $(repr(expected[index])) in Julia")
        end
    end
    return (; calls, thrown, different, other_nan_bits)
end

"""
Compare the class, the width and the cases of each character in Giulia with those of Julia, also of each number above the last code point. Return the
number of the characters where one of them changes, and whether there is a difference. Then the tables of the library need `make-character-tables.jl` again.
"""
function compare_characters()
    answer = only(run_calls(get_library_program(), ["describe_characters" => ""]))
    answer.outcome == Giulia.passed || error("the look at each character ends with $(answer.text)")
    base_module = get_base_module()
    expected = Base.invokelatest(() -> base_module.describe_characters(""))
    return (; changes = div(ncodeunits(expected), 39), is_different = answer.text != expected)
end

"Whether a call shows the sign of a `NaN`. A random program can give it a `NaN` that an operation makes, and no compiler promises the sign of such a `NaN`."
shows_nan_sign(call) = call.name in ("signbit", "copysign") && "Float64" in call.argument_types

const LIBRARY_FUNCTIONS = [LanguageFunction(call.name, call.argument_types, 0, [], call.result_type) for call in LIBRARY_CALLS if call.is_short && !shows_nan_sign(call)]
const KNOWN_LIBRARY_TEXT = TEXT_FUNCTIONS * "\n" * LIBRARY_TEXT
const KNOWN_LIBRARY_MODULE = define_in_julia(TEXT_FUNCTIONS * "\n" * LIBRARY_IN_JULIA)

"""
Run `count` random programs of the whole language that call the functions of the library, and compare each call with stock Julia. A call that stops
for two methods without a winner, or for something that the language does not have yet, counts apart, as in the comparison `language`.
"""
function compare_library_programs(random, count)
    calls = different = no_winner = limited = 0
    for _ in 1:count
        text, runs = make_language_program(random; functions = LIBRARY_FUNCTIONS)
        program_calls = [run => argument for run in runs for argument in ("", "héllo")]
        differences = find_differences(text, program_calls; known_text = KNOWN_LIBRARY_TEXT, known = KNOWN_LIBRARY_MODULE, is_interpreted = true, time_limit = 0.02)
        calls += length(program_calls)
        if !isempty(differences)
            program_module = define_in_julia(text; known = KNOWN_LIBRARY_MODULE, is_interpreted = true)
            divided = divide_differences(text, differences, program_module; known_text = KNOWN_LIBRARY_TEXT, known = KNOWN_LIBRARY_MODULE)
            no_winner += divided.no_winner
            limited += divided.limited
            differences = divided.differences
        end
        different += length(differences)
        isempty(differences) || println("These calls differ: ", join(differences, '\n'), "\nin the program:\n$text\n")
    end
    return (; calls, different, no_winner, limited)
end

"A round of the comparison `library`."
function compare_library(random, call_count, program_count)
    direct, dates, programs = compare_library_calls(random, call_count), compare_random_dates(random, 4 * call_count), compare_library_programs(random, program_count)
    matrices = compare_random_matrices(random, 4 * call_count)
    return (; calls = direct.calls + dates.calls + matrices.calls, direct.thrown, direct.other_nan_bits, program_calls = programs.calls, programs.no_winner, programs.limited,
            different = direct.different + dates.different + matrices.different + programs.different)
end
