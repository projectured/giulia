# The commands `giulia profile <branch> <function> --live` and `giulia profile <instance> --live`: the values that stay alive, and what holds them.

load_helpers("NewServerUse")

# Functions that each keep one kind of value too long, and functions with other ends.
const HOLDER_PROGRAM = """
    mutable struct Row
        text::String
        number::Int
    end
    struct Table
        rows::Vector{Row}
        names::Vector{String}
    end
    mutable struct Link
        next::Union{Link, Nothing}
        text::String
    end
    abstract type Tree end
    struct Leaf <: Tree
        bytes::Vector{UInt8}
    end
    struct Fork <: Tree
        left::Tree
        right::Tree
    end
    mutable struct Log
        lines::Vector{String}
        level::Int
    end
    struct Job
        name::String
        input::Vector{Int}
    end
    mutable struct Child
        parent::Any
        data::Vector{Int}
    end
    mutable struct Parent
        children::Vector{Child}
    end
    function make_numbers(count::Int)
        numbers = Int[]
        for index in 1:count
            push!(numbers, index)
        end
        return numbers
    end
    function make_line(number::Int)
        bytes = UInt8[]
        for index in 1:50
            push!(bytes, UInt8(97 + rem(index + number, 7)))
        end
        return String(copy(bytes))
    end
    function make_waste(count::Int)
        sum = 0
        for index in 1:count
            sum = sum + ncodeunits(make_line(index))
        end
        return sum
    end
    function make_table(count::Int)
        table = Table(Row[], String[])
        for index in 1:count
            push!(table.rows, Row(make_line(index), index))
        end
        return table
    end
    function test_table()
        table = make_table(4000)
        return make_waste(1000) > 0 && length(table.rows) == 4000
    end
    const LISTED_CALLS = Any[make_listed_waste]
    function make_listed_waste(counts...)::Int
        return make_waste(counts[1]::Int)
    end
    function call_listed(call)::Int
        return 1 + call(1000, 2)::Int
    end
    function test_listed()
        table = make_table(4000)
        return call_listed(LISTED_CALLS[1]) > 0 && length(table.rows) == 4000
    end
    function test_list()
        first = Link(nothing, make_line(0))
        last = first
        for index in 1:4000
            link = Link(nothing, make_line(index))
            last.next = link
            last = link
        end
        return make_waste(1000) > 0 && first.text != ""
    end
    function make_tree(depth::Int)::Tree
        if depth == 0
            return Leaf([UInt8(1), UInt8(2), UInt8(3)])
        end
        return Fork(make_tree(depth - 1), make_tree(depth - 1))
    end
    function test_tree()
        tree = make_tree(11)
        return make_waste(1000) > 0 && tree isa Fork
    end
    struct Entry
        key::String
        value::Int
    end
    struct Cache
        chains::Vector{Vector{Entry}}
    end
    function add_entry!(cache::Cache, key::String, value::Int)
        push!(cache.chains[1 + rem(value, length(cache.chains))], Entry(key, value))
        return cache
    end
    function test_dictionary()
        cache = Cache(Vector{Entry}[])
        for index in 1:100
            push!(cache.chains, Entry[])
        end
        for index in 1:3000
            add_entry!(cache, make_line(index), index)
        end
        return make_waste(1000) > 0 && length(cache.chains) == 100
    end
    function make_names()
        names = String[]
        for index in 1:3000
            push!(names, make_line(index))
        end
        return names
    end
    const NAMES = make_names()
    function test_constant()
        return length(NAMES) == 3000 && make_waste(1000) > 0
    end
    const LOG = Log(String[], 1)
    function write_line(log::Log, number::Int)
        push!(log.lines, make_line(number))
        return length(log.lines)
    end
    function test_log()
        log = Log(String[], 2)
        for index in 1:3000
            write_line(log, index)
        end
        return make_waste(1000) > 0 && log.level == 2
    end
    function test_closure()
        names = make_names()
        find = number -> names[number]
        return make_waste(1000) > 0 && find(3) != ""
    end
    function test_task()
        input = make_numbers(40000)
        task = @async begin
            sleep(1)
            return length(input)
        end
        yield()
        make_waste(1000)
        return fetch(task)::Int == 40000
    end
    function test_tuples()
        jobs = Any[]
        for index in 1:3000
            push!(jobs, (name = make_line(index), input = [index, index]))
        end
        return make_waste(1000) > 0 && length(jobs) == 3000
    end
    function test_parents()
        parent = Parent(Child[])
        for index in 1:3000
            push!(parent.children, Child(parent, make_numbers(10)))
        end
        return make_waste(1000) > 0 && length(parent.children) == 3000
    end
    function test_arena()
        return run_in_arena() do
            table = make_table(2000)
            return make_waste(1000) > 0 && length(table.rows) == 2000
        end
    end
    function make_in_arena(table::Table)
        return run_in_arena() do
            for index in 1:2000
                push!(table.names, make_line(index))
            end
            return make_table(2000)
        end
    end
    function sum_rows(rows::Vector{Row}, depth::Int)::Int
        if depth == 0
            return make_waste(3000)
        end
        return 1 + sum_rows(rows, depth - 1)
    end
    function test_depth()
        table = make_table(2000)
        return sum_rows(table.rows, 100) > 0 && length(table.rows) == 2000
    end
    @noinline function make_bytes(count::Int)
        return Vector{UInt8}(undef, count)
    end
    function test_register()
        table = make_table(2000)
        sum = 0
        for index in 1:100
            sum = sum + length(make_bytes(100000))
        end
        return sum == 10000000 && length(table.rows) == 2000
    end
    function test_nothing()
        return 1 + 1 == 2
    end
    function run_fault()
        table = make_table(2000)
        return table.rows[make_waste(100)].number
    end
    function run_long()
        table = make_table(2000)
        sum = 0
        while length(table.rows) == 2000
            sum = sum + make_waste(10)
        end
        return sum
    end
    """

