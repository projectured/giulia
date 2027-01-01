# The command `giulia profile`: the lists of the calls at the samples of a run, and the answer with the names.

load_helpers("LanguageRun", "LanguageText", "NewServerUse", "StepProcess")

# Calls of small functions, a recursion, a small function that calls itself, values of an open type, texts, calls of C, an exception, a list of more than 1,000
# calls, and enough values for some searches.
const STEP_PROGRAM = TEXT_FUNCTIONS * """
    const STEP_LIBC = "libc.so.6"
    abstract type Tree end
    struct Leaf <: Tree
        value::Int
    end
    struct Fork <: Tree
        left::Tree
        right::Tree
    end
    function make_tree(depth::Int)::Tree
        if depth == 0
            return Leaf(1)
        end
        return Fork(make_tree(depth - 1), make_tree(depth - 1))
    end
    function add_values(tree::Leaf)::Int
        return tree.value
    end
    function add_values(tree::Fork)::Int
        return add_values(tree.left) + add_values(tree.right)
    end
    function find_size(text::String)
        return ccall((:strlen, STEP_LIBC), Int, (Ptr{UInt8},), text)
    end
    function count_down(number::Int)::Int
        if number == 0
            return 0
        end
        return 1 + count_down(number - 1)
    end
    function check_number(number::Int)
        if rem(number, 3) == 0
            error("three")
        end
        return number
    end
    function run_steps(text::String)
        sum = 0
        for round in 1:3
            sum = sum + add_values(make_tree(4)) + find_size("some words") + count_down(5)
            numbers = Int[]
            for number in 1:40
                push!(numbers, number * round)
            end
            if make_number_text(sum) != "0"
                sum = sum + length(numbers)
            end
            bytes = [UInt8(1), UInt8(2), UInt8(3)]
            sum = sum + Int(popfirst!(bytes)) + ncodeunits("\$sum of \$(length(bytes))")
        end
        return make_number_text(sum)
    end
    function run_steps_with_throw(text::String)
        sum = 0
        for round in 1:3
            try
                sum = sum + check_number(round)
            catch
                sum = sum + 100
            end
        end
        return make_number_text(sum)
    end
    function run_deep_steps(text::String)
        return make_number_text(count_down(1100))
    end
    function add_listed(numbers...)::Int
        sum = count_down(3)
        for index in 1:length(numbers)
            sum = sum + numbers[index]::Int
        end
        return sum
    end
    function open_value(value)::Any
        return value
    end
    function call_listed(call)::Int
        return 1 + call(1)::Int + call(1, 2, 3)::Int + call(1, 2, 3, 4, 5, 6)::Int
    end
    function run_steps_with_list(text::String)
        return make_number_text(call_listed(open_value(add_listed)))
    end
    function add_in_turns(numbers::Vector{Int}, step::Int)::Int
        for round in 1:3
            push!(numbers, step * count_down(round))
            yield()
        end
        return length(numbers)
    end
    function run_steps_with_tasks(text::String)
        numbers = Int[]
        first = @async return add_in_turns(numbers, 1)
        second = @async return add_in_turns(numbers, 10)
        sleep(0.001)
        failed = @async return check_number(3)
        sum = fetch(first)::Int + fetch(second)::Int
        try
            wait(failed)
        catch
            sum = sum + 100
        end
        last = @async return add_in_turns(numbers, 100)
        wait(last)
        for number in numbers
            sum = sum + number
        end
        return make_number_text(sum)
    end
    """

