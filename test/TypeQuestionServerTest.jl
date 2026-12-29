# The questions about types in the store and in each kind of run: what a new name, a new type and a new method compile and repeat, what the commands show, and what an
# instance, `giulia run` and an executable find.

load_helpers("InstanceUse", "NewServerUse", "ServerUse")

const TYPE_STORE_PROGRAM = """
    abstract type Format end
    struct JsonFormat <: Format end
    struct YamlFormat <: Format end
    struct TextFormat <: Format end
    abstract type Shape end
    struct Color
        size::Int
    end
    function get_extensions(format::YamlFormat)
        return ".yaml"
    end
    function get_extensions(format::JsonFormat)
        return ".json"
    end
    function get_type_name(value)
        return nameof(typeof(value))
    end
    function list_formats()
        text = ""
        for type in list_argument_types(get_extensions, 1)
            text = string(text, type, " ")
        end
        return text
    end
    function count_below(type::DataType)
        return length(subtypes(type))
    end
    function test_color()
        return Color(3).size == 3
    end
    function test_name()
        return nameof(Color) === :Color
    end
    function test_found_name()
        return get_type_name(Color(3)) === :Color
    end
    function test_function_name()
        return nameof(get_extensions) === :get_extensions
    end
    function test_formats()
        return list_formats() == "JsonFormat YamlFormat "
    end
    function test_extension()
        return get_extensions(JsonFormat()) == ".json"
    end
    function test_subtypes()
        return length(subtypes(Format)) == 3
    end
    function test_found_subtypes()
        return count_below(supertype(typeof(Any[JsonFormat()][1]))) == 3
    end
    function test_shapes()
        return length(subtypes(Shape)) == 0
    end
    function test_below()
        return typeof(Any[JsonFormat()][1]) <: Format
    end
    """

"The count of the blocks that a request compiled, the count of the tests that it ran, and the names of the tests that did not pass."
function find_work(answer)
    counts = match(r"\"compiled_count\": (\d+), \"ran_count\": (\d+)", answer)
    return parse(Int, counts[1]), parse(Int, counts[2]), [String(name[1]) for name in eachmatch(r"\"test\": \"(test_\w+)\(\)\", \"outcome\"", answer)]
end

"The names of the tests that a request ran after a new name. The new name compiles nothing."
function find_repeated_tests(answer)
    @test contains(answer, "\"compiled\": []")
    return [String(name[1]) for name in eachmatch(r"\"(test_\w+)\(\)\"", match(r"\"ran\": \[(.*?)\]", answer)[1])]
end

@testset "an edit repeats only the tests that asked for the name or for the list" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = TYPE_STORE_PROGRAM), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 10,")
        rename_and_test(old, new) = (ask("rename", old, new); find_repeated_tests(ask("test")))
        @test rename_and_test("Color", "Paint") == ["test_found_name", "test_name"]
        @test contains(ask("explain", "test_found_name()"), "a name in a text of the run changed: Color is now Paint\", \"last_calls\": [{\"call\": \"get_type_name(Paint(3))\", \"result\": \":Paint\"}]")
        @test rename_and_test("Paint", "Color") == []
        @test rename_and_test("get_extensions", "list_extensions") == ["test_function_name"]
        @test rename_and_test("list_extensions", "get_extensions") == []
        # A new method makes one new list, and no code of a caller. The old methods give the old results.
        @test find_work(ask("set"; input = "function get_extensions(format::TextFormat)\n    return \".txt\"\nend\n")) == (1, 1, ["test_formats"])
        @test contains(ask("explain", "test_formats()"),
                       "\"first_difference\": {\"call\": \"list_formats()\", \"place\": \"result, at byte 12\", \"before\": \"\\\"JsonFormat YamlFormat \\\"\", \"now\": \"\\\"JsonFormat TextFormat YamlFormat \\\"\"")
        @test find_work(ask("delete", "get_extensions(TextFormat)")) == (0, 0, [])
        # A new type makes its description and one new list, for a type in the text and for one that only the run knows.
        @test find_work(ask("set"; input = "struct XmlFormat <: Format end\n")) == (2, 2, ["test_found_subtypes", "test_subtypes"])
        @test contains(ask("explain", "test_found_subtypes()"), "\"first_difference\": {\"call\": \"count_below(Format)\", \"place\": \"result\", \"before\": \"3\", \"now\": \"4\"")
        @test find_work(ask("delete", "XmlFormat")) == (0, 0, [])
        @test find_work(ask("set"; input = "struct Ring <: Shape end\n")) == (2, 1, ["test_shapes"])
        # The type moves from one list to another one, and a list has no type with an error.
        @test find_work(ask("set"; input = "struct Ring <: Format end\n")) == (2, 2, ["test_found_subtypes", "test_subtypes"])
        answer = ask("set"; input = "struct Ring <: Format\n    size::Missing\nend\n")
        @test contains(answer, "\"errors\": [{\"slot\": \"Ring\"") && find_work(answer)[3] == []
        ask("delete", "Ring")
        # The lists have the order of the names of now.
        @test rename_and_test("JsonFormat", "ZsonFormat") == ["test_formats", "test_found_subtypes", "test_subtypes"]
        @test contains(ask("explain", "test_formats()"), "a name in a text of the run changed: JsonFormat is now ZsonFormat") && rename_and_test("ZsonFormat", "JsonFormat") == []
        # A question that ends the run is the place of the end.
        ask("set"; input = "function get_above(value)\n    return supertype(typeof(value))\nend\nfunction test_above()\n    return get_above([1]) === Any\nend\n")
        @test contains(ask("explain", "test_above()"), "\"expression\": \"supertype(typeof(value))\"")
    end
