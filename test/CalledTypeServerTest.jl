# The call of a type that only the run knows, such as `type(value)`, in the store: which tests an edit of a constructor runs again, what an error in a constructor blocks, and what a running
# instance does before and after the edit. Both servers give the same answers.

load_helpers("CaseComparison", "InstanceUse", "LanguageText", "NamedProgram", "NewServerUse", "ServerUse")

const TYPE_PROGRAM = """
    abstract type Item end

    struct Label <: Item
        text::String
    end

    struct Size <: Item
        count::Int
    end

    struct Box{T} <: Item
        value::T
    end

    function make_item(type::Type{<:Item}, value)::Item
        return type(value)
    end

    function make_two(type, first, second)
        return type(first, second)
    end

    function has_no_method(action)
        try
            action()
        catch exception
            return exception isa MethodError
        end
        return false
    end

    function test_label()
        return make_item(Label, "a") == Label("a")
    end

    function test_label_of_number()
        return has_no_method(() -> make_item(Label, 1))
    end

    function test_size()
        return make_item(Size, 3.0).count == 3
    end

    function test_two()
        return has_no_method(() -> make_two(Size, 1, 2))
    end

    function test_box()
        return make_item(Box, 1) == Box{Int}(1)
    end

    function test_number()
        return 1 + 1 == 2
    end
    """

"The names of the tests that an edit ran and that did not pass."
list_failed_tests(answer) = sort([String(match[1]) for match in eachmatch(r"\"test\": \"([^\"]*)\", \"outcome\": \"", answer)])

"How many tests an edit ran."
count_run_tests(answer) = parse(Int, match(r"\"ran_count\": (\d+)", answer)[1])

# In a store, the text of the library has the long number of each thing in the place of its name. So only this test shows that `FEWER_NAMES` of the compiler has its effect in a program of a person.
@testset "a call that Julia has and Giulia does not have ends the run in a store with the library, and no `catch` takes the end" begin
    callers = """
        struct Label
            text::String
        end

        function open_value(value)::Any
            return value
        end

        function make(type, value)
            return type(value)
        end

        function make_list(type, values...)
            return type(values...)
        end

        """
    values = ["Symbol, \"a\", 1", "Symbol, :a, \"b\", 'c'", "Symbol", "Dict, 5",
        "UnitRange, 1, 2.5", "UnitRange, 1.5, 3.5", "UnitRange{Int}, 2.5, 3", "BoundsError", "BoundsError, [1]", "DomainError, 1", "SystemError, \"ab\"", "DimensionMismatch", "StepRange, 1:3", "StepRange{Int,Int}, 1:3", "StepRangeLen, 1:3",
        "OneTo, 1:3", "Array, [1]", "BitVector", "BitVector, 1", "BitVector, \"12\"", "BitVector, (1, 2)", "BitMatrix, 1", "SkipMissing, 1", "CodeUnits, \"ab\"", "Date, 'a'", "DateTime, 'a'", "IdDict, [1 => 2]", "Ref, [1], 1", "Regex, \"ab\", 1, 1", "Semaphore, 2.5", "ReverseOrdering, 1", "IOStream, \"ab\"",
        "Task, nothing", "WeakRef", "SubString{String}, \"ab\"", "Channel, true", "Timer, true", "SimpleLogger, true", "Day, \"12\"", "Millisecond, \"12\"", "AbstractUnitRange{Int}, 1:3", "OrdinalRange{Int,Int}, 1:3"]
    ends = [["make_list($(is_hidden ? replace(list, r"^\w+(\{[\w,]+\})?" => s"open_value(\0)") : list))" for list in values for is_hidden in (false, true)]; "make(open_value(Dict), 5)"]
    others = ["make_list(Label, 1, 2)", "make_list(RawFD, 1.0)", "make_list(EachStringIndex, 5)", "make(Label, 1)", "make(open_value(Label), 'a')", "make(AbstractUnitRange, 1:3)", "make(open_value(AbstractUnitRange), 1:3)", "make(open_value(AbstractSet{Int}), [1])"]        # Julia has no method for these either
    # The library has these constructors, and each call gives the value of stock Julia.
    pairs, letters = "Dict{Any,Real}(1 => 2, \"a\" => 4.5)", "Set(['a', 'b'])"
    given = ["make_list(Dict, 1 => 2, \"a\" => 4.5) == $pairs", "make_list(open_value(Dict), 1 => 2, \"a\" => 4.5) == $pairs", "make_list(Set, \"aba\") == $letters", "make_list(open_value(Set), \"aba\") == $letters",
        "make_list(Set, 1) == Set([1])", "make_list(open_value(Set), 1) == Set([1])", "make(Set, \"aba\") == $letters", "Set(open_value(\"aba\")) == $letters"]
    write_given_test(index, call) = "function test_given_$index()\n    return $call\nend\n"
    write_test(index, call) = "function test_$index()\n    try\n        $call\n    catch exception\n        return exception isa MethodError\n    end\n    return false\nend\n"
    with_library_case("CallsOfJulia") do send, _
        answer = read_json_answer(send("set", "main", "--all"; input = callers * join(write_test(index, call) for (index, call) in enumerate([ends; others])) * join(write_given_test(index, call) for (index, call) in enumerate(given)), limit = 120))
        @test haskey(answer, "tests") && answer["tests"]["blocked"] == [] && answer["tests"]["passed"] == length(others) + length(given)
        found = Dict(hide_numbers(item["test"]) => string(item["outcome"], ": ", get(item, "reason", "")) for item in answer["tests"]["problems"])
        is_end(text) = contains(text, r"^stopped: .*Giulia has no call of (the type .+ that only the run knows yet, and Julia has one|this type with these values yet, and Julia can have one)")
        @test [call => get(found, "test_$index()", "passed") for (index, call) in enumerate(ends) if !is_end(get(found, "test_$index()", "passed"))] == []
    end
