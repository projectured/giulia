# The calls that never come back to their caller, because each path of the called methods throws or never ends. The program can use such a call as a value, as in Julia.
# And the calls that come back without a value, because a default value leads to such a method. The program can use them only in a line of their own.

load_helpers("CallComparison", "LanguageText")

const FAILING_FUNCTIONS = """
    abstract type Shape end
    struct Dot <: Shape
        size::Int
    end
    struct Line <: Shape
        size::Int
    end
    struct Ring <: Shape
        size::Int
    end
    function hide(value::Any)::Any
        return value
    end
    function fail(text::String)
        throw(ArgumentError(text))
    end
    fail_short(text::String) = error(text)
    function fail_twice(count::Int)
        if count > 3
            error("many")
        else
            throw(ArgumentError("few"))
        end
    end
    function fail_with_defaults(text::String = "a"; mark::String = "!")
        error(string(text, mark))
    end
    function fail_for_each(value::T) where {T}
        error("no value")
    end
    function refuse(shape::Dot)
        shape isa Dot && throw(ArgumentError("no dot"))
        return shape.size
    end
    function refuse(shape::Line)
        throw(ArgumentError("no line"))
    end
    function measure(shape::Dot)
        return shape.size
    end
    function measure(shape::Shape)
        error("no size")
    end
    function check(count::Int)
        count > 3 && error("many")
        return count
    end
    """
"The text of an exception, or that of the value."
const CATCH_CALL = """
    function catch_call(call::Function)
        try
            return string(call())
        catch exception
            return exception isa ArgumentError ? string("argument: ", exception.msg) : exception isa ErrorException ? string("error: ", exception.msg) : exception isa MethodError ? "no method" : "another"
        end
    end
    """

@testset "a call that never comes back can stand in each place of a value" begin
    failing = ["fail(\"a\")", "fail_short(\"a\")", "fail_twice(length(values))", "fail_with_defaults()", "fail_with_defaults(\"b\"; mark = \"?\")", "fail_for_each(1)", "refuse(Dot(1))", "refuse(Line(1))", "refuse(shape)", "refuse(hide(Line(1)))"]
    uses = ["first = length(values) == 0 ? CALL : values[1]\n return first", "return length(values) == 0 ? CALL : values[1]", "first = if length(values) == 0\n CALL\n else\n values[1]\n end\n return first",
            "is_right = length(values) > 0 && values[1] > 3 || CALL\n return is_right", "is_right = length(values) > 0 && CALL\n return is_right", "return string(length(values), CALL)", "sizes = Int[]\n length(values) > 0 || push!(sizes, CALL)\n return length(sizes)",
            "value = CALL\n return value", "return CALL", "return [CALL, 1]", "CALL\n return 1", "try\n return CALL\n catch\n return 4\n end", "values[1] = length(values) > 1 ? 7 : CALL\n return values[1]"]
    pairs = [(call, use) for call in failing for use in uses]
    definitions = join("function use_$index(values::Vector{Int}, shape::Shape)\n $(replace(use, "CALL" => call))\nend\n" for (index, (call, use)) in enumerate(pairs))
    calls = ["catch_call(() -> use_$index($values, $shape))" for index in eachindex(pairs) for (values, shape) in (("Int[]", "Dot(1)"), ("[5, 6]", "Line(2)"))]
    @test find_call_differences(FAILING_FUNCTIONS * CATCH_CALL * definitions, calls) == []
end

