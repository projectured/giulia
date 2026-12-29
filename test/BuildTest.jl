# `giulia build`: a file that runs a function of a program on a system without Giulia.

load_helpers("NewServerUse", "InstanceUse", "ExecutableComparison")

# Prints the number of the words of a file.
const COUNT_WORDS = """
    const LIBC = "libc.so.6"

    function write_text(text::String)
        ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(1), text, ncodeunits(text))
    end

    function make_number_text(number::Int)
        digits = UInt8[]
        rest = number
        while rest > 0 || length(digits) == 0
            push!(digits, UInt8(48 + rem(rest, 10)))
            rest = div(rest, 10)
        end
        bytes = UInt8[]
        while length(digits) > 0
            push!(bytes, pop!(digits))
        end
        return String(copy(bytes))
    end

    function is_space(byte::UInt8)
        return byte == UInt8(32) || byte == UInt8(10) || byte == UInt8(9)
    end

    function count_words(arguments::Vector{String})::Int
        if length(arguments) != 1
            write_text("give one file\\n")
            return 2
        end
        file = ccall((:open, LIBC), Int32, (Ptr{UInt8}, Int32), arguments[1], Int32(0))
        if file < Int32(0)
            write_text("can not open the file\\n")
            return 1
        end
        bytes = UInt8[]
        while length(bytes) < 4096
            push!(bytes, UInt8(0))
        end
        count = 0
        is_in_word = false
        size = ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, length(bytes))
        while size > 0
            for index in 1:size
                if !is_space(bytes[index]) && !is_in_word
                    count = count + 1
                end
                is_in_word = !is_space(bytes[index])
            end
            size = ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, length(bytes))
        end
        ccall((:close, LIBC), Int32, (Int32,), file)
        write_text(make_number_text(count))
        write_text("\\n")
        return 0
    end
    """

const NOTES = "one two  three\nfour\n\n five six seven eight nine ten eleven twelve\n"

"Give the number of a field of the JSON of an answer."
read_number_field(answer, name) = parse(Int, match(Regex("\"$name\": (\\d+)"), answer)[1])

"""
The instruction sets of LLVM that a program without a word about them can not get, because each x86-64 processor has them, because they come together with a
set of the table of `Processor.c`, or because LLVM uses them only for a call that names the instruction.
"""
const UNUSED_INSTRUCTION_SETS = split("""
    64bit cmov cx8 fxsr mmx sse sse2 crc32
    avx10.1 ccmp cf jmpabs ndd nf ppx push2pop2 zu
    evex512 amx-avx512 amx-bf16 amx-complex amx-fp16 amx-fp8 amx-int8 amx-movrs amx-tile avx512bmm cldemote clflushopt clwb clzero enqcmd fsgsbase hreset invpcid kl lwp
    movdir64b movdiri movrs mwaitx pconfig pku prefetchi prfchw ptwrite raoint rdpid rdpru rdrnd rdseed rtm serialize sgx sha512 shstk sm3 sm4 tsxldtrk uintr
    usermsr waitpkg wbnoinvd widekl xsave xsavec xsaveopt xsaves""")

"The C library and its loader, which each program of Linux needs."
const C_LIBRARY_FILES = ["/lib/x86_64-linux-gnu/libc.so.6", "/lib64/ld-linux-x86-64.so.2"]

"The libraries that a command loads, as the loader of Linux names them."
function list_loaded_libraries(command)
    errors = IOBuffer()
    run(pipeline(addenv(command, "LD_DEBUG" => "files"); stdout = devnull, stderr = errors))
    return Set(basename(found[1]) for found in eachmatch(r"file=(\S+) \[", String(take!(errors))))
end

"Whether bwrap can make a container here. Inside of a container of bwrap, it can not make another one."
can_make_container() = !isnothing(Sys.which("bwrap")) && all(isfile, C_LIBRARY_FILES) && success(pipeline(`bwrap --ro-bind / / true`; stderr = devnull))

"A start function for each end of a run. `library` is the file of a C library with the function `give_seven`."
make_ends_program(library) = """
    const LIBC = "libc.so.6"
    const GREETING = "$library"

    function write_text(text::String)
        return ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(1), text, ncodeunits(text))
    end

    function say_hello()
        write_text("Hello, world!\\n")
    end

    function give_large_number()::Int
        return 256
    end

    function give_negative_number()::Int
        return -1
    end

    # The text of the error holds a 0 byte, which the file writes too.
    function stop_with_error(arguments::Vector{String})::Int
        if length(arguments) == 0
            words = "the notes are missing"
            bytes = UInt8[]
            for index in 1:ncodeunits(words)
                push!(bytes, codeunit(words, index))
            end
            push!(bytes, UInt8(0))
            push!(bytes, UInt8(33))
            error(String(copy(bytes)))
        end
        return 0
    end

    function read_outside(arguments::Vector{String})::Int
        return ncodeunits(arguments[5])
    end

    struct Mark
        place::Int
        notes::Vector{String}
    end

    function make_mark(place::Int)
        provides(mark -> mark.place < 3)
        return Mark(place, ["far"])
    end

    function break_provides()::Int
        return make_mark(5).place
    end

    # A `catch` takes the exception of `error`, and a throw without a `catch` ends the run with the print of the value.
    function throw_mark()::Int
        count = 0
        try
            error("taken")
        catch exception
            if exception isa ErrorException
                count = ncodeunits(exception.msg)
            end
        end
        throw(Mark(count, ["thrown"]))
    end

    # LLVM makes a loop of `go_deep(depth + 1) + 1`, because an addition is associative and commutative. A subtraction keeps the calls.
    function go_deep(depth::Int)::Int
        return depth - go_deep(depth + 1)
    end

    function fill_stack()::Int
        return go_deep(0)
    end

    function fill_memory()::Int
        bytes = UInt8[]
        while length(bytes) >= 0
            push!(bytes, UInt8(1))
        end
        return 0
    end

    function search_three_times()::Int
        for round in 1:3
            GC.gc()
        end
        return 3
    end

    function crash_in_c()::Int
        return ccall((:strlen, LIBC), Int, (Int,), 0)
    end

    function call_greeting()::Int
        return ccall((:give_seven, GREETING), Int, (Int,), 1)
    end

    abstract type Shape end

    struct Box <: Shape
        size::Int
    end

    struct Ball <: Shape
        size::Int
    end

    function combine(first::Box, second::Shape)::Int
        return 0
    end

    function combine(first::Shape, second::Box)::Int
        return 1
    end

    function measure(box::Box)::Int
        return box.size
    end

    function make_shapes()
        shapes = Shape[]
        push!(shapes, Box(1))
        push!(shapes, Ball(2))
        return shapes
    end

    function combine_boxes()::Int
        shapes = make_shapes()
        return combine(shapes[1], shapes[1])
    end

    function measure_ball()::Int
        return measure(make_shapes()[2])
    end
    """

"Run a command, and give its exit code, or the number of its signal as a negative number, with its output and its error output."
function run_file(command)
    output = IOBuffer()
    errors = IOBuffer()
    process = run(pipeline(ignorestatus(command); stdout = output, stderr = errors))
    return (process.termsignal != 0 ? -process.termsignal : process.exitcode, String(take!(output)), remove_fault_calls(String(take!(errors))))
end

"The same, with a limit of the addresses of the process in kB, and without a core file."
run_file_with_limit(path, limit) = run_file(`sh -c "ulimit -c 0; ulimit -v $limit; exec $path"`)

