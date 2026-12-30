# A look at the joined branch of three changes: a constant with a value that the program computes, an own method of `convert` for the value of a place, and the list of the errors that leaves out the codes
# that no definition needs. Each part asks for a place where two or three of them meet:
#
#   1. the value of a constant whose computation needs an own `convert`, against stock Julia;
#   2. the errors of such a constant, also of one that nothing reads and of a place that only the run finds;
#   3. edits of the constant, of the `convert` and of what they need: the errors, the count of the blocked functions and the tests are those of a new server with the same text;
#   4. an instance that computed the constants before an edit of the `convert`: after an update it has the values of a new instance.
#
#   julia --project test/runtests.jl test/adversarial/ConstantWithOwnConvert.jl

load_helpers("CallComparison", "InstanceUse", "LanguageRun", "LanguageText", "NamedProgram", "NewServerUse", "ServerUse")

const MEETING_TYPES = """
    abstract type Length end
    struct Radius <: Length
        size::Int
    end
    struct Span
        low::Radius
        high::Radius
    end
    mutable struct Disc
        limit::Radius
        other::Any
    end
    mutable struct Mark
        name::String
    end
    struct Cell{T}
        value::T
    end
    """

const MEETING_FUNCTIONS = """
    function hide(value::Any)::Any
        return value
    end
    function give_radius(value)::Radius
        return value
    end
    function push_all(values::Vector{Int})
        items = Radius[]
        for value in values
            push!(items, value)
        end
        return items
    end
    function make_open_disc(disc::Any, value)
        disc.limit = value
        disc.other = value
        return disc
    end
    function make_open_cell(type::Any, value)
        return make_typed_cell(type, value)
    end
    function make_typed_cell(::Type{T}, value) where {T}
        return Cell{T}(value)
    end
    function make_typed_list(::Type{T}, value) where {T}
        return T[value, value]
    end
    """

# ------------------------------------------------------------------------------------------------------------------------------ 1. the values

const VALUE_PROGRAM = MEETING_TYPES * MEETING_FUNCTIONS * """
    const BASE = Radius(10)
    const MARK = Mark(string("a", 1))
    function Base.convert(::Type{Radius}, value::Int)
        return Radius(value + BASE.size)
    end
    function Base.convert(::Type{Radius}, value::String)
        return BASE
    end
    function Base.convert(::Type{Mark}, value::Int)
        return MARK
    end
    function Base.convert(::Type{Mark}, value::String)
        return Mark(value)
    end
    const FIRST::Radius = 1
    const SECOND::Radius = "x"
    const THIRD::Union{Nothing,Radius} = 1 + 2
    const OPEN::Radius = hide(2)
    const SPAN = Span(1, "x")
    const LIST = Radius[1, "x", Radius(3)]
    const DISC = make_open_disc(hide(Disc(Radius(0), nothing)), 4)
    const HIDDEN_DISC = make_open_disc(hide(Disc(Radius(0), nothing)), hide(4))
    const CELL = Cell{Radius}(5)
    const OPEN_CELL = make_open_cell(hide(Radius), hide(6))
    const OPEN_LIST = make_typed_list(Radius, hide(7))
    const PUSHED = push_all([1, 2, 3])
    const SAME::Mark = 1
    const MARKS = Mark[1, 2, "c"]
    const OPEN_MARKS = make_typed_list(Mark, hide(3))
    const NEW_MARKS = make_typed_list(Mark, hide("d"))
    const CHANGE = value -> give_radius(value)
    const CHANGES = Any[value -> give_radius(value), value -> push_all([value])[1]]
    const LATER::Radius = FIRST.size + SPAN.low.size
    """

