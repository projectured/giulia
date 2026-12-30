# Compares the small forms with stock Julia: a loop with a step, `end` in an index, an array with the type of its elements, a new array with a
# number of elements, and a text or a character with letters by their numbers. Also the abstract types above the types of the language.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const SMALL_FORM_PROGRAM = read(joinpath(@__DIR__, "SmallFormProgram.gl"), String)
const SMALL_FORM_CALLS = [String(m[1]) => argument for m in eachmatch(r"^function (run_\w+)\(text::String\)$"m, SMALL_FORM_PROGRAM) for argument in ("", "hello", "a", "café")]

@testset "the small forms do the same as in stock Julia" begin
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(SMALL_FORM_PROGRAM, SMALL_FORM_CALLS; copy_limit) == []
    end
end

@testset "a search for free memory at each new value keeps an array with elements that have no value" begin
    program = compile_program(SMALL_FORM_PROGRAM)
    get_ends(results) = [(result.outcome, result.text) for result in results]
    each_value = withenv(() -> run_calls(program, SMALL_FORM_CALLS), "GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1")
    @test get_ends(each_value) == get_ends(run_calls(program, SMALL_FORM_CALLS))
end

"The groups of the library with `SubString{String}`, and the groups that they need."
const PART_LIBRARY = join(map(read_library_group, ["text.gl", "substring.gl", "order.gl", "range.gl", "list.gl", "array.gl", "number.gl", "function.gl", "character.gl", "output.gl"]), "\n")

# The language makes a method for each print and each hash here. It has a value of a type below `Number` or `AbstractString` beside an open type, which no method of a program can have.
const OPEN_PRINT_PROGRAM = """
    struct Money <: Number
        amount::Int
    end
    function Base.hash(money::Money, seed::UInt64)
        return hash(money.amount, seed)
    end
    struct Ratio <: Real
        amount::Int
    end
    function Base.show(io::IO, ratio::Ratio)
        print(io, "1/", ratio.amount)
    end
    @noinline function hide(value)::Any
        return value
    end
    @noinline function choose_money(text::String)::Union{Nothing,Money}
        if text == ""
            return nothing
        end
        return Money(ncodeunits(text))
    end
    @noinline function choose_ratio(text::String)::Union{Nothing,Ratio}
        if text == ""
            return nothing
        end
        return Ratio(ncodeunits(text))
    end
    @noinline function choose_part(text::String)::Union{Nothing,SubString{String}}
        if text == ""
            return nothing
        end
        return SubString(text, 1)
    end
    function get_text(io::IOBuffer)::String
        return String(Base.take!(io))
    end
    """ * join(map(["money" => "Money(3)", "ratio" => "Ratio(3)", "part" => "SubString(\"a part\", 3)"]) do (name, value)
        """
        function run_union_$name(text::String)
            value = choose_$name(text)
            io = IOBuffer()
            print(io, value)
            print(io, " ")
            show(io, value)
            print(io, " ")
            showerror(io, value)
            return string(string(value), " ", repr(value), " \$value ", get_text(io))
        end
        function run_values_$name(text::String)
            value = $value
            io = IOBuffer()
            print(io, value, " ", choose_$name(text))
            println(io, value, hide(text), hide(1))
            print(io, hide(value), value)
            return string(get_text(io), value, hide(text), choose_$name(text))
        end
        function run_target_$name(text::String)
            value = $value
            io = IOBuffer()
            target = hide(io)
            print(target, value)
            print(target, value, " ", hide(text))
            println(target, choose_$name(text), value)
            return get_text(io)
        end
        """
    end) * join(map(["money", "part"]) do name
        """
        function run_hash_$name(text::String)
            value = choose_$name(text)
            if value === nothing
                return string(hash(value) == hash(nothing))
            end
            return string(hash(value) == hash(choose_$name(text)), hash(value) == hash(hide(value)), hash(value) == hash(choose_$name("other")), hash(value) == hash(nothing))
        end
        """
    end)

@testset "a print and a hash of a value below `Number` or `AbstractString` beside an open type give what they give in stock Julia" begin
    calls = [name => text for name in getindex.(eachmatch(r"function (run_\w+)", OPEN_PRINT_PROGRAM), 1) for text in ("", "ab", "a \"café\"")]
    @test length(calls) == 33
    @test find_differences(compile_program(PART_LIBRARY * OPEN_PRINT_PROGRAM), OPEN_PRINT_PROGRAM, calls) == []
