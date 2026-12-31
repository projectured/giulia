# Closures in structs, places without a value, and own properties.
#
# The cases share one server, and each one has the branches of its commands for itself.

load_helpers("CaseServer")

# ClosureBesideEmptyField
#
# A method of a struct with a `maintains` calls a closure of its own, and a `new` in the same method leaves a field without a value. The closure has machine code, so
# the tests of the branch run. The closure does not need the new value, and its call can stand before the `new`.

@testset "a method with a closure and a new that leaves a field empty runs beside the condition of the struct" begin
    program = """
        mutable struct Cell
            size::Int
            text::String

            function Cell(size::Int)
                count = () -> size + 1
                cell = new(count())
                cell.text = "a"
                return cell
            end

            function Cell(size::Int, texts::Vector{String})
                cell = new(size)
                action = () -> push!(texts, "b")
                for index in 1:2
                    action()
                end
                cell.text = texts[1]
                return cell
            end
        end

        maintains(Cell, cell -> cell.size < 100)

        function test_before()
            cell = Cell(1)
            return cell.size == 2 && cell.text == "a"
        end

        function test_after()
            texts = String[]
            return Cell(1, texts).text == "b" && length(texts) == 2
        end

        function test_broken()
            try
                Cell(99)
            catch problem
                return problem isa ConditionError
            end
            return false
        end

        function test_sum()
            return 1 + 1 == 2
        end
        """
    with_case("ClosureBesideEmptyField") do send, _
        code, answer = send("set", "main"; input = program)
        @test (code, contains(answer, "\"line\"")) == (0, false)
        _, answer = send("test", "main", "--all")
        @test !contains(answer, "a fault in the server")
        @test contains(answer, "\"passed\": 4")
    end
end

# ClosureInFieldOfAbstractType
#
# A value has the type `Holder{T}`, an abstract type with braces, and `T` is the type of a closure with a variable from outside. An exact code reads the field with
# the closure and calls it (fault 76). The same program with `Vector{Keeper{T}}` or with a function in place of the closure stands beside it.

@testset "a closure in a field of a value with the type $type, from $name" for (name, type, result, argument) in (
        ("an array of an abstract type", "Holder{T}", "", "make_adder(3)"),
        ("an array of a struct", "Keeper{T}", "", "make_adder(3)"),
        ("an array of an abstract type with a function", "Holder{T}", "", "add_three"),
        ("an array of an abstract type with a written result type and a closure of the test", "Holder{T}", "::Int", "x -> x + 3"))
    with_case("ClosureInFieldOfAbstractType") do send, _
        code, answer = send("set", "main", "--all"; input = """
            abstract type Holder{T} end

            struct Keeper{T} <: Holder{T}
                action::T
            end

            function make_adder(count)
                return x -> x + count
            end

            function add_three(x)
                return x + 3
            end

            function call_first(action::T)$result where {T}
                keepers = $type[Keeper{T}(action)]
                return keepers[1].action(5)
            end

            function test_call()
                return call_first($argument) == 8
            end
            """)
        @test code == 0
        @test !contains(answer, "a fault in the server")
        _, tests = send("test", "main", "--all")
        @test contains(tests, "\"passed\": 1")
    end
end

# EmptyPlaceOfClosure
#
# A general code makes a place without a value whose type is the one of a closure with a variable from outside: an element of `Vector{T}(undef, 1)`, or a field that
# `new` leaves out (fault 78). A read of the place throws an `UndefRefError`, and `isdefined` gives `false`, as in stock Julia. A call of an empty value must never
# end the process.

@testset "the type of $name in an empty place: $question" for (name, argument) in (("a closure with an open call", "open_it(make_joiner(\"a\"))"), ("a closure with an exact call", "make_joiner(\"a\")")),
        (question, call) in (("an element", "read_element"), ("a field", "read_field"), ("`isdefined`", "is_empty"))
    with_case("EmptyPlaceOfClosure") do send, _
        code, _ = send("set", "main", "--all"; input = """
            mutable struct Keeper{T}
                action::T

                function Keeper{T}() where {T}
                    return new{T}()
                end
            end

            function open_it(x)::Any
                return x
            end

            function make_joiner(text)
                return x -> string(x, text)
            end

            function read_element(action::T) where {T}
                actions = Vector{T}(undef, 1)
                try
                    return actions[1](1) == ""
                catch exception
                    return exception isa UndefRefError
                end
            end

            function read_field(action::T) where {T}
                keeper = Keeper{T}()
                try
                    return keeper.action(1) == ""
                catch exception
                    return exception isa UndefRefError
                end
            end

            function is_empty(action::T) where {T}
                return !isdefined(Keeper{T}(), :action)
            end

            function test_call()
                return $call($argument)
            end
            """)
        @test code == 0
        _, tests = send("test", "main", "--all")
        @test contains(tests, "\"passed\": 1")
    end
end

# StructOfClosureInOpenValue
#
# A method has a closure of its own, and a struct with a type parameter holds this closure. The three programs have no error in stock Julia:
#
#     k = Any[Holder(g)]          # the value goes to an open type, and the method calls `g()` too
#     h = Holder(g)               # the method calls no method
#     h === h
#     return nothing              # or `Holder(() -> count)`: a method with these two results
#
# The closure itself, or a tuple that holds it, stands in place of the struct too.

