# A method that selects by a function, such as `change(::typeof(insert), …)`, in the store: what each edit of the function compiles, which tests it runs again, and what each command calls the
# method. The server in the language and the server in Julia give the same answers.

load_helpers("EditCost", "Example", "NamedProgram", "NewServerUse", "ServerUse")

const VERB_PROGRAM = """
    function insert(items::Vector{Int}, value::Int)
        push!(items, value)
        return items
    end

    function remove(items::Vector{Int}, value::Int)
        pop!(items)
        return items
    end

    function change(::typeof(insert), items::Vector{Int}, value::Int)
        return insert(items, value)
    end

    function change(::typeof(remove), items::Vector{Int}, value::Int)
        return remove(items, value)
    end

    struct Held
        verb::Union{Nothing,typeof(insert)}
    end

    @noinline function hide(value)
        return value
    end

    function test_insert()
        return length(change(insert, [1, 2], 3)) == 3
    end

    function test_remove()
        return length(change(remove, [1, 2], 3)) == 1
    end

    function test_open()
        return length(change(hide(insert), [1, 2], 3)) == 3
    end

    function test_held()
        return Held(insert).verb isa typeof(insert)
    end
    """

"How many functions an edit compiled and how many tests it ran."
find_edit_counts(answer) = Tuple(parse.(Int, match(r"\"compiled_count\": (\d+), \"ran_count\": (\d+)", answer).captures))

@testset "a method that selects by a function, in the store" begin
    @testset "a rename shows the new name in each type and compiles nothing" begin
        with_both_servers() do ask
            @test contains(ask("set"; input = VERB_PROGRAM), "\"passed\": 4")
            @test contains(ask("show", "change(typeof(insert), Vector{Int}, Int)"), "function change(::typeof(insert), items::Vector{Int}, value::Int)")
            answer = ask("rename", "insert", "add")
            @test contains(answer, "\"old_name\": \"insert\"}], \"errors\": []") && !contains(answer, "compiled_count")
            answer = ask("test")
            @test contains(answer, "\"passed\": 4") && contains(answer, "\"compiled\": [], \"ran\": []")
            @test contains(ask("show", "change(typeof(add), Vector{Int}, Int)"), "function change(::typeof(add), items::Vector{Int}, value::Int)\\n    return add(items, value)")
            @test contains(ask("show", "Held"), "verb::Union{Nothing,typeof(add)}") && contains(ask("show", "test_held"), "isa typeof(add)")
            users = ask("uses", "add")
            @test all(name -> contains(users, name), ("change(typeof(add), Vector{Int}, Int)", "Held", "test_held()", "test_open()"))
        end
    end

    @testset "a delete leaves the methods with an error, and `bind` gives them another function" begin
        with_both_servers() do ask
            ask("set"; input = VERB_PROGRAM)
            answer = ask("delete", "remove")
            @test contains(hide_numbers(answer), "removeₙ was deleted") && find_edit_counts(answer) == (0, 0)
            # Both methods stay, and only the tests that can call the one with the error are blocked.
            shown = ask("show", "change")
            @test contains(hide_numbers(shown), "[\"change(typeof(insert), Vector{Int}, Int)\", \"change(typeof(removeₙ), Vector{Int}, Int)\"]")
            @test contains(answer, "\"passed\": 2, \"problems\": [], \"blocked\": [{\"test\": \"test_open()\"")
            deleted = match(r"remove[₀-₉]+", shown).match
            # A new function with the old name is another thing, so the error stays until `bind`.
            answer = ask("set"; input = "function remove(items::Vector{Int}, value::Int)\n    return items\nend")
            @test contains(answer, "\"message\": \"$deleted was deleted\"") && find_edit_counts(answer) == (0, 0)
            ask("set"; input = "function take(items::Vector{Int}, value::Int)\n    pop!(items)\n    return items\nend")
            answer = ask("bind", deleted, "take")
            @test contains(answer, "\"passed\": 4")
            @test contains(ask("show", "change(typeof(take), Vector{Int}, Int)"), "return take(items, value)")
        end
    end

    @testset "a new method of the function, and the delete of its only one" begin
        with_both_servers() do ask
            ask("set"; input = VERB_PROGRAM)
            # The type of the function stays, so only a call of the function with a type that the run knows can change. No method that selects by the function compiles.
            answer = ask("set"; input = "function insert(items::Vector{String}, value::String)\n    push!(items, value)\n    return items\nend")
            @test contains(answer, "\"passed\": 4") && find_edit_counts(answer) == (0, 0)
            # Without a method, `insert` is still a function: only the call of it has an error.
            ask("set"; input = "function pick(::typeof(insert))\n    return 1\nend\nfunction test_pick()\n    return pick(insert) == 1\nend")
            ask("delete", "insert(Vector{String}, String)")
            answer = ask("delete", "insert(Vector{Int}, Int)")
            @test !contains(hide_numbers(answer), "insertₙ was deleted")
        end
    end

    @testset "a definition with a wrong name has its message" begin
        with_both_servers() do ask
            ask("set"; input = VERB_PROGRAM * "\nconst LIMIT = 3\n")
            for (type, message) in ("typeof(Held)" => "Held is a type; write `DataType`, or `Type{Held}` for an argument that takes only this type", "typeof(LIMIT)" => "LIMIT is another value; write the type of the value",
                                    "typeof(gone)" => "there is no function gone", "typeof(string)" => "string is a function of the language that is no value", "typeof(Int)" => "Int is a type")
                @test contains(ask("set"; input = "function wrong(::$type)\n    return 1\nend"), message)
                @test contains(ask("set"; input = "struct Wrong\n    verbs::Vector{$type}\nend"), message)
            end
            @test contains(ask("set"; input = "function same(first, second::typeof(first))\n    return 1\nend"), "there is no function first; no type sees an argument")
            # The name has its meaning when the function comes.
            answer = ask("set"; input = "function gone()\n    return 1\nend")
            ask("set"; input = "function wrong(::typeof(gone))\n    return 1\nend")
            @test contains(ask("show", "wrong(typeof(gone))"), "::typeof(gone)")
        end
    end
end
