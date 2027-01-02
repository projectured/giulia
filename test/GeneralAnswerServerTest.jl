# The answers about a method with type parameters when a call gives it an exact code: `uses` of a call behind an error, the facts of the code that a run selects, and the open uses in this code
# when the call has the function only as a value.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const TWO_WRAPS = """
    function wrap(value::Int)
        return value
    end
    function wrap(value::String)
        return 0
    end
    """

@testset "a call behind an error counts for each method, also when a call gives the method an exact code" begin
    # Each body has an error in its first line. `count_two` gives `count_first` an exact code, which stops at the error and has no error of its own.
    bodies = [["first = find_nothing()", "return wrap(first)"], ["first = missing_name", "return wrap(count)"], ["wrap(1)", "return wrap(missing_name)"], ["return wrap(find_nothing())"]]
    call = "function count_two()\n    return count_first(1)\nend\n"
    with_both_servers() do ask
        find_lines(method) = [String(line[1]) for found in eachmatch(r"\{\"slot\": \"count_first\([^)]*\)\", \"lines\": \[(.*?)\]\}", ask("uses", method)) for line in eachmatch(r"\"([^\"]*)\"", found[1])]
        ask("set"; input = TWO_WRAPS * call)
        for body in bodies, head in ("count_first(count::P) where {P}", "count_first(count::Int)")
            ask("set"; input = "function $head\n    $(join(body, "\n    "))\nend\n")
            text_lines = [line for line in body if contains(line, "wrap(")]
            # The method of the call before the error is known. With the type of the argument, the method of `wrap(count)` is known too.
            is_known(line) = line == "wrap(1)" || line == "return wrap(count)" && !contains(head, "{P}")
            @test (body, head, find_lines("wrap(Int)")) == (body, head, text_lines)
            @test (body, head, find_lines("wrap(String)")) == (body, head, filter(!is_known, text_lines))
            ask("delete", contains(head, "{P}") ? "count_first(Any)" : "count_first(Int)")
        end
        # Without an error, the exact code knows the method.
        ask("set"; input = "function count_first(count::P) where {P}\n    return wrap(count)\nend\n")
        @test find_lines("wrap(Int)") == ["return wrap(count)"] && isempty(find_lines("wrap(String)"))
    end
end

# `use_text` and `fill_text!` give each method an exact code. `use_open` and `fill_open!` select it in the run, which then runs its general code.
const SELECTED_PROGRAM = """
    function pass(value::P) where {P}
        return wrap(value)
    end
    function use_text()
        return pass("a")
    end
    function use_open(values::Vector{Any})
        total = 0
        for value in values
            total = total + pass(value)
        end
        return total
    end
    mutable struct List
        items::Vector{Any}
        count::Int
    end
    maintains(List, list -> list.count <= length(list.items))
    function add!(list::List, item::T) where {T}
        push!(list.items, item)
        list.count = list.count + 1
        return nothing
    end
    function fill_text!(list::List)
        return add!(list, "a")
    end
    function fill_open!(list::List, values::Vector{Any})
        for value in values
            add!(list, value)
        end
        return nothing
    end
    function test_open()
        return use_open(Any[1, "a"]) == 1
    end
    function test_number()
        return use_open(Any[1.5]) == 1
    end
    """

# The same program, whose methods with type parameters have a keyword. The slot of such a method has the keyword, and its body has a slot of its own.
const KEYWORD_PROGRAM = replace(SELECTED_PROGRAM, "pass(value::P)" => "pass(value::P; count::Int = 1)", "pass(\"a\")" => "pass(\"a\"; count = 2)",
                                "add!(list::List, item::T)" => "add!(list::List, item::T; count::Int = 1)", "add!(list, \"a\")" => "add!(list, \"a\"; count = 1)")

@testset "the facts of a method name its general code when a call selects it in the run" for (program, pass, add) in ((SELECTED_PROGRAM, "pass(Any)", "add!(List, Any)"),
                                                                                                                       (KEYWORD_PROGRAM, "pass(Any; count::Int)", "add!(List, Any; count::Int)"))
    with_new_server(mktempdir()) do send
        ask(command, arguments...; options...) = last(send(command, "main", arguments...; options...))
        "The codes of a method, each one with the fact that no exception leaves it."
        list_codes(method) = [String(found[1]) => String(found[2]) for found in eachmatch(r"\"method\": \"([^\"]*)\", \"facts\": .*?\"!throws\": \{\"value\": \"(\w+)\"", ask("explain", method, "--facts"))]
        "The codes that can break the condition of a struct."
        list_breakers(type) = unique(String(found[1]) for found in eachmatch(r"\"method\": \"([^\"]*)\"", ask("explain", type, "--facts")))
        answer = ask("set"; input = TWO_WRAPS * program)
        # The exact code throws nothing, and the general code does.
        @test contains(answer, "\"test\": \"test_number()\"") && contains(answer, "MethodError") && !contains(answer, "\"test\": \"test_open()\"")
        @test list_codes("pass") == ["$pass where {*}" => "unknown", "$pass where {String}" => "yes"]
        @test contains(ask("explain", "pass", "--facts"), "{\"method\": \"$pass where {*}\", \"line\": 2, \"step\": \"calls select wrap(Any)\"}")
        @test list_breakers("List") == ["$add where {*}", "$add where {String}"]
        # When only the run selects the method, the general code is the only one.
        ask("delete", "use_text"), ask("delete", "fill_text!")
        @test list_codes("pass") == ["$pass where {*}" => "unknown"] && list_breakers("List") == ["$add where {*}"]
        # When no call selects it, no run comes to the general code.
        foreach(name -> ask("delete", name), ("test_open", "test_number", "use_open", "fill_open!"))
        @test list_codes("pass") == ["pass(Any)" => "unknown"] && contains(ask("explain", "pass", "--facts"), "has type parameters, and no call gives them types")
        ask("set"; input = "function use_text()\n    return pass(\"a\")\nend\nfunction fill_text!(list::List)\n    return add!(list, \"a\")\nend\n")
        @test list_codes("pass") == ["$pass where {String}" => "yes"] && list_breakers("List") == ["$add where {String}"]
    end
end

# `get_icon_size` gives `get_size` an exact code. `choose_size` has the function only as a value.
make_value_program(line) = """
    struct Label
        size::Int
    end
    struct Icon
        size::Int
    end
    function get_size(item::P) where {P}
        return item.size
    end
    function get_icon_size(icon::Icon)
        return get_size(icon)
    end
    function call_with(run, item)
        return run(item)
    end
    function call_exact(run::F, item::P) where {F,P}
        return run(item)
    end
    function choose_size(item)
        return $line
    end
    function test_label()
        return choose_size(Label(1)) !== nothing
    end
    """

# The lines of `choose_size`, each one with the count of the tests that read the size of a `Label` with the general code of `get_size`, or `nothing` when the program does not need this code. A value
# that comes to an argument without a type can come to each call of an unknown function, so the program needs the code. With `call_exact`, the call of the value is exact, and in the last line no
# call has the value.
const VALUE_LINES = ["call_with(get_size, item)" => 1, "call_with((get_size, 1)[1], item)" => 1, "call_with(value -> get_size(value), item)" => 1, "call_with(get_size, Icon(2))" => 0,
                     "call_exact(get_size, Icon(2))" => nothing, "(get_size, item)" => nothing]

@testset "a method that a call reaches only as a value has open uses when the program needs its general code: $line" for (line, test_count) in VALUE_LINES
    general_uses = test_count === nothing ? [] : ["get_size(Any)"]
    with_both_servers() do ask
        find_open_slots(answer) = [String(found[1]) for found in eachmatch(r"\{\"slot\": \"(get_size[^\"]*)\", \"lines\": \[\"return item\.size\"\]", answer)]
        @test contains(ask("set"; input = make_value_program(line)), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 1,")
        @test find_open_slots(ask("uses", "Label.size")) == general_uses
        # The struct loses the field that the run reads, and the list names the place with its test.
        answer = ask("rename", "Label.size", "height")
        @test find_open_slots(answer) == general_uses && (test_count === nothing || contains(answer, "\"tests\": $test_count}"))
    end
    with_new_server(mktempdir()) do send
        ask(command, arguments...; options...) = last(send(command, "main", arguments...; options...))
        ask("set"; input = make_value_program(line))
        codes = [String(found[1]) for found in eachmatch(r"\"method\": \"([^\"]*)\", \"facts\"", ask("explain", "get_size", "--facts"))]
        @test codes == ["get_size(Any) where {$name}" for name in (test_count === nothing ? ["Icon"] : ["*", "Icon"])]
    end
end

# A field whose type names the type parameter `T` of its struct, and a value that it can have when `T` is `Int`.
const FIELDS_OF_PARAMETER = ["T" => "3", "Vector{T}" => "[3]", "Union{Nothing,T}" => "3", "Tuple{T,Int}" => "(3, 1)", "@NamedTuple{size::T}" => "(size = 3,)", "Lid{T}" => "Lid(3)", "Vector{Lid{T}}" => "[Lid(3)]"]

# The arguments and the types of a method that calls the constructor of a type in braces with a list, this call, and the arguments that give the values `\$value, 4` to the constructor.
const LIST_CALLS_OF_TYPE = [("::Type{T}, items...", "T", "Crate{T}(items...)", "Int, \$value, 4"), ("value::T, items...", "T", "Crate{T}(items...)", "1, \$value, 4"),
                            ("::Type{T}, first, items...", "T", "Crate{T}(first, items...)", "Int, \$value, 4"), ("value::T, items::Tuple{Any,Int}", "T", "Crate{T}(items...)", "1, (\$value, 4)"),
                            ("lid::Lid{T}, items...", "T", "Crate{T}(items...)", "Lid(1), \$value, 4"), ("value::T, items...", "T", "Couple{T,Int}(items...)", "1, \$value, 4"),
                            ("value::T, items...", "T", "Given{T}(items...)", "1, \$value, 4"), ("::Type{T}, value, count", "T", "Crate{T}(value, count)", "Int, \$value, 4")]

@testset "an edit takes a list for the constructor of a type with a type parameter of the method: a field $field" for (field, value) in FIELDS_OF_PARAMETER
    # The language has no selection of a method such as `Given{T}(::Tuple{T,Int}, ::Int)` in the run yet, and says so.
    calls = filter(((_, _, call, _),) -> !startswith(call, "Given") || !startswith(field, r"Tuple|@NamedTuple"), LIST_CALLS_OF_TYPE)
    methods = ["function make_$index($arguments) where {$parameters}\n    return $call.count\nend\nfunction test_$index()\n    return make_$index($(replace(given, "\$value" => value))) == 4\nend\n"
               for (index, (arguments, parameters, call, given)) in enumerate(calls)]
    program = """
        struct Lid{T}
            size::T
        end
        struct Crate{T}
            value::$field
            count::Int
        end
        struct Couple{T,S}
            value::$field
            count::S
        end
        struct Given{T}
            value::$field
            count::Int
            function Given{T}(value::$field, count::Int) where {T}
                return new{T}(value, count)
            end
        end
        $(join(methods))"""
    julia = Module()
    include_string(julia, program)
    @test all(index -> @invokelatest(@invokelatest(getglobal(julia, Symbol("test_", index)))()), eachindex(methods))
    with_both_servers() do ask
        # No test is there yet, and the check of the methods alone names the types.
        @test contains(ask("set"; input = replace(program, r"function test_\d+\(\)\n.*\nend\n" => "")), "\"errors\": []")
        @test contains(ask("set"; input = join(filter(startswith("function test_"), split(join(methods), r"(?<=\nend\n)")))), "\"passed\": $(length(methods)), \"problems\": []")
    end
end

# The constructors of `Object` in the package JSON. Without a pair, `pairs` gives no types to `K` and `V`. The compiler does not see that such a call selects `Object()`, so the program has an error.
const OBJECT_PROGRAM = """
    struct Pair{A,B}
        first::A
        second::B
    end
    mutable struct Object{K,V}
        key::Union{Nothing,K}
        value::Union{Nothing,V}
        child::Union{Nothing,Object{K,V}}
        function Object{K,V}() where {K,V}
            return new{K,V}(nothing, nothing, nothing)
        end
        function Object{K,V}(object::Object{K,V}, key, value) where {K,V}
            next = new{K,V}(key, value, nothing)
            object.child = next
            return next
        end
    end
    function Object()
        return Object{Any,Any}()
    end
    function Object(pairs::Pair{K,V}...) where {K,V}
        return Object{K,V}(pairs...)
    end
    function Object{K,V}(pairs::Pair...) where {K,V}
        object = Object{K,V}()
        root = object
        for (key, value) in pairs
            object = Object{K,V}(object, key, value)
        end
        return root
    end
    """

@testset "the call of a type in braces with a list has a warning when only the list gives the types" begin
    with_both_servers() do ask
        answer = ask("set"; input = OBJECT_PROGRAM)
        @test contains(answer, "a call can leave K without a type, and this place uses it, so the run can stop there") && contains(answer, "\"errors\": []") && !contains(answer, "a fault in the server")
        # With an argument before the list, each call of the method gives the types.
        ask("delete", "Object(Vararg{Pair{#1,#2}})")
        answer = ask("set"; input = """
            function Object(pair::Pair{K,V}, pairs::Pair{K,V}...) where {K,V}
                root = Object{K,V}()
                object = Object{K,V}(root, pair.first, pair.second)
                for next in pairs
                    object = Object{K,V}(object, next.first, next.second)
                end
                return root
            end
            function test_object()
                object = Object(Pair("a", 1), Pair("b", 2)).child
                return object isa Object{String,Int} && object.key == "a" && object.value == 1 && object.child.key == "b" && object.child.child === nothing
            end
            """)
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 1, \"problems\": []")
    end
end

# A program whose test calls `count_parts` with a `Vector{Box{Float64}}`, whose type only the run knows, and a method of `count_parts`.
const COUNTED_PROGRAM = """
    struct Box{T}
        value::T
    end
    function hide(value)::Any
        return value
    end
    function wrap(value::T) where {T}
        return Box{T}(value)
    end
    function count_parts(parts)
        return 1
    end
    function test_count()
        parts::Any = [wrap(hide(2.5))]
        return count_parts(parts) == 1
    end
    """
make_count_method(type, count) = "function count_parts(parts::$type)\n    return $count\nend\n"

@testset "a test that ended at a call with two methods runs again when the function gets a method that wins" begin
    with_both_servers() do ask
        ask("set"; input = COUNTED_PROGRAM)
        ask("set"; input = make_count_method("AbstractVector{Box{Float64}}", 1))
        @test contains(ask("set"; input = make_count_method("Vector", 2)), "the language does not know which method Julia takes")
        @test contains(ask("set"; input = make_count_method("Vector{Box{Float64}}", 1)), "\"passed\": 1, \"problems\": []")
    end
end

@testset "a type in braces that does not exist is no value, also when the struct has a constructor with braces" begin
    message = "C has no type parameters, so nothing stands in braces behind it"
    with_both_servers() do ask
        answer = ask("set"; input = """
            struct C
                function C{P}(value::P) where {P}
                end
            end
            function compare_type(value)
                return value == C{Vector{Int}}
            end
            function test_compare()
                return compare_type(3) == false
            end
            """)
        @test contains(answer, "{\"slot\": \"compare_type(Any)\", \"line\": 2, \"message\": \"$message\"") && contains(answer, "\"blocked\": [{\"test\": \"test_compare()\"")
        @test !contains(answer, "a fault in the server")
    end
end

@testset "a method that a definition calls in its text and through its default value has the callers of both" begin
    with_both_servers() do ask
        ask("set"; input = "function add_up(first::Int, second = 1)\n    return add_up(first, 2)\nend\nfunction add_up(first::Int, second::Int)\n    return first + second\nend\n" *
                           "function use_default()\n    return add_up(3)\nend\n")
        @test contains(ask("show", "add_up(Int, Int)"), "\"callers\": [\"add_up(Int, Any)\", \"use_default()\"]")
        @test contains(ask("show", "add_up(Int, Any)"), "\"callers\": [\"use_default()\"]")
    end
end

# For each kind of use: the text of a definition that calls `pass_…(3)`, which is a method with a type parameter. `pass_…` calls `work_…` only in its exact code for an Int.
const KINDS_OF_USE = [
    "constant" => "const SIZE = pass_constant(3)",
    "test" => "function test_use()\n    return pass_test(3) == 3\nend",
    "start" => "function main()\n    println(pass_start(3))\nend",
    "precompile" => "precompile(pass_precompile, (Int,))",
    "argument" => "function take_argument(first::Int, second::Int = pass_argument(3))\n    return first + second\nend",
    "keyword" => "function take_keyword(first::Int; second::Int = pass_keyword(3))\n    return first + second\nend",
    "condition" => "function take_positive(value::Int)\n    requires(pass_condition(value) > 0)\n    return value\nend",
    "struct" => "maintains(Even, even -> pass_struct(even.value) % 2 == 0)",
    "value" => "function use_value()\n    return apply(pass_value, 3)\nend",
    "error" => "function use_error()\n    return missing_name + pass_error(3)\nend",
    "list" => "function use_list(values::Vector{Int})\n    return pass_list(values...)\nend",
    "union" => "function use_union(value::Union{Int,Nothing})\n    if value === nothing\n        return 0\n    end\n    return pass_union(value)\nend"]

@testset "each kind of use makes an exact code a caller, and a code that never had a use is none" begin
    work(kind) = "function work_$kind(value::Int)\n    return value\nend\n"
    pass(kind) = "function pass_$kind(value::T) where {T}\n    return work_$kind(value)\nend\n"
    helpers = "struct Even\n    value::Int\nend\nfunction apply(call::F, value::Int) where {F}\n    return call(value)\nend\n"
    with_both_servers() do ask
        find_callers(kind) = match(r"\"callers\": (\[[^\]]*\])", ask("show", "work_$kind(Int)"))[1]
        ask("set"; input = helpers * join(work(kind) * pass(kind) for (kind, _) in KINDS_OF_USE))
        @test [(kind, find_callers(kind)) for (kind, _) in KINDS_OF_USE] == [(kind, "[]") for (kind, _) in KINDS_OF_USE]
        ask("set"; input = join(text * "\n" for (_, text) in KINDS_OF_USE))
        @test [(kind, find_callers(kind)) for (kind, _) in KINDS_OF_USE] == [(kind, "[\"pass_$kind(Any)\"]") for (kind, _) in KINDS_OF_USE]
    end
end

# A method of a function of the language with a type parameter: its exact code calls `work_…`. No text of the program names the method.
@testset "the exact code of a method of a function of the language is a caller, and the value of a constant is one" begin
    work(kind) = "function work_$kind(value::Int)\n    return value\nend\n"
    with_both_servers() do ask
        ask("set"; input = join(work(kind) for kind in ("convert", "equal", "hash", "property", "constant")) * """
            struct Meter
                value::Int
            end
            struct Pack{T}
                value::T
            end
            function Base.convert(::Type{Meter}, value::T) where {T <: Integer}
                return Meter(work_convert(value))
            end
            function Base.:(==)(first::Pack{T}, second::Pack{T}) where {T}
                return work_equal(first.value) == work_equal(second.value)
            end
            function Base.hash(pack::Pack{T}, seed::UInt64) where {T}
                return hash(work_hash(pack.value), seed)
            end
            function Base.getproperty(pack::Pack{T}, name::Symbol) where {T}
                if name == :size
                    return work_property(getfield(pack, :value))
                end
                return getfield(pack, name)
            end
            function use_all(meters::Vector{Meter}, pack::Pack{Int})
                push!(meters, 3)
                return [pack] == [Pack(2)] || hash(pack) == hash(Pack(2)) || pack.size == 2
            end
            const SIZE = work_constant(3)
            """)
        for (kind, caller) in ("convert" => "convert(Type{Meter}, Integer)", "equal" => "==(Pack{#1}, Pack{#1})", "hash" => "hash(Pack, UInt64)", "property" => "getproperty(Pack, Symbol)", "constant" => "SIZE")
            @test contains(ask("show", "work_$kind(Int)"), "\"callers\": [\"$caller\"]")
        end
    end
end

"The first list of callers in an answer, as its text, or `nothing` without a list."
find_callers(answer) = (found = match(r"\"callers\": \[([^\]]*)\]", answer); found === nothing ? nothing : found[1])

@testset "a call in the default value of a keyword counts, also when the called method has an error" begin
    with_both_servers() do ask
        ask("set"; input = "function pass(value::T) where {T}\n    return value + missing_name\nend\nfunction use(value::Int; size::Int = pass(3))\n    return value\nend\n")
        @test contains(ask("show", "pass(Any)"), "\"callers\": [\"use(Int)\"]")
    end
end

# The check of a method with keywords checks its body, also when no call reaches it: a default value can have an error, and no call can give a keyword that has no default value. The other forms
# show that an argument with a default value, a constructor, a closure and a method with a type parameter count as well.
@testset "each call in the text of a method counts, also when no call reaches its body" begin
    forms = ("use(Int)" => "function use(value::Int; size::Int = pass(3))\n    return value\nend",
             "use(Int)" => "function use(value::Int; size = pass(3))\n    return value\nend",
             "use(Int)" => "function use(value::Int; size::Int = 1, width::Int = pass(size))\n    return value\nend",
             "use(Int)" => "function use(value::Int; size::Int = 2)\n    return pass(value)\nend",
             "use(Int)" => "function use(value::Int; size::Int = missing_size)\n    return pass(value)\nend",
             "use(Int)" => "function use(value::Int; size::Int)\n    return pass(value)\nend",
             "use(Any)" => "function use(value::T; size::Int = pass(3)) where {T}\n    return value\nend",
             "use(Any)" => "function use(value::T; size::Int) where {T}\n    return pass(size)\nend",
             "use(Vararg{Int})" => "function use(values::Int...; size::Int = pass(3))\n    return size\nend",
             "use(Vararg{Int})" => "function use(values::Int...; size::Int)\n    return pass(size)\nend",
             "use(Int, Int)" => "function use(value::Int, size::Int = pass(3))\n    return value\nend",
             "use(Any, Int)" => "function use(value::T, size::Int = pass(3)) where {T}\n    return value\nend",
             "use(Any)" => "function use(value::T) where {T}\n    return pass(3)\nend",
             "use()" => "function use()\n    return () -> pass(3)\nend",
             "add(Any)" => "function add(value::P) where {P}\n    return pass(value)\nend\nfunction use(value::Int; size::Int)\n    return add(value)\nend",
             "add(Any)" => "function add(value::P) where {P}\n    return pass(value)\nend\nfunction use(value::Int; size::Int = missing_size)\n    return add(value)\nend",
             "Use()" => "struct Use\n    size::Int\n    function Use(; size::Int = pass(3))\n        return new(size)\n    end\nend",
             "Use(Int)" => "struct Use\n    size::Int\n    function Use(size::Int = pass(3))\n        return new(size)\n    end\nend")
    with_both_servers() do ask
        for argument in ("value::T) where {T}", "value::Int)"), line in ("return value + missing_name", "return value + 1")
            method = endswith(argument, "}") ? "pass(Any)" : "pass(Int)"
            ask("set"; input = "function pass($argument\n    $line\nend\n")
            for (caller, text) in forms
                ask("set"; input = text * "\n")
                @test (argument, line, text, find_callers(ask("show", method))) == (argument, line, text, "\"$caller\"")
                if method == "pass(Int)" && line == "return value + 1"
                    # The new result type brings the callers from before the edit into the answer.
                    change = ask("set"; input = "function pass($argument\n    return \"a\"\nend\n")
                    @test (text, find_callers(change)) == (text, "\"$caller\"")
                    ask("set"; input = "function pass($argument\n    $line\nend\n")
                end
                caller == "add(Any)" && ask("delete", "use(Int)")
                ask("delete", startswith(caller, "Use") ? "Use" : caller)
                @test (text, find_callers(ask("show", method))) == (text, "")
            end
            ask("delete", method)
        end
    end
end

@testset "a function with an error before a constant is a caller of the constant" begin
    calls = ("apply(item -> leaf(item), LIMIT)", "apply(item -> leaf(item), 1) + LIMIT", "apply(item -> leaf(item), LIMIT + OTHER)", "apply(item -> leaf(item), DEPTH[])", "apply(item -> leaf(item), LIMIT; size = OTHER)")
    with_both_servers() do ask
        for call in calls, body in ("missing_name(item)", "item")
            ask("set"; input = "function leaf(item)\n    return $body\nend\nfunction apply(call, item; size = 1)\n    return call(item)\nend\nconst LIMIT = 1 + 1\nconst OTHER = 2 + 2\nconst DEPTH = ScopedValue(1)\nfunction use()\n    return $call\nend\n")
            for constant in ("LIMIT", "OTHER", "DEPTH")
                callers = find_callers(ask("show", constant))
                constant == "DEPTH" || @test (call, body, constant, callers) == (call, body, constant, contains(call, constant) ? "\"use()\"" : "")
            end
            # The new type of the value brings the callers from before the edit into the answer.
            if contains(call, "LIMIT")
                @test (call, body, find_callers(ask("set"; input = "const LIMIT = \"a\" * \"b\"\n"))) == (call, body, "\"use()\"")
            end
            ask("delete", "use()")
            @test (call, body, find_callers(ask("show", "LIMIT"))) == (call, body, "")
        end
    end
end

# The type of the closure has the exact types of the method in its name, and no function has the name of a closure.
@testset "the callers of a function that gets a closure from a method with a type parameter" begin
    with_both_servers() do ask
        for (method, call) in ("apply(Any)" => "apply(z -> z)", "apply(Any, Any)" => "apply(z -> z, value)")
            ask("set"; input = "function $(method == "apply(Any)" ? "apply(call)" : "apply(call, item)")\n    return 1\nend\nfunction use(value::P)::Int where {P}\n    return $call\nend\nfunction start()\n    return use(3)\nend\n")
            @test (method, find_callers(ask("show", method))) == (method, "\"use(Any)\"")
            @test (method, find_callers(ask("show", "use(Any)"))) == (method, "\"start()\"")
            ask("delete", method)
        end
    end
end

# A call gives `use` its exact types, and the code for these types ends before its call of the body. This set leaves out the server in Julia, which names none of these callers (fault 665): its answer about the code
# for exact types has no calls when the method has an error.
@testset "each call in the text of a method with a type parameter and keywords counts, also when no call reaches its body" begin
    forms = ["use(Any)" => ("use(1)", "function use(value::P; size::Int = missing_size) where {P}\n    return pass(value)\nend"),
             "use(Any)" => ("use(1)", "function use(value::P; size::Int = \"a\") where {P}\n    return pass(value)\nend"),
             "use(Any)" => ("use(1)", "function use(value::P; size::Int) where {P}\n    return pass(value)\nend"),
             "use(Any)" => ("use(1)", "function use(value::P; size::Int = 2) where {P}\n    return pass(value)\nend"),
             "use(Any)" => ("use(1)", "function use(value::P; size = pass(value)) where {P}\n    return value\nend"),
             "use(Any)" => ("use(1; size = 3)", "function use(value::P; size::Int = missing_size) where {P}\n    return pass(value)\nend"),
             "use(Box)" => ("use(Box{Int}(1))", "function use(value::Box{P}; size::Int = missing_size) where {P}\n    return pass(value.item)\nend"),
             "use(Any, Any)" => ("use(1)", "function use(value::P, other = 1; size::Int = missing_size) where {P}\n    return pass(value)\nend"),
             "use(Any, Int)" => ("use(1)", "function use(value::P, other::Int = 1; size::Int = \"a\") where {P}\n    return pass(value)\nend"),
             "use(Any, Int)" => ("use(1)", "function use(value::P, other::Int = 1; size::Int) where {P}\n    return pass(value)\nend"),
             "use(Any, Int)" => ("use(1, 2; size = 3)", "function use(value::P, other::Int = 1; size::Int = missing_size) where {P}\n    return pass(value)\nend"),
             "use(Any, Int)" => ("add(1)", "function use(value::P, other::Int = 1; size::Int = missing_size) where {P}\n    return pass(value)\nend\nfunction add(value::Q) where {Q}\n    return use(value)\nend"),
             "add(Any)" => ("use(1)", "function add(value::Q) where {Q}\n    return pass(value)\nend\nfunction use(value::P; size::Int = missing_size) where {P}\n    return add(value)\nend"),
             "add(Any)" => ("use(1)", "function add(value::Q) where {Q}\n    return pass(value)\nend\nfunction use(value::P; size::Int) where {P}\n    return add(value)\nend")]
    with_new_server(mktempdir(); seed = 7) do send
        function ask(command, arguments...; input = "")
            code, answer = send(command, arguments...; input)
            @test code == 0 || (println(answer); false)
            return answer
        end
        for line in ("return value + missing_name", "return value + 1"), (caller, (call, text)) in forms
            ask("set", "main", "--whole"; input = "# group main.gl\nstruct Box{T}\n    item::T\nend\nfunction pass(value::Int)\n    $line\nend\n$text\nfunction start()\n    return $call\nend\n")
            @test (line, call, text, find_callers(ask("show", "main", "pass(Int)"))) == (line, call, text, "\"$caller\"")
            # Without the call, no code for exact types counts, as in a new store.
            ask("delete", "main", "start()")
            @test (line, call, text, find_callers(ask("show", "main", "pass(Int)"))) == (line, call, text, "")
        end
        # A method without an error calls one with a default value and a keyword that has an error.
        ask("set", "main", "--whole"; input = "# group main.gl\nfunction use(value::P, other::Int = 1; size::Int = missing_size) where {P}\n    return value\nend\nfunction add(value::Q) where {Q}\n    return use(value)\nend\nfunction start()\n    return add(1)\nend\n")
        @test find_callers(ask("show", "main", "use(Any, Int)")) == "\"add(Any)\""
        # The default value of a keyword has a call in a call.
        ask("set", "main", "--whole"; input = "# group main.gl\nfunction leaf(value::Int; step = 1)\n    return value + missing_leaf\nend\nfunction pass(value::Int)\n    return value\nend\nfunction use(value::P; size::Int = leaf(3; step = pass(2))) where {P}\n    return value\nend\nfunction start()\n    return use(1)\nend\n")
        @test [find_callers(ask("show", "main", method)) for method in ("leaf(Int)", "pass(Int)")] == ["\"use(Any)\"", "\"use(Any)\""]
        # The only use of `add` is as a value, in a call that has an error.
        ask("set", "main", "--whole"; input = "# group main.gl\nfunction use(value::P, other::Int = 1; size::Any = missing_call(missing_value)) where {P}\n    return 1\nend\nfunction add(value::P) where {P}\n    return use(value)\nend\nfunction start(value::P; size::Any = missing_call(3; step = missing_apply(add, missing_value))) where {P}\n    return 1\nend\n")
        @test find_callers(ask("show", "main", "use(Any, Int)")) == "\"add(Any)\""
        ask("delete", "main", "start(Any)")
        @test find_callers(ask("show", "main", "use(Any, Int)")) == ""
        make_pass(value) = "function pass(value::Int)\n    return $value\nend\n"
        make_use(head, body = "pass(value)") = "function use($head\n    return $body\nend\n"
        find_pass_callers(branch = "main") = find_callers(ask("show", branch, "pass(Int)"))
        ask("set", "main", "--whole"; input = "# group main.gl\n" * make_pass("value + 1") * make_use("value::P; size::Int = missing_size) where {P}") * "function start()\n    return use(1)\nend\n")
        # An edit gives the method another keyword, and a second one takes its type parameter away.
        ask("set", "main"; input = make_use("value::P; width::Int = missing_size, height::Int) where {P}"))
        @test find_pass_callers() == "\"use(Any)\""
        ask("branch", "other", "main")
        ask("set", "main"; input = make_use("value::Int; width::Int = missing_size)"))
        ask("delete", "main", "use(Any)")
        @test find_pass_callers() == "\"use(Int)\""
        # One edit changes the called method and takes its call away. The answer names the caller from before the edit.
        @test find_callers(ask("set", "main"; input = make_pass("\"a\"") * make_use("value::Int; width::Int = missing_size)", "value"))) == "\"use(Int)\""
        @test find_pass_callers() == ""
        @test find_callers(ask("set", "other"; input = make_pass("\"a\"") * make_use("value::P; width::Int = missing_size, height::Int) where {P}", "value"))) == "\"use(Any)\""
        @test find_pass_callers("other") == ""
        # The call that lacks a keyword goes away, so the edit after it has no caller from before.
        ask("set", "main", "--whole"; input = "# group main.gl\n" * make_pass("value + 1") * make_use("value::P; size::Int) where {P}") * "function start()\n    return use(1)\nend\n")
        @test find_pass_callers() == "\"use(Any)\""
        ask("delete", "main", "start()")
        @test find_callers(ask("set", "main"; input = make_pass("\"a\""))) == ""
        # A merge brings the method with another list of keywords.
        ask("set", "other"; input = make_pass("value + 1") * make_use("value::P; height::Int) where {P}"))
        ask("branch", "third", "other")
        ask("set", "other"; input = make_use("value::P; depth::Int, height::Int = missing_size) where {P}"))
        ask("set", "third"; input = make_pass("value + 2"))
        ask("merge", "other", "third")
        @test find_pass_callers("third") == "\"use(Any)\""
    end
end

# The name of `TwoPart{T,T}` is two times as long as that of `T`. The names of 13 such types have 261,969 bytes together, and with the struct name `TwoParts` 278,338 bytes. The
# server describes the types of each kept result again at each request, so it keeps no result with more than 262,144 bytes.
@testset "a result stays when its run makes types whose names have 256 KB, and with longer names the test runs again" begin
    make_program(name) = """
        struct $name{A,B}
            first::A
            second::B
        end
        function make_two(value::T)::Any where {T}
            return $name{T,T}(value, value)
        end
        function repeat_two(value, count::Int)
            for step in 1:count
                value = make_two(value)
            end
            return value isa $name
        end
        function test_types()
            return repeat_two(1, 13)
        end
        function test_failure()
            return !repeat_two(1, 13)
        end
        function test_number()
            return length([1, 2]) == 2
        end
        """
    find_ran(answer) = [String(found[1]) for found in eachmatch(r"\"(test_\w+)\(\)\"", split(answer, "\"ran\": ")[end])]
    for (name, again) in ("TwoPart" => [], "TwoParts" => ["test_failure", "test_types"])
        with_both_servers() do ask
            reasons = join(("{\"test\": \"$test()\", \"reason\": \"its types have names of more than 256 KB\"}" for test in again), ", ")
            field = "\"blocked\": [], " * (isempty(again) ? "" : "\"runs_again\": [$reasons], ") * "\"compiled"
            answer = ask("set"; input = make_program(name))
            @test contains(answer, "\"passed\": 2, ") && contains(answer, "\"ran_count\": 3") && contains(answer, field)
            answer = ask("test")
            @test contains(answer, field)
            @test contains(answer, "\"passed\": 2, \"problems\": [{\"test\": \"test_failure()\", \"outcome\": \"failed\"")
            @test (name, find_ran(answer)) == (name, again)
        end
    end
end

@testset "a test stops with a reason when a C function ends its process, and the other tests go on" begin
    # The status of a process can be the number of an outcome, such as 0 for a test that passed, or that of a fault of the run process, 100.
    statuses = [0, 1, 4, 5, 100, 255]
    program = "const LIBC = \"libc.so.6\"\n" * join("""
        function test_exit_$status()
            declares(outside_effect)
            return ccall((:exit, LIBC), Int32, (Int32,), Int32($status)) == Int32(1)
        end
        """ for status in statuses) * """
        function test_number()
            return length([1, 2]) == 2
        end
        """
    get_problem(status) = "{\"test\": \"test_exit_$status()\", \"outcome\": \"stopped\", \"reason\": \"a C function ended the process of the test with the status $status\", "
    with_both_servers() do ask
        answers = [ask("set"; input = program), ask("test")]
        for answer in answers
            @test contains(answer, "\"passed\": 1, \"problems\": [") && all(status -> contains(answer, get_problem(status)), statuses)
            @test !contains(answer, "runs_again")
        end
        @test contains(answers[2], "\"ran\": [") && !contains(split(answers[2], "\"ran\": ")[2], "test_number")
        # The run for an explanation ends in the same way, so it has no call.
        get_end(status) = "\"outcome\": \"stopped\", \"reason\": \"a C function ended the process of the test with the status $status\", \"passed_in\": "
        for status in statuses
            @test ask("explain", "test_exit_$status()") == "{\"test\": \"test_exit_$status()\", $(get_end(status))null}\n"
        end
        note = "\"first_difference\": null, \"note\": \"the process of the test ended in the run for the explanation too, so the answer names no call; "
        for (call, ending) in ("(:exit, LIBC), Int32, (Int32,), Int32(100)" => get_end(100), "(:raise, LIBC), Int32, (Int32,), Int32(9)" => "\"outcome\": \"crashed\", \"signal\": 9, \"passed_in\": ")
            make_test(result) = "function test_last()\n    declares(outside_effect)\n    return $result == Int32(0)\nend\n"
            ask("set"; input = make_test("Int32(0)"))
            ask("set"; input = make_test("ccall($call)"))
            answer = ask("explain", "test_last()")
            @test contains(answer, ending) && contains(answer, note)
        end
    end
end

@testset "a long list of tests that run again shows the first ones, and the number of the others" begin
    get_name(number) = "test_symbol_with_a_comma_$number"
    make_tests(numbers) = join("function $(get_name(number))()\n    return is_comma(hide(Val(Symbol(string(\",\", $number)))))\nend\n" for number in numbers)
    program = """
        function hide(value::Any)::Any
            return value
        end
        function is_comma(value::Val)
            return true
        end
        function is_comma(value::Val{:dark})
            return false
        end
        """
    entries = ["{\"test\": \"$(get_name(number))()\", \"reason\": \"its run used a type that a kept result can not name\"}" for number in 101:200]
    # An answer of `test` has at most 10,000 characters in its lists, with the two between two entries.
    shown_count = count(<=(10000), cumsum(length.(entries) .+ 2))
    with_both_servers() do ask
        ask("set"; input = program)
        # The changes of 25 functions fit into an answer of each server. The versions, which only the server in the language writes, count for the limit of the list.
        foreach(numbers -> ask("set"; input = make_tests(numbers)), Iterators.partition(101:200, 25))
        answer = ask("test")
        @test contains(answer, "{\"passed\": 100, \"problems\": [], \"blocked\": [], \"runs_again\": [$(join(entries[1:shown_count], ", "))], ")
        @test 0 < shown_count < 100 && contains(answer, "\"ran_count\": 100, \"left_out\": {\"runs_again\": $(100 - shown_count)}}")
        @test contains(ask("test", "--all"), "\"runs_again\": [$(join(entries, ", "))], ")
    end
end
