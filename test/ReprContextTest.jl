# The function `repr` with its keyword `context`, compared with stock Julia. The language computes `repr(value)` and a context that is an `IO`, and a method of the library takes each other context.

load_helpers("LibraryCalls")

const REPR_TEXT = """
    struct Plate
        width::Float64
    end

    function keep(value)::Any
        return value
    end

    function forward(f, values...; options...)
        return f(values...; options...)
    end

    function describe(value)::String
        return invokelatest(repr, value; context = :limit => true)
    end

    """

const LONG_LIST = "collect(1:100)"
const REPR_BODIES = [
    # A context of each form, with a known and with an open value.
    (write_body("repr($value; context = $context)") for value in (LONG_LIST, "keep($LONG_LIST)", "Plate(1.23456789)", "keep(2.3456789)", "\"a\\nb\"")
     for context in (":limit => true", ":compact => true", "(:compact => true, :limit => true)", "keep(:limit => true)", "nothing", "IOContext(IOBuffer(), :limit => true)", "keep(IOContext(IOBuffer(), :compact => true))"))...,
    # The function as a value, and a call by another function.
    (write_body(call) for call in ("invokelatest(repr, $LONG_LIST; context = :limit => true)", "invokelatest(keep(repr), keep($LONG_LIST); context = :limit => true)", "describe(keep(Any[1.5, \"x\", nothing]))",
                                   "forward(repr, keep($LONG_LIST); context = IOContext(IOBuffer(), :limit => true))", "forward(repr, keep('a'); context = nothing)", "forward(repr, keep(Plate(4.0)))",
                                   "repr(keep('a'))", "join(map(repr, Any[1, \"x\"]), \",\")", "applicable(repr, 3)", "applicable(repr)",
                                   "invokelatest(sprint, show, keep($LONG_LIST); context = (:limit => true, :displaysize => (20, 100)))"))...,
    "f = repr\nreturn f(Plate(3.0); context = :compact => true)",
    # A value that is no context, and another count of values.
    "forward(repr, 3; context = 5)\nreturn \"no exception\"", "forward(repr, 3, 4, 5; context = :limit => true)\nreturn \"no exception\""]

@testset "a context of `repr`" begin
    @testset "the text is that of stock Julia" begin
        # The text of a `MethodError` names a function that `sprint` calls, which is another one in Julia.
        forget(text) = first(split(text, ": no method matching "))
        @test compare_bodies(CALL_LIBRARY, REPR_TEXT, REPR_BODIES; forget) == []
    end

    @testset "a method of `repr` takes each value, and only with a keyword" begin
        get_messages(text) = Compiler.read_definitions(text, Compiler.make_program().names).error_messages
        message = "the language computes each `repr` without a keyword, so a method of it takes each value and needs a keyword without a default value, as in `function Base.repr(value; context)`"
        for head in ("value", "value; context = nothing", "value::Int; context", "value, other; context", "; context", "values...; context", "value::T; context) where {T")
            tail = endswith(head, "{T") ? "}" : ")"
            @test message in get_messages("function Base.repr($head$tail\n    return \"x\"\nend")
        end
        @test get_messages("function Base.repr(value; context)::String\n    return \"x\"\nend") == []
    end
end