const VALUE_CALLS = ["string(FIRST)", "string(SECOND, SECOND === BASE)", "string(THIRD)", "string(OPEN)", "string(SPAN)", "string(length(LIST), LIST[1], LIST[2], LIST[3])",
                     "string(DISC.limit, DISC.other)", "string(HIDDEN_DISC.limit, HIDDEN_DISC.other)", "string(CELL)", "string(OPEN_CELL)", "string(length(OPEN_LIST), OPEN_LIST[1], OPEN_LIST[2])",
                     "string(length(PUSHED), PUSHED[1], PUSHED[3])", "string(SAME === MARK, SAME.name)", "string(MARKS[1] === MARK, MARKS[2] === MARKS[1], MARKS[3] === MARK, MARKS[3].name)",
                     "string(OPEN_MARKS[1] === OPEN_MARKS[2], OPEN_MARKS[1] === MARK)", "string(NEW_MARKS[1] === NEW_MARKS[2], NEW_MARKS[1].name)", "string(CHANGE(1), CHANGE(\"x\"))",
                     "string(CHANGES[1](1), CHANGES[2](2))", "string(LATER)", "string(OPEN === OPEN, DISC === DISC, MARKS === MARKS)"]

@testset "the value of a constant that needs an own convert" begin
    @test find_call_differences(VALUE_PROGRAM, VALUE_CALLS) == []
    # The same with a search for free memory after each value.
    withenv("GIULIA_SEARCH_EACH" => "1", "GIULIA_CHECK_MEMORY" => "1") do
        @test find_call_differences(VALUE_PROGRAM, VALUE_CALLS) == []
    end
end

# ------------------------------------------------------------------------------------------------------------------------------ 2. the errors

"The slots and the messages of an answer, and the count of the blocked functions. A field has a number in a message while the type of its value is not known, and it depends on the edits before."
function read_state(answer)
    value = first(read_json_value(answer))
    read_all(name, keys...) = sort!([join((replace(string(get(item, key, "")), r"[₀-₉]+" => "") for key in keys), ": ") for item in something(get(value, name, nothing), [])])
    return (; errors = read_all("errors", "slot", "message"), blocked_count = get(value, "blocked_count", nothing))
end

"The outcome of each test of a branch, and the tests that can not run with the definition that has the error."
function read_tests(answer)
    contains(answer, "a fault in the server") && return [answer]
    value = first(read_json_value(answer))
    haskey(value, "error") && return [string(value["error"])]
    problems = [string(item["test"], ": ", item["outcome"]) for item in something(get(value, "problems", nothing), [])]
    blocked = [string(item["test"], " needs ", item["error_in"]) for item in something(get(value, "blocked", nothing), [])]
    return sort!([problems; blocked; "passed: $(get(value, "passed", nothing))"])
end

"The state of a new server that gets a whole program."
function find_new_state(text)
    return with_new_server(mktempdir()) do send
        answer = last(send("set", "main"; input = text))
        (read_state(answer)..., read_tests(last(send("test", "main", "--all"))))
    end
end

const ERROR_BASE = MEETING_TYPES * MEETING_FUNCTIONS
make_convert(body; type = "Int") = "function Base.convert(::Type{Radius}, value::$type)\n    $(replace(body, "\n" => "\n    "))\nend\n"