@testset "a print can call a method that never comes back" begin
    definitions = """
        struct Label
            size::Int
        end
        struct Tag
            size::Int
        end
        struct Broken <: Exception
            size::Int
        end
        function Base.show(io::IO, label::Label)
            error("no label")
        end
        function Base.print(io::IO, tag::Tag)
            print(io, "tag ")
            throw(ArgumentError("no tag"))
        end
        function Base.showerror(io::IO, broken::Broken)
            print(io, "broken ")
            throw(ArgumentError("no reason"))
        end
        function stop_general(value::Any)
            error("no value")
        end
        function stop_general(value::Int)
            return value
        end
        function print_label(io::IO, value::Any)
            return print(io, value)
        end
        function show_label(io::IO, label::Label)
            return show(io, label)
        end
        """
    forms = ["string(VALUE)", "string(1, VALUE, 2)", "repr(VALUE)", "print(io, VALUE)", "print(io, 1, VALUE)", "println(io, VALUE)", "show(io, VALUE)", "print_label(io, VALUE)"]
    values = ["Label(1)", "Tag(2)", "hide(Label(3))", "hide(Tag(4))", "Any[Label(5)]", "(Label(6), 7)"]
    texts = [replace(form, "VALUE" => value) for form in forms for value in values]
    append!(texts, ["showerror(io, Broken(1))", "showerror(io, hide(Broken(2)))", "show_label(io, Label(1))", "invoke(stop_general, Tuple{Any}, 1)", "invoke(stop_general, Tuple{Int}, 1)"])
    functions = join("function write_$index()\n io = IOBuffer()\n try\n  $text\n catch exception\n  return string(typeof(exception), String(Base.take!(io)))\n end\n return String(Base.take!(io))\nend\n" for (index, text) in enumerate(texts))
    @test find_call_differences(FAILING_FUNCTIONS * definitions * functions, ["write_$index()" for index in eachindex(texts)]) == []
end

"The methods of a program that the language calls, each one with an error that has its name."
const FAILING_METHODS = join("function $method\n error(\"$(replace(first(split(method, '(')), "Base." => ""))\")\nend\n" for method in [
    "Base.hash(item::Stopper, seed::UInt64)::UInt64", "Base.isequal(item::Stopper, other::Stopper)::Bool", "Base.isless(item::Stopper, other::Stopper)::Bool", "Base.iterate(item::Stopper)",
    "Base.iterate(item::Stopper, state::Int)", "Base.length(item::Stopper)", "Base.getindex(item::Stopper, index::Int)", "Base.setindex!(item::Stopper, value::Int, index::Int)", "Base.lastindex(item::Stopper)",
    "Base.eachindex(item::Stopper)", "Base.copy(item::Stopper)", "Base.push!(item::Stopper, value::Int)", "Base.pop!(item::Stopper)", "Base.convert(::Type{Int}, item::Stopper)", "Base.div(item::Stopper, other::Int)",
    "Base.round(item::Stopper)", "Base.write(io::IO, item::Stopper)", "Base.Int(item::Stopper)", "Base.String(item::Stopper)", "Base.getproperty(gate::Gate, name::Symbol)",
    "Base.setproperty!(gate::Gate, name::Symbol, value::Int)", "Base.propertynames(gate::Gate)", "Base.hasproperty(gate::Gate, name::Symbol)"])

