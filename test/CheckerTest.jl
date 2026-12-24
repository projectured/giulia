# The types and the messages of the checker. `find_julia_result_types` gives the types that Julia finds.

load_helpers("Example", "JuliaComparison")

"The errors and the blocks of a program, by slot: `(line, message)` for an error, a slot for a block."
find_check_errors(text::String) = find_check_errors(make_program(text))

function find_check_errors(program)
    errors = Dict{String,Any}()
    for (slot, check) in check_program(program)
        is_valid(check) && continue
        errors[slot] = isempty(check.errors) ? check.blocked_by : [(error.line, error.message) for error in check.errors]
    end
    return errors
end

"The errors and the warnings of the method in a slot of a program, each with its line."
function find_check_messages(text, slot)
    check = check_program(make_program(text))[slot]
    return (; errors = [(error.line, error.message) for error in check.errors], warnings = [(warning.line, warning.message) for warning in check.warnings])
end

"The result type of the method `f` of a program, or an empty text for a method without one, and its errors, each with its line."
function find_check_answers(text)
    check = only(check for (slot, check) in check_program(make_program(text)) if startswith(slot, "f("))
    return something(check.result_type, ""), [(error.line, error.message) for error in check.errors]
end

const NO_MESSAGES = (; errors = [], warnings = [])
const SHAPES = "abstract type Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Circle <: Shape\n size::Int\nend\n" *
               "function describe(shape::Box)\n return shape.size\nend\nfunction describe(shape::Circle)\n return 0\nend\n"

const STATE = "struct State\n position::Int\n speed::Int\nend\n"