end

@testset "an edit of the method of the library for a list with a type of the run" begin
    program = """
        function open_value(value)::Any
            return value
        end

        function make_pair(kind, first, second)
            return kind[first, second]
        end

        function test_pair()
            return make_pair(open_value(Int), 1, 2.0) == [1, 2] && typeof(make_pair(open_value(Int), 1, 2.0)) == Vector{Int}
        end

        function test_type()
            return typeof(open_value(1))[3, 4] == [3, 4]
        end

        function test_text()
            return Int[1, 2][1] == 1 && open_value([5, 6])[1] == 5 && open_value("ab")[2] == 'b'
        end
        """
    method = match(r"^function Base\.getindex\(kind::Type, values\.\.\.\)\n.*?^end\n"ms, read_library_group("array.gl")).match
    with_library_case("ListsOfTypesOfTheRun") do send, _
        run_tests() = read_json_answer(send("test", "main", "--all"))
        list_failed(answer) = sort([hide_numbers(item["test"]) for name in ("problems", "blocked") for item in answer[name]])
        @test read_json_answer(send("set", "main", "--all"; input = program))["tests"]["passed"] == 3
        # Without the method, only the list with a type in the text stays.
        @test first(send("delete", "main", "getindex(Type, Vararg{Any})", "--all")) == 0
        @test list_failed(run_tests()) == ["test_pair()", "test_type()"]
        # A program can not write another method in its place, because `Int[1, 2]` would not call it.
        for (head, body) in ("kind::Type, values..." => "return Any[1]", "kind::Type{Int}, values..." => "return [1]", "kind::Type, a, b" => "return [1]", "kind::Type" => "return [1]", "items::Vector{Int}, places..." => "return 1", "items, places..." => "return 1")
            code, answer = send("set", "main", "--all"; input = "function Base.getindex($head)\n    $body\nend\n")
            @test code != 0 && contains(answer, "the method of `Base.getindex` needs an argument that takes only structs and abstract types of the program")
        end
        @test list_failed(run_tests()) == ["test_pair()", "test_type()"]
        @test first(send("set", "main", "--all"; input = method)) == 0
        @test list_failed(run_tests()) == []
    end