const HEAD_OF_HOLDER = """
    struct Holder{F}
        action::F
    end

    struct Chain{F}
        action::F
        next::Union{Nothing,Chain{F}}
    end

    function test_sum()
        return 1 + 1 == 2
    end
    """

const PROGRAMS_WITH_HOLDER = [
    "a value of an open type, and a call of the closure" => """
        function use(count::Int)::Int
            read = () -> count
            held = Any[Holder(read)]
            return read() + length(held)
        end

        function test_use()
            return use(3) == 4
        end
        """,
    "a variable with two types, and a call of the closure" => """
        function use(count::Int)::Int
            read = () -> count
            holder = nothing
            if count > 0
                holder = Holder(read)
            end
            if holder === nothing
                return 0
            end
            return holder.action()
        end

        function test_use()
            return use(3) == 3 && use(0) == 0
        end
        """,
    "a struct that holds a union with its own type" => """
        function use(count::Int)::Int
            read = () -> count
            chain = Chain(read, Chain(read, nothing))
            return chain.action()
        end

        function test_use()
            return use(3) == 3
        end
        """,
    "a struct beside itself with ===" => """
        function use(count::Int)::Int
            read = () -> count
            holder = Holder(read)
            if holder === holder
                return 3
            end
            return 1
        end

        function test_use()
            return use(3) == 3
        end
        """,
    "a result that is nothing or the struct" => """
        function make(count::Int)
            if count > 5
                return nothing
            end
            return Holder(() -> count)
        end

        function test_use()
            return make(7) === nothing && !(make(3) === nothing)
        end
        """]

@testset "a struct that holds a closure of the method can go to an open type" begin
    for (name, program) in PROGRAMS_WITH_HOLDER
        @testset "$name" begin
            with_case("StructOfClosureInOpenValue") do send, _
                code, answer = send("set", "main"; input = HEAD_OF_HOLDER * "\n" * program)
                @test (code, contains(answer, "\"line\"")) == (0, false)
                _, answer = send("test", "main", "--all")
                @test !contains(answer, "a fault in the server")
                @test !contains(answer, "\"error_in\"")
                @test contains(answer, "\"passed\": 2")
            end
        end
    end
end

# EmptyArrayBesideCondition
#
# A general code changes an array of a struct with a `maintains`, and has an empty `T[]`. The check of the condition takes the array without an element at each
# safety level (fault 61). `T[3]` and `Vector{T}(undef, 1)` stand in the place of `T[]` too.

@testset "a general code with an empty array of a type parameter checks the condition of a struct, with $name" for (name, condition, body, passed) in
    (("an array in a variable", "maintains(Pile{Int}, pile -> length(pile.items) < 9)", "push!(pile.items, 3)\n    list = T[]", 2),
     ("a condition for each type", "maintains(Pile, pile -> length(pile.items) < 9)", "push!(pile.items, 3)\n    pile.items = T[]", 2),
     ("a change of one element", "maintains(Pile{Int}, pile -> length(pile.items) < 9)", "pile.items[1] = 5\n    list = T[]", 2),
     ("a condition that the method breaks", "maintains(Pile{Int}, pile -> length(pile.items) < 2)", "push!(pile.items, 3)\n    list = T[]", 1),
     ("an array with an element", "maintains(Pile{Int}, pile -> length(pile.items) < 9)", "push!(pile.items, 3)\n    list = T[3]", 2))
    with_case("EmptyArrayBesideCondition") do send, _
        code, _ = send("set", "main"; input = """
            mutable struct Pile{T}
                items::Vector{T}
            end

            $condition

            function change!(pile::Pile{T}) where {T}
                $body
                return nothing
            end

            function open_it(x)::Any
                return x
            end

            function test_change()
                change!(open_it(Pile([1])))
                return true
            end

            function test_other()
                return 1 + 1 == 2
            end
            """)
        @test code == 0
        _, tests = send("test", "main", "--all")
        @test !contains(tests, "a fault in the server")
        @test contains(tests, "\"passed\": $passed")
    end
end

# OwnPropertyThatCallsItself
#
# An own `getproperty` uses the same property of another value, such as the depth of a chain, and has the written result type `Any` (fault 111). The program is
# right, as it is with `::Int` or with `::Union{Int,Nothing}`. A struct whose fields have different types needs `::Any`.

@testset "an own property that uses the same property of another value, with the result type `$type`" for type in ("Int", "Union{Int,Nothing}", "Any")
    with_case("OwnPropertyThatCallsItself") do send, _
        code, answer = send("set", "main", "--all"; input = """
            struct Chain
                next::Union{Nothing,Chain}
            end

            function Base.getproperty(chain::Chain, name::Symbol)::$type
                if name === :depth
                    next = getfield(chain, :next)
                    if next === nothing
                        return 0
                    end
                    return next.depth + 1
                end
                return 100
            end

            function test_depth()
                return Chain(Chain(Chain(nothing))).depth == 2
            end

            function test_other()
                return Chain(nothing).other == 100
            end

            function test_named()
                return getproperty(Chain(Chain(nothing)), Symbol("depth")) == 1
            end
            """)
        @test code == 0
        @test !contains(answer, "has no written result type")
        _, answer = send("test", "main", "--all")
        @test contains(answer, "\"passed\": 3")
    end
