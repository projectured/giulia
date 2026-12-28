# The near rows of the run process (`runtime/Machine.c`): a call, a property and a field that a run finds a second time come from a small table that knows only numbers. So these tests ask
# each question three times before and after each change of a program in the same process, and ask for more rows than the small table has places.

load_helpers("CallComparison", "InstanceUse", "LanguageRun", "NewServerUse")

const NEAR_PROGRAM = """
    abstract type Shape end
    mutable struct Box <: Shape
        size::Int
        width::Int
    end
    function describe(value::Any)
        return 1
    end
    function describe(shape::Shape)
        return 2
    end
    function join_two(first::Any, second::Any)
        return 1
    end
    function join_two(first::Shape, second::Any)
        return 2
    end
    function join_three(first::Any, second::Any, third::Any)
        return 1
    end
    function join_three(first::Any, second::Any, third::Shape)
        return 2
    end
    function ask_one(thing::Any, name::Symbol)
        thing.width = thing.width + 1
        return string(describe(thing), " ", join_two(thing, 1), " ", join_three(1, "a", thing), " ", thing.size, " ", getproperty(thing, name), " ", getfield(thing, name))
    end
    function ask_often(thing::Any)
        found = ""
        for index in 1:3
            found = string(found, ask_one(thing, :size), ", ")
        end
        return found
    end
    """

"The text that `ask_often` gives when each of its three rounds gives `answer`."
expect_often(answer) = repr("$answer, "^3)

@testset "a row that a process used often ends with the program that gave it" begin
    mktempdir() do folder
        with_new_server(folder) do send
            function change!(arguments...; input = "")
                @test first(send(arguments...; input)) == 0
                return ask_json(send, "update", "a")["code"]
            end
            ask(code = "ask_often(box)") = get(ask_json(send, "evaluate", "a", code), "value", "no value")
            @test first(send("set", "main"; input = NEAR_PROGRAM)) == 0
            @test first(send("branch", "side", "main")) == 0
            ask_json(send, "start", "main", "a")
            @test ask("box = Box(5, 6)\nbox.size") == "5"
            @test ask() == expect_often("2 2 2 5 5 5")

            # New methods win for the same types.
            methods = "function describe(box::Box)\n    return 3\nend\nfunction join_two(first::Box, second::Int)\n    return 3\nend\nfunction join_three(first::Any, second::Any, third::Box)\n    return 3\nend\n"
            @test change!("set", "main"; input = methods) == 0
            @test ask() == expect_often("3 3 3 5 5 5")
            for name in ("describe(Box)", "join_two(Box, Int)", "join_three(Any, Any, Box)")
                @test change!("delete", "main", name) == 0
            end
            @test ask() == expect_often("2 2 2 5 5 5")

            # A merge brings a method.
            @test first(send("set", "side"; input = "function describe(box::Box)\n    return 4\nend\n")) == 0
            @test change!("merge", "side", "main") == 0
            @test ask() == expect_often("4 2 2 5 5 5")

            # The struct has another supertype.
            @test change!("set", "main"; input = "mutable struct Box\n    size::Int\n    width::Int\nend\n") == 0
            @test ask() == expect_often("4 1 1 5 5 5")

            # The struct gets its own method for a property, and loses it.
            property = "function Base.getproperty(box::Box, name::Symbol)\n    if name === :size\n        return 50\n    end\n    return getfield(box, name)\nend\n"
            @test change!("set", "main"; input = property) == 0
            @test ask() == expect_often("4 1 1 50 50 5")
            @test change!("delete", "main", "getproperty(Box, Symbol)") == 0
            @test ask() == expect_often("4 1 1 5 5 5")

            # The fields have other places, so the instance needs a new value.
            @test ask_json(send, "forget", "a", "box")["code"] == 0
            @test change!("set", "main"; input = "mutable struct Box\n    label::String\n    width::Int\n    size::Int\nend\n") == 0
            @test ask("box = Box(\"a\", 6, 7)\nbox.size") == "7"
            @test ask() == expect_often("4 1 1 7 7 7")
        end
    end
end

const KIND_COUNT = 12
const MANY_ROWS_PROGRAM = """
    abstract type Low end
    abstract type High end
    $(join("struct Kind$index <: $(isodd(index) ? "Low" : "High")\n    number::Int\nend\n" for index in 1:KIND_COUNT))
    function weigh(first::Any, second::Any, third::Any)
        return third.number
    end
    function weigh(first::Low, second::Any, third::Any)
        return 100 + first.number
    end
    function weigh(first::Low, second::High, third::Any)
        return 200 + second.number
    end
    function weigh(first::Low, second::High, third::Kind3)
        return 300 + third.number
    end
    function weigh_all(rounds::Int)
        kinds = Any[$(join(("Kind$index($index)" for index in 1:KIND_COUNT), ", "))]
        sum = 0
        for round in 1:rounds
            for first in kinds
                for second in kinds
                    for third in kinds
                        sum = rem(31 * sum + weigh(first, second, third), 1000003)
                    end
                end
            end
        end
        return sum
    end
    function name_kind(value::Any)
        return "a value"
    end
    function name_kind(::Type{Int})
        return "Int"
    end
    function name_kind(::Type{Kind1})
        return "Kind1"
    end
    function name_kind(value::Any, kind::Any)
        return "two values"
    end
    function name_kind(value::Low, ::Type{Int})
        return "low and Int"
    end
    function name_kind(value::Low, ::Val{:dark})
        return "low and dark"
    end
    function name_all(rounds::Int)
        found = ""
        for round in 1:rounds
            for value in Any[Int, Kind1, String, 1, Val(:dark), Val(:light), Kind1(1), Kind2(2)]
                found = string(found, name_kind(value), ", ")
                for other in Any[Kind1(1), Kind2(2), Int, Kind1]
                    found = string(found, name_kind(other, value), ", ")
                end
            end
        end
        return found
    end
    """

@testset "more rows than places, and types as values, give the results of stock Julia" begin
    @test find_call_differences(MANY_ROWS_PROGRAM, ["string(weigh_all(3))", "name_all(3)"]) == []
end

@testset "a run that ends at any instruction leaves the rows in order (fault 282)" begin
    mktempdir() do folder
        program = joinpath(folder, "selection-ends")
        # The linker leaves out the functions of `Machine.c` that need the other files of the run process.
        run(`cc -std=gnu11 -O2 -w -ffunction-sections -fdata-sections -Wl,--gc-sections -o $program $(joinpath(@__DIR__, "SelectionEnds.c"))`)
        answer = IOBuffer()
        run(pipeline(ignorestatus(`$program`); stdout = answer))
        @test contains(String(take!(answer)), "each next step got the right answers")
    end
end
