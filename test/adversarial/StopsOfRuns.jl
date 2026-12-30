# A stop ends the run of one test, or a request, and nothing else.
#
# The cases share one server, and each one has the branches of its commands for itself.

load_helpers("CaseServer", "NewServerUse")

# EndInIndex
#
# An `end` in the index of a value that has no last index stops the run of this test, and not the compiler. The other tests of the branch have their results.

@testset "a method with type parameters that reads the last element stops the run for a struct, and the other tests have their results" begin
    program = """
        struct Point
            place::Int
        end

        function get_last(values::T) where {T}
            return values[end]
        end

        function test_array()
            return get_last([1, 2]) == 2
        end

        function test_point()
            try
                get_last(Point(1))
            catch exception
                return exception isa MethodError
            end
            return false
        end
        """
    with_case("EndInIndex") do send, _
        _, answer = send("set", "main"; input = program)
        @test !contains(answer, "a fault in the server")
        # Julia throws the `MethodError` of `lastindex(::Point)`.
        code, answer = send("test", "main")
        @test (code, contains(answer, "\"passed\": 2")) == (0, true)
    end
end

# EndOfOwnList
#
# In a program of a store, an `end` in an index of an own list calls the own method of `lastindex`. The names of such a program have numbers, and a program from a
# text without a store has plain names, so this test needs a server.

@testset "an end in an index calls the own lastindex of a program in a store" begin
    list = """
        struct Steps <: AbstractVector{Int}
            last::Int
        end

        function Base.getindex(items::Steps, place::Int)
            return place * 10
        end

        function Base.lastindex(items::Steps)
            return items.last
        end

        function open_it(value)::Any
            return value
        end
        """
    with_case("EndOfOwnList") do send, _
        code, _ = send("set", "main"; input = list)
        @test code == 0
        for (name, value) in ("known" => "Steps(3)[end]", "before the last" => "Steps(3)[end - 1] + 10", "open" => "open_it(Steps(3))[end]", "by its name" => "Steps(3)[lastindex(Steps(3))]")
            @testset "$name" begin
                branch = replace(name, " " => "-")
                send("branch", branch, "main")
                send("set", branch, "--all"; input = "function test_last()\n    return $value == 30\nend\n")
                _, answer = send("test", branch)
                @test contains(answer, "\"passed\": 1")
            end
        end
    end
end

# StopInIndexWithEnd
#
# A stop inside an index with `end` in the exact code of a method with type parameters stops the run. The check goes on, and the edit is kept.

@testset "a value that no method can give inside an index with `end` stops the run and not the check" begin
    program = """
        function get_from_end(value::T) where {T}
            return [1, 2, 3][end - length(value)]
        end

        function test_array()
            return get_from_end([5]) == 2
        end

        function test_symbol()
            try
                get_from_end(:dark)
            catch exception
                return exception isa MethodError
            end
            return false
        end
        """
    with_case("StopInIndexWithEnd") do send, _
        # The program is right, also in stock Julia, so the store takes it.
        code, answer = send("set", "main"; input = program)
        @test (code, contains(answer, "a fault in the server")) == (0, false)
        code, answer = send("test", "main")
        @test (code, contains(answer, "\"passed\": 2")) == (0, true)
    end
end

# StopWithAWrongException
#
# An exact code throws a `MethodError` only where stock Julia has no method. Where stock Julia gives a value or throws another exception, the program gives the same,
# or a stop that no `catch` takes.

@testset "an exact code throws a MethodError only where stock Julia has no method" begin
    # `is_missing` is true when the operation threw a `MethodError`. In Julia, two symbols have an order, `fetch` gives each other value itself, and a sum of a
    # `Money` and a number throws an `ErrorException`. Where the language does not have the operation, a stop that no `catch` takes is right too.
    program = """
        struct Point
            place::Int
        end

        struct Money <: Number
            cents::Int
        end

        function compare(first::T, second::T) where {T}
            try
                is_less = isless(first, second)
            catch exception
                return exception isa MethodError
            end
            return false
        end

        function fetch_value(value::T) where {T}
            try
                fetched = fetch(value)
            catch exception
                return exception isa MethodError
            end
            return false
        end

        function add_one(value::T) where {T}
            try
                total = value + 1
            catch exception
                return exception isa MethodError
            end
            return false
        end

        function double(value::Int)
            return 2 * value
        end

        # Julia throws a `TypeError` for a value of an `invoke` that has not the written type.
        function double_wrong(value::T) where {T}
            try
                doubled = invoke(double, Tuple{Int}, value)
            catch exception
                return exception isa TypeError
            end
            return false
        end

        function test_invoke()
            return double_wrong(2.5)
        end

        function test_symbols()
            return !compare(:b, :a)
        end

        function test_fetch()
            return !fetch_value(Point(1))
        end

        function test_money()
            return !add_one(Money(1))
        end
        """
    with_case("StopWithAWrongException") do send, _
        @test contains(last(send("set", "main"; input = program)), "\"errors\": []")
        _, answer = send("test", "main")
        for test in ("test_symbols", "test_fetch", "test_money", "test_invoke")
            @test (test, contains(answer, "\"test\": \"$test()\", \"outcome\": \"failed\"")) == (test, false)
        end
    end