end

const FUNCTION_TYPE_PROGRAM = """
    function make_step(size::Int)
        return step -> size + step
    end
    function get_type_name(value)
        return string(nameof(typeof(value)))
    end
    function test_closure()
        return get_type_name(make_step(1)) == "#closure 1 of make_step"
    end
    function test_known()
        return nameof(typeof(make_step(1))) === Symbol("#closure 1 of make_step")
    end
    function test_function()
        return get_type_name(get_type_name) == "#get_type_name"
    end
    function test_call()
        return make_step(1)(2) == 3
    end
    function show_names(arguments::Vector{String})
        println(get_type_name(make_step(1)), ", ", get_type_name(get_type_name), ", ", nameof(typeof(make_step(1))))
        return 0
    end
    """

@testset "a test that asked for the name of the type of a function runs again when the name changes" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = FUNCTION_TYPE_PROGRAM), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 4,")
        rename_and_test(old, new) = (ask("rename", old, new); find_repeated_tests(ask("test")))
        @test rename_and_test("make_step", "make_stride") == ["test_closure", "test_known"] && rename_and_test("make_stride", "make_step") == []
        @test rename_and_test("get_type_name", "find_type_name") == ["test_function"] && rename_and_test("find_type_name", "get_type_name") == []
        # A closure before it comes and goes.
        make_step_with(line) = "function make_step(size::Int)\n    $(line)return step -> size + step\nend\n"
        @test find_work(ask("set"; input = make_step_with("first = () -> size\n    first()\n    ")))[3] == ["test_closure", "test_known"]
        @test find_work(ask("set"; input = make_step_with("")))[3] == []
    end
end

@testset "the type of a function has the same name in each store, in an instance and in an executable" begin
    names = "#closure 1 of make_step, #get_type_name, #closure 1 of make_step"
    for seed in (1, 2)
        mktempdir() do folder
            with_new_server(folder; seed) do send
                @test contains(last(send("set", "main"; input = FUNCTION_TYPE_PROGRAM)), "\"tests\": {\"passed\": 4,")
                ask_json(send, "start", "main", "a")
                @test ask_json(send, "evaluate", "a", "show_names([\"\"])")["output"] == "$names\n"
                @test ask_json(send, "evaluate", "a", "kept = Any[make_step(1)][1]; get_type_name(kept)")["value"] == "\"#closure 1 of make_step\""
                send("rename", "main", "make_step", "make_stride")
                @test ask_json(send, "update", "a")["code"] == 0
                @test ask_json(send, "evaluate", "a", "get_type_name(kept)")["value"] == "\"#closure 1 of make_stride\""
                path = joinpath(folder, "show-names")
                @test first(send("build", "main", "show_names(Vector{String})", path)) == 0
                @test read(`$path`, String) == replace(names, "make_step" => "make_stride") * "\n"
                send("stop", "a")
            end
        end
    end