end

@testset "an edit of a constructor runs the tests that call the type" begin
    with_both_servers() do ask
        set(input) = ask("set"; input)
        @test contains(set(TYPE_PROGRAM), "\"passed\": 6")
        # No constructor took a number, so the test took the `MethodError`.
        answer = set("function Label(value::Int)\n    return Label(string(\"number \", value))\nend\n")
        @test list_failed_tests(answer) == ["test_label_of_number()"]
        # A change of a body runs only the tests that ran it.
        answer = set("function Label(value::Int)\n    return Label(string(\"the number \", value))\nend\n")
        @test count_run_tests(answer) == 1 && list_failed_tests(answer) == ["test_label_of_number()"]
        answer = set("function test_label_of_number()\n    return make_item(Label, 1) == Label(\"the number 1\")\nend\n")
        @test contains(answer, "\"passed\": 6")
        # A constructor for another count of values.
        answer = set("function Size(first, second)\n    return Size(first + second)\nend\n")
        @test list_failed_tests(answer) == ["test_two()"]
        answer = set("function test_two()\n    return make_two(Size, 1, 2) == Size(3)\nend\n")
        @test contains(answer, "\"passed\": 6")
        # An own constructor of a type with a type parameter.
        answer = set("function Box(value::Int)\n    return Box{Int}(value + 1)\nend\n")
        @test list_failed_tests(answer) == ["test_box()"]
        ask("delete", "Box(Int)", "--all")
        ask("delete", "Size(Any, Any)", "--all")
        @test list_failed_tests(ask("test", "--all")) == ["test_two()"]
        # A new field of a struct is one value more for the default constructor.
        answer = ask("set", "--all"; input = "struct Size <: Item\n    count::Int\n    height::Int\nend\n")
        @test "test_size()" in list_failed_tests(ask("test", "--all"))
    end
end

@testset "an edit of a constructor runs the tests that call a type with only its first types in braces" begin
    with_both_servers() do ask
        set(input) = ask("set"; input)
        test(result) = "function test_grid()\n    return describe_grid(Grid{Int}, 2) == \"$result\"\nend\n"
        answer = set("""
            struct Grid{T,C}
                value::T
                kind::C
            end
            function make_grid(type, value)
                return type(value)
            end
            function describe_grid(type, value)
                try
                    return repr(make_grid(type, value))
                catch exception
                    return exception isa MethodError ? "no method" : "another"
                end
            end
            function test_number()
                return 1 + 1 == 2
            end
            """ * test("no method"))
        @test contains(answer, "\"passed\": 2")
        answer = set("function Grid{T}(value) where {T}\n    return Grid{T,Int}(value, 0)\nend\n")
        @test count_run_tests(answer) == 1 && list_failed_tests(answer) == ["test_grid()"]
        @test contains(set(test("Grid{Int64, Int64}(2, 0)")), "\"passed\": 2")
        answer = set("function Grid{Int}(value::Int)\n    return Grid{Int,Int}(value, 1)\nend\n")
        @test count_run_tests(answer) == 1 && list_failed_tests(answer) == ["test_grid()"]
        ask("delete", "Grid{Int}(Int)", "--all")
        @test list_failed_tests(ask("test", "--all")) == []
        # The struct has one type parameter now, so `Grid{Int}` leaves none open.
        ask("delete", "Grid{#1}(Any)", "--all")
        ask("set", "--all"; input = "struct Grid{T}\n    value::T\nend\n")
        @test list_failed_tests(ask("test", "--all")) == ["test_grid()"]
        @test contains(set(test("Grid{Int64}(2)")), "\"passed\": 2")
    end
end

