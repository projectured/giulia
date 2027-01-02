# A function of the language with a list, such as `|(flags...)` and `error("no row ", texts...)`, also when only the run knows the count. An operator stands between the values from left to right, as in
# Julia. Each run is compared with stock Julia.

load_helpers("KeptObjects", "LanguageRun", "LanguageText", "LibraryCalls")

const LANGUAGE_LIST_HEAD = """
    @noinline function hide(value)
        return value
    end
    struct Flags
        bits::Int
    end
    Base.:(|)(one::Flags, other::Flags) = Flags(one.bits | other.bits)
    Base.:(+)(one::Flags, other::Int) = Flags(one.bits + other)
    abstract type Length end
    struct Meter <: Length
        count::Int
    end
    struct Mile <: Length
        count::Int
    end
    Base.:(+)(one::Meter, other::Meter) = Meter(one.count + other.count)
    Base.:(+)(one::Length, other::Length) = Mile(1000 * one.count + other.count)
    # A list with one value calls these methods for one value.
    Base.:(*)(one::Length) = Mile(one.count)
    Base.:(*)(one::Meter) = Meter(one.count + 1)
    Base.:(*)(one::Length, other::Length) = Mile(one.count * other.count)
    # One function for each operator, with values of each type, and one for values of one type.
    join_plus(values...) = +(values...)
    join_times(values...) = *(values...)
    join_bars(values...) = |(values...)
    join_ands(values...) = (&)(values...)
    join_xors(values...) = xor(values...)
    add_numbers(values::Int...) = +(values...)
    add_floats(first::Int, values::Float64...) = +(first, values...)
    add_checks(values::Bool...) = +(values...)
    join_words(values::String...) = *(values...)
    join_flags(first::Flags, second::Flags, flags::Flags...) = |(first, second, flags...)
    remove_flags(flags::UInt16, others...) = UInt16(flags & xor(0xffff, UInt16(|(others...))))
    add_lengths(lengths::Length...) = +(lengths...)
    multiply_lengths(first::Length, lengths::Length...) = *(first, lengths...)
    multiply_meters(lengths::Meter...) = *(lengths...)
    add_behind(flags::Flags, values::Vector{Int}) = +(flags, values...)
    call_with(func::F, values) where {F} = func(values...)
    add_flag(flag::UInt16, others::UInt16...) = |(flag, others...)
    write_all(values...) = string(values...)
    write_words(words::String...) = string("words ", words...)
    write_lengths(lengths::Length...) = string(lengths...)
    function print_all(io::IO, values...)
        print(io, values...)
        println(io, values...)
        print(io, "<", values..., ">")
        return
    end
    function print_to_text(values)
        io = IOBuffer()
        print_all(io, values...)
        return String(take!(io))
    end
    # A method whose value is a print, and one that gets the output as one of its values.
    write_values(io, values) = print(io, "(", values..., ")")
    write_any(values...) = print(values...)
    write_any_line(values...) = println(values...)
    function print_with_any(values)
        io = IOBuffer()
        write_values(io, values)
        write_any(io, values...)
        write_any_line(io, values...)
        write_any_line(io)
        write_any(io)
        return String(take!(io))
    end
    stop_with(texts::String...) = error("Internal error: ", texts...)
    function find_message(values)::String
        try
            stop_with(values...)
            return "no exception"
        catch exception
            return exception isa ErrorException ? exception.msg : "another exception"
        end
    end
    function find_open_message(values)::String
        try
            error(values...)
        catch exception
            return exception isa ErrorException ? exception.msg : "another exception"
        end
    end
    function pick_or_stop(size::Int, texts::String...)::Int
        if size > 0
            return size
        end
        error("no size ", texts...)
    end
    pick_by_choice(size::Int, texts::String...)::Int = size > 0 ? size : error("no size ", texts...)
    function find_pick_message(pick, size::Int, text::String)::String
        try
            return string(pick(size, text, text))
        catch exception
            return exception isa ErrorException ? exception.msg : "another exception"
        end
    end
    Base.show(io::IO, mile::Mile) = print(io, mile.count, " miles")
    function show_error(exception)
        if exception isa MethodError
            return "MethodError"
        end
        return "another exception"
    end
    """

