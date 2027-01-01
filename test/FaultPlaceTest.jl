# `giulia explain-fault`: the names of the calls that waited when an executable ended with a fault. A test of the same call gives the names to compare with.

load_helpers("CallTableUse", "ExecutableComparison", "InstanceUse")

const FAULT_PLACES = """
    const LIBC = "libc.so.6"
    const ABSENT_LIBRARY = "libabsent-for-a-test.so.0"
    const LIMITS = [3, 4, 5]
    const LAST_LIMIT = read_deep(LIMITS, 1)
    const READERS = Any[read_listed]
    struct NoLabel <: Exception
        index::Int
    end
    mutable struct Part
        value::Int
        next::Any
    end
    @noinline function read_item(items::Vector{Int}, index::Int)::Int
        return items[index]
    end
    @noinline function read_listed(indices...)::Int
        return read_item([1, 2, 3], length(indices)) + 1
    end
    @noinline function call_listed(call)::Int
        value = call(1, 2, 3, 4, 5)::Int
        return value + 1
    end
    @noinline function read_deep(items::Vector{Int}, depth::Int)::Int
        if depth == 0
            return read_item(items, 10)
        end
        value = read_deep(items, depth - 1)
        return value + 1 + read_item(items, 1)
    end
    function read_small(items::Vector{Int}, index::Int)::Int
        return items[index] + 1
    end
    @noinline function add_all(get_part::Function, indices::Vector{Int})::Int
        total = 0
        for index in indices
            total = total + get_part(index)::Int
        end
        return total
    end
    @noinline function fill_stack(number::Int)::Int
        value = fill_stack(number + 1)
        return value + number * fill_stack(value)
    end
    @noinline function fill_wide_stack(a::Int, b::Int, c::Int, d::Int, e::Int, f::Int, g::Int, h::Int, i::Int, j::Int)::Int
        value = fill_wide_stack(b, c, d, e, f, g, h, i, j, a + 1)
        return value + a * fill_wide_stack(value, a, b, c, d, e, f, g, h, i)
    end
    @noinline function note_end(items::Vector{Int})
        push!(items, length(items))
        return nothing
    end
    @noinline function read_with_finally(items::Vector{Int}, depth::Int)::Int
        try
            return read_deep(items, depth)
        finally
            note_end(items)
        end
    end
    @noinline function read_with_rethrow(items::Vector{Int})::Int
        try
            return read_deep(items, 2)
        catch
            note_end(items)
            rethrow()
        end
    end
    @noinline function read_in_task(items::Vector{Int})::Int
        task = @async read_with_finally(items, 3)
        return fetch(task)::Int
    end
    @noinline function wait_in_task(condition::Base.Condition)::Int
        wait(condition)
        return 1
    end
    @noinline function wait_forever(condition::Base.Condition)::Int
        task = @async wait_in_task(condition)
        return fetch(task)::Int
    end
    function measure(value::Int)::Int
        return value
    end
    function measure(value::Part)::Int
        error("no measure")
    end
    @noinline function keep_large_frame(items::Vector{Int}, a::Int, b::Int, c::Int, d::Int, e::Int, f::Int, g::Int, h::Int)::Int
        first = read_deep(items, a - 1) + a * b
        return first + a + b * c + d * e + f * g + h + read_item(items, first + h * g)
    end
    @noinline function read_checked(items::Vector{Int}, index::Int)::Int
        requires(index <= 3)
        return read_item(items, index)
    end
    @noinline function ask_parent()::Int
        return Int(ccall((:getppid, LIBC), Int32, ()))
    end
    @noinline function run_quiet(work::Function)::Int
        declares(!outside_effect)
        return work()::Int + 1
    end
    @noinline function read_number(text::String)::Int
        return parse(Int, text) + 1
    end
    @noinline function call_library(value::Int)::Int
        return Int(ccall((:absent_function, ABSENT_LIBRARY), Int32, (Int32,), Int32(value))) + 1
    end
    @noinline function write_item(items::Vector{Int}, value::Int)::Int
        items[2] = value
        return value + items[1]
    end
    function run_kind(kind::String)::Int
        items = [1, 2, 3]
        if kind == "deep"
            return read_deep(items, 3)
        elseif kind == "copy"
            return read_small(items, length(kind) + 1)
        elseif kind == "closure"
            return add_all(index -> read_item(items, index), [1, 2, 30])
        elseif kind == "throw"
            throw(NoLabel(3))
        elseif kind == "error"
            error("the disk is too large")
        elseif kind == "division"
            return div(3, length(items) - 3)
        elseif kind == "finally"
            return read_with_finally(items, 2)
        elseif kind == "rethrow"
            return read_with_rethrow(items)
        elseif kind == "after"
            try
                items[1] = read_deep(items, 1)
            catch
                note_end(items)
            end
            return read_with_finally(items, 0)
        elseif kind == "task"
            return read_in_task(items)
        elseif kind == "wait"
            return wait_forever(Base.Condition())
        elseif kind == "open"
            part = Part(1, 2)
            part.next = part
            return measure(part.next)::Int
        elseif kind == "frame"
            return keep_large_frame(items, 1, 2, 3, 4, 5, 6, 7, 8)
        elseif kind == "condition"
            return read_checked(items, 4)
        elseif kind == "declaration"
            return run_quiet(ask_parent)
        elseif kind == "parse"
            return read_number("3x")
        elseif kind == "library"
            return call_library(3)
        elseif kind == "constant"
            return LAST_LIMIT + 1
        elseif kind == "write"
            return write_item(LIMITS, length(kind))
        elseif kind == "listed"
            return call_listed(READERS[1])
        elseif kind == "grow"
            note_end(LIMITS)
        elseif kind == "long"
            return read_deep(items, 60)
        elseif kind == "stack"
            return fill_stack(1)
        elseif kind == "wide"
            return fill_wide_stack(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
        end
        return 0
    end
    function main(arguments::Vector{String})::Int
        value = run_kind(arguments[1])
        return value + length(arguments) - 1    # a call at the end would be a jump, so `main` would not wait
    end
    """