# A program can have many types as values that it never calls. Their constructors are no part of the program before it calls a type that only the run knows.
@testset "an error in a constructor counts for a type as a value only when the program calls such a type, in both servers" begin
    with_both_servers() do ask
        set(text) = ask("set"; input = text)
        answer = set("""
            struct Label
                text::String
            end
            function Label(value::Int)
                return Label(string("number ", missing_value))
            end
            function is_label(type)
                return type === Label
            end
            function test_type()
                return is_label(Label)
            end
            """)
        @test contains(answer, "\"errors\": [{\"slot\": \"Label(Int)\"") && contains(answer, "\"passed\": 1, \"problems\": [], \"blocked\": []")
        answer = set("function make_item(type, value)\n    return type(value)\nend\nfunction test_item()\n    return make_item(Label, \"a\") == Label(\"a\")\nend\n")
        @test contains(answer, "{\"test\": \"test_item()\", \"error_in\": \"Label(Int)\"}")
        answer = set("function Label(value::Int)\n    return Label(string(\"number \", value))\nend\n")
        @test contains(answer, "\"errors\": [], \"blocked_count\": 0") && contains(answer, "\"passed\": 2")
    end
    # The code for each `T` can not know that `Queue{T}(size)` never calls the second method, so the two methods wait for the result type of each other.
    with_both_servers() do ask
        set(text) = ask("set"; input = text)
        method(result) = "function Queue{T}(first::T, size::Int = 4)$result where {T}\n    queue = Queue{T}(size)\n    push!(queue.values, first)\n    return queue\nend\n"
        answer = set("""
            mutable struct Queue{T}
                values::Vector{T}
                size::Int
            end
            function Queue{T}(size::Int) where {T}
                return Queue{T}(T[], size)
            end
            $(method(""))
            function test_queue()
                kind = Queue
                return kind === Queue && Queue{String}("a").size == 4
            end
            """)
        @test contains(answer, "\"errors\": [], \"blocked_count\": 0") && contains(answer, "\"passed\": 1")
        answer = set("""
            function fill_braces(kind, part, value)
                return kind{part}(value)
            end
            function test_filled()
                return fill_braces(Queue, String, "a").values == ["a"]
            end
            """)
        @test contains(answer, "for a call that selects in the run: ") && contains(answer, "none of them has a written result type")
        answer = set(method("::Queue{T}"))
        @test contains(answer, "\"errors\": [], \"blocked_count\": 0") && contains(answer, "\"passed\": 2")
    end
end

# Each version of a struct with a method for one of its types and a call of the struct as a value. The call gives the type `made`. The last version is a `primitive type`.
const ROW_VERSIONS = [
    (definition = "struct Row{T,S}\n    first::T\n    second::S\nend\n", taken = "Row{Float64,Int}", call = "make_two(Row, 1, \"a\")", made = "Row{Int,String}"),
    (definition = "struct Row{T}\n    first::T\n    second::T\nend\n", taken = "Row{Float64}", call = "make_two(Row, 1, 2)", made = "Row{Int}"),
    (definition = "struct Row{T,S,U}\n    first::T\n    second::S\n    third::Vector{U}\nend\n", taken = "Row{Float64,Int,Int}", call = "make_three(Row, 1, \"a\", [2])", made = "Row{Int,String,Int}"),
    (definition = "struct Row{T}\n    first::T\nend\n", taken = "Row{Float64}", call = "make_one(Row, 1)", made = "Row{Int}"),
    (definition = "struct Row{T,S}\n    first::Vector{T}\n    second::Vector{S}\nend\n", taken = "Row{Float64,Int}", call = "make_two(Row, [1], [\"a\"])", made = "Row{Int,String}"),
    (definition = "struct Row{T<:Number}\n    first::T\n    second::T\nend\n", taken = "Row{Float64}", call = "make_two(Row, 1, 2)", made = "Row{Int}"),
    (definition = "struct Row\n    first::Int\n    second::Int\nend\n", taken = "Row", call = "make_two(Row, 1.0, 2)", made = "Row"),
    (definition = "primitive type Row{T} 64 end\n\nfunction Row(number::Int)\n    return reinterpret(Row{Int}, number)\nend\n", taken = "Row{Float64}", call = "make_one(Row, 1)", made = "Row{Int}")]

