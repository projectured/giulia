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