const EXACT_KINDS = ["deep", "copy", "closure", "throw", "error", "division", "finally", "after", "task", "open", "frame", "condition", "parse", "library", "constant", "write", "grow", "listed"]
const FAULT_KINDS = [EXACT_KINDS; "rethrow"; "wait"; "long"; "stack"; "wide"]

"The calls of an entry as texts, the innermost one first, without the function that called `run_kind`."
list_fault_calls(entry) = ["$(call["method"]): $(get(call, "expression", ""))" for call in entry["calls"] if !startswith(call["method"], "test_") && !startswith(call["method"], "main(")]

@testset "the place of a fault in an executable" begin
    tests = join("function test_$kind()\n    declares(outside_effect)\n    return run_kind(\"$kind\") == 0\nend\n" for kind in FAULT_KINDS)
    mktempdir() do folder
        with_new_server(folder) do send
            @test ask_json(send, "set", "main"; input = FAULT_PLACES * tests)["errors"] == []
            problems = Dict(problem["test"] => problem for problem in ask_json(send, "test", "main", "--all")["problems"])
            function build(name, options...)
                path = joinpath(folder, name)
                @test first(send("build", "main", "main(Vector{String})", path, options...)) == 0
                return path
            end
            function explain(path, kind)
                code, output, errors = run_executable(path, kind)
                @test (code, output) == (1, "")
                return ask_json(send, "explain-fault", path; input = errors)
            end
            path = build("native")
            @testset "the names are those of a test with the same call: $kind" for kind in EXACT_KINDS
                answer = explain(path, kind)
                @test answer["code"] == 0 && answer["program"] == 2 && !haskey(answer, "unknown_calls_after") && !haskey(answer, "more_calls")
                @test list_fault_calls(answer) == list_fault_calls(problems["test_$kind()"]) != []
                @test last(answer["calls"])["method"] == "main(Vector{String})" || kind == "task"
            end
            @testset "a broken declaration has its calls, which a test does not give" begin
                @test list_fault_calls(explain(path, "declaration")) == ["ask_parent(): ccall((:getppid, LIBC), Int32, ())", "run_quiet(Function): work()", "run_kind(String): run_quiet(ask_parent)"]
            end
            @testset "the sizes of the frames are those of the tables in the store" begin
                count, faults = compare_frame_sizes(path, folder)
                @test count > 10_000 && faults == []
                # The program has a function with one size, a small function behind another one, and a function that pushes arguments.
                blocks = read_frame_sizes(path)
                has_kind(is_kind) = any(block -> is_kind(block.sizes), blocks)
                @test has_kind(sizes -> length(sizes) == 1) && has_kind(sizes -> any(row -> row.starts && row.size == 2, sizes[2:end]))
                @test has_kind(sizes -> any(index -> !sizes[index].starts && sizes[index].size == sizes[index-1].size + 1, 2:length(sizes)))
            end
            @testset "a `finally` keeps the calls of the first throw, and a `catch` that throws again keeps its place" begin
                expected = list_fault_calls(problems["test_rethrow()"])
                answer = explain(path, "rethrow")
                known = answer["unknown_calls_after"]
                found = list_fault_calls(answer)
                @test found[1:known] == expected[1:known] && known >= 1
                @test found[known+1] == "read_with_rethrow(Vector{Int}): rethrow()"
                @test found[known+2:end] == expected[end-length(found)+known+2:end]
            end
            @testset "each task that waits has its calls" begin
                answer = explain(path, "wait")
                @test list_fault_calls.(answer["tasks"]) == list_fault_calls.(problems["test_wait()"]["tasks"])
            end
            @testset "a long list has its first and its last calls" begin
                for kind in ("long", "stack", "wide")
                    answer = explain(path, kind)
                    expected = list_fault_calls(problems["test_$kind()"])
                    found = list_fault_calls(answer)
                    @test found[1:14] == expected[1:14] && found[end-3:end] == expected[end-3:end] && last(answer["calls"])["method"] == "main(Vector{String})"
                    @test kind != "long" ? answer["more_calls"] > 10_000 : 40 <= answer["more_calls"] <= 45
                end
            end
            @testset "the names come from a small file, and from one for each processor and each safety level" for options in (["--small"], ["--processor", "x86-64"], ["--safety", "1"], ["--safety", "0"])
                other = build("other", options...)
                for kind in ("deep", "finally")
                    @test list_fault_calls(explain(other, kind)) == list_fault_calls(problems["test_$kind()"])
                end
            end
            @testset "a file with other code gets no names" begin
                errors = last(run_executable(path, "deep"))
                refuse(file, input) = (code, answer) = send("explain-fault", file; input)
                @test refuse(path, "no line\n")[1] == 1 && contains(refuse(path, "no line\n")[2], "the input is the output of a run")
                @test contains(refuse(joinpath(folder, "absent"), errors)[2], "can not read ")
                @test contains(refuse(joinpath(folder, "store.sqlite"), errors)[2], " is no file of `giulia build`")
                @test contains(refuse(path, replace(errors, "program 2" => "program 3"))[2], " is made from program 2, and the input from program 3")
                @test ask_json(send, "set", "main"; input = replace(FAULT_PLACES, "value + 1 + read_item" => "value + 2 + read_item"))["errors"] == []
                # The names are still those of the program of the file.
                @test list_fault_calls(explain(path, "deep")) == list_fault_calls(problems["test_deep()"])
                mktempdir() do other_folder
                    with_new_server(other_folder) do send_other
                        @test ask_json(send_other, "set", "main"; input = replace(FAULT_PLACES, "value + 1 + read_item" => "value + 2 + read_item"))["errors"] == []
                        code, answer = send_other("explain-fault", path; input = errors)
                        @test code == 1 && contains(answer, " is not the one of this store")
                    end
                end
            end
        end
    end
end