@testset "the errors of a constant with an own convert" begin
    cases = [
        "a print" => make_convert("println(\"loud\")\nreturn Radius(value)") * "const FIRST::Radius = 1\n",
        "a print, and the run finds the place" => make_convert("println(\"loud\")\nreturn Radius(value)") * "const DISC = make_open_disc(hide(Disc(Radius(0), nothing)), hide(4))\n",
        "a clock" => make_convert("return Radius(Int(time_ns()) + value)") * "const FIRST::Radius = 1\n",
        "a circle" => make_convert("return Radius(FIRST.size + value)") * "const FIRST::Radius = 1\n",
        "a circle of two" => make_convert("return Radius(SECOND.size + value)") * "const FIRST::Radius = 1\nconst SECOND::Radius = Radius(FIRST.size)\n",
        "an error in the method" => make_convert("return Radius(value.length)") * "const FIRST::Radius = 1\n",
        "an error in the method, and the run finds the place" => make_convert("return Radius(value.length)") * "const DISC = make_open_disc(hide(Disc(Radius(0), nothing)), hide(4))\n",
        "an error in the method, and only a closure needs it" => make_convert("return Radius(value.length)") * "const CHANGE = value -> give_radius(value)\n",
        "a method for each type with an error for one, and the run finds the place" =>
            "function Base.convert(::Type{T}, value::Int) where {T<:Length}\n    return T(value, value)\nend\nconst DISC = make_open_disc(hide(Disc(Radius(0), nothing)), hide(4))\n",
        "a method without a value" => make_convert("error(\"no\")") * "const FIRST::Radius = 1\n",
        "a value of another type" => make_convert("return \"text\"") * "const FIRST::Radius = 1\n",
        "no method for this value" => make_convert("return Radius(value)") * "const FIRST::Radius = \"text\"\n"]
    tests = "function test_first()\n    return hide(1) == 1\nend\n"
    reads = ["const FIRST" => "FIRST.size > 0", "const DISC" => "(DISC::Disc).limit.size > 0", "const CHANGE" => "(CHANGE(1)::Radius).size > 0"]
    for (name, text) in cases, is_read in (false, true)
        read = only(value for (key, value) in reads if contains(text, key))
        program = ERROR_BASE * text * tests * (is_read ? "function test_read()\n    return $read\nend\n" : "")
        state = find_new_state(program)
        @info "$name$(is_read ? ", and a test reads it" : "")" state
        @testset "$name, $is_read" begin
            shown = string(state)
            @test !contains(shown, "a fault in the server")
            # Nothing is blocked by an error that no list has.
            @test !isempty(state[1]) || !any(contains(" needs "), state[3])
            @test !isempty(state[1]) || state[2] == 0
        end
    end
end

# A run that finds the circle, the exception and the print of a `convert`, each of them in the computation of a constant.
@testset "the faults of a constant with an own convert" begin
    program = replace(ERROR_BASE, "make_open_disc(disc::Any, value)" => "make_open_disc(disc::Any, value)::Any") *
              replace(make_convert("return Radius(value + HIDDEN.limit.size)"), "Int)" => "Int)::Radius") *
              make_convert("if value == :name\n    error(\"no radius\")\nend\nreturn Radius(1)"; type = "Symbol") * """
        const HIDDEN::Disc = make_open_disc(hide(Disc(Radius(0), nothing)), hide(4))
        const FAILED::Radius = :name
        function run_circle(text::String)
            return string(HIDDEN.limit.size)
        end
        function run_failed(text::String)
            count = 0
            for index in 1:3
                try
                    count = count + FAILED.size
                catch exception
                    if exception isa ErrorException
                        count = count + 1
                    end
                end
            end
            return string(count)
        end
        """
    compiled = compile_program(program; safety_level = 2)
    calls = ["run_circle" => "", "run_failed" => ""]
    results = [first(call) => result.text for (call, result) in zip([calls; calls], run_calls(compiled, [calls; calls]))]
    @test results == repeat(["run_circle" => "the value of the constant `HIDDEN` needs the constant itself", "run_failed" => "3"], 2)
end

# ------------------------------------------------------------------------------------------------------------------------------- 3. the edits

const EDIT_BASE = [
    "types" => MEETING_TYPES, "functions" => MEETING_FUNCTIONS,
    "convert(Type{Radius}, Int)" => make_convert("return Radius(value)"),
    "FIRST" => "const FIRST::Radius = 1\n", "UNREAD" => "const UNREAD::Radius = 2\n",
    "DISC" => "const DISC = make_open_disc(hide(Disc(Radius(0), nothing)), hide(4))\n",
    "CHANGE" => "const CHANGE = value -> give_radius(value)\n",
    "count_down(Any)" => "function count_down(size::T) where {T}\n    if size < 1\n        return 1\n    end\n    return size\nend\n",
    "ACTIONS" => "const ACTIONS = Any[1]\n",
    "test_first()" => "function test_first()\n    return FIRST.size == 1\nend\n",
    "test_disc()" => "function test_disc()\n    return (DISC::Disc).limit.size == 4\nend\n",
    "test_change()" => "function test_change()\n    return (CHANGE(5)::Radius).size == 5\nend\n",
    "test_other()" => "function test_other()\n    return hide(1) == 1\nend\n"]