# For each function, the values that take the most bytes: their type, the way to them, and what holds the first value of the way.
const HOLDERS = [
    "table" => ("String", "Vector{Row}[…].text", "a value of test_table()"),
    "list" => ("String", "Link.next….text", "a value of test_list()"),
    "tree" => ("Vector{UInt8}", "Fork.left….left.bytes", "a value of test_tree()"),
    "dictionary" => ("String", "Vector{Vector{Entry}}[…][…].key", "a value of test_dictionary()"),
    "constant" => ("String", "Vector{String}[…]", "a value of NAMES"),
    "log" => ("String", "Log.lines[…]", "a value of test_log()"),
    "closure" => ("String", "Vector{String}[…]", "a value of test_closure()"),
    "task" => ("Vector{Int}", "Task.input", "a value of test_task()"),
    "tuples" => ("String", "Vector{Any}[…].name", "a value of test_tuples()"),
    "parents" => ("Vector{Int}", "Parent.children[…].data", "a value of test_parents()"),
    "arena" => ("String", "Vector{Row}[…].text", "a value of test_arena()"),
    # A call between them goes through the entry of a value with `...` for each count.
    "listed" => ("String", "Vector{Row}[…].text", "a value of test_listed()"),
    # A hundred calls wait with the same table. The outermost one holds it.
    "depth" => ("String", "Vector{Row}[…].text", "a value of test_depth()"),
    # The table is in a register, which the inner call does not use.
    "register" => ("String", "Vector{Row}[…].text", "a value of test_register()"),
]