const REPORT_PROGRAM = """
    const REPORT_LIBC = "libc.so.6"
    function find_word(text::String, word::String)
        for place in 1:(ncodeunits(text) - ncodeunits(word) + 1)
            index = 1
            while index <= ncodeunits(word) && codeunit(text, place + index - 1) == codeunit(word, index)
                index = index + 1
            end
            if index > ncodeunits(word)
                return place
            end
        end
        return 0
    end
    function count_words(text::String)
        count = 0
        for word in ["dog", "fox", "bird"]
            for round in 1:100
                if find_word(text, word) > 0
                    count = count + 1
                end
            end
        end
        return count
    end
    function make_line()
        bytes = UInt8[]
        for index in 1:2000
            push!(bytes, UInt8(97 + rem(index, 7)))
        end
        return String(copy(bytes))
    end
    function test_report()
        return count_words(make_line()) == 0
    end
    function test_sleep()
        sleep(3600)
        return count_words(make_line()) == 0
    end
    function run_many_reports()
        count = 0
        for round in 1:100
            count = count + count_words(make_line())
        end
        return count
    end
    struct Report
        count::Int
        name::String
        line::String
    end
    function make_report(depth::Int)::Report
        if depth == 0
            return Report(count_words(make_line()), "words", make_line())
        end
        report = make_report(depth - 1)
        return Report(report.count + 1, report.name, report.line)
    end
    function run_reports()
        report = make_report(1200)
        return Report(report.count, "all", report.line)
    end
    function fill_bytes(bytes::Vector{UInt8})
        for round in 1:5000
            ccall((:memset, REPORT_LIBC), Ptr{UInt8}, (Ptr{UInt8}, Int32, Int), bytes, Int32(rem(round, 100)), length(bytes))
        end
        return Int(bytes[1])
    end
    function run_fault()
        bytes = UInt8[]
        for index in 1:100000
            push!(bytes, UInt8(1))
        end
        numbers = [1, 2, 3]
        return numbers[4 + fill_bytes(bytes)]
    end
    function run_long()
        sum = 0
        while sum >= 0
            sum = sum + count_words(make_line())
        end
        return sum
    end
    function run_broken()
        return missing_function(1)
    end
    function add_counts(counts::Vector{Int})
        for round in 1:5
            push!(counts, run_reports().count)
            yield()
        end
    end
    function run_tasks()
        counts = Int[]
        first = @async add_counts(counts)
        second = @async add_counts(counts)
        wait(first)
        wait(second)
        return length(counts)
    end
    """

# `make_large` takes one value of many bytes, and `make_pairs` takes many small ones. A round of `run_rounds` takes most of its bytes in `make_line`.
const MEMORY_PROGRAM = """
    abstract type Tree end
    struct Leaf <: Tree
        value::Int
    end
    struct Fork <: Tree
        left::Tree
        right::Tree
    end
    function make_tree(depth::Int)::Tree
        if depth == 0
            return Leaf(1)
        end
        return Fork(make_tree(depth - 1), make_tree(depth - 1))
    end
    function make_line(size::Int)
        bytes = UInt8[]
        for index in 1:size
            push!(bytes, UInt8(97 + rem(index, 7)))
        end
        return String(copy(bytes))
    end
    function run_rounds(count::Int)
        sum = 0
        for round in 1:count
            sum = sum + ncodeunits(make_line(1000))
            if make_tree(4) isa Fork
                sum = sum + 1
            end
        end
        return sum
    end
    function test_few_values()
        return run_rounds(3) == 3003
    end
    function test_many_values()
        return run_rounds(20000) == 20020000
    end
    function test_no_value()
        return 1 + 1 == 2
    end
    function run_fault()
        numbers = [run_rounds(100)]
        return numbers[2]
    end
    function run_long()
        sum = 0
        while sum >= 0
            sum = sum + run_rounds(10)
        end
        return sum
    end
    function run_tasks()
        first = @async return run_rounds(200)
        second = @async return run_rounds(400)
        return fetch(first)::Int + fetch(second)::Int
    end
    function run_arenas(count::Int)
        size = 0
        for round in 1:count
            text = run_in_arena(() -> make_line(1000))
            pages = run_in_arena(() -> make_line(40000))
            size = size + ncodeunits(text) + ncodeunits(pages)
        end
        return size
    end
    function test_few_arenas()
        return run_arenas(3) == 123000
    end
    function test_many_arenas()
        return run_arenas(300) == 12300000
    end
    """