# `change` calls itself with its arguments in the other order, and `convert(T, second)` has a type that only the run knows.
write_row_program(version) = """
    # group main.gl
    $(version.definition)
    function take_row(value::$(version.taken))
        return value
    end

    function change(first::T, second::S)::Any where {T,S}
        if first isa Unsigned && second isa Signed
            return change(second, first)
        elseif first isa Signed && second isa Unsigned
            return convert(T, second)
        end
        return first
    end

    function make_one(type, first)
        return type(first)
    end

    function make_two(type, first, second)
        return type(first, second)
    end

    function make_three(type, first, second, third)
        return type(first, second, third)
    end

    function test_row()
        return typeof($(version.call)) === $(version.made) && change(0x01, 2) == 1
    end
    """

# The store of the program has an answer about the default constructor of each version. The next version has no such constructor.
@testset "an edit gives a struct another count of type parameters or of fields, in both servers" begin
    with_both_servers() do ask
        for version in [ROW_VERSIONS; reverse(ROW_VERSIONS)]
            answer = ask("set", "--whole", "--all"; input = write_row_program(version))
            @test contains(answer, "\"errors\": [], \"blocked_count\": 0") && contains(answer, "\"passed\": 1, \"problems\": []")
        end
    end
end

@testset "a running instance calls the constructors of its program" begin
    mktempdir() do folder
        with_new_server(folder) do send
            ask(command...; input = "") = read_json_answer(send(command...; input))
            @test ask("set", "main"; input = TYPE_PROGRAM)["code"] == 0
            @test ask("start", "main", "a")["code"] == 0
            show_value(code) = (answer = ask("evaluate", "a", code); (answer["code"], get(answer, "value", get(answer, "reason", ""))))
            @test first(show_value("types = Any[Label, Size]")) == 0
            @test show_value("kind = Label") == (0, "Label")
            @test show_value("make_item(types[1], \"b\")") == (0, "Label(\"b\")")
            @test show_value("make_item(types[2], 2.0)") == (0, "Size(2)")
            @test show_value("make_item(types[1], 1)") == (1, "no method changes a value of Int64 into String")
            @test ask("set", "main"; input = "function Label(value::Int)\n    return Label(string(\"number \", value))\nend\n")["code"] == 0
            @test ask("update", "a")["code"] == 0
            @test show_value("make_item(types[1], 1)") == (0, "Label(\"number 1\")")
            @test show_value("kind(1)") == (0, "Label(\"number 1\")")
            # The type of a value that only the run knows stays in a variable too.
            @test show_value("more = Any[typeof(make_item(types[1], 1))]") == (0, "Any[Label]")
            @test ask("set", "main"; input = "function Label(value::Bool)\n    return Label(string(\"flag \", value))\nend\n")["code"] == 0
            @test ask("update", "a")["code"] == 0
            @test show_value("more[1](true)") == (0, "Label(\"flag true\")")
            # The reason of a call that no constructor takes names the type and the types of the values.
            @test ask("set", "main"; input = "function make_keyed(type, values...; options...)\n    return type(values...; options...)\nend\n")["code"] == 0
            @test ask("update", "a")["code"] == 0
            for (code, call) in ["make_two(Size, 1, 2)" => "Size(::Int64, ::Int64)", "make_two(Box, 1, \"a\")" => "Box(::Int64, ::String)", "make_two(Box{Int}, 1, [2])" => "Box{Int64}(::Int64, ::Vector{Int64})",
                                 "types[2]()" => "Size()", "make_keyed(Size)" => "Size()", "make_keyed(Size, 1; wrong = 'a')" => "Size(::Int64; wrong::Char)"]
                @test show_value(code) == (1, "no method fits the call $call")
            end
            @test ask("stop", "a")["code"] == 0
        end
    end
end

