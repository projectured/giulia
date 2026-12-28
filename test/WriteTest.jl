# The types `IO` and `IOBuffer`, `write` with the methods of the language and those of a program, `print(io, …)`, and a `return` before a print. Each program
# gives the same bytes in stock Julia.

load_helpers("Example", "InstanceUse", "LanguageRun", "LanguageText", "NamedProgram", "NewServerUse", "ServerUse")

const WRITE_PROGRAM = """
    abstract type Output <: IO end

    # Takes each byte for itself, as each own type of `IO` in Julia can.
    mutable struct ByteList <: Output
        bytes::Vector{UInt8}
        count::Int
    end

    function Base.write(io::ByteList, byte::UInt8)
        push!(io.bytes, byte)
        io.count = io.count + 1
        return 1
    end

    # Takes a text as one piece, and a byte.
    mutable struct TextOutput <: Output
        texts::Vector{String}
    end

    function Base.write(io::TextOutput, text::String)
        push!(io.texts, text)
        return ncodeunits(text)
    end

    function Base.write(io::TextOutput, byte::UInt8)
        push!(io.texts, String(copy([byte])))
        return 1
    end

    # Gives each byte to another output.
    struct Copied <: IO
        target::IO
        letter::UInt8
    end

    function Base.write(io::Copied, byte::UInt8)::Int
        write(io.target, io.letter)
        return write(io.target, byte) + 1
    end

    # Fails at the end of its room.
    mutable struct Limited <: IO
        room::Int
    end

    function Base.write(io::Limited, byte::UInt8)
        io.room > 0 || error(string("no room for ", Int(byte)))
        io.room = io.room - 1
        return 1
    end

    # A method for a value that is no text.
    struct Point
        x::Int
        y::Int
    end

    function Base.write(io::IO, point::Point)
        return write(io, "point ") + write(io, UInt8(point.x)) + write(io, UInt8(point.y))
    end

    function read_buffer(io::IOBuffer)
        return String(Base.take!(io))
    end

    function make_output(kind::Int)::IO
        if kind == 0
            return IOBuffer()
        elseif kind == 1
            return ByteList(UInt8[], 0)
        end
        return TextOutput(String[])
    end

    function read_output(io::IOBuffer)
        return read_buffer(io)
    end

    function read_output(io::ByteList)
        return string(io.count, " ", String(copy(io.bytes)))
    end

    function read_output(io::TextOutput)
        joined = ""
        for text in io.texts
            joined = string(joined, text)
        end
        return joined
    end

    function print_values(io::IO, text::String)
        print(io, text)
        print(io, 1, -2, UInt8(3), 4.5, 1.5f0, 'c', :name, true, nothing, text)
        print(io)
        println(io)
        println(io, text)
        println(io, "a ", ncodeunits(text), ' ', text)
    end

    # The value of the call stands in no `return`, so the function gives none.
    function print_name(io::IO, name::String)
        return print(io, "name ", name)
    end

    function print_line(io::IOBuffer, name::String)
        if name == ""
            return println(io, "no name")
        end
        return println(io, name)
    end

    function print_plain(io::IO, name::String)
        if name == ""
            return
        end
        return print(io, name)
    end

    function run_buffer(text::String)
        io = IOBuffer()
        print_values(io, text)
        return read_buffer(io)
    end

    function run_exact(text::String)
        io = ByteList(UInt8[], 0)
        print(io, text, 1)
        println(io, text)
        return read_output(io)
    end

    function run_outputs(text::String)
        joined = ""
        for kind in 0:2
            io = make_output(kind)
            print_values(io, text)
            joined = string(joined, read_output(io), ";")
        end
        return joined
    end

    function run_counts(text::String)
        io = IOBuffer()
        other = ByteList(UInt8[], 0)
        open = make_output(rem(ncodeunits(text), 2))
        bytes = UInt8[233, 0, 255]
        counts = [write(io, text), write(io, UInt8(200)), write(io, bytes), write(other, text), write(other, UInt8(200)), write(other, bytes)]
        push!(counts, write(open, text)::Int)
        push!(counts, write(open, bytes)::Int)
        push!(counts, write(io, Point(65, 66)))
        push!(counts, write(other, Point(67, 68)))
        joined = ""
        for count in counts
            joined = string(joined, count, " ")
        end
        return string(joined, read_buffer(io), read_output(other), read_output(open))
    end

    function run_take(text::String)
        io = IOBuffer()
        write(io, text)
        first = Base.take!(io)
        last = Base.take!(io)
        push!(first, UInt8(33))
        write(io, "after")
        bytes = Base.take!(io)
        return string(String(copy(first)), length(first), " ", length(last), " ", String(copy(bytes)), length(Base.take!(io)))
    end

    # `String` empties the array that a call gives.
    struct Holder
        bytes::Vector{UInt8}
    end

    function get_bytes(holder::Holder)
        return holder.bytes
    end

    function run_empty(text::String)
        holder = Holder(UInt8[])
        for index in 1:ncodeunits(text)
            push!(holder.bytes, codeunit(text, index))
        end
        found = String(get_bytes(holder))
        count = length(holder.bytes)
        push!(holder.bytes, UInt8(65))
        return string(found, count, String(copy(holder.bytes)))
    end

    function run_copied(text::String)
        io = IOBuffer()
        copied = Copied(Copied(io, UInt8(45)), UInt8(43))
        count = write(copied, text)
        print(copied, 12)
        return string(count, read_buffer(io))
    end

    function run_returns(text::String)
        io = IOBuffer()
        print_name(io, text)
        print_line(io, text)
        print_plain(io, text)
        show!(name::String) = print(io, name, "!")
        show!(text)
        each = (name::String) -> println(io, name)
        each(text)
        return read_buffer(io)
    end

    # The bytes before the exception stay in the output.
    function run_limited(text::String)
        io = Limited(3)
        try
            print(io, text)
        catch exception
            return string(io.room, (exception::ErrorException).msg)
        end
        return string(io.room)
    end

    function run_large(text::String)
        io = IOBuffer()
        for index in 1:5000
            print(io, text, index)
            rem(index, 7) == 0 && write(io, UInt8(10))
        end
        bytes = Base.take!(io)
        sum = 0
        for byte in bytes
            sum = rem(31 * sum + Int(byte), 1000003)
        end
        return string(length(bytes), " ", sum)
    end

    # A function of the language as a value.
    function call_it(called, io::IO, value)
        return called(io, value)
    end

    function run_value(text::String)
        io = make_output(rem(ncodeunits(text), 3))
        count = call_it(write, io, text)::Int + call_it(write, io, UInt8(65))::Int
        return string(count, " ", read_output(io), " ", io isa Output, " ", io isa IOBuffer)
    end
    """