@testset "the values that stay alive, and what holds them" begin
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            @test contains(last(send("set", "main"; input = HOLDER_PROGRAM)), "\"errors\": []")
            profile(name, options...) = last(send("profile", "main", name, options...))
            read_numbers(answer, name) = [parse(Int, found[1]) for found in eachmatch(Regex("\"$name\": (\\d+)"), answer)]
            "The first number with a name, of the whole answer and not of a part of it."
            read_number(answer, name) = first(read_numbers(answer, name))
            @testset "test_$name" for (name, holder) in HOLDERS
                answer = profile("test_$name", "--live")
                rows = [Tuple(found) for found in eachmatch(r"\"type\": \"([^\"]*)\", \"way\": \"([^\"]*)\", \"start\": \"([^\"]*)\"", answer)]
                @test holder in first(rows, 3)
                @test !contains(answer, "\"end\"")
                # No clock chooses the moment.
                @test profile("test_$name", "--live") == answer
                # The run takes the same values as in a profile without a search.
                @test read_number(answer, "taken_bytes") == read_number(profile("test_$name", "--memory"), "taken_bytes")
                # Each value counts one time. The groups also have the living bytes of the computed constants.
                all_rows = profile("test_$name", "--live", "--all")
                living = read_number(all_rows, "living_bytes")
                @test living > 100_000
                @test sum(read_numbers(first(split(all_rows, "\"holders\"")), "bytes")) == living
            end
            @testset "the count of the values is exact, and the moment names the calls that waited" begin
                answer = profile("test_table", "--live")
                @test contains(answer, "{\"type\": \"String\", \"count\": 4000, ")
                @test contains(answer, "{\"type\": \"Row\", \"count\": 4000, \"bytes\": $(4000 * 24), ")
                @test contains(answer, r"\"moment\": {\"taken_bytes\": \d+, \"calls\": \[{\"method\": ")
                @test contains(answer, "{\"method\": \"test_table()\", \"expression\": \"make_")
            end
            @testset "a run with another end has the values that lived before it" begin
                answer = profile("run_fault", "--live")
                @test contains(answer, "\"end\": {\"outcome\": \"stopped\", \"exception\": \"BoundsError\", ")
                @test contains(answer, "\"way\": \"Vector{Row}[…].text\", \"start\": \"a value of ")
                answer = profile("run_long", "--live", "--time", "1")
                @test contains(answer, "\"end\": {\"outcome\": \"time_over\"}, ")
                @test contains(answer, "\"way\": \"Vector{Row}[…].text\", \"start\": \"a value of ")
            end
            @testset "an instance names the variable that holds the values, and goes on" begin
                send("start", "main", "work")
                function evaluate(code)
                    answer = last(send("evaluate", "work", code))
                    @test !contains(answer, "error")
                    return answer
                end
                find_rows(answer) = [Tuple(found) for found in eachmatch(r"\"type\": \"([^\"]*)\", \"way\": \"([^\"]*)\", \"start\": \"([^\"]*)\"", answer)]
                @test contains(last(send("profile", "work", "--live")), "\"living_bytes\": 0, \"types\": [], \"holders\": []}")
                evaluate("table = make_table(2000)")
                evaluate("rows = table.rows; first = Link(nothing, make_line(0)); size = 5")
                evaluate("value = Log([make_line(1), make_line(2)], 3); name = :work")
                answer = last(send("profile", "work", "--live", "--all"))
                rows = find_rows(answer)
                # Two variables hold the rows, each at its first step, so they belong to the variable that came first.
                @test first(rows) == ("String", "table.rows[…].text", "the variable table")
                @test ("Vector{String}", "table.names", "the variable table") in rows
                @test ("String", "first.text", "the variable first") in rows
                @test ("String", "value.lines[…]", "the variable value") in rows
                @test sum(read_numbers(first(split(answer, "\"holders\"")), "bytes")) == read_number(answer, "living_bytes") > 100_000
                @test last(send("profile", "work", "--live", "--all")) == answer
                @test contains(evaluate("length(table.rows)"), "2000")
                # Without the table, its rows live as long as `rows` has them.
                send("forget", "work", "table")
                @test first(find_rows(last(send("profile", "work", "--live")))) == ("String", "rows[…].text", "the variable rows")
                send("forget", "work", "rows")
                @test read_number(last(send("profile", "work", "--live")), "living_bytes") < 2000
                # A block of `run_in_arena` made the values of both variables: the texts that it wrote into an older table, and its result.
                evaluate("older = Table(Row[], String[])\nmade = make_in_arena(older)")
                answer = last(send("profile", "work", "--live", "--all"))
                @test ("String", "older.names[…]", "the variable older") in find_rows(answer)
                @test ("String", "made.rows[…].text", "the variable made") in find_rows(answer)
                @test count("\"type\": \"String\", \"count\": 4003, ", answer) == 1
                @test sum(read_numbers(first(split(answer, "\"holders\"")), "bytes")) == read_number(answer, "living_bytes") > 200_000
                @test last(send("profile", "work", "--live", "--all")) == answer
                @test contains(evaluate("(length(older.names), length(made.rows))"), "(2000, 2000)")
                @test contains(last(send("profile", "nobody", "--live")), "{\"error\": \"there is no instance nobody\"}")
                send("stop", "work")
            end
            @testset "a function without a value, and a wrong request" begin
                @test contains(profile("test_nothing", "--live"), "\"taken_bytes\": 0, \"living_bytes\": ")
                for options in (("--live", "--memory"), ("--memory", "--live"), ("--live", "--many"))
                    @test startswith(profile("test_nothing", options...), "usage:")
                end
            end
        end
    end
end
