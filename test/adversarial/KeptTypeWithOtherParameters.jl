# Fault 162. An instance keeps a type as a value, and an edit gives the struct one type parameter more or less. `giulia update` accepts it. Then the kept type prints the same text as
# the type of now, but `==` between them is false, `typeof` gives `UnionAll` in place of `DataType` or the other way, and a call with the variable selects another method than a call with
# the same type in a field. instance.md says: "A type as a value, such as `type = Point`, names the new struct from then on." A refused update would also be a correct answer.
# The first case needs only a struct. The other two need a type with only its first types in braces, which is a value since 27f799d65.
#
#   julia --project test/runtests.jl test/adversarial/KeptTypeWithOtherParameters.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const LIST_WITHOUT = "struct CellList\n    first::Int\n    count::Int\nend\n"
const LIST_WITH_ONE = "struct CellList{T}\n    first::T\n    count::Int\nend\n"
const LIST_WITH_TWO = "struct CellList{T,C}\n    first::T\n    count::Int\nend\n"

get_kind_methods(type) = """

    function get_kind(type::Type{$type})
        return "the type"
    end

    function get_kind(type::Type)
        return "another type"
    end

    mutable struct Holder
        type::Any
    end
    """

@testset "a kept type is the type of now: $name" for (name, before, after, type) in (
        ("the struct gets its first type parameter", LIST_WITHOUT, LIST_WITH_ONE, "CellList"),
        ("the struct loses its second type parameter", LIST_WITH_TWO, LIST_WITH_ONE, "CellList{Int}"),
        ("the struct gets a second type parameter", LIST_WITH_ONE, LIST_WITH_TWO, "CellList{Int}"))
    with_new_server(mktempdir()) do send
        find_value(request) = (answer = last(send("evaluate", "work", request)); found = match(r"\"value\": \"(true|false)\"", answer); found === nothing ? answer : String(found[1]))
        code, answer = send("set", "main", "--all"; input = before * get_kind_methods(type))
        @test (code, contains(answer, "\"errors\": []")) == (0, true)
        @test send("branch", "work", "main")[1] == 0
        @test send("start", "work", "work")[1] == 0
        @test send("evaluate", "work", "kept = $type")[1] == 0
        @test send("evaluate", "work", "holder = Holder($type)")[1] == 0
        requests = ["kept == $type", "holder.type == $type", "get_kind(kept) == \"the type\"", "get_kind(holder.type) == \"the type\"", "typeof(kept) == typeof($type)"]
        @test [request => find_value(request) for request in requests] == [request => "true" for request in requests]
        @test send("set", "work", "--all"; input = after)[1] == 0
        code, answer = send("update", "work")
        if code == 0 && !contains(answer, "\"refused\"")
            @test [request => find_value(request) for request in requests] == [request => "true" for request in requests]
        end
    end
end