# The call with a list of more than 12 values goes to the entry of the type for each count of values.
const WIDE_PROGRAM = """
    struct Wide
        a1::Int
        a2::Int
        a3::Int
        a4::Int
        a5::Int
        a6::Int
        a7::Int
        a8::Int
        a9::Int
        a10::Int
        a11::Int
        a12::Int
        a13::Int
        a14::String
    end
    function make_all(type, values)
        return type(values...)
    end
    function make_values(last)
        return Any[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, last]
    end
    """

@testset "a running instance calls a constructor for more than 12 values with a list, before and after its edit" begin
    mktempdir() do folder
        with_new_server(folder) do send
            ask(command...; input = "") = read_json_answer(send(command...; input))
            @test ask("set", "main"; input = WIDE_PROGRAM)["code"] == 0
            @test ask("start", "main", "a")["code"] == 0
            show_value(code) = (answer = ask("evaluate", "a", code); (answer["code"], get(answer, "value", get(answer, "reason", ""))))
            set_text(text) = (ask("set", "main"; input = text)["code"], ask("update", "a")["code"])
            @test show_value("make_all(Wide, make_values(\"b\")).a14") == (0, "\"b\"")
            @test show_value("make_all(Wide, make_values(14))") == (1, "no method changes a value of Int64 into String")
            @test show_value("make_all(Wide, Any[make_values(1)..., 2])") == (1, "no method fits the call Wide($(join(fill("::Int64", 15), ", ")))")
            @test set_text("function Wide(a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14::Int)\n    return Wide(a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, string(\"number \", a14))\nend\n") == (0, 0)
            @test show_value("make_all(Wide, make_values(14)).a14") == (0, "\"number 14\"")
            # The edit gives a function its first method for so many values.
            @test show_value("make_all(make_values, make_values(1))") == (1, "no method fits the call of typeof(make_values) with 14 values")
            @test set_text("function make_values(a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14)\n    return a1 + a14\nend\n") == (0, 0)
            @test show_value("make_all(make_values, make_values(1))") == (0, "2")
            @test ask("stop", "a")["code"] == 0
        end
    end
end

# No program can call the type of the box of a variable that a closure shares, so neither a test nor the code of a request needs a constructor of it. The type of this box, `Vector{<:Vertex}`, is
# no value, and the own conversion needs it as one.
const SHARED_PROGRAM = """
    struct Plain
        size::Int
    end
    struct Vertex{A}
        first::A
    end
    struct Listed
        items::Vector{Any}
    end
    function Base.convert(type::Type{V}, list::Listed)::Any where {V<:AbstractVector}
        return [item for item in list.items]
    end
    function open_value(value)::Any
        return value
    end
    function copy_plain(item)
        return typeof(item)(item.size + 1)
    end
    function pass_list(list::Vector{<:Vertex})
        return list
    end
    function share_list(items)
        found = pass_list(items)
        read(place) = found[place].first.size
        found = pass_list([Vertex(copy_plain(item.first)) for item in items])
        return open_value(read)(1)
    end
    function test_shared()
        return share_list([Vertex(Plain(5))]) == 6
    end
    """

@testset "a test and a request run a closure that shares a variable whose type is no value" begin
    mktempdir() do folder
        with_new_server(folder) do send
            ask(command...; input = "") = read_json_answer(send(command...; input))
            @test contains(last(send("set", "main"; input = SHARED_PROGRAM)), "\"passed\": 1")
            @test ask("start", "main", "a")["code"] == 0
            @test ask("evaluate", "a", "test_shared()")["value"] == "true"
            @test ask("stop", "a")["code"] == 0
        end
    end
end