@testset "checker" begin
    @testset "the example has the types that Julia finds" begin
        program = make_program(EXAMPLE)
        @test all(is_valid, values(check_program(program)))
        @test find_result_types(program) == Dict(
            "make_state()" => "State", "wrap(Int)" => "Int", "advance(State)" => "State", "test_make_state()" => "Bool",
            "test_wrap()" => "Bool", "test_advance()" => "Bool", "test_second_step()" => "Bool")
        @test find_result_types(program) == find_julia_result_types(program)
    end

    @testset "each call has its slot" begin
        check = check_program(make_program(EXAMPLE))["advance(State)"]
        @test collect(values(check.called_slots)) == ["wrap(Int)"]
    end

    @testset "functions share a name, and the types select the method" begin
        program = make_program(STATE * """
            function size(value::Int)
                return value
            end
            function size(value::Bool)
                return value
            end
            function size(value::State)
                return State(value.speed, size(value.position))
            end
            function f()
                return size(size(State(size(1), 2)).speed) < 3
            end
            """)
        @test find_result_types(program) == Dict("size(Int)" => "Int", "size(Bool)" => "Bool", "size(State)" => "State", "f()" => "Bool")
        @test find_result_types(program) == find_julia_result_types(program)
        @test find_check_errors("function f(x::Int)\n return 1\nend\nfunction f(x::Int, y::Int)\n return 1\nend\nfunction g()\n return f(true)\nend") ==
              Dict("g()" => [(2, "there is no f(Bool); f exists as f(Int), f(Int, Int)")])
        @test find_check_errors("function g()\n return f(true)\nend") == Dict("g()" => [(2, "there is no function or struct f")])
    end

    @testset "a text takes the values whose text holds no name of the program" begin
        find_text_errors(value) = find_check_errors(STATE * "function f(x::Int, state::State, y::Union{Nothing,Int})\n return $value\nend")
        for value in ("x", "UInt8(x)", "Int8(x)", "Int16(x)", "UInt16(x)", "Int32(x)", "UInt32(x)", "UInt64(x)", "1.5", "1.5f0", "'a'", ":a", "x < 1", "\"a\"", "nothing",
                      "state.speed", "\"\$x\"", "string(x)")
            @test (value, find_text_errors("\"\$($value)\"")) == (value, Dict())
            @test (value, find_text_errors("string(1, $value)")) == (value, Dict())
        end
        for (value, name, type) in (("state", "state", "State"), ("[x]", "the value", "Vector{Int}"), ("Int", "Int", "DataType"), ("C_NULL", "C_NULL", "Ptr{Nothing}"))
            reason = "takes numbers, `Bool`, `Char`, `String`, `Symbol` and `nothing`, $name gives $type"
            @test find_text_errors("\"a \$($value)\"") == Dict("f(Int, State, Union{Nothing,Int})" => [(2, "a text $reason")])
            @test find_text_errors("string(1, $value)") == Dict("f(Int, State, Union{Nothing,Int})" => [(2, "`string` $reason")])
        end
        reason = "needs a value of an exact type, y gives Union{Nothing,Int}; test it with `isa` first"
        @test find_text_errors("\"\$y\"") == Dict("f(Int, State, Union{Nothing,Int})" => [(2, "a text $reason")])
        @test find_text_errors("string(y)") == Dict("f(Int, State, Union{Nothing,Int})" => [(2, "`string` $reason")])
        # Each value with an error gives one, and the text stays a text for what is around it.
        @test find_text_errors("\"\$z\$state\" + 1") |> values |> only |> length == 3
        types = find_result_types(make_program("function f(x::Int)\n return \"\$x\"\nend\nfunction g()\n return string()\nend"))
        @test (types["f(Int)"], types["g()"]) == ("String", "String")
    end

    @testset "the call of a closure and of a function as a value has the type of its result when the compiler knows the function" begin
        text = """
            struct Box
                size::Int
            end
            function drop(x::Int)
            end
            function double(x::Int)
                return 2 * x
            end
            function f(k::Int)
                g = (x::Int) -> x + k
                return g(1)
            end
            function make(k::Int)
                return (x::Int) -> Box(x + k)
            end
            function g(k::Int)
                return make(k)(2).size
            end
            function h()
                measure = double
                return measure(3)
            end
            function call(action::Function)
                return action(1)
            end
            function read(action::Function)
                return action(1)::Int
            end
            function choose(k::Int)
                action = double
                if k > 1
                    action = x -> x
                end
                return action
            end
            function mix(k::Any)
                action = function (x::Int)
                    if x > 1
                        return "a"
                    end
                    return x
                end
                return action(1)
            end
            function effect(k::Int)
                action = () -> drop(k)
                action()
            end
            function narrow(k::Any)
                return k::Union{Int, String}
            end
            """
        program = make_program(text)
        @test find_check_errors(program) == Dict()
        types = filter(((slot, _),) -> !Giulia.is_made_slot(slot), find_result_types(program))
        @test types == Dict("drop(Int)" => "nothing", "double(Int)" => "Int", "f(Int)" => "Int", "make(Int)" => "Closure {1, make(Int)}", "g(Int)" => "Int", "h()" => "Int",
                            "call(Function)" => "Any", "read(Function)" => "Int", "choose(Int)" => "Function", "mix(Any)" => "Any", "effect(Int)" => "nothing",
                            "narrow(Any)" => "Union{Int,String}")
    end

    @testset "the errors of closures, of the calls of values and of the types of values" begin
        base = "struct Box\n size::Int\nend\nfunction drop(x::Int)\nend\n"
        find_errors_of_body(argument, body) = get(find_check_errors(base * "function f(k::$argument)\n$body\nend"), "f($argument)", [])
        @test find_errors_of_body("Int", "k(1)") == [(2, "a call needs a function, k gives Int")]
        @test find_errors_of_body("Box", "return k.size(1)") == [(2, "a call needs a function, the value gives Int")]
        @test find_errors_of_body("Int", "g = Box\nreturn g(1)") == [(3, "a call needs a function, g gives DataType")]
        @test find_errors_of_body("Int", "g = (x, y) -> x\nreturn g(1)") == [(3, "Closure {1, f(Int)} takes 2 values, the call gives 1")]
        @test find_errors_of_body("Int", "g = (x::String) -> x\nreturn g(k)") == [(3, "the value 1 of Closure {1, f(Int)} is String, k gives Int")]
        @test find_errors_of_body("Int", "g = drop\nreturn g(\"a\")") == [(3, "there is no drop(String); drop exists as drop(Int)")]
        # The type of an argument without one is `Any`, and the run finds the operation for its value. An error in a closure is an error of the method.
        @test find_errors_of_body("Int", "g = x -> x + k\nreturn g(1)") == []
        @test find_errors_of_body("Int", "g = x -> none(x)\nreturn g(1)") == [(2, "there is no function or struct none")]
        @test find_errors_of_body("Function", "return k(1) + 1") == find_errors_of_body("Function", "if k(1)\n return 1\nend\nreturn 2") == []
        @test find_errors_of_body("Function", "return \"\$(k(1))\"") == [(2, "a text needs a value of an exact type, the value gives Any; test it with `isa` first")]
        # A function that gives no value.
        @test find_errors_of_body("Int", "g = () -> drop(k)\ny = g()\nreturn y") == [(3, "Closure {1, f(Int)}() gives no value")]
        @test find_errors_of_body("Int", "g = drop\ny = g(k)\nreturn y") == [(3, "drop(Int) gives no value")]
        # The type of a value.
        @test find_errors_of_body("Int", "return k::String") == [(2, "k gives Int, which is never a String")]
        @test find_errors_of_body("Any", "return k::Strin") == [(2, "there is no type Strin")]
        # A shared variable has the type of all its values, and a closure can change it at each call.
        shared = "; a closure can change it at each call, so copy it into another variable, and test this one with `isa` first"
        find_box = "function find_box(x::Int)::Union{Nothing, Box}\n if x > 1\n return Box(x)\n end\n return nothing\nend\n"
        find_shared_errors(body) = get(find_check_errors(base * find_box * "function f(k::Int)\n$body\nend"), "f(Int)", [])
        @test find_errors_of_body("Int", "g = () -> k\nk = 2\nreturn g()") == find_errors_of_body("Int", "g = () -> (k = 2)\ng()\nreturn k") == []
        # The run finds the field of a value of an open type, so such a use needs no other variable.
        @test find_shared_errors("box = find_box(k)\ng = () -> begin\n box = nothing\nend\nif box !== nothing\n g()\n return box.size\nend\nreturn 0") == []
        @test find_shared_errors("box = find_box(k)\ng = () -> begin\n box = nothing\nend\nfound = box\nif found !== nothing\n g()\n return found.size\nend\nreturn 0") == []
        @test find_shared_errors("size = nothing\ng = () -> begin\n size = 1\nend\nreturn size + 1") == []
        @test find_shared_errors("size = nothing\ng = () -> begin\n size = 1\nend\nreturn \"\$size\"") ==
              [(6, "a text needs a value of an exact type, size gives Union{Nothing,Int}$shared")]
        @test find_shared_errors("g = () -> begin\n k = \"a\"\nend\nreturn k") == [(3, "k is Int, the value gives String")]
        # A local function that calls itself has a written result type. Its errors are at their lines in the method.
        step(result, value) = "function g(n::Int)$result\n if n > 1\n return g($value)\n end\n return 1\nend\nreturn g(k)"
        @test find_errors_of_body("Int", "add(x) = k\nreturn add(1)") == find_errors_of_body("Int", step("::Int", "n - 1")) == []
        @test find_errors_of_body("Int", step("", "n - 1")) == [(4, "g calls itself and has no written result type")]
        @test find_errors_of_body("Int", step("::Int", "\"a\"")) == [(4, "the value 1 of Closure {1, f(Int)} is Int, the value gives String")]
        # What stays outside of the language.
        @test find_errors_of_body("Int", "g = string\nreturn g(\"a\")") ==
              [(2, "string is a function of the language, which is no value; write a closure that calls it, such as `value -> string(value)`")]
        @test find_errors_of_body("Int", "g = getindex\nreturn 1") ==
              [(2, "getindex is no value; write a closure with an index, such as `(object, index) -> object[index]`")]
        # A function of the language as a value has the errors of its call.
        @test find_errors_of_body("Int", "g = ncodeunits\nadd = +\nreturn add(g(\"a\"), 1)") == []
        @test find_errors_of_body("Int", "g = ncodeunits\nreturn g([1])") == find_errors_of_body("Int", "\nreturn ncodeunits([1])")
        @test find_errors_of_body("Int", "add = +\nreturn add(1, 2, 3)") == [(3, "the operator `+` as a value takes no 3 values in the language yet")]
        # A comparison with one value and the opposite of a function need a method of the program.
        no_test(name, type) = "there is no method $name($type); the language compares two values, and `$name(value)` needs a method of the program, such as `function Base.:($name)(value)`, or a closure `x -> x $name value`"
        for name in ("==", "!=", "<", "<=", ">", ">=")
            @test find_errors_of_body("Int", "test = $name(k)\nreturn 1") == [(2, no_test(name, "Int"))]
        end
        @test find_errors_of_body("Int", "compare = ==\ntest = compare(\"a\")\nreturn 1") == [(3, no_test("==", "String"))]
        no_opposite(type) = "there is no method !($type); the opposite of a function needs a method of the program, such as `function Base.:!(test::Function)`, or a closure `x -> !test(x)`"
        @test find_errors_of_body("Int", "test = !ncodeunits\nreturn 1") == [(2, no_opposite("Typeof {ncodeunits}"))]
        @test find_errors_of_body("Int", "test = !(x -> true)\nreturn 1") == [(2, no_opposite("Closure {1, f(Int)}"))]
    end

    @testset "a closure whose method has an error blocks nothing else than its callers" begin
        broken = "function broken(x::Int)\n return x + \"a\"\nend\n"
        sum_error = [(2, "`+` needs two numbers, it gets Int and String")]
        @test find_check_errors(broken * "function f(k::Int)\n g = (x::Int) -> broken(x)\n return g(k)\nend") ==
              Dict("broken(Int)" => sum_error, "f(Int)" => "broken(Int)", "Closure {1, f(Int)}(Int)" => "f(Int)")
        # A function as a value reaches all its methods.
        errors = find_check_errors(broken * "function f(k::Int)\n return broken\nend\nfunction g()\n return 1\nend")
        @test errors["broken(Int)"] == sum_error
        @test !haskey(errors, "g()")
    end

    @testset "each form of a type that waits for a later step is refused, with one error where it stands" begin
        not_yet = " is not in the language yet: step 4 of plan/pending/a-call-selects-its-method-when-the-program-runs.md gives it"
        box = "struct Box\n size::Int\nend\n"
        definition_errors(text) = Dict(slot => errors isa Vector{Tuple{Int,String}} ? [(line, replace(message, not_yet => "")) for (line, message) in errors] : errors for (slot, errors) in find_check_errors(text))
        # A type in the arguments, the result, a keyword, a field and an expression.
        for (type, refused) in ("Type{Box}" => "Type{Box}", "Val{:a}" => "Val{:a}", "Union{Nothing,Type}" => "Type", "Vector{Val{:a}}" => "Val{:a}", "Tuple{Int,Type{Box}}" => "Type{Box}", "NTuple{2,Val{1}}" => "Val{1}")
            error = "the type $refused"
            slot = "f($(replace(type, "NTuple{2,Val{1}}" => "Tuple{Val{1},Val{1}}")))"
            @test definition_errors(box * "function f(x::$type)\n return 1\nend") == Dict(slot => [(1, error)])
            @test definition_errors(box * "function f(x::Int; y::$type = x)\n return 1\nend") == Dict("f(Int)" => [(1, error)])
            @test definition_errors(box * "function f()::$type\n return 1\nend") == Dict("f()" => [(1, error)])
            @test definition_errors(box * "struct Bag\n x::$type\nend") == Dict("Bag" => [(2, error)])
            for value in ("x isa $type", "x::$type", "(y::$type) -> 1", "$type[]", "hasmethod(f, Tuple{$type})", "invoke(f, Tuple{$type}, x)", "(1, x::$type)", (type == "Union{Nothing,Type}" || startswith(type, "Ptr") ? () : (type,))...)
                @test definition_errors(box * "function f(x)\n return $value\nend") == Dict("f(Any)" => [(2, error)])
            end
        end
        @test definition_errors(box * "function f(x)\n function g(y)::Val{1}\n  return y\n end\n return g(x)\nend")["f(Any)"] == [(2, "the type Val{1}")]
        # The error stands at the method, and each caller waits for the method.
        @test definition_errors(box * "function f(::Type{T}, x) where {T}\n return T(x)\nend\nfunction g()\n return f(Box, 3)\nend") ==
              Dict("f(Type, Any)" => [(1, "the type Type{T}")], "f(Type, Any) where {_}" => "f(Type, Any)", "g()" => "f(Type, Any)")
        for (value, type) in ("Val(:a)" => "Val", "Val{:a}()" => "Val{:a}", "typeof(x) === Val{1}" => "Val{1}", "f(Val(:a))" => "Val")
            @test definition_errors(box * "function f(x)\n return $value\nend") == Dict("f(Any)" => [(2, "the type $type")])
        end
    end

    @testset "a call with a value of an open type waits for part 3, when a method with type parameters can take it" begin
        wait_for(method, type) = [(2, "the selection of $method for a value of the type $type$(Compiler.NOT_IN_RUN_YET)")]
        @test find_check_errors("function f(x::T) where {T}\n return x\nend\nfunction g()\n return f(1)\nend") == Dict()
        methods = "function f(x::Vector{T}) where {T}\n return 1\nend\nfunction f(x)\n return 2\nend\nfunction f(x::Int)\n return 3\nend\n"
        for (call, waits) in ("f([1])" => false, "f(x)" => true, "hasmethod(f, Tuple{Bool})" => false, "hasmethod(f, Tuple{typeof(x)})" => true, "f(1)" => false,
                              "invoke(f, Tuple{Bool}, true)" => false, "invoke(f, Tuple{typeof(x)}, x)" => true, "invoke(f, Tuple{Any}, x)" => false)
            @test find_check_errors(methods * "function g(x)\n return $call\nend") == (waits ? Dict("g(Any)" => wait_for("f(Vector)", "Any")) : Dict())
        end
        # The slot has a limit before the use of its number, and the name of the limit can have one letter.
        for name in ("T", "Item"), (type, value) in ("A" => "x", "Vector{A}" => "$name[]")
            errors = find_check_errors("abstract type $name end\nfunction f(x::A, y::$type) where {A<:$name}\n return 1\nend\nfunction g(x::$name)\n return f(x, $value)\nend")
            @test errors == Dict("g($name)" => wait_for("f(#1<:$name, $(replace(type, "A" => "#1")))", name))
        end
        # Only a method with a keyword takes a call with keywords.
        for (keyword, waits) in ("; k = 1" => true, "" => false), call in ("f(true; k = 2)", "f(x; k = 2)")
            errors = find_check_errors("function f(x::Vector{T}$keyword) where {T}\n return 1\nend\nfunction f(x; k = 1)\n return k\nend\nfunction g(x)\n return $call\nend")
            @test errors == (waits && call == "f(x; k = 2)" ? Dict("g(Any)" => wait_for("f(Vector)", "Any")) : Dict())
        end
        # The slots that the compiler makes for default values and for keywords, a closure, and a method of a function of the language.
        errors = find_check_errors("function f(x::T, y::T = x; z::T) where {T}\n return 1\nend\nfunction g()\n return f(1; z = 2)\nend\nfunction h()\n return (x -> f(x; z = 1))(1)\nend")
        @test errors == Dict("h()" => wait_for("f(#1)", "Any"), "Closure {1, h()}(Any)" => "h()")
    end

    @testset "a method with type parameters has a check of its own" begin
        definitions = """
            abstract type Item end
            struct Label <: Item size::Int end
            struct Box{T} value::T end
            mutable struct Slot{T} value::T end
            struct Bag{T<:Item} value::T end
            function find_first(items::Vector{T}) where {T} return items[1] end
            function hold(box::Box{T}) where {T} return box end
            function call_with(compute::F) where {F} return compute(1) end
            """
        own_errors(text) = [message for (_, message) in get(find_check_errors(definitions * text), "f($(match(r"\((.*?)[:;)]", text).match == "()" ? "" : match(r"^function f\(\w+::(\w+)", text)[1] |> name -> name == "T" ? "Any" : name))", [])]
        # An error that no type of `T` takes away.
        for (text, message) in (
                "function f(box::Box{T}) where {T} return box.size end" => "Box{T} has no field size",
                "function f(box::Box{T}) where {T} return size end" => "there is no variable or constant size",
                "function f(box::Box{T}) where {T} return missing_function(box.value) end" => "there is no function or struct missing_function",
                "function f(box::Box{T}) where {T} return hold(box, box) end" => "there is no hold(Box{T}, Box{T}); hold exists as hold(Box)",
                "function f(box::Box{T}) where {T} return hold(box.value, 1) end" => "there is no hold(T, Int); hold exists as hold(Box)",
                "function f(box::Box{T}) where {T} return find_first(box) end" => "there is no find_first(Box{T}); find_first exists as find_first(Vector)",
                "function f(box::Box{T}) where {T} box.value = 3; return box end" => "Box{T} is no `mutable struct`, so its fields can not change",
                "function f(box::Box{T}) where {T} if box isa Box{Int} return box.value + \"a\" end; return 2 end" => "`+` needs two numbers, it gets Int and String",
                "function f(item::T) where {T} return Box{T}(item, item) end" => "Box{T} has 1 fields, it gets 2 values",
                "function f(item::T) where {T} return Box{T}(item).size end" => "Box{T} has no field size",
                "function f(items::Vector{T}) where {T} add = item -> begin return items.size end; return add(1) end" => "Vector{T} has no field size",
                "function f(item::T; size::Int = 3) where {T} return size.x end" => "Int has no field x",
                "function f(item::T) where {T} read = (size::Int) -> item; return read(\"a\") end" => "the value 1 of Closure {1, f(Any)} is Int, the value gives String",
                "function f(item::T) where {T} read = (size::Int) -> item; return read(1, 2) end" => "Closure {1, f(Any)} takes 1 values, the call gives 2",
                "function f(box::Box{T}) where {T} return box(1) end" => "a call needs a function, box gives Box{T}",
                "function f(box::Box{T}) where {T} count = 0; count = \"a\"; return count end" => "count is Int, the value gives String")
            @test own_errors(text) == [message]
        end
        # A type of `T` can make each of these right, so the exact code of a call says it.
        for text in ("function f(slot::Slot{T}) where {T} slot.value = 3; return slot end",
                     "function f(items::Vector{T}) where {T} best = 0; for item in items best = item end; return best + 1 end",
                     "function f(items::Vector{T}) where {T} best = nothing; for item in items best = item end; if best === nothing return 0 end; return best.size end",
                     "function f(item::T) where {T} if T === Int return 1 end; return \"another\" end",
                     "function f(items::Vector{T}) where {T} add = item -> items[1]; return add(1) + 1 end",
                     "function f(item::T)::T where {T} return 3 end",
                     "function f(item::T) where {T} read = (size::Int) -> item; return call_with(read) end",
                     "function f(item::T) where {T} return Bag{T}(item) end",
                     "function f(box::Box{T}) where {T} return hasmethod(hold, Tuple{T}) end")
            @test own_errors(text) == []
        end
        for text in ("function f(item::Int; size::T = 1) where {T} return 1 end", "function f(item::Int; size::T) where {T} return T[] end")
            @test own_errors(text) == ["the value of a keyword gives T no type in the language yet, so name T in the type of an argument before the `;`"]
        end
        # The limit of `T` says more, and a call can leave `T` without a type.
        limited(text, slot) = get(find_check_errors(definitions * text), slot, [])
        @test limited("function f(item::T) where {T<:Item} return item::Int end", "f(Item)") == [(1, "item gives T, which is never a Int")]
        @test limited("function f(item::T) where {T<:Item} return item::Label end", "f(Item)") == []
        lost = [(1, "a call can leave T without a type, and this place uses it")]
        @test limited("function f(item::Union{Nothing,T}) where {T} return T[] end", "f(Any)") == lost
        @test limited("function f(items::Vector{Union{Nothing,T}}) where {T} return T[] end", "f(Vector{Union{Nothing,#1}})") == lost
        @test limited("function f(items::Vector{Union{Nothing,Vector{T}}}) where {T} return T[] end", "f(Vector{Union{Nothing,Vector{#1}}})") == []
        @test limited("function f(item::Union{Nothing,T}) where {T} return item end", "f(Any)") == []
        # The limit is a type, also when nothing else uses it.
        @test limited("function f(items::Vector{T}) where {T<:Missing} return 1 end", "f(Vector{<:Missing})") == [(1, "there is no type Missing")]
        @test limited("function g() return 1 end\nfunction f(item::T) where {T<:Union{Int,g}} return 1 end", "f(Union{Int,g})") == [(1, "there is no type g")]
        @test limited("function f(item::T, other::S) where {T<:Item, S<:Vector{T}} return 1 end", "f(#1<:Item, Vector{<:#1})") == []
    end

    @testset "a method of a type in braces" begin
        definitions = """
            abstract type Item end
            struct Label <: Item size::Int end
            struct Box{T} value::T end
            struct Bag{T<:Item} item::T end
            struct Two{A,B} first::A; second::B end
            struct Short{T} value::T; function Short(value::T) where {T} return new{T}(value) end end
            struct Kept{T} value::T; function Kept{T}(value, count::Int) where {T} return new(value::T) end end
            struct Made{P,Q<:Vector{P}} first::Q end
            abstract type Shape{T} end
            function area(x::Int) return x end
            """
        find_messages(text) = Dict(slot => [message for (_, message) in errors] for (slot, errors) in find_check_errors(definitions * text))
        @test find_messages("") == Dict()
        same_values(method, name) = "$method takes the same values as the default constructor of $name; this method makes the value with `new`"
        # The braces behind the name of the method.
        for (text, slot, message) in (
                ("function Label{T}(x::Int) where {T} return 1 end", "Label{#1}(Int)", "Label has no type parameters, so nothing stands in braces behind it"),
                ("function Box{T,S}(x::T) where {T,S} return 1 end", "Box{#1,#2}(#1)", "Box takes 1 type in its braces, and not 2"),
                ("function area{T}(x) where {T} return 1 end", "area{#1}(Any)", "area is no type, so nothing stands in braces behind the name of its method"),
                ("function Gone{T}(x) where {T} return 1 end", "Gone{#1}(Any)", "there is no type Gone"),
                ("function Bag{Int}(x::Int) return 1 end", "Bag{Int}(Int)", "T of Bag takes only a type below Item, and not Int"),
                # No program of Julia can have a second method with the types of a default constructor.
                ("function Box{T}(x) where {T} return Box{T}(x::T) end", "Box{#1}(Any)", same_values("Box{#1}(Any)", "Box")),
                ("function Box(x::T) where {T} return Box{T}(x) end", "Box(Any)", same_values("Box(Any)", "Box")),
                ("function Two{A,B}(a, b) where {A,B} return 1 end", "Two{#1,#2}(Any, Any)", same_values("Two{#1,#2}(Any, Any)", "Two")),
                ("function Bag{T}(x) where {T<:Item} return 1 end", "Bag{#1<:Item}(Any)", same_values("Bag{#1<:Item}(Any)", "Bag")))
            @test find_messages(text) == Dict(slot => [message])
        end
        for text in ("function Shape{T}(x::T) where {T} return Box{T}(x) end\nfunction f() return Shape{Int}(3).value + 1 end", "function Bag{T}(x) where {T} return 1 end", "function Box{T}(x::T) where {T} return 1 end",
                     "function Box{Int}(x::String) return Box{Int}(ncodeunits(x)) end\nfunction f() return Box{Int}(\"a\").value + 1 end", "function Two{A}(a::A) where {A} return Two{A,Int}(a, 3) end\nfunction f() return Two{String}(\"a\").second + 1 end",
                     "function Kept{T}(value::T) where {T} return Kept{T}(value, 1) end\nfunction f() return Kept{Int}(3).value + 1 end")
            @test find_messages(text) == Dict()
        end
        # The default constructor of a type has the limits of the struct, so it accepts no more types than a method without them.
        @test find_messages("function Bag{T}(x::T, y::Int = 2) where {T} return Bag{T}(x) end\nfunction f() return Bag{Label}(Label(3)) end") ==
            Dict("f()" => ["the call Bag{Label}(Label) fits Bag{#1}(#1) and Bag{Label}(Label), and none of them accepts fewer types; Bag{Label}(Label) is the default constructor, " *
                           "so write the limits of Bag in the other method too: `where {T<:Item}`"])
        # The calls: `Box(3)` reaches no method of `Box{T}`, and `Short{Int}(3)` no method of `Short`.
        methods = "function Box{T}(x::T, y::T) where {T} return Box{T}(y) end\nfunction Bag{T}() where {T<:Item} return Bag{T}(T(4)) end\n"
        for (call, message) in (
                "Box{Int}(3, 4)" => "", "Box{Int}(3)" => "", "Short(3)" => "", "Kept{Int}(3, 4)" => "", "Bag{Label}()" => "", "Made{Int,Vector{Int}}([3])" => "",
                "Box(3, 4)" => "there is no Box(Int, Int); Box exists as Box(Any)", "Box{Int}(\"a\")" => "field value needs Int, the value gives String",
                "Box{Int}(3, 4.0)" => "there is no Box{Int}(Int, Float64); Box{Int} exists as Box{#1}(#1, #1), Box{Int}(Int)", "Box{Int}()" => "there is no Box{Int}(); Box{Int} exists as Box{#1}(#1, #1), Box{Int}(Int)",
                "Short{Int}(3)" => "there is no Short{Int}(Int); Short exists as Short(Any)", "Kept{Int}(3)" => "there is no Kept{Int}(Int); Kept{Int} exists as Kept{#1}(Any, Int)",
                "Kept(3)" => "there is no Kept(Int); Kept exists as Kept{#1}(Any, Int)", "Kept(3, 4)" => "there is no Kept(Int, Int); Kept exists as Kept{#1}(Any, Int)",
                "Bag{Int}()" => "T of Bag takes only a type below Item, and not Int", "Made{Label,Vector{Int}}([3])" => "Q of Made takes only a type below Vector{Label}, and not Vector{Int}",
                "Two{Int}(3, 4)" => "there is no Two{Int}(Int, Int); Two exists as Two(Any, Any)", "Box{Int}(3, 4; count = 1)" => "Box{#1}(#1, #1) has no keyword count")
            @test find_messages(methods * "function f() return $call end") == (message == "" ? Dict() : Dict("f()" => [message]))
        end
        # The default constructor changes a number to the type of the field also beside a method of the type in braces, and also when another value has an open type.
        for call in ("Mix{Item,Int}(3.0, Label(1))", "Mix{Item,Int}(3.0, x)", "Mix{Item,Int}(UInt8(3), x)")
            text = "struct Mix{A,B} count::B; item::A end\nfunction Mix{A,B}(count::B) where {A,B} return Mix{A,B}(count, Label(2)) end\nfunction f(x::Item) return $call.count + 1 end"
            @test find_messages(text) == Dict()
        end
        # A call of a type parameter is a call of its type in each exact code. Where the type can not take the value, the exact code stops, and this is no error.
        @test find_messages(methods * "function f(x::T) where {T} return T(3) end\nfunction g() return f(1.5) + 0.5 end\nfunction h() return f(Label(2)).size end\nfunction k() return f(\"a\") end") == Dict()
    end

    @testset "a value of an unknown type fits each type that its limit shares" begin
        definitions = "abstract type Item end\nstruct Label <: Item size::Int end\nfunction h(pair::Tuple{Int,Item}) return 1 end\nfunction k(pair::Tuple{Int,Any}) return 2 end\nfunction m(x::Int) return 3 end\n"
        for call in ("k((1, x))", "h((1, x))", "h(x)", "m(x)", "k((x, x))")
            @test find_check_errors(definitions * "function f(x::T) where {T} return $call end") == Dict()
        end
        # A tuple type is below no other type than `Any`, so no value of a type below `Item` is a tuple.
        @test find_check_errors(definitions * "function f(x::T) where {T<:Item} return h(x) end") ==
            Dict("f(Item)" => [(1, "there is no h(T); h exists as h(Tuple{Int,Item})")])
    end

    @testset "a method with a type that is not in the language is the obstacle, also when its type parameter has no type" begin
        definitions = "struct Bag{T} value::Int end\nstruct Kind{T} kind::Type{Int}; value::T end\n"
        for (methods, call, obstacle) in (("function h(x::Type{Int}) where {P} while P > 0 end; return x end", "h(5)", "h(Type{Int})"),
                                          ("function h(x::Type{Int}; size::Int = 1) where {P} return P end", "h(5; size = 2)", "h(Type{Int})"),
                                          ("function Bag{T}(x::Type{Int}) where {T} return Bag{T}(3) end", "Bag{Int}(\"a\")", "Bag{#1}(Type{Int})"),
                                          ("", "Kind(5, 6)", "Kind"), ("", "Kind{String}(5, 6)", "Kind"))
            @test check_program(make_program(definitions * methods * "\nfunction f(x::Int) return $call end"))["f(Int)"].blocked_by == obstacle
        end
    end

    @testset "a type with more types in its braces than its definition takes is an error where it stands, and fits no value" begin
        definitions = "struct Plain end\nabstract type Holder{T} end\nstruct Box{T} <: Holder{T} item::T end\nstruct Twice{T} <: Holder{Box{T}} item::T end\n"
        plain, box = [(1, "Plain has no type parameters, so nothing stands in braces behind it")], [(1, "Box takes 1 type in its braces, and not 2")]
        for (head, slot, error, value) in (("h(x::Plain{Vector{P}}) where {P}", "h(Plain{Vector{#1}})", plain, "Plain"), ("h(x::Box{Int,Int})", "h(Box{Int,Int})", box, "Box"),
                                           ("h(x::Box{P,Int}) where {P}", "h(Box{<:Any,Int})", box, "Box"), ("h(x::Holder{<:Box{Int,Int}})", "h(Holder{<:Box{Int,Int}})", box, "Twice"),
                                           ("h(x::Holder{<:Box{P,Int}}) where {P}", "h(Holder{<:Box{#1,Int}})", box, "Twice"),
                                           ("h(x::Holder{Box{P,Int}}) where {P}", "h(Holder{Box{#1,Int}})", box, "Twice"))
            # Another method takes the values, or a call looks for a method.
            for other in ("function h(x::$value) return 2 end", "function f(x::$value) return h(x) end")
                @test find_check_errors("$(definitions)function $head return 1 end\n$other")[slot] == error
            end
        end
    end

    @testset "two methods that accept the same calls are one method in Julia" begin
        definitions = "abstract type Item end\nstruct Label <: Item size::Int end\nstruct Bag{T<:Item} item::T end\n"
        find_messages(text) = Dict(slot => [message for (_, message) in errors] for (slot, errors) in find_check_errors(definitions * text))
        # The error is at the method with type parameters.
        for (parameters, type, other_types, slot, other_slot) in (
                ("a::T, b::T) where {T<:Int}", "Int", "a::Int, b::Int", "f(#1<:Int, #1)", "f(Int, Int)"),
                ("a::Bag{<:Item}, b::Vector{T}, c::T) where {T}", "Int", "a::Bag, b::Vector{T}, c::T) where {T}", "", ""),
                ("a::Union{T,Item}, b::T) where {T<:Item}", "Item", "a::Item, b::Item", "f(Union{#1<:Item,Item}, #1)", "f(Item, Item)"))
            text = "function f($parameters return 1 end\nfunction f($other_types$(endswith(other_types, "}") ? "" : ")") return 2 end"
            found = find_messages(text)
            if slot == ""
                @test length(found) == 2 && all(messages -> occursin("accept the same calls", only(messages)), values(found))
            else
                @test found == Dict(slot => ["$slot and $other_slot accept the same calls, and Julia has one method for them; take one of them away"])
            end
        end
        # One more call for one of the two methods, and they are two methods.
        for text in ("function f(a::T, b::T) where {T<:Union{Int,String}} return 1 end\nfunction f(a::Int, b::Int) return 2 end",
                     "function f(a::Vector{T}, b::T) where {T<:Int} return 1 end\nfunction f(a::Vector{Int}, b::Int) return 2 end",
                     "function f(a::T, b::T) where {T<:Int} return 1 end\nfunction f(a::Int, b::Int, c::Int) return 2 end")
            @test find_messages(text) == Dict()
        end
    end

    @testset "a union in braces has no member below another one" begin
        definitions = "abstract type Item end\nstruct Label <: Item size::Int end\nstruct Box{T} value::T end\n"
        advice(text, type = "Union{Item,Label}", member = "Label") = Dict(text => ["write Item in place of $type in braces, because $member is below Item"])
        find_messages(text) = Dict(slot => [message for (_, message) in errors] for (slot, errors) in find_check_errors(definitions * text))
        for call in ("Union{Label,Item}[]", "Union{Label,Item}[Label(1)]", "Vector{Union{Label,Item}}(undef, 3)", "Box{Union{Label,Item}}(Label(1))", "Tuple{Int,Union{Label,Item}}[]")
            @test find_messages("function f() return $call end") == advice("f()")
        end
        @test find_messages("function f(x::T) where {T<:Item} return Union{T,Item}[] end") == advice("f(Item)", "Union{T,Item}", "T")
        @test find_messages("function f(x) return x isa Vector{Union{Label,Item}} end") == advice("f(Any)")
        # Outside of braces each value of the union is a value of the wider member.
        @test find_messages("function f(x::Union{Label,Item}) return x isa Label end\nfunction g() return f(Label(1)) end") == Dict()
    end

    @testset "a test whose exact code always stops runs" begin
        head = "struct Label size::Int end\nfunction get_largest(items::Vector{T}) where {T} if items[1] < items[2] return items[2] end; return items[1] end\n"
        @test find_check_errors(head * "function test_order()\n return get_largest([Label(1), Label(2)]).size == 2\nend") == Dict()
        # A test whose code gives no value is an error.
        @test find_check_errors(head * "function test_order()\n get_largest([1, 2])\n return\nend") == Dict("test_order()" => [(1, "a test gives a Bool, test_order() gives nothing")])
    end

    @testset "the errors of a type with type parameters" begin
        definitions = "abstract type Item\nend\nabstract type Holder{T}\nend\nstruct Label <: Item\n size::Int\nend\nstruct Box{T} <: Holder{T}\n value::T\nend\nstruct Bag{T<:Item}\n item::T\nend\n"
        type_errors(text) = find_check_errors(definitions * text)
        # Each place of a type gives the same error.
        for (type, message) in ("Box{Int,Int}" => "Box takes 1 type in its braces, and not 2", "Label{Int}" => "Label has no type parameters, so nothing stands in braces behind it",
                                "Bag{Int}" => "T of Bag takes only a type below Item, and not Int", "Gone{Int}" => "there is no type Gone", "Box{Gone}" => "there is no type Gone",
                                "Vector{Box{Bag{String}}}" => "T of Bag takes only a type below Item, and not String")
            @test type_errors("function f(value::$type)\n return 1\nend") == Dict("f($type)" => [(1, message)])
            @test type_errors("function f()::$type\n return 1\nend") == Dict("f()" => [(1, message)])
            @test type_errors("struct Row\n value::$type\nend") == Dict("Row" => [(2, message)])
            @test type_errors("function f(value)\n return value isa $type\nend") == Dict("f(Any)" => [(2, message)])
            @test type_errors("const Name = $type") == Dict("Name" => [(1, message)])
        end
        # A definition with type parameters is checked for the types that they can have.
        for (text, errors) in ("struct Row{T}\n value::Gone{T}\nend" => ["Row" => [(2, "there is no type Gone")]], "struct Row{T<:Gone}\n value::T\nend" => ["Row" => [(1, "there is no type Gone")]],
                               "struct Row{T<:Label}\n value::Bag{T}\nend" => [], "struct Row{T}\n value::Bag{T}\nend" => [],
                               "struct Row{T<:Vector}\n value::Bag{T}\nend" => ["Row" => [(2, "T of Bag takes only a type below Item, and not #T {Vector}")]],
                               "struct Row{T}\n row::Row{T}\nend" => ["Row" => [(1, "Row holds itself")]], "struct Row{T}\n row::Box{Row{Int}}\nend" => ["Row" => [(1, "Row holds itself")]],
                               "struct Row{T}\n rows::Vector{Row{T}}\n next::Union{Nothing,Row{T}}\nend" => [],
                               "struct Row <: Holder\nend" => ["Row" => [(1, "the supertype Holder needs a type for each type parameter of Holder")]],
                               "struct Row <: Holder{Row}\nend" => [], "struct Row <: Box{Int}\nend" => ["Row" => [(1, "Box{Int} is a struct, so it can not be a supertype")]],
                               "abstract type Low{T} <: High{T}\nend\nabstract type High{T} <: Low{T}\nend" => ["Low" => [(1, "Low is above itself in its supertypes")], "High" => [(1, "High is above itself in its supertypes")]],
                               "const Name = Vector{Name}" => ["Name" => [(1, "the meaning of Name needs Name itself")]])
            @test type_errors(text) == Dict{String,Any}(errors)
        end
        # A definition with an error blocks each one that uses a type of it.
        errors = type_errors("struct Row{T}\n value::Gone\nend\nfunction f(row::Row{Int})\n return 1\nend\nfunction g(rows::Vector{Row})\n return 1\nend\nstruct Table\n row::Row{Int}\nend")
        @test errors == Dict("Row" => [(2, "there is no type Gone")], "f(Row{Int})" => "Row", "g(Vector{Row})" => "Row", "Table" => "Row{Int}")
        # An error of one type only stands where the program names this type.
        @test type_errors("struct Row{T}\n value::Bag{T}\nend\nfunction f(row::Row{Int})\n return 1\nend\nfunction g(row::Row{Label})\n return 1\nend") ==
              Dict("f(Row{Int})" => [(4 - 3, "Row{Int} has no value: T of Bag takes only a type below Item, and not Int")])
        # The values of a type.
        for (value, message) in ("Box{Int}()" => "Box{Int} has 1 fields, it gets 0 values", "Box{Int}(3).size" => "Box{Int} has no field size",
                                 "Box{Int}(\"a\")" => "field value needs Int, the value gives String", "Vector" => "the type Vector as a value$(Compiler.NOT_CHECKED_YET)",
                                 "value isa Vector{<:Item}" => "the test of a value of the type Any for Vector{<:Item}$(Compiler.NOT_IN_RUN_YET)")
            @test type_errors("function f(value)\n return $value\nend") == Dict("f(Any)" => [(2, message)])
        end
        # A name for a type takes more types in braces, and only a call that needs no form of its own can have such a name.
        names = "struct Slot{T,S}\n first::T\n second::S\nend\nconst Bin = Slot{Int}\nconst Low = Slot{<:Item}\nconst Row = Vector\nconst Numbers = Vector{Int}\nconst Way = Ptr{UInt8}\nconst Job = Task\nconst Size = Int\n"
        for (call, message) in ("Bin{Label}(1, Label(2)).second.size" => "", "Row{Int}[]" => "", "Numbers[]" => "", "Size(2.0)" => "", "Bin{Label}[]" => "",
                                "Bin{Label,Int}(1, 2)" => "Slot takes 2 types in its braces, and not 3",
                                "Low{Int}(1, 2)" => "Slot{<:Item}{Int} gives types to a type that has a limit in its braces; write all types of Slot here",
                                "value isa Low{Label}" => "Slot{<:Item}{Label} gives types to a type that has a limit in its braces; write all types of Slot here",
                                "Row{Int}()" => "Row is a name for Vector, which a call can not have; write the type itself here",
                                "Numbers(3)" => "Numbers is a name for Vector{Int}, which a call can not have; write the type itself here",
                                "Way()" => "Way is a name for Ptr{UInt8}, which a call can not have; write the type itself here",
                                "Job()" => "Job is a name for Task, which a call can not have; write the type itself here")
            @test type_errors(names * "function f(value)\n return $call\nend") == (message == "" ? Dict() : Dict("f(Any)" => [(2, message)]))
        end
        @test type_errors(names * "function f(value::Low{Int})\n return 1\nend") ==
              Dict("f(Low{Int})" => [(1, "Slot{<:Item}{Int} gives types to a type that has a limit in its braces; write all types of Slot here")])
        # A struct of a program can have the name of a type that only the compiler makes, such as that of a closure.
        for name in ("Closure", "Typeof", "Shared")
            @test type_errors("struct $name{T}\n value::T\nend\nfunction f(x::$name{Int})\n return x.value\nend\nfunction g()\n return f($name{Int}(1))\nend") == Dict()
        end
    end

    @testset "a default value gives a method of default values" begin
        program = make_program("""
            function f(a::Int, b::Int = a + 1, c::Int = b * 2)
                return a + b + c
            end
            function g()
                return f(1) + f(1, 2) + f(1, 2, 3)
            end
            """)
        @test all(is_valid, values(check_program(program)))
        types = filter(((slot, _),) -> !Giulia.is_made_slot(slot), find_result_types(program))
        @test types == Dict("f(Int, Int, Int)" => "Int", "g()" => "Int")
        @test types == find_julia_result_types(program)
        @test sort(collect(values(check_program(program)["g()"].called_slots))) == ["default f(Int)", "default f(Int, Int)", "f(Int, Int, Int)"]
        @test find_check_errors("function f(a::Int, b::Float64 = a)\n return b\nend") ==
              Dict("f(Int, Float64)" => [(1, "the argument b needs Float64, a gives Int")])
        # Julia keeps only the later one of two methods with the same types.
        @test find_check_errors("function f(a::Int, b::Int = 2)\n return b\nend\nfunction f(a::Int)\n return a\nend") ==
              Dict("f(Int, Int)" => [(1, "the default value makes a second method f(Int)")])
        @test find_check_errors("function f(a::Int, b::Int = 2)\n return b\nend\nfunction f(a::Int, b::String = \"b\")\n return a\nend") ==
              Dict("f(Int, Int)" => [(1, "the default value makes a second method f(Int)")],
                   "f(Int, String)" => [(1, "the default value makes a second method f(Int)")])
        @test find_check_errors("function f(a::Int, b::Int = 2)\n return b\nend\nfunction g()\n return f()\nend") ==
              Dict("g()" => [(2, "there is no f(); f exists as f(Int, Int)")])
    end

    @testset "a call with keywords calls the slot of the keywords that it gives" begin
        program = make_program("""
            function draw(text::String; color::Int = 0, size::Int = color + 12)
                return size
            end
            function g()
                return draw("a") + draw("a"; size = 1) + draw("a"; color = 1, size = 2) + draw("a"; size = 2, color = 1)
            end
            """)
        @test all(is_valid, values(check_program(program)))
        types = filter(((slot, _),) -> !Giulia.is_made_slot(slot), find_result_types(program))
        @test types == Dict("draw(String)" => "Int", "g()" => "Int")
        @test types == find_julia_result_types(program)
        @test sort(filter(!startswith("type "), collect(values(check_program(program)["g()"].called_slots)))) ==
              ["draw(String)", "draw(String; color::Int, size::Int)", "draw(String; size::Int)", "draw(String; size::Int, color::Int)"]
        # The result type of the slot of a call gives the error of a keyword.
        draw = "function draw(text::String; size::Int, mark::Any = 1)\n return size\nend\n"
        @test find_check_errors(draw * "function g()\n return draw(\"a\"; weight = 1)\nend") == Dict("g()" => [(2, "draw(String) has no keyword weight")])
        @test find_check_errors(draw * "function g()\n return draw(\"a\"; size = 1.5)\nend") ==
              Dict("g()" => [(2, "the keyword size of draw(String) needs Int, the call gives Float64")])
        @test find_check_errors(draw * "function g()\n return draw(\"a\"; mark = 2)\nend") == Dict("g()" => [(2, "draw(String) needs the keyword size")])
        @test find_check_errors(draw * "function g()\n return draw(\"a\")\nend") == Dict("g()" => [(2, "draw(String) needs the keyword size")])
        @test find_check_errors(draw * "function g()\n return draw(1; size = 1)\nend") == Dict("g()" => [(2, "there is no draw(Int); draw exists as draw(String)")])
        @test find_check_errors("function f(a::Int; b::Float64 = a)\n return b\nend") == Dict("f(Int)" => [(1, "the keyword b needs Float64, a gives Int")])
        # The limits: a method with keywords has no conditions, and it is no test.
        @test find_check_errors("function f(a::Int; b::Int = 1)\n requires(a > 0)\n return b\nend") ==
              Dict("f(Int)" => [(2, "a condition of a method with keywords is not in the language yet")])
        @test find_check_errors("function f(a::Int; b::Int = 1)\n declares(no_outside_effect)\n return b\nend") ==
              Dict("f(Int)" => [(2, "a `declares` of a method with keywords is not in the language yet")])
        @test find_check_errors("function f(a::Int; b::Int = 1)\n keeps(ends)\n return b\nend") ==
              Dict("f(Int)" => [(2, "a `keeps` of a method with keywords is not in the language yet")])
        @test find_check_errors("function test_size(; size::Int = 1)\n return size\nend") == Dict()
        # A method with keywords that calls itself needs a written result type, and the error names the definition.
        down = "function down(n::Int; total::Int = 0)\n if n == 0\n return total\n end\n return down(n - 1; total = total + n)\nend"
        @test find_check_errors(down) == Dict("down(Int)" => [(5, "down(Int) calls itself and has no written result type")])
        @test find_check_errors(replace(down, "down(n - 1; total = total + n)" => "down(n - 1)")) ==
              Dict("down(Int)" => [(5, "down(Int) calls itself and has no written result type")])
        @test find_check_errors(replace(down, "total::Int = 0)" => "total::Int = 0)::Int")) == Dict()
        # After this error, an operation with a value of an open type gives the errors of the operation alone, whatever questions the compiler asked before.
        start = "abstract type Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Other\n size::Int\nend\nfunction Base.:-(a::Box, b::Int)\n return a.size - b\nend\n"
        again = "function f(value::Any, shape::Shape, other::Union{Other,Nothing})\n again = f(value, shape, other)\n left = value + 1\n less = shape - 1\n more = other + 1\n return again\nend\n"
        first = "function a(value::Any, shape::Shape)\n left = value + 1\n return shape - 1\nend\nfunction b(other::Union{Other,Nothing})\n return other + 1\nend\n"
        missing_error = only(find_check_errors(start * first)["b(Union{Nothing,Other})"])[2]
        for text in (again, first * again)
            @test find_check_errors(start * text)["f(Any, Shape, Union{Nothing,Other})"] ==
                  [(2, "f(Any, Shape, Union{Nothing,Other}) calls itself and has no written result type"), (5, missing_error)]
        end
        # After this error, a call that has no fault gives no other error, whatever questions the compiler asked before.
        push_again = "function f(boxes::Vector{Shape}, shape::Shape)\n again = f(boxes, shape)\n push!(boxes, shape)\n return again\nend\n"
        push_first = "function a(boxes::Vector{Shape}, shape::Shape)\n push!(boxes, shape)\n return 1\nend\n"
        for text in (push_again, push_first * push_again)
            @test find_check_errors("abstract type Shape end\nstruct Box <: Shape\n size::Int\nend\n" * text) ==
                  Dict("f(Vector{Shape}, Shape)" => [(2, "f(Vector{Shape}, Shape) calls itself and has no written result type")])
        end
        # A call that closes the circle and whose method the run can not select has both errors, whatever questions the compiler asked before.
        refused = "function f(value::Any)\n again = f(value)\n return value == value\nend\nfunction f(values::Vector{T}) where {T}\n return 1\nend\n"
        asked = "function a(value::Any)\n return value == value\nend\n"
        for text in (refused, asked * refused)
            errors = find_check_errors(text)["f(Any)"]
            @test [line for (line, message) in errors] == [2, 2]
            @test "f(Any) calls itself and has no written result type" in last.(errors)
        end
    end

    @testset "a call with keywords can select its method when the program runs" begin
        shapes = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            struct Text <: Shape
            end
            function area(shape::Box; scale::Int = 1)
                return scale
            end
            function area(shape::Circle; scale::Float64, mark::Any = 1)
                return scale
            end
            """
        make_call(call) = shapes * "function g(shape::Shape, value::Any)\n return $call\nend"
        find_errors(call) = find_check_errors(make_call(call))
        find_type(call) = find_result_types(make_program(make_call(call)))["g(Shape, Any)"]
        # A value of an open type selects among the methods that can fit. A method that always throws for the keywords adds no type.
        @test find_type("area(shape; scale = value)") == "Any"
        @test find_type("area(shape; scale = 2)") == "Int"
        @test find_type("area(shape; scale = 2.0)") == "Float64"
        @test find_type("area(shape; scale = 2.0, mark = 1)") == "Float64"
        @test find_type("area(shape)") == "Int"
        # An open value of a keyword gets a test when the program runs.
        @test find_type("area(Box(1); scale = value)") == "Int"
        # The compiler refuses a call that throws for each method.
        obstacles(texts...) = Dict("g(Shape, Any)" => [(2, join(texts, "; "))])
        @test find_errors("area(shape; weight = 1)") in
              [obstacles(texts...) for texts in (("area(Box) has no keyword weight", "area(Circle) has no keyword weight"),
                                                 ("area(Circle) has no keyword weight", "area(Box) has no keyword weight"))]
        box, circle = "the keyword scale of area(Box) needs Int, the call gives String", "the keyword scale of area(Circle) needs Float64, the call gives String"
        @test find_errors("area(shape; scale = \"a\")") in [obstacles(box, circle), obstacles(circle, box)]
        @test find_errors("area(1; scale = value)") in
              [obstacles("there is no area(Int); area exists as $texts") for texts in ("area(Box), area(Circle)", "area(Circle), area(Box)")]
        # As in Julia, a call with keywords selects only among the methods that have a keyword, when one has.
        plain = "function wide(value::Any; size::Int = 1)\n return size\nend\nfunction wide(value::String)\n return value\nend\n"
        call(text) = plain * "function g(value::Any)\n return $text\nend"
        @test find_result_types(make_program(call("wide(\"a\"; size = 2)")))["g(Any)"] == "Int"
        @test find_result_types(make_program(call("wide(value; size = 2)")))["g(Any)"] == "Int"
        @test find_result_types(make_program(call("wide(\"a\")")))["g(Any)"] == "String"
        @test find_result_types(make_program(call("wide(value)")))["g(Any)"] == "Any"
        # Two methods with a keyword and no winner are an error, and a method without a keyword does not decide between them.
        pair = """
            function meet(a::Int, b::Any; size::Int = 1)
                return 1
            end
            function meet(a::Any, b::Int; size::Int = 1)
                return 2
            end
            function meet(a::Int, b::Int)
                return 3
            end
            """
        @test find_check_errors(pair * "function g()\n return meet(1, 2)\nend") == Dict()
        messages = find_check_errors(pair * "function g()\n return meet(1, 2; size = 1)\nend")["g()"]
        @test only(messages)[1] == 2 && occursin("meet(Int, Any)", only(messages)[2]) && occursin("meet(Any, Int)", only(messages)[2])
    end

    @testset "a call with exact types calls the method that accepts the fewest types" begin
        shapes = "abstract type Shape end\nabstract type Round <: Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Circle <: Round\n size::Int\nend\n"
        program = make_program(shapes * """
            function area(shape::Shape)
                return 0
            end
            function area(shape::Round)
                return 1
            end
            function area(value)
                return 2
            end
            function f()
                return area(Box(1)) + area(Circle(1)) + area(3)
            end
            """)
        @test Set(filter(slot -> endswith(slot, ")"), check_program(program)["f()"].called_slots)) == Set(["area(Shape)", "area(Round)", "area(Any)"])
        @test filter(((slot, _),) -> endswith(slot, ")"), find_result_types(program)) == Dict("area(Shape)" => "Int", "area(Round)" => "Int", "area(Any)" => "Int", "f()" => "Int")
        @test find_check_errors(shapes * "function g(a::Box, b::Shape)\n return 1\nend\nfunction g(a::Shape, b::Box)\n return 2\nend\nfunction h()\n return g(Box(1), Box(2))\nend") ==
              Dict("h()" => [(2, "the call g(Box, Box) fits g(Box, Shape) and g(Shape, Box), and none of them accepts fewer types; write a method for g(Box, Box), or make one of them narrower")])
        @test find_check_errors(shapes * "function g(a::Round)\n return 1\nend\nfunction h()\n return g(Box(1))\nend") ==
              Dict("h()" => [(2, "there is no g(Box); g exists as g(Round)")])
    end

    @testset "a call with a value of an open type selects its method when the program runs" begin
        shapes = "abstract type Shape end\nabstract type Round <: Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Circle <: Round\n size::Int\nend\n"
        program = make_program(shapes * "function g(a::Shape)\n return 1\nend\nfunction g(a::Round)\n return 2\nend\nfunction h(s::Shape)\n return g(s)\nend")
        @test "select g(Shape)" in check_program(program)["h(Shape)"].called_slots
        @test find_result_types(program)["h(Shape)"] == "Int"
        @test find_check_errors(shapes * "function g(a::Box)\n return 1\nend\nfunction h(s::Round)\n return g(s)\nend") ==
              Dict("h(Round)" => [(2, "there is no g(Round); g exists as g(Box)")])
        @test find_check_errors(shapes * "function g(a::Box)\n return 1\nend\nfunction g(a::Circle)\n return \"one\"\nend\nfunction h(s::Shape)\n return \"\$(g(s))\"\nend") ==
              Dict("h(Shape)" => [(2, "a text needs a value of an exact type, g(Shape) gives Any; test it with `isa` first")])
    end

    @testset "the places of a value of an open type, and the forms that need a test with `isa`" begin
        shapes = "abstract type Shape end\nabstract type Round <: Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Circle <: Round\n size::Int\nend\n"
        refused = [
            "function f(x)\n return \"\$x\"\nend" => ("f(Any)", 2, "a text needs a value of an exact type, x gives Any; test it with `isa` first"),
            "function f(x)\n return [x]\nend" => ("f(Any)", 2, "an array takes the type of its values, x gives the open type Any; write `Any[]` and `push!`"),
            "function f()\n return Union{Box,Circle}\nend" => ("f()", 2, "a union is no value in the language; write each of its types"),
            "function f(flag::Bool)\n x = nothing\n if flag\n  x = 1\n end\n return \"\$x\"\nend" =>
                ("f(Bool)", 6, "a text needs a value of an exact type, x gives Union{Nothing,Int}; test it with `isa` first"),
            "function f(x::Union{Nothing,Int}, y::Union{Nothing,Int})\n if x !== y\n  return \"\$x\"\n end\n return \"\"\nend" =>
                ("f(Union{Nothing,Int}, Union{Nothing,Int})", 3, "a text needs a value of an exact type, x gives Union{Nothing,Int}; test it with `isa` first"),
            "struct Holder\n shape::Shape\nend\nfunction f(x::Holder, y::Holder)\n return x === y\nend" =>
                ("f(Holder, Holder)", 2, "`===` compares no struct with a field of an open type, and Holder has one"),
            "struct Wrong <: Box\n size::Int\nend" => ("Wrong", 1, "Box is a struct, so it can not be a supertype"),
            "abstract type Loop <: Loop end" => ("Loop", 1, "Loop is above itself in its supertypes"),
            "function f()\n items = Shape[]\n push!(items, 1)\n return 0\nend" => ("f()", 3, "this array needs Shape, the value gives Int"),
            # A `finally` can start after each statement of the block and of the `catch`.
            "function f(x::Union{Int,Nothing})\n x === nothing && return \"\"\n y = \"\"\n try\n x = nothing\n finally\n y = \"\$x\"\n end\n return y\nend" =>
                ("f(Union{Nothing,Int})", 7, "a text needs a value of an exact type, x gives Union{Nothing,Int}; test it with `isa` first"),
            "function f(x::Union{Int,Nothing})\n x === nothing && return \"\"\n y = \"\"\n try\n y = \"a\"\n catch\n x = nothing\n finally\n y = \"\$x\"\n end\n return y\nend" =>
                ("f(Union{Nothing,Int})", 9, "a text needs a value of an exact type, x gives Union{Nothing,Int}; test it with `isa` first")]
        for (text, (slot, line, message)) in refused
            @test find_check_errors(shapes * text) == Dict(slot => [(line, message)])
        end
        accepted = [
            "function f(x::Shape)\n x isa Box || return 0\n return x.size\nend",
            "function f(x::Union{Box,Circle})\n if x isa Box\n  return x.size\n end\n return x.size\nend",
            "function f(xs::Vector{Shape})\n s = nothing\n for x in xs\n  if s === nothing\n   s = x\n  end\n end\n return s === nothing\nend",
            "function f(x::Shape)\n return x isa Box && x.size > 1\nend",
            "function f(x::Shape)\n if !(x isa Box)\n  return 0\n end\n return x.size\nend",
            "function f(x::Shape)\n while x isa Box\n  return x.size\n end\n return 0\nend",
            "function f(x::Box)::Shape\n return x\nend",
            # The run tests the value, and it finds the operation.
            "function f(x::Shape)::Box\n return x\nend",
            "function f(x)\n return x + 1\nend",
            "function f(flag::Bool)\n x = nothing\n if flag\n  x = 1\n end\n return x + 1\nend",
            "function f(x, y::Shape)\n return x === y\nend",
            "struct Holder\n shape::Shape\nend\nfunction f(x::Holder, y::Box)\n return x === nothing || y === x\nend",
            "function f(x)\n return objectid(x)\nend"]
        for text in accepted
            @test find_check_errors(shapes * text) == Dict()
        end
    end

    @testset "the use of a field of an open value has the type of the fields with this name" begin
        shapes = "abstract type Shape end\nabstract type Round <: Shape end\nstruct Box <: Shape\n size::Int\n label::Int\nend\n" *
                 "mutable struct Circle <: Round\n size::Int\n label::String\n center::Union{Nothing,Box}\nend\n" *
                 "struct Ball <: Round\n center::Nothing\nend\nstruct Point\n center::Box\n depth::Nothing\n shown::Shape\nend\nstruct Line\n shown::Box\nend\n"
        read_field(type, field) = find_check_answers(shapes * "function f(x::$type)\n return x.$field\nend")
        for (type, field, result) in [
            # One type for each field with the name, in the structs that the value can be.
            ("Shape", "size", "Int"), ("Any", "size", "Int"), ("Round", "label", "String"), ("Union{Nothing,Box}", "label", "Int"), ("Union{Int,Box}", "label", "Int"),
            ("Any", "depth", "Nothing"),
            # A type that has the values of all others, and a union with `Nothing`.
            ("Any", "shown", "Shape"), ("Round", "center", "Union{Nothing,Box}"), ("Any", "center", "Union{Nothing,Box}"), ("Shape", "label", "Any"), ("Any", "label", "Any"),
            # The exceptions of the language are structs too.
            ("Exception", "var", "Symbol"), ("Exception", "msg", "String"), ("Exception", "field", "Symbol")]
            @test read_field(type, field) == (result, [])
        end
        for (type, field) in ["Shape" => "width", "Any" => "width", "Round" => "shown", "Union{Nothing,Int}" => "size", "Exception" => "size",
                              # A program can not read these fields of the exceptions.
                              "Exception" => "args", "Exception" => "condition"]
            advice = type == "Any" ? "; test a tuple with names with `isa` first" : ""
            @test read_field(type, field) == ("", [(2, "a value of $(replace(type, ", " => ",")) can be no struct with a field $field$advice")])
        end
        @test read_field("Union{Nothing,Box}", "width") == ("", [(2, "Box has no field width")])
        write_field(type, field, value) = find_check_answers(shapes * "function f(x::$type)\n x.$field = $value\n return nothing\nend")
        @test write_field("Shape", "size", "3") == write_field("Any", "label", "3") == write_field("Union{Nothing,Circle}", "size", "3") == ("Nothing", [])
        @test write_field("Shape", "size", "\"a\"") == ("", [(2, "field size is Int, the value gives String")])
        @test write_field("Union{Nothing,Box}", "size", "3") == ("", [(2, "Box is no `mutable struct`, so its fields can not change")])
    end

    @testset "a branch whose test can never hold has no check and no result" begin
        shapes = "abstract type Shape end\nabstract type Round <: Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Circle <: Round\n color::Int\nend\n"
        program = make_program(shapes * """
            function dead_if(x::Box)
                if x isa Circle
                    return x.color
                end
                return "text"
            end
            function dead_else(x::Box)
                if x isa Shape
                    return 1
                else
                    return "text"
                end
            end
            function dead_rest(x::Union{Box,Circle})
                if x isa Box
                    return x.size
                elseif x isa Circle
                    return x.color
                end
                return "text"
            end
            function dead_guard(x::Box)
                x isa Box || return "text"
                return x.size
            end
            function dead_and(x::Box)
                return x isa Circle && x.color > 1
            end
            function dead_or(x::Box)
                return !(x isa Circle) || x.color > 1
            end
            function dead_while(x::Box)
                while x isa Circle
                    y = x.color
                    for z in 1:y
                        x.color == z && return "text"
                    end
                end
                return x.size
            end
            function dead_nothing(x::Box)
                y = x
                y === nothing && return y.size + 1
                return nothing !== y
            end
            function dead_abstract(x::Round)
                x isa Union{Box,Int} && return "text"
                return x isa Circle
            end
            function dead_variables(x::Box)
                if x isa Circle
                    y = x.color
                    z = "text"
                else
                    z = x.size
                    y = z
                end
                return y + z
            end
            function grows_in_loop(x::Box)
                y = nothing
                sum = 0
                for number in 1:3
                    if y isa Box
                        z = y.size
                        sum = sum + z
                    end
                    w = sum
                    y = x
                    sum = w + 1
                end
                return sum
            end
            function narrows_to_member(x::Union{Int,Shape})
                x isa Union{Int,Box} || return 0
                x isa Int && return x
                return x.size
            end
            function grows_in_chain(x::Box)
                a = nothing
                b = nothing
                c = nothing
                d = nothing
                e = nothing
                f = nothing
                for number in 1:9
                    a = b
                    b = c
                    c = d
                    d = e
                    e = f
                    f = x
                end
                a === nothing && return 0
                return a.size
            end
            """)
        find_types(program) = filter(((slot, _),) -> !Giulia.is_made_slot(slot), find_result_types(program))
        @test find_check_errors(program) == Dict()
        @test find_types(program) == find_julia_result_types(program)
        # The blocks of a `try`, and a branch that ends with a `throw`.
        trying = make_program(shapes * """
            function dead_try(x::Box)
                if x isa Circle
                    try
                        y = x.color
                        throw(ErrorException(string(y)))
                    catch exception
                        z = x.color
                        return exception
                    finally
                        z = x.color + 1
                    end
                end
                y = 1
                z = "text"
                return y
            end
            function dead_throw(x::Box)
                if x isa Box
                    return x.size
                else
                    throw(ErrorException(x.color))
                end
            end
            function dead_in_try(x::Box)
                y = 0
                try
                    if x isa Circle
                        throw(ErrorException(x.color))
                    end
                    y = x.size
                catch exception
                    exception isa ErrorException || rethrow()
                    x isa Box || throw(x.color)
                    y = 1
                finally
                    x isa Box || error(x.color)
                end
                return y
            end
            function dead_after_try(x::Box)
                try
                    x isa Box && return x.size
                catch exception
                    x isa Shape && return 0
                end
                return "text"
            end
            function dead_catch(x::Box)
                exception = nothing
                if x isa Circle
                    try
                        y = x.color
                    catch exception
                    end
                end
                return exception
            end
            """)
        @test find_check_errors(trying) == Dict()
        @test find_types(trying) == find_julia_result_types(trying)
        # A method whose text has a result that it never reaches gives no value, as a method that ends with `error`. Its methods for keywords and
        # default values give none too.
        ending = shapes * """
            function end_here(x::Box, count::Int = 1; name::String = "a")
                x isa Box && error(name)
                return count
            end
            function f()
                end_here(Box(1))
                end_here(Box(1), 2)
                end_here(Box(1); name = "b")
            end
            """
        @test find_check_errors(ending) == Dict()
        @test find_types(make_program(ending)) == Dict("end_here(Box, Int)" => "nothing", "f()" => "nothing")
        ending_finally = shapes * """
            function dead_after_finally(x::Box)
                try
                    y = x.size
                finally
                    x isa Shape && error("the end")
                end
                return "text"
            end
            """
        @test find_check_errors(ending_finally) == Dict()
        @test find_types(make_program(ending_finally)) == Dict("dead_after_finally(Box)" => "nothing")
        # The call of such a method can stand in a value, because the run ends there, as in Julia. The function around it gives no value either.
        ending_value = make_program(ending * "function g()\n return end_here(Box(1), 1; name = \"b\")\nend\nfunction h()\n return [g(), 1]\nend")
        @test find_check_errors(ending_value) == Dict() && find_types(ending_value)["g()"] == find_types(ending_value)["h()"] == "nothing"
        # A type without a value decides no test, so the function has the error or the obstacle of the type.
        @test find_check_errors("struct Wrong\n self::Wrong\nend\nfunction f(x::Int)\n x isa Wrong && return 1\n return 0\nend")["f(Int)"] == "Wrong"
    end

    @testset "a new method changes only the calls where it wins" begin
        text = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            function area(shape::Shape)
                return 0
            end
            function f()
                return area(Box(1))
            end
            function g()
                return area(Circle(1))
            end
            """
        questions = Giulia.use_program!(Giulia.Questions(), make_program(text))
        foreach(slot -> Giulia.make_check(questions, slot), ["f()", "g()"])
        (; program) = questions
        empty!(program.computed)
        Giulia.use_program!(questions, make_program(text * "function area(box::Box)\n return 1\nend\n"))
        foreach(slot -> Giulia.make_check(questions, slot), ["f()", "g()", "area(Box)"])
        @test Set(program.names.texts[question.name] for question in program.questions[program.computed] if question.kind == Compiler.ASK_FUNCTION) ==
              Set(["f()", "area(Box)"])
    end

    @testset "a written exponent below 0 needs a value of a type of the language" begin
        power = "struct Color\n red::Int\nend\nfunction Base.:^(a::Color, b::Int)\n return a\nend\n"
        message = "Julia calls `inv` for a written exponent below 0, and `inv` is not in the language"
        for (type, body, errors) in (("Color", "x ^ -1", [message]), ("Any", "x ^ -2", [message * "; write the type of the value, such as `(x::Float64) ^ -1`"]),
                                     ("Any", "(x::Float64) ^ -2", []), ("Any", "x ^ 2", []), ("Color", "x ^ 2", []), ("Int", "x ^ -2", []))
            check = check_program(make_program(power * "function f(x::$type)\n return $body\nend"))["f($type)"]
            @test [error.message for error in check.errors] == errors
        end
    end

    @testset "a method that takes each value is an error for an array when Julia finds the call ambiguous" begin
        any_index = "function Base.getindex(items, color::Color)\n return 1\nend\n"
        own_index = "function Base.getindex(items::Vector{Int}, color::Color)\n return 2\nend\n"
        union_index = "function Base.getindex(items::Union{Color,Vector{Int}}, color::Color)\n return 3\nend\n"
        each_push = "function Base.push!(items, color::Color)\n return 4\nend\n"
        each_union = "function Base.push!(items::Union{Color,Vector{Int}}, color::Color)\n return 9\nend\n"
        own_push = "function Base.push!(items::Vector{Int}, color::Color)\n return 5\nend\n"
        each_place = "function Base.setindex!(items::Vector{Int}, color::Color, place)\n return 6\nend\n"
        whole_place = "function Base.setindex!(items::Vector{Int}, color::Color, place::Int)\n return 7\nend\n"
        any_value = "function Base.setindex!(items, value, color::Color)\n return 8\nend\n"
        for (methods, statement) in ((any_index, "v[c]"), (any_index * own_index, "v[c]"), (own_index, "v[c]"), (union_index, "v[c]"), (union_index, "c[c]"), (union_index, "a[c]"),
                                     (each_union, "push!(v, c)"), (each_union, "push!(a, c)"),
                                     (any_index, "a[c]"), (any_index, "c[c]"), (each_push, "push!(v, c)"), (each_push * own_push, "push!(v, c)"), (each_push, "push!(a, c)"), (each_push, "push!(c, c)"),
                                     (each_place, "v[1] = c"), (each_place, "v[c] = c"), (each_place, "v[a] = c"), (whole_place, "v[1] = c"), (any_value, "v[c] = 1"), (any_value, "c[c] = 1"))
            body = startswith(statement, r"push|.* = ") ? statement * "\n return 1" : "return " * statement
            text = "struct Color\n red::Int\nend\n" * methods * "function f(v::Vector{Int}, c::Color, a::Any)\n $body\nend\n"
            errors = get(find_check_errors(text), "f(Vector{Int}, Color, Any)", [])
            julia = load_in_julia(make_program(text))
            is_ambiguous = Base.invokelatest() do
                try
                    julia.f([1], julia.Color(1), statement == "v[a] = c" ? 1 : [1])
                    false
                catch exception
                    exception isa MethodError && occursin("is ambiguous", sprint(showerror, exception)) || rethrow()
                end
            end
            @test (methods, statement, [(line, occursin(r" ambiguous for an array, because | none of them accepts fewer types", message)) for (line, message) in errors]) ==
                  (methods, statement, is_ambiguous ? [(2, true)] : [])
        end
    end

    @testset "a program writes methods of the functions of the language for its structs" begin
        stack = """
            struct Color
                red::Int
            end
            mutable struct Stack
                items::Vector{Int}
            end
            """
        methods = """
            function Base.length(stack::Stack; is_deep::Bool = false)
                return length(stack.items)
            end
            function Base.getindex(stack::Stack, place::Int)
                return stack.items[place]
            end
            function Base.setindex!(stack::Stack, item::Int, place::Int)
                stack.items[place] = item
            end
            function Base.push!(stack::Stack, item::Int)
                push!(stack.items, item)
                return stack
            end
            function Base.:(==)(a::Color, b::Color)
                return a.red == b.red
            end
            function Base.isless(a::Color, b::Color)
                return a.red < b.red
            end
            """
        find_called_slots(statement, methods = methods) =
            sort!(collect(values(check_program(make_program(stack * methods * "function f(s::Stack, c::Color, v::Vector{Int})\n $statement\nend"))["f(Stack, Color, Vector{Int})"].called_slots)))
        for (statement, slots) in (
                "return length(s)" => ["length(Stack)"], "return length(s; is_deep = true)" => ["length(Stack; is_deep::Bool)"], "return s[1]" => ["getindex(Stack, Int)"],
                "s[1] = 2" => ["setindex!(Stack, Int, Int)"], "return push!(s, 1)" => ["push!(Stack, Int)"], "return c == c" => ["==(Color, Color)"],
                "return isless(c, c)" => ["isless(Color, Color)"], "return s == s" => ["language ==(Stack, Stack)"], "return c != c" => ["language !=(Color, Color)"],
                "return c < c" => ["language <(Color, Color)"], "return c == s" => ["language ==(Color, Stack)"], "return v == 1" => ["language ==(Vector{Int}, Int)"], "return [c] == [c]" => ["language ==(Vector{Color}, Vector{Color})", "type Vector{Color}"],
                "return v == v" => ["language ==(Vector{Int}, Vector{Int})"], "return isless(1, 2)" => ["language isless(Int, Int)"],
                # The instructions of the language call nothing.
                "return length(v) + v[1] == 1" => [], "v[1] = 2" => [], "push!(v, 1)" => [])
            @test find_called_slots(statement) == slots
        end
        # An edit of a method that no call of the language reaches changes nothing, and a struct without a method has the message of the language.
        @test find_called_slots("return c == c", "") == ["language ==(Color, Color)"]
        for (statement, message) in (
                "return s[c]" => "there is no getindex(Stack, Color); the methods for these values are getindex(Stack, Int)", "return length(c)" => "length needs an array, c gives Color",
                "s[1] = 1.5" => "there is no setindex!(Stack, Float64, Int); the methods for these values are setindex!(Stack, Int, Int)", "return c + 1" => "`+` needs two numbers, it gets Color and Int",
                "return length(s; depth = 1)" => "length(Stack) has no keyword depth", "return length(s, 1)" => "there is no length(Stack, Int); the methods for these values are length(Stack)", "return s < s" => "there is no method isless(Stack, Stack) for the order of two values; write `Base.isless`")
            @test find_check_errors(stack * methods * "function f(s::Stack, c::Color)\n $statement\nend") == Dict("f(Stack, Color)" => [(2, message)])
        end
        # Julia has methods of its own for the types below `Number`, `Real`, `AbstractString` and `AbstractChar`, and they stop for a struct.
        kinds = "struct Money <: Number\n cents::Int\nend\nstruct Coin <: Number\n cents::Int\nend\nabstract type Part <: Real end\nstruct Half <: Part\n top::Int\nend\n" *
                "struct Letter <: AbstractChar\n code::Int\nend\nstruct Piece <: AbstractString\n size::Int\nend\n"
        arguments = "m::Money, c::Coin, h::Half, l::Letter, p::Piece"
        find_kind_errors(statement, methods = "") = only(values(find_check_errors(kinds * methods * "function f($arguments)\n return $statement\nend")))
        for statement in ("m == m", "m != m", "h == h", "[m] == [m]", "m == \"a\"", "m == l", "l != p", "l === l", "p !== p", "m != :a")
            @test isempty(find_check_errors(kinds * "function f($arguments)\n return $statement\nend"))
        end
        for (statement, slot, supertype, operator) in (("m == c", "==(Money, Coin)", "Number", "=="), ("m != c", "==(Money, Coin)", "Number", "=="), ("m == 1", "==(Money, Int)", "Number", "=="),
                                                       ("true == h", "==(Bool, Half)", "Number", "=="), ("l == l", "==(Letter, Letter)", "AbstractChar", "=="), ("l == 'a'", "==(Letter, Char)", "AbstractChar", "=="),
                                                       ("\"a\" != p", "==(String, Piece)", "AbstractString", "=="), ("[l] == [l]", "==(Letter, Letter)", "AbstractChar", "=="),
                                                       ("h < h", "<(Half, Half)", "Real", "<"), ("h > h", "<(Half, Half)", "Real", "<"), ("h <= h", "<=(Half, Half)", "Real", "<="), ("h >= 1", "<=(Int, Half)", "Real", "<="))
            @test find_kind_errors(statement) == [(2, "there is no method $slot, and Julia needs one for two values below $supertype; write `Base.:($operator)`")]
        end
        @test find_kind_errors("m < m") == [(2, "there is no method isless(Money, Money) for the order of two values; write `Base.isless`")]
        order = "function Base.:<(a::Part, b::Part)\n return true\nend\n"
        @test isempty(find_check_errors(kinds * order * "function f($arguments)\n return h > h\nend"))
        # With an own method of `<`, `<=` still needs its own one, because Julia does not take the two others for two types.
        @test last(only(find_kind_errors("h <= h", order))) == "there is no method <=(Half, Half), and Julia needs one for two values below Real; write `Base.:(<=)`"
        # A method for such a type and any other value has no winner in Julia, because Julia has a method for two numbers.
        # Julia makes a value of a type below `AbstractChar` from a number or a character, and one below `Number` from a character or from a value of the type
        # itself. A method of the program wins only when it takes the value without a change and its type is not that wide.
        makers = "struct Sign <: AbstractChar\n code::Any\nend\nstruct Maybe <: AbstractChar\n code::Union{Nothing,Float64}\nend\nstruct Wide <: AbstractString\n size::Any\nend\n" *
                 "struct Copy <: Number\n value::Any\nend\n"
        find_maker_errors(value) = check_program(make_program(kinds * makers * "function f(x, i::Integer, c::Copy)\n return $value\nend"))["f(Any, Integer, Copy)"].errors
        # A call that selects its method when it runs throws a `MethodError` for a value that no method wins for, as in Julia.
        for value in ("Letter(1)", "Letter(i)", "Money(Int8(1))", "Money(1.0)", "Maybe(1.5)", "Maybe(nothing)", "Sign(\"a\")", "Sign(nothing)", "Wide(1)", "Wide('a')", "Wide(x)", "Copy(1)", "Copy(\"a\")", "Copy(i)")
            @test isempty(find_maker_errors(value))
        end
        for (value, name, type, supertype) in (("Letter(Int8(1))", "Letter", "Int8", "AbstractChar"), ("Letter('a')", "Letter", "Char", "AbstractChar"), ("Letter(true)", "Letter", "Bool", "AbstractChar"),
                                               ("Sign(1)", "Sign", "Int", "AbstractChar"), ("Sign(x)", "Sign", "Any", "AbstractChar"),
                                               ("Maybe(1)", "Maybe", "Int", "AbstractChar"), ("Money('a')", "Money", "Char", "Number"), ("Copy('a')", "Copy", "Char", "Number"),
                                               ("Copy(c)", "Copy", "Copy", "Number"), ("Copy(x)", "Copy", "Any", "Number"))
            @test [error.message for error in find_maker_errors(value)] ==
                  ["Julia has a method of its own for $name($type), because $name is below $supertype, and no method of $name wins against it; write one whose argument has the exact type of the value"]
        end
        for (head, name, below, type) in (("Base.:+(a::Money, b)", "Base.:(+)", "Money", "Any"), ("Base.:+(b::Real, a::Money)", "Base.:(+)", "Money", "Real"),
                                          ("Base.length(b::Union{Money,Coin})", "Base.length", "Money", "Union{Coin,Money}"))
            message = "Julia has methods of `$name` for the types below Number, and $below is one, so the argument b needs an exact type or an abstract type of the program, it has $type"
            @test last.(only(values(find_check_errors(kinds * "function $head\n return 1\nend")))) == [message]
        end
        for head in ("Base.:+(a::Money, b::Int)", "Base.:+(a::Part, b::Part)", "Base.:+(a::Money, b::Vector{Any})", "Base.length(a::Part)", "add(a::Money, b)",
                     "Base.length(a::Money; b)", "Base.length(a::Blank, b; c::Money)")
            @test isempty(find_check_errors(kinds * "struct Blank\n size::Int\nend\nfunction $head\n return 1\nend"))
        end
        # Each method with some keywords has a slot of its own, and a keyword selects no method there either.
        checks = check_program(make_program(kinds * "function Base.length(a::Money; b)\n return 1\nend\nfunction f(a::Money, b)\n return length(a; b = b)\nend"))
        @test isempty(checks["length(Money; b::Any)"].errors)
        # The run finds the method, or the operation of the language, for the types of the values.
        find_open_errors(statement) = find_check_errors(stack * methods * "abstract type Paint end\nfunction f(x, p::Paint)\n $statement\nend")
        for statement in ("return x == 1", "return length(x)", "return x[1]", "return p == p", "x[1] = 2", "return isless(1, x)")
            @test find_open_errors(statement) == Dict()
        end
        # No method and no operation of the language takes a `Paint` there.
        @test find_open_errors("return x < p") == Dict("f(Any, Paint)" => [(2, "`<` needs a value of an exact type, x gives Any; test it with `isa` first")])
        # The language takes each value for a new element of an array, so an own method for its elements wins, and one for each array has no winner.
        paints = "abstract type Paint end\nstruct Oil <: Paint\n size::Int\nend\n"
        push(array) = paints * "function Base.push!(paints::$array, paint::Paint)\n return 1\nend\nfunction f(paints::Vector{Oil}, paint::Oil)\n return push!(paints, paint)\nend"
        @test "push!(Vector{Oil}, Paint)" in values(check_program(make_program(push("Vector{Oil}")))["f(Vector{Oil}, Oil)"].called_slots)
        @test startswith(only(only(values(find_check_errors(push("Any")))))[2],
                         "the call push!(Vector{Oil}, Oil) fits push!(Any, Paint) and push!(Vector{Oil}, Oil), and none of them accepts fewer types")
        # An error in an own method blocks its callers, also through a method of the language.
        broken = replace(methods, "a.red == b.red" => "a.blue == b.red")
        @test find_check_errors(stack * broken * "function f(c::Color)\n return c != c\nend") ==
              Dict("==(Color, Color)" => [(2, "Color has no field blue")], "language !=(Color, Color)" => "==(Color, Color)", "f(Color)" => "==(Color, Color)")
    end

    @testset "the types of arrays, texts and numbers" begin
        program = make_program("""
            const LIBC = "libc.so.6"
            const SIZES = 3
            const NAME = "a name"
            mutable struct Tree
                name::String
                children::Vector{Tree}
            end
            function make_tree()
                return Tree(NAME, [Tree("", Tree[])])
            end
            function get_children()
                return make_tree().children
            end
            function get_child(index::Int)
                return get_children()[index]
            end
            function get_byte()
                return codeunit(get_child(SIZES).name, 1) << 2
            end
            function find_lists()
                lists = [[UInt32(1)], UInt32[]]
                for list in lists
                    for number in copy(list)
                        push!(list, div(number, UInt32(2)))
                    end
                end
                return lists
            end
            function take(numbers::Vector{Bool})
                return pop!(numbers) && length(numbers) >= ncodeunits(NAME) || !(NAME == "b")
            end
            function join(bytes::Vector{UInt8})
                return String(copy(bytes))
            end
            function get_address()
                return ccall((:malloc, LIBC), Ptr{UInt8}, (Int,), 3)
            end
            function get_number()
                return xor(UInt64(Int32(5)), UInt64(get_address()))
            end
            """)
        types = find_result_types(program)
        @test types == Dict("make_tree()" => "Tree", "get_children()" => "Vector{Tree}", "get_child(Int)" => "Tree", "get_byte()" => "UInt8",
                            "find_lists()" => "Vector{Vector{UInt32}}", "take(Vector{Bool})" => "Bool", "join(Vector{UInt8})" => "String",
                            "get_address()" => "Ptr{UInt8}", "get_number()" => "UInt64", "ccall((:malloc, LIBC))" => nothing, "type String" => nothing,
                            "type AbstractString" => nothing, "type Number" => nothing, "type Real" => nothing, "type Integer" => nothing, "type Unsigned" => nothing,
                            "type Tree" => nothing, "type UInt32" => nothing, "type Vector{Tree}" => nothing, "type Vector{UInt32}" => nothing,
                            "type Vector{Vector{UInt32}}" => nothing)
        filter!(((slot, _),) -> !Giulia.is_made_slot(slot), types)
        @test types == find_julia_result_types(program)
    end

    @testset "a function that gives no value" begin
        procedure = "function put(list::Vector{Int}, x::Int)\n if x < 1\n return\n end\n push!(list, x)\nend\n"
        @test isempty(find_check_errors(procedure * "function f()\n put([1], 2)\nend"))
        @test find_check_errors(procedure * "function f()\n x = put([1], 2)\nend") == Dict("f()" => [(2, "put(Vector{Int}, Int) gives no value")])
        # A call with a value of an open type gives no value when one of its methods can come back without one. The call alone is a statement.
        shapes = "abstract type Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Ring <: Shape\n size::Int\nend\n"
        visits = shapes * "function visit(sizes::Vector{Int}, shape::Box)\n push!(sizes, shape.size)\nend\n" *
                 "function visit(sizes::Vector{Int}, shape::Ring)\n return shape.size\nend\n"
        @test isempty(find_check_errors(visits * "function f(sizes::Vector{Int}, shape::Shape)\n visit(sizes, shape)\n return visit(sizes, Ring(2))\nend"))
        @test find_check_errors(visits * "function f(sizes::Vector{Int}, shape::Shape)\n return visit(sizes, shape) === nothing\nend") ==
              Dict("f(Vector{Int}, Shape)" => [(2, "visit(Vector{Int}, Shape) gives no value; a method that can fit has no `return` with a value")])
        # After a call that never comes back, the function has another check, and a condition whose name lost its type there keeps nothing of the first check.
        text = """
            struct Shape
                size::Int
            end
            function Base.:(==)(shape::Shape, size::Int)
                return shape.size == size
            end
            function never(value::T) where {T}
                return -value
            end
            function f()
                requires(missing_name == 0)
                provides(shape -> shape == 2)
                value = never(nothing)
                return Shape(1)
            end
            """
        @test find_check_errors(text)["f()"] == [(2, "there is no variable or constant missing_name")]
        # A method that never comes back to its caller adds nothing to the result type.
        for ending in ("error(\"no area\")", "throw(shape)", "if shape isa Ring\n error(\"a ring\")\n else\n throw(shape)\n end", "while true\n end",
                       "try\n error(\"no area\")\n finally\n push!([1], 1)\n end", "try\n push!([1], 1)\n finally\n error(\"no area\")\n end",
                       "try\n error(\"no area\")\n catch\n throw(shape)\n end", "shape isa Any && error(\"no area\")\n return \"text\"")
            areas = shapes * "function area(shape::Box)\n return shape.size\nend\nfunction area(shape)\n $ending\nend\n" *
                    "function f(shape::Shape)\n return area(shape)\nend"
            @test find_check_errors(areas) == Dict()
            @test find_result_types(make_program(areas))["f(Shape)"] == "Int"
        end
        for ending in ("shape isa Ring && error(\"a ring\")", "shape isa Ring && return\n error(\"no ring\")", "try\n error(\"no area\")\n catch\n end",
                       "while true\n break\n end", "for x in 1:2\n error(\"no area\")\n end")
            areas = shapes * "function area(shape::Box)\n return shape.size\nend\nfunction area(shape)\n $ending\nend\n" *
                    "function f(shape::Shape)\n return area(shape)\nend"
            @test find_check_errors(areas) == Dict("f(Shape)" => [(2, "area(Shape) gives no value; a method that can fit has no `return` with a value")])
        end
    end

    @testset "a condition is a Bool, and a `provides` names the result" begin
        share = "function get_share(part::Int, whole::Int)\n requires(0 <= part && part <= whole)\n provides(share -> 0 <= share && share <= 100)\n" *
                " return div(part * 100, whole)\nend"
        @test isempty(find_check_errors(share))
        @test find_check_errors("function f(a::Int)\n requires(a)\n provides(r -> r)\n return a\nend") ==
              Dict("f(Int)" => [(2, "`requires` needs Bool, a gives Int"), (3, "`provides` needs Bool, r gives Int")])
        @test find_check_errors("function f(a::Int)\n provides(r -> r > 0)\n a = a + 1\nend") ==
              Dict("f(Int)" => [(2, "f(Int) gives no value, so its `provides` has no result to name")])
        # The result has the type of the method. The errors keep the order of the lines.
        @test find_check_errors("function f(a::Int)\n provides(r -> r > a + :a)\n return a + nothing\nend") ==
              Dict("f(Int)" => [(2, "`+` needs two numbers, it gets Int and Symbol"), (3, "`+` needs two numbers, it gets Int and Nothing")])
        # An error in a condition is an error of its method, and a caller is blocked.
        @test find_check_errors("function f(a::Int)\n requires(a)\n return a\nend\nfunction g()\n return f(1)\nend") ==
              Dict("f(Int)" => [(2, "`requires` needs Bool, a gives Int")], "g()" => "f(Int)")
    end

    @testset "a set of restrictions holds words of the language and other sets, and it has no value" begin
        sets = "const Algorithm = restrictions(no_outside_effect, ends)\nconst Query = restrictions(Algorithm, reads_only)\n"
        method(names) = "function f(a::Int)\n keeps($names)\n return a\nend\n"
        @test find_check_errors(sets * method("Query, same_result")) == Dict()
        @test find_check_errors("const Limit = 3\n" * method("Limit, Missing, f, Int")) ==
              Dict("f(Int)" => [(2, "there is no restriction and no set $name") for name in ("Limit", "Missing", "f", "Int")])
        # A word with a no, and the word of a fact that is no restriction, are no restrictions.
        @test find_check_errors(method("outside_effect, writes")) ==
              Dict("f(Int)" => [(2, "there is no restriction and no set $name") for name in ("outside_effect", "writes")])
        @test find_check_errors(sets * "function g()\n return Query\nend") ==
              Dict("g()" => [(2, "Query is a set of restrictions, which has no value; name it in a `keeps`")])
        # An error of a set stands at the set. Each set that holds it and each method that keeps it waits for it.
        wrong = "const Algorithm = restrictions(Missing)\nconst Query = restrictions(Algorithm)\n" * method("Query")
        @test find_check_errors(wrong) == Dict("Algorithm" => [(1, "there is no restriction and no set Missing")], "Query" => "Algorithm", "f(Int)" => "Query")
        circle = "const One = restrictions(Two)\nconst Two = restrictions(ends, One)\nconst Three = restrictions(One)\nconst Self = restrictions(Self)"
        @test find_check_errors(circle) ==
              Dict("One" => [(1, "One holds itself")], "Two" => [(1, "Two holds itself")], "Self" => [(1, "Self holds itself")], "Three" => "One")
    end

    @testset "a method that breaks a word of its set has an error at the step, in the method itself and in a callee" begin
        shapes = "abstract type Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Circle <: Shape\n size::Int\nend\n" *
                 "function describe(shape::Box)\n return shape.size\nend\nfunction describe(shape::Circle)\n return 0\nend\n"
        head(word) = "const LIBC = \"libc.so.6\"\nconst DEPTH = ScopedValue(0)\nconst FOUND = ScopedValue{Union{Vector{Int}, Nothing}}(nothing)\nconst Small = restrictions($word)\n" * shapes
        method(name, kept, body) = "function $name(items::Vector{Int}, count::Int)\n$kept$body\nend\n"
        types = "(Vector{Int}, Int)"
        call(name) = " return $name(items, count)"
        # A word, a body that breaks it, the line of the step, what the step does, what a call does, and how the error of the call says what the step does.
        effect = "`ccall((:getppid, LIBC))` has an effect outside of the program"
        steps = [("no_outside_effect", " return Int(ccall((:getppid, LIBC), Cint, ()))", 3, effect, "this call can have an effect outside of the program", ": in leaf$types, $effect"),
                 ("same_result", " return objectid(items) == UInt64(1)", 3, "`objectid` of a value that can change can give another result each time",
                  "this call can give another result each time", ": in leaf$types, `objectid` of a value that can change can give another result each time"),
                 ("same_result", " return count + DEPTH[]", 3, "`DEPTH[]` can give another result each time", "this call can give another result each time",
                  ": in leaf$types, `DEPTH[]` can give another result each time"),
                 # An array of a scoped value is no argument, and the compiler does not know who else has it.
                 ("reads_only", " found = FOUND[]\n found isa Vector{Int} && push!(found, count)\n return 1", 3, "`FOUND[]` gives an object that the compiler does not know",
                  "the compiler can not say what this call changes", ": in leaf$types, `FOUND[]` gives an object that the compiler does not know"),
                 ("reads_only", " others = items\n push!(others, 1)\n return 1", 4, "`push!` changes items", "this call can change items", ": in leaf$types, `push!` changes a value"),
                 ("reads_only", " objectid(items)\n return 1", 3, "`objectid` changes the memory of the run", "this call can change the memory of the run",
                  ": in leaf$types, `objectid` changes the memory of the run"),
                 ("ends", " while count > 0\n  count = count - 1\n end\n return 1", 3, "a `while` has no known last pass", "the compiler can not say that this call ends",
                  ": in leaf$types, a `while` has no known last pass"),
                 ("ends", " for item in items\n  push!(items, item)\n end\n return 1", 3, "the body of a `for` can change the array of the loop",
                  "the compiler can not say that this call ends", ": in leaf$types, the body of a `for` can change the array of the loop"),
                 ("throws_nothing", " return items[1]", 3, "this can throw `BoundsError`", "this call can throw an exception", ": leaf$types can throw `BoundsError`"),
                 ("exact_types", " shapes = Shape[]\n return describe(shapes[1])", 4, "the call describe(Shape) selects its method when the program runs",
                  "this call has a step whose cost depends on a type that only the run knows", ": in leaf$types, the call describe(Shape) selects its method when the program runs"),
                 ("exact_types", " boxes = Any[]\n push!(boxes, count)\n return 1", 4, "a value of the type Int gets a box in a place of an open type",
                  "this call has a step whose cost depends on a type that only the run knows", ": in leaf$types, a value of the type Int gets a box in a place of an open type"),
                 ("makes_nothing", " others = [count]\n return others[1]", 3, "this makes a value of the type `Vector{Int}`", "this call can make a value",
                  ": leaf$types makes a value of the type `Vector{Int}`"),
                 ("makes_nothing", " others = copy(items)\n return 1", 3, "this makes a value of the type `Vector{Int}`", "this call can make a value",
                  ": leaf$types makes a value of the type `Vector{Int}`"),
                 ("makes_nothing", " objectid(items)\n return 1", 3, "`objectid` takes memory", "this call can make a value", ": in leaf$types, `objectid` takes memory"),
                 ("makes_nothing", " unsafe_string(Ptr{UInt8}(C_NULL))\n return 1", 3, "`unsafe_string` takes memory", "this call can make a value",
                  ": in leaf$types, `unsafe_string` takes memory")]
        for (word, body, line, problem, call_problem, way) in steps
            # The word stands in the `keeps` of `f`, and in the set that `g` keeps. The error hides no type, so a caller has none.
            start = head(word)
            find_own_errors(body) = find_check_errors(start * method("f", " keeps($word)\n", body) * method("g", " keeps(Small)\n", body) * method("use", "", call("f")))
            @test find_own_errors(" return count + length(items)") == Dict()
            @test find_own_errors(body) == Dict("f$types" => [(line, "`f$types` keeps `$word`, and $problem")],
                                                "g$types" => [(line, "`g$types` keeps `$word` of `Small`, and $problem")])
            # The callee has no set, so the error stands at the call. When the callee keeps the word too, the error stands there, and at no caller.
            leaf(kept, body) = start * method("leaf", kept, body) * method("middle", "", call("leaf")) * method("f", " keeps(Small)\n", call("leaf")) *
                               method("g", " keeps($word)\n", call("middle"))
            @test find_check_errors(leaf("", " return count + length(items)")) == Dict()
            far_way = startswith(way, ": in ") ? replace(way, ": in leaf$types, " => ": middle$types calls leaf$types, where ") : replace(replace(way, r" (can|makes)" => s", which \1"; count = 1), ": " => ": middle$types calls "; count = 1)
            @test find_check_errors(leaf("", body)) == Dict("f$types" => [(3, "`f$types` keeps `$word` of `Small`, and $call_problem$way")],
                                                            "g$types" => [(3, "`g$types` keeps `$word`, and $call_problem$far_way")])
            @test find_check_errors(leaf(" keeps($word)\n", body)) == Dict("leaf$types" => [(line, "`leaf$types` keeps `$word`, and $problem")])
        end
        all_words = "no_outside_effect, reads_only, ends, same_result, throws_nothing, exact_types, makes_nothing, keeps_nothing, fresh_result"
        @test find_check_errors(head(all_words) * method("f", " keeps(Small)\n", " total = 0\n for item in items\n  total = total + item\n end\n return total + count")) == Dict()
        # A text with values in it is a new value, so it keeps each other restriction. A value in it can break one.
        for body in ("\"\$count: \$(count + 1)\"", "string(count, 'a', count > 1)")
            @test find_check_errors(head("makes_nothing") * method("f", " keeps(Small)\n", " return ncodeunits($body)")) ==
                  Dict("f$types" => [(3, "`f$types` keeps `makes_nothing` of `Small`, and this makes a value of the type `String`")])
            @test find_check_errors(head(replace(all_words, "makes_nothing, " => "")) * method("f", " keeps(Small)\n", " return ncodeunits($body)")) == Dict()
        end
        for body in ("\"\$(items[1])\"", "string(items[1])")
            @test find_check_errors(head("throws_nothing") * method("f", " keeps(throws_nothing)\n", " return ncodeunits($body)")) ==
                  Dict("f$types" => [(3, "`f$types` keeps `throws_nothing`, and this can throw `BoundsError`")])
        end
        # A long way names its first methods and its last one.
        chain = join((method("step$index", "", call("step$(index - 1)")) for index in 1:6)) * method("step0", "", " return Int(ccall((:getppid, LIBC), Cint, ()))")
        @test only(find_check_errors(head("no_outside_effect") * chain * method("f", " keeps(Small)\n", call("step6")))["f$types"]) ==
              (3, "`f$types` keeps `no_outside_effect` of `Small`, and this call can have an effect outside of the program: step6$types calls step5$types, which calls step4$types, " *
                  "which calls more methods down to step0$types, where $effect")
    end

    @testset "a method keeps `keeps_nothing` and `fresh_result` only when the compiler shows who has its objects" begin
        group = "mutable struct Group\n items::Vector{Int}\nend\n"
        method(name, word, body) = "function $name(group::Group, items::Vector{Int})\n$(isempty(word) ? "" : " keeps($word)\n")$body\nend\n"
        types = "(Group, Vector{Int})"
        break_word(word, problem; line = 3, name = "f") = Dict("$name$types" => [(line, "`$name$types` keeps `$word`, and $problem")])
        for body in (" group.items = copy(items)\n return length(items)", " others = copy(items)\n return others", " others = [items]\n return nothing",
                     " return unsafe_string(Ptr{UInt8}(C_NULL))", " unsafe_store!(Ptr{Int}(C_NULL), length(items))\n return unsafe_load(Ptr{Int}(C_NULL))")
            @test find_check_errors(group * method("f", "keeps_nothing, fresh_result", body)) == Dict()
        end
        put = " group.items = items\n return 1"
        @test find_check_errors(group * method("f", "keeps_nothing", put)) == break_word("keeps_nothing", "an assignment puts a value into an argument")
        @test find_check_errors(group * method("put!", "", put) * method("f", "keeps_nothing", " put!(group, items)\n return 1")) ==
              break_word("keeps_nothing", "this call can put an object of an argument into the result, into another argument, into C or into a task: in put!$types, an assignment puts a value into an argument")
        @test find_check_errors(group * method("f", "keeps_nothing", " return items")) == break_word("keeps_nothing", "the result can be or hold an object of an argument")
        old = "the result can be a value that existed before the call"
        @test find_check_errors(group * method("f", "fresh_result", " return items")) == break_word("fresh_result", old)
        @test find_check_errors(group * method("f", "fresh_result", " return \"a text\"")) == break_word("fresh_result", old)
        @test find_check_errors(group * method("f", "fresh_result", " others = copy(items)\n group.items = others\n return others")) ==
              break_word("fresh_result", "another value can hold the result after the call"; line = 4)
        @test find_check_errors(group * method("put!", "", put) * method("f", "fresh_result", " others = copy(items)\n put!(group, others)\n return others")) ==
              break_word("fresh_result", "after this call, the result can be a value that existed before, or another value can hold it"; line = 4)
        # A caller of a method that breaks its word has no error.
        @test find_check_errors(group * method("get", "fresh_result", " return items") * method("f", "", " return get(group, items)")) == break_word("fresh_result", old; name = "get")
    end

    @testset "a word of a set rests on no promise, and no cycle of calls keeps `ends`" begin
        shapes = "abstract type Shape end\nstruct Box <: Shape\n size::Int\nend\nfunction describe(shape::Box)\n return shape.size\nend\n" *
                 "function promise(shape::Shape)\n declares(no_outside_effect)\n declares(reads_only)\n declares(makes_nothing)\n return describe(shape)\nend\n"
        # The compiler can not say what a call does that selects its method when the program runs, so the declaration counts, and it is a promise.
        kept(body, words) = "function f(box::Box, shape::Shape)\n keeps($words)\n return $body\nend\n"
        keeps(word) = "`f(Box, Shape)` keeps `$word`, and "
        @test find_check_errors(shapes * kept("describe(shape)", "no_outside_effect, reads_only, ends, throws_nothing, same_result, makes_nothing, keeps_nothing, fresh_result"))["f(Box, Shape)"] ==
              [(3, keeps("reads_only") * "the compiler can not say what this call changes: it selects its method when the program runs"),
               (3, keeps("no_outside_effect") * "the compiler can not say whether this call has an effect outside of the program: it selects its method when the program runs"),
               (3, keeps("ends") * "the compiler can not say that this call ends: it selects its method when the program runs"),
               (3, keeps("same_result") * "the compiler can not say whether this call gives the same result each time: it selects its method when the program runs"),
               (3, keeps("throws_nothing") * "this call can throw an exception: it selects its method when the program runs"),
               (3, keeps("makes_nothing") * "the compiler can not say whether this call makes a value: it selects its method when the program runs"),
               (3, keeps("keeps_nothing") * "the compiler can not say who holds an object of an argument after this call: it selects its method when the program runs"),
               (3, keeps("fresh_result") * "the compiler can not say whether the result is fresh after this call: it selects its method when the program runs")]
        @test find_check_errors(shapes * kept("promise(box)", "no_outside_effect, reads_only"))["f(Box, Shape)"] ==
              [(3, keeps(word) * "this call keeps it only by a promise: promise(Shape) declares `$word`") for word in ("reads_only", "no_outside_effect")]
        for number in ("measure = n", "depth = 50")
            text = "function g(n::Int)::Int\n declares(ends, $number)\n if n <= 0\n  return 0\n end\n return g(n - 1)\nend\nfunction f(n::Int)\n keeps(ends)\n return g(n)\nend\n"
            @test find_check_errors(text) == Dict("f(Int)" => [(3, "`f(Int)` keeps `ends`, and this call keeps it only by a promise: g(Int) declares `ends`")])
        end
        # A box of an argument comes before the call, so it is the cause.
        @test find_check_errors(shapes * kept("promise(box)", "makes_nothing"))["f(Box, Shape)"] ==
              [(3, keeps("makes_nothing") * "this puts a value of the type `Box` into a box, because its place has an open type")]
        @test find_check_errors(shapes * replace(kept("describe(shape)", "reads_only"), " keeps" => " declares(reads_only)\n keeps"))["f(Box, Shape)"] ==
              [(2, keeps("reads_only") * "this `declares` is only a promise")]
        opposite = replace(kept("describe(shape)", "same_result, no_outside_effect"), " keeps" => " declares(outside_effect)\n keeps")
        @test find_check_errors(shapes * opposite)["f(Box, Shape)"] ==
              [(2, keeps(word) * "this `declares` says the opposite") for word in ("no_outside_effect", "same_result")]
        # A broken condition is the fault of the caller, so the method with the condition keeps the word, and its caller does not.
        condition = "function part(count::Int)\n requires(count > 0)\n keeps(throws_nothing)\n return count\nend\nfunction f(count::Int)\n keeps(throws_nothing)\n return part(count)\nend"
        @test find_check_errors(condition) ==
              Dict("f(Int)" => [(3, "`f(Int)` keeps `throws_nothing`, and this call can throw an exception: part(Int) can throw before its body, as for a broken `requires`")])
        # The way out: a test of the type shows the method.
        @test find_check_errors(shapes * kept("shape isa Box && describe(shape) == 1", "no_outside_effect, reads_only, ends, exact_types")) == Dict()
        # A value without data gets no box in a place of an open type, and one with data gets one.
        marker(field) = "struct Marker\n$(field)end\nfunction f(marker::Marker)::Any\n keeps(exact_types)\n return marker\nend\n"
        @test find_check_errors(marker("")) == Dict()
        @test find_check_errors(marker(" size::Int\n")) ==
              Dict("f(Marker)" => [(3, "`f(Marker)` keeps `exact_types`, and a value of the type Marker gets a box in a place of an open type")])
        # The run finds a part of a tuple at a place that only the run knows, and a read of a `WeakRef` can give `nothing` after a search for free memory.
        choose = "function f(pair::Tuple{Int,String}, index::Int)\n keeps(exact_types)\n return pair[index]\nend"
        @test find_check_errors(choose) == Dict("f(Tuple{Int,String}, Int)" =>
            [(3, "`f(Tuple{Int,String}, Int)` keeps `exact_types`, and the run finds the parts of a value of the type Tuple{Int,String}")])
        weak = "function f(reference::WeakRef)\n keeps(same_result, reads_only)\n return reference.value\nend"
        @test find_check_errors(weak) == Dict("f(WeakRef)" => [(3, "`f(WeakRef)` keeps `same_result`, and the value of a `WeakRef` can give another result each time")])
        # The run finds a field by its name, and a field `value` can be the one of a `WeakRef`.
        find = "struct Box\n value::Int\nend\nfunction f(object::Any)\n keeps(exact_types)\n return object.value\nend"
        @test find_check_errors(find) == Dict("f(Any)" => [(3, "`f(Any)` keeps `exact_types`, and the run finds the field `value` by its name")])
        @test find_check_errors(replace(find, "exact_types" => "same_result")) ==
              Dict("f(Any)" => [(3, "`f(Any)` keeps `same_result`, and the value of a `WeakRef` can give another result each time")])
        # A measure is a promise too, of a loop and of a cycle of calls.
        loop = "function f(count::Int)\n keeps(ends)\n while count > 0\n  declares(ends, measure = count)\n  count = count - 1\n end\n return count\nend"
        @test find_check_errors(loop) == Dict("f(Int)" => [(3, "`f(Int)` keeps `ends`, and this `while` ends only by its measure, which is a promise")])
        range = "function f(count::Int)\n keeps(ends)\n for index in 1:count\n  if index * index > count\n   break\n  end\n end\n return count\nend"
        @test find_check_errors(range) == Dict()
        # Two methods that call each other do not rely on the set of each other for this word, and they do for each other word.
        cycle(words, declared = "") = "function f(count::Int)::Bool\n$declared keeps($words)\n return count == 0 || g(count - 1)\nend\n" *
                                      "function g(count::Int)::Bool\n keeps($words)\n return count != 0 && f(count - 1)\nend\nfunction use()\n keeps($words)\n return f(3)\nend\n"
        @test find_check_errors(cycle("no_outside_effect, reads_only, same_result, throws_nothing, exact_types")) == Dict()
        @test find_check_errors(cycle("ends")) ==
              Dict("f(Int)" => [(3, "`f(Int)` keeps `ends`, and the compiler can not say that this call ends: g(Int) is in the same cycle of calls")],
                   "g(Int)" => [(3, "`g(Int)` keeps `ends`, and the compiler can not say that this call ends: f(Int) is in the same cycle of calls")])
        @test find_check_errors(cycle("ends", " declares(ends, measure = count)\n")) ==
              Dict("f(Int)" => [(2, "`f(Int)` keeps `ends`, and this `declares` is only a promise")],
                   "g(Int)" => [(3, "`g(Int)` keeps `ends`, and this call ends only by the declarations of the cycle of calls, which are a promise")])
        # The error of a broken word of one method of a cycle stands there, and the other method reads that it keeps the word.
        broken = replace(cycle("reads_only"), "function g(count::Int)::Bool\n keeps(reads_only)\n" => "function g(count::Int)::Bool\n keeps(reads_only)\n GC.gc()\n")
        @test find_check_errors(broken) == Dict("g(Int)" => [(3, "`g(Int)` keeps `reads_only`, and `GC.gc` changes the memory of the run")])
    end

    @testset "each method of a function keeps the set of the function, and so does each default value" begin
        head = "const LIBC = \"libc.so.6\"\nconst Algorithm = restrictions(no_outside_effect)\nkeeps(area, Algorithm)\n"
        noisy, effect = "Int(ccall((:getppid, LIBC), Cint, ()))", "`ccall((:getppid, LIBC))` has an effect outside of the program"
        method(type, kept, body) = "function area(size::$type)\n$kept$body\nend\n"
        good = method("Bool", "", " return 1")
        word = "`no_outside_effect` of `Algorithm`, which the function `area` keeps"
        @test find_check_errors(head * method("Int", "", " return size * size") * good) == Dict()
        @test find_check_errors(head * method("Int", "", " return $noisy") * good) == Dict("area(Int)" => [(2, "`area(Int)` keeps $word, and $effect")])
        @test find_check_errors(replace(head, "area, Algorithm" => "area, Algorithm, ends") * method("Int", "", " while size > 0\n  size = size - 1\n end\n return 1")) ==
              Dict("area(Int)" => [(2, "`area(Int)` keeps `ends`, which the function `area` keeps, and a `while` has no known last pass")])
        # The method can keep more words. The error names its own `keeps` first.
        @test find_check_errors(head * method("Int", " keeps(no_outside_effect, reads_only)\n", " return $noisy")) ==
              Dict("area(Int)" => [(3, "`area(Int)` keeps `no_outside_effect`, and $effect")])
        @test find_check_errors(head * method("Int", " keeps(reads_only)\n", " objectid([size])\n return 1")) ==
              Dict("area(Int)" => [(3, "`area(Int)` keeps `reads_only`, and `objectid` changes the memory of the run")])
        # A caller relies on the set, so only the method that breaks it has an error.
        caller = "function use(size::Int)\n keeps(Algorithm)\n return area(size)\nend\n"
        @test find_check_errors(head * method("Int", "", " return $noisy") * caller) == Dict("area(Int)" => [(2, "`area(Int)` keeps $word, and $effect")])
        # An error in the line stands at the line, and each method waits for it.
        @test find_check_errors("keeps(area, Missing)\n" * good) == Dict("keeps area" => [(1, "there is no restriction and no set Missing")], "area(Bool)" => "keeps area")
        @test find_check_errors("const Algorithm = restrictions(Missing)\nkeeps(area, Algorithm)\n" * good) ==
              Dict("Algorithm" => [(1, "there is no restriction and no set Missing")], "keeps area" => "Algorithm", "area(Bool)" => "keeps area")
        # A call can leave out an argument with a default value, so the default value counts, with the first word that it breaks.
        defaults(count, scale, rest = "") = "function area(size::Int, count::Int = $count; $(rest)scale::Int = $scale)\n return size * count * scale\nend\n"
        broken(name) = Dict("area(Int, Int)" => [(1, "`area(Int, Int)` keeps $word, and in the default value of `$name`, $effect")])
        @test find_check_errors(head * defaults("1", "2")) == Dict()
        @test find_check_errors(head * defaults(noisy, "2")) == broken("count")
        @test find_check_errors(head * defaults("1", noisy)) == find_check_errors(head * defaults(noisy, noisy)) == find_check_errors(head * defaults("1", noisy, "width::Int, ")) == broken("scale")
        @test find_check_errors("const LIBC = \"libc.so.6\"\nfunction f(size::Int = $noisy)\n keeps(no_outside_effect)\n return size\nend") ==
              Dict("f(Int)" => [(1, "`f(Int)` keeps `no_outside_effect`, and in the default value of `size`, $effect")])
        # A default value can reach the function without the argument. This is a cycle of calls.
        cycle = "function area(size::Int, is_small::Bool = size < 1 || other(size))::Bool\n return is_small\nend\nfunction other(size::Int)::Bool\n return area(size - 1)\nend\n"
        @test find_check_errors("keeps(area, no_outside_effect, reads_only)\n" * cycle) == Dict()
        @test find_check_errors("keeps(area, ends)\n" * cycle) ==
              Dict("area(Int, Bool)" => [(1, "`area(Int, Bool)` keeps `ends`, which the function `area` keeps, and in the default value of `is_small`, " *
                                             "the compiler can not say that this call ends: other(Int) is in the same cycle of calls")])
    end

    @testset "a call that selects its method keeps the set of the function" begin
        shapes = "abstract type Shape end\nmutable struct Box <: Shape\n size::Int\nend\nmutable struct Group <: Shape\n items::Vector{Shape}\nend\n" *
                 "function describe(shape::Box)\n return shape.size\nend\n"
        method(words) = "function f(shape::Shape)\n keeps($words)\n return describe(shape)\nend\n"
        keeps(word, name = "f(Shape)") = "`$name` keeps `$word`, and "
        selects = "it selects its method when the program runs"
        four = "no_outside_effect, reads_only, ends, same_result"
        @test find_check_errors("keeps(describe, $four)\n" * shapes * method(four)) == Dict()
        # The call can find no method that fits, and it is the step that selects.
        @test find_check_errors("keeps(describe, $four, throws_nothing, exact_types)\n" * shapes * method("throws_nothing, exact_types")) ==
              Dict("f(Shape)" => [(3, keeps("throws_nothing") * "this call can throw an exception: $selects"),
                                  (3, keeps("exact_types") * "the call describe(Shape) selects its method when the program runs")])
        # The result of the call can get a box, and no word says which objects something holds after the call.
        @test find_check_errors("keeps(describe, $four, makes_nothing, keeps_nothing)\n" * shapes * method("makes_nothing, keeps_nothing")) ==
              Dict("f(Shape)" => [(3, keeps("makes_nothing") * "the compiler can not say whether this call makes a value: $selects"),
                                  (3, keeps("keeps_nothing") * "the compiler can not say who holds an object of an argument after this call: $selects")])
        copies = replace(shapes, "return shape.size" => "return Box(shape.size)")
        @test find_check_errors("keeps(describe, fresh_result)\n" * copies * method("fresh_result")) ==
              Dict("f(Shape)" => [(3, keeps("fresh_result") * "the compiler can not say whether the result is fresh after this call: $selects")])
        # A word that the set does not have is still unknown.
        @test find_check_errors("keeps(describe, no_outside_effect)\n" * shapes * method("no_outside_effect, reads_only")) ==
              Dict("f(Shape)" => [(3, keeps("reads_only") * "the compiler can not say what this call changes: $selects")])
        # A call with keywords, and one that leaves them out.
        scale = "function scale(shape::Box; times::Int = 1)\n return shape.size * times\nend\nfunction f(shape::Shape)\n keeps($four)\n return scale(shape; times = 3) + scale(shape)\nend\n"
        @test find_check_errors("keeps(scale, $four)\n" * shapes * scale) == Dict()
        # The result of a method that only reads can be its argument.
        pick = "function pick(shape::Box)\n return shape\nend\nfunction f(shape::Shape)\n keeps(reads_only)\n found = pick(shape)\n if found isa Box\n  found.size = 3\n end\n return 1\nend\n"
        @test find_check_errors("keeps(pick, reads_only)\n" * shapes * pick) == Dict("f(Shape)" => [(5, keeps("reads_only") * "this assignment changes shape")])
        # A condition can have such a call.
        condition(words) = "keeps(describe, $words)\n" * shapes * "function f(shape::Shape)\n requires(describe(shape) > 0)\n return 1\nend\n"
        @test find_check_errors(condition(four)) == Dict()
        @test find_check_errors(condition("reads_only")) ==
              Dict("f(Shape)" => [(2, "a `requires` only reads, and the compiler can not say whether the call describe(Shape) has an effect outside of the program; " *
                                      "the function `describe` can keep `no_outside_effect` too")])
        @test find_check_errors(condition("reads_only, no_outside_effect")) ==
              Dict("f(Shape)" => [(2, "a `requires` ends, and the compiler can not say that the call describe(Shape) ends; the function `describe` can keep `ends` too")])
        # The call reaches each method that the run can select. So a method that calls its own function through it is in a cycle, and does not keep `ends`.
        group = "function describe(shape::Group)::Int\n return describe(shape.items[1])\nend\n"
        in_cycle = "the compiler can not say that this call ends: $selects, and one that it can select is in the same cycle of calls"
        of_function = "`describe(Group)` keeps `ends`, which the function `describe` keeps, and "
        @test find_check_errors("keeps(describe, $four)\n" * shapes * group * method(four)) == Dict("describe(Group)" => [(2, of_function * in_cycle)])
        @test find_check_errors("keeps(describe, no_outside_effect, reads_only, same_result)\n" * shapes * group * method("no_outside_effect, reads_only, same_result")) == Dict()
        through = "function describe(shape::Group)::Int\n return measure(shape)\nend\nfunction measure(shape::Group)::Int\n keeps(ends)\n return describe(shape.items[1])\nend\n"
        @test find_check_errors("keeps(describe, ends)\n" * shapes * through) ==
              Dict("describe(Group)" => [(2, of_function * "the compiler can not say that this call ends: measure(Group) is in the same cycle of calls")],
                   "measure(Group)" => [(3, keeps("ends", "measure(Group)") * in_cycle)])
        # The measure of the method changes nothing here.
        measured = replace(group, "::Int\n" => "::Int\n declares(ends, measure = length(shape.items))\n")
        @test find_check_errors("keeps(describe, ends)\n" * shapes * measured) == Dict("describe(Group)" => [(3, of_function * in_cycle)])
        # The types say that the call can not come back to the method.
        items = "abstract type Item end\nstruct Leaf <: Item\n size::Int\nend\nfunction describe(item::Leaf)\n return item.size\nend\n"
        @test find_check_errors("keeps(describe, ends)\n" * items * replace(shapes, "Vector{Shape}" => "Vector{Item}") * group) == Dict()
    end

    @testset "an operation of a struct counts for a set as each other call" begin
        card = "const LIBC = \"libc.so.6\"\nstruct Card\n number::Int\nend\n"
        order(effect) = "function Base.isless(left::Card, right::Card)\n$effect return left.number < right.number\nend\n"
        kept(operator, words) = "function f(left::Card, right::Card)\n keeps($words)\n return left $operator right\nend\n"
        effect = "`ccall((:getppid, LIBC))` has an effect outside of the program"
        # The language has a method for each of these operators, which calls `isless` of the program. The error names it as the program writes it.
        ways = ["<" => "<(Card, Card) calls isless(Card, Card), where $effect", ">" => ">(Card, Card) calls <(Card, Card), which calls isless(Card, Card), where $effect"]
        for (operator, way) in ways
            @test find_check_errors(card * order("") * kept(operator, "no_outside_effect, reads_only, ends, same_result, throws_nothing, exact_types")) == Dict()
            @test find_check_errors(card * order(" ccall((:getppid, LIBC), Cint, ())\n") * kept(operator, "no_outside_effect")) ==
                  Dict("f(Card, Card)" => [(3, "`f(Card, Card)` keeps `no_outside_effect`, and this call can have an effect outside of the program: $way")])
        end
        # The value stands second in the call of `setindex!`, and last in the text.
        stack(type) = "mutable struct Stack\n items::Vector{$type}\nend\nfunction Base.setindex!(stack::Stack, item::$type, index::Int)\n stack.items[index] = item\n return\nend\n" *
                      "function Base.getindex(stack::Stack, item::$type)\n return length(stack.items)\nend\nfunction Base.length(stack::Stack)\n return length(stack.items)\nend\n"
        steps = ["stack[1] = count\n return" => "reads_only", "return stack[count]" => "", "return length(stack)" => ""]
        for (step, broken) in steps, word in ("exact_types", "reads_only")
            text = "function f(stack::Stack, count::Int)\n keeps($word)\n $step\nend\n"
            errors = word == broken ? Dict("f(Stack, Int)" => [(3, "`f(Stack, Int)` keeps `reads_only`, and this call can change stack: in setindex!(Stack, Int, Int), an assignment changes a value")]) : Dict()
            @test find_check_errors(stack("Int") * text) == errors
        end
        for step in ("stack[1] = count\n return", "return stack[count]")
            text = "function f(stack::Stack, count::Int)\n keeps(exact_types)\n $step\nend\n"
            @test find_check_errors(stack("Any") * text) ==
                  Dict("f(Stack, Int)" => [(3, "`f(Stack, Int)` keeps `exact_types`, and a value of the type Int gets a box in a place of an open type")])
        end
        # The condition of a method with an unknown type has no error of its own. Its call finds no method, so it makes no value with fields.
        row = "struct Row\n name::Int\nend\nfunction Row(name::Int, count::Int)\n return Row(name + count)\nend\nfunction f(row::Missing)\n requires(Row(row) == row)\n return 1\nend"
        @test find_check_errors(row) == Dict("f(Missing)" => [(1, "there is no type Missing")])
    end

    @testset "the call of a closure counts for a set, and the call of a value whose code the run finds breaks each word" begin
        method(kept, body) = "const LIBC = \"libc.so.6\"\nfunction f(compute::Function, count::Int)\n keeps($kept)\n$body\nend"
        all_words = "no_outside_effect, reads_only, ends, same_result, throws_nothing, exact_types, makes_nothing, keeps_nothing, fresh_result"
        @test find_check_errors(method(all_words, " add = (value::Int) -> value + count\n return add(add(1))")) == Dict()
        # A closure that no step calls does nothing.
        @test find_check_errors(method(all_words, " read = () -> ccall((:getppid, LIBC), Cint, ())\n return count")) == Dict()
        @test find_check_errors(method("no_outside_effect", " read = () -> ccall((:getppid, LIBC), Cint, ())\n return read()")) ==
              Dict("f(Function, Int)" => [(4, "`f(Function, Int)` keeps `no_outside_effect`, and this call can have an effect outside of the program: in Closure {1, f(Function, Int)}(), " *
                                              "`ccall((:getppid, LIBC))` has an effect outside of the program")])
        keeps(word) = "`f(Function, Int)` keeps `$word`, and "
        found = ": it is the call of a value, whose code the run finds"
        problems = ["no_outside_effect" => "the compiler can not say whether this call has an effect outside of the program$found", "reads_only" => "the compiler can not say what this call changes$found",
                    "ends" => "the compiler can not say that this call ends$found", "same_result" => "the compiler can not say whether this call gives the same result each time$found",
                    "throws_nothing" => "this call can throw an exception$found", "exact_types" => "the call of a value finds its code when the program runs",
                    "makes_nothing" => "this puts a value of the type `Int` into a box, because its place has an open type",
                    "keeps_nothing" => "the compiler can not say who holds an object of an argument after this call$found",
                    "fresh_result" => "the compiler can not say whether the result is fresh after this call$found"]
        for (word, problem) in problems
            @test find_check_errors(method(word, " return compute(count)")) == Dict("f(Function, Int)" => [(3, keeps(word) * problem)])
        end
        @test_throws "a `keeps` stands only at the start of the body of a method" make_program(method("ends", " read = () -> begin\n  keeps(ends)\n  return 1\n end\n return read()"))
    end

    @testset "the call of a struct counts for a set as the call of a function, and a value whose type the run finds breaks each word" begin
        start = "const LIBC = \"libc.so.6\"\nabstract type Test end\nstruct AtLeast <: Test\n bound::Int\nend\nstruct Below <: Test\n bound::Int\nend\n"
        method(kept, body) = "function (limit::AtLeast)(value::Int)\n$kept$body\nend\nfunction (below::Below)(value::Int)\n return value < below.bound\nend\n"
        use(type, words) = "function f(test::$type, count::Int)\n keeps($words)\n return test(count)\nend\n"
        all_words = "no_outside_effect, reads_only, ends, same_result, throws_nothing, exact_types"
        plain = " return value >= limit.bound"
        @test find_check_errors(start * method(" keeps($all_words)\n", plain) * use("AtLeast", all_words)) == Dict()
        outside = " ccall((:getppid, LIBC), Cint, ())\n return value >= limit.bound"
        effect = "`ccall((:getppid, LIBC))` has an effect outside of the program"
        @test find_check_errors(start * method("", outside) * use("AtLeast", "no_outside_effect")) ==
              Dict("f(AtLeast, Int)" => [(3, "`f(AtLeast, Int)` keeps `no_outside_effect`, and this call can have an effect outside of the program: in ::(AtLeast, Int), $effect")])
        @test find_check_errors(start * method(" keeps(no_outside_effect)\n", outside) * use("AtLeast", "no_outside_effect")) ==
              Dict("::(AtLeast, Int)" => [(3, "`::(AtLeast, Int)` keeps `no_outside_effect`, and $effect")])
        # A condition of the method is a throw of its call, and a `declares` is a promise.
        @test find_check_errors(start * method(" requires(value > 0)\n", plain) * use("AtLeast", "throws_nothing")) ==
              Dict("f(AtLeast, Int)" => [(3, "`f(AtLeast, Int)` keeps `throws_nothing`, and this call can throw an exception: ::(AtLeast, Int) can throw before its body, as for a broken `requires`")])
        @test find_check_errors(start * method(" requires(value)\n", plain)) == Dict("::(AtLeast, Int)" => [(2, "`requires` needs Bool, value gives Int")])
        promised = method(" declares(no_outside_effect)\n", " run = Any[]\n return run[1](value)::Bool")
        @test find_check_errors(start * promised * use("AtLeast", "no_outside_effect")) ==
              Dict("f(AtLeast, Int)" => [(3, "`f(AtLeast, Int)` keeps `no_outside_effect`, and this call keeps it only by a promise: ::(AtLeast, Int) declares `no_outside_effect`")])
        for (type, found) in ("Test" => "it selects its method when the program runs", "Any" => "it is the call of a value, whose code the run finds")
            @test find_check_errors(start * method("", plain) * use(type, "reads_only")) ==
                  Dict("f($type, Int)" => [(3, "`f($type, Int)` keeps `reads_only`, and the compiler can not say what this call changes: $found")])
        end
    end

    @testset "a method declares that it has no effect outside of the program, and a test declares it without a statement" begin
        @test find_check_errors("function f(a::Int)\n requires(a > 0)\n declares(terminates, decreases = a)\n return a\nend") ==
              Dict("f(Int)" => [(3, "`terminates` is no fact that a method can declare")])
        # An error of a declaration is an error of its method, and a caller is blocked. Each declaration has its error.
        @test find_check_errors("function f(a::Int)\n declares(fast)\n declares(pure)\n return a\nend\nfunction g()\n return f(1)\nend") ==
              Dict("f(Int)" => [(2, "`fast` is no fact that a method can declare"), (3, "`pure` is no fact that a method can declare")], "g()" => "f(Int)")
        # A value of a declaration is an expression with its own errors.
        @test find_check_errors("function f(a::Int)\n declares(terminates, decreases = a + :a, bound = missing_name)\n return a\nend") ==
              Dict("f(Int)" => [(2, "`terminates` is no fact that a method can declare"), (2, "`+` needs two numbers, it gets Int and Symbol"),
                                (2, "there is no variable or constant missing_name")])
        # The two words of the fact take no value, and a method declares the fact one time.
        @test find_check_errors("function f(a::Int)\n declares(no_outside_effect, limit = a)\n return a\nend") ==
              Dict("f(Int)" => [(2, "`no_outside_effect` takes no value")])
        @test find_check_errors("function f(a::Int)\n declares(no_outside_effect)\n declares(outside_effect)\n return a\nend") ==
              Dict("f(Int)" => [(3, "the method declares the fact of `outside_effect` in a `declares` before this one")])
        libc = "const LIBC = \"libc.so.6\"\n"
        report = libc * "function report()\n return ccall((:getppid, LIBC), Int32, ())\nend\n"
        find_messages, none, shapes = find_check_messages, NO_MESSAGES, SHAPES
        # A declared yes against a computed no is an error at the step that is the cause: a C function, or a call of a method with an effect.
        @test find_messages(libc * "function f()\n declares(no_outside_effect)\n x = 1\n return ccall((:getppid, LIBC), Int32, ()) + Int32(x)\nend", "f()") ==
              (; errors = [(4, "`ccall((:getppid, LIBC))` has an effect outside of the program, and the method declares `no_outside_effect`")], warnings = [])
        @test find_messages(report * "function f()\n declares(no_outside_effect)\n return report()\nend", "f()") ==
              (; errors = [(3, "report() can have an effect outside of the program, and the method declares `no_outside_effect`")], warnings = [])
        # A C function with the pure declaration is no effect, and `GC.gc` changes only the memory of the run.
        @test find_messages(libc * "const LIBC_getppid_is_pure = true\nfunction f()\n declares(outside_effect)\n GC.gc()\n return ccall((:getppid, LIBC), Int32, ())\nend", "f()") ==
              (; errors = [], warnings = [(2, "the method declares `outside_effect`, and the compiler finds that it has none")])
        # A declaration that the compiler does not need gets a warning, which blocks nothing.
        @test find_messages("function f(a::Int)\n declares(no_outside_effect)\n return a\nend", "f(Int)") ==
              (; errors = [], warnings = [(2, "the compiler finds that the method has no effect outside of the program, so this `declares` is not needed")])
        @test find_messages(report * "function f()\n declares(outside_effect)\n return report()\nend", "f()") ==
              (; errors = [], warnings = [(2, "the compiler finds the effect outside of the program, so this `declares` is not needed")])
        @test find_check_errors(report * "function f()\n declares(outside_effect)\n return report()\nend\nfunction g()\n return f()\nend") == Dict()
        # A declaration counts where the compiler can not say: a call that selects its method when the program runs.
        for word in ("no_outside_effect", "outside_effect")
            @test find_messages(shapes * "function f(shape::Shape)\n declares($word)\n return describe(shape)\nend", "f(Shape)") == none
        end
        # A test declares `no_outside_effect` without a statement. So a test with an effect has an error, unless it declares `outside_effect`.
        @test find_messages(report * "function test_report()\n return report() > Int32(0)\nend", "test_report()") ==
              (; errors = [(2, "report() can have an effect outside of the program, and a test has none unless it declares `outside_effect`")], warnings = [])
        @test find_messages(libc * "function test_report()\n return ccall((:getppid, LIBC), Int32, ()) > Int32(0)\nend", "test_report()") ==
              (; errors = [(2, "`ccall((:getppid, LIBC))` has an effect outside of the program, and a test has none unless it declares `outside_effect`")], warnings = [])
        @test find_messages(report * "function test_report()\n declares(outside_effect)\n return report() > Int32(0)\nend", "test_report()") == none
        # A function with an argument and a function with another name are no tests.
        @test find_check_errors(report * "function test_report(a::Int)\n return report() > Int32(a)\nend\nfunction check_report()\n return report() > Int32(0)\nend") == Dict()
        # `unsafe_store!` counts as a C function without the pure declaration, and it changes the memory. A read of the memory of C is no effect.
        @test find_messages("function f(p::Ptr{Int})\n declares(no_outside_effect)\n unsafe_store!(p, 1)\n return 1\nend", "f(Ptr{Int})") ==
              (; errors = [(3, "`unsafe_store!` changes the memory of C, and the method declares `no_outside_effect`")], warnings = [])
        @test find_messages("function f(p::Ptr{Int})\n declares(reads_only)\n unsafe_store!(p, 1)\n return 1\nend", "f(Ptr{Int})") ==
              (; errors = [(3, "`unsafe_store!` changes the memory of C, and the method declares `reads_only`")], warnings = [])
        @test find_messages("function f(p::Ptr{Int})\n declares(no_outside_effect)\n declares(reads_only)\n return unsafe_load(p) + ncodeunits(unsafe_string(Ptr{UInt8}(p)))\nend",
                            "f(Ptr{Int})").errors == []
        # A test can change the memory of the run, and a test without an effect has no message.
        @test find_messages("function test_clean()\n GC.gc()\n return objectid([1]) != UInt64(0)\nend", "test_clean()") == none
        @test find_messages(shapes * "function test_shape()\n shapes = Shape[]\n push!(shapes, Box(1))\n return describe(shapes[1]) == 1\nend", "test_shape()") == none
        # An error in the body comes alone: nothing is known about the method then.
        @test find_messages(report * "function test_report()\n return report() > missing_name\nend", "test_report()") ==
              (; errors = [(2, "there is no variable or constant missing_name")], warnings = [])
    end

    @testset "a declaration is about the functions that a method calls as values, and its error is at the call" begin
        slot, closure = "f(Vector{Int}, Function)", "Closure {2, f(Vector{Int}, Function)}()"
        # The method also has a shared variable, whose box the first closure changes.
        make(declaration, line) = "const LIBC = \"libc.so.6\"\nfunction f(values::Vector{Int}, action::Function)\n declares($declaration)\n count = 1\n step = () -> begin\n" *
                                  "  count = count + 1\n  return count\n end\n step()\n $line\n return count\nend"
        find_messages(declaration, line) = find_check_messages(make(declaration, line), slot)
        error(line, message) = (; errors = [(line, message)], warnings = [])
        warning(message) = (; errors = [], warnings = [(2, message * ", so this `declares` is not needed")])
        # Only the run knows what a function from outside does, so each declaration counts.
        for declaration in ("reads_only", "writes, values", "no_outside_effect", "same_result", "throws_nothing", "throws, BoundsError")
            @test find_messages(declaration, "action(1)") == NO_MESSAGES
        end
        # The change of a shared variable is no change of an argument.
        @test find_messages("reads_only", "step()") == warning("the compiler finds what the method changes")
        @test find_messages("no_outside_effect", "step()") == warning("the compiler finds that the method has no effect outside of the program")
        @test find_messages("same_result", "step()") == warning("the compiler finds that the method gives the same result each time")
        @test find_messages("throws_nothing", "step()") == warning("the compiler finds what the method can throw")
        # A closure that the method only makes does nothing.
        for (declaration, value) in (("reads_only", "push!(values, 1)"), ("no_outside_effect", "ccall((:getppid, LIBC), Int32, ())"), ("same_result", "objectid(values)"))
            @test length(find_messages(declaration, "other = () -> begin\n  $value\n end").warnings) == 1
        end
        call(value) = "other = () -> begin\n  $value\n end\n other()"
        @test find_messages("reads_only", call("push!(values, 1)")) == error(12, "$closure can change values, and the method declares `reads_only`")
        @test find_messages("no_outside_effect", call("ccall((:getppid, LIBC), Int32, ())")) ==
              error(12, "$closure can have an effect outside of the program, and the method declares `no_outside_effect`")
        @test find_messages("same_result", call("objectid(values)")) == error(12, "$closure can give another result each time, and the method declares `same_result`")
        @test find_messages("throws_nothing", call("error(\"no\")")) == NO_MESSAGES
        # The own steps of the method after the first closure have the lines of the text too.
        @test find_messages("reads_only", "push!(values, 1)") == error(9, "`push!` changes values, and the method declares `reads_only`")
        @test find_messages("same_result", "number = objectid(values)") ==
              error(9, "`objectid` of a value that can change can give another result each time, and the method declares `same_result`")
        # A test declares `no_outside_effect` without a statement.
        @test find_check_messages("const LIBC = \"libc.so.6\"\nfunction test_f()\n ask = () -> ccall((:getppid, LIBC), Int32, ())\n return ask() == ask()\nend", "test_f()").errors ==
              [(3, "Closure {1, test_f()}() can have an effect outside of the program, and a test has none unless it declares `outside_effect`")]
    end

    @testset "a method declares that it gives the same result each time" begin
        libc = "const LIBC = \"libc.so.6\"\n"
        find_messages, none, shapes = find_check_messages, NO_MESSAGES, SHAPES
        errors(messages...) = (; errors = [messages...], warnings = [])
        declare(line, lines = "") = "function f(values::Vector{Int})\n declares(same_result)\n $line\nend\n$lines"
        @test find_check_errors("function f(a::Int)\n declares(same_result, limit = a)\n return a\nend") ==
              Dict("f(Int)" => [(2, "`same_result` takes no value")])
        @test find_check_errors("function f(a::Int)\n declares(same_result)\n declares(same_result)\n return a\nend") ==
              Dict("f(Int)" => [(3, "the method declares the fact of `same_result` in a `declares` before this one")])
        # Such a method has no effect outside of the program, so the two words can not stand together, in each order.
        for words in (("same_result", "outside_effect"), ("outside_effect", "same_result"))
            @test find_check_errors("function f(a::Int)\n declares($(words[1]))\n declares($(words[2]))\n return a\nend") ==
                  Dict("f(Int)" => [(3, "a method that declares `same_result` has no effect outside of the program, so it can not declare `outside_effect`")])
        end
        # Two steps give another result: a C function without the pure declaration, and the number of a value that can change. A call can reach one.
        ending = " can give another result each time, and the method declares `same_result`"
        @test find_messages(libc * declare("return ccall((:getppid, LIBC), Int32, ())"), "f(Vector{Int})") == errors((3, "`ccall((:getppid, LIBC))`" * ending))
        @test find_messages(declare("return objectid(values)"), "f(Vector{Int})") == errors((3, "`objectid` of a value that can change" * ending))
        @test find_messages(declare("return g(values)", "function g(values::Vector{Int})\n return objectid(values)\nend"), "f(Vector{Int})") ==
              errors((3, "g(Vector{Int})" * ending))
        # A search can make a weak reference empty between two reads. Its other uses give the same result.
        @test find_messages(declare("reference = WeakRef(values)\n return reference.value === nothing"), "f(Vector{Int})") ==
              errors((4, "the value of a `WeakRef`" * ending))
        # Where the object only can be a weak reference, the compiler can not say, so the declaration counts.
        @test find_messages("function f(item::Any)\n declares(same_result)\n return item.value\nend", "f(Any)") == none
        # The number of a value that can not change comes from its content, and the other functions of the memory of the run give no value.
        not_needed = (; errors = [], warnings = [(2, "the compiler finds that the method gives the same result each time, so this `declares` is not needed")])
        for line in ("return objectid(length(values))", "GC.gc()", "fix_address!(values)\n free_address!(values)", "push!(values, 1)", "return values === values",
                     "reference = WeakRef(values)\n reference.value = nothing\n return reference === reference")
            @test find_messages(declare(line), "f(Vector{Int})") == not_needed
        end
        @test find_messages(libc * "const LIBC_getppid_is_pure = true\n" * declare("return ccall((:getppid, LIBC), Int32, ())"), "f(Vector{Int})") == not_needed
        # The declaration counts where the compiler can not say, and it says that the method has no effect outside of the program too.
        shape(words...) = shapes * "function f(shape::Shape)\n" * join(" declares($word)\n" for word in words) * " return describe(shape)\nend\n"
        @test find_messages(shape("same_result"), "f(Shape)") == find_messages(shape("same_result", "no_outside_effect"), "f(Shape)") == none
        for word in ("no_outside_effect", "same_result")
            caller = "function g(box::Box)\n declares($word)\n return f(box)\nend"
            @test length(find_messages(shape("same_result") * caller, "g(Box)").warnings) == 1
            @test length(find_messages(shape("no_outside_effect") * caller, "g(Box)").warnings) == (word == "same_result" ? 0 : 1)
        end
    end

    @testset "a method declares which exceptions can leave it" begin
        find_messages, none = find_check_messages, NO_MESSAGES
        declare(declaration, line = "return values[1]") = "function f(values::Vector{Int})\n declares($declaration)\n $line\nend\n"
        errors(message) = Dict("f(Vector{Int})" => [(2, message)])
        @test find_check_errors(declare("throws_nothing, BoundsError")) == errors("`throws_nothing` takes no value")
        @test find_check_errors(declare("throws")) ==
              errors("`throws` names the types of the exceptions that can leave the method, as in `declares(throws, BoundsError)`")
        @test find_check_errors(declare("throws, type = 1")) == errors("a value of `throws` has no name")
        @test find_check_errors(declare("throws, Missing")) == errors("there is no type Missing")
        @test find_check_errors("function f(a::Int)\n declares(throws, DivideError)\n declares(throws_nothing)\n return div(1, a)\nend") ==
              Dict("f(Int)" => [(3, "the method declares the fact of `throws_nothing` in a `declares` before this one")])
        # The compiler can not say that the run comes to a step, so each declaration without this type counts, also beside an `error`.
        for (declaration, line) in (("throws_nothing", "return values[1]"), ("throws, DivideError", "return values[1]"), ("throws_nothing", "error(\"never\")"),
                                    ("throws, BoundsError", "return div(values[1], values[2])"))
            @test find_messages(declare(declaration, line), "f(Vector{Int})") == none
        end
        not_needed = (; errors = [], warnings = [(2, "the compiler finds what the method can throw, so this `declares` is not needed")])
        for (declaration, line) in (("throws_nothing", "return length(values)"), ("throws, BoundsError", "return values[1]"), ("throws, DivideError, BoundsError", "return values[1]"),
                                    ("throws, Exception", "return div(values[1], values[2])"), ("throws, Union{DivideError, BoundsError}", "return values[1]"),
                                    ("throws, Any", "return values[1]"))
            @test find_messages(declare(declaration, line), "f(Vector{Int})") == not_needed
        end
        # An `invoke` throws a `TypeError` for a value that has not its written type. No other value of it gets a test.
        invoke_twice(declaration, type) = "function twice(a::Int)\n return a * 2\nend\nfunction f(item::$type)\n declares($declaration)\n" *
                                          " return invoke(twice, Tuple{Int}, item)\nend"
        @test find_messages(invoke_twice("throws_nothing", "Any"), "f(Any)") == none
        @test find_messages(invoke_twice("throws, TypeError", "Any"), "f(Any)") == not_needed
        @test find_messages(invoke_twice("throws_nothing", "Int"), "f(Int)") == not_needed
    end

    @testset "a method declares how many bytes a call of it can make" begin
        find_messages, none = find_check_messages, NO_MESSAGES
        errors(messages...) = (; errors = collect(messages), warnings = [])
        warnings(messages...) = (; errors = [], warnings = collect(messages))
        copy_items(declaration, before = "") = "function f(items::Vector{Int})::Vector{Int}\n declares($declaration)\n return copy(items)\nend\n$before"
        find_own(text) = find_messages(text, "f(Vector{Int})")
        # The word takes one value, the bytes, which is an `Int` and can read the arguments. A number is above 0.
        for bytes in ("8 * length(items) + 48", "100", "MOST_BYTES", "length(items)")
            @test find_own(copy_items("makes, bytes = $bytes", "const MOST_BYTES = 100\n")) == none
        end
        takes = "`makes` takes the most bytes that a call can make, as in `declares(makes, bytes = 8 * length(items) + 48)`"
        for declaration in ("makes", "makes, 100", "makes, limit = 100", "makes, bytes = 100, bytes = 100", "makes, bytes = 100, limit = 100")
            @test find_own(copy_items(declaration)) == errors((2, takes))
        end
        @test find_own(copy_items("makes, bytes = 1.5")) == errors((2, "the number of bytes needs Int, the value gives Float64"))
        above = "the number of bytes is above 0; a method that makes no value declares `makes_nothing`"
        for bytes in ("0", "-8", "NO_BYTES")
            @test find_own(copy_items("makes, bytes = $bytes", "const NO_BYTES = 0\n")) == errors((2, above))
        end
        for (first, second) in (("makes, bytes = 100", "makes_nothing"), ("makes_nothing", "makes, bytes = 100"))
            @test (3, "the method declares the fact of `$(split(second, ',')[1])` in a `declares` before this one") in find_own(copy_items("$first)\n declares($second")).errors
        end
        @test find_check_errors("const Small = restrictions(makes)\nfunction f(a::Int)\n return a\nend\n") != Dict()
        # The expression follows the rule of a condition, and calls no method of the cycle of calls of its method.
        @test find_own(copy_items("makes, bytes = pop!(items)")) == errors((2, "a number of bytes only reads, `pop!` changes items"))
        grow(bytes) = "function f(items::Vector{Int})::Vector{Int}\n declares(makes, bytes = $bytes)\n if length(items) == 0\n  return [1]\n end\n return f(copy(items))\nend\n"
        @test find_own(grow("length(f(items))")) == errors((2, "a number of bytes can not call f(Vector{Int}), which is in the cycle of calls of the method"))
        @test find_own(grow("1000")) == none
        # Such a call has one error, also when the method changes its argument, and an expression with an error of another kind has only that one.
        @test find_own(grow("length(f(items)) + missing_name")) == errors((2, "there is no variable or constant missing_name"))
        @test find_own(grow("1.5 * length(f(items))")) == errors((2, "the number of bytes needs Int, the value gives Float64"))
        @test find_own(replace(grow("length(f(items))"), "return f(copy(items))" => "push!(items, 1)\n return f(items)")) ==
              errors((2, "a number of bytes can not call f(Vector{Int}), which is in the cycle of calls of the method"))
        # The compiler does not need the declaration of a number that it finds, and of a method that makes nothing. A smaller number is right for some calls.
        make(bytes, line) = "function f(a::Int)\n declares(makes, bytes = $bytes)\n $line\nend\n"
        for (bytes, is_needed) in ((71, true), (72, false), (100, false))
            found = "the compiler finds that a call makes at most 72 bytes, so this `declares` is not needed"
            @test find_messages(make(bytes, "return length([a, 2, 3])"), "f(Int)") == (is_needed ? none : warnings((2, found)))
        end
        @test find_messages(make("a + 72", "return length([a, 2, 3])"), "f(Int)") == none
        nothing_made = "the compiler finds that the method makes no value, so this `declares` is not needed"
        @test find_messages(make("a", "return a"), "f(Int)") == find_messages(make("50", "return a"), "f(Int)") == warnings((2, nothing_made))
        # The compiler can not say what `g` makes, so its declaration counts: a caller of it can make a value.
        sources = "abstract type Source end\nmutable struct Fixed <: Source\n number::Int\nend\nfunction read_number(source::Fixed)\n return source.number\nend\n" *
                  "function g(source::Source)\n declares(makes, bytes = 64)\n return read_number(source)\nend\n"
        @test find_messages(sources, "g(Source)") == none
        @test find_messages(sources * "function f(source::Fixed)\n declares(makes_nothing)\n return g(source)\nend\n", "f(Fixed)") ==
              errors((3, "g(Source) can make a value, and the method declares `makes_nothing`"))
        @test last.(find_messages(sources * "function f(source::Fixed)\n keeps(makes_nothing)\n return g(source)\nend\n", "f(Fixed)").errors) ==
              ["`f(Fixed)` keeps `makes_nothing`, and this call can make a value: g(Source) declares `makes`"]
        @test find_messages(replace(sources, "bytes = 64)\n" => "bytes = 64)\n keeps(makes_nothing)\n"), "g(Source)") ==
              errors((2, "`g(Source)` keeps `makes_nothing`, and this `declares` says the opposite"))
    end

    @testset "a method declares that it makes no value" begin
        find_messages, none, shapes = find_check_messages, NO_MESSAGES, SHAPES
        errors(messages...) = (; errors = [messages...], warnings = [])
        declare(line, lines = "") = "function f(values::Vector{Int})\n declares(makes_nothing)\n $line\nend\n$lines"
        @test find_check_errors("function f(a::Int)\n declares(makes_nothing, limit = a)\n return a\nend") ==
              Dict("f(Int)" => [(2, "`makes_nothing` takes no value")])
        for declaration in ("fresh_result", "fresh_result, limit = a")
            @test find_check_errors("function f(a::Int)\n declares($declaration)\n return a\nend") ==
                  Dict("f(Int)" => [(2, "a method can not declare that its result is fresh, because a wrong declaration breaks the memory; the compiler finds this fact itself")])
        end
        @test find_check_errors("function f(a::Int)\n declares(makes_nothing)\n declares(makes_nothing)\n return a\nend") ==
              Dict("f(Int)" => [(3, "the method declares the fact of `makes_nothing` in a `declares` before this one")])
        # The first step that can make a value is the error, and the message has the type of the value.
        ending = ", and the method declares `makes_nothing`"
        for (line, message) in ("return [1]" => "this makes a value of the type `Vector{Int}`", "push!(values, 1)" => "this makes a value of the type `Vector{Int}`",
                                "return objectid(values)" => "`objectid` takes memory",
                                "try\n  return values[1]\n catch\n  return 0\n end" => "this makes a value of the type `Exception`")
            @test find_messages(declare(line), "f(Vector{Int})") == errors((3, message * ending))
        end
        make = "function g(values::Vector{Int})\n return copy(values)\nend\n"
        @test find_messages(declare("return length(g(values))", make), "f(Vector{Int})") == errors((3, "g(Vector{Int}) can make a value" * ending))
        # A value goes into a box: the result, and an argument whose variable also gets a value of another type.
        @test find_messages("function f(count::Int)::Any\n declares(makes_nothing)\n return count\nend", "f(Int)") ==
              errors((3, "this puts a value of the type `Int` into a box, because its place has an open type" * ending))
        @test find_messages("function f(count::Int)\n declares(makes_nothing)\n if count > 0\n  count = nothing\n end\n return count === nothing\nend", "f(Int)") ==
              errors((1, "this puts a value of the type `Int` into a box, because its place has an open type" * ending))
        # The conditions of a method are a part of its run.
        @test find_messages("function f(values::Vector{Int})\n requires(length(copy(values)) > 0)\n declares(makes_nothing)\n return 1\nend", "f(Vector{Int})") ==
              errors((2, "this makes a value of the type `Vector{Int}`" * ending))
        @test find_messages(make * "function f(values::Vector{Int})\n requires(length(g(values)) > 0)\n declares(makes_nothing)\n return 1\nend", "f(Vector{Int})") ==
              errors((2, "g(Vector{Int}) can make a value" * ending))
        not_needed = (; errors = [], warnings = [(2, "the compiler finds that the method makes no value, so this `declares` is not needed")])
        for line in ("return length(values)", "values[1] = 2", "GC.gc()", "return \"a text\"", "if values[1] == 0\n  throw(ArgumentError(\"zero\"))\n end")
            @test find_messages(declare(line), "f(Vector{Int})") == not_needed
        end
        # The declaration counts where the compiler can not say, and a caller reads it.
        shape = shapes * "function f(shape::Shape)\n declares(makes_nothing)\n return describe(shape)\nend\nmutable struct Ring <: Shape\n size::Int\nend\n" *
                "function describe(shape::Ring)\n return shape.size\nend\n"
        @test find_messages(shape, "f(Shape)") == none
        # A caller of a method that declares has a yes that rests on this promise, so its own declaration is not needed.
        caller = "function g(ring::Ring)\n declares(makes_nothing)\n return f(ring)\nend"
        @test find_messages(shape * caller, "g(Ring)") == not_needed
    end

    @testset "a method declares what it changes" begin
        counter = "mutable struct Counter\n total::Int\n count::Int\nend\n"
        # Two methods of which a call selects one when the program runs. So nothing is known about a method that calls them with a shape.
        count_shape = "function count_shape!(shape::Box, counter::Counter)\n counter.total = counter.total + shape.size\n return counter.total\nend\n" *
                      "function count_shape!(shape::Circle, counter::Counter)\n counter.count = counter.count + 1\n return counter.total\nend\n"
        program = SHAPES * counter * count_shape
        arguments = "shapes::Vector{Shape}, counter::Counter, values::Vector{Int}, limit::Int"
        "The messages of `f`, which has some declarations and some lines after them."
        find_messages(declarations, lines; methods = "") =
            find_check_messages(program * methods * "function f($arguments)\n" * join((" declares($declaration)\n" for declaration in declarations)) *
                                join((" $line\n" for line in lines)) * " return 1\nend", "f(Vector{Shape}, Counter, Vector{Int}, Int)")
        errors(found...) = (; errors = collect(found), warnings = [])
        unknown = "count_shape!(shapes[1], counter)"
        # A declaration counts where the compiler can not say what a method changes.
        @testset "declares($declaration)" for declaration in ("reads_only", "writes, counter", "writes, counter, shapes", "writes, Counter.total, Counter.count")
            @test find_messages([declaration], [unknown]) == NO_MESSAGES
        end
        # The form of the two words.
        form = "`writes` names an argument, or a field of a struct, as in `declares(writes, counter, Shape.size)`"
        @testset "declares($declaration)" for (declaration, message) in [
                ("writes", "`writes` names what the method can change, as in `declares(writes, counter)`"),
                ("reads_only, counter", "`reads_only` takes no value"),
                ("writes, place = counter", "a value of `writes` has no name"),
                ("writes, limit", "the argument limit holds no value that can change"),
                ("writes, missing_name", "there is no variable or constant missing_name"),
                ("writes, counter.total", form),
                ("writes, 1 + 2", form),
                ("writes, Int.total", form),
                ("writes, Box.size", "Box is no `mutable struct`, so its fields can not change"),
                ("writes, Counter.missing_field", "Counter has no field missing_field")]
            @test find_messages([declaration], [unknown]) == errors((2, message))
        end
        @test find_messages(["reads_only", "writes, counter"], [unknown]) == errors((3, "the method declares the fact of `writes` in a `declares` before this one"))
        # A step that the compiler knows, and that changes what the declaration does not have, is an error at this step.
        reads = ", and the method declares `reads_only`"
        other = ", and the `writes` of the method does not have it"
        methods = "function set_total!(counter::Counter)\n counter.total = 0\nend\nfunction set_count!(counter::Counter)\n counter.count = 0\nend\n" *
                  "function add_zero!(values::Vector{Int})\n push!(values, 0)\nend\nfunction clean()\n GC.gc()\nend\n"
        @testset "declares($declaration), $line" for (declaration, line, message) in [
                ("reads_only", "counter.total = 1", "this assignment changes counter" * reads),
                ("reads_only", "push!(values, 1)", "`push!` changes values" * reads),
                ("reads_only", "add_zero!(values)", "add_zero!(Vector{Int}) can change values" * reads),
                ("reads_only", "invoke(add_zero!, Tuple{Vector{Int}}, values)", "add_zero!(Vector{Int}) can change values" * reads),
                ("reads_only", "GC.gc()", "`GC.gc` changes the memory of the run" * reads),
                ("reads_only", "clean()", "clean() can change the memory of the run" * reads),
                ("writes, counter", "values[1] = 2", "this assignment changes values" * other),
                ("writes, counter", "add_zero!(values)", "add_zero!(Vector{Int}) can change values" * other),
                ("writes, counter", "objectid(values)", "`objectid` changes the memory of the run, and no `writes` can have it"),
                ("writes, counter", "clean()", "clean() can change the memory of the run, and no `writes` can have it"),
                ("writes, values", "counter.count = 1", "this assignment changes counter" * other),
                ("writes, Counter.total", "counter.count = 1", "this assignment changes counter" * other),
                ("writes, Counter.total", "set_count!(counter)", "set_count!(Counter) can change counter" * other),
                ("writes, Counter.total", "push!(values, 1)", "`push!` changes values" * other)]
            @test find_messages([declaration], [unknown, line]; methods) == errors((4, message))
        end
        # What the declaration has, and each value that the method made, can change.
        @testset "declares($declaration), $line" for (declaration, line) in [
                ("writes, counter", "counter.count = 1"), ("writes, counter", "set_total!(counter)"), ("writes, values", "push!(values, 1)"),
                ("writes, values", "add_zero!(values)"), ("writes, Counter.total", "counter.total = 1"), ("writes, Counter.total", "set_total!(counter)"),
                ("writes, Counter.total, values", "add_zero!(values)"), ("reads_only", "add_zero!(copy(values))"),
                ("reads_only", "invoke(add_zero!, Tuple{Vector{Int}}, copy(values))"), ("reads_only", "set_total!(Counter(1, 2))")]
            @test find_messages([declaration], [unknown, line]; methods) == NO_MESSAGES
        end
        # A method that declares is known to a caller that gives it values of exact types: the caller has its declared changes.
        declared = "function count_all!(shapes::Vector{Shape}, counter::Counter, values::Vector{Int})\n declares(writes, Counter.total, values)\n" *
                   " return count_shape!(shapes[1], counter)\nend\n"
        count_all = "count_all!(shapes, counter, values)"
        @test find_messages(["reads_only"], [unknown, count_all]; methods = declared) ==
              errors((4, "count_all!(Vector{Shape}, Counter, Vector{Int}) can change shapes and counter and values" * reads))
        @test find_messages(["writes, counter"], [unknown, count_all]; methods = declared) ==
              errors((4, "count_all!(Vector{Shape}, Counter, Vector{Int}) can change shapes and values" * other))
        @test find_messages(["writes, counter, values"], [unknown, count_all]; methods = declared) ==
              errors((4, "count_all!(Vector{Shape}, Counter, Vector{Int}) can change shapes" * other))
        @test find_messages(["writes, Counter.total, values"], [unknown, count_all]; methods = declared) == NO_MESSAGES
        # The compiler does not know what the changed objects of a method that declares hold after the call. So the changes that it finds for
        # the caller are more than those of the declaration of the caller, which counts, and the caller gets no warning.
        holder = replace(declared, "Counter.total, values" => "Counter.total, shapes")
        @test find_messages(["writes, Counter.total, shapes"], [count_all]; methods = holder) == NO_MESSAGES
        twice = "function count_twice!(shapes::Vector{Shape}, counter::Counter)\n declares(writes, shapes)\n count_shape!(shapes[1], counter)\nend\n"
        @test find_messages(["writes, shapes"], ["count_twice!(shapes, counter)", "count_twice!(shapes, counter)"]; methods = twice) == NO_MESSAGES
        # A declaration that the compiler does not need gets a warning, which blocks nothing.
        needed = "the compiler finds what the method changes, so this `declares` is not needed"
        # An array of numbers and a struct of numbers hold no other object, so the compiler finds no more than their change.
        @test find_messages(["writes, Counter.total, values"], [count_all]; methods = declared) == (; errors = [], warnings = [(2, needed)])
        numbers = replace(twice, "writes, shapes" => "writes, counter")
        @test find_messages(["writes, counter"], ["count_twice!(shapes, counter)", "count_twice!(shapes, counter)", "counter.total = 2"]; methods = numbers) ==
              (; errors = [], warnings = [(2, needed)])
        @test find_messages(["reads_only"], ["x = counter.total"]) == (; errors = [], warnings = [(2, needed)])
        @test find_messages(["writes, counter"], ["counter.total = 1"]) == (; errors = [], warnings = [(2, needed)])
        @test find_messages(["writes, Counter.total"], ["set_total!(counter)"]; methods) == (; errors = [], warnings = [(2, needed)])
        # A condition only reads, so it calls no method about which the compiler can not say this.
        get_total(declarations) = "function get_total(shapes::Vector{Shape}, counter::Counter)\n" * join((" declares($declaration)\n" for declaration in declarations)) *
                                  " return count_shape!(shapes[1], counter)\nend\n"
        condition = ["requires(get_total(shapes, counter) > 0)"]
        only_reads = "a `requires` only reads, "
        slot = "get_total(Vector{Shape}, Counter)"
        can_not_say = only_reads * "and the compiler can not say what $slot changes; the method can declare `reads_only`"
        # The two declarations say that the method only reads. The method is still not known to end, because its call selects its method when
        # the program runs, so a condition can not call it.
        @test find_messages(String[], condition; methods = get_total(["reads_only", "no_outside_effect"])) ==
              errors((2, "a `requires` ends, and the compiler can not say that $slot ends"))
        @test find_messages(String[], condition; methods = get_total(String[])) == errors((2, can_not_say))
        @test find_messages(String[], condition; methods = get_total(["no_outside_effect"])) == errors((2, can_not_say))
        @test find_messages(String[], condition; methods = get_total(["reads_only"])) ==
              errors((2, only_reads * "and the compiler can not say whether $slot has an effect outside of the program; the method can declare `no_outside_effect`"))
        @test find_messages(String[], condition; methods = get_total(["writes, counter", "no_outside_effect"])) == errors((2, only_reads * "and $slot declares `writes`"))
        # A `requires` can call a method that writes into a new page beside a text of an argument. No write changes the text.
        pages = """
            mutable struct Page
                title::String
            end
            function clear_first!(items::Vector{Any})
                first = items[1]
                if first isa Page
                    first.title = ""
                end
                return length(items)
            end
            function clear!(page::Page, title::String)
                items = Any[]
                push!(items, page)
                push!(items, title)
                return clear_first!(items)
            end
            """
        find_page_messages(call) = find_check_messages("$(pages)function f(page::Page, title::String)\n requires($call == 2)\n return 1\nend", "f(Page, String)")
        @test find_page_messages("clear!(Page(title), title)") == NO_MESSAGES
        @test find_page_messages("clear!(page, title)") == errors((2, only_reads * "clear!(Page, String) can change page"))
        # A call with a value of an open type selects its method when the program runs, so no declaration of a method says what the call changes.
        @test find_messages(String[], ["requires(describe(shapes[1]) > 0)"]) ==
              errors((2, only_reads * "and the call describe(Shape) selects its method when the program runs; test each value of an open type with `isa` first"))
        @test find_check_messages(SHAPES * "function f(shape::Shape)\n requires(shape isa Box && describe(shape) > 0)\n return 1\nend", "f(Shape)") == NO_MESSAGES
    end

    @testset "a method declares that it ends, with a measure for its cycle of calls" begin
        find_messages, none = find_check_messages, NO_MESSAGES
        errors(messages...) = (; errors = collect(messages), warnings = [])
        warnings(messages...) = (; errors = [], warnings = collect(messages))
        count_nodes(declaration) = "function count_nodes(depth::Int)::Int\n declares($declaration)\n if depth == 0\n  return 1\n end\n return 1 + count_nodes(depth - 1)\nend\n"
        takes = "`ends` takes a measure or a depth, as in `declares(ends, measure = count)` and `declares(ends, depth = 50)`"
        # The word takes one value, the measure, which gives an `Int`. A method declares the fact one time.
        @test find_messages(count_nodes("ends, measure = depth"), "count_nodes(Int)") == none
        @test find_messages(count_nodes("ends"), "count_nodes(Int)") == errors((2, takes))
        @test find_messages(count_nodes("ends, limit = depth"), "count_nodes(Int)") == errors((2, takes))
        @test find_messages(count_nodes("ends, depth"), "count_nodes(Int)") == errors((2, takes))
        @test find_messages(count_nodes("ends, measure = depth, limit = depth"), "count_nodes(Int)") == errors((2, takes))
        @test find_messages(count_nodes("ends, measure = depth > 0"), "count_nodes(Int)") == errors((2, "the measure needs Int, the value gives Bool"))
        @test find_messages(count_nodes("ends, measure = depth)\n declares(ends, measure = depth + 1"), "count_nodes(Int)") ==
              errors((3, "the method declares the fact of `ends` in a `declares` before this one"))
        # The measure follows the rule of a condition: it only reads, and each method that it calls ends.
        count_down = "function count_down(count::Int)\n while count > 0\n  count = count - 1\n end\n return count\nend\n"
        @test find_messages(count_down * count_nodes("ends, measure = count_down(depth)"), "count_nodes(Int)") ==
              errors((2, "a measure ends, and the compiler can not say that count_down(Int) ends"))
        walk(declaration) = "function walk(values::Vector{Int})::Int\n declares($declaration)\n if length(values) == 0\n  return 0\n end\n pop!(values)\n return walk(values)\nend\n"
        @test find_messages(walk("ends, measure = length(values)"), "walk(Vector{Int})") == none
        @test find_messages(walk("ends, measure = pop!(values)"), "walk(Vector{Int})") == errors((2, "a measure only reads, `pop!` changes values"))
        # The run computes the measure before it compares it, so the measure calls no method of the cycle of calls of its method.
        @test find_messages(count_nodes("ends, measure = count_nodes(depth)"), "count_nodes(Int)") ==
              errors((2, "a measure can not call count_nodes(Int), which is in the cycle of calls of the method"))
        # The compiler finds that a method in no cycle of calls ends, or it can not say for a cause that a measure does not change.
        needed = "the method is in no cycle of calls, so this `declares` is not needed"
        @test find_messages("function f(a::Int)\n declares(ends, measure = a)\n return a\nend", "f(Int)") == warnings((2, needed))
        @test find_messages("function f(a::Int)\n declares(ends, measure = a)\n while a > 0\n  a = a - 1\n end\n return a\nend", "f(Int)") == warnings((2, needed))
        # The measures count when the methods that declare one cut each cycle of calls. `first` calls `second` and `third`, and each of them
        # calls `first`. A measure of `first` cuts both cycles, and a measure of `second` leaves the cycle through `third`.
        ring(first, second) = "function first(a::Int)::Int\n$first if a == 0\n  return 0\n end\n return second(a - 1) + third(a - 1)\nend\n" *
                              "function second(a::Int)::Int\n$second return first(a)\nend\nfunction third(a::Int)::Int\n return first(a)\nend\n" *
                              "function use(a::Int)\n requires(third(a) == 0)\n return a\nend\n"
        measure = " declares(ends, measure = a)\n"
        @test find_check_errors(ring(measure, "")) == Dict()
        @test find_messages(ring(measure, ""), "first(Int)") == none
        @test find_messages(ring("", measure), "second(Int)") ==
              warnings((2, "the measure does not show that the method ends: first(Int) is in a cycle of calls without a measure or a depth"))
        @test find_messages(ring("", measure), "use(Int)") == errors((2, "a `requires` ends, and the compiler can not say that third(Int) ends"))
        @test find_messages(ring(measure, measure), "second(Int)") == none
        # A call in a condition is a call of the method. So `check` and `is_valid` call each other, and a measure of one of them cuts the cycle.
        through(check, valid) = "function check(a::Int)::Bool\n requires(is_valid(a))\n$check return true\nend\n" *
                                "function is_valid(a::Int)::Bool\n$valid if a == 0\n  return true\n end\n return check(a - 1)\nend\n"
        @test find_messages(through("", ""), "check(Int)") == errors((2, "a `requires` ends, and the compiler can not say that is_valid(Int) ends"))
        @test find_check_errors(through(measure, "")) == find_check_errors(through("", measure)) == Dict()
    end

    @testset "a method declares that it ends, with a depth for the calls of it inside each other" begin
        find_messages, none = find_check_messages, NO_MESSAGES
        errors(messages...) = (; errors = collect(messages), warnings = [])
        warnings(messages...) = (; errors = [], warnings = collect(messages))
        count_nodes(depth, before = "") = "function count_nodes(depth::Int)::Int\n declares(ends, depth = $depth)\n if depth == 0\n  return 1\n end\n return 1 + count_nodes(depth - 1)\nend\n$before"
        # The depth is a number from 1 to 1,000,000, which can have the name of a constant. No argument gives it, also not one with the name of the word.
        number = "the depth is a number from 1 to 1000000, or a constant with such a number"
        for depth in ("1", "50", "1000000")
            @test find_messages(count_nodes(depth), "count_nodes(Int)") == find_messages(count_nodes("MOST", "const MOST = $depth\n"), "count_nodes(Int)") == none
        end
        for depth in ("0", "-1", "1000001")
            @test find_messages(count_nodes(depth), "count_nodes(Int)") == find_messages(count_nodes("MOST", "const MOST = $depth\n"), "count_nodes(Int)") ==
                  errors((2, number))
        end
        @test find_messages(count_nodes("depth"), "count_nodes(Int)") == find_messages(count_nodes("2 + 3"), "count_nodes(Int)") == errors((2, number))
        @test find_messages(count_nodes("true"), "count_nodes(Int)") == errors((2, "the depth needs Int, the value gives Bool"))
        @test find_messages(count_nodes("MOST", "const MOST = 1.5\n"), "count_nodes(Int)") == errors((2, "the depth needs Int, the value gives Float64"))
        takes = "`ends` takes a measure or a depth, as in `declares(ends, measure = count)` and `declares(ends, depth = 50)`"
        @test find_messages(count_nodes("50, measure = depth"), "count_nodes(Int)") == errors((2, takes))
        @test find_messages(count_nodes("50)\n declares(ends, measure = depth"), "count_nodes(Int)") ==
              errors((3, "the method declares the fact of `ends` in a `declares` before this one"))
        @test find_messages("function f(a::Int)\n declares(ends, depth = 5)\n return a\nend", "f(Int)") ==
              warnings((2, "the method is in no cycle of calls, so this `declares` is not needed"))
        # The depths count as the measures: a method with one of the two cuts a cycle of calls, and a condition can call the methods of the cycle.
        ring(first, second) = "function first(a::Int)::Int\n$first if a == 0\n  return 0\n end\n return second(a - 1) + third(a - 1)\nend\n" *
                              "function second(a::Int)::Int\n$second return first(a)\nend\nfunction third(a::Int)::Int\n return first(a)\nend\n" *
                              "function use(a::Int)\n requires(third(a) == 0)\n return a\nend\n"
        limited, measured = " declares(ends, depth = 9)\n", " declares(ends, measure = a)\n"
        @test find_check_errors(ring(limited, "")) == find_check_errors(ring(limited, measured)) == Dict()
        @test find_messages(ring(limited, ""), "first(Int)") == find_messages(ring(limited, measured), "second(Int)") == none
        @test find_messages(ring("", limited), "second(Int)") ==
              warnings((2, "the depth does not show that the method ends: first(Int) is in a cycle of calls without a measure or a depth"))
        @test find_messages(ring("", limited), "use(Int)") == errors((2, "a `requires` ends, and the compiler can not say that third(Int) ends"))
        # The depth is a promise, so a method that keeps `ends` can not rest on it.
        @test find_messages(replace(ring(limited, ""), "third(a::Int)::Int\n" => "third(a::Int)::Int\n keeps(ends)\n"), "third(Int)") ==
              errors((3, "`third(Int)` keeps `ends`, and this call ends only by the declarations of the cycle of calls, which are a promise"))
    end

    @testset "a `while` declares that it ends, with a measure that reads the variables" begin
        errors(messages...) = (; errors = collect(messages), warnings = [])
        search(declaration) = "function search(values::Vector{Int}, value::Int)\n low = 1\n high = length(values)\n while low < high\n  declares($declaration)\n" *
                              "  middle = div(low + high, 2)\n  if values[middle] < value\n   low = middle + 1\n  else\n   high = middle\n  end\n end\n return low\nend\n"
        find_messages(declaration, others = "") = find_check_messages(others * search(declaration), "search(Vector{Int}, Int)")
        takes = "a `while` declares only `ends` with a measure, as in `declares(ends, measure = count)`"
        @test find_messages("ends, measure = high - low") == NO_MESSAGES
        for declaration in ("ends", "ends, high - low", "ends, limit = high", "ends, depth = 5", "ends, measure = low, limit = high", "no_outside_effect", "writes, values", "bound, measure = low")
            @test find_messages(declaration) == errors((5, takes))
        end
        @test find_messages("ends, measure = low < high") == errors((5, "the measure needs Int, the value gives Bool"))
        # The measure follows the rule of a condition, and an error names the variables.
        @test find_messages("ends, measure = pop!(values)") == errors((5, "a measure only reads, `pop!` changes values"))
        @test find_messages("ends, measure = pause(high)", "function pause(count::Int)\n while count > 0\n  count = count - 1\n end\n return count\nend\n") ==
              errors((5, "a measure ends, and the compiler can not say that pause(Int) ends"))
        @test find_check_messages("function take(count::Int)\n items = [count]\n while length(items) > 0\n  declares(ends, measure = pop!(items))\n end\n return 0\nend", "take(Int)") ==
              errors((4, "a measure only reads, `pop!` changes items"))
        # A condition can call a method with such a loop. A `declares` of the method stays apart from that of its loop.
        @test find_check_errors(search("ends, measure = high - low") * "function use(values::Vector{Int})\n requires(search(values, 1) > 0)\n return 1\nend") == Dict()
        both = "function walk(count::Int)::Int\n declares(ends, measure = count)\n while count > 5\n  declares(ends, measure = count)\n  count = count - 1\n end\n" *
               " if count == 0\n  return 0\n end\n return walk(count - 1)\nend"
        @test find_check_messages(both, "walk(Int)") == NO_MESSAGES
        # The check of a method also gives the errors of the loops in its closures, whose measures read the arguments of the closure and the shared variables.
        take(measure) = "function take(values::Vector{Int})\n count = 1\n empty = (items::Vector{Int}) -> begin\n  while length(items) > 0\n" *
                        "   declares(ends, measure = $measure)\n   count = count + pop!(items)\n  end\n  return () -> begin\n   while count > 0\n" *
                        "    declares(ends, measure = $(replace(measure, "items" => "values")))\n    count = count - 1\n   end\n  end\n end\n empty(values)\n return count\nend\n" *
                        "function pause(count::Int)\n while count > 0\n  count = count - 1\n end\n return count\nend"
        for measure in ("count", "length(items)", "length(items) + count")
            @test find_check_messages(take(measure), "take(Vector{Int})") == NO_MESSAGES
        end
        @test find_check_messages(take("pop!(items)"), "take(Vector{Int})") ==
              errors((5, "a measure only reads, `pop!` changes items"), (10, "a measure only reads, `pop!` changes values"))
        @test find_check_messages(take("pause(count)"), "take(Vector{Int})") == errors((5, "a measure ends, and the compiler can not say that pause(Int) ends"),
                                                                                       (10, "a measure ends, and the compiler can not say that pause(Int) ends"))
        @test find_check_messages(take("count > 0"), "take(Vector{Int})") == errors((5, "the measure needs Int, the value gives Bool"),
                                                                                     (10, "the measure needs Int, the value gives Bool"))
    end

    @testset "a condition only reads" begin
        values, lists = "values::Vector{Int}", "lists::Vector{Vector{Int}}"
        add_zero = "function add_zero!(values::Vector{Int})\n push!(values, 0)\n return true\nend\n"
        first_part = "function first_part(lists::Vector{Vector{Int}})\n return lists[1]\nend\n"
        wrap = "function wrap(values::Vector{Int})\n return [values]\nend\n"
        libc = "const LIBC = \"libc.so.6\"\n"
        # Two methods that call each other: the second one changes the argument that the first one gives it.
        cycle = "function walk!(values::Vector{Int}, count::Int)::Bool\n if count == 0\n  return true\n end\n return step!(values, count - 1)\nend\n" *
                "function step!(values::Vector{Int}, count::Int)::Bool\n if count == 1\n  push!(values, count)\n end\n return walk!(values, count)\nend\n"
        many = join(("a$index::Vector{Int}" for index in 1:33), ", ")
        touch_last = "function touch_last!($many)\n push!(a33, 0)\n return true\nend\n"
        touch_last_slot = "touch_last!(" * join(fill("Vector{Int}", 33), ", ") * ")"
        "The messages of the errors of `f`, which has some arguments and one condition, and can call some methods that have no error."
        function find_condition_errors(methods, arguments, condition)
            errors = find_check_errors(methods * "function f($arguments)\n $condition\n return 1\nend")
            @test all(startswith("f("), keys(errors))
            return [message for (_, found) in errors for (_, message) in found]
        end
        reads(message) = "a `requires` only reads, " * message
        # Each form of a write or of an effect in the language, in the condition itself or in a method that it calls.
        @testset "$condition" for (methods, arguments, condition, messages) in [
                ("", values, "requires(pop!(values) > 0)", [reads("`pop!` changes values")]),
                (libc, values, "requires(ccall((:abs, LIBC), Int32, (Int32,), Int32(1)) > Int32(0))", [reads("`ccall` has an effect outside of the program")]),
                ("", values, "requires(objectid(values) != UInt64(0))", [reads("`objectid` changes the memory of the run")]),
                (add_zero, values, "requires(add_zero!(values))", [reads("add_zero!(Vector{Int}) can change values")]),
                ("function set_first!(values::Vector{Int})\n values[1] = 0\n return true\nend\n", values, "requires(set_first!(values))",
                 [reads("set_first!(Vector{Int}) can change values")]),
                ("mutable struct Counter\n count::Int\nend\nfunction touch!(counter::Counter)\n counter.count = 1\n return true\nend\n", "counter::Counter",
                 "requires(touch!(counter))", [reads("touch!(Counter) can change counter")]),
                ("function clean()\n GC.gc()\n return true\nend\n", values, "requires(clean())", [reads("clean() can change the memory of the run")]),
                ("function pin(values::Vector{Int})\n fix_address!(values)\n return true\nend\n", values, "requires(pin(values))",
                 [reads("pin(Vector{Int}) can change the memory of the run")]),
                ("function unpin(values::Vector{Int})\n free_address!(values)\n return true\nend\n", values, "requires(unpin(values))",
                 [reads("unpin(Vector{Int}) can change the memory of the run")]),
                (libc * "function has_text(text::String)\n return ccall((:strlen, LIBC), Int, (Ptr{UInt8},), text) > 0\nend\n", "text::String",
                 "requires(has_text(text))", [reads("has_text(String) can have an effect outside of the program")]),
                # A C function that the program declares pure changes nothing.
                (libc * "const LIBC_strlen_is_pure = true\nfunction has_text(text::String)\n return ccall((:strlen, LIBC), Int, (Ptr{UInt8},), text) > 0\nend\n",
                 "text::String", "requires(has_text(text))", []),
                ("function stamp(values::Vector{Int})\n return objectid(values) != UInt64(0)\nend\n", values, "requires(stamp(values))",
                 [reads("stamp(Vector{Int}) can change the memory of the run")]),
                # A method that changes an argument and the memory of the run, and one that also has an effect outside: the writes come first.
                ("function pin_new!(values::Vector{Int})\n push!(values, 0)\n fix_address!(values)\n return true\nend\n", values, "requires(pin_new!(values))",
                 [reads("pin_new!(Vector{Int}) can change values and the memory of the run")]),
                (libc * "function clean_all()\n GC.gc()\n return ccall((:getppid, LIBC), Int32, ()) > Int32(0)\nend\n", values, "requires(clean_all())",
                 [reads("clean_all() can change the memory of the run")]),
                # A write of a part: the variable of a `for`, a part that a result gives, and a new array that holds an argument.
                ("function zero_all!(lists::Vector{Vector{Int}})\n for list in lists\n  push!(list, 0)\n end\n return true\nend\n", lists,
                 "requires(zero_all!(lists))", [reads("zero_all!(Vector{Vector{Int}}) can change lists")]),
                (add_zero * first_part, lists, "requires(add_zero!(first_part(lists)))", [reads("add_zero!(Vector{Int}) can change lists")]),
                (add_zero * wrap, values, "requires(add_zero!(wrap(values)[1]))", [reads("add_zero!(Vector{Int}) can change values")]),
                (cycle, values, "requires(walk!(values, 3))", [reads("walk!(Vector{Int}, Int) can change values")]),
                (touch_last, values, "requires(touch_last!($(join([fill("Int[]", 32); "values"], ", "))))", [reads("$touch_last_slot can change values")]),
                # A write of a value that the condition or a method that it calls made.
                (add_zero, values, "requires(add_zero!(copy(values)))", []),
                (add_zero, values, "requires(add_zero!(Int[]))", []),
                (wrap * "function add_list!(lists::Vector{Vector{Int}})\n push!(lists, Int[])\n return true\nend\n", values,
                 "requires(add_list!(wrap(values)))", []),
                ("function make_list(count::Int)\n list = Int[]\n for index in 1:count\n  push!(list, index)\n end\n return list\nend\n", "count::Int",
                 "requires(length(make_list(count)) == count)", []),
                # Two methods that call each other and only read are not known to end. A measure of one of them makes both end.
                (replace(cycle, " push!(values, count)\n" => " count = count + 0\n"), values, "requires(walk!(values, 3))",
                 ["a `requires` ends, and the compiler can not say that walk!(Vector{Int}, Int) ends"]),
                (replace(cycle, " push!(values, count)\n" => " count = count + 0\n", "::Bool\n if count == 0" => "::Bool\n declares(ends, measure = count)\n if count == 0"),
                 values, "requires(walk!(values, 3))", []),
                (touch_last, values, "requires(touch_last!($(join(["values"; fill("Int[]", 32)], ", "))))", [])]
            @test find_condition_errors(methods, arguments, condition) == messages
        end
        @test find_check_errors(add_zero * "function f(values::Vector{Int})\n provides(result -> add_zero!(result))\n return copy(values)\nend") ==
              Dict("f(Vector{Int})" => [(2, "a `provides` only reads, add_zero!(Vector{Int}) can change result")])
        # A condition with an error of its own gets no error of this rule, and a method with an error blocks the method whose condition calls it.
        @test find_check_errors("function f(values::Vector{Int})\n requires(pop!(values))\n return 1\nend") ==
              Dict("f(Vector{Int})" => [(2, "`requires` needs Bool, pop! gives Int")])
        @test find_check_errors("function broken!(values::Vector{Int})\n push!(values, \"a\")\n return true\nend\n" *
                                "function f(values::Vector{Int})\n requires(broken!(values))\n return 1\nend") ==
              Dict("broken!(Vector{Int})" => [(2, "this array needs Int, the value gives String")], "f(Vector{Int})" => "broken!(Vector{Int})")
        # An error in the arguments of a method is its only error, because the names of its condition have no types.
        @test find_check_errors("function f(count::Int, other::MissingType)\n requires(count > pop!(other))\n return 1\nend") ==
              Dict("f(Int, MissingType)" => [(1, "there is no type MissingType")])
        typed = "function f(list::Vector{T}, other::S) where {T, S<:Vector{T}}\n requires(list[1] isa T)\n return 1\nend"
        @test find_check_errors(typed) == Dict()
        refused = replace(typed, "S<:Vector{T}" => "S<:MissingType{T}")
        @test [line for (_, errors) in find_check_errors(refused) for (line, _) in errors] == [1]
        # The call of a method with an error has no type, in each form of the language around it.
        for value in ("broken(x)[1]", "broken(x)[end]", "broken(x)[1, 2]", "[broken(x)][end]", "Int[broken(x), 2][1]", "Vector{Int}[broken(x)][1][1]", "length(Vector{Int}(undef, broken(x)))",
                      "x[broken(x)]", "x[broken(x)[end] - 1]", "Int(broken(x))", "(broken(x), 1)[1]", "copy(broken(x))[1]", "round(Int, broken(x))", "broken(x) ^ 2", "broken(x).size",
                      "ncodeunits(string(broken(x), 1))", "getfield(broken(x), :size)", "Float64[broken(x), 1][1]", "[1.5, broken(x)][1]", "x[1] + broken(x)", "1.5 * broken(x)")
            errors = find_check_errors("function broken(x::Vector{Int})\n return missing_function(x)\nend\nfunction f(x::Vector{Int})\n requires($value == 1)\n return 1\nend")
            @test (value, errors) == (value, Dict("broken(Vector{Int})" => [(2, "there is no function or struct missing_function")], "f(Vector{Int})" => "broken(Vector{Int})"))
        end
        # A condition can reach its own method. The rule reads the facts after the check of the bodies, so the method needs no written result type for it.
        through_condition = "function a(values::Vector{Int})::Bool\n push!(values, 0)\n return b(values) > 0\nend\n" *
                            "function b(values::Vector{Int})\n requires(a(values))\n return 1\nend\n"
        @test find_check_errors(through_condition) == Dict("b(Vector{Int})" => [(2, "a `requires` only reads, a(Vector{Int}) can change values")])
        @test find_check_errors(replace(through_condition, "function b(values::Vector{Int})\n" => "function b(values::Vector{Int})::Int\n")) ==
              Dict("b(Vector{Int})" => [(2, "a `requires` only reads, a(Vector{Int}) can change values")])
        # The types of the two bodies wait for each other only when no one of the two methods has a written result type.
        @test find_check_errors(replace(through_condition, "::Bool" => "")) ==
              Dict("a(Vector{Int})" => [(3, "a(Vector{Int}) calls itself through b(Vector{Int}), and none of them has a written result type")],
                   "b(Vector{Int})" => [(2, "b(Vector{Int}) calls itself through a(Vector{Int}), and none of them has a written result type")])
    end

    @testset "the condition of a struct names a struct and gives a Bool" begin
        list = "mutable struct List\n items::Vector{Int}\n count::Int\nend\n"
        for condition in ("list.count <= length(list.items)", "is_full(list.count, list.items)", "true")
            @test find_check_errors(list * "function is_full(count::Int, items::Vector{Int})\n return count == length(items)\nend\nmaintains(List, list -> $condition)") == Dict()
        end
        for (condition, message) in ("list.count + 1" => "`maintains` needs Bool, the value gives Int", "list.size > 1" => "List has no field size", "list > 1" => "there is no method isless(Int, List)",
                                     "count > 1" => "there is no variable or constant count", "is_full(list)" => "there is no function or struct is_full")
            errors = find_check_errors(list * "maintains(List, list -> $condition)")
            @test collect(keys(errors)) == ["maintains(List)"] && startswith(only(errors["maintains(List)"])[2], message) && only(errors["maintains(List)"])[1] == 1
        end
        # A name that is no struct. A struct with an error blocks its condition.
        for (start, name, errors) in (("", "Missing", Dict("maintains(Missing)" => [(1, "there is no type Missing")])),
                                      ("abstract type Shape end\n", "Shape", Dict("maintains(Shape)" => [(1, "a `maintains` names a struct, Shape is an abstract type")])),
                                      ("struct Box\n size::Gone\nend\n", "Box", Dict("Box" => [(2, "there is no type Gone")], "maintains(Box)" => "Box")))
            @test find_check_errors(start * "maintains($name, value -> value.size > 0)") == errors
        end
        @test find_check_errors("struct Box{T}\n size::T\nend\nmaintains(Box, box -> true)") ==
              Dict("maintains(Box)" => [(1, "a `maintains` of a struct with type parameters is not in the language yet")])
        # Two structs, where one holds the other one: each value has its own condition.
        shelf = list * "struct Shelf\n list::List\n limit::Int\nend\nmaintains(List, list -> 0 <= list.count)\nmaintains(Shelf, shelf -> 0 < shelf.limit)"
        @test find_check_errors(shelf) == Dict()
        # A condition always gives a `Bool`. So a method with a step that can break the condition has its own check, also when the condition has an error.
        users = "function add!(list::List)\n push!(list.items, 1)\nend\nfunction make_list()\n return List(Int[], 0)\nend\n"
        @test collect(keys(find_check_errors(list * users * "maintains(List, list -> list.count + length(list.items))"))) == ["maintains(List)"]
        # A condition that makes a value of its struct would run again for this value, and never end.
        circle = "struct Range\n low::Int\n high::Int\nend\nfunction is_ordered(low::Int, high::Int)\n return Range(low, high).low <= high\nend\n"
        @test find_check_errors(circle * "maintains(Range, range -> is_ordered(range.low, range.high))") ==
              Dict("maintains(Range)" => [(1, "a `maintains` ends, and the compiler can not say that is_ordered(Int, Int) ends")])
        # A method that the condition calls can give an array of a value to a method that only reads.
        tree = "struct Tree\n trees::Vector{Tree}\n items::Vector{Int}\nend\nfunction has_items(items::Vector{Int})\n return length(items) > 0\nend\n" *
               "function are_good(trees::Vector{Tree})\n for tree in trees\n  has_items(tree.items) || return false\n end\n return true\nend\n"
        @test find_check_errors(tree * "maintains(Tree, tree -> has_items(tree.items) && are_good(tree.trees))") == Dict()
    end

    @testset "the condition of a struct reads only the value" begin
        program = """
            mutable struct Owner
                is_open::Bool
                items::Vector{Int}
            end
            struct Range
                low::Int
                items::Vector{Int}
            end
            struct Tree
                trees::Vector{Tree}
            end
            struct Marked
                trees::Vector{Marked}
                owner::Owner
            end
            mutable struct List
                items::Vector{Int}
                count::Int
                name::String
                owner::Owner
                owners::Vector{Owner}
                range::Range
                ranges::Vector{Range}
                rows::Vector{Vector{Int}}
                pair::Tuple{Int,Vector{Int}}
                tree::Tree
                marked::Marked
                any
            end
            const DEPTH = ScopedValue(1)
            function is_good(list::List)
                return true
            end
            function is_full(items::Vector{Int}, count::Int)
                return length(items) == count
            end
            function are_open(owners::Vector{Owner})
                return true
            end
            function is_low(range::Range)
                return range.low == 1
            end
            function is_leaf(tree::Tree)
                return length(tree.trees) == 0
            end
            function is_marked(marked::Marked)
                return true
            end
            function make_owner(items::Vector{Int})
                return Owner(true, items)
            end
            function clear!(items::Vector{Int})
                pop!(items)
                return true
            end
            function read_depth()
                return DEPTH[]
            end
            abstract type Shape end
            struct Box <: Shape
                width::Int
            end
            struct Line <: Shape
                length::Int
            end
            function make_shape(count::Int)::Shape
                count > 9 && return Box(count)
                return Line(count)
            end
            function compute_size(box::Box)
                return box.width
            end
            function compute_size(line::Line)
                return line.length
            end
            function find_size(count::Int)
                return compute_size(make_shape(count))::Int
            end
            function find_last(items::Vector{Int})
                count = 0
                while count < length(items)
                    count = count + 1
                end
                return count
            end
            """
        # The value holds its fields and its arrays, with the arrays and the structs that can not change in them. A call can give a new object. Another object
        # can stand where nothing reads it.
        for condition in ("list.count <= length(list.items) && list.items[1] > 0", "is_full(list.items, list.count)", "ncodeunits(list.name) > 0", "list.range.low > list.range.items[1]", "is_low(list.range)",
                          "list.ranges[1].low > length(list.ranges[1].items)", "is_low(list.ranges[1])", "list.rows[1][1] > length(list.rows[1])", "copy(list.rows)[1][1] > 0", "is_full(list.rows[1], 1)",
                          "list.pair[1] == length(list.pair[2])", "is_leaf(list.tree.trees[1])", "is_full([1, 2], 2)", "make_owner(list.items).is_open",
                          "list.owner === list.owners[1]", "list.any isa Int && length(list.owners) > 0", "typeof(list.any) === Int")
            @test find_check_errors(program * "maintains(List, list -> $condition)") == Dict()
        end
        other(user) = "a `maintains` reads only the fields and the arrays of list, and $user a value of the type Owner, which can change without list"
        itself(user) = "a `maintains` reads only the fields and the arrays of list, and list itself can not go to $user"
        for (condition, message) in (
                "list.owner.is_open" => other("this reads"), "list.owners[1].is_open" => other("this reads"), "copy(list.owners)[1].is_open" => other("this reads"), "(list.any::Owner).is_open" => other("this reads"),
                "is_full(list.owner.items, 1)" => other("this reads"), "list.marked.trees[1].owner.is_open" => other("this reads"),
                "are_open(list.owners)" => other("are_open(Vector{Owner}) can read"), "is_marked(list.marked)" => other("is_marked(Marked) can read"),
                "Marked(Marked[], list.owner) isa Marked" => other("a new value can hold"), "[list.owner][1].is_open" => other("a new value can hold"),
                "is_good(list)" => itself("is_good(List)"), "invoke(is_good, Tuple{List}, list)" => itself("is_good(List)"), "(list, 1)[2] > 0" => itself("a new value"),
                "clear!(list.items)" => "a `maintains` only reads, clear!(Vector{Int}) can change list", "pop!(list.items) > 0" => "a `maintains` only reads, `pop!` changes list",
                "objectid(list) > UInt64(0)" => "a `maintains` only reads, `objectid` changes the memory of the run",
                "find_last(list.items) > 0" => "a `maintains` ends, and the compiler can not say that find_last(Vector{Int}) ends",
                "find_size(list.count) > 0" => "a `maintains` only reads, and the compiler can not say what find_size(Int) changes; the method can declare `reads_only`",
                "DEPTH[] > 0" => "a `maintains` gives the same result each time, and `DEPTH[]` can give another result each time",
                "read_depth() > 0" => "a `maintains` gives the same result each time, and read_depth() can give another result each time")
            @test find_check_errors(program * "maintains(List, list -> $condition)") == Dict("maintains(List)" => [(1, message)])
        end
    end

    @testset "a field of an exception that the language does not have gives an error" begin
        read_field(type, field) = "function f(x::Any)\n x isa $type || return 0\n y = x.$field\n return 1\nend"
        tuple = "is not in the language yet, because it is a tuple: step 4 of plan/pending/a-call-selects-its-method-when-the-program-runs.md gives it"
        value = "is not in the language yet: step 4 of plan/pending/a-call-selects-its-method-when-the-program-runs.md gives it together with `args`"
        for (type, field, reason) in [("BoundsError", "i", tuple), ("InexactError", "args", tuple), ("MethodError", "args", tuple), ("MethodError", "f", value),
                                      ("MethodError", "world", value)]
            @test find_check_errors(read_field(type, field)) == Dict("f(Any)" => [(3, "the field $field of $type $reason")])
        end
        for (type, field) in ["BoundsError" => "a", "InexactError" => "func", "StringIndexError" => "index", "DomainError" => "val", "DomainError" => "msg",
                              "ArgumentError" => "msg", "UndefKeywordError" => "var", "ConditionError" => "kind", "ConditionError" => "value"]
            @test isempty(find_check_errors(read_field(type, field)))
        end
        condition = "is not for a program: it names the broken condition for the reason of the run"
        @test find_check_errors(read_field("ConditionError", "condition")) == Dict("f(Any)" => [(3, "the field condition of ConditionError $condition")])
        @test find_check_errors("function f()\n throw(ConditionError(:requires, 1))\nend") ==
              Dict("f()" => [(2, "ConditionError takes no values yet: the field condition $condition")])
        @test find_check_errors("function f()\n try\n  error(\"a\")\n catch\n  calls = catch_backtrace()\n  return calls.calls\n end\nend") ==
              Dict("f()" => [(6, "the field calls of Base.Backtrace is not for a program: it names the calls by numbers of the store")])
        for (call, field, reason) in [("BoundsError([1], 2)", "i", tuple), ("InexactError(:Int8, 300)", "args", tuple), ("MethodError(1, 2)", "f", value)]
            type = first(split(call, '('))
            @test find_check_errors("function f()\n throw($call)\nend") == Dict("f()" => [(2, "$type takes no values yet: the field $field $reason")])
        end
    end

    @testset "a variable has one type" begin
        @test find_check_errors("function f()\n x = 1\n x = true\n return x\nend") == Dict("f()" => [(3, "x is Int, the value gives Bool")])
        @test find_check_errors("function f(x::Int)\n x = x < 1\n return x\nend") == Dict("f(Int)" => [(2, "x is Int, the value gives Bool")])
        @test find_check_errors("function f()\n v = [1]\n v = [true]\nend") == Dict("f()" => [(3, "v is Vector{Int}, the value gives Vector{Bool}")])
        # A variable that the function assigns outside its loops belongs to the function, also where a loop assigns it first, as in Julia.
        @test find_check_errors("function f()\n for i in 1:2\n x = i\n end\n x = true\n return x\nend") == Dict("f()" => [(5, "x is Int, the value gives Bool")])
        # A variable that only a loop assigns is a variable of this loop, and the variable of a `for` is a new one.
        @test isempty(find_check_errors("function f()\n for i in 1:2\n x = i\n end\n for i in 1:2\n x = true\n end\n y = false\n for y in [\"a\"]\n z = y\n end\n return y\nend"))
        # A loop in a loop uses the variable of the loop around it.
        @test find_check_errors("function f()\n for a in 1:2\n for b in 1:2\n y = b\n end\n y = true\n end\nend") == Dict("f()" => [(6, "y is Int, the value gives Bool")])
        # Each block of a `try` is a scope too. A name that only two of them assign is a variable of each one.
        @test isempty(find_check_errors("function f()\n try\n x = 1\n catch\n x = true\n finally\n x = \"a\"\n end\nend"))
        @test find_check_errors("function f()\n try\n x = 1\n catch\n end\n x = true\n return x\nend") == Dict("f()" => [(6, "x is Int, the value gives Bool")])
        @test find_check_errors("function f()\n for i in 1:2\n try\n x = i\n finally\n end\n x = true\n end\nend") == Dict("f()" => [(7, "x is Int, the value gives Bool")])
        @test find_check_errors("function f()\n try\n for i in 1:2\n x = i\n end\n x = true\n finally\n end\nend") == Dict("f()" => [(6, "x is Int, the value gives Bool")])
        # An argument has the type of the signature until it gets a value of another type.
        @test isempty(find_check_errors("function f(x::Int)\n y = x + 1\n x = nothing\n return y\nend"))
        @test isempty(find_check_errors("function f(x::Int)\n y = x + 1\n try\n y = x + 2\n catch x\n end\n return y\nend"))
        # The variable of a `catch` belongs to its block, or to the scope around it that assigns its name.
        @test isempty(find_check_errors("function f()\n try\n x = 1\n catch y\n end\n try\n x = 2\n catch y\n z = y\n end\nend"))
        @test isempty(find_check_errors("function f()\n try\n x = 1\n catch y\n end\n y = 2\n return y\nend"))
        @test find_check_errors("function f(x::Bool)\n if x\n y = 1\n else\n y = x\n end\n return y\nend") == Dict("f(Bool)" => [(5, "y is Int, x gives Bool")])
    end

    @testset "a value has the type that is written" begin
        @test find_check_errors(STATE * "function f()\n return State(\"a\", 1)\nend") == Dict("f()" => [(2, "field position needs Int, the value gives String")])
        @test find_check_errors("function f()::Int\n return \"a\"\nend") == Dict("f()" => [(2, "the result of f() is Int, the value gives String")])
        @test find_check_errors("function f()\n return true + \"a\"\nend") == Dict("f()" => [(2, "`+` needs two numbers, it gets Bool and String")])
        # A number changes into the type of a field, of an element and of a written result, and an operation takes two kinds of numbers. A variable, an
        # argument and a keyword change nothing, and only a number changes.
        @test isempty(find_check_errors(STATE * "function f(x::Float64)::Int\n s = State(true, 'a')\n v = Int[1.0, 'a']\n v[UInt8(1)] = x\n push!(v, true)\n return x + s.speed\nend"))
        @test find_check_errors("function f(x::Union{Nothing,Float64})\n return 1\nend\nfunction g()\n return f(1)\nend") ==
              Dict("g()" => [(2, "there is no f(Int); f exists as f(Union{Nothing,Float64})")])
        @test find_check_errors("function f(; x::Float64)\n return x\nend\nfunction g()\n return f(; x = 1)\nend") ==
              Dict("g()" => [(2, "the keyword x of f() needs Float64, the call gives Int")])
        @test find_check_errors("struct Row\n x::Union{Int,Float64}\nend\nfunction f()\n return Row(Int32(1))\nend") ==
              Dict("f()" => [(2, "field x needs Union{Float64,Int}, Int32 gives Int32")])
        @test find_check_errors("struct Row\n x::Vector{Float64}\nend\nfunction f()\n return Row([1])\nend") ==
              Dict("f()" => [(2, "field x needs Vector{Float64}, the value gives Vector{Int}")])
        @test find_check_errors("function f(x::Int)\n if x\n return 1\n end\n return 2\nend") == Dict("f(Int)" => [(2, "`if` needs Bool, x gives Int")])
        @test find_check_errors(STATE * "function f()\n return State(1)\nend") == Dict("f()" => [(2, "State has 2 fields, it gets 1 values")])
        @test find_check_errors(STATE * "function f(x::State)\n return x.y + x.speed.z\nend") ==
              Dict("f(State)" => [(2, "State has no field y"), (2, "Int has no field z")])
        @test find_check_errors("function f(x::Bool)\n if x\n return 1\n end\n return x\nend") == Dict("f(Bool)" => [(5, "the result of f(Bool) is Int, x gives Bool")])
        for (statement, message) in (
                "v[1] = \"a\"" => "the element is Int, the value gives String", "y = Int[1, \"a\"]" => "this array needs Int, the value gives String", "y = Nobody[1]" => "there is no variable or constant Nobody",
                "y = v[1.0]" => "an index needs Int, the value gives Float64", "Int[1] = 2" => "Int is a type, so this is an array with its elements, and no place for a value", "y = v[true]" => "an index needs Int, the value gives Bool",
                "x[1] = 2" => "an index needs an array or a text, x gives Int", "push!(v, nothing)" => "this array needs Int, nothing gives Nothing",
                "w = [1, 2.5, 'a']" => "this array needs Float64, the value gives Char", "x = 2.5" => "x is Int, the value gives Float64", "for y in x\n end" => "`for` needs an array or a text, x gives Int",
                "for y in 1:true\n end" => "`for` needs Int, the value gives Bool", "while x\n end" => "`while` needs Bool, x gives Int",
                "y = x && true" => "`&&` needs Bool, x gives Int", "y = x + 'a' * 2" => "`*` needs two numbers, it gets Char and Int", "y = x & 1.5" => "`&` needs two whole numbers, it gets Int and Float64",
                "y = \"a\" < \"b\"" => "`<` needs two numbers, it gets String and String",
                "y = \"a\" << 1" => "`<<` needs two whole numbers, it gets String and Int", "y = x << 1.0" => "`<<` needs two whole numbers, it gets Int and Float64",
                "y = x ^ 0.5" => "`^` needs Int, the value gives Float64", "y = sqrt('a')" => "`sqrt` needs a number, the value gives Char",
                "y = Int(\"1\")" => "Int needs a number or a character, the value gives String", "y = String(copy(v))" => "String needs Vector{UInt8}, copy gives Vector{Int}",
                "error(1)" => "error needs String, the value gives Int", "y = codeunit(v, 1)" => "codeunit needs String, v gives Vector{Int}",
                "y = State(1, 2).x" => "State has no field x", "s.speed = 2" => "State is no `mutable struct`, so its fields can not change",
                "y = NOTHING" => "there is no variable or constant NOTHING", "y = A[]" => "there is no type A",
                "ccall((:strlen, NAME), Int, (Ptr{UInt8},), \"\")" => "there is no constant NAME with the name of a library",
                "ccall((:strlen, NUMBER), Int, (Ptr{UInt8},), \"\")" => "there is no constant NUMBER with the name of a library",
                "ccall((:abs, LIBC), Int32, (Int32,), x)" => "C needs Int32, x gives Int",
                "ccall((:strlen, LIBC), Int, (Ptr{UInt8},), [\"\"])" => "C needs Ptr{UInt8}, the value gives Vector{String}",
                "fix_address!(x)" => "fix_address! needs a text, an array or a struct that can change, x gives Int",
                "free_address!(s)" => "free_address! needs a text, an array or a struct that can change, s gives State",
                "GC.gc(x)" => "GC.gc needs Bool, x gives Int", "y = 'a' < 1" => "`<` needs two numbers, it gets Char and Int",
                "y = 'a' + 'b'" => "`+` needs two numbers, it gets Char and Char",
                "\"ab\"[1] = 'c'" => "the characters of a text can not change; make a new text",
                "y = Char(\"a\")" => "Char needs a number or a character, the value gives String",
                "y = :a < :b" => "`<` needs two numbers, it gets Symbol and Symbol",
                "y = sqrt(1.0, 2.0)" => "`sqrt` needs 1 value", "y = div(x)" => "`div` needs 2 values", "y = length(v, v)" => "`length` needs 1 value", "y = Int32(x, x)" => "`Int32` needs 1 value",
                "y = round(Int, 1.0, 1.0)" => "`round` needs 1 or 2 values, as in `round(x)` and `round(Int, x)`", "y = length(v; is_deep = true)" => "`length` takes a keyword only with a method of the program",
                "y = String(UInt8[])" => "write `String(copy(bytes))`, because `String(bytes)` empties the array in Julia", "y = Bool(x)" => "`Bool(x)` of a number is not in the language; write `x != 0`",
                "y = v[1, 2]" => "an array and a text have one index", "y = v[]" => "an array and a text have one index", "v[1, 2] = 3" => "an array and a text have one index",
                "y = push!(v, 1)" => "push! gives no value", "y = isless(\"a\", \"b\")" => "`isless` needs two numbers or two characters, it gets String and String",
                "y = isless(s)" => "`isless` needs 2 values",
                "y = s + s" => "`+` needs two numbers, it gets State and State", "y = s[1]" => "an index needs an array or a text, s gives State",
                "s[1] = 2" => "an index needs an array or a text, s gives State", "y = s[end]" => "an `end` in an index needs an array or a text, s gives State",
                "s[1, end - 1] = 2" => "an `end` in an index needs an array or a text, s gives State", "y = x[end]" => "an index needs an array or a text, x gives Int", "y = length(s)" => "length needs an array, s gives State",
                "y = s < s" => "there is no method isless(State, State) for the order of two values; write `Base.isless`", "y = [s] < [s]" => "`<` needs two numbers, it gets Vector{State} and Vector{State}",
                "y = Symbol(1)" => "Symbol needs String, the value gives Int", "y = Int(:a)" => "Int needs a number or a character, the value gives Symbol")
            text = STATE * "const NUMBER = 1\nconst LIBC = \"libc.so.6\"\nfunction f(v::Vector{Int}, x::Int, s::State)\n $statement\nend"
            @test find_check_errors(text) == Dict("f(Vector{Int}, Int, State)" => [(2, message)])
        end
    end

    @testset "an address comes only from C, and `===` of two types of addresses is always false" begin
        address_rule = "`Ptr{T}` is the address of a value of C: `T` is a type of numbers, `Cvoid`, another address, or a struct that can not change and has only fields of these types"
        for (statement, message) in (
                "y = p === C_NULL" => "`===` finds a Ptr{Int32} and a Ptr{Nothing} always different; write `==` to compare the two addresses",
                "y = p !== q" => "`!==` finds a Ptr{Int32} and a Ptr{Row} always different; write `!=` to compare the two addresses",
                "y = Ptr{UInt8}(x)" => "Ptr{UInt8} needs another address, x gives Int; an address comes only from C, and a call of C takes an array or a text itself",
                "y = Ptr{Int}(v)" => "Ptr{Int} needs another address, v gives Vector{Int}; an address comes only from C, and a call of C takes an array or a text itself",
                "y = Ptr{UInt8}(a)" => "Ptr{UInt8} needs a value of an exact type, a gives Any; test it with `isa` first",
                "y = p + 1.5" => "`+` moves an address by a whole number of bytes, as in `address + 4`, it gets Ptr{Int32} and Float64",
                "y = 1 + p" => "`+` moves an address by a whole number of bytes, as in `address + 4`, it gets Int and Ptr{Int32}",
                "y = p - p" => "`-` moves an address by a whole number of bytes, as in `address + 4`, it gets Ptr{Int32} and Ptr{Int32}",
                "y = p * 2" => "`*` needs two numbers, it gets Ptr{Int32} and Int",
                "y = p < q" => "`<` needs two numbers, it gets Ptr{Int32} and Ptr{Row}",
                "y = Int32(p)" => "Int32 needs a number or a character, p gives Ptr{Int32}",
                "p = q" => "p is Ptr{Int32}, q gives Ptr{Row}",
                "y = Ptr{Nobody}[]" => "there is no type Nobody",
                "y = Ptr{Table}(p)" => "Table is no type of a value of C; $address_rule",
                "y = Ptr{Ptr{Named}}[]" => "Named is no type of a value of C; $address_rule",
                "y = Ptr{Shape}(p)" => "Shape is no type of a value of C; $address_rule",
                "ccall((:free, LIBC), Cvoid, (Ptr{Cvoid},), \"a\")" => "C needs Ptr{Nothing}, the value gives String",
                "ccall((:free, LIBC), Cvoid, (Ptr{Cint},), x)" => "C needs Ptr{Int32}, x gives Int",
                "ccall((:free, LIBC), Cvoid, (Ptr{Cint},), [\"a\"])" => "C needs Ptr{Int32}, the value gives Vector{String}",
                "ccall((:abs, LIBC), Cint, (Cint,), p)" => "C needs Int32, p gives Ptr{Int32}")
            text = """
                const LIBC = "libc.so.6"
                struct Row
                    count::Cint
                    next::Ptr{Row}
                end
                struct Named
                    row::Row
                    name::String
                end
                mutable struct Table
                    count::Int
                end
                abstract type Shape end
                function f(p::Ptr{Cint}, q::Ptr{Row}, x::Int, v::Vector{Int}, a::Any)
                    $statement
                end
                """
            @test find_check_errors(text) == Dict("f(Ptr{Int32}, Ptr{Row}, Int, Vector{Int}, Any)" => [(2, message)])
        end
        for (statement, message) in (
                "y = unsafe_load(x)" => "unsafe_load needs an address of C, x gives Int",
                "y = unsafe_load(v, 1)" => "unsafe_load needs an address of C, v gives Vector{Int}",
                "y = unsafe_load(a)" => "unsafe_load needs a value of an exact type, a gives Any; test it with `isa` first",
                "y = unsafe_load(n)" => "unsafe_load needs an address with the type of a value, n gives Ptr{Nothing}; write `Ptr{Int32}(address)` first",
                "unsafe_store!(n, 1)" => "unsafe_store! needs an address with the type of a value, n gives Ptr{Nothing}; write `Ptr{Int32}(address)` first",
                "y = unsafe_load(p, p)" => "unsafe_load needs Int, p gives Ptr{Int32}", "y = unsafe_load(p, Int32(1))" => "unsafe_load needs Int, Int32 gives Int32",
                "unsafe_store!(p, x)" => "this address needs Int32, x gives Int", "unsafe_store!(q, Int32(1))" => "this address needs Row, Int32 gives Int32",
                "unsafe_store!(p, a)" => "this address needs Int32, a gives Any", "unsafe_store!(p, Int32(1), true)" => "unsafe_store! needs Int, the value gives Bool",
                "y = unsafe_string(p)" => "unsafe_string needs an address of bytes, p gives Ptr{Int32}; write `Ptr{UInt8}(address)` first",
                "y = unsafe_string(n)" => "unsafe_string needs an address of bytes, n gives Ptr{Nothing}; write `Ptr{UInt8}(address)` first",
                "y = unsafe_string(Ptr{UInt8}(p), 1.5)" => "unsafe_string needs Int, the value gives Float64",
                "y = unsafe_string(\"a\")" => "unsafe_string needs an address of C, the value gives String",
                "y = unsafe_load(q).size" => "Row has no field size")
            text = """
                struct Row
                    count::Cint
                    next::Ptr{Row}
                end
                function f(p::Ptr{Cint}, q::Ptr{Row}, n::Ptr{Cvoid}, x::Int, v::Vector{Int}, a::Any)
                    $statement
                end
                """
            @test find_check_errors(text) == Dict("f(Ptr{Int32}, Ptr{Row}, Ptr{Nothing}, Int, Vector{Int}, Any)" => [(2, message)])
        end
        @test find_check_errors("struct A\n b::Ptr{B}\nend") == Dict("A" => [(2, "there is no type B")])
        @test find_check_errors("mutable struct B\n x::Int\nend\nstruct A\n b::Ptr{B}\nend") == Dict("A" => [(2, "B is no type of a value of C; $address_rule")])
        # A struct can hold the address of a value of its own type, and Julia needs each of two structs before the other one here.
        @test isempty(find_check_errors("struct A\n next::Ptr{A}\nend\nfunction f(a::A)\n return a.next == C_NULL\nend"))
        @test !isempty(find_check_errors("struct A\n b::Ptr{B}\nend\nstruct B\n a::Ptr{A}\nend"))
    end

    @testset "a test gives a Bool" begin
        @test find_check_errors("function test_f()\n return 1\nend") == Dict("test_f()" => [(1, "a test gives a Bool, test_f() gives Int")])
        @test isempty(find_check_errors("function test_f(x::Int)\n return 1\nend"))
    end

    @testset "a wait needs a task or a condition whose type the compiler knows" begin
        own = "mutable struct Event\n is_set::Bool\nend\nfunction Base.wait(event::Event)\n return\nend\nfunction Base.notify(event::Event, value)\n return 0\nend\n"
        text = "function f(x, condition::Base.Condition)\n wait(x)\n return notify(condition, x)\nend\n"
        @test find_check_errors(text) == Dict("f(Any, Base.Condition)" => [(2, "wait needs a value of an exact type, x gives Any; test it with `isa` first")])
        @test find_check_errors(own * text) == Dict("f(Any, Base.Condition)" => [(2, "wait needs a value of an exact type, x gives Any; test it with `isa` first")])
    end

    @testset "a type exists, and a struct does not hold itself" begin
        @test find_check_errors("function f(x::A)::B\n return x\nend") == Dict("f(A)" => [(1, "there is no type A"), (1, "there is no type B")])
        # A test with a type that does not exist narrows nothing.
        @test find_check_errors("function f(x)\n x isa A || return 0\n return x.size\nend") == Dict("f(Any)" => [(2, "there is no type A"),
              (3, "a value of Any can be no struct with a field size; test a tuple with names with `isa` first")])
        # A test with a type of which no value can exist narrows nothing too, so no check reads the fields of the type, and the method has its
        # obstacle.
        box = "struct Box\n part::Part\nend\n"
        @test find_check_errors(box * "function f(x)\n if x isa Box\n  return x === x\n end\n return false\nend") ==
              Dict("Box" => [(2, "there is no type Part")], "f(Any)" => "Box")
        @test find_check_errors(box * "function f(x::Int)\n provides(result -> result == Box)\n if x isa Box\n  return x\n end\n return 8\nend") ==
              Dict("Box" => [(2, "there is no type Part")], "f(Int)" => "Box")
        @test find_check_errors("struct A\n x::Int\n b::B\nend") == Dict("A" => [(3, "there is no type B")])
        @test find_check_errors("struct A\n a::A\nend") == Dict("A" => [(1, "A holds itself")])
        @test find_check_errors("struct A\n b::B\nend\nstruct B\n a::A\nend\nstruct C\n a::A\nend\nstruct D\n x::Int\nend\nfunction f(c::C)\n return 1\nend") ==
              Dict("A" => [(1, "A holds itself")], "B" => [(1, "B holds itself")], "C" => "A", "f(C)" => "C")
        @test find_check_errors("struct A\n list::Vector{B}\nend\nstruct B\n list::Vector{A}\nend") == Dict("A" => [(1, "A holds itself")], "B" => [(1, "B holds itself")])
        # `C` exists all the same, but no value of a type of its field does. So `A` stops the constructor that the program selects when it runs, and not `C`.
        # Without an own method of `C`, the code makes the value in place, and `B()` is a value of the field.
        structs = "struct A\n a::A\nend\nstruct B\nend\nstruct C\n x::Union{A,B}\n y::Union{Nothing,Bool}\nend\nfunction f(y::Union{Nothing,Bool})\n return C(B(), y)\nend\n"
        @test find_check_errors(structs * "function C(x::Bool)\n return x\nend") == Dict("A" => [(1, "A holds itself")], "f(Union{Nothing,Bool})" => "A")
        @test find_check_errors(structs) == Dict("A" => [(1, "A holds itself")])
        @test isempty(find_check_errors("struct A\n list::Vector{Vector{A}}\nend"))
        @test find_check_errors("const f = 1\nfunction f()\n return 1\nend") == Dict("f()" => [(1, "f is also the name of a constant")])
    end

    @testset "a method of a struct, the default constructor and `new`" begin
        # A method of a struct stands beside the default constructor, which the code calls in place.
        @test isempty(find_check_errors(STATE * "function State(x::Int)\n return State(x, 0)\nend\nfunction f()\n return State(5)\nend\nfunction g()\n return State(1, 2)\nend"))
        @test find_check_errors(STATE * "function State(position::Int, speed::Int)\n return 1\nend") ==
              Dict("State(Int, Int)" => [(1, "State(Int, Int) has the types of the fields of State; this method makes the value with `new`")])
        @test find_check_errors(STATE * "function State(x::Bool)\n return State(1, 2)\nend\nfunction f()\n return State(\"a\")\nend") ==
              Dict("f()" => [(2, "there is no State(String); State exists as State(Bool), State(Int, Int)")])
        # A method that calls `new` is an inner method, and the struct then has no default constructor.
        @test isempty(find_check_errors(STATE * "function State(position::Int)\n return new(position, 0)\nend\nfunction f()\n return State(1)\nend"))
        @test find_check_errors(STATE * "function State(position::Int)\n return new(position, 0)\nend\nfunction f()\n return State(1, 2)\nend") ==
              Dict("f()" => [(2, "there is no State(Int, Int); State exists as State(Int)")])
        @test find_check_errors(STATE * "function State(position::Int)\n return new(position)\nend") == Dict("State(Int)" => [(2, "State has 2 fields, it gets 1 values")])
        @test find_check_errors(STATE * "function State(position::String)\n return new(position, 1)\nend") ==
              Dict("State(String)" => [(2, "field position needs Int, position gives String")])
        # `new` and the default constructor change a number into the type of its field, and each method that takes the values wins against this.
        @test isempty(find_check_errors(STATE * "function State(position::Bool)\n return new(position, 1.0)\nend"))
        @test find_result_types(make_program(STATE * "function State(position::Float64, speed::Int)\n return \"own\"\nend\nfunction f()\n return State(1.0, 2)\nend\n" *
                                             "function g()\n return State(true, 2.0)\nend")) |> types -> (types["f()"], types["g()"]) == ("String", "State")
        @test find_check_errors("function f()\n return new(1)\nend") == Dict("f()" => [(2, "`new` makes a value only in a method of a struct")])
        # A value of an open type selects from the methods and the default constructor when the program runs.
        holder = "abstract type Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Holder\n shape::Shape\nend\n"
        @test isempty(find_check_errors(holder * "function Holder(size::Int)\n return Holder(Box(size))\nend\nfunction f(x::Any)::Holder\n return Holder(x)\nend"))
        @test isempty(find_check_errors(holder * "function f(x::Any)::Holder\n return Holder(x)\nend"))
    end

    @testset "hasmethod asks whether one method takes the types and wins" begin
        shapes = "abstract type Shape end\nstruct Box <: Shape\n size::Int\nend\nfunction g(a::Box, b::Shape)\n return 1\nend\nfunction g(a::Shape, b::Box)\n return 2\nend\n"
        @test find_check_errors(shapes * "function f()\n return hasmethod(g, Tuple{Box, Box})\nend") ==
              Dict("f()" => [(2, "the question for g(Box, Box) fits g(Box, Shape) and g(Shape, Box), and none of them accepts fewer types; " *
                                 "write a method for g(Box, Box), or make one of them narrower")])
        @test find_check_errors(shapes * "function f()\n return hasmethod(Box, Tuple{String})\nend") ==
              Dict("f()" => [(2, "hasmethod of a struct with the default constructor is not in the language, because Julia converts each value for it; " *
                                 "ask for a function that makes a Box")])
        @test find_check_errors(shapes * "function f()\n return hasmethod(h, Tuple{Box})\nend") == Dict("f()" => [(2, "there is no function or struct h")])
        @test find_check_errors(shapes * "function f(x::Shape)\n return hasmethod(g, Tuple{typeof(x), Union{Nothing,Box}})\nend") ==
              Dict("f(Shape)" => [(2, "a hasmethod with typeof of a value of an open type takes no union at another place; ask for each member of Union{Nothing,Box}")])
        # The compiler answers for written types and for `typeof` of a value of an exact type, and the run process for `typeof` of a value of an open type.
        program = make_program(shapes * "function f(x::Shape)\n return hasmethod(g, Tuple{typeof(x), Box})\nend\n" *
                                        "function e(x::Box)\n return hasmethod(g, Tuple{typeof(x), Shape})\nend")
        @test "has g(Shape, Box)" in check_program(program)["f(Shape)"].called_slots
        @test !any(slot -> startswith(slot, "has "), check_program(program)["e(Box)"].called_slots)
        @test find_result_types(program)["f(Shape)"] == "Bool"
    end

    @testset "invoke calls the method that the written types select" begin
        shapes = "abstract type Shape end\nstruct Box <: Shape\n size::Int\nend\nfunction g(a::Box, b::Shape)\n return 1\nend\nfunction g(a::Shape, b::Box)\n return 2\nend\n" *
                 "function h(a::Shape)\n return 1\nend\nfunction h(a::Box)\n return \"box\"\nend\nfunction h(a::Any)\n return 1.5\nend\n" *
                 "function open_value(value::Any)::Any\n return value\nend\n"
        # The method of the written types gives the result type.
        for (types, value, result) in (("Shape", "x", "Int"), ("Box", "x", "String"), ("Any", "x", "Float64"), ("typeof(x)", "x", "String"), ("Union{Box,Shape}", "x", "Int"),
                                       ("Any", "1", "Float64"), ("Box", "open_value(x)", "String"), ("Shape", "open_value(x)", "Int"))
            program = make_program(shapes * "function f(x::Box)\n return invoke(h, Tuple{$types}, $value)\nend")
            @test find_result_types(program)["f(Box)"] == result
        end
        # The call is direct, and `typeof` of a value of an open type selects when the program runs, with a written type beside it that selects itself.
        slots(text, name) = check_program(make_program(shapes * text))[name].called_slots
        @test "h(Shape)" in slots("function f(x::Shape)\n return invoke(h, Tuple{Shape}, x)\nend", "f(Shape)")
        @test "select h(Shape)" in slots("function f(x::Shape)\n return invoke(h, Tuple{typeof(x)}, x)\nend", "f(Shape)")
        @test "select g(Shape, ::Shape)" in slots("function f(x::Shape)\n return invoke(g, Tuple{typeof(x), Shape}, x, x)\nend", "f(Shape)")
        @test "select g(Shape, Box)" in slots("function f(x::Shape)\n return invoke(g, Tuple{typeof(x), Box}, x, Box(1))\nend", "f(Shape)")
        # A method that calls the next one with `typeof` of its own argument beside a written type is no circle.
        @test isempty(find_check_errors(shapes * "function k(a::Shape, b::Any)\n return 1\nend\nfunction k(a::Shape, b::Int)\n return invoke(k, Tuple{typeof(a), Any}, a, b)\nend"))
        errors(text) = find_check_errors(shapes * "function f(x::Shape)\n return $text\nend")
        expect(message) = Dict("f(Shape)" => [(2, message)])
        @test errors("invoke(m, Tuple{Shape}, x)") == expect("there is no function or struct m")
        @test errors("invoke(Box, Tuple{Int}, 1)") == expect("invoke of a struct with the default constructor is not in the language, because Julia converts each value " *
                                                             "for it; invoke a function that makes a Box")
        @test errors("invoke(h, Tuple{Shape, Int}, x)") == expect("the `Tuple` of `invoke` has 2 types, and the call has another number of values: 1")
        @test errors("invoke(h, Tuple{Box}, 1)") == expect("the `invoke` needs Box here, the value gives Int")
        @test errors("invoke(h, Tuple{typeof(x)}, Box(1))") ==
              expect("the value for `typeof(x)` of a value of an open type is `x` itself in an `invoke`")
        # Another variable with the same open type can hold a value of another type.
        @test find_check_errors(shapes * "function f(x::Shape, y::Shape)\n return invoke(h, Tuple{typeof(x)}, y)\nend") ==
              Dict("f(Shape, Shape)" => [(2, "the value for `typeof(x)` of a value of an open type is `x` itself in an `invoke`")])
        @test errors("invoke(g, Tuple{typeof(x), Union{Nothing,Box}}, x, nothing)") ==
              expect("an invoke with typeof of a value of an open type takes no union at another place; write one member of Union{Nothing,Box}")
        @test errors("invoke(g, Tuple{Box, Int}, Box(1), 1)") == expect("there is no g(Box, Int); g exists as g(Box, Shape), g(Shape, Box)")
        # The written types can fit two methods without a winner, where the values fit one.
        @test errors("invoke(g, Tuple{Box, Box}, Box(1), Box(2))") ==
              expect("the call g(Box, Box) fits g(Box, Shape) and g(Shape, Box), and none of them accepts fewer types; write a method for g(Box, Box), or make one of them narrower")
        # The keywords go to the method that the types select.
        keywords = "function m(a::Shape; by::Int = 1)\n return by\nend\nfunction m(a::Box; more::Int = 1)\n return more\nend\n"
        @test isempty(find_check_errors(shapes * keywords * "function f()\n return invoke(m, Tuple{Shape}, Box(1); by = 2)\nend"))
        @test find_check_errors(shapes * keywords * "function f()\n return invoke(m, Tuple{Shape}, Box(1); more = 2)\nend") == Dict("f()" => [(2, "m(Shape) has no keyword more")])
    end

    @testset "a warning names the types for which a call with open values fits two methods without a winner" begin
        shapes = "abstract type Item end\nabstract type Shape <: Item end\nstruct Box <: Shape\n size::Int\nend\nstruct Round <: Shape\n size::Int\nend\n" *
                 "function g(a::Box, b::Shape)\n return 1\nend\nfunction g(a::Shape, b::Box)\n return 2\nend\n"
        warnings(text, slot) = [(warning.line, warning.message) for warning in check_program(make_program(text))[slot].warnings]
        message(call, methods, types) = "$call fits $methods for values of the types $types, and none of them accepts fewer types, so the run stops for them; " *
                                        "write a method for g$types, or make one of them narrower"
        both = "g(Box, Shape) and g(Shape, Box)"
        @test warnings(shapes * "function f(x::Shape, y::Shape)\n return g(x, y)\nend", "f(Shape, Shape)") ==
              [(2, message("the call g(Shape, Shape)", both, "(Box, Box)"))]
        # A warning blocks nothing: the function has its result type, and it runs.
        program = make_program(shapes * "function f(x::Shape, y::Shape)\n return g(x, y)\nend")
        @test isempty(check_program(program)["f(Shape, Shape)"].errors) && find_result_types(program)["f(Shape, Shape)"] == "Int"
        # A third method that wins for the meets takes the warning away.
        @test warnings(shapes * "function g(a::Box, b::Box)\n return 3\nend\nfunction f(x::Shape, y::Shape)\n return g(x, y)\nend", "f(Shape, Shape)") == []
        # A type that the caller knows narrows the meets, and a union gives the meets of its members.
        @test warnings(shapes * "function f(x::Round, y::Shape)\n return g(x, y)\nend", "f(Round, Shape)") == []
        @test warnings(shapes * "function f(x::Union{Box,Round}, y::Shape)\n return g(x, y)\nend", "f(Union{Box,Round}, Shape)") ==
              [(2, message("the call g(Union{Box,Round}, Shape)", both, "(Box, Box)"))]
        # The meets can be abstract types, as the intersection of the types in Julia.
        items = replace(shapes, "g(a::Box, b::Shape)" => "g(a::Shape, b::Item)", "g(a::Shape, b::Box)" => "g(a::Item, b::Shape)")
        @test warnings(items * "function f(x::Item, y::Item)\n return g(x, y)\nend", "f(Item, Item)") ==
              [(2, message("the call g(Item, Item)", "g(Item, Shape) and g(Shape, Item)", "(Shape, Shape)"))]
        # A `hasmethod` that the run process answers stops for such values too.
        @test warnings(shapes * "function f(x::Shape)\n return hasmethod(g, Tuple{typeof(x), Box})\nend", "f(Shape)") ==
              [(2, message("the question for g(Shape, Box)", both, "(Box, Box)"))]
    end

    @testset "a function that calls itself has a written result type" begin
        @test find_check_errors("function f(x::Int)\n if x < 2\n return 1\n end\n return x * f(x - 1)\nend") ==
              Dict("f(Int)" => [(5, "f(Int) calls itself and has no written result type")])
        circle = "function f(x::Int)\n return g(x)\nend\nfunction g(x::Int)\n return h(x)\nend\nfunction h(x::Int)\n return f(x)\nend\nfunction k()\n return g(1)\nend"
        @test find_check_errors(circle) == Dict(
            "f(Int)" => [(2, "f(Int) calls itself through g(Int), h(Int), and none of them has a written result type")],
            "g(Int)" => [(2, "g(Int) calls itself through h(Int), f(Int), and none of them has a written result type")],
            "h(Int)" => [(2, "h(Int) calls itself through f(Int), g(Int), and none of them has a written result type")],
            "k()" => "g(Int)")
        # The circle goes through two operators that the language makes from `isless`, and only the definition has the error.
        order = "struct Color\n red::Int\nend\nfunction Base.isless(a::Color, b::Color)\n return a > b\nend\nfunction f(a::Color)\n return a > a\nend\nfunction g(a::Color)\n return a < a\nend"
        @test find_check_errors(order) == Dict(
            "isless(Color, Color)" => [(2, "isless(Color, Color) calls itself through >(Color, Color), <(Color, Color), and none of them has a written result type")],
            "f(Color)" => "isless(Color, Color)", "g(Color)" => "isless(Color, Color)", "language >(Color, Color)" => "isless(Color, Color)",
            "language <(Color, Color)" => "isless(Color, Color)")
        program = make_program("function f(x::Int)\n if x < 2\n return 1\n end\n return x * g(x - 1)\nend\nfunction g(x::Int)::Int\n return f(x)\nend")
        @test find_result_types(program) == Dict("f(Int)" => "Int", "g(Int)" => "Int") == find_julia_result_types(program)
    end

    @testset "an error belongs to one definition" begin
        # An edit that makes `wrap` give a text.
        edited = replace(EXAMPLE, "return position\n" => "return \"\"\n", "return 0\n" => "return \"\"\n", "wrap(100) == 0" => "wrap(100) < 0")
        @test find_check_errors(edited) == Dict(
            "advance(State)" => [(2, "field position needs Int, wrap(Int) gives String")],
            "test_wrap()" => [(2, "`<` needs two numbers, it gets String and Int")],
            "test_advance()" => "advance(State)", "test_second_step()" => "advance(State)")
        @test find_result_types(make_program(edited))["test_make_state()"] == "Bool"
        # A written result type lets the callers of a function with an error be checked.
        @test find_check_errors("function f()::Int\n return :a\nend\nfunction g()\n return f()\nend") == Dict("f()" => [(2, "the result of f() is Int, the value gives Symbol")])
    end

    @testset "the answers do not depend on the order of the checks" begin
        random = MersenneTwister(1)
        unknown_count = 0
        for _ in 1:200
            callees = [rand(random, 1:8, rand(random, 0:3)) for _ in 1:8]
            written = [rand(random) < 0.1 for _ in 1:8]
            text = join("function f$i()$(written[i] ? "::Int" : "")\n return $(join(["0"; ["f$j()" for j in callees[i]]], " + "))\nend\n" for i in 1:8)
            program = make_program(text)
            # The result types by a search that repeats until nothing changes.
            known = copy(written)
            while true
                found = [known[i] || all(j -> known[j], callees[i]) for i in 1:8]
                found == known && break
                known = found
            end
            # A function without a result waits for its first callee without one.
            next(i) = callees[i][findfirst(j -> !known[j], callees[i])]
            is_on_circle(i) = any(count -> foldl((j, _) -> next(j), 1:count; init = i) == i, 1:8)
            for _ in 1:3
                checks = Dict{String,Giulia.Check}()
                foreach(i -> check_slot!(checks, program, "f$i()"), shuffle(random, 1:8))
                for i in 1:8
                    check = checks["f$i()"]
                    expected = all(j -> known[j], callees[i]) ? ("Int", 0, nothing) :
                               !known[i] && is_on_circle(i) ? (nothing, 1, nothing) : (nothing, 0, "f$(next(i))()")
                    unknown_count += !known[i]
                    @test (check.result_type, length(check.errors), check.blocked_by) == expected
                end
            end
        end
        @test unknown_count > 1000
    end

    @testset "a long chain of calls" begin
        text = join("function f$i()\n return f$(i + 1)()\nend\n" for i in 1:10_000) * "function f10001()\n return 1\nend\n"
        program = make_program(text)
        @test check_program(program)["f1()"].result_type == "Int"
    end
end