# The statements of a function `run_…(text::String)`, whose variable `size` is the length of the text, 2.
const LANGUAGE_LISTS = [
    "numbers" => "return string(join_plus(1, size), join_plus(1, 2, size), join_plus(1, 2, 3, 4, size), join_times(2, 3, size, 5), join_plus(size), join_times(size))",
    "changed_types" => "return string(join_plus(1, 2.5, size), join_plus(1, size, 0x01, 2.0f0), join_times(true, size, 1.5), typeof(join_plus(0x01, 0x02, size)), typeof(join_plus(true, true)))",
    "one_check" => "return string(join_plus(true), typeof(join_plus(true)), join_times(true), typeof(join_times(true)), join_bars(true), add_checks(true), add_checks(true, true, false))",
    "bits" => "return string(join_bars(1, 4, size), join_ands(7, 6, size), join_xors(1, 3, size, 8), join_bars(size), join_ands(size), join_xors(size), join_bars(true, false, size == 3))",
    "one_type" => "return string(add_numbers(size), add_numbers(1, size), add_numbers(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, size), add_floats(size, 1.5), add_floats(size, 0.1, 0.2, 0.3))",
    "texts" => "return string(join_words(text), join_words(text, \"-\", text), join_times(text), join_times(text, 'c', \"d\"), join_times('c'), join_times('c', 'd', text))",
    "own_methods" => "return string(join_flags(Flags(1), Flags(size)).bits, join_flags(Flags(1), Flags(size), Flags(4), Flags(8)).bits, join_bars(Flags(1), Flags(size), Flags(16)).bits)",
    "parser" => "return string(remove_flags(0x00ff, 0x0001, 0x0010), remove_flags(0x00ff, 0x0001), remove_flags(0x00ff, 0x0001, 0x0002, 0x0004, 0x0100))",
    "selected_methods" => "return string(repr(add_lengths(Meter(1), Meter(size), Meter(3))), repr(add_lengths(Meter(1), Mile(size), Meter(3))), repr(add_lengths(Meter(1), Meter(size))))",
    "one_own_value" => "return string(repr(join_times(Meter(size))), repr(join_times(Mile(size))), repr(multiply_lengths(Meter(size))), repr(multiply_lengths(Mile(size))), repr(multiply_lengths(Meter(size), Mile(3), Meter(4))), repr(multiply_meters(Meter(size))), join_times(size), join_times(text), repr(*((Meter(size),)...)))",
    "written_values" => "return string(add_behind(Flags(size), [1, 2, 3]).bits, add_behind(Flags(size), [1]).bits, +(1, (hide([1, 2]))...), *(size, 2, [3, 4]...))",
    "known_counts" => "return string(|((1, 2, 4)...), (&)((7, 6, size)...), xor((1, size, 8)...), +((size,)...), +((true,)...), *((text,)...), |(((1, 2)..., size)...), *(2, (3, size)..., 5))",
    "first_value" => "return string(add_flag(0x0001), add_flag(0x0001, 0x0002, 0x0010), *(text, hide([text, \"b\"])...), |(size, [8, 16]...))",
    "string" => "return string(write_all(1, 'a', text, 2.5, nothing, :b, [size]), write_all(), write_all(text), write_words(), write_words(text, text), write_lengths(Meter(1), Mile(size)))",
    "prints" => "return print_to_text((1, 'a', text, 2.5, nothing, Mile(size))) * print_to_text(()) * print_to_text([size])",
    "unknown_outputs" => "return print_with_any((1, 'a', text, nothing)) * print_with_any(()) * print_with_any([size, 5])",
    "errors" => "return string(find_message(()), find_message((text, \"c\")), find_open_message((1, text, :c)), find_open_message(()), find_open_message([text]), find_pick_message(pick_or_stop, size, text), find_pick_message(pick_or_stop, 0, text), find_pick_message(pick_by_choice, size, text), find_pick_message(pick_by_choice, 0, text))",
    "called_values" => "return string(call_with(+, [1, 2, size]), call_with(|, (1, 2, 4)), call_with(*, (text, text, text)), call_with(+, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14]))",
]