@testset "the language can call a method that never comes back" begin
    definitions = """
        struct Stopper
            size::Int
        end
        mutable struct Gate
            size::Int
        end
        mutable struct Holder
            size::Int
        end
        struct Caller
            size::Int
        end
        const DEPTH = ScopedValue(1)
        function Base.:(==)(item::Stopper, other::Stopper)
            error("equal")
        end
        function Base.:+(item::Stopper, other::Int)
            error("add")
        end
        function Base.:-(item::Stopper)
            error("change of the sign")
        end
        function Base.:!(item::Stopper)
            error("not")
        end
        function (caller::Caller)(value::Int)
            error("call")
        end
        function stop()
            error("stop")
        end
        function take_int(value::Any)::Int
            return value
        end
        function count_parts(parts...)
            return length(parts)
        end
        function get_end(items::T) where {T}
            return items[end]
        end
        function is_good(value::Int)
            error("condition")
        end
        function need_good(value::Int)
            requires(is_good(value))
            return value
        end
        function give_good(value::Int)
            provides(result -> is_good(result))
            return value
        end
        function use_default(value::Int = stop())
            return value
        end
        function use_keyword(; value::Int = stop())
            return value
        end
        """
    values = ["hash(ITEM)", "ITEM == ITEM", "isequal(ITEM, ITEM)", "ITEM < ITEM", "ITEM == ITEM ? 1 : 2", "ITEM > ITEM || ITEM < ITEM", "count_parts(ITEM...)", "[ITEM...]", "length(ITEM)", "ITEM[1]", "ITEM[end]", "[1, 2][ITEM[end]]",
              "ITEM[[1, 2][end]]", "(1, ITEM[end + 1], 2)", "get_end(ITEM)", "[3, 4][get_end(ITEM)]", "ITEM + 1 + 2", "-ITEM", "!ITEM", "Holder(ITEM)", "take_int(ITEM)", "Int[ITEM]", "convert(Int, ITEM)", "copy(ITEM)", "pop!(ITEM)", "div(ITEM, 2)", "round(ITEM)",
              "write(IOBuffer(), ITEM)", "Int(ITEM) + 1", "String(ITEM)", "(; size = ITEM[1])", "GATE.size", "propertynames(GATE)", "hasproperty(GATE, :size)", "getproperty(GATE, :size)", "CALLER(1)", "[CALLER(index) for index in 1:2]"]
    statements = ["for part in ITEM\n println(1)\n end", "for index in eachindex(ITEM)\n println(index)\n end", "while !ITEM\n println(1)\n end", "if ITEM < ITEM && true\n println(1)\n end", "item = ITEM\n item[1] = 2", "item = ITEM\n item[end] = 2", "item = ITEM\n item[1] += 2",
                  "item = ITEM\n item[end] += 2", "item = ITEM\n item[1], other = 3, 4", "value::Int = ITEM", "holder = Holder(1)\n holder.size = ITEM", "values = Int[]\n push!(values, ITEM)", "values = Int[1]\n values[1] = ITEM", "push!(ITEM, 1)", "gate = GATE\n gate.size = 3",
                  "gate = GATE\n gate.size += 1", "total = 1\n total += ITEM[1]"]
    texts = [replace(text, "ITEM" => item, "GATE" => gate, "CALLER" => caller) for text in [["value = $value" for value in values]; statements]
             for (item, gate, caller) in (("Stopper(1)", "Gate(1)", "Caller(1)"), ("hide(Stopper(1))", "hide(Gate(1))", "hide(Caller(1))"))]
    append!(texts, ["value = $call" for call in ("use_default()", "use_keyword()", "need_good(1)", "give_good(1)", "with(stop, DEPTH => 2)", "fetch(schedule(Task(stop)))", "hide(Stopper(1)) != hide(Stopper(2))", "hide(Stopper(1)) >= hide(Stopper(2))")])
    functions = join("function use_$index()\n try\n  $text\n catch exception\n  return exception isa ErrorException ? exception.msg : string(typeof(exception))\n end\n return \"came back\"\nend\n" for (index, text) in enumerate(texts))
    @test find_call_differences(FAILING_FUNCTIONS * definitions * FAILING_METHODS * functions, ["use_$index()" for index in eachindex(texts)]) == []
end

@testset "a closure that only throws can stand in the place of a value" begin
    uses = ["size = count > 3 ? count : stop(1)\n return size", "return stop(count)", "stop(count)\n return count", "return run_call(stop, count)", "return count > 3 || stop(count)", "return string(count, stop(count))"]
    closures = ["stop = function (value::Int)\n error(\"stop\")\n end", "stop = value -> error(\"stop\")", "function stop(value::Int)\n value > 100 ? error(\"large\") : error(\"small\")\n end", "stop = fail_for_each"]
    definitions = """
        function run_call(call::Function, value::Int)
            return call(value)
        end
        function run_exact(call::F, value::V) where {F,V}
            return call(value)
        end
        const PACK_DEPTH = ScopedValue(1)
        pack(value, other = 1) = string("packed ", PACK_DEPTH[])
        function run_pack(action::F)::String where {F<:Function}
            return with(() -> pack(action()), PACK_DEPTH => 2)
        end
        function run_inner_pack(action::F)::String where {F<:Function}
            return with(() -> pack(1, string(action(), 2)), PACK_DEPTH => 3)
        end
        function run_choice(action::F, is_open::Bool)::String where {F<:Function}
            return with(() -> pack(is_open ? 1 : action()), PACK_DEPTH => 4)
        end
        stop_always() = error("always")
        """
    pairs = [(closure, use) for closure in closures for use in uses]
    functions = join("function use_$index(count::Int)\n $closure\n $use\nend\n" for (index, (closure, use)) in enumerate(pairs))
    calls = ["catch_call(() -> use_$index($count))" for index in eachindex(pairs) for count in (1, 5)]
    push!(calls, "catch_call(() -> run_exact(fail_for_each, 1))", "catch_call(() -> run_exact(fail_short, \"a\"))", "catch_call(() -> run_call(fail_for_each, 1))")
    append!(calls, ["catch_call(() -> $call)" for call in ("run_pack(stop_always)", "run_pack(() -> 3)", "run_inner_pack(stop_always)", "run_inner_pack(() -> 3)", "run_choice(stop_always, true)", "run_choice(stop_always, false)")])
    @test find_call_differences(FAILING_FUNCTIONS * CATCH_CALL * definitions * functions, calls) == []