@testset "the calls of a sample, the profile of a function" begin
    @testset "after each instruction, the list has the calls that wait" begin
        mktempdir() do folder
            path, report = build_step_process(folder), joinpath(folder, "report")
            program = compile_program(STEP_PROGRAM)
            for (name, result, unknown) in (("run_steps", "239", 0), ("run_steps_with_throw", "103", 1), ("run_deep_steps", "1100", 0), ("run_steps_with_list", "38", 9), ("run_steps_with_tasks", "778", 1))
                rm(report; force = true)
                @test withenv(() -> only(run_calls(program, [(name, "")]; runtime_path = path)).text, "STEP_REPORT" => report) == result
                counts = read_step_report(report)
                @test counts.wrong == 0
                # A throw has one stop without a list, between the change of the stack pointer and the jump to the handler.
                # Each call of a value with `...` has three stops without a list, behind the call in `call_list_entry`.
                @test counts.unknown == unknown
                @test counts.right > 0.7 * counts.stop_count
                @test counts.right + counts.unknown + counts.outside == counts.stop_count
            end
        end
    end

    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            send("set", "main"; input = REPORT_PROGRAM)
            profile(arguments...; options...) = last(send("profile", "main", arguments...; options...))
            read_numbers(answer, name) = [parse(Int, found[1]) for found in eachmatch(Regex("\"$name\": (\\d+)"), answer)]
            @testset "a function that does almost all work is the first one" begin
                # The 1,000 samples end the profile. A busy machine gives less than 100 samples in a second, so 10 s are too short for them there.
                answer = profile("test_report", "--time", "60"; limit = 90)
                @test startswith(answer, "{\"program\": 2, \"function\": \"test_report()\", \"runs\": ")
                @test only(read_numbers(answer, "runs")) > 10
                @test only(read_numbers(answer, "samples")) >= 1000
                @test only(read_numbers(answer, "unknown")) <= 1
                @test only(read_numbers(answer, "code")) > 80
                @test contains(answer, "\"methods\": [{\"method\": \"find_word(String, String)\", \"own\": ")
                @test first(read_numbers(answer, "own")) > 80
                @test contains(answer, r"\"calls\": \[{\"share\": \d+, \"calls\": \[{\"method\": \"find_word\(String, String\)\"}, " *
                                       r"{\"method\": \"count_words\(String\)\", \"expression\": \"find_word\(text, word\)\"}, " *
                                       r"{\"method\": \"test_report\(\)\", \"expression\": \"count_words\(make_line\(\)\)\"}\]}")
                @test !contains(answer, "\"end\"")
                @test ncodeunits(answer) < 4096
            end
            @testset "the time in a C function counts for its caller, and the answer names the end of a run" begin
                answer = profile("run_fault", "--time", "1")
                @test contains(answer, "\"end\": {\"outcome\": \"stopped\", \"exception\": \"BoundsError\", \"reason\": \"the index ")
                @test only(read_numbers(answer, "c_functions")) > 50
                @test contains(answer, "\"methods\": [{\"method\": \"fill_bytes(Vector{UInt8})\", ")
                answer = profile("run_long", "--time", "1")
                @test contains(answer, "\"runs\": 1, \"end\": {\"outcome\": \"time_over\"}, ")
                @test contains(answer, "{\"method\": \"find_word(String, String)\", ")
            end
            @testset "a method that calls itself is in a list one time, and the list of a task ends at the function of the task" begin
                answer = profile("run_tasks()", "--all", "--time", "1")
                @test only(read_numbers(answer, "unknown")) <= 1
                for method in ("make_report(Int)", "add_counts(Vector{Int})")
                    @test contains(answer, r"{\"method\": \"" * method * r"\", \"own\": \d+, \"with_calls\": (9\d|100)}")
                end
                for number in 1:2
                    @test contains(answer, "{\"method\": \"count_words(String)\", \"expression\": \"find_word(text, word)\"}, " *
                                           "{\"method\": \"make_report(Int)\", \"expression\": \"count_words(make_line())\"}, " *
                                           "{\"method\": \"run_reports()\", \"expression\": \"make_report(1200)\"}, " *
                                           "{\"method\": \"add_counts(Vector{Int})\", \"expression\": \"run_reports()\"}, " *
                                           "{\"method\": \"closure $number of run_tasks()()\", \"expression\": \"add_counts(counts)\"}]}")
                end
            end
            @testset "a test has the clock of a test, so it does not wait for its sleep" begin
                answer = profile("test_sleep", "--time", "1")
                @test only(read_numbers(answer, "runs")) > 1
                @test !contains(answer, "\"end\"")
            end
            @testset "the time of the profile ends in the last run, and the answer gives the function no end" begin
                # A run needs about 50 ms, so the last one hardly ever ends in the rest of the second.
                answer = profile("run_many_reports", "--time", "1")
                @test only(read_numbers(answer, "runs")) > 1
                @test !contains(answer, "\"end\"")
            end
            send("branch", "memory", "main")
            send("set", "memory"; input = MEMORY_PROGRAM)
            profile_memory(name, options...) = last(send("profile", "memory", name, "--memory", options...))
            @testset "a profile of the memory counts the bytes of the values, and gives the same answer again" begin
                few, many = profile_memory("test_few_values"), profile_memory("test_many_values")
                for (name, answer) in (("test_few_values", few), ("test_many_values", many))
                    @test profile_memory(name) == answer
                    @test only(read_numbers(answer, "unknown")) == 0
                    @test contains(answer, "\"methods\": [{\"method\": \"make_line(Int)\", \"own\": ")
                    @test contains(answer, "[{\"method\": \"make_line(Int)\", \"expression\": \"push!(bytes, UInt8(97 + index % 7))\"}, " *
                                           "{\"method\": \"run_rounds(Int)\", \"expression\": \"make_line(1000)\"}, {\"method\": \"$name()\", ")
                end
                # In the short run, each value is a sample. So its shares are exact, and the other run must have the same ones with 1,000 samples.
                bytes = only(read_numbers(few, "taken_bytes"))
                @test bytes > 3 * 1000
                @test only(read_numbers(many, "taken_bytes")) * 3 == bytes * 20000
                @test 1000 <= only(read_numbers(many, "samples")) < 3000
                @test maximum(abs.(read_numbers(few, "own") .- read_numbers(many, "own"))) <= 3
                @test contains(profile_memory("test_no_value"), "\"samples\": 0, \"taken_bytes\": 0, \"unknown\": 0, \"methods\": [], \"calls\": []}")
            end
            @testset "a profile of the memory counts the values of the arenas, and the copies of their results" begin
                few, many = profile_memory("test_few_arenas"), profile_memory("test_many_arenas")
                for answer in (few, many)
                    @test only(read_numbers(answer, "unknown")) == 0
                    @test contains(answer, "\"methods\": [{\"method\": \"make_line(Int)\", \"own\": ")
                end
                bytes = only(read_numbers(few, "taken_bytes"))
                @test bytes > 3 * 41000
                @test only(read_numbers(many, "taken_bytes")) == bytes * 100
                @test maximum(abs.(read_numbers(few, "own") .- read_numbers(many, "own"))) <= 3
            end
            @testset "a profile of the memory has the values of a run with another end, and of each task" begin
                answer = profile_memory("run_fault")
                @test contains(answer, "\"end\": {\"outcome\": \"stopped\", \"exception\": \"BoundsError\", ")
                @test contains(answer, "\"methods\": [{\"method\": \"make_line(Int)\", ")
                answer = profile_memory("run_long", "--time", "1")
                @test contains(answer, "\"end\": {\"outcome\": \"time_over\"}, \"samples\": ")
                @test contains(answer, "\"methods\": [{\"method\": \"make_line(Int)\", ")
                answer = profile_memory("run_tasks", "--all")
                @test only(read_numbers(answer, "unknown")) == 0
                shares = [parse(Int, only(match(Regex("{\"method\": \"closure $number of run_tasks\\(\\)\\(\\)\", \"own\": \\d+, \"with_calls\": (\\d+)}"), answer).captures)) for number in 1:2]
                @test shares == [33, 67]
            end
            @testset "a profile names the end of a run whose process a C function ends" begin
                for status in (0, 100)
                    code = "const EXIT_LIBC = \"libc.so.6\"\nfunction run_c_exit()\n    return ccall((:exit, EXIT_LIBC), Int32, (Int32,), Int32($status))\nend\n"
                    send("set", "memory"; input = code)
                    end_text = "\"end\": {\"outcome\": \"stopped\", \"reason\": \"a C function ended the process of the run with the status $status\"}"
                    @test contains(profile_memory("run_c_exit"), end_text)
                    @test status != 0 || contains(last(send("profile", "memory", "run_c_exit", "--time", "1")), end_text)
                end
            end
            @testset "a wrong request" begin
                @test profile("find_word") == "{\"error\": \"the branch main has no function find_word() without arguments\"}\n"
                @test profile("find_word(String, String)") == "{\"error\": \"the branch main has no function find_word(String, String) without arguments\"}\n"
                @test profile("run_broken") == "{\"error\": \"run_broken() has an error\"}\n"
                for options in (("--time",), ("--time", "0"), ("--many",), ("--memory", "--many"), ())
                    @test startswith(last(send("profile", "main", (isempty(options) ? () : ("test_report", options...))...)), "usage:")
                end
            end
        end
    end
end