# The statements that throw.
const LANGUAGE_LIST_ERRORS = [
    "no_value" => "return string(join_plus())",
    "no_number" => "return string(add_numbers())",
    "no_method" => "return string(join_plus(1, 2, text))",
    "no_own_method" => "return string(join_times(Flags(1)))",
    "no_method_for_one" => "return string(join_plus(Flags(1)))",
    "wrong_bits" => "return string(join_bars(1, 2, 2.5))",
    "no_word" => "return string(join_words())",
]

@testset "a function of the language with a list does what Julia does" begin
    functions = join("function run_$name(text::String)\n    size = length(text)\n    $statement\nend\n" for (name, statement) in LANGUAGE_LISTS)
    errors = join("function run_$name(text::String)\n    try\n        $statement\n    catch exception\n        return show_error(exception)\n    end\nend\n" for (name, statement) in LANGUAGE_LIST_ERRORS)
    text = LANGUAGE_LIST_HEAD * functions * errors
    # Only the library has `*` for two texts, as each program has it.
    program = compile_program(CALL_LIBRARY * "\n" * text)
    @test find_differences(program, text, ["run_$name" => "ab" for (name, _) in [LANGUAGE_LISTS; LANGUAGE_LIST_ERRORS]]) == []
end

@testset "`xor` of more than two values puts the operator between them, and an own method takes its values" begin
    hide = "@noinline function hide(value)\n    return value\nend\n"
    values = "string(xor(7, size, 8), xor(1, 2, 4, size), xor(hide(7), hide(size), hide(8)), xor(true, size == 2, true), xor(0x01, size, Int32(4)))"
    flags = """
        struct Flags
            bits::Int
        end
        Base.xor(one::Flags, other::Flags) = Flags(xor(one.bits, other.bits))
        Base.xor(one::Flags, other::Flags, more::Int) = Flags(one.bits + other.bits + more)
        """
    own_values = "string(xor(7, size, 8), xor(Flags(1), Flags(size), 4).bits, xor(Flags(1), Flags(size), Flags(4)).bits, xor(Flags(1), Flags(size), Flags(4), Flags(8)).bits, xor(hide(Flags(1)), Flags(size), 4).bits)"
    for (head, value) in (hide => values, hide * flags => own_values)
        @test compare_bodies(CALL_LIBRARY, head, ["size = length(\"ab\")\nreturn $value"]) == []
    end
end

@testset "the values that an operator with a list does not take yet" begin
    program = compile_program(CALL_LIBRARY * "\n" * LANGUAGE_LIST_HEAD * "add_flags(flags::Flags...) = +(flags...)\nfunction use(text::String)\n    return string(add_flags(Flags(1)))\nend\n")
    result = only(run_calls(program, ["use" => "ab"]))
    @test result.outcome == Giulia.stopped && contains(result.text, "with a list of one value that is no number is not in the language yet")
    # In Julia, the own method is not called here, and each run gives a number. The call of a value of an open type with two values has the same limit.
    own_method = "struct Mark\n    bits::Int\nend\nfunction Base.xor(mark::Mark, flag::Bool)\n    mark.bits == 99 && println(\"no\")\nend\n"
    uses = ["typed" => "join_xors(1, 2, 8)", "values" => "xor(Any[7, 2, 8]...)", "value" => "hide(xor)(7, 2, 8)"]
    program = compile_program(CALL_LIBRARY * "\n" * LANGUAGE_LIST_HEAD * own_method * join("function use_$name(text::String)\n    return string($use)\nend\n" for (name, use) in uses))
    for result in run_calls(program, ["use_$name" => "ab" for (name, _) in uses])
        @test result.outcome == Giulia.stopped && contains(result.text, "`xor` with a list is not in the language yet when a method that can fit has no `return` with a value")
    end
    find_messages(statement) = last.(find_errors(ask_about("function use(values::Int...)\n    return $statement\nend\n")))
    @test find_messages("-(values...)") == ["the call of `-` with a list whose count only the run knows is not in the language yet"]
end