# An answer about a constructor that nothing calls costs time in each edit, and it can name a caller that the program does not have.
@testset "the store has no answer about the constructors of a type as a value until the program calls such a type" begin
    folder = mktempdir()
    with_new_server(folder) do send
        set(text) = last(send("set", "main"; input = text))
        list_blocks() = [String(name) for (name,) in run_store_query(folder, """SELECT DISTINCT text FROM states JOIN texts ON number = question / 64
                                                                                WHERE question % 64 = ? AND text LIKE 'calls %' AND text NOT LIKE 'calls of %'""", Giulia.CompilerInJulia.ASK_CODE)]
        answer = set("struct Label\n    text::String\nend\nfunction is_label(type)\n    return type === Label\nend\nfunction test_type()\n    return is_label(Label)\nend\n")
        @test contains(answer, "\"passed\": 1") && list_blocks() == []
        # The edit brings the first call, and the definition that has the type as a value is another one.
        answer = set("function make_item(type, value)\n    return type(value)\nend\n")
        @test contains(answer, "\"errors\": []") && length(list_blocks()) == 1
        # The type of an open value can be each type with a description.
        answer = set("function copy_item(item)\n    return typeof(item)(item.text)\nend\nfunction test_copy()\n    return copy_item(Label(\"a\")) == Label(\"a\")\nend\n")
        @test contains(answer, "\"passed\": 2") && length(list_blocks()) > 1
    end
end

# The first edit of a branch checks each definition, so none waits for a walk over the whole program. Such a walk asks for more codes, and each code in the store costs time in the next edits.
@testset "a branch without a method before the edit gets no code that only a walk over the whole program asks for" begin
    text = """
        struct Label
            text::String
        end
        function is_label(type)
            return type === Label
        end
        function make_item(type, value)
            return type(value)
        end
        """
    other = "function get_one()\n    return 1\nend\n"
    list_marks(folder) = [String(name) for (name,) in run_store_query(folder, "SELECT DISTINCT text FROM states JOIN texts ON number = question / 64 WHERE question % 64 = ? AND text LIKE 'calls of %'",
                                                                      Giulia.CompilerInJulia.ASK_CODE)]
    is_good(answer) = first(answer) == 0 && contains(last(answer), "\"errors\": []")
    # The first edit, an edit after a deletion of each definition, and a merge into a branch whose definitions are all deleted.
    for steps in ([("set", "main") => text], [("set", "main") => other, ("delete", "main", "get_one") => "", ("set", "main") => text],
                  [("branch", "other", "main") => "", ("set", "other") => other, ("delete", "other", "get_one") => "", ("set", "main") => text, ("merge", "main", "other") => ""])
        folder = mktempdir()
        with_new_server(folder) do send
            @test all(command[1] == "branch" ? first(send(command...; input)) == 0 : is_good(send(command...; input)) for (command, input) in steps)
            @test list_marks(folder) == []
        end
    end
end

# The plan of the tests asks for the constructors after the write of the edit. The process that runs the tests stores these answers with the results, so a server that starts later does not compute them again.
@testset "a server that starts after an edit takes the codes that the tests of the edit needed from the store" begin
    text = """
        struct Label
            text::String
        end
        function make_item(type, value)
            return type(value)
        end
        function test_item()
            type::Any = Label
            return make_item(type, "a") isa Label
        end
        """
    folder = mktempdir()
    code = Giulia.CompilerInJulia.ASK_CODE
    send_edit(input) = with_new_server(send -> send("set", "main"; input), folder)
    list_codes(table) = run_store_query(folder, "SELECT texts.text, $table.answer FROM $table JOIN texts ON texts.number = question / 64 WHERE question % 64 = $code AND texts.text LIKE 'calls of %'")
    @test first(send_edit(text)) == 0
    @test isempty(list_codes("states"))
    records = list_codes("records")
    @test !isempty(records)
    # Each answer gets a text that no server computes: when the next state has it, the answer comes from the store.
    changed = map(records) do (name, answer)
        run_store_query(folder, "INSERT INTO texts (hash, text) SELECT 0, text || '; from the store' FROM texts WHERE number = $answer")
        number = only(run_store_query(folder, "SELECT MAX(number) FROM texts"))[1]
        run_store_query(folder, "UPDATE records SET answer = $number WHERE answer = $answer AND question % 64 = $code")
        return [name, number]
    end
    # The first edit after the start has the plan that reads the answers, and the second one writes their states.
    with_new_server(folder) do send
        for name in ("test_other", "test_last")
            @test first(send("set", "main"; input = "function $name()\n    type::Any = Label\n    return make_item(type, \"b\") isa Label\nend\n")) == 0
        end
    end
    @test sort(list_codes("states")) == sort(changed)
    # An edit that the branch refuses because of its tests leaves records too. The same edit again finds them, and `collect` deletes them.
    with_new_server(folder) do send
        @test first(send("set", "main"; input = "struct Other{T}\n    part::T\nend\n")) == 0
        @test first(send("branch-settings", "main", "tests=no-worse")) == 0 && first(send("collect")) == 0
        count_records() = only(only(run_store_query(folder, "SELECT COUNT(*) FROM records")))
        function refuse_edit()
            code, answer = send("set", "main"; input = "function test_item()\n    type::Any = Other\n    return make_item(type, 1) isa Label\nend\n")
            return code == 1 && contains(answer, "\"refused\"")
        end
        kept = count_records()
        @test refuse_edit() && count_records() > kept
        refused = count_records()
        @test refuse_edit() && count_records() == refused
        @test first(send("collect")) == 0 && count_records() == kept
    end
    @test list_missing_readers(folder) == []