end

# The types right below a type are an input of the compiler. A compiler from before `subtypes` did not give it.
@testset "a check by another compiler finds the types below each type again" begin
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            @test contains(last(send("set", "main"; input = TYPE_STORE_PROGRAM)), "\"passed\": 10,")
        end
        database = Giulia.open_database(joinpath(folder, "store.sqlite"))
        try
            Giulia.run_query!(database, "DELETE FROM states WHERE question % 64 = ?", Giulia.CompilerInJulia.ASK_SUBTYPES)
        finally
            Giulia.close_database!(database)
        end
        with_new_server(folder; seed = 1, settings = "copy limit=0") do send
            answer = last(send("set", "main"; input = "struct XmlFormat <: Format end\n"))
            @test contains(answer, "\"errors\": []") && find_work(answer)[3] == ["test_found_subtypes", "test_subtypes"]
        end
    end
end

const TYPE_RUN_PROGRAM = """
    abstract type Format end
    struct JsonFormat <: Format end
    struct YamlFormat <: Format end
    function read_format(format::JsonFormat, depth::Int)
        return depth
    end
    function describe(type::DataType)
        text = string(nameof(type), " below ", nameof(supertype(type)), ":")
        if isabstracttype(type)
            for subtype in subtypes(type)
                text = string(text, " ", subtype)
            end
        end
        for argument in list_argument_types(read_format, 1)
            text = string(text, ", ", argument)
        end
        return text
    end
    function describe_all(arguments::Vector{String})
        println(describe(typeof(Any[JsonFormat()][1])))
        println(describe(supertype(typeof(Any[JsonFormat()][1]))))
        return 0
    end
    """

@testset "an instance and an executable find the names and the lists of types" begin
    mktempdir() do folder
        with_new_server(folder) do send
            @test first(send("set", "main"; input = TYPE_RUN_PROGRAM)) == 0
            ask_json(send, "start", "main", "a")
            describe(answer) = get(answer, "value", get(answer, "reason", answer))
            evaluate(codes...) = [describe(ask_json(send, "evaluate", "a", code)) for code in codes]
            @test evaluate("describe(JsonFormat)", "describe(Format)", "subtypes(Format)", "nameof(read_format)", "list_argument_types(read_format, 2)", "YamlFormat <: Format") ==
                  ["\"JsonFormat below Format:, JsonFormat\"", "\"Format below Any: JsonFormat YamlFormat, JsonFormat\"", "Any[JsonFormat, YamlFormat]", ":read_format", "DataType[Int64]", "true"]
            send("rename", "main", "JsonFormat", "ZsonFormat")
            send("set", "main"; input = "struct TextFormat <: Format end\nfunction read_format(format::TextFormat, name::String)\n    return 1\nend\n")
            @test ask_json(send, "update", "a")["code"] == 0
            @test evaluate("describe(Format)", "subtypes(Format)") ==
                  ["\"Format below Any: TextFormat YamlFormat ZsonFormat, TextFormat, ZsonFormat\"", "Any[TextFormat, YamlFormat, ZsonFormat]"]
            path = joinpath(folder, "describe-all")
            @test first(send("build", "main", "describe_all(Vector{String})", path)) == 0
            @test read(`$path`, String) == "ZsonFormat below Format:, TextFormat, ZsonFormat\nFormat below Any: TextFormat YamlFormat ZsonFormat, TextFormat, ZsonFormat\n"
            send("stop", "a")
        end
    end
end

const UNION_PRINT_PROGRAM = """
    $(join(("struct $name\n    size::Int\nend\n" for name in ("Fern", "Beta", "Dune", "Alpha", "Echo", "Crow"))))
    struct Box{T}
        item::T
    end
    function show_plants()
        return string(Union{Fern,Beta,Nothing,Dune,Alpha,Echo,Crow})
    end
    function show_type(value)
        return string(typeof(value))
    end
    function list_plants()
        return string(show_type(Union{Fern,Beta,Nothing,Dune,Alpha,Echo,Crow}[]), " ", show_type(Box{Union{Beta,String,Alpha}}(Beta(1))))
    end
    function print_plants(arguments::Vector{String})
        println(show_plants(), " ", list_plants())
        return 0
    end
    function test_plants()
        return show_plants() == "Union{Nothing, Alpha, Beta, Crow, Dune, Echo, Fern}"
    end
    function test_list()
        return list_plants() == "Vector{Union{Nothing, Alpha, Beta, Crow, Dune, Echo, Fern}} Box{Union{Alpha, Beta, String}}"
    end
    """

