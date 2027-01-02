# A value that only new code makes goes into the finished code of a program. The build left out the methods for the type of such a value, because no function of the program makes it. Finished
# code shows, compares and hashes the value as stock Julia does, and no value ends the program.
#
# The test is in Julia, because a test in Giulia can not build a program with new code: its server has no branch `giulia-compiler`, and the merge and the build need about 25 seconds, where such a
# test can use 1 second. The program goes into a copy of the store that `RunCodeBuildTest` uses, because the merge of the compiler and the build need more than the limit together.

load_helpers("PreparedMerge", "LanguageText")

"Definitions that mean the same in both languages. No function of the program makes a `Level`."
const NEW_VALUE_THINGS = """
    struct Level{T}
        value::T
    end

    function Base.show(io::IO, level::Level)
        print(io, "level ", level.value)
    end

    function Base.:(==)(first::Level, second::Level)::Bool
        return first.value == second.value
    end

    function Base.hash(level::Level, seed::UInt64)::UInt64
        return hash(level.value, seed)
    end

    # Only the run knows the types of the values.
    function describe_values(first::Any, second::Any)
        return (first == second, isequal(first, second), hash(first) == hash(second), string("<", first, ">"), repr(second))
    end

    function double_number(number::Int)
        return 2 * number
    end

    function double_value(value::Any)
        return double_number(value)
    end

    # The result has a type that only the run makes.
    function wrap(value::T) where {T}
        return Level{T}(value)
    end
    """

const NEW_VALUE_GROUPS = ["pair.gl", "set.gl", "dictionary.gl", "range.gl", "list.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]

"""
A program that reads texts, each with a byte 4 behind it, and writes for each one what it gives. It catches no exception and writes no text of one, so it needs no names of methods for itself.
"""
const NEW_VALUE_PROGRAM = """
    $(join(map(read_library_group, NEW_VALUE_GROUPS), "\n"))
    $NEW_VALUE_THINGS
    function read_next_text()
        bytes = UInt8[]
        byte = compiler_make_bytes(1)
        while compiler_read_bytes!(0, byte, 1, 1) == 1 && byte[1] != 4
            push!(bytes, byte[1])
        end
        return compiler_make_text(bytes)
    end

    function answer_texts()
        # Both functions are in the file for values whose types only the run knows.
        values = Any[1, "a"]
        print(describe_values(values[1], values[2]), double_value(values[1]), "\\x04")
        ccall((:fflush, COMPILER_LIBC), Int32, (Int,), 0)
        text = read_next_text()
        while text != ""
            print(repr(run_code(parse_code(text))), "\\x04")
            ccall((:fflush, COMPILER_LIBC), Int32, (Int,), 0)
            text = read_next_text()
        end
    end
    """

"Values whose types the finished program does not make, each one with another value of its type."
const NEW_VALUES = ["1:3" => "1:4", "1:2:9" => "1:2:7", "\"a\" => 1" => "\"b\" => 1", "Dict(\"a\" => 1)" => "Dict(\"a\" => 2)", "Set([1.5])" => "Set([2.5])", "(; size = 2, tag = \"x\")" => "(; size = 2, tag = \"y\")",
    "Level{Int}(2)" => "Level{Int}(3)", "Level{Float64}(2.5)" => "Level{Float64}(3.5)", "wrap(wrap(1:3))" => "wrap(wrap(1:4))", "Any[1:3, \"a\" => 1, (; a = 'b')]" => "Any[1:3, \"a\" => 1, (; a = 'c')]",
    "(1:3, Level{Bool}(true))" => "(1:3, Level{Bool}(false))"]

module NewValueInJulia end
include_string(NewValueInJulia, NEW_VALUE_THINGS)
run_in_julia(text) = repr(Core.eval(NewValueInJulia, Meta.parse(text)); context = :module => NewValueInJulia)

@testset "a value that only new code makes goes into finished code" begin
    mktempdir() do folder
        store, path = joinpath(folder, "store"), joinpath(folder, "run")
        with_merge_store(() -> copy_store(joinpath(MERGE_FOLDER, "files"), store))
        # Only the server searches less often. The program with the new code has the settings of the tests.
        with_new_server(store; search_each = get_search_of_large_server()) do send
            for arguments in (("set", "main"), ("build", "main", "answer_texts()", path))
                code, answer = send(arguments...; input = first(arguments) == "set" ? NEW_VALUE_PROGRAM : "", limit = 120)
                @test code == 0 && !contains(answer, r"\"errors\": \[[^\]]") || (println(answer); false)
            end
            program = open(`$path`, "r+")
            read_answer() = chop(with_time_limit(() -> readuntil(program, '\x04'; keep = true), program))
            ask(text) = (write(program, text, '\x04'); flush(program); read_answer())
            @test read_answer() == "(false, false, false, \"<1>\", \"\\\"a\\\"\")2"
            # The new code does not know the types either, so it calls the functions of the file.
            describe(value, other) = "let values = Any[$value, $other]\n    describe_values(values[1], values[2])\nend"
            for (value, other) in NEW_VALUES, text in (value, describe(value, value), describe(value, other))
                @test (text, ask(text)) == (text, run_in_julia(text))
            end
            @testset "the text of an exception has the names of the methods" begin
                show_error(code) = ask("try\n    $code\ncatch exception\n    sprint(showerror, exception)\nend")
                @test show_error("double_value(Any[1:3][1])") == "\"MethodError: no method matching double_number(::UnitRange{Int64})\""
                @test startswith(show_error("let calls = Any[x -> x]\n    calls[1]()\nend"), "\"MethodError: no method matching ")
            end
            close(program)
        end
    end
end