end

@testset "a type that only the run knows and an `invoke` with open values can lead to a method that never comes back" begin
    definitions = """
        struct Empty
            size::Int
            function Empty(size::Float64)
                throw(ArgumentError("no size"))
            end
        end
        struct Box{T}
            value::T
            function Box{T}(value::T, other::Int) where {T}
                throw(ArgumentError("no box"))
            end
        end
        function make(type, values...)
            return type(values...)
        end
        function make_box(type::Type{T}, value) where {T}
            return Box{T}(value, 1)
        end
        function make_kind(kind, value)
            return kind{typeof(value)}(value, 1)
        end
        function fail_or_give(value::T, other::Int) where {T}
            value isa String && return other
            error(string("no ", nameof(T)))
        end
        function use_all(value)
            return invoke(fail_for_each, Tuple{Any}, value)
        end
        function use_tuple(value)
            return invoke(fail_for_each, Tuple{Any}, (value, 2))
        end
        function use_some(value)
            return invoke(fail_or_give, Tuple{Any,Int}, value, 7)
        end
        """
    calls = ["catch_call(() -> $call)" for call in ("make(hide(Empty), 1.5)", "make(Empty, 1.5)", "make(hide(Dot), 2).size", "hide(Empty)(hide(1.5))", "make_box(hide(Int), 1)", "make_kind(hide(Box), 1)", "use_all(hide(1))", "use_all(1)",
                                                    "use_tuple(hide(1))", "use_some(hide(\"a\"))", "use_some(hide(1.5))", "invoke(fail_for_each, Tuple{Any}, hide(2)) + 1")]
    @test find_call_differences(FAILING_FUNCTIONS * CATCH_CALL * definitions, calls) == []
end

@testset "a method that never comes back adds nothing to the result of a call" begin
    definitions = """
        function use(shape::Shape)
            size = measure(shape)
            return size + 1
        end
        function use(shape::Any)
            return measure(shape)
        end
        function use_checked(count::Int)
            size = check(count)
            return size + 1
        end
        """
    calls = ["catch_call(() -> $call)" for call in ("use(Dot(2))", "use(Line(2))", "use(hide(Dot(2)))", "use(hide(Ring(2)))", "use(hide(\"a\"))", "use_checked(2)", "use_checked(5)", "refuse(hide(Ring(1)))")]
    @test find_call_differences(FAILING_FUNCTIONS * CATCH_CALL * definitions, calls) == []
end

@testset "a method of default values ends as the method that it selects" begin
    definitions = """
        function pick(count::Int, other::Any = 1)
            error("no")
        end
        function pick(count::Int, other::Int)
            return count + other
        end
        function keep(count::Int, other::Any = 1; size::Int = 2)
            return count
        end
        function keep(count::Int, other::Int; size::Int = 3)
            error("other")
        end
        """
    calls = ["catch_call(() -> $call)" for call in ("pick(1)", "pick(1) + 1", "pick(1, \"a\")", "keep(1)", "keep(1; size = 4)", "keep(1, \"a\"; size = 4) + 1", "string(keep(1; size = 4), pick(1))")]
    @test find_call_differences(FAILING_FUNCTIONS * CATCH_CALL * definitions, calls) == []
    # The selected method can come back without a value, although the method with the default value never comes back.
    text = "function pick(count::Int, other::Any = 1)\n error(\"no\")\nend\nfunction pick(count::Int, other::Int)\n count > 3 && error(\"large\")\nend\nfunction use()\n return pick(1)\nend"
    @test last.(find_errors(ask_about(text))) == ["default pick(Int) gives no value; a block of lines gives a value only with `return`"]
end