const GENERAL_CONVERT = "convert(Type{<:Length}, Int)"
make_general_convert(value) = "function Base.convert(::Type{T}, value::Int) where {T<:Length}\n    return $value\nend\n"

# A name with an empty text is a deletion.
const EDITS = [
    "another value" => ["convert(Type{Radius}, Int)" => make_convert("return Radius(value + 100)")],
    "an error in the convert" => ["convert(Type{Radius}, Int)" => make_convert("return Radius(value.length)")],
    "the repair" => ["convert(Type{Radius}, Int)" => make_convert("return Radius(value)")],
    "a print in the convert" => ["convert(Type{Radius}, Int)" => make_convert("println(\"loud\")\nreturn Radius(value)")],
    "the constant without the convert" => ["FIRST" => "const FIRST::Radius = Radius(1)\n"],
    "the constant with the convert" => ["FIRST" => "const FIRST::Radius = 1\n"],
    "no convert" => ["convert(Type{Radius}, Int)" => ""],
    "a convert for each length" => [GENERAL_CONVERT => make_general_convert("T(value)")],
    "an error of its code for one type" => [GENERAL_CONVERT => make_general_convert("T(value, value)")],
    "no constant needs it" => ["FIRST" => "const FIRST::Radius = Radius(1)\n", "UNREAD" => ""],
    "a constant that nothing reads needs it" => ["UNREAD" => "const UNREAD::Radius = 2\n"],
    "the repair for each length" => [GENERAL_CONVERT => make_general_convert("T(value)")],
    "both methods" => ["convert(Type{Radius}, Int)" => make_convert("return Radius(value + 1)")],
    "a method with an error as a value of a constant" =>
        ["count_down(Any)" => "function count_down(size::T) where {T}\n    if size < 1\n        return 1\n    end\n    return count_down(size - 1)\nend\n", "ACTIONS" => "const ACTIONS = Any[count_down]\n"],
    "a test calls the value" => ["test_actions()" => "function test_actions()\n    return ACTIONS[1](3) == 1\nend\n"],
    "the constant loses the value" => ["ACTIONS" => "const ACTIONS = Any[value -> 1]\n"],
    "the value again" => ["ACTIONS" => "const ACTIONS = Any[count_down]\n"],
    "the repair of the value" => ["count_down(Any)" => "function count_down(size::T)::Int where {T}\n    if size < 1\n        return 1\n    end\n    return count_down(size - 1)\nend\n"],
    "no general method" => [GENERAL_CONVERT => ""],
    "a literal without a type" => ["FIRST" => "const FIRST = 1\n"],
    "the constant again" => ["FIRST" => "const FIRST::Radius = 1\n", "convert(Type{Radius}, Int)" => make_convert("return Radius(value)")]]

join_program(definitions) = join(last.(filter(definition -> !isempty(last(definition)), definitions)), "\n")

"Change some definitions of the list, and give the text of the edit and the names that go."
function change_definitions!(definitions, edit)
    texts, deleted = String[], String[]
    for (name, text) in edit
        place = findfirst(==(name) ∘ first, definitions)
        place === nothing ? push!(definitions, name => text) : (definitions[place] = name => text)
        isempty(text) ? push!(deleted, name) : push!(texts, text)
    end
    return join(texts, "\n"), deleted
end