end

const LIBRARY_TYPES = """
    function open_value(value)::Any
        return value
    end

    struct Label
        text::String
    end

    struct Size
        count::Int
    end

    struct Empty
    end

    struct Two{A,B}
        first::A
        second::B
    end

    function show_count(value)::String
        return string(value)
    end
    """
const LIBRARY_TYPE_CALLS = [
    "map(Label, (\"a\", \"b\"))", "map(open_value(Label), (\"a\", \"b\"))", "foreach(Size, [1, 2])", "foreach(open_value(Size), [1, 2])", "foldl(Pair, [1, 2, 3])", "foldl(open_value(Pair), [1, 2, 3])", "foldl(Two, [1, 2, 3])",
    "foldr(Pair, [1, 2, 3])", "foldr(open_value(Two), [1, 2, 3])", "foldr(Two, [1, 2]; init = nothing)", "reduce(Two, [1, 2, 3])", "reduce(open_value(Two), [1, 2, 3])", "mapreduce(Size, Two, [1, 2])",
    "mapreduce(open_value(Size), open_value(Two), [1, 2])", "mapreduce(Float64, +, [1, 2])", "sum(Float64, [1, 2])", "sum(open_value(Float64), [1, 2])", "sum(Int, [1.0, 2.0])", "sum(Float64, (item for item in [1, 2]))",
    "maximum(Float64, [1, 2])", "minimum(open_value(Float64), [1, 2])", "extrema(Float64, [1, 2])", "argmax(Float64, [1, 3, 2])", "ntuple(Size, 3)", "ntuple(open_value(Size), 3)", "unique(Float64, [1, 1, 2])",
    "\"a\" |> Label", "\"a\" |> open_value(Label)", "(Label ∘ show_count)(1)", "(show_count ∘ Size)(1)", "(open_value(Label) ∘ show_count)(1)", "(Label ∘ show_count) isa Function", "sort([3, 1, 2]; by = Float64)",
    "sort([3, 1, 2]; by = open_value(Float64))", "sortperm([3, 1, 2]; by = Float64)", "issorted([3, 1, 2]; by = Float64)", "searchsortedfirst([1, 2, 3], 2; by = Float64)", "get(Empty, Dict(\"a\" => 1), \"b\")",
    "get(open_value(Empty), Dict(\"a\" => 1), \"b\")", "get(Empty, Dict(\"a\" => 1), \"a\")", "get!(Empty, Dict{String,Empty}(), \"b\")", "get!(open_value(Empty), Dict{String,Any}(), \"b\")", "asyncmap(Float64, [1, 2])"]

@testset "a function of the library takes a type where it takes a function" begin
    result = with_library_case((send, _) -> compare_case(send, LIBRARY_TYPES * make_text_functions(["repr($call)" for call in LIBRARY_TYPE_CALLS]), ["run_$index" for index in eachindex(LIBRARY_TYPE_CALLS)]), "TypeInLibrary")
    @test result.differences == []
end