@testset "a function that can come back without a value gives none" begin
    message = "gives no value; a block of lines gives a value only with `return`"
    find_messages(definition) = unique(last.(find_errors(ask_about(FAILING_FUNCTIONS * definition))))
    # A call in a line of its own ends no path of the function around it.
    @test find_messages("function pass()\n fail(\"a\")\nend\nfunction use()\n return pass()\nend") == ["pass() $message"]
    @test find_messages("function stop(count::Int)\n count > 3 && error(\"many\")\nend\nfunction use()\n return stop(1)\nend") == ["stop(Int) $message"]
    @test find_messages("function stop(count::Int)\n if count > 3\n error(\"many\")\n end\n return\nend\nfunction use()\n return stop(1)\nend") == ["stop(Int) $message"]
    open_message = "gives no value; a method that can fit has no `return` with a value"
    @test find_messages("function refuse(shape::Ring)\n shape.size > 3 && error(\"large\")\nend\nfunction use(shape::Shape)\n return refuse(shape)\nend") == ["refuse(Shape) $open_message"]
end

@testset "an edit lets a function come back" begin
    text = "function fail(count::Int)\n error(\"no\")\nend\nfunction use(count::Int)\n return count > 3 ? count : fail(count)\nend"
    @test find_errors(ask_about(text)) == []
    changed = replace(text, "error(\"no\")" => "count > 5 && error(\"no\")")
    @test last.(find_errors(ask_about(changed))) == ["fail(Int) gives no value; a block of lines gives a value only with `return`"]
end

# A method of default values selects a method again, with all values. This one can be another method, which comes back without a value.
@testset "a default value selects a method that gives no value" begin
    program = """
        struct Box
            text::String
        end
        function pick(count::Int, other::Any = 1)
            return count
        end
        function pick(count::Int, other::Int)
            count > 3 && error("large")
        end
        function make_box(count::Int, other::Any = 1; text::String = "a")
            return Box(text)
        end
        function make_box(count::Int, other::Int; text::String = "b")
            count > 3 && error("large")
        end
        """
    message = "gives no value; a block of lines gives a value only with `return`"
    for use in ("return string(pick(1))", "return pick(1) + 1", "sizes = Int[]\n push!(sizes, pick(1))\n return sizes", "value = pick(1)\n return 2", "return Any[pick(1)]")
        @test last.(find_errors(ask_about("$(program)function use()\n $use\nend"))) == ["default pick(Int) $message"]
    end
    @test last.(find_errors(ask_about("$(program)function use()\n return make_box(1).text\nend"))) == ["default make_box(Int) $message"]
    @test last.(find_errors(ask_about("$(program)function use()\n return make_box(1; text = \"c\").text\nend"))) == ["default make_box(Int; text::String) $message"]
    # A call with a value that only the run knows has the same rule, also when another method that can fit has a value.
    open_call = "function hide(value::Any)::Any\n return value\nend\nfunction pick(text::String)\n return 1\nend\nfunction use()\n return pick(hide(1))\nend"
    @test last.(find_errors(ask_about(program * open_call))) == ["pick(Any) gives no value; a method that can fit has no `return` with a value"]
    # The call in a line of its own needs no value, and with another value for the second argument the first method runs.
    lines = "function use_line(count::Int)\n pick(count)\n make_box(count; text = \"c\")\n return \"done\"\nend\n"
    calls = ["use_line(1)", "use_line(5)", "string(pick(1, \"a\"))", "make_box(1, \"a\").text", "make_box(1, \"b\"; text = \"c\").text"]
    @test find_call_differences(program * lines, calls) == []
end

# The method that wins for the default value can have a part that repeats, or a default value itself. A call that uses its value is an error, and a call in a line of its own runs.
@testset "a default value selects a method with other default values" for (definition, name) in (
        ("function pick(count::Int, others...)\n print(\"rest\")\nend", "default pick()"),
        ("function pick(count::Int, text = \"d\")\n print(text)\nend", "default pick()"),
        ("function pick(count::Int, text = \"d\")\n return text\nend\nfunction pick(count::Int, text::String)\n print(text)\nend", "default pick()"),
        ("function pick(count::Int; size = 2)\n print(size)\nend", "default pick()"))
    program = "function pick(count = 5)\n return \"first\"\nend\n$definition\n"
    message = "$name gives no value; a block of lines gives a value only with `return`"
    @test last.(find_errors(ask_about("$(program)function use()\n value = pick()\n return value\nend"))) == [message]
    lines = "function use_line()\n pick()\n return \"done\"\nend\n"
    @test find_call_differences(program * lines, ["use_line()", "pick(\"a\")"]) == []