@testset "an edit gives the state of a new server" begin
    with_both_servers() do ask
        definitions = copy(EDIT_BASE)
        first_state = read_state(ask("set"; input = join_program(definitions)))
        @test first_state.errors == [] && first_state.blocked_count == 0
        for (name, edit) in EDITS
            text, deleted = change_definitions!(definitions, edit)
            answer = isempty(text) ? "" : ask("set"; input = text)
            for slot in deleted
                answer = ask("delete", slot)
                contains(answer, "\"error\": ") && @info "the delete of $slot after $name" answer
            end
            state = (read_state(answer)..., read_tests(ask("test", "--all")))
            expected = find_new_state(join_program(definitions))
            state == expected || @info "after $name" state expected
            @testset "$name" begin
                @test state == expected
            end
        end
    end
end

# ---------------------------------------------------------------------------------------------------------------------------- 4. the instance

const INSTANCE_BASE = [
    "types" => MEETING_TYPES, "functions" => MEETING_FUNCTIONS,
    "convert(Type{Radius}, Real)" => make_convert("return Radius(Int(value) + 100)"; type = "Real"),
    "constants" => """
        const FIRST::Radius = 1
        const OPEN::Radius = hide(2)
        const DISC = make_open_disc(hide(Disc(Radius(0), nothing)), hide(4))
        const LIST = Radius[1, 2]
        const CHANGE = value -> give_radius(value)
        const NESTED = Any[FIRST, CHANGE, DISC]
        const PLAIN = Radius(7)
        """,
    "read_all()" => """
        function read_all()
            return string(FIRST.size, " ", OPEN.size, " ", (DISC::Disc).limit.size, " ", LIST[2].size, " ", (CHANGE(3)::Radius).size, " ", (NESTED[1]::Radius).size, " ", (NESTED[2](3)::Radius).size, " ",
                          ((NESTED[3]::Disc).limit).size, " ", PLAIN.size)
        end
        """]

const INSTANCE_EDITS = [
    "a narrower method" => ["convert(Type{Radius}, Int)" => make_convert("return Radius(value + 200)")],
    "its body" => ["convert(Type{Radius}, Int)" => make_convert("return Radius(value + 300)")],
    "a function that it calls" => ["convert(Type{Radius}, Int)" => make_convert("return Radius(add_much(value))"), "add_much(Int)" => "function add_much(value::Int)\n    return value + 400\nend\n"],
    "the body of this function" => ["add_much(Int)" => "function add_much(value::Int)\n    return value + 500\nend\n"],
    "a constant that it reads" => ["add_much(Int)" => "function add_much(value::Int)\n    return value + MUCH[1]\nend\n", "MUCH" => "const MUCH = [600]\n"],
    "the value of this constant" => ["MUCH" => "const MUCH = [700]\n"],
    "no narrower method" => ["convert(Type{Radius}, Int)" => ""]]

@testset "an update forgets each value that a convert gave" begin
    read_value(answer) = something(match(r"\"(?:value|message|reason|error)\": \"((?:[^\"\\]|\\.)*)\"", answer), [answer])[1]
    with_new_server(mktempdir()) do send
        definitions = copy(INSTANCE_BASE)
        @test contains(last(send("set", "main"; input = join_program(definitions))), "\"errors\": []")
        send("start", "main", "old")
        evaluate(name, code) = read_value(last(send("evaluate", name, "-"; input = code)))
        @test evaluate("old", "read_all()") == "\\\"101 102 104 102 103 101 103 104 7\\\""
        evaluate("old", "plain = PLAIN")
        for (index, (name, edit)) in enumerate(INSTANCE_EDITS)
            text, deleted = change_definitions!(definitions, edit)
            isempty(text) || @test contains(last(send("set", "main"; input = text)), "\"errors\": []")
            foreach(slot -> send("delete", "main", slot), deleted)
            answer = last(send("update", "old"))
            send("start", "main", "new$index")
            @testset "$name" begin
                @test (name, evaluate("old", "read_all()")) == (name, evaluate("new$index", "read_all()"))
                @test evaluate("old", "string(plain === PLAIN)") == "\\\"true\\\""
            end
            contains(answer, "\"error\"") && @info "the update after $name" answer
            send("stop", "new$index")
        end
    end
end