const WRITE_CALLS = [name => text for name in ("run_buffer", "run_exact", "run_outputs", "run_counts", "run_take", "run_empty", "run_copied", "run_returns", "run_limited", "run_large",
                                               "run_value") for text in ("", "a", "ab", "é€", "abcdefghijk", "line\nand \"quote\" \$")]

const LINE_PROGRAM = """
    mutable struct ByteList <: IO
        bytes::Vector{UInt8}
    end
    function Base.write(io::ByteList, byte::UInt8)
        push!(io.bytes, byte)
        return 1
    end
    function show_name(io::IO, name::String)
        print(io, "name ", name)
    end
    function make_line(name::String)
        io = IOBuffer()
        show_name(io, name)
        return String(Base.take!(io))
    end
    function make_list(name::String)
        io = ByteList(UInt8[])
        show_name(io, name)
        return String(copy(io.bytes))
    end
    function test_line()
        return make_line("a") == "name a"
    end
    function test_list()
        return make_list("a") == "name a"
    end
    function test_number()
        return 1 + 1 == 2
    end
    """

# Two edits of `LINE_PROGRAM`: a method for a byte that writes another byte, and a method for a text, which wins over the one of the language.
const NEXT_BYTE = "function Base.write(io::ByteList, byte::UInt8)\n    push!(io.bytes, byte + UInt8(1))\n    return 1\nend\n"
const WHOLE_TEXT = """
    function Base.write(io::ByteList, text::String)
        for index in 1:ncodeunits(text)
            push!(io.bytes, codeunit(text, index))
        end
        return ncodeunits(text)
    end
    """