end

# OwnPropertyWithOneNameTwice
#
# An own `getproperty` or `setproperty!` has an inner variable with the name of its object: `for sheet in getfield(sheet, :parts); getfield(sheet, name)`. The code
# for one name reads the field of the inner value, as stock Julia does (fault 112).

const BODIES = [
    ("a loop", "for sheet in getfield(sheet, :parts)\n        return getfield(sheet, name)\n    end\n    return 0", "5"),
    ("an argument of a closure", "read_it = sheet -> getfield(sheet, name)\n    return read_it(getfield(sheet, :parts)[1])", "5"),
    ("a local function", "read_it(sheet) = getfield(sheet, name)\n    return read_it(getfield(sheet, :parts)[1])", "5"),
    ("`isdefined` of an exception", "try\n        error(\"no\")\n    catch sheet\n        return isdefined(sheet, name)\n    end", "false"),
    ("`hasfield` of a type", "for sheet in getfield(sheet, :parts)\n        return hasfield(typeof(sheet), name)\n    end\n    return 0", "true"),
    ("another name for the inner variable", "for part in getfield(sheet, :parts)\n        return getfield(part, name)\n    end\n    return 0", "5")]

@testset "an own `getproperty` with a second variable that has the name of the object" begin
    with_case("OwnPropertyWithOneNameTwice") do send, _
        parts = join("""
            struct Sheet$index
                size::Int
                parts::Vector{Part}
            end

            function Base.getproperty(sheet::Sheet$index, name::Symbol)::Any
                $body
            end

            function test_text_$index()
                return string(Sheet$index(1, [Part(5)]).size) == "$result"
            end

            function test_value_$index()
                return string(getproperty(Sheet$index(1, [Part(5)]), Symbol("size"))) == "$result"
            end

            """ for (index, (_, body, result)) in enumerate(BODIES))
        code, answer = send("set", "main", "--all"; input = "struct Part\n    size::Int\nend\n\n" * parts)
        @test code == 0 && contains(answer, "\"errors\": []")
        _, answer = send("test", "main", "--all")
        for (index, (name, _, _)) in enumerate(BODIES), kind in ("text", "value")
            @test (name, kind, contains(answer, "\"test\": \"test_$(kind)_$index()\"")) == (name, kind, false)
        end
        @test contains(answer, "\"passed\": $(2 * length(BODIES))")
    end
end

@testset "an own `setproperty!` with a second variable that has the name of the object" begin
    with_case("OwnPropertyWithOneNameTwice") do send, _
        code, answer = send("set", "main", "--all"; input = """
            mutable struct Part
                size::Int
            end

            mutable struct Sheet
                size::Int
                parts::Vector{Part}
            end

            function Base.setproperty!(sheet::Sheet, name::Symbol, value::Int)
                for sheet in getfield(sheet, :parts)
                    setfield!(sheet, name, value)
                end
                return value
            end

            function test_text()
                sheet = Sheet(1, [Part(5)])
                sheet.size = 7
                return sheet.size == 1 && sheet.parts[1].size == 7
            end
            """)
        @test code == 0 && contains(answer, "\"errors\": []")
        _, answer = send("test", "main", "--all")
        @test contains(answer, "\"passed\": 1")
    end
end

# ReturnOfPrintInClosure
#
# The only line of a closure or of an inner function is a `return` with a call that gives no value. The store keeps this `return`, because `x -> print(io, x)` is a closure without it.

const RETURN_FORMS = ["return x -> (BODY)", "return x -> begin\n        BODY\n    end", "return function (x)\n        BODY\n    end", "function act(x)\n        BODY\n    end\n    return act",
                      "return keep_action() do x\n        BODY\n    end"]

@testset "a closure whose only line returns the call of a function without a value" begin
    with_case("ReturnOfPrintInClosure") do send, _
        parts = [replace("""
            function make_action_$index(io::IOBuffer)
                FORM
            end

            function test_action_$index()
                io = IOBuffer()
                action = make_action_$index(io)
                action(3)
                return String(Base.take!(io)) == RESULT
            end

            """, "FORM" => replace(form, "BODY" => body), "RESULT" => repr(result))
                 for (index, (form, (body, result))) in enumerate(Iterators.product(RETURN_FORMS, ("return print(io, x)" => "3", "return println(io, x)" => "3\n", "return show(io, x)" => "3", "print(io, x)" => "3")))]
        code, answer = send("set", "main", "--all"; input = "function keep_action(action)\n    return action\nend\n\n" * join(parts))
        @test (code, contains(answer, "a fault in Giulia"), contains(answer, "\"errors\": []")) == (0, false, true)
        _, answer = send("test", "main", "--all")
        @test contains(answer, "\"passed\": $(length(parts))")
    end
end

close_case_server()