end

# A call with a list in a line of its own needs no value, also when a method of default values selects one without a value for one count of the list.
@testset "a call with a list in a line of its own can select a method without a value" begin
    program = """
        function pick(size = 5)
            return size
        end
        function pick(size::Int)
            print("small")
        end
        function pick(size, others::Int...)
            return length(others)
        end
        function mark(size = 5; text = "a")
            return size
        end
        function mark(size::Int; text = "b")
            print(text)
        end
        function call_open(items::Vector{Any})
            pick(items...)
            return "done"
        end
        function call_texts(items::Vector{String})
            pick(items...)
            return "done"
        end
        function call_numbers(items::Vector{Int})
            pick(items...)
            return "done"
        end
        function call_marks(items::Vector{String}; names...)
            mark(items...; names...)
            return "done"
        end
        """
    calls = ["call_open(Any[])", "call_open(Any[1])", "call_open(Any[\"a\"])", "call_open(Any[\"a\", 2, 3])", "call_texts(String[])", "call_texts([\"a\"])", "call_numbers(Int[])", "call_numbers([1])",
             "call_numbers([1, 2, 3])", "call_marks(String[])", "call_marks([\"a\"])", "call_marks(String[]; text = \"c\")", "call_marks([\"a\"]; text = \"c\")"]
    @test find_call_differences(program, calls) == []
end

# A method that only throws can have a default value and a part that repeats. It adds nothing to the type of the call.
@testset "a method with a default value and a part that repeats only throws" begin
    program = """
        function hide(value::Any)::Any
            return value
        end
        function pick(value::Int)
            return 1
        end
        function pick(value::String, size = 5, rest...)
            error("stop")
        end
        function call_open(item)
            value = pick(item)
            return value
        end
        function call_list(items::Vector{Any})
            pick(items...)
            return "done"
        end
        function call_value(items::Vector{Any})
            value = pick(items...)
            return value
        end
        """
    calls = ["string(call_open(hide(1)))", "string(call_open(hide(\"a\")))", "call_list(Any[1])", "call_list(Any[\"a\"])", "call_list(Any[\"a\", 2, 3, 4])", "string(call_value(Any[1]))",
             "string(call_value(Any[\"a\"]))", "string(call_value(Any[\"a\", 2, 3, 4]))"]
    @test find_call_differences(program, calls) == []
end

# The rule for a use of the value is that of a call without a default value: when a method that can fit gives none, the call gives none, also when the run would never select this method.
@testset "a use of a call is an error when a default value can lead to a method without a value" begin
    program = """
        function hide(value::Any)::Any
            return value
        end
        function pick(value, size = 5)
            return "b"
        end
        function pick(value::String, size::Int)
            length(value)
        end
        function pick(value::Symbol)
            return "s"
        end
        function mark(size = 5)
            return "first"
        end
        function mark(size::Int)
            length("ab")
        end
        """
    message = "gives no value; a method that can fit has no `return` with a value"
    find_messages(body) = last.(find_errors(ask_about("$(program)function use(item, items::Vector{String}, others::Vector{Any})\n $body\n return \"done\"\nend")))
    @test find_messages("value = pick(item)") == ["pick(Any) $message"]
    @test find_messages("value = mark(items...)") == ["mark(Vararg{String}) $message"]
    @test find_messages("value = mark(others...)") == ["mark(Vararg{Any}) $message"]
    @test find_messages("pick(item)\n mark(items...)\n mark(items..., \"a\")\n mark(others...)") == []
    # The `@noinline` must stay: stock Julia is wrong when it inlines `use_lines`. It loses the value "a" of the list, and the call throws a `MethodError` for `iterate(::Nothing)`.
    lines = "@noinline function use_lines(item, items::Vector{String})\n pick(item)\n mark(items...)\n mark(items..., \"a\")\n return \"done\"\nend\n"
    @test find_call_differences(program * lines, ["use_lines(hide(:a), String[])", "use_lines(hide(3), [\"a\"])", "use_lines(hide(\"a\"), String[])"]) == []
end