@testset "write" begin
    @testset "each form gives the bytes of stock Julia" begin
        @test find_errors(ask_about(WRITE_PROGRAM * TEXT_FUNCTIONS)) == []
        for copy_limit in (100, 0)
            @test find_differences(WRITE_PROGRAM, WRITE_CALLS; copy_limit) == []
        end
    end

    @testset "a type without a method for a byte takes no text" begin
        text = """
            struct Closed <: IO
            end
            struct Open <: IO
                value::Int
            end
            function Base.write(io::Open, byte::UInt8)
                return 1
            end
            function make_output(text::String)::IO
                if text == ""
                    return Closed()
                end
                return Open(1)
            end
            function run_closed(text::String)
                print(make_output(text), "a")
                return "written"
            end
            """
        calls = ["run_closed" => "", "run_closed" => "a"]
        for copy_limit in (100, 0)
            program = compile_program(text; copy_limit)
            first, second = run_calls(program, calls)
            @test (first.outcome, first.text) == (Giulia.stopped, "Closed does not support byte I/O")
            @test (second.outcome, second.text) == (Giulia.passed, "written")
            @test find_differences(program, text, calls) == []
        end
    end

    @testset "what `IOBuffer`, `write` and a print take" begin
        errors_of(statement; more = "") = [(line, message) for (_, line, message) in
                                           find_errors(ask_about("$(more)function f(io::IOBuffer, open::IO, x::Int, name::String, y::Any)\n $statement\n return x\nend"))]
        for statement in ("print(io, x)", "println(open)", "write(io, name)", "write(open, name)", "write(open, UInt8(x))", "x = write(io, name) + write(io, UInt8(1))",
                          "bytes = Base.take!(io)", "z = IO[io, open]", "z = open isa IOBuffer", "print(io, name, x, 'a', nothing)")
            @test (statement, errors_of(statement)) == (statement, [])
        end
        for statement in ("z = IOBuffer(name)", "z = IOBuffer(UInt8[1])", "z = IOBuffer(y)", "z = io.data", "z = io.ptr + 1", "io.ptr = 1", "z = io.writable && x > 1", "z = String(UInt8[1])")
            @test (statement, errors_of(statement)) == (statement, [])
        end
        for values in ("name, name", "; read = true")
            @test_throws "`IOBuffer` takes a text or an array of bytes and no keyword" errors_of("z = IOBuffer($values)")
        end
        @test only(errors_of("z = IOBuffer(x)")) |> last |> contains("IOBuffer(Int)")
        @test only(errors_of("z = io.size")) |> last |> contains("IOBuffer has no field size")
        for statement in ("print(io, [x])", "print(open, 1, y)", "show(io, y)", "show(open, [x])", "print(y)", "z = repr(y)")
            @test (statement, errors_of(statement)) == (statement, [])
        end
        @test errors_of("show(x, y)") == [(2, "`show` needs an `IO` first, as in `show(io, value)`, x gives Int")]
        @test_throws "line 2: `print(io, x)`: this call gives no value" errors_of("z = print(io, x)")
        @test only(errors_of("write(io, x)")) |> last |> contains("write(IOBuffer, Int)")
        @test errors_of("z = String(name)") == []                       # the text itself, as in Julia
        # A program has no name for the call that adds a text to an array.
        @test only(errors_of("append_text!(UInt8[], name)")) |> last |> contains("append_text!")
        @test errors_of("append_text!(x)"; more = "function append_text!(x::Int)\n return x\nend\n") == []
    end

    @testset "a `return` before a print gives no value" begin
        errors_of(body) = [(line, message) for (_, line, message) in find_errors(ask_about("function f(io::IO, x::Int)\n $body\nend"))]
        for name in ("print", "println"), first in ("", "if x == 1\n return\n end\n ", "for index in 1:x\n return $name(io, index)\n end\n ")
            @test (name, first, errors_of("$(first)return $name(io, x)")) == (name, first, [])
        end
        @test errors_of("return println(x)") == []
        @test_throws "`print` gives no value, and another path or the type of the result needs one" errors_of("if x == 1\n return 2\n end\n return print(io, x)")
        @test_throws "gives no value" find_errors(ask_about("function f(io::IO)::Int\n return print(io, 1)\nend"))
    end

    @testset "a write into a buffer of the method has no effect outside of it" begin
        errors_of(text) = [(slot, line, message) for (slot, line, message) in find_errors(ask_about(text))]
        for declared in ("no_outside_effect", "same_result", "reads_only")
            @test (declared, errors_of("function f(x::Int)\n declares($declared)\n io = IOBuffer()\n println(io, x, \"a\")\n write(io, UInt8(1))\n return String(Base.take!(io))\nend")) == (declared, [])
        end
        @test errors_of("function f(io::IOBuffer)\n declares(no_outside_effect)\n return print(io, 1)\nend") == []
        @test only(errors_of("function f(io::IOBuffer)\n declares(reads_only)\n return print(io, 1)\nend")) |> last |> contains("reads_only")
        @test only(errors_of("function f(io::IOBuffer)\n declares(makes_nothing)\n return print(io, 1)\nend")) |> last |> contains("makes_nothing")
        # The method of the program decides about an own type of `IO`.
        shown = "struct Shown <: IO\n value::Int\nend\nfunction Base.write(io::Shown, text::String)\n println(text)\n return 1\nend\n"
        @test only(errors_of(shown * "function f(io::Shown)\n declares(no_outside_effect)\n return print(io, 1)\nend")) |> last |> contains("can have an effect outside of the program")
    end

    @testset "an edit of a method for `write` repeats the tests that select it" begin
        with_server() do server
            run_tests() = (answer = ask_server(server, "test", "main"; input = "").text; (length(read_list(answer, "problems")), read_list(answer, "ran")))
            @test set_without_tests(server, "main", LINE_PROGRAM)
            @test run_tests() == (0, Set(["test_line()", "test_list()", "test_number()"]))
            @test set_without_tests(server, "main", replace(LINE_PROGRAM, r"function Base.write.*?\nend\n"s => NEXT_BYTE))
            @test last(run_tests()) == Set(["test_list()"])
            @test set_without_tests(server, "main", LINE_PROGRAM * WHOLE_TEXT)
            @test run_tests() == (0, Set(["test_list()"]))
        end
    end

    @testset "the server runs, records and explains a test that writes" begin
        mktempdir() do folder
            with_new_server(folder) do send
                ask(arguments...; input = "") = ask_json(send, arguments...; input)
                @test ask("set", "main"; input = LINE_PROGRAM)["errors"] == []
                @test ask("test", "main")["passed"] == 3
                send("start", "main", "first")
                answer = ask("evaluate", "first", "io = IOBuffer()\nprint(io, 1, \"a\")\nwrite(io, UInt8(66))\nreturn string(String(Base.take!(io)), make_line(\"b\"))")
                @test (answer["outcome"], answer["value"], haskey(answer, "output")) == ("passed", "\"1aBname b\"", false)
                send("stop", "first")
                @test ask("set", "main"; input = NEXT_BYTE)["errors"] == []
                @test ask("test", "main")["passed"] == 2
                answer = last(send("explain", "main", "test_list()"))
                @test contains(answer, "\"first_difference\"") && contains(answer, "\"call\": \"write(ByteList(UInt8[]), UInt8(110))\"")
                @test ask("set", "main"; input = WHOLE_TEXT)["errors"] == []
                @test ask("test", "main")["passed"] == 3
            end
        end
    end
end