# A struct has a random number in the store, and a new number in each new store. The order of six numbers is that of the six names in one of 720 stores.
@testset "the print of a union has the order of the names of now" begin
    mktempdir() do folder
        with_new_server(folder) do send
            @test contains(last(send("set", "main"; input = UNION_PRINT_PROGRAM)), "\"tests\": {\"passed\": 2,")
            ask_json(send, "start", "main", "a")
            evaluate(codes...) = [get(answer, "value", answer) for answer in (ask_json(send, "evaluate", "a", code) for code in codes)]
            @test evaluate("show_plants()", "list_plants()") ==
                  ["\"Union{Nothing, Alpha, Beta, Crow, Dune, Echo, Fern}\"", "\"Vector{Union{Nothing, Alpha, Beta, Crow, Dune, Echo, Fern}} Box{Union{Alpha, Beta, String}}\""]
            # A new name that keeps the order compiles nothing, and one that changes the order gives the new order.
            send("rename", "main", "Crow", "Cress")
            @test find_repeated_tests(last(send("test", "main"))) == ["test_list", "test_plants"]
            send("rename", "main", "Alpha", "Zinnia")
            send("test", "main")
            @test ask_json(send, "update", "a")["code"] == 0
            shown = "Vector{Union{Nothing, Beta, Cress, Dune, Echo, Fern, Zinnia}} Box{Union{Beta, String, Zinnia}}"
            @test evaluate("show_plants()", "list_plants()") == ["\"Union{Nothing, Beta, Cress, Dune, Echo, Fern, Zinnia}\"", "\"$shown\""]
            path = joinpath(folder, "print-plants")
            @test first(send("build", "main", "print_plants(Vector{String})", path)) == 0
            @test read(`$path`, String) == "Union{Nothing, Beta, Cress, Dune, Echo, Fern, Zinnia} $shown\n"
            send("stop", "a")
        end
    end
end

# The text of `@NamedTuple{a::Int64}` in the compiler is `NamedTuple{:a,Tuple{Int}}`, and this text gives the type its place in a union. The first types stand in the program. The
# others are only there in the run, which makes them from the types of the values.
@testset "a union has one order for a type of the program and for a type that the run makes" begin
    text = """
        struct Zebra
            size::Int
        end
        struct Alpha
            size::Int
        end
        struct Moth
            size::Int
        end
        struct Box{T}
            item::T
        end
        function hide(value)::Any
            return value
        end
        function list_names()
            return [string(Vector{Union{@NamedTuple{a::Float64},Float64}}), string(Vector{Union{@NamedTuple{b::Bool,a::Float64},Nothing,Box{Int}}}),
                string(Union{@NamedTuple{b::Int},@NamedTuple{a::Int,c::Int}}), string(Union{Zebra,Tuple{Int,Int,Int,Int,Int},Alpha,String}),
                string(Union{@NamedTuple{a::Zebra},Zebra,Alpha}), string(Union{Box{Union{Zebra,Alpha}},Box{Union{Moth,Alpha}},Box{Int}})]
        end
        function name_type(value)
            return string(typeof(value))
        end
        function list_made_names(first::T, second::S, third::R) where {T,S,R}
            return [name_type(Union{@NamedTuple{a::T},T}[]), name_type(Union{@NamedTuple{b::Bool,a::T},Nothing,Box{T}}[]),
                name_type(Union{@NamedTuple{b::T},@NamedTuple{a::T,c::T}}[]), name_type(Union{S,Tuple{T,T,T,T,T},R,String}[]),
                name_type(Union{@NamedTuple{a::T},S,R}[]), name_type(Union{Box{Union{S,R,T}},Box{Union{Moth,R,T}},Box{T}}[])]
        end
        function test_names()
            return list_names() == ["Vector{Union{Float64, @NamedTuple{a::Float64}}}", "Vector{Union{Nothing, Box{Int64}, @NamedTuple{b::Bool, a::Float64}}}",
                "Union{@NamedTuple{a::Int64, c::Int64}, @NamedTuple{b::Int64}}", "Union{Alpha, String, NTuple{5, Int64}, Zebra}",
                "Union{Alpha, @NamedTuple{a::Zebra}, Zebra}", "Union{Box{Int64}, Box{Union{Alpha, Moth}}, Box{Union{Alpha, Zebra}}}"]
        end
        function test_made_names()
            return list_made_names(hide(Float32(1)), hide(Zebra(1)), hide(Alpha(1))) == ["Vector{Union{Float32, @NamedTuple{a::Float32}}}",
                "Vector{Union{Nothing, Box{Float32}, @NamedTuple{b::Bool, a::Float32}}}", "Vector{Union{@NamedTuple{a::Float32, c::Float32}, @NamedTuple{b::Float32}}}",
                "Vector{Union{Alpha, String, NTuple{5, Float32}, Zebra}}", "Vector{Union{Alpha, @NamedTuple{a::Float32}, Zebra}}",
                "Vector{Union{Box{Float32}, Box{Union{Alpha, Float32, Moth}}, Box{Union{Alpha, Float32, Zebra}}}}"]
        end
        """
    with_new_server(mktempdir()) do send
        # Each new branch gives the structs other long numbers.
        for index in 1:6
            branch = index == 1 ? "main" : "copy$index"
            index == 1 ? send("branch", "empty", "main") : send("branch", branch, "empty")
            answer = last(send("set", branch, "--all"; input = text))
            @test contains(answer, "\"tests\": {\"passed\": 2,")
        end
    end