end

# Julia finds no winner between such a method and its own one for a `Number`.
@testset "a method of a program with a value below `Number` beside an open type is an error" begin
    heads = ["Base.isless(value::Money, other::Union{Nothing,Money})" => ("Base.isless", "other", "Union{Nothing,Money}"), "Base.:(+)(value::Money, other)" => ("Base.:(+)", "other", "Any"),
             "Base.:(==)(value::Money, other::Union{Nothing,Money})" => ("Base.:(==)", "other", "Union{Nothing,Money}"),
             # An argument without a name has its place in the message.
             "Base.:(+)(value::Money, ::Any)" => ("Base.:(+)", "2", "Any"), "Base.isless(::Money, ::Number)" => ("Base.isless", "2", "Number"), "Base.:(+)(::Any, ::Money)" => ("Base.:(+)", "1", "Any")]
    for (head, (name, argument, type)) in heads
        errors = find_errors(ask_about("struct Money <: Number\n amount::Int\nend\nfunction $head\n return nothing\nend\n"))
        @test "Julia has methods of `$name` for the types below Number, and Money is one, so the argument $argument needs an exact type or an abstract type of the program, it has $type" in last.(errors)
    end
end

@testset "a method of `convert` for a struct with type parameters below `Real` can have an argument without a name" begin
    for argument in ("::Type{Box{T}}", "type::Type{Box{T}}")
        program = "struct Box{T} <: Real\n    value::T\nend\nfunction Base.convert($argument, box::Box{T}) where {T}\n    return box\nend\nfunction run_box(text::String)\n    return string(convert(Box{Int}, Box(length(text))).value)\nend\n"
        @test find_differences(compile_program(PART_LIBRARY * program), program, ["run_box" => "abc"]) == []
    end
end

# The bytes of the arrays that end get the value 255, and each new array must have only zeros. In stock Julia, its bits can be any.
const USED_MEMORY_PROGRAM = """
    function add_and_fill(count::Int)
        bytes = Vector{UInt8}(undef, count)
        sum = 0
        for index in 1:count
            sum = sum + Int(bytes[index])
            bytes[index] = UInt8(255)
        end
        return sum
    end
    function add_new_arrays(text::String)
        sum = 0
        for round in 1:8
            for count in [0, 1, 8, 100, 1056, 4096, 65536, 200000]
                sum = sum + add_and_fill(count)
            end
        end
        return "\$sum"
    end
    """

@testset "a new array of numbers has only zeros, also in memory that a search made free" begin
    program = compile_program(USED_MEMORY_PROGRAM)
    # Each value brings a search, which fills a free page with a pattern; the searches of the tests; and a process whose memory has room for one round.
    for settings in (("GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1"), (),
                     ("GIULIA_SEARCH_EACH" => nothing, "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => nothing))
        (result,) = withenv(() -> run_calls(program, ["add_new_arrays" => ""]; memory_limit = 2^20), settings...)
        @test (result.outcome, result.text) == (Giulia.passed, "0")
    end
end

@testset "a text and a character with any letters" begin
    random = MersenneTwister(5)
    texts = [make_random_literal(random) for _ in 1:1500]
    # A text in quotes, and one that is deeper in its line, or in the middle of a statement.
    definitions = [replace(rand(random, ("function f()\n    return |\nend", "function f(a::Int)\n    if a == 1\n        g(|, a)\n    end\n    return a\nend", "const A = |")), "|" => text)
                   for text in texts]
    readers = compare_readers(definitions)
    @test readers.different == 0
    @test readers.accepted > 700
    printed = compare_printed(definitions)
    @test printed.different == 0
    @test printed.accepted == readers.accepted
    # The bytes in the program that runs, of texts without a value in them.
    accepted = first(filter(text -> Meta.parse(text; raise = false) isa String && isempty(find_messages("const A = $text")), texts), 300)
    program = join("function run_text_$index(text::String)\n    return $text\nend\n" for (index, text) in enumerate(accepted))
    @test find_differences(program, ["run_text_$index" => "" for index in eachindex(accepted)]) == []
end