end

# ValueOfWith
#
# A value of a `with` that does not fit in the exact code of a method with type parameters stops the run. The check goes on, and the edit is kept.

@testset "a value of a `with` that no method can give stops the run and not the check" begin
    program = """
        const DEPTH = ScopedValue(0)

        function run_deeper(values::T) where {T}
            return with(() -> DEPTH[], DEPTH => values[1])
        end

        function test_array()
            return run_deeper([5, 2]) == 5
        end

        function test_nothing()
            try
                run_deeper(nothing)
            catch exception
                return exception isa MethodError
            end
            return false
        end
        """
    with_case("ValueOfWith") do send, _
        # The program is right, also in stock Julia, so the store takes it.
        code, answer = send("set", "main"; input = program)
        @test (code, contains(answer, "a fault in the server")) == (0, false)
        code, answer = send("test", "main")
        @test (code, contains(answer, "\"passed\": 2")) == (0, true)
    end
end

# TimeLimitInsideSearch
#
# The time limit of a request can end the run in the middle of a search for free memory. An instance with `--no-backup` goes on with this memory, so its values must
# be whole: the next request gives the right values, and the variables of the instance stay (fault 189). The program puts new arrays between arrays that die, so each
# search moves them.

@testset "an instance without a backup keeps its values when the time limit ends a search" begin
    with_case("TimeLimitInsideSearch") do send, _
        code, answer = send("set", "main"; input = """
            mutable struct Node
                next::Any
                items::Vector{Int}
            end

            function make_chain(count::Int)
                chain = nothing
                for index in 1:count
                    chain = Node(chain, [index])
                end
                return chain
            end

            function spread_always(chain::Any)
                while true
                    node = chain
                    while node isa Node
                        for index in 1:10
                            lost = [index, index, index, index, index, index]
                            push!(lost, index)
                        end
                        node.items = copy(node.items)
                        node = node.next
                    end
                    GC.gc()
                end
            end

            function sum_chain(chain::Any)
                sum = 0
                node = chain
                while node isa Node
                    sum = sum + node.items[1]
                    node = node.next
                end
                return sum
            end
            """)
        @test code == 0 && contains(answer, "\"errors\": []")
        lost = String[]
        for name in ["first", "second"]
            @test first(send("start", "main", name, "--no-backup")) == 0
            send("evaluate", name, "chain = make_chain(20000); 0")
            for request in 1:6
                send("evaluate", name, "spread_always(chain)", "--time", "1")
                answer = last(send("evaluate", name, "sum_chain(chain)"))
                contains(answer, "\"value\": \"200010000\"") && continue
                push!(lost, "$name, request $request: $answer")
                break
            end
        end
        @test lost == String[]
    end
end

# DeepFolderOfTest
#
# The process that deletes the files of a test ends, and the files are gone, also when the test made more folders inside each other than a process can open. The
# usual limit is 1,024 open files, and `delete_tree` of `runtime/TestFolder.c` walks the folders.

@testset "the files of a test go away when it made 1,100 folders inside each other" begin
    # Each step puts the folder `top` into a new one, so no path is long.
    program = """
        function test_deep()
            call_system(:mkdir, "/tmp/giulia-test/top", 511)
            for step in 1:1100
                call_system(:mkdir, "/tmp/giulia-test/new", 511)
                call_system(:rename, "/tmp/giulia-test/top", "/tmp/giulia-test/new/a")
                call_system(:rename, "/tmp/giulia-test/new", "/tmp/giulia-test/top")
            end
            return call_system(:getmode, "/tmp/giulia-test/top/a/a") > 0
        end
        """
    # This case has a server of its own, because it starts with another `TMPDIR` and with the usual limit of a process of systemd and of a login: 1,024 open files.
    run(`prlimit --nofile=1024 --pid $(getpid())`)
    mktempdir() do folder
        mktempdir() do place
            withenv("TMPDIR" => place) do
                with_new_server(folder) do send
                    code, _ = send("set", "main"; input = program)
                    @test code == 0
                    code, answer = send("test", "main", "--all")
                    @test (code, contains(answer, "\"passed\": 1")) == (0, true)
                    @test timedwait(() -> isempty(readdir(place)), 20) == :ok
                end
            end
            # The process has a session of its own, and only this signal ends it. Its command has the folder of the store.
            run(ignorestatus(`pkill -KILL -f $folder`))
            foreach(name -> run(`rm -rf $(joinpath(place, name))`), readdir(place))
        end
    end
end

close_case_server()