@testset "the build" begin
    @testset "an executable runs its function with the arguments of its command line, and ends with the number that the function gives" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = COUNT_WORDS)) == 0
                path = joinpath(folder, "count-words")
                code, answer = send("build", "main", "count_words(Vector{String})", path)
                @test code == 0
                @test contains(answer, "\"file\": \"$path\"") && contains(answer, "\"libraries\": [\"libc.so.6\"]")
                # Four functions of the program, four of the C library, the descriptions of `Vector{UInt8}` and `String`, whose values the
                # program makes, the description of `UInt8`, which the description of `Vector{UInt8}` names for the print, and the description
                # of `Vector{String}`, the type of the arguments. The descriptions of `String` and `UInt8` name the types above them, which are
                # `AbstractString`, `Unsigned`, `Integer`, `Real` and `Number`.
                @test read_number_field(answer, "functions") == 4 + 4 + 4 + 5
                @test read_number_field(answer, "size") == filesize(path)
                notes = joinpath(folder, "notes.txt")
                write(notes, NOTES)
                @test read(`$path $notes`, String) == "12\n"
                # It needs no library of Giulia, LLVM or SQLite.
                @test list_loaded_libraries(`$path $notes`) == Set(["libc.so.6"])
                output = IOBuffer()
                process = run(pipeline(ignorestatus(`$path`); stdout = output))
                @test (process.exitcode, String(take!(output))) == (2, "give one file\n")
                @test success(`$(get_server_program()) runtime-version`)
            end
        end
    end

    # LLVM makes a table of the texts, and a number inside the chain has no text of its own: 263 and 264 in the first function, and 263 in the second one.
    @testset "a chain whose table would hold addresses gives the texts of stock Julia in both servers and in an executable" begin
        program = """
            function get_word(name::Int, type::Int)
                if name == 265
                    return "different"
                elseif name == 260
                    return "less"
                elseif name == 261
                    return "greater"
                elseif name == 262
                    return "less_equal"
                elseif type == 40
                    return "move_character"
                end
                return "less_numbers"
            end
            function make_word(name::Int, type::Int)
                if name == 260
                    return "α"
                elseif name == 261
                    return "β"
                elseif name == 262
                    return "γ"
                elseif name == 263
                    return string(get_word(name, type), "-", type)
                elseif name == 264
                    return "δ"
                elseif name == 265
                    return "ε"
                elseif name == 266
                    return ""
                end
                return get_word(name, type)
            end
            function list_words()
                text = ""
                for name in 258:268
                    for type in 39:41
                        text = string(text, get_word(name, type), " ", make_word(name, type), "\\n")
                    end
                end
                return text
            end
            function show_words()::Int
                print(list_words())
                return 0
            end
            """
        julia_module = Module()
        include_string(julia_module, program)
        words = invokelatest(invokelatest(getglobal, julia_module, :list_words))
        @test count("\n", words) == 33 && length(unique(split(words))) == 14
        input = program * "function test_words()\n    return list_words() == $(repr(words))\nend\n"
        with_both_servers() do ask
            @test contains(ask("set"; input), "\"passed\": 1, \"problems\": [], \"blocked\": []")
        end
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input)) == 0
                for processor in ("native", "x86-64")
                    path = joinpath(folder, "show-words-$processor")
                    @test first(send("build", "main", "show_words()", path, "--processor", processor)) == 0
                    @test run_file(`$path`) == (0, words, "")
                end
            end
        end
    end

    @testset "an executable knows the types of its arguments as values of an open type, and finds a field by its name" begin
        program = """
            struct Label
                size::Int
            end
            struct Row
                width::Int
                size::Int
            end
            function add_sizes(last::String)::Int
                values = Any[]
                push!(values, Label(3))
                push!(values, Row(100, 20))
                if last == "text"
                    push!(values, last)
                end
                count = 0
                for value in values
                    count = count + value.size
                end
                return count
            end
            function get_kind(value::String)::Int
                return 1
            end
            function get_kind(value::Vector{String})::Int
                return 10
            end
            function get_kind(value)::Int
                return 100
            end
            function count_kinds(arguments::Vector{String})::Int
                if length(arguments) == 2
                    return add_sizes(arguments[2])
                end
                values = Any[]
                push!(values, arguments)
                push!(values, arguments[1])
                count = 0
                for value in values
                    count = count + get_kind(value)
                end
                return count
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                path = joinpath(folder, "count-kinds")
                @test first(send("build", "main", "count_kinds(Vector{String})", path)) == 0
                @test run_file(`$path one`) == (11, "", "")
                @test run_file(`$path one sizes`) == (23, "", "")
                code, output, errors = run_file(`$path one text`)
                @test (code, output) == (1, "") && startswith(errors, "count-kinds: a value of String has no field size\n")
                # The call has code of its own in an executable, and `collect` keeps it too.
                @test first(send("collect")) == 0
                code, answer = send("build", "main", "count_kinds(Vector{String})", path)
                @test code == 0 && read_number_field(answer, "compiled") == 0
            end
        end
    end

    @testset "Ctrl-C stops an executable with an exception that a `catch` can take, and a second one ends the process" begin
        program = """
            const LIBC = "libc.so.6"
            function say(text::String)
                ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(1), text, ncodeunits(text))
                return nothing
            end
            function compute(number::Int)       # a loop without calls
                while number >= 0
                    number = xor(number, 1)
                end
                return number
            end
            function count_calls(depth::Int)::Int
                depth == 0 && return 1
                return count_calls(depth - 1) + count_calls(depth - 1)
            end
            function run_mode(arguments::Vector{String})::Int
                say("ready\\n")
                if arguments[1] == "loop"
                    return compute(1)
                elseif arguments[1] == "calls"
                    return count_calls(60)
                elseif arguments[1] == "finally"
                    try
                        return 3
                    finally
                        compute(1)
                    end
                end
                try
                    arguments[1] == "caught calls" && return count_calls(60)
                    if arguments[1] == "caught sleep"
                        wait(@async sleep(3600))
                    end
                    return compute(1)
                catch exception
                    exception isa InterruptException && return 7
                end
                return 0
            end
            """
        # Start the program, press Ctrl-C when it says that it is ready, and press it again as long as the program runs when `is_repeated`.
        function press(path, mode; is_repeated = false)
            errors = IOBuffer()
            process = open(pipeline(ignorestatus(`$path $mode`); stderr = errors))
            readline(process)
            kill(process, Base.SIGINT)
            limit = time() + 60
            while is_repeated && process_running(process) && time() < limit
                sleep(0.02)
                kill(process, Base.SIGINT)
            end
            wait(process)
            return (process.termsignal != 0 ? -process.termsignal : process.exitcode, first(split(String(take!(errors)), '\n')))
        end
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                path = joinpath(folder, "run-mode")
                @test first(send("build", "main", "run_mode(Vector{String})", path)) == 0
                # A signal can come between the read and the write of the word of a check, so each mode runs many times.
                for mode in ("caught loop", "caught calls", "caught sleep"), _ in 1:20
                    @test (mode, press(path, mode)) == (mode, (7, ""))
                end
                @test press(path, "loop") == press(path, "calls") == (1, "run-mode: InterruptException()")
                @test press(path, "finally"; is_repeated = true) == (-Base.SIGINT, "")
            end
        end
    end

    @testset "an executable calls closures and functions as values, and names them in the reason of its end" begin
        program = """
            struct Cell
                name::String
                compute::Function
            end
            function double(value::Int)
                return 2 * value
            end
            function find_action(name::String, limit::Int)
                if name == "add"
                    return value -> value::Int + limit
                elseif name == "double"
                    return double
                elseif name == "text"
                    return value -> "a"
                elseif name == "two"
                    return (first, second) -> 1
                end
                return nothing
            end
            function call_all(arguments::Vector{String})::Int
                cells = Cell[]
                for name in arguments
                    push!(cells, Cell(name, () -> find_action(name, length(cells))))
                end
                total = 1
                for cell in cells
                    total = total + cell.compute()(total)::Int
                end
                return total
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                path = joinpath(folder, "call-all")
                @test first(send("build", "main", "call_all(Vector{String})", path)) == 0
                # The total is 1, then 1 + (1 + 2), and then 4 + 2 * 4.
                @test run_file(`$path add double`) == (12, "", "")
                for (name, reason) in ("text" => "the value has the type String, and its place needs a value of the type Int64",
                                       "two" => "no method fits the call of closure 3 of find_action(String, Int) with 1 value",
                                       "none" => "no method fits the call of a value of the type Nothing, which is no function")
                    code, output, errors = run_file(`$path $name`)
                    @test (code, output) == (1, "") && startswith(errors, "call-all: $reason\n")
                end
            end
        end
    end

    @testset "an executable calls structs that are functions, and names them in the reason of its end" begin
        program = """
            abstract type Step end
            struct Add <: Step
                count::Int
            end
            struct Times <: Step
                count::Int
            end
            function (add::Add)(value::Int)
                return value + add.count
            end
            function (times::Times)(value::Int)
                requires(value < 100)
                return value * times.count
            end
            function find_step(name::String)::Any
                if name == "add"
                    return Add(3)
                elseif name == "times"
                    return Times(5)
                elseif name == "closure"
                    return value -> value::Int + 1
                end
                return name
            end
            function call_all(arguments::Vector{String})::Int
                total = 1
                steps = Step[]
                for name in arguments
                    step = find_step(name)
                    total = step(total)::Int
                    if step isa Step
                        push!(steps, step)
                    end
                end
                for step in steps
                    total = step(total)
                end
                return total
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                path = joinpath(folder, "call-all")
                @test first(send("build", "main", "call_all(Vector{String})", path)) == 0
                # The total is 1, 4, 20 and 21 for the names, and then 24 and 120 for the kept steps.
                @test run_file(`$path add times closure`) == (120, "", "")
                code, output, errors = run_file(`$path none`)
                @test (code, output) == (1, "") && startswith(errors, "call-all: no method fits the call of a value of the type String, which is no function\n")
                code, output, errors = run_file(`$path add times times times`)
                @test (code, output) == (1, "") && contains(errors, "value < 100") && contains(errors, "(::Times)(Int)") && !contains(errors, "::(")
            end
        end
    end

    @testset "an executable makes tuples, and shows them in the reason of its end" begin
        program = """
            struct Counter
                total::Int
            end
            struct Problem <: Exception
                value::Any
            end
            function split_words(arguments::Vector{String})
                items = Any[]
                for argument in arguments
                    push!(items, (ncodeunits(argument), argument, (Counter(length(items)), 1.5)))
                end
                return items
            end
            function add_sizes(arguments::Vector{String})::Int
                items = split_words(arguments)
                total = 0
                for item in items
                    if item isa Tuple{Int,String,Any}
                        size, word = item[1], item[2]
                        total = total + size * ncodeunits(word)
                    end
                end
                if total == 0
                    throw(Problem((total, items)))
                end
                pair = (total, items[1])
                return pair[min_index(total)]::Int
            end
            function min_index(total::Int)
                if total == 1
                    return 2
                end
                return 1
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                path = joinpath(folder, "add-sizes")
                @test first(send("build", "main", "add_sizes(Vector{String})", path)) == 0
                @test run_file(`$path a bc`) == (5, "", "")
                for (arguments, reason) in ([""] => "Problem((0, Any[(0, \"\", (Counter(0), 1.5))]))", ["a"] => "the value has the type Tuple{Int64, String, Tuple{Counter, Float64}}, and its place needs a value of the type Int64")
                    code, output, errors = run_file(`$path $arguments`)
                    @test (code, output) == (1, "") && startswith(errors, "add-sizes: $reason\n")
                end
            end
        end
    end

    @testset "the arguments of the command line are values of their types" begin
        program = """
            struct Held <: Exception
                value::Any
            end

            function read_late(arguments::Vector{String})::Int
                try
                    return ncodeunits(arguments[3])
                catch exception
                    exception isa BoundsError || return 1
                    held = exception.a
                    held isa Vector{String} || return 2
                    first = Held(held[1]).value
                    first isa String || return 3
                    push!(held, "added")
                    kept = Any[]
                    push!(kept, held)
                    push!(kept, catch_backtrace())
                    throw(Held(kept))
                end
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                path = joinpath(folder, "read-late")
                @test first(send("build", "main", "read_late(Vector{String})", path)) == 0
                @test run_file(`$path a b abc`)[1] == 3
                code, _, errors = run_file(`$path one "two words"`)
                @test code == 1 && contains(errors, "Held(Any[[\"one\", \"two words\", \"added\"], Base.Backtrace()])")
            end
        end
    end

    @testset "an executable checks the conditions of its safety level, with their texts from the build" begin
        share = """
            function get_share(part::Int, whole::Int)
                requires(0 <= part && part <= whole)
                provides(share -> 0 <= share && share <= 100)
                if part > 40 && part < 100
                    return 500
                end
                return div(part * 100, whole)
            end
            function show_share(arguments::Vector{String})::Int
                if length(arguments) == 1
                    return get_share(500, 100)
                end
                return get_share(50, 100)
            end
            function test_share()
                return get_share(50, 100) == 50
            end
            """
        requires = "the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)`"
        provides = "`get_share(Int, Int)` broke its `0 <= share && share <= 100`, with share = 500"
        too_large = "the exit code 500 is not from 0 to 255"
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = share)
                for (level, broken_requires, broken_provides) in (("2", requires, provides), ("1", requires, too_large), ("0", too_large, too_large))
                    path = joinpath(folder, "share-$level")
                    code, answer = send("build", "main", "show_share(Vector{String})", path, "--safety", level)
                    @test code == 0 && contains(answer, "\"safety\": $level")
                    # A build below level 2 runs the tests at its level first, and writes the file also when a test does not pass.
                    @test contains(answer, "\"tests\": ") == (level != "2")
                    made = "share-$level: made from program 2 of main\n"
                    @test run_file(`$path x`) == (1, "", "share-$level: $broken_requires\n$made")
                    @test run_file(`$path`) == (1, "", "share-$level: $broken_provides\n$made")
                end
                # The file has the names of the program of its build.
                send("rename", "main", "--from", "2", "get_share", "compute_share")
                @test run_file(`$(joinpath(folder, "share-1")) x`)[3] == "share-1: $requires\nshare-1: made from program 2 of main\n"
            end
        end
    end

    @testset "an executable checks a declaration `no_outside_effect` at the safety level 2, with the names of its build" begin
        program = """
            const LIBC = "libc.so.6"
            abstract type Source end
            struct Fixed <: Source
                number::Int
            end
            struct Parent <: Source
                scale::Int
            end
            function read_source(source::Fixed)
                return source.number
            end
            function read_source(source::Parent)
                return Int(ccall((:getppid, LIBC), Int32, ())) * 0 + source.scale
            end
            function sum_sources(sources::Vector{Source})
                declares(no_outside_effect)
                sum = 0
                for source in sources
                    sum = sum + read_source(source)
                end
                return sum
            end
            mutable struct Counted <: Source
                number::Int
            end
            function read_source(source::Counted)
                return Int(objectid(source) & UInt64(0)) + source.number
            end
            function count_source(source::Source)
                declares(same_result)
                return read_source(source)
            end
            struct Refused <: Exception
                count::Int
            end
            function refuse(count::Int)
                declares(throws, DivideError)
                if count == 2
                    throw(Refused(count))
                end
                return div(6, count)
            end
            function show_division(arguments::Vector{String})::Int
                try
                    return refuse(length(arguments))
                catch
                    return 9
                end
            end
            function read_numbers(source::Fixed)
                return source.number
            end
            function read_numbers(source::Source)
                return length([source_number(source), 1])
            end
            function source_number(source::Source)
                return 2
            end
            function read_only(source::Source)
                declares(makes_nothing)
                return read_numbers(source)
            end
            function count_numbers(source::Source)
                declares(makes, bytes = 8)
                return read_numbers(source)
            end
            function show_bytes(arguments::Vector{String})::Int
                sources = Source[]
                push!(sources, Fixed(3))
                push!(sources, Parent(5))
                return count_numbers(sources[length(arguments) + 1])
            end
            function show_made(arguments::Vector{String})::Int
                sources = Source[]
                push!(sources, Fixed(3))
                push!(sources, Parent(5))
                return read_only(sources[length(arguments) + 1])
            end
            function show_count(arguments::Vector{String})::Int
                sources = Source[]
                push!(sources, Fixed(3))
                push!(sources, Counted(4))
                push!(sources, Parent(5))
                return count_source(sources[length(arguments) + 1])
            end
            function show_sum(arguments::Vector{String})::Int
                sources = Source[]
                push!(sources, Fixed(3))
                if length(arguments) == 1
                    push!(sources, Parent(4))
                end
                return sum_sources(sources)
            end
            """
        broken = "`sum_sources(Vector{Source})` declares `no_outside_effect`, and its run called the function `getppid`"
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = program)
                for level in ("2", "1")
                    path = joinpath(folder, "sum-$level")
                    @test first(send("build", "main", "show_sum(Vector{String})", path, "--safety", level)) == 0
                    @test run_file(`$path`) == (3, "", "")
                    # Only the level 2 has the check. The other levels run the C function.
                    @test run_file(`$path x`) == (level == "2" ? (1, "", "sum-2: $broken\nsum-2: made from program 2 of main\n") : (7, "", ""))
                end
                # `same_result` is broken by a C function and by the number of a value that can change.
                path = joinpath(folder, "count-2")
                @test first(send("build", "main", "show_count(Vector{String})", path)) == 0
                @test run_file(`$path`) == (3, "", "")
                for (arguments, name) in ((`x`, "objectid"), (`x x`, "getppid"))
                    @test run_file(`$path $arguments`) ==
                          (1, "", "count-2: `count_source(Source)` declares `same_result`, and its run called the function `$name`\ncount-2: made from program 2 of main\n")
                end
                path = joinpath(folder, "made-2")
                @test first(send("build", "main", "show_made(Vector{String})", path)) == 0
                @test run_file(`$path`) == (3, "", "")
                @test run_file(`$path x`) == (1, "", "made-2: `read_only(Source)` declares `makes_nothing`, and its run made a value\nmade-2: made from program 2 of main\n")
                path = joinpath(folder, "bytes-2")
                @test first(send("build", "main", "show_bytes(Vector{String})", path)) == 0
                @test run_file(`$path`) == (3, "", "")
                @test run_file(`$path x`) ==
                      (1, "", "bytes-2: `count_numbers(Source)` declares `makes`, and its run made more bytes than `8`\nbytes-2: made from program 2 of main\n")
                # A `catch` takes the exception that the declaration names, and the other one ends the run.
                path = joinpath(folder, "division-2")
                @test first(send("build", "main", "show_division(Vector{String})", path)) == 0
                @test (run_file(`$path`), run_file(`$path x`)) == ((9, "", ""), (6, "", ""))
                @test run_file(`$path x x`) == (1, "", "division-2: `refuse(Int)` declares `throws, DivideError`, and its run threw `Refused`\ndivision-2: made from program 2 of main\n")
                # The file has the names of the program of its build.
                send("rename", "main", "--from", "2", "sum_sources", "add_sources")
                @test run_file(`$(joinpath(folder, "sum-2")) x`)[3] == "sum-2: $broken\nsum-2: made from program 2 of main\n"
            end
        end
    end

    @testset "an executable checks a declaration of what a method changes at the safety level 2, with the names of its build" begin
        program = """
            abstract type Source end
            mutable struct Fixed <: Source
                number::Int
            end
            mutable struct Used <: Source
                number::Int
                uses::Int
            end
            mutable struct Searched <: Source
                number::Int
            end
            function read_source(source::Fixed)
                return source.number
            end
            function read_source(source::Used)
                source.uses = source.uses + 1
                return source.number
            end
            function read_source(source::Searched)
                GC.gc()
                return source.number
            end
            function sum_sources(sources::Vector{Source})
                declares(reads_only)
                sum = 0
                for source in sources
                    sum = sum + read_source(source)
                end
                return sum
            end
            function show_sum(arguments::Vector{String})::Int
                sources = Source[]
                push!(sources, Fixed(3))
                if length(arguments) == 1
                    push!(sources, Used(4, 0))
                elseif length(arguments) == 2
                    push!(sources, Searched(5))
                end
                return sum_sources(sources)
            end
            """
        changed = "`sum_sources(Vector{Source})` declares `reads_only`, and its run changed the argument `sources`"
        searched = "`sum_sources(Vector{Source})` declares `reads_only`, and its run changed the memory of the run with `GC.gc`"
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = program)
                for level in ("2", "1")
                    path = joinpath(folder, "sum-$level")
                    @test first(send("build", "main", "show_sum(Vector{String})", path, "--safety", level)) == 0
                    @test run_file(`$path`) == (3, "", "")
                    # Only the level 2 has the check. The other levels let the method change its argument and the memory of the run.
                    @test run_file(`$path x`) == (level == "2" ? (1, "", "sum-2: $changed\nsum-2: made from program 2 of main\n") : (7, "", ""))
                    @test run_file(`$path x y`) == (level == "2" ? (1, "", "sum-2: $searched\nsum-2: made from program 2 of main\n") : (8, "", ""))
                end
                # The file has the names of the program of its build.
                send("rename", "main", "--from", "2", "sum_sources", "add_sources")
                @test run_file(`$(joinpath(folder, "sum-2")) x`)[3] == "sum-2: $changed\nsum-2: made from program 2 of main\n"
            end
        end
    end

    @testset "an executable checks the measures and the depth of a method, and the measure of a loop, at the safety level 2, with the names of its build" begin
        # The number of the arguments of the command line selects the call. The measure of `count_down` gets smaller, stays the same, or is below 0. In
        # `count_loops` the first loop has a right measure, and that of the second one stays the same or is below 0. Its code is in the slot of the body,
        # because the method has a keyword. The loop of `count_inside` is in a closure, whose code has a slot of its own. The depth of `count_passes` is enough
        # for 3 calls and not for 4.
        program = """
            function count_down(number::Int, step::Int)::Int
                declares(ends, measure = number * step)
                if number == 0
                    return 0
                end
                return 1 + count_down(number - 1, step)
            end
            function count_loops(first::Int, second::Int; step::Int = 1)
                count = 0
                while first > 0
                    declares(ends, measure = first)
                    first = first - 1
                    count = count + 1
                end
                while count < 6
                    declares(ends, measure = second * step)
                    second = second - 1
                    count = count + 1
                end
                return count
            end
            function count_inside(count::Int, step::Int)
                passes = 0
                down = (limit::Int) -> begin
                    while passes < limit
                        declares(ends, measure = count)
                        count = count - step
                        passes = passes + 1
                    end
                    return passes
                end
                return down(3)
            end
            const MOST_PASSES = 3
            function count_passes(number::Int)::Int
                declares(ends, depth = MOST_PASSES)
                if number == 1
                    return 3
                end
                return count_passes(number - 1)
            end
            function show_count(arguments::Vector{String})::Int
                count = length(arguments)
                if count > 8
                    return count_passes(count - 6)
                elseif count < 3
                    return count_down(3, 1 - count)
                elseif count > 5
                    return count_inside(3, 7 - count)
                end
                return count_loops(3, 2; step = 4 - count)
            end
            """
        method = "`count_down(Int, Int)` declares `ends`, and its measure is "
        not_smaller = method * "not smaller than the measure of the call of `count_down(Int, Int)` that it runs in"
        loop = "`count_loops(Int, Int)` declares `ends` for a `while`, and its measure `second * step` is "
        inside = "`count_inside(Int, Int)` declares `ends` for a `while`, and its measure `count` is "
        reasons = ["", not_smaller, method * "less than 0", "", loop * "not smaller than at the pass before", loop * "less than 0",
                   "", inside * "not smaller than at the pass before", inside * "not smaller than at the pass before",
                   "", "`count_passes(Int)` declares `ends`, and more calls of it than its depth `MOST_PASSES` wait inside each other"]
        run_with(path, count) = run_file(`$path $(fill("x", count))`)
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = program)
                for level in ("2", "1")
                    path = joinpath(folder, "count-$level")
                    @test first(send("build", "main", "show_count(Vector{String})", path, "--safety", level)) == 0
                    # Only the level 2 has the check. At the other levels each run ends too.
                    @test [run_with(path, count) for count in 0:10] ==
                          [level == "2" && reason != "" ? (1, "", "count-2: $reason\ncount-2: made from program 2 of main\n") : (3 <= count <= 5 ? 6 : 3, "", "")
                           for (count, reason) in zip(0:10, reasons)]
                end
                # The file has the names of the program of its build.
                send("rename", "main", "--from", "2", "count_down", "count_to_zero")
                @test run_with(joinpath(folder, "count-2"), 1)[3] == "count-2: $not_smaller\ncount-2: made from program 2 of main\n"
            end
        end
    end

    @testset "an executable runs in a container that has only the C library" begin
        if !can_make_container()
            @test_skip "bwrap can not make a container here"
        else
            mktempdir() do folder
                with_new_server(folder) do send
                    @test first(send("set", "main"; input = COUNT_WORDS)) == 0
                    path = joinpath(folder, "count-words")
                    @test first(send("build", "main", "count_words(Vector{String})", path)) == 0
                    write(joinpath(folder, "notes.txt"), NOTES)
                    files = [Base.shell_split("--ro-bind $file $file") for file in C_LIBRARY_FILES]
                    container = `bwrap $(vcat(files...)) --ro-bind $path /count-words --ro-bind $(joinpath(folder, "notes.txt")) /notes.txt --proc /proc --dev /dev`
                    @test read(`$container /count-words /notes.txt`, String) == "12\n"
                    # The container has no other program.
                    @test !success(pipeline(`$container /bin/sh -c true`; stderr = devnull))
                end
            end
        end
    end

    @testset "an executable looks for its C libraries first in the folder `lib` beside its own folder" begin
        mktempdir() do parent
            # `libouter.so` needs `libinner.so`, and only the second one differs between the two folders.
            function make_libraries(folder, number)
                inner, outer = joinpath(folder, "libinner.so"), joinpath(folder, "libouter.so")
                source = joinpath(parent, "source.c")
                write(source, "int give_inner(void) { return $number; }\n"), run(`cc -shared -fPIC $source -Wl,-soname,libinner.so -o $inner`)
                write(source, "int give_inner(void);\nint give_outer(void) { return 10 + give_inner(); }\n"), run(`cc -shared -fPIC $source $inner -Wl,-soname,libouter.so -o $outer`)
            end
            editor, system = joinpath(parent, "editor"), joinpath(parent, "system")
            foreach(mkpath, (joinpath(editor, "bin"), joinpath(editor, "lib"), system))
            make_libraries(system, 2), make_libraries(joinpath(editor, "lib"), 1)
            # The variable stands for the folders of the system.
            run_with_system(path) = run_file(addenv(`$path`, "LD_LIBRARY_PATH" => system))
            with_new_server(mkpath(joinpath(parent, "store"))) do send
                @test first(send("set", "main"; input = "const OUTER = \"libouter.so\"\n\nfunction give_number()::Int\n    return Int(ccall((:give_outer, OUTER), Int32, ()))\nend")) == 0
                for (name, options) in (("whole", String[]), ("small", ["--small"]))
                    @test first(send("build", "main", "give_number()", joinpath(editor, "bin", name), options...)) == 0
                end
            end
            for name in ("whole", "small")
                @test run_file(`$(joinpath(editor, "bin", name))`) == (11, "", "") == run_with_system(joinpath(editor, "bin", name))
            end
            # The folder can move, and a link can name the file.
            moved, link = joinpath(mkpath(joinpath(parent, "other place")), "moved"), joinpath(parent, "link")
            mv(editor, moved), symlink(joinpath(moved, "bin", "whole"), link)
            @test run_file(`$(joinpath(moved, "bin", "whole"))`) == (11, "", "") == run_file(`$link`)
            # Without the file in `lib`, the program takes the one of the system.
            rm(joinpath(moved, "lib", "libinner.so"))
            @test run_with_system(joinpath(moved, "bin", "whole")) == (12, "", "")
            for is_there in (true, false)
                is_there ? rm(joinpath(moved, "lib", "libouter.so")) : rm(joinpath(moved, "lib"))
                @test run_with_system(joinpath(moved, "bin", "small")) == (12, "", "")
                code, output, errors = run_file(`$(joinpath(moved, "bin", "small"))`)
                @test code == 1 && output == "" && contains(errors, "libouter.so: cannot open shared object file")
            end
        end
    end

    @testset "a build with --small leaves out the names for a debugger, and its file runs as the one without it" begin
        # The bytes of the run process in a file, and the machine code of its program.
        function split_file(path)
            bytes = read(path)
            list_place = read_word(bytes, length(bytes) - 16)
            return bytes[1:list_place], bytes[read_word(bytes, list_place + 5 * 8) + 1:end - 16]
        end
        read_word(bytes, place) = only(reinterpret(Int64, bytes[place + 1:place + 8]))
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = COUNT_WORDS)) == 0
                notes = joinpath(folder, "notes.txt")
                write(notes, NOTES)
                # The files have one name in folders of their own, because a file names itself in each line of a fault.
                function build(name, words...)
                    path = joinpath(mkpath(joinpath(folder, name)), "count-words")
                    code, answer = send("build", (word == "FILE" ? path : word for word in words)...)
                    @test code == 0 && read_number_field(answer, "size") == filesize(path)
                    return path
                end
                start = "count_words(Vector{String})"
                whole = build("whole", "main", start, "FILE")
                small = build("small", "main", start, "FILE", "--small")
                whole_process, whole_code = split_file(whole)
                small_process, small_code = split_file(small)
                @test filesize(small) < filesize(whole) && small_code == whole_code
                # The last header of a section has the place where the loaded bytes end. They are the same in both files, but for the place and the count of
                # these headers in the first 64 bytes.
                loaded = read_word(small_process, length(small_process) - 64 + 24)
                @test findall(whole_process[1:loaded] .!= small_process[1:loaded]) ⊆ [41:48; 61:64]
                @test loaded + 2300 > length(small_process) > loaded
                @test occursin("run_executable", String(copy(whole_process))) && !occursin("run_executable", String(copy(small_process)))
                # The tools for a file of Linux, such as a debugger, open the file, and they find its code.
                if Sys.which("objdump") === nothing
                    @test_skip "objdump is not on this machine"
                else
                    read_code(path) = [split(line, '\t')[2] for line in eachline(`objdump -d --no-addresses $path`) if count(==('\t'), line) >= 2]
                    @test length(read_code(small)) > 5000 && read_code(small) == read_code(whole)
                    @test contains(read(`objdump -t $whole`, String), " run_executable\n") && contains(read(pipeline(`objdump -t $small`; stderr = devnull), String), "no symbols")
                end
                for arguments in ([notes], String[], [joinpath(folder, "missing.txt")])
                    @test run_file(`$small $arguments`) == run_file(`$whole $arguments`)
                end
                # The client makes a whole path from the name of the file, at each place of the options.
                orders = [["--small", "main", start, "FILE"], ["main", "--small", start, "FILE"], ["main", start, "--small", "FILE"],
                          ["--safety", "1", "main", "--small", start, "FILE"], ["main", start, "FILE", "--small", "--safety", "1"]]
                paths = [build("order-$index", words...) for (index, words) in enumerate(orders)]
                @test all(path -> read(path) == read(small), paths[1:3]) && read(paths[4]) == read(paths[5])
                cd(folder) do
                    @test first(send("build", "--small", "main", start, "relative")) == 0
                end
                @test read(joinpath(folder, "relative")) == read(small)
                # A second build without the option has all names again, and an unknown word gives the help.
                @test read(build("again", "main", start, "FILE")) == read(whole)
                code, answer = send("build", "main", start, joinpath(folder, "unknown"), "--smaller")
                @test code == 1 && startswith(answer, "usage:") && !ispath(joinpath(folder, "unknown"))
            end
        end
    end

    @testset "a build makes code for the processor of this machine, and with --processor x86-64 for each one" begin
        # LLVM uses vector instructions for both loops, so the code depends on the processor.
        program = """
            function add_numbers(numbers::Vector{Int})::Int
                total = 0
                for index in 1:length(numbers)
                    total = total + numbers[index] * numbers[index]
                end
                return total
            end

            function scale_values!(values::Vector{Float64}, factor::Float64)
                for index in 1:length(values)
                    values[index] = values[index] * factor + 0.1
                end
            end

            function test_numbers()
                return add_numbers([1, 2, 3]) == 14
            end

            function show_sums(arguments::Vector{String})
                numbers = Int[]
                values = Float64[]
                for number in 1:1000
                    push!(numbers, number)
                    push!(values, 1.0 / Float64(number))
                end
                scale_values!(values, 3.7)
                total = 0.0
                for index in 1:length(values)
                    total = total + values[index]
                end
                println(add_numbers(numbers), " ", total)
            end
            """
        start = "show_sums(Vector{String})"
        # The place of the word with the instruction sets that the code of a file can use, from the start of the file.
        find_set_word(bytes) = only(reinterpret(Int64, bytes[end-15:end-8])) + 12 * 8
        read_sets(bytes) = only(reinterpret(Int64, bytes[find_set_word(bytes)+1:find_set_word(bytes)+8]))
        read_source_line(bytes, head) = match(Regex("\n$head (.*)\n"), String(copy(bytes)))[1]
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_json(send, "set", "main"; input = program)["tests"]["passed"] == 1
                function build(name, options...)
                    path = joinpath(mkpath(joinpath(folder, name)), "show-sums")
                    answer = ask_json(send, "build", "main", start, path, options...)
                    return path, read(path), answer
                end
                native, native_bytes, native_answer = build("native")
                general, general_bytes, general_answer = build("general", "--processor", "x86-64")
                @test native_answer["processor"] == read_source_line(native_bytes, "processor") != "x86-64"
                @test general_answer["processor"] == read_source_line(general_bytes, "processor") == "x86-64"
                # The test of the program made the code of `add_numbers` for this machine, and only a build for this machine uses it again.
                @test native_answer["compiled"] < native_answer["functions"] == general_answer["functions"] == general_answer["compiled"]
                @test read_sets(general_bytes) == 0 != read_sets(native_bytes)
                @test run_file(`$native`) == run_file(`$general`) == (0, "333833500 127.69624218403634\n", "")
                # The option can stand at each place, and the client still makes a whole path.
                @test build("named", "--processor", "native")[2] == native_bytes
                cd(folder) do
                    @test first(send("build", "--processor", "x86-64", "main", "--small", start, "relative")) == 0
                end
                @test read_source_line(read(joinpath(folder, "relative")), "processor") == "x86-64"
                for options in (["--processor", "i486"], ["--processor"], ["--processor", "native", "--processor", "native"])
                    code, answer = send("build", "main", start, joinpath(folder, "wrong"), options...)
                    @test code == 1 && contains(answer, "the option --processor takes native or x86-64") && !ispath(joinpath(folder, "wrong"))
                end
                # The file names each instruction set that LLVM can use here. A set that is new in LLVM needs a place in the table or in the list of this test.
                sets = [found[1] for found in eachmatch(r"^    \{\"([^\"]+)\", "m, read(joinpath(@__DIR__, "..", "runtime", "Processor.c"), String))]
                own = Set(sets[index] for index in eachindex(sets) if read_sets(native_bytes) >> (index - 1) & 1 == 1)
                known = split(last(Giulia.get_processor()), ',')
                @test own == Set(name[2:end] for name in known if name[1] == '+' && name[2:end] in sets)
                @test filter(name -> name[1] == '+' && !(name[2:end] in sets) && !(name[2:end] in UNUSED_INSTRUCTION_SETS), known) == []
                # No processor has all instruction sets, because some are only of Intel and others only of AMD.
                other = joinpath(mkpath(joinpath(folder, "other")), "show-sums")
                cp(native, other)
                open(file -> (seek(file, find_set_word(native_bytes)); write(file, Int64(2)^length(sets) - 1)), other, "r+")
                code, output, errors = run_file(`$other`)
                @test code == 1 && output == ""
                @test occursin(r"^show-sums: this processor does not have ([a-z0-9.]+, )*fma4.*; `giulia build` with `--processor x86-64` makes a file for each x86-64 processor\n", errors)
            end
        end
    end

    @testset "an executable starts with the small run process that giulia carries, which has no code of the server" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = COUNT_WORDS)) == 0
                path = joinpath(folder, "count-words")
                @test first(send("build", "main", "count_words(Vector{String})", path)) == 0
                bytes = read(path)
                list_place = reinterpret(Int64, bytes[end - 15:end - 8])[1]
                run_process = bytes[1:list_place]
                @test occursin(String(copy(run_process)), String(read(get_server_program())))
                # The names of the functions are in the file, but only those of a run.
                names = String(copy(run_process))
                @test occursin("run_executable", names) && occursin("call_function", names)
                @test !occursin("start_server", names) && !occursin("run_instance", names) && !occursin("run_tests", names)
                # The small run process alone is a file without a program.
                alone = joinpath(folder, "alone")
                write(alone, run_process)
                chmod(alone, 0o755)
                @test run_file(`$alone`) == (1, "", "$alone: this file has no program\n")
                # No symbol of an executable or of `giulia` can need a C library newer than the one of Ubuntu 22.04.
                if Sys.which("objdump") === nothing
                    @test_skip "objdump is not on this machine"
                else
                    for file in (path, get_runtime_path())
                        symbols = read(`objdump -T $file`, String)
                        @test maximum(VersionNumber(found[1]) for found in eachmatch(r"GLIBC_(\d+\.\d+(?:\.\d+)?)", symbols)) <= v"2.35"
                    end
                end
            end
        end
    end

    @testset "two stores build one program with a `provides` about a struct to the same bytes, and the reason has the name of the struct" begin
        program = """
            struct Share
                part::Int
            end
            struct Mark
            end
            function make_share(part::Int)
                provides(share -> share.part <= 100)
                return Share(part)
            end
            function make_mark(count::Int)
                provides(mark -> count < 2)
                return Mark()
            end
            function show_share(arguments::Vector{String})::Int
                make_mark(length(arguments))
                return make_share(length(arguments) * 500).part
            end
            """
        mktempdir() do folder
            # With another seed, each store gives the struct another long number, and the code holds the name of the struct.
            paths = map(1:2) do number
                store = mkpath(joinpath(folder, "store-$number"))
                path = joinpath(store, "share")
                with_new_server(store; seed = number) do send
                    send("set", "main"; input = program)
                    @test first(send("build", "main", "show_share(Vector{String})", path)) == 0
                end
                return path
            end
            @test read(paths[1]) == read(paths[2])
            @test run_file(`$(paths[1]) x`) == (1, "", "share: `make_share(Int)` broke its `share.part <= 100`, with share = Share(500)\nshare: made from program 2 of main\n")
            # A struct without fields has no value in memory, and the reason has its print.
            @test run_file(`$(paths[1]) x y`) == (1, "", "share: `make_mark(Int)` broke its `count < 2`, with mark = Mark()\nshare: made from program 2 of main\n")
        end
    end

    @testset "an executable names the condition of a struct that a method, a closure or a call of the struct breaks" begin
        program = """
            struct Mark
                number::Int
            end
            mutable struct List
                items::Vector{Mark}
                count::Int
            end
            maintains(List, list -> list.count <= length(list.items))
            maintains(Mark, mark -> mark.number < 9)
            function add!(list::List; number::Int = 1)
                list.count = list.count + number
                return list.count
            end
            function drop_later!(list::List)
                drop = () -> pop!(list.items)
                drop()
                return list.count
            end
            function show_list(arguments::Vector{String})::Int
                list = List([Mark(1), Mark(2)], 2)
                if length(arguments) == 1
                    return add!(list; number = 3)
                elseif length(arguments) == 2
                    return drop_later!(list)
                elseif length(arguments) == 3
                    return Mark(9).number
                end
                return list.count
            end
            """
        in_list(method, value) = "list: `$method` broke `list.count <= length(list.items)` of `List`, with list = List($value)\nlist: made from program 2 of main\n"
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = program)
                build(level) = first(send("build", "main", "show_list(Vector{String})", joinpath(folder, "list"), "--safety", level))
                @test build("2") == 0
                path = joinpath(folder, "list")
                @test run_file(`$path`) == (2, "", "")
                @test run_file(`$path a`) == (1, "", in_list("add!(List)", "Mark[Mark(1), Mark(2)], 5"))
                @test run_file(`$path a b`) == (1, "", in_list("closure 1 of drop_later!(List)()", "Mark[Mark(1)], 2"))
                @test run_file(`$path a b c`) == (1, "", "list: `show_list(Vector{String})` broke `mark.number < 9` of `Mark`, with mark = Mark(9)\nlist: made from program 2 of main\n")
                @test build("1") == 0 && run_file(`$path a`) == (5, "", "") && run_file(`$path a b c`) == (9, "", "")
            end
        end
    end

    # The value comes from the command line, so only the run knows its type. The run makes `Box{Float64}` and `Queue{String}`, which no text of the program names.
    @testset "an executable selects methods with type parameters, makes their types, and names them in the reason of its end" begin
        program = """
            struct Box{T}
                value::T
            end
            mutable struct Queue{T}
                values::Vector{T}
                size::Int
            end
            maintains(Queue, queue -> length(queue.values) <= queue.size)
            function find_value(name::String)::Any
                if name == "number"
                    return 7
                elseif name == "text"
                    return "seven"
                end
                return 2.5
            end
            function wrap(value::T) where {T}
                return Box{T}(value)
            end
            function measure(box::Box{T})::Int where {T<:Integer}
                return 10
            end
            function measure(box::Box{T})::Int where {T}
                return 20
            end
            function measure(box::Box{Box{T}})::Int where {T}
                return 30 + measure(box.value)
            end
            function fill_list(value::T; count::Int = 2, other::T = value)::Vector{T} where {T}
                values = T[]
                for index in 1:count
                    push!(values, other)
                end
                return values
            end
            function count_same(values::Vector{T}, value::T)::Int where {T}
                is_same = other -> other isa T && other == value
                count = 0
                for other in values
                    if is_same(other)
                        count = count + 1
                    end
                end
                return count
            end
            function put!(queue::Queue{T}, value::T)::Int where {T}
                requires(length(queue.values) < 3)
                push!(queue.values, value)
                return length(queue.values)
            end
            function make_queue(value::T, size::Int) where {T}
                return Queue{T}(fill_list(value), size)
            end
            function count_numbers(values::Vector{T})::Int where {T<:Number}
                return length(values)
            end
            struct Two{A,B}
                first::A
                second::B
            end
            function make_two(value::T)::Any where {T}
                return Two{T,T}(value, value)
            end
            function repeat_two(value, count::Int)::Int
                for step in 1:count
                    value = make_two(value)
                end
                return 0
            end
            function put_first!(queue::Queue{T}, value::T)::Int where {T}
                requires(length(queue.values) == 0)
                push!(queue.values, value)
                return 1
            end
            function start(arguments::Vector{String})::Int
                kind, value = arguments[1], find_value(arguments[2])
                if kind == "wrap"
                    return measure(wrap(value))
                elseif kind == "twice"
                    return measure(wrap(wrap(value)))
                elseif kind == "fill"
                    return count_same(fill_list(value; count = 3), value)
                elseif kind == "queue"
                    queue = make_queue(value, 4)
                    return put!(queue, value) + put!(queue, value)
                elseif kind == "full"
                    return put!(make_queue(value, 2), value)
                elseif kind == "small"
                    return length(make_queue(value, 1).values)
                elseif kind == "exact"
                    return put_first!(Queue{Int}([1], 2), 1)
                elseif kind == "method"
                    return count_numbers(fill_list(value))
                elseif kind == "ten"
                    return repeat_two(value, 10)
                elseif kind == "sixty"
                    return repeat_two(value, 60)
                end
                throw(wrap(value))
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                path = joinpath(folder, "start")
                @test first(send("build", "main", "start(Vector{String})", path)) == 0
                names = ("number", "text", "real")
                run_all(kind) = [run_file(`$path $kind $name`) for name in names]
                for (kind, results) in ("wrap" => (10, 20, 20), "twice" => (40, 50, 50), "fill" => (3, 3, 3))
                    @test run_all(kind) == [(result, "", "") for result in results]
                end
                in_run = "for a call that selects in the run"
                types, values = ("Int64", "String", "Float64"), ("7", "\"seven\"", "2.5")
                get_reason(result) = (result[1], chopsuffix(result[3], "\nstart: made from program 2 of main\n"))
                @test get_reason.(run_all("queue")) == fill((1, "start: the caller broke `length(queue.values) < 3` of `put!(Queue{T}, T) $in_run`"), 3)
                in_queue(count, size) = [(1, "start: `$(count == 3 ? "put!(Queue{T}, T)" : "make_queue(T, Int)") $in_run` broke `length(queue.values) <= queue.size` of `Queue`, " *
                                             "with queue = Queue{$type}([$(join(fill(value, count), ", "))], $size)") for (type, value) in zip(types, values)]
                @test get_reason.(run_all("full")) == in_queue(3, 2)
                @test get_reason.(run_all("small")) == in_queue(2, 1)
                @test get_reason.(run_all("throw")) == [(1, "start: Box{$type}($value)") for (type, value) in zip(types, values)]
                @test get_reason.(run_all("method")) == [(2, ""), (1, "start: no method fits the call count_numbers(Vector) with the types of its values"), (2, "")]
                # Each step gives a type whose name is two times as long, and the memory of a file has no other limit.
                @test run_all("ten") == fill((0, "", ""), 3)
                @test get_reason.(run_all("sixty")) == fill((1, "start: the run made types whose names have more than 16 MB"), 3)
                @test get_reason.(run_all("exact")) == fill((1, "start: the caller broke `length(queue.values) == 0` of `put_first!(Queue{T}, T) with T = Int`"), 3)
            end
        end
    end

    @testset "a second build compiles only the function that an edit changed, and one program gives the same bytes" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = COUNT_WORDS)) == 0
                paths = [joinpath(folder, "count-words-$number") for number in 1:3]
                code, answer = send("build", "main", "count_words(Vector{String})", paths[1])
                @test code == 0 && read_number_field(answer, "compiled") == 4 + 4 + 4 + 5
                code, answer = send("build", "main", "count_words(Vector{String})", paths[2])
                @test code == 0 && read_number_field(answer, "compiled") == 0
                @test read(paths[1]) == read(paths[2])
                @test first(send("set", "main"; input = replace(COUNT_WORDS[findfirst("function is_space", COUNT_WORDS)[1]:findfirst("function count_words", COUNT_WORDS)[1] - 1],
                                                                "UInt8(9)" => "UInt8(9) || byte == UInt8(13)"))) == 0
                code, answer = send("build", "main", "count_words(Vector{String})", paths[3])
                @test code == 0 && read_number_field(answer, "compiled") == 1
                @test read(paths[3]) != read(paths[2])
                notes = joinpath(folder, "notes.txt")
                write(notes, "one\rtwo\r\n")
                @test (read(`$(paths[2]) $notes`, String), read(`$(paths[3]) $notes`, String)) == ("1\n", "2\n")
            end
        end
    end

    @testset "a build keeps its answers as records without a state, so the next build makes only those that an edit changed" begin
        program = """
            abstract type Shape end

            struct Dot <: Shape
                size::Int
            end

            struct Line <: Shape
                size::Int
            end

            function measure(dot::Dot)::Int
                return dot.size + 1
            end

            function measure(line::Line)::Int
                return 2 * line.size
            end

            function make_shape(size::Int)::Shape
                if size > 3
                    return Line(size)
                end
                return Dot(size)
            end

            function start()::Int
                return measure(make_shape(2)) + measure(make_shape(5))
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                # The kind 40 is `ASK_DIRECT_CODE`, the code of a selection for a file: only a build asks for it.
                count_rows(table) = only(run_store_query(folder, "SELECT COUNT(*) FROM $table WHERE question % $KIND_ROOM = 40"))[1]
                count_records() = only(run_store_query(folder, "SELECT COUNT(*) FROM records"))[1]
                count_direct() = (count_rows("records"), count_rows("states"), only(run_store_query(folder, "SELECT COUNT(*) FROM readers WHERE reader % $KIND_ROOM = 40"))[1])
                path = joinpath(folder, "start")
                build(options...) = (@test first(send("build", "main", "start()", path, options...)) == 0; read(path))
                @test first(send("set", "main"; input = program)) == 0
                @test count_direct() == (0, 0, 0)
                build("--safety", "1")
                @test count_direct() == (0, 0, 0)
                bytes = build()
                @test run_file(`$path`)[1] == 13
                (direct, states, readers) = count_direct()
                @test direct > 0 && (states, readers) == (0, 0)
                records = count_records()
                @test build() == bytes && count_records() == records
                # No selection names this function.
                @test first(send("set", "main"; input = "function make_shape(size::Int)::Shape\n    if size > 5\n        return Line(size)\n    end\n    return Dot(size)\nend\n")) == 0
                build()
                @test run_file(`$path`)[1] == 9 && count_direct() == (direct, 0, 0)
                # The selection names each method that can fit, and a new method is one more. The edit makes no code for a file, and the next build makes it.
                @test first(send("set", "main"; input = "struct Box <: Shape\n    size::Int\nend\n\nfunction measure(box::Box)::Int\n    return 3 * box.size\nend\n")) == 0
                @test count_direct() == (direct, 0, 0)
                last_bytes = build()
                @test run_file(`$path`)[1] == 9 && count_rows("records") > direct && count_rows("states") == 0
                # `collect` deletes the records without a state, and the next build makes them again.
                @test first(send("collect")) == 0
                @test count_direct() == (0, 0, 0)
                @test build() == last_bytes && count_rows("records") > 0
            end
        end
    end

    @testset "a function that can not start an executable gives the reason, and no file" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = COUNT_WORDS * """
                    function count_letters(text::String)::Int
                        return ncodeunits(text)
                    end

                    function count_lines(arguments::Vector{String})::Int
                        return count_breaks(arguments[1])
                    end
                    """)) == 0
                path = joinpath(folder, "count")
                @test send("build", "main", "count_chapters(Vector{String})", path) == (1, "{\"error\": \"the program has no count_chapters(Vector{String})\"}\n")
                code, answer = send("build", "main", "count_letters(String)", path)
                @test code == 1 && contains(answer, "count_letters(String) gives Int, but an executable starts with a function that takes Vector{String} or nothing")
                code, answer = send("build", "main", "count_lines(Vector{String})", path)
                @test code == 1 && contains(answer, "count_lines(Vector{String}) reaches errors") && contains(answer, "count_breaks")
                # A call that selects its method when the program runs can reach a method with an error too.
                @test first(send("set", "main"; input = """
                    function find_size(value::Int)::Int
                        return value + :a
                    end

                    function find_size(value::String)::Int
                        return ncodeunits(value)
                    end

                    function find_any_size(value)
                        return find_size(value)
                    end

                    function show_size(arguments::Vector{String})::Int
                        return find_any_size(arguments[1])
                    end
                    """)) == 0
                code, answer = send("build", "main", "show_size(Vector{String})", path)
                @test code == 1 && contains(answer, "show_size(Vector{String}) reaches errors") && contains(answer, "find_size(Int), line 2: `+` needs two numbers, it gets")
                @test !ispath(path)
            end
        end
    end

    @testset "each end of a run has its exit code and its lines" begin
        mktempdir() do folder
            library = joinpath(folder, "libgreeting.so")
            write(joinpath(folder, "greeting.c"), "long give_seven(long one) { return one + 6; }\n")
            run(`cc -shared -fPIC -o $library $(joinpath(folder, "greeting.c"))`)
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = make_ends_program(library))
                @test code == 0 && !contains(answer, "\"errors\": [{")
                program = read_number_field(answer, "program")
                function build(function_text)
                    name = function_text[1:findfirst('(', function_text) - 1]
                    path = joinpath(folder, name)
                    @test first(send("build", "main", function_text, path)) == 0
                    return path, "$name: made from program $program of main\n"
                end
                path, _ = build("say_hello()")
                @test run_file(`$path`) == (0, "Hello, world!\n", "")
                @test run_file_with_limit(path, 1000000) == (0, "Hello, world!\n", "")
                path, origin = build("give_large_number()")
                @test run_file(`$path`) == (1, "", "give_large_number: the exit code 256 is not from 0 to 255\n" * origin)
                path, origin = build("give_negative_number()")
                @test run_file(`$path`) == (1, "", "give_negative_number: the exit code -1 is not from 0 to 255\n" * origin)
                path, origin = build("stop_with_error(Vector{String})")
                @test run_file(`$path`) == (1, "", "stop_with_error: the notes are missing\0!\n" * origin)
                path, origin = build("read_outside(Vector{String})")
                @test run_file(`$path notes`) == (1, "", "read_outside: the index 5 is outside, the number of elements is 1\n" * origin)
                path, origin = build("break_provides()")
                @test run_file(`$path`) == (1, "", "break_provides: `make_mark(Int)` broke its `mark.place < 3`, with mark = Mark(5, [\"far\"])\n" * origin)
                path, origin = build("throw_mark()")
                @test run_file(`$path`) == (1, "", "throw_mark: Mark(5, [\"thrown\"])\n" * origin)
                path, origin = build("fill_stack()")
                @test run_file(`$path`) == (1, "", "fill_stack: the stack is full\n" * origin)
                # The region gets the half of the largest size that the limit gives: more than a quarter of the limit, and at most its half.
                path, origin = build("fill_memory()")
                code, output, errors = run_file_with_limit(path, 1000000)
                used = match(r"^fill_memory: the run used (\d+) bytes of memory\n(.*)$"s, errors)
                @test code == 1 && output == "" && !isnothing(used) && used[2] == origin
                @test !isnothing(used) && 200_000_000 < parse(Int, used[1]) <= 512_000_000
                # The report about the searches: each run adds its line and keeps its end, also a run that breaks.
                no_other_search = ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => nothing)
                report = joinpath(folder, "searches")
                path, _ = build("search_three_times()")
                @test run_file(addenv(`$path`, no_other_search...)) == (3, "", "") && !ispath(report)
                @test run_file(addenv(`$path`, no_other_search..., "GIULIA_SEARCH_REPORT" => report)) == (3, "", "")
                path, origin = build("give_large_number()")
                @test run_file(addenv(`$path`, no_other_search..., "GIULIA_SEARCH_REPORT" => report)) ==
                      (1, "", "give_large_number: the exit code 256 is not from 0 to 255\n" * origin)
                lines = readlines(report)
                @test length(lines) == 2 && lines[2] == "searches 0 longest_ns 0 threads 0"
                searches = match(r"^searches 3 longest_ns (\d+) threads 1$", lines[1])
                @test !isnothing(searches) && parse(Int, searches[1]) > 0
                path, _ = build("say_hello()")
                missing_path = joinpath(folder, "no-folder", "searches")
                @test run_file(addenv(`$path`, "GIULIA_SEARCH_REPORT" => missing_path)) ==
                      (0, "Hello, world!\n", "cannot write the report about the searches to $missing_path\n")
                # The process has no control after a crash in C, so the system ends it with the signal.
                path, _ = build("crash_in_c()")
                @test run_file_with_limit(path, "unlimited") == (-11, "", "")
                # The run process writes the text of a selection that stops, with the names that the program shows. The methods have the order of
                # the long numbers of the things in their slots, which a new store draws by chance.
                path, origin = build("combine_boxes()")
                code, output, errors = run_file(`$path`)
                @test (code, output, sort_selection_names(errors)) ==
                      (1, "", "combine_boxes: the call combine(Shape, Shape) fits combine(Box, Shape) and combine(Shape, Box) " *
                              "with the types of its values, and none of them accepts fewer types\n" * origin)
                path, origin = build("measure_ball()")
                @test run_file(`$path`) == (1, "", "measure_ball: no method fits the call measure(Shape) with the types of its values\n" * origin)
                path, origin = build("call_greeting()")
                @test run_file(`$path`) == (7, "", "")
                rm(library)
                @test run_file(`$path`) == (1, "", "call_greeting: could not load library \"$library\"\n$library: cannot open shared object file: No such file or directory\n" * origin)
            end
        end
    end

    # Each run makes 1,700 blocks of 100 kB, which take two pages each, so 223 MB together, and keeps the first ones. With almost nothing alive, a search starts
    # after each 67 MB. With 1 MB alive, it is the same. With 9 MB alive, the first search gives up, and the next one would start at 268 MB. Each kept block has
    # a number of its own, so the exit code says that no search changed one of them.
    @testset "a run that ends with a value gives the text of its `showerror`, and a file has the print only of the values that can end it" begin
        program = """
            struct NoLabel <: Exception
                name::String
            end
            function Base.showerror(io::IO, exception::NoLabel)
                print(io, "there is no label ", exception.name)
            end
            struct Label
                number::Int
            end
            function Base.show(io::IO, label::Label)
                print(io, "label ", label.number)
            end
            struct Broken <: Exception
                code::Int
            end
            function Base.showerror(io::IO, exception::Broken)
                print(io, "broken")
                throw(DomainError(exception.code, "no text"))
            end
            struct Deep <: Exception
                inner::Any
            end
            function Base.showerror(io::IO, exception::Deep)
                print(io, "deep: ")
                showerror(io, exception.inner)
            end
            function hide(value::Any)::Any
                return value
            end
            function make_label(number::Int)
                provides(label -> label.number < 3)
                return Label(number)
            end
            function throw_label()
                throw(NoLabel("b"))
            end
            function throw_error()
                error("the disk is too large")
            end
            function get_number(label::Label)
                return label.number
            end
            function call_method()
                return invoke(get_number, Tuple{Label}, hide(nothing))
            end
            function print_label()
                io = IOBuffer()
                show(io, Label(5))
                print(hide(io), " of ", hide(Label(6)))
                println(String(Base.take!(io)))
            end
            function end_run(arguments::Vector{String})
                kind = arguments[1]
                if kind == "open"
                    throw(hide(NoLabel("open")))
                elseif kind == "deep"
                    throw(hide(Deep(NoLabel("inner"))))
                elseif kind == "failing text"
                    throw(Broken(3))
                elseif kind == "argument"
                    throw(ArgumentError("x is wrong"))
                elseif kind == "number"
                    throw(UInt8(7))
                elseif kind == "tuple"
                    throw(hide((1, "b")))
                elseif kind == "again"
                    try
                        println(hide([1, 2])[5])
                    catch exception
                        throw(exception)
                    end
                elseif kind == "condition"
                    make_label(7)
                elseif kind == "index"
                    println(hide([1, 2])[hide(Label(3))])
                elseif kind == "task"
                    wait(@async throw(NoLabel("task")))
                elseif kind == "monitor"
                    task = errormonitor(@async throw(NoLabel("monitor")))
                    try
                        wait(task)
                    catch
                        println("the task failed")
                    end
                end
                return 0
            end
            """
        ends = ["open" => "there is no label open", "deep" => "deep: there is no label inner", "failing text" => "Broken, and its text failed with DomainError",
                "argument" => "ArgumentError: x is wrong", "number" => "0x07", "tuple" => "(1, \"b\")", "again" => "the index 5 is outside, the number of elements is 2",
                "condition" => "`make_label(Int)` broke its `label.number < 3`, with label = label 7", "index" => "invalid index: label 3 of type Label",
                "task" => "there is no label task"]
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                function build(call)
                    code, answer = send("build", "main", call, joinpath(folder, "ends"))
                    @test code == 0
                    return answer
                end
                build("end_run(Vector{String})")
                path = joinpath(folder, "ends")
                for (kind, text) in ends
                    @test run_file(`$path $kind`) == (1, "", "ends: $text\nends: made from program 2 of main\n")
                end
                @test run_file(`$path monitor`) == (0, "the task failed\n", "UNHANDLED TASK ERROR: there is no label monitor\n")
                bytes = read(path)
                @test first(send("collect")) == 0
                @test read_number_field(build("end_run(Vector{String})"), "compiled") == 0
                @test read(path) == bytes
                build("throw_label()")
                @test run_file(`$path`) == (1, "", "ends: there is no label b\nends: made from program 2 of main\n")
                label_size = filesize(path)
                # The machine writes the text of `error` itself, so this file has no print of a value.
                @test read_number_field(build("throw_error()"), "functions") < 10
                @test run_file(`$path`) == (1, "", "ends: the disk is too large\nends: made from program 2 of main\n")
                @test filesize(path) < label_size < length(bytes) - 30000
                # The code of an `invoke` throws this value itself, and no `throw` of the program names its type.
                build("call_method()")
                @test run_file(`$path`) == (1, "", "ends: TypeError: in invoke: argument type error, expected Label, got a value of type Nothing\nends: made from program 2 of main\n")
                build("print_label()")
                @test run_file(`$path`) == (0, "label 5 of label 6\n", "")
            end
        end
    end

    @testset "an executable has the number of the threads of a search from its build, and the variable is stronger" begin
        program = """
            struct Entry
                next::Union{Nothing,Entry}
            end
            function keep_entries()::Int
                entries = Entry[]
                for index in 1:1000
                    push!(entries, Entry(nothing))
                end
                GC.gc()
                return div(length(entries), 100)
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                report = joinpath(folder, "searches")
                # Only the search of `GC.gc()`. With a setting of the tests, a search starts its helpers at once.
                settings = ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_SEARCH_REPORT" => report)
                function count_threads(path, variable)
                    rm(report; force = true)
                    @test run_file(addenv(`$path`, settings..., "GIULIA_SEARCH_THREADS" => variable)) == (10, "", "")
                    return match(r"^searches 1 longest_ns \d+ threads (\d+)\n$", read(report, String))[1]
                end
                path = joinpath(folder, "entries")
                @test first(send("build", "main", "keep_entries()", path)) == 0
                @test [count_threads(path, variable) for variable in (nothing, "1", "4")] == ["1", "1", "4"]
                @test first(send("build", "--search-threads", "3", "main", "keep_entries()", path)) == 0
                @test [count_threads(path, variable) for variable in (nothing, "1", "4")] == ["3", "1", "4"]
                code, output, errors = run_file(addenv(`$path`, "GIULIA_SEARCH_THREADS" => "65"))
                @test code != 0 && contains(errors, "GIULIA_SEARCH_THREADS is not a number from 1 to 64")
            end
        end
    end

    @testset "the limit of a search follows the values that live" begin
        program = """
            function run_blocks(arguments::Vector{String})::Int
                kept = 10 * (Int(codeunit(arguments[1], 1)) - 48)
                block = UInt8[]
                for index in 1:100000
                    push!(block, UInt8(1))
                end
                blocks = Vector{UInt8}[]
                for index in 1:1700
                    made = copy(block)
                    made[100000] = UInt8(rem(index, 100))
                    if index <= kept
                        push!(blocks, made)
                    end
                end
                for index in 1:length(blocks)
                    if blocks[index][1] != UInt8(1) || blocks[index][100000] != UInt8(rem(index, 100))
                        return 1
                    end
                end
                return length(blocks)
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                path, report = joinpath(folder, "blocks"), joinpath(folder, "searches")
                @test first(send("build", "main", "run_blocks(Vector{String})", path)) == 0
                normal_start = (name => nothing for name in ("GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY"))
                for tens in (0, 1, 9)
                    @test run_file(addenv(`$path $tens`, normal_start..., "GIULIA_SEARCH_REPORT" => report)) == (10 * tens, "", "")
                end
                @test [match(r"^searches (\d+) ", line)[1] for line in eachline(report)] == ["3", "3", "0"]
            end
        end
    end

    @testset "collect keeps the general code of each function of a branch, and the code that calls a start function" begin
        mktempdir() do folder
            with_new_server(folder) do send
                # A program without tests has only general code: 4 functions, 4 C functions, the descriptions of 4 types and of the 5 types above them,
                # and the code that calls the start function.
                @test first(send("set", "main"; input = COUNT_WORDS)) == 0
                paths = [joinpath(folder, "count-words-$number") for number in 1:2]
                @test first(send("build", "main", "count_words(Vector{String})", paths[1])) == 0
                @test first(send("set", "main"; input = replace(COUNT_WORDS[findfirst("function is_space", COUNT_WORDS)[1]:findfirst("function count_words", COUNT_WORDS)[1] - 1],
                                                                "UInt8(9)" => "UInt8(9) || byte == UInt8(13)"))) == 0
                @test first(send("build", "main", "count_words(Vector{String})", paths[1])) == 0
                code, answer = send("collect")
                count_code(part) = parse(Int, match(Regex("\"$part\": \\{[^}]*\"code\": (\\d+)"), answer)[1])
                # Only the old code of is_space goes away. The C functions and the types are slots without a thing, and their code stays too.
                @test code == 0 && (count_code("deleted"), count_code("kept")) == (1, 4 + 4 + 4 + 5 + 1)
                code, answer = send("build", "main", "count_words(Vector{String})", paths[2])
                @test code == 0 && read_number_field(answer, "compiled") == 0
                @test read(paths[1]) == read(paths[2])
                code, answer = send("collect")
                @test code == 0 && (count_code("deleted"), count_code("kept")) == (0, 4 + 4 + 4 + 5 + 1)
            end
        end
    end

    @testset "a build takes the names and the texts of the last build" begin
        program = """
            struct Mark
                number::Int
            end
            function make_mark(number::Int)
                requires(number < 1000)
                return Mark(number)
            end
            function get_half(number::Int)
                requires(number < 2000)
                return div(number, 2)
            end
            function count_marks(arguments::Vector{String})::Int
                return get_half(make_mark(length(arguments)).number)
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                path = joinpath(folder, "marks")
                build(branch = "main") = first(send("build", branch, "count_marks(Vector{String})", path)) == 0
                count_builds() = only(only(run_store_query(folder, "SELECT COUNT(*) FROM kept_builds")))
                # The next build shows which texts it takes: the kept ones have other numbers of the same length.
                mark_texts() = run_store_query(folder, "UPDATE kept_builds SET conditions = CAST(replace(replace(CAST(conditions AS TEXT), '< 1000', '< 1111'), '< 2000', '< 2222') AS BLOB)")
                find_limits() = [limit for limit in ("1000", "1111", "2000", "2222") if findfirst(codeunits("number < $limit"), read(path)) !== nothing]
                set(text) = @test first(send("set", "main"; input = text)) == 0
                set(program)
                @test build() && find_limits() == ["1000", "2000"] && count_builds() == 1
                mark_texts()
                set("function get_half(number::Int)\n    requires(number < 2000)\n    return div(number, 2) + 1\nend")
                @test build() && find_limits() == ["1111", "2000"] && count_builds() == 1
                # A build after a new definition in a new group, and one of another branch, take the texts too.
                mark_texts()
                set("# group other.gl\nfunction get_third(number::Int)\n    return div(number, 3)\nend")
                @test build() && find_limits() == ["1111", "2222"]
                @test first(send("branch", "other", "main")) == 0 && build("other") && find_limits() == ["1111", "2222"] && count_builds() == 2
                # A new name, another content of a struct and `collect` make all texts again.
                @test first(send("rename", "main", "get_half", "compute_half")) == 0 && build() && find_limits() == ["1000", "2000"]
                mark_texts()
                set("struct Mark\n    number::Int\n    other::Int\nend\nfunction Mark(number::Int)\n    return Mark(number, 1)\nend")
                @test build() && find_limits() == ["1000", "2000"]
                mark_texts()
                @test build() && find_limits() == ["1111", "2222"]
                @test first(send("collect")) == 0 && count_builds() == 0 && build() && find_limits() == ["1000", "2000"]
                # Another definition gets the name of `compute_half`, so its texts have a number, and they lose it when the other one goes away. The last method is not the function.
                has_name(name) = findfirst(codeunits("of `$name(Int)`"), read(path)) !== nothing
                @test has_name("compute_half")
                code, answer = send("rename", "main", "get_third", "compute_half")
                @test code == 0 && build() && !has_name("compute_half")
                other = match(r"\"slot\": \"(compute_half[₀-₉]+)", answer)[1]
                @test first(send("delete", "main", "$other(Int)")) == 0 && build() && !has_name("compute_half")
                @test first(send("delete", "main", other)) == 0 && build() && has_name("compute_half")
                # A merge brings a second definition of a name too.
                quarter(limit) = "function get_quarter(number::Int)\n    requires(number < $limit)\n    return div(number, 4)\nend\n"
                @test first(send("set", "other"; input = quarter(4000))) == 0
                set(quarter(3000) * "function count_marks(arguments::Vector{String})::Int\n    return get_quarter(length(arguments))\nend\n")
                @test build() && has_name("get_quarter")
                @test first(send("merge", "other", "main")) == 0 && build() && !has_name("get_quarter")
            end
        end
    end

    @testset "a build keeps the list of the functions when an edit changes only bodies or adds functions" begin
        # The compiler copies a short function into its callers, so each function has a loop.
        write_function(head, value) = """
            function $head
                total = 0
                count = 0
                while count < 9
                    total = total + rem(count * 3, 7) + rem(count * 5, 11) + rem(count * 7, 13)
                    count = count + 1
                end
                return total + $value
            end
            """
        write_start(value) = write_function("start_areas(arguments::Vector{String})::Int", value)
        areas = write_function("area(shape::Circle)::Int", "shape.size") * write_function("area(shape::Square)::Int", "shape.side")
        program = """
            abstract type Shape end
            struct Circle <: Shape
                size::Int
            end
            struct Square <: Shape
                side::Int
            end
            function make_shape(size::Int)::Shape
                return Circle(size)
            end
            """ * areas * write_function("get_double(number::Int)", "number") * write_function("get_later(number::Int)", "get_double(number)") * write_function("get_other(number::Int)", "number")
        size = "length(arguments)"
        all_calls = "area(make_shape($size)) + get_double($size) + get_later($size)"
        # An edit, whether the build after it keeps the list, and how many functions more the file has.
        edits = [
            "another number in a body" => (write_start("$all_calls + 7"), true, 0),
            "a call less of a function that another one brought" => (write_function("get_later(number::Int)", "number"), true, 0),
            "a new function that calls another one" => (write_function("get_third(number::Int)", "get_last(number)") * write_function("get_last(number::Int)", "get_other(number)") *
                                                        write_start("$all_calls + get_third($size)"), true, 3),
            "one more call of a function of the list" => (write_start("$all_calls + get_third($size) + get_other($size)"), true, 0),
            "no call of a function that this code brought" => (write_start("$all_calls + get_other($size)"), false, -2),
            "a value of another type" => ("function make_shape(size::Int)::Shape\n    if size > 3\n        return Circle(size)\n    end\n    return Square(size)\nend\n", false, nothing),
            "a new open call" => (replace(areas, "area(" => "count_sides(") * write_start("$all_calls + get_other($size) + count_sides(make_shape($size))"), false, nothing),
            "a new method of an old function" => (write_function("get_other(text::String)", "1"), false, 0),
            "a new struct" => ("struct Line <: Shape\n    count::Int\nend\n", false, 0),
            "another field" => ("struct Line <: Shape\n    count::Int\n    other::Int\nend\n", false, 0)]
        mktempdir() do folder
            with_new_server(folder) do send
                path = joinpath(folder, "areas")
                build() = ((code, answer) = send("build", "main", "start_areas(Vector{String})", path); @test code == 0; (; bytes = read(path), count = read_number_field(answer, "functions")))
                # The first number of the list says how many slots the table has. The kept build has another number here, so the next file shows whether the list comes from it.
                get_count_place(bytes) = only(reinterpret(Int, bytes[end-15:end-8])) + 1
                read_table_count(bytes) = only(reinterpret(Int, bytes[get_count_place(bytes):get_count_place(bytes)+7]))
                remove_table_count(bytes) = (place = get_count_place(bytes); [bytes[1:place-1]; bytes[place+8:end]])
                mark_build() = run_store_query(folder, "UPDATE kept_builds SET table_count = table_count + 1000000")
                function check_edit(is_kept)
                    kept = build()
                    @test (read_table_count(kept.bytes) > 1000000) == is_kept
                    run_store_query(folder, "DELETE FROM kept_builds")
                    new = build()
                    @test read_table_count(new.bytes) < 1000000 && remove_table_count(kept.bytes) == remove_table_count(new.bytes) && kept.count == new.count
                    mark_build()
                    return new.count
                end
                @test first(send("set", "main"; input = program * write_start(all_calls))) == 0
                count = check_edit(false)
                @testset "$name" for (name, (text, is_kept, added)) in edits
                    @test first(send("set", "main"; input = text)) == 0
                    new_count = check_edit(is_kept)
                    @test added === nothing || new_count == count + added
                    count = new_count
                end
                # Without an edit, on another branch, after a new name, after a delete, and for another server.
                check_edit(true)
                @test first(send("branch", "other", "main")) == 0
                @test read_table_count((send("build", "other", "start_areas(Vector{String})", path); read(path))) > 1000000
                run_store_query(folder, "DELETE FROM kept_builds WHERE branch != (SELECT number FROM branches WHERE name = 'main')")
                @test first(send("rename", "main", "get_later", "get_next")) == 0
                check_edit(false)
                @test first(send("delete", "main", "get_third")) == 0
                check_edit(false)
                run_store_query(folder, "UPDATE kept_builds SET server = server + 1")
                check_edit(false)
            end
        end
    end

    @testset "a file of a random program gives what the code of the tests gives, and a build with kept code gives the bytes of a new one" begin
        counts = compare_executables(MersenneTwister(31), 2)
        @test counts.different == 0 && counts.calls + counts.memory == 2 * 3 * 2
        # With this seed, one of the four edits breaks the start function.
        builds = compare_kept_builds(MersenneTwister(58), 4)
        @test builds.different == 0 && builds.built + builds.refused == 4 && builds.built >= 2
        texts = compare_build_texts(MersenneTwister(58), 6)
        @test texts.different == 0 && texts.built + texts.refused == 6 && texts.built >= 2
    end

    @testset "the comparison of a file takes two other methods only when three fit and none wins" begin
        julia_module = define_in_julia("""
            abstract type Shape end
            struct Circle <: Shape end
            struct Label end
            pick(shape::Shape) = 1
            pick(shape::Union{Nothing,Circle}) = 2
            pick(shape::Union{Label,Circle}) = 3
            pick(shape::Label) = 4
            pick(shape) = 5
            take(shape::Shape) = 1
            take(shape::Union{Nothing,Circle}) = 2
            take(shape::Label) = 3
            run_1(text::String) = pick(Circle())
            run_2(text::String) = take(Circle())
            """; is_interpreted = true)
        write_end(first, second; call = "pick(Shape)", code = 1, place = "main") =
            (code, "", "file: the call $call fits $first and $second with the types of its values, and none of them accepts fewer types\nfile: made from $place\n")
        expected = write_end("pick(Shape)", "pick(Union{Nothing,Circle})")
        is_same(found; expected = expected, name = "run_1") = is_same_end(found, expected, julia_module, name, "")
        @test is_same(expected) && is_same(write_end("pick(Union{Circle,Nothing})", "pick(Shape)"))
        @test is_same(write_end("pick(Union{Nothing,Circle})", "pick(Union{Label,Circle})"))
        # A method that does not fit, one that another method beats, one method two times, another call, another exit code and another program stay a difference.
        @test !any(is_same, [write_end("pick(Shape)", "pick(Label)"), write_end("pick(Any)", "pick(Union{Label,Circle})"), write_end("pick(Shape)", "pick(Shape)"),
                             write_end("pick(Union{Nothing,Circle})", "pick(Union{Label,Circle})"; call = "pick(Any)"),
                             write_end("pick(Union{Nothing,Circle})", "pick(Union{Label,Circle})"; code = 2),
                             write_end("pick(Union{Nothing,Circle})", "pick(Union{Label,Circle})"; place = "other")])
        # Only two methods fit here, so each other pair is a difference.
        expected = write_end("take(Shape)", "take(Union{Nothing,Circle})"; call = "take(Shape)")
        @test is_same(expected; expected, name = "run_2")
        @test !is_same(write_end("take(Shape)", "take(Label)"; call = "take(Shape)"); expected, name = "run_2")
    end

    @testset "the server in Julia does not build" begin
        mktempdir() do folder
            with_open_server(folder) do server, send
                @test send("build", "main", "count_words(Vector{String})", joinpath(folder, "count")) ==
                      send("build", "main", "count_words(Vector{String})", joinpath(folder, "count"), "--processor", "x86-64", "--small") ==
                      (1, "{\"error\": \"only the server in the language builds an executable\"}\n")
            end
        end
    end
end