end

# The first slot of a store has the number 1, and the server in Julia gives it to a type by chance. A type in braces has a number for the name before the braces too, and `AbstractArray` has
# no slot there.
@testset "each type of a program can have the first number of a slot" begin
    program = """
        abstract type Shape{S} end
        struct Label
            size::Int
        end
        struct Couple{S,T} <: Shape{S}
            first::S
            second::T
        end
        mutable struct Row{T}
            item::T
        end
        function hide(value::Any)::Any
            return value
        end
        function make_open_couples(::T) where {T}
            return Couple{T}[]
        end
        function make_couple(first::S, second::T) where {S,T}
            return Couple{S,T}(first, second)
        end
        function make_row(item::T) where {T}
            return Row{T}(item)
        end
        function get_part(::Vector{T}) where {T}
            return T
        end
        function name_kind(::AbstractArray{T,1}) where {T}
            return "array"
        end
        function name_kind(::Shape{S}) where {S}
            return "shape"
        end
        function name_kind(::Row{T}) where {T}
            return "row"
        end
        """
    tests = """
        function test_open_field()
            return fieldtype(get_part(make_open_couples(hide(Label(1))))::Type, :second) === Int
        end
        function test_kinds()
            return [name_kind(hide(value)) for value in (make_couple(hide(Label(1)), hide(2)), make_row(hide(Label(1))), [Label(1)], [1])] == ["shape", "row", "array", "array"]
        end
        function test_types()
            return !(make_couple(hide(Label(1)), hide(2)) isa AbstractArray) && !(make_row(hide(Label(1))) isa AbstractVector) && hide([Label(1)]) isa AbstractArray{Label}
        end
        function test_names()
            return string(typeof(make_couple(hide(Label(1)), hide(2)))) == "Couple{Label, Int64}" && string(typeof(make_open_couples(hide(Label(1))))) == "Vector{Couple{Label}}"
        end
        """
    for type in ("Shape", "Label", "Couple", "Row", "AbstractArray")
        answer = with_server() do server
            set(input) = ask_server(server, "set", "main"; input).text
            @test contains(set(program), "\"errors\": []")
            names = Giulia.get_branch_state!(server, "main").checked.program.names
            number = type == "AbstractArray" ? type : findfirst(==(type), names)
            @test Giulia.get_slot_number!(server.store, "type $number") == 1
            set(tests)
        end
        @test contains(answer, "\"passed\": 3, ") && contains(answer, "the language does not find the type of the field second of Couple{Label}, which leaves a type parameter open")
    end
end
