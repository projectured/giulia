# The rules of the reader that the comparison with the parser of Julia can not check, and the words of its messages.

load_helpers("Example")

find_read_errors(text) =
    try
        read_definitions(text)
        CodeError[]
    catch exception
        exception isa ReadException || rethrow()
        exception.errors
    end

"Whether the reader gives one error, on a line, whose message holds a text."
function is_rejected(text, line, message)
    errors = find_read_errors(text)
    is_expected = length(errors) == 1 && errors[1].line == line && occursin(message, errors[1].message)
    is_expected || @info "not the expected error" text line message errors
    return is_expected
end

in_function(body) = "function f(a::Int, b::Bool)\n$body\nend"

@testset "reader" begin
    @testset "the example" begin
        definitions = read_definitions(EXAMPLE)
        @test get_slot.(definitions) == ["State", "make_state()", "wrap(Int)", "advance(State)", "test_make_state()",
                                         "test_wrap()", "test_advance()", "test_second_step()"]
        @test get_slot.(filter(is_test, definitions)) == ["test_make_state()", "test_wrap()", "test_advance()", "test_second_step()"]
    end

    @testset "the language accepts" begin
        for body in ("return a", "return -5", "return true", "x = a + 1 + 2\nreturn x * 3 * a", "a = a - 1\nreturn a",
                     "return (a < 3) == b", "return +(a, 1)", "return f(a, b)", "return make().x.y", "return make(a).x",
                     "if b\nx = 1\nelse\nx = 2\nend\nreturn x", "if b\nreturn 1\nend\nreturn 2",
                     "if b\nreturn 1\nelseif a < 3\nx = 3\nelse\nreturn 3\nend\nreturn x",
                     "return -9223372036854775808", "return 9223372036854775807",
                     "while b\na = a + 1\nif a > 5\nbreak\nend\nend\nreturn a", "for i in 1:a\na = a - i\nend\nreturn a",
                     "for x in [1, 2]\nif b\ncontinue\nend\na = x\nend\nreturn a", "while true\nif b\nreturn 1\nend\nend",
                     "v = Int[]\npush!(v, a)\nv[1] = 3\nv[1].x[2] = pop!(v)\nreturn v", "if b\nerror(\"a \\\"text\\\"\")\nend\nreturn !b && a >= 3 || a != 2",
                     "f(a)\nreturn UInt8(a & 255) >>> 3", "return String(copy(a))", "return ccall((:strlen, LIBC), Int, (Ptr{UInt8},), \"text\")",
                     "for a in a:3\nf(a)\nend\nreturn a", "return LIMIT + a", "return [a, 1][1] + length([b])",
                     "return \"\$a: \$(a + 1)\$b\"", "return \"\$(f(\"a)\", ')'))\\\$\$a.b\"", "return \"\n\$(a\n+ 1)\n\"", "return string() == string(a, \"b\", 'c')")
            @test isempty(find_read_errors(in_function(body)))
        end
        @test isempty(find_read_errors("struct Empty\nend"))
        @test isempty(find_read_errors("struct A; x::Int; end; struct B; a::A; end"))
        @test isempty(find_read_errors("function f(a::Int)::Bool\n return a < 1\nend"))
        @test isempty(find_read_errors("function f(a::Vector{Vector{UInt8}})::Vector{Int}\n return g(a)\nend"))
        @test isempty(find_read_errors("function f(a::Int)\n if a < 1\n return\n end\n g(a)\nend"))
        @test isempty(find_read_errors("mutable struct A\n x::Int\n list::Vector{A}\nend"))
        # An abstract type, a supertype, a name without a type, an argument without a name, a union and two guards.
        @test isempty(find_read_errors("abstract type Item end\nabstract type Shape <: Item end\nstruct Label <: Shape\n size::Int\n note\nend"))
        @test isempty(find_read_errors("function f(x, ::Int, y::Union{Nothing,Label})\n x isa Label || return 0\n y === nothing && return 1\n return 2\nend"))
        @test get_slot.(read_definitions("const A = 1\nconst B = -5\nconst C = true\nconst D = \"text\"")) == ["A", "B", "C", "D"]
        @test isempty(find_read_errors(in_function("return hasmethod(f, Tuple{Int, Vector{Label}, typeof(a)}) || hasmethod(f, Tuple{})")))
        @test isempty(find_read_errors(in_function("return invoke(f, Tuple{Int, typeof(a)}, 1, a; b = 2) + invoke(f, Tuple{}) + invoke(f, Tuple{Int}, 1, b = 2)")))
    end

    @testset "the top level holds only struct and function" begin
        for text in ("x = 1", "f(1)", "macro m() end", "@show 1", "import A", "module A end", "if true\nend", "'a'")
            @test is_rejected(text, 1, "the top level holds only")
        end
        @test is_rejected("f(x::Int) = 1", 1, "write the function with")
        @test is_rejected("\"a text\"\nfunction f()\n return 1\nend", 1, "as a comment")
        @test is_rejected("", 1, "no definition")
        @test is_rejected("# only a comment", 1, "no definition")
        @test is_rejected("struct A\nend\nstruct A\nend", 3, "two times")
        @test is_rejected("function f(x::Int)\n return 1\nend\nfunction f(y::Int)\n return 2\nend", 4, "two times")
        @test isempty(find_read_errors("function f(x::Int)\n return 1\nend\nfunction f(y::Bool)\n return 2\nend"))
    end

    @testset "a constant has a literal value" begin
        for value in ("1 + 1", "[1]", "f()", "-B", "Inf", "nothing", "length", "Box{Int}(1)")
            @test is_rejected("const A = $value", 1, "write a constant as")
        end
        @test is_rejected("const A = 1\nconst A = 2", 2, "two times")
        @test is_rejected("const A = 1\nstruct A\nend", 2, "two times")
        @test isempty(find_read_errors("const A = -1.5e3\nconst B = 1.5f0"))
        @test is_rejected("const Int = 1", 1, "is a type of the language")
        @test is_rejected("const NaN = 1.0", 1, "is a value of the language")
        @test is_rejected("const eval = 1", 1, "a constant can not have the name")
    end

    @testset "a struct has typed fields" begin
        @test is_rejected("struct A <: 1\nend", 1, "write a struct as")
        @test is_rejected("struct A <: Int\nend", 1, "no abstract type")
        @test is_rejected("struct A\n ::Int\nend", 2, "`name::Type`")
        @test is_rejected("struct A\n x::Int\n const y::Int\nend", 3, "`name::Type`")
        @test is_rejected("struct A\n x::Int\n A() = new(1)\nend", 3, "`name::Type`")
        @test is_rejected("struct A\n x::Dict{}\nend", 2, "a type is")
        @test is_rejected("struct A\n x::Int\n x::Bool\nend", 3, "two fields")
        @test is_rejected("struct Int\nend", 1, "is a type of the language")
        @test is_rejected("struct A <: Cint\nend", 1, "no abstract type")
    end

    @testset "a method inside its struct is a definition of its own" begin
        text = """
            struct Row
                text::String
                # the letters
                count::Int

                # A row of a text.
                function Row(text::String) # with its count
                    return new(text, ncodeunits(text))
                end
                # the last lines
            end
            """
        @test [definition.text for definition in read_definitions(text)] == [
            "struct Row\n    text::String\n    # the letters\n    count::Int\n    # the last lines\nend",
            "# A row of a text.\n" * rpad("function Row(text::String)", 45) * "# with its count\n    return new(text, ncodeunits(text))\nend"]
        # A field can stand after a method, as in Julia, and its comment stays with it.
        @test [definition.text for definition in read_definitions("struct Row\n function Row()\n  return new(1)\n end\n # the count\n count::Int\nend")] ==
              ["struct Row\n    # the count\n    count::Int\nend", "function Row()\n    return new(1)\nend"]
        @test is_rejected("struct Row\n count::Int\n function make()\n  return 1\n end\nend", 3, "is a method of it, so it has the name Row")
        @test is_rejected("struct Row\n count::Int\n function Row()\n  return new(1)\n end\n function Row()\n  return new(2)\n end\nend", 6, "defines Row() two times")
    end

    @testset "`@noinline` stands right before the `function` of a method" begin
        method = "@noinline function f(x::Int)\n    return x\nend"
        @test [definition.text for definition in read_definitions(method * "\n\nfunction g()\n    return 1\nend")] == [method, "function g()\n    return 1\nend"]
        text = "struct Row\n    count::Int\n\n    # one row\n    @noinline function Row()\n        return new(1)\n    end\nend"
        @test [definition.text for definition in read_definitions(text)] == ["struct Row\n    count::Int\nend", "# one row\n@noinline function Row()\n    return new(1)\nend"]
        # The type parameters of a method stand between its body and the mark in its tree.
        text = "struct Box{T}\n    x::T\n\n    @noinline function Box(x::T) where {T}\n        return new{T}(x)\n    end\nend"
        @test [definition.text for definition in read_definitions(text)] == ["struct Box{T}\n    x::T\nend", "@noinline function Box(x::T) where {T}\n    return new{T}(x)\nend"]
        form = "write `@noinline` right before the `function` of a method, in the same line"
        for text in ("@noinline\nfunction f(x)\n return x\nend", "@noinline struct B\nend", "@noinline f(x) = x", "@noinline function f end", "@noinline const A = 1", "@noinline")
            @test is_rejected(text, 1, form)
        end
        for statement in ("@noinline f(1)", "x = @noinline f(1)", "@noinline function (x) x end", "f(@noinline g(1))")
            @test is_rejected("function h()\n $statement\nend", 2, form)
        end
        @test is_rejected("@inline function f()\n return 1\nend", 1, "the top level holds only")
        @test is_rejected("struct Row\n count::Int\n @noinline function make()\n  return 1\n end\nend", 3, "is a method of it, so it has the name Row")
        # After a fault, the next method is read, also one with `@noinline`.
        @test [error.line for error in find_read_errors("function f(\nend\n@noinline function g(x::Int)\n return 1 1\nend")] == [2, 4]
    end

    @testset "a function has typed arguments" begin
        for signature in ("f(x::Int...)",)
            @test is_rejected("function $signature\n return 1\nend", 1, "`name::Type`")
        end
        for signature in ("f(x::Int) where {T}::Int",)
            @test is_rejected("function $signature\n return 1\nend", 1, "write a function as")
        end
        for (signature, message) in ("Base.f()" => "`f` of Julia takes no method of a program here; a program can write methods of `length`", "Base.error(x::Row)" => "`error` of Julia takes no method",
                                     "Base.:(===)(x::Row, y::Row)" => "`===` of Julia takes no method", "Base.:()(x::Row)" => "write a method of a function of the language as",
                                     "Main.length(x::Row)" => "write a function as", "Base.length" => "write a method of a function of the language as", "length(x::Row)" => "has the name `Base.length`",
                                     "Base.length(x::Vector{Row})" => "the method of `Base.length` needs an argument that takes only structs", "Base.length()" => "needs an argument that takes only structs",
                                     "Base.length(x)" => "needs an argument that takes only structs", "Base.:+(x::Int, y::Any)" => "the method of `Base.:(+)` needs an argument that takes only structs",
                                     "Base.length(x::Union{Row,Nothing})" => "needs an argument that takes only structs", "Base.length(x::Int; y::Row)" => "needs an argument that takes only structs",
                                     "Base.:(+)(x::Row)" => "a method of `Base.:(+)` has two arguments", "Base.:!(x::Row, y::Row)" => "a method of `Base.:(!)` has one argument",
                                     "Base.:(==)(x::Row, y::Row, z::Row)" => "a method of `Base.:(==)` has one or two arguments", "Base.:(==)()" => "needs an argument that takes only structs",
                                     "Base.:(==)(x, y)" => "needs an argument that takes only structs", "Base.:(==)(x, y = 1)" => "needs an argument that takes only structs", "Base.:-(x)" => "needs an argument that takes only structs",
                                     "Base.:!(x)" => "needs an argument that takes only structs", "Base.isless(x)" => "needs an argument that takes only structs", "Base.:(+)(x::Union{Function,Nothing}, y)" => "takes only structs and abstract types of the program, or `Function`, so that",
                                     "Base.:-(x::Row, y::Row, z::Row)" => "a method of `Base.:(-)` has one or two arguments", "Base.setindex!(x::Row)" => "has the object, the new value and then the parts of the index")
            @test is_rejected("function $signature\n return 1\nend", 1, message)
        end
        # A type with braces belongs to the program when the name before them does, and a type parameter when its limit does.
        for signature in ("Base.length(x::T) where {T}", "Base.length(x::T) where {T<:Vector{Row}}", "Base.length(x::S) where {T, S<:T}", "Base.length(x::Union{T,Row}) where {T}", "Base.length(x::Vector{Box{Int}})",
                          "Base.length(x::Val{:a})", "Base.length(::Type{Row})", "Base.length(x::Vector{T}) where {T<:Row}")
            @test is_rejected("function $signature\n return 1\nend", 1, "needs an argument that takes only structs")
        end
        for signature in ("Base.length(x::T) where {T<:Row}", "Base.length(x::S) where {T<:Row, S<:T}", "Base.length(x::Box{T}) where {T}", "Base.length(x::Box{<:Row})", "Base.length(x::Union{Box{Int},Row})",
                          "Base.length(x::T) where {T<:Box{Int}}", "Base.push!(x::Vector{T}, y::T) where {T<:Row}", "Base.:(==)(x::Box{T}, y::Box{S}) where {T, S}")
            @test isempty(find_read_errors("function $signature\n return 1\nend"))
        end
        # A limit that names itself or a type parameter behind it is only that error.
        for parameters in ("T<:T", "S<:T, T<:S", "T<:S, S")
            errors = find_read_errors("function Base.length(x::T) where {$parameters}\n return 1\nend")
            @test !isempty(errors) && all(error -> occursin("can name only the type parameters before it", error.message), errors)
        end
        # One place with a type of the program is enough, and Julia has three texts for one name.
        for signature in ("Base.length(x::Row)", "Base.length(x::Union{Row,Shape})", "Base.push!(x::Vector{Int}, y::Row)", "Base.getindex(x::Row)", "Base.getindex(x::Row, y::Int, z)", "Base.setindex!(x::Row, y)",
                          "Base.:(==)(x::Row, y::Row)", "Base.:-(x::Row)", "Base.:-(x::Int, y::Row)", "Base.:!(x::Row)", "Base.isless(x::Row, y::Row)", "Base.Int(x::Row)", "Base.Bool(x::Row)", "Base.String(x::Row)",
                          "Base.length(x::Row; is_deep::Bool = false)")
            @test isempty(find_read_errors("function $signature\n return 1\nend"))
        end
        # A function is a value of a program, and a comparison with one value has no meaning in the language.
        for signature in ("Base.:!(x::Function)", "Base.length(x::Function)", "Base.:+(x::Function, y::Int)", "Base.push!(x::Vector{Int}, y::Union{Function,Row})", "Base.getindex(x::T, y::Int) where {T<:Function}",
                          "Base.:(==)(x)", "Base.:(!=)(x::Int)", "Base.:<(x::Vector{Int})", "Base.:(<=)(x::T) where {T}", "Base.:>(x::Union{Row,Nothing})", "Base.:(>=)(x::Row)")
            @test isempty(find_read_errors("function $signature\n return 1\nend"))
        end
        # A method of the call of a value belongs to one struct or to one abstract type of the program.
        for signature in ("(x::Row)()", "(x::Row)(y::Int)", "(::Row)(y, z::Int = 1; k::Bool = false)", "(x::Box{Int})(y)::Bool", "((x::Row))(y)", "(x::Shape)(y, x2)")
            @test isempty(find_read_errors("function $signature\n return true\nend"))
        end
        for (signature, message) in ("(x::Int)(y)" => "needs a struct or an abstract type of the program", "(x::Any)(y)" => "needs a struct or an abstract type of the program",
                                     "(f::Function)(y)" => "needs a struct or an abstract type of the program", "(x::Vector{Row})(y)" => "needs a struct or an abstract type of the program",
                                     "(x::Union{Row,Shape})(y)" => "needs a struct or an abstract type of the program", "(x::T)(y) where {T<:Row}" => "needs a struct or an abstract type of the program",
                                     "(x::Row)" => "write a method of the call of a value as", "(x::Int)" => "write a method of the call of a value as", "(Row)(y)" => "write a method of the call of a value as",
                                     "(x::Row = Row(1))(y)" => "write a method of the call of a value as", "(x::Row, y)(z)" => "write a method of the call of a value as",
                                     "(x::Row,)(y)" => "write a method of the call of a value as", "(; x::Row)(y)" => "write a method of the call of a value as",
                                     "(x::Row)(y)(z)" => "write a method of the call of a value as", "Base.:(::)(x::Row)" => "write a method of a function of the language as",
                                     "(x::Row)(x::Int)" => "two arguments")
            @test is_rejected("function $signature\n return 1\nend", 1, message)
        end
        # Julia reads `:==` as `:=` and `=`, so an operator with `=` at its start needs the parentheses.
        for (name, function_name) in ("Base.:(==)" => "==", "Base.:(+)" => "+", "Base.:+" => "+", "Base.:!=" => "!=", "Base.length" => "length", "Base.:length" => "length", "Base.:(length)" => "length")
            @test only(read_definitions("function $name(x::Row, y::Row)\n return true\nend")).name == function_name
        end
        @test is_rejected("function Base.:==(x::Row, y::Row)\n return true\nend", 1, "write a method of a function of the language as")
        # Nothing stands between the `:` and the name after it, but a space can stand at the other places.
        for name in ("Base.: (+)", "Base.:#= c =#(+)", "Base.: +", "Base.: length", "Base.:\n(+)")
            @test is_rejected("function $name(x::Row, y::Row)\n return true\nend", 1, "write a method of a function of the language as")
        end
        @test only(read_definitions("function Base. :( + )(x::Row, y::Row)\n return true\nend")).name == "+"
        # A keyword behind a `.` is a name, so it starts and ends no block in a function that the reader goes over.
        for name in ("Base.module", "Base.end"), body in ("return x", "return x.end + x.begin", "x.end = x.if\n return x")
            @test is_rejected("function $name(x::Row)\n $body\nend\nfunction g()\n return 1\nend", 1, "write a method of a function of the language as")
        end
        @test is_rejected("function f", 1, "an `end` is missing")
        @test only(read_definitions("function f\nend")) isa Giulia.FunctionName                 # a function without a method
        @test is_rejected("function f(x::Int, x::Bool)\n return 1\nend", 1, "two arguments")
        for target in ("String", "Bool", "Any", "Vector{Int}", "Union{Nothing,Int}")
            @test is_rejected("function f(x::Ptr{$target})\n return 1\nend", 1, "`Ptr{T}` is the address of a value of C")
        end
        @test is_rejected("function f()::Ptr\n return 1\nend", 1, "a type is")
        @test is_rejected("function f(C_NULL::Int)\n return 1\nend", 1, "`C_NULL` is a value of the language")
        @test is_rejected("function f(State::State)::State\n return State\nend", 1, "is a variable here")
    end

    @testset "a name means the same as in Julia" begin
        for name in ("+", "eval", "include", "Int", "Vector", "Int32", "Cint")
            @test any(error -> error.line == 1, find_read_errors("function $name(x::Int)\n return 1\nend"))
        end
        for name in ("_", "__", "ccall", "cglobal", "var\"a b\"")
            @test !isempty(find_read_errors("function $name(x::Int)\n return 1\nend"))
            @test !isempty(find_read_errors("function f($name::Int)\n return 1\nend"))
            @test !isempty(find_read_errors(in_function("$name = 1\nreturn 1")))
        end
        for name in ("Cint", "Cdouble")
            @test is_rejected("struct $name\nend", 1, "$name is a type of the language") && is_rejected("const $name = 1", 1, "$name is a type of the language")
            @test is_rejected("function f($name::Int)\n return 1\nend", 1, "`$name` is a type of the language, so it can not be a variable")
            @test is_rejected(in_function("$name = 1\nreturn 1"), 2, "`$name` is a type of the language, so it can not be a variable")
        end
        for name in ("push!", "length", "error", "div", "codeunit", "string", "print", "println")
            @test is_rejected("function $name(x::Int)\n return 1\nend", 1, "$name is a function of the language")
        end
    end

    @testset "a statement is in the table of the language" begin
        @test is_rejected(in_function("a += 1\nreturn a"), 2, "write the whole assignment")
        @test is_rejected(in_function("x::Int = 1\nreturn 1"), 2, "only a variable")
        @test is_rejected(in_function("a + 1\nreturn 1"), 2, "nothing uses this value")
        @test is_rejected(in_function("if b\nbreak\nend\nreturn 1"), 3, "no loop is around")
        @test is_rejected(in_function("if b\ncontinue\nend\nreturn 1"), 3, "no loop is around")
        @test is_rejected(in_function("if b\nreturn\nend\nreturn 1"), 3, "`return` needs a value")
        @test is_rejected(in_function("for i = 1:3\nend\nreturn 1"), 2, "write a loop as")
        @test is_rejected(in_function("for i in 1:3, j in 1:2\nend\nreturn 1"), 2, "write a loop as")
        @testset "the comparison $sign behind the `:` of a range" for sign in ("<", ">")
            @test is_rejected(in_function("for i in 1:$sign(a)\nend\nreturn 1"), 2, "write the value after the `:` of a range in parentheses, as `1:($sign(x))`")
            @test is_rejected(in_function("for i in 1:2:$sign(a)\nend\nreturn 1"), 2, "write the value after the `:` of a range in parentheses")
        end
        for statement in ("global x", "local x", "let\nend", "begin\nend", "@show a", "const x = 1")
            @test any(error -> error.line == 2, find_read_errors(in_function("$statement\nreturn 1")))
        end
    end

    @testset "an expression is in the table of the language" begin
        for (expression, message) in (
                "a // 2" => "the operators are", "a % 2" => "the operators are", "a in a" => "", "a'" => "the operators are",
                "+a" => "two values", "==(a, a, a)" => "two values", "==()" => "two values", "*(a)" => "two values",
                "1 < a < 3" => "two values at a time", "b ? 1 : 2" => "gives no value", "(x = 1)" => "gives no value",
                "0x10" => "decimal digits", "0b1" => "decimal digits", "0x1p3" => "decimal digits", "-0x10" => "decimal digits",
                "1e309" => "does not fit into a `Float64`", "-1e309" => "does not fit into a `Float64`", "1f39" => "does not fit into a `Float32`",
                "1e1_0" => "write `*`", "1.5e" => "write `*`", "1.5F0" => "write `*`", "2.0a" => "write `*`", "1.+a" => "a digit after the point", "1.5.a" => "no point right after",
                "1e5.a" => "no point right after", "-1.5f0.a" => "no point right after", "1.5." => "no point right after", "round()" => "`round` needs a value",
                "getindex(a, 1)" => "write `object[index]` for `getindex`", "setindex!(a, 1, 2)" => "`object[index] = value` for `setindex!`", "reinterpret(a)" => "`reinterpret` needs 2 values",
                "unsafe_load()" => "`unsafe_load` needs 1 or 2 values", "unsafe_load(a, 1, 2)" => "`unsafe_load` needs 1 or 2 values",
                "unsafe_string(a, 1, 2)" => "`unsafe_string` needs 1 or 2 values", "unsafe_store!(a, 1)" => "this call gives no value",
                "unsafe_load(a; place = 1)" => "`unsafe_load` takes no keyword",
                "''" => "a character has the form", "'ab'" => "a character has the form", "'\\x414'" => "a character has the form", "'\\x'" => "a character has the form",
                "'\\0'" => "a character has the form", "'\\ud800'" => "a character has the form", "'\\xc3\\xa9'" => "a character has the form", "'\x01'" => "a character has the form",
                "'\u202e'" => "a character has the form", "'\xff'" => "a character has the form", "2a" => "",
                "f(a...)" => "", "f(a; b::Int = 1)" => "write a keyword of a call as", "f(b = 1, a)" => "write the keywords of a call after",
                "f(a; b = 1, b = 2)" => "the keyword b two times", "typeof(a; b = 1)" => "`typeof` takes no keyword", "f(a; b; c)" => "", "f(a;)" => "", "f(a, ;)" => "", "a .+ a" => "",
                ":end" => "a symbol has the form", ":+" => "a symbol has the form", ":(a)" => "a symbol has the form",
                "f{}(a)" => "", "true(1)" => "write `*`", "2true" => "write `*`", "0true" => "write `*`", "1.5false" => "write `*`", "(5)(a)" => "write `*`", "[a b]" => "", "[x for x in a]" => "", "a[1:2]" => "", "a[begin]" => "`1` for `begin`", "a[1; 2]" => "write the parts of an index with a `,` between them", "a[1, b = 2]" => "",
                "1:3" => "", "length()" => "`length` needs a value", "Int()" => "`Int` needs a value",
                "undef" => "write `Vector{T}(undef, count)`", "Vector{Int}(undef)" => "write `Vector{T}(undef, count)`", "Vector{Int}(a, undef)" => "write `Vector{T}(undef, count)`",
                "Vector{Int}(undef, a, a)" => "write `Vector{T}(undef, count)`", "1:2:3" => "", "\"\\x\"" => "a text has the form", "\"\\x00\"" => "a text has the form",
                "\"\\U110000\"" => "a text has the form", "\"\"\"\$a\"\"\"" => "holds no value",
                "ccall(:strlen, Int, (Ptr{UInt8},), a)" => "", "ccall((:f, LIBC), Int, (Int,), a, a)" => "number of values",
                "ccall((:f, LIBC), Row, ())" => "a struct only by its address", "ccall((:f, LIBC), Int, (Row,), a)" => "a struct only by its address",
                "ccall((:f, LIBC), Int, (String,), a)" => "only numbers, `Bool` and addresses", "Ptr{UInt8}()" => "`Ptr{UInt8}` needs 1 value",
                "Ptr{UInt8}(a, a)" => "`Ptr{UInt8}` needs 1 value", "Ptr{UInt8}(a; b = 1)" => "`Ptr{UInt8}` takes no keyword", "Vector{Int}(a)" => "",
                "Cvoid" => "a type is",
                "9223372036854775808" => "64 bits", "-9223372036854775809" => "64 bits", "fix_address!(a)" => "this call gives no value",
                "GC.gc()" => "this call gives no value",
                "objectid()" => "`objectid` needs 1 value", "objectid(a, b)" => "`objectid` needs 1 value",
                "hasmethod(f)" => "write `hasmethod(f, Tuple{T...})`", "hasmethod(f, Int)" => "write `hasmethod(f, Tuple{T...})`",
                "hasmethod(a, Tuple{Int})" => "a function as a value", "hasmethod(f, Tuple{typeof(1)})" => "write `hasmethod(f, Tuple{T...})`",
                "hasmethod(f, Tuple{typeof(c)})" => "write `hasmethod(f, Tuple{T...})`", "hasmethod(f, Tuple{1})" => "a type is",
                "invoke(f)" => "write `invoke(f, Tuple{T...}, values...)`", "invoke(f, Int, 1)" => "write `invoke(f, Tuple{T...}, values...)`",
                "invoke(a, Tuple{Int}, 1)" => "a function as a value", "invoke(length, Tuple{String}, \"a\")" => "a function as a value",
                "invoke(f, Tuple{typeof(1)}, 1)" => "write `invoke(f, Tuple{T...}, values...)`",
                "invoke(f, Tuple{Int}, 1; b = 1, b = 2)" => "the keyword b two times",
                "invoke(f, Tuple{Int}, b = 1, 1)" => "write the keywords of a call after")
            @test is_rejected(in_function("return $expression"), 2, message)
        end
        @test is_rejected(in_function("GC.gc(true, true)\nreturn 1"), 2, "`GC.gc` needs 0 or 1 values")
        @test is_rejected(in_function("unsafe_store!(a)\nreturn 1"), 2, "`unsafe_store!` needs 2 or 3 values")
        @test is_rejected(in_function("unsafe_store!(a, 1, 1, 1)\nreturn 1"), 2, "`unsafe_store!` needs 2 or 3 values")
        for (part, code, message) in (
                ("\$", "\$", "write `\\\$` for the sign"), ("\$1", "\$", "write `\\\$` for the sign"), ("\$end", "\$end", "write `\\\$` for the sign"),
                ("\$in", "\$in", "write `\\\$` for the sign"), ("\$aé", "\$a", "write `\$(name)` when"), ("\$a→", "\$a", "write `\$(name)` when"),
                ("\$()", "()", "`\$(…)` holds one value"), ("\$(a, b)", "(a, b)", "`\$(…)` holds one value"), ("\$(a; b)", "(a; b)", "`\$(…)` holds one value"),
                ("\$(a...)", "(a...)", "`\$(…)` holds one value"), ("\$(x for x in a)", "(x for x in a)", "`\$(…)` holds one value"),
                ("\$(a #= b =#)", "(a #= b =#)", "write the comment outside of the text"), ("\$(a // 2)", "a // 2", "the operators are"),
                ("\$(x = 1)", "x = 1", "an assignment is a statement"))
            # The error is in the line of its part, and the part after it has no error.
            errors = find_read_errors(in_function("return \"a\n$part \$b\""))
            @test (part, length(errors), only(errors).line, startswith(only(errors).message, "`$code`: $message")) == (part, 1, 3, true)
        end
        @test is_rejected(in_function("return \"a\n\$(1 +)\""), 3, "a value is missing before `)`")
        @test is_rejected(in_function("return \"a\$(\""), 2, "this text has no end")
        @test is_rejected(in_function("return \"\"\"\$a\"\"\""), 2, "holds no value")
        @test is_rejected("const A = 1\nconst B = \"\$A\"", 2, "write a constant as")
        @test is_rejected(in_function("return string(a; b = 1)"), 2, "`string` takes no keyword")
        @test is_rejected(in_function("println(a; b = 1)\nreturn a"), 2, "`println` takes no keyword")
        @test is_rejected(in_function("return \"\$(c = c)\""), 2, "gives no value")
        @test is_rejected(in_function("y = \"a \$x\"\nx = 1\nreturn y"), 2, "before it has a value")
        @test isempty(find_read_errors(in_function("return -a")))
        # An operator alone is a value: at the end of a line and before a `,`, a `)` or a `]`.
        @test isempty(find_read_errors(in_function("add = +\nitems = Any[-, !]\nreturn f(<, a) + f(a, ==) + add(1, 2) + (*)(a, 2) + f(a; by = >>>)")))
        for (statement, message) in ("x = f(===, a)" => "a value is missing before `===`", "x = f(&&, a)" => "a value is missing before `&&`", "x = // " => "a value is missing before `//`",
                                     "x = f(; +)" => "write a keyword of a call as", "x = (; +)" => "is an operator, so it can not be a name", "(+, x) = (1, 2)" => "is an operator, so it can not be a name",
                                     "x = (-, a) -> a" => "is an operator, so it can not be a name", "x = hasmethod(+, Tuple{Int})" => "a function as a value")
            @test is_rejected(in_function("$statement\nreturn 1"), 2, message)
        end
        @test is_rejected("function g(+)\n return 1\nend", 1, "is an operator, so it can not be a name") && is_rejected("const ADD = +", 1, "write a constant as")
        # An index has any number of parts, and `a[]` of a variable is an index without a part.
        @test isempty(find_read_errors(in_function("a[1, 2] = a[]\na[] = 1\nx = Int[]\nreturn f(a)[] + a[1, b, a]")))
        @test isempty(find_read_errors(in_function("return 1.5 + .5 + 1. + 1e3 + 1_000.5 + -2.5e-3 + 1.5f0 / Inf - NaN32 + a ^ 2")))
        @test isempty(find_read_errors(in_function("return round(Int, sqrt(1e-400)) + reinterpret(Int, 1.0)")))
        @test isempty(find_read_errors(in_function("x = [1., 2.]\nreturn f(1.) + (1.) + 1.#c\n")))
        @test isempty(find_read_errors(in_function("return -2 ^ 2 + -x ^ -2 + 2 ^ 3 ^ 2 + (-2) ^ 2")))
        @test isempty(find_read_errors(in_function("return 'a' < 'b' && '\\n' != '\\'' && ''' == '\\'' && '\"' == '\\\"' && '\$' == '\\\$' && " *
                                                   "'é' > '\\t' && '\t' == '\\t' && '😀' === Char(128512) && '\\\\' != '\\r' && \"é\"[1] == 'é'")))
        @test isempty(find_read_errors("const E = 'é'\nfunction f(text::String)\n for c in text\n  c == E && return Int(c)\n end\n return 0\nend"))
        @test isempty(find_read_errors(in_function("x = [:a, :push!, :nothing, Symbol(\"b c\")]\nreturn x[1] === :a || x[2] != :b")))
        @test isempty(find_read_errors("const K = :size\nfunction f(s::Symbol)\n return s === K\nend"))
        @test isempty(find_read_errors(in_function("return f(a; b) + f(a, b = 1) + f(a; b = a, c = 2) + f(; b = 1)")))
        @test isempty(find_read_errors("function g(a::Int, b = 2, c::Int = b; d::Int = c, e, f = d)\n return a\nend"))
        @test is_rejected("function g(a::Int = 1, b::Int)\n return a\nend", 1, "write the arguments with a default value after the others")
        @test is_rejected("function g(a, b = 1, ::String)\n return a\nend", 1, "`::String`: write the arguments with a default value after the others")
        @test is_rejected("function g(a::Int; a::Int = 1)\n return a\nend", 1, "two arguments with the name a")
        @test is_rejected(in_function("Inf = 1.0\nreturn 1"), 2, "`Inf` is a value of the language")
        @test isempty(find_read_errors(in_function("GC.gc()\nGC.gc(false)\nreturn 1")))
    end

    @testset "a closure and a local function" begin
        for body in ("return x -> x + a", "return (x, y::Int) -> x", "return () -> a", "return ::Int -> 1", "return function (x)\n return x\nend", "return x -> begin\n y = x\n return y\nend",
                     "f(a) do x, y\n return x\nend\nreturn 1", "f(a) do\n f(1)\nend\nreturn 1", "f(() -> push!(b, a))\nreturn 1", "f(() -> (b.x = a))\nreturn 1", "f(x -> x > 0 && push!(b, x))\nreturn 1",
                     "return x -> if x\n return 1\nelse\n return 2\nend", "return x -> y -> x + y + a", "return f(a; size = x -> x)",
                     "g(x) = x\nreturn g(a)", "g(x)::Int = x\nreturn g(a)", "function g(x::Int)::Int\n return x\nend\nreturn 1", "function g(x)\n x > 0 || return 0\n return g(x - 1)\nend\nreturn g(a)",
                     # A closure with a name of its own, one that a variable of the function hides, and one that changes a variable of the function.
                     "f(a -> a)\nreturn a", "f() do\n a = 1\n return a\nend\nreturn a", "f() do\n x = 1\n return x\nend\nx = 2\nreturn x",
                     # A call of a value, and the type of a value.
                     "g = 3\nreturn g(g)", "return a(1)", "return b.compute(1)(2)", "b.compute(1)\nreturn 1", "return b[1](a)", "return (x -> x)(a)", "return f(a)::Int + 1", "return a::Int", "return !f(a)::Bool",
                     "return (a + 1)::Int", "b && b.show(a)\nreturn 1", "return Base.f(a)",
                     "return ! (x) -> x", "return ! x -> x", "return !(() -> a)")
            @test isempty(find_read_errors(in_function(body)))
        end
        # Julia reads a list after an operator as the arguments of a call of the operator, without a space before the list.
        for closure in ("() -> 1", "(x, y) -> 1", "(x,) -> 1"), sign in ('!', '-', '+', '~')
            @test is_rejected(in_function("return $sign $closure"), 2, "write a closure after an operator in parentheses")
        end
        # Julia reads a text right after a name as the call of a macro, and `abstract type` as the start of a definition.
        for value in ("a", "a.b")
            @test is_rejected(in_function("if $value\"c\" == 1\n return 1\nend\nreturn 2"), 2, "this is not in the language")
        end
        for word in ("abstract", "primitive")
            @test is_rejected(in_function("if b || $word type == 1\n return 1\nend\nreturn 2"), 2, "a value is missing")
        end
        # The block of a closure has the rules of the body of a method.
        @test is_rejected(in_function("return function (x)\n x + 1\nend"), 3, "nothing uses this value")
        @test is_rejected(in_function("f(a) do x\n x > 0 && return 1\nend\nreturn 1"), 2, "a path through the closure ends without `return`")
        @test is_rejected(in_function("function g(x)::Int\n f(x)\nend\nreturn 1"), 2, "a path through g ends without `return`")
        @test is_rejected(in_function("for i in 1:a\n f(() -> break)\nend\nreturn 1"), 3, "no loop is around")
        @test is_rejected(in_function("try\n f(a)\ncatch\n f(() -> rethrow())\nend\nreturn 1"), 5, "`rethrow()` is only in a `catch` block")
        @test is_rejected(in_function("f(() -> requires(a > 0))\nreturn 1"), 2, "`requires` can not be a name here")
        @test is_rejected(in_function("f() do\n requires(a > 0)\n return 1\nend\nreturn 1"), 3, "a `requires` stands only at the start of the body of a method")
        @test is_rejected(in_function("f() do\n declares(pure)\n return 1\nend\nreturn 1"), 3, "a `declares` stands only at the start of the body of a method")
        @test is_rejected(in_function("return begin\n f(a)\nend"), 2, "this is not in the language")
        @test is_rejected(in_function("begin\n f(a)\nend\nreturn 1"), 2, "this is not in the language")
        # The variables that a closure assigns first are its own, and it sees only those of the function that have a value where it stands.
        @test is_rejected(in_function("f(() -> x)\nx = 1\nreturn x"), 2, "a path reads x before it has a value")
        @test is_rejected(in_function("f() do\n y = x\n x = 1\n return y\nend\nreturn 1"), 3, "a path reads x before it has a value")
        @test is_rejected(in_function("if b\n x = 1\nend\nf() do\n return x\nend\nreturn 1"), 6, "a path reads x before it has a value")
        @test isempty(find_read_errors(in_function("x = 1\nf() do\n y = x\n x = y + 1\n return y\nend\nreturn x")))
        # An argument is `name` or `name::Type`.
        for (closure, message) in ("(x = 1) -> x" => "no default value", "(x; y) -> x" => "is no keyword", "(x; y = 1) -> x" => "is no keyword", "(x...) -> x" => "write each argument as",
                                   "x.y -> 1" => "write each argument as", "(x, x) -> x" => "two arguments with the name x", "Int64x::Dict{} -> 1" => "a type is", "function (x, y = 1)\n return x\nend" => "no default value",
                                   "function (x::Int) where T\n return x\nend" => "only a method that starts with `function` has a `where`")
            @test is_rejected(in_function("return $closure"), 2, message)
        end
        @test is_rejected(in_function("return f(function g(x)\n return x\nend)"), 2, "a function with a name is a statement")
        # The name of a local function has one method, and no other value.
        @test is_rejected(in_function("x = g(a)\ng(y) = y\nreturn x"), 2, "a path reads g before it has a value")
        @test is_rejected(in_function("g(x) = x\ng(x, y) = y\nreturn g(a)"), 3, "a local function has one method, and g has one before this one")
        @test is_rejected(in_function("g(x) = x\ng = 3\nreturn g(a)"), 3, "g is a local function here, so it gets no other value")
        @test is_rejected(in_function("g(x) = x\nf(() -> (g = 3))\nreturn g(a)"), 3, "g is a local function here, so it gets no other value")
        @test is_rejected(in_function("g(x) = x\nfor g in 1:3\n f(g)\nend\nreturn g(a)"), 3, "g is a local function here, so it gets no other value")
        @test is_rejected(in_function("a(x) = x\nreturn a(1)"), 2, "a has a value before this place, so a local function needs another name")
        @test is_rejected(in_function("f(a; b = 1)::Int = 2\nreturn 1"), 2, "an argument of a closure has no default value and is no keyword")
        @test is_rejected(in_function("return b.f(a; size = 1)"), 2, "a call of a value takes no keyword")
        @test isempty(find_read_errors(in_function("return f(a)::Dict")))         # the checker knows which types the program has
        @test is_rejected(in_function("return f(a)::Ptr"), 2, "a type is")
        # A condition is moved between two versions of a method, and a closure could hide its arguments.
        @test is_rejected(in_function("requires(f(x -> x > a))\nreturn 1"), 2, "a condition and a `declares` hold no closure")
        @test is_rejected(in_function("provides((r::Int) -> r > a)\nreturn 1"), 2, "a condition and a `declares` hold no closure")
        @test isempty(find_read_errors(in_function("provides((r) -> r > a)\nreturn 1")))
        @test is_rejected(in_function("provides((r) -> return r > a)\nreturn 1"), 2, "a condition and a `declares` hold no closure")
    end

    @testset "type parameters" begin
        print_text(text) = Compiler.print_definitions(Compiler.read_definitions(text, Compiler.make_names()))
        for text in ("struct Box{T}\n x::T\nend", "struct Box{K, V<:Vector{K}} <: Base{K,Vector{V}}\n x::V\nend", "abstract type Base{K, V} end", "abstract type A{T<:Item} <: Base{T,Int} end",
                     "const Cell = Box{Any}", "const Size = Int", "const Boxes = Vector{Box{<:Item}}", "const Any2 = Vector",
                     "function f(x::T)::T where {T}\n return x::T\nend", "function f(x::T) where T<:Int\n return T(x)\nend", "function f(::Type{T}, ::Val{K}) where {T, K}\n return Box{T}(K)\nend",
                     "function f(x::T, y)\n return T\nend", "function f(x::T) where {T}\n return map(x, y::T -> T[y])\nend", "function f()\n return Val{:dark}() === Val(:dark) || Val{-1}() === Val{true}()\nend",
                     "function f(x::Box)\n return x isa Box{<:Item} && x isa Vector || x isa Type{Int}\nend", "function Box{T}(x::T; k::T = 1)::Box{T} where {T}\n return new(x)\nend",
                     "function Box{Vector{T},Val{:a},Int}() where {T<:Item}\n return 1\nend", "function Channel{Int}(x)\n return x\nend")
            @test isempty(find_read_errors(text))
        end
        # A type has one form, and so do the type parameters of a method.
        for (type, form) in ("Vector{<:Any}" => "Vector", "Box{Int,<:Any,<:Any}" => "Box{Int}", "Box{<:Any,Int}" => "Box{<:Any,Int}", "Type{Union{Int,Nothing}}" => "Type{Union{Nothing,Int}}",
                             "Box{Cint, Val{ :a }}" => "Box{Int32,Val{:a}}", "Vector{Val{0_1}}" => "Vector{Val{1}}", "Union{Box{Int},Box{Int, <:Any}}" => "Box{Int}")
            @test print_text("function f(x::$type)\n return x\nend") == "function f(x::$form)\n    return x\nend\n"
        end
        for (written, form) in ("where T" => "{T}", "where {S<:T} where {T}" => "{T, S<:T}", "where {T<:Any, S <: Int}" => "{T, S<:Int}", "where\n{T}" => "{T}", "where {T <:Int}" => "{T<:Int}")
            @test print_text("function f(x) $written\n return x\nend") == "function f(x) where $form\n    return x\nend\n"
        end
        for (text, message) in ("function f(x::T) where {}\n return x\nend" => "write a type parameter as", "function f(x::T) where {T>:Int}\n return x\nend" => "write a type parameter as",
                                "function f(x::T) where {Int<:T<:Any}\n return x\nend" => "write a type parameter as", "struct Box{}\nend" => "write a type parameter as",
                                "function f(x::T) where {T, T}\n return x\nend" => "there are two type parameters with the name T", "function f(x::S) where {S<:T, T}\n return x\nend" => "the limit of S can name only the type parameters before it, and not T",
                                "function f(x::T) where {T<:Vector{T}}\n return x\nend" => "the limit of T can name only the type parameters before it, and not T",
                                "function f(x::Vector{S}) where {T, S<:Union{Nothing,T}}\n return x\nend" => "`Union{Nothing,T}`: a union with the type parameter T can not be a limit",
                                "function f(x::Vector{<:Union{T,Int}}) where {T}\n return x\nend" => "`Union{T,Int}`: a union with the type parameter T can not be a limit",
                                "struct Two{T, S<:Union{Nothing,T}}\n one::T\n two::S\nend" => "`Union{Nothing,T}`: a union with the type parameter T can not be a limit",
                                "struct Box{Int}\nend" => "Int has a meaning here", "function f(x) where {T, Any}\n return x\nend" => "Any has a meaning here", "function f(T::T) where {T}\n return 1\nend" => "`T` is a type parameter here, so it can not be a variable",
                                "struct Box{T} <: T\nend" => "T is no abstract type", "struct Box{T} <: Base{<:T}\nend" => "write each type in the braces here", "struct Box <: Any{Int}\nend" => "nothing stands in braces behind `Any`",
                                "struct Box <: Vector{Int}\nend" => "Vector is no abstract type", "function f(x::T{Int}) where {T}\n return x\nend" => "T is a type parameter, so nothing stands in braces behind it",
                                "function f(x::Vector{T} where {T})\n return x\nend" => "a type has no `where` of its own", "const Boxes = Vector{Box{T}} where {T}" => "a type has no `where` of its own",
                                "function Box{T} end" => "write a method of a type in braces as `function Box{T}(value) where {T}`", "function Box{T}{S}(x) where {T, S}\n return x\nend" => "a method of a type in braces",
                                "function Box{}(x)\n return x\nend" => "a method of a type in braces", "function Box{Int; T}(x)\n return x\nend" => "a method of a type in braces", "function Box{Int T}(x)\n return x\nend" => "a method of a type in braces",
                                "function Box{<:Item}(x)\n return x\nend" => "write each type in the braces here", "function Box{:a}(x)\n return x\nend" => "`Val` takes a symbol",
                                "function T{Int}(x) where {T}\n return x\nend" => "T is a type parameter, so nothing stands in braces behind it", "function Int{T}(x) where {T}\n return x\nend" => "Int is a type of the language",
                                "function Vector{T}(x) where {T}\n return x\nend" => "Vector is a type of the language", "function length{T}(x) where {T}\n return x\nend" => "length is a function of the language", "f(x::T) where {T} = x" => "write the function with `function`",
                                "function f(x::Vector{:a})\n return x\nend" => "`Val` takes a symbol", "function f(x::Val{Int})\n return x\nend" => "`Val` takes a symbol", "function f(x::Val{K})\n return x\nend" => "`Val` takes a symbol",
                                "function f(x::Type{Int,Int})\n return x\nend" => "a type is", "function f(x::Ptr{<:Int})\n return x\nend" => "a type is", "function f(x::Union{Int,<:Item})\n return x\nend" => "a type is",
                                "function f(x::length{Int})\n return x\nend" => "nothing stands in braces behind `length`")
            @test is_rejected(text, 1, message)
        end
        for (statement, message) in ("T = 3" => "`T` is a type parameter here", "for T in x\n f(T)\nend" => "`T` is a type parameter here", "f(T -> 1)" => "`T` is a type parameter here", "g(y::S) where {S} = y" => "only a method that starts with `function` has a `where`",
                                     "function g(y::S) where {S}\n return y\nend" => "only a method that starts with `function` has a `where`", "f(Val{:a}(x))" => "write `Val{:dark}()` without a value", "f(Val())" => "`Val` needs 1 value",
                                     "f(Box{<:T}(x))" => "write each type in the braces here", "f(Vector{T}(x))" => "", "f(Type{T}(x))" => "", "f(Tuple{T}(x))" => "", "f(T(x; a = 1))" => "a call of a value takes no keyword", "f(Int <: T)" => "the operators are")
            @test is_rejected("function f(x::T) where {T}\n $statement\n return 1\nend", 2, message)
        end
        @test is_rejected("struct Box{T}\n x::T\n function Box(x::T) where {T}\n  return new{T}(x; a = 1)\n end\nend", 4, "`new{T}` takes no keyword")
        # A new name for a definition can be the one of its type parameter, which then hides it, as in Julia.
        @test isempty(find_read_errors("struct Box{Box}\n x::Box\n function Box(x::Box) where {Box}\n  return new{Box}(x)\n end\nend\nabstract type Item{Item} end\nfunction f(x::f) where {f}\n return f\nend"))
        # A method in a struct does not see the type parameters of the struct, as in Julia.
        @test isempty(find_read_errors("struct Box{T}\n x::T\n function Box(T::Int)\n  return new{Int}(T)\n end\nend"))
    end

    @testset "the slot of a method of a type in braces" begin
        find_slot(signature) = get_slot(only(read_definitions("function $signature\n return 1\nend")))
        for (signature, slot) in ("Box{T}(x) where {T}" => "Box{#1}(Any)", "Box{T}(x::T) where {T<:Item}" => "Box{#1<:Item}(#1)", "Box{T,S}(x::S) where {S, T}" => "Box{#1,#2}(#2)", "Box{Int}(x)" => "Box{Int}(Any)",
                                  "Box{Vector{T}}() where {T}" => "Box{Vector{#1}}()", "Box{T}(x::S) where {T, S<:T}" => "Box{#1}(#1)", "Box{T}(x::S, y::S) where {T, S<:T}" => "Box{#1}(#2<:#1, #2)",
                                  "Box{T}(x; k::T = 1) where {T}" => "Box{#1}(Any)", "Box{T,Int}(x::Vector{T}) where {T}" => "Box{#1,Int}(Vector{#1})")
            @test find_slot(signature) == slot
        end
    end

    @testset "the slot of a method has no name of a type parameter" begin
        find_slot(signature) = get_slot(only(read_definitions("function $signature\n return 1\nend")))
        for (signature, slot) in ("f(x::T) where {T}" => "f(Any)", "f(x::T) where {T<:Item}" => "f(Item)", "f(::Type{T}) where {T}" => "f(Type)", "f(::Type{T}) where {T<:Item}" => "f(Type{<:Item})",
                                  "f(x::Vector{T}) where {T<:Item}" => "f(Vector{<:Item})", "f(x::T, y::T) where {T}" => "f(#1, #1)", "f(x::T, y::Vector{S}) where {T, S<:T}" => "f(Any, Vector)", "f(x::T, y::S) where {T<:Item, S<:T}" => "f(Item, Item)",
                                  "f(x::T, y::T, z::Vector{S}) where {T, S<:T}" => "f(#1, #1, Vector{<:#1})",
                                  "f(x::T, y::S) where {T<:Item, S<:Vector{T}}" => "f(#1<:Item, Vector{#1})", "f(x::Vector{Vector{T}}) where {T}" => "f(Vector{Vector{#1}})", "f(x::Union{Nothing,T}) where {T<:Item}" => "f(Union{Nothing,Item})",
                                  "f(x::Box{T,T}) where {T<:Int}" => "f(Box{#1<:Int,#1})", "f(x::Int; y::T = 1) where {T}" => "f(Int)", "f(x::Box{Int,T}) where {T}" => "f(Box{Int})",
                                  "f(x::Tuple{T,Int}) where {T}" => "f(Tuple{Any,Int})", "f(x::Tuple{T,T}) where {T}" => "f(Tuple{#1,#1})", "f(x::Tuple{Vector{T},Tuple{}}) where {T<:Item}" => "f(Tuple{Vector{<:Item},Tuple{}})",
                                  "f(x::Vector{Tuple{T,Int}}) where {T<:Item}" => "f(Vector{Tuple{#1<:Item,Int}})")
            @test find_slot(signature) == slot
            # The types of the slot give the slot again.
            names = Compiler.make_names()
            types = Compiler.get_slot_types(names, Compiler.get_number!(names, slot))
            @test "f(" * join((names.texts[type] for type in types), ", ") * ")" == slot
        end
        # Two texts with one slot define one method.
        for (one, other) in ("f(x::Item)" => "f(x::T) where {T<:Item}", "f(x::A, y::Vector{A}) where {A}" => "f(x::B, z::Vector{B}) where {B}", "f(x::Vector)" => "f(x::Vector{T}) where {T}",
                             "f(x::Union{A,Vector{B}}, y::Box{A,B}) where {A, B}" => "f(x::Union{Vector{A},B}, y::Box{B,A}) where {A, B}")
            @test find_slot(one) == find_slot(other)
            @test is_rejected("function $one\n return 1\nend\nfunction $other\n return 2\nend", 4, "two times")
        end
        @test isempty(find_read_errors("function f(x::T, y::T) where {T}\n return 1\nend\nfunction f(x::T, y::S) where {T, S}\n return 2\nend"))
    end

    @testset "a tuple, and a value that is taken apart" begin
        for body in ("return (a, a)", "return a, a", "return (a,)", "return ()", "x = a, (b, ())\nreturn x[2][1]", "x, y = a, b\nreturn x", "(x, y) = f(a)\nreturn y", "x, = f(a)\nreturn x", "(x,) = f(a)\nreturn x",
                     "x, _, __ = f(a)\nreturn x", "x, x = f(a)\nreturn x", "a, b.c, b[1], b.d[a].e = f(a)\nreturn a", "for (x, y) in f(a)\n g(x, y)\nend\nreturn 1", "for (x, _) in f(a)\n g(x)\nend\nreturn 1",
                     "for ((x, y)) in f(a)\n g(x, y)\nend\nreturn 1", "for x in (1, a)\n g(x)\nend\nreturn 1", "return ((x, y),) -> x + y", "return ((x, _)::Tuple{Int,Any}, z) -> x + z", "return ((x, y)) -> x + y",
                     "return function ((x, y))\n return x\nend", "f(b) do (x, y), z\n return x + z\nend\nreturn 1", "return Tuple{Int,Vector{Tuple{}}}[]", "return NTuple{3,Int}[]", "return a isa Tuple{Int,Any}")
            @test isempty(find_read_errors(in_function(body)))
        end
        # Each place gets its part before the next statement, and a part that nobody uses gives no variable.
        @test is_rejected(in_function("if b\n x, y = a, a\nend\nreturn y"), 5, "a path reads y before it has a value")
        @test is_rejected(in_function("x, y = a, x\nreturn y"), 2, "a path reads x before it has a value")
        @test is_rejected(in_function("for (x, y) in f(a)\nend\nreturn x"), 4, "before it has a value")
        @test is_rejected(in_function("x, _ = f(a)\nreturn _"), 3, "`_` can not be a name")
        for (statement, message) in ("(x, y), z = f(a)" => "each part of a tuple goes to", "x, 1 = f(a)" => "each part of a tuple goes to", "() = f(a)" => "only a variable, a field or an element",
                                     "x, rest... = f(a)" => "`...` in a tuple is not in the language yet", "(; x, y) = f(a)" => "only a variable, a field or an element",
                                     "x = (a, f(a)...)" => "`...` in a tuple is not in the language yet", "x = f(a)..., a" => "`...` in a tuple is not in the language yet",
                                     "Cint, x = f(a)" => "`Cint` is a type of the language, so it can not be a variable", "x, y += f(a)" => "write the whole assignment", "a, b" => "nothing uses this value",
                                     "x = - (a, a)" => "no space stands between an operator and the values of its call")
            @test is_rejected(in_function("$statement\nreturn 1"), 2, message)
        end
        # The `=` after the last comma is in the same line, and a value after a comma can be in the next line.
        @test isempty(find_read_errors(in_function("x,\na, = f(a)\nreturn x")))
        for statement in ("x,\n= f(a)", "x, # the first part\n= f(a)", "x, a,\n= f(a)")
            @test is_rejected(in_function("$statement\nreturn 1"), 3, "a value is missing")
        end
        for head in ("(x, y.z)", "(x, 1)", "()", "(x, (y, z))", "(x::Int, y)")
            @test is_rejected(in_function("for $head in f(a)\nend\nreturn 1"), 2, "write a loop as")
        end
        for closure in ("((x, 1),) -> x", "((x, (y, z)),) -> x", "((x::Int, y),) -> x", "(() , y) -> y")
            @test is_rejected(in_function("return $closure"), 2, "write each argument as")
        end
        @test is_rejected(in_function("return ((x, x),) -> x"), 2, "two arguments with the name x")
        @test is_rejected(in_function("return ((x, y), x) -> x"), 2, "two arguments with the name x")
        @test is_rejected("function f((x, y))\n return x\nend", 1, "write each argument as")
        for type in ("NTuple", "NTuple{Int}", "NTuple{Int,3}", "NTuple{101,Int}", "NTuple{-1,Int}", "NTuple{3,Int,Int}")
            @test !isempty(find_read_errors("function f(x::$type)\n return 1\nend"))
        end
        @test is_rejected("function f(x::NTuple{101,Int})\n return 1\nend", 1, "a number from 0 to 100")
        @test is_rejected("function f(x::Tuple)\n return 1\nend", 1, "a type is")
        @test is_rejected("function f(x::Tuple{Int,1})\n return 1\nend", 1, "a type is")
        @test isempty(find_read_errors("function f(x::NTuple{0,Int}, y::NTuple{100,Tuple{Int,f}})::Tuple{}\n return ()\nend"))
    end

    @testset "a tuple with names" begin
        for body in ("return (x = a, y = a)", "return (x = a,)", "return (;)", "return (; a)", "return (; a, x = 1)", "return (; b.c, x = b.d[1])", "return (length = a, requires = 1)", "x = (y = (z = a,), w = (1, (; a)))\nreturn x.y.z",
                     "x, y = (z = 1, w = 2)\nreturn x", "return f((; a); b = (c = a,))", "return @NamedTuple{x::Int,y}[]", "return f(@NamedTuple{a,b::Int}, NamedTuple)", "return a isa @NamedTuple{x::Tuple{Int,Any}} || a isa NamedTuple", "return NamedTuple[]")
            @test isempty(find_read_errors(in_function(body)))
        end
        for (value, message) in ("(x = 1, a)" => "each part of a tuple with names has a name", "(1, x = 1)" => "each part of a tuple with names has a name", "(a.b = 1,)" => "each part of a tuple with names has a name",
                                 "(; a[1])" => "each part of a tuple with names has a name", "(x = 1, z = 3; y = 2)" => "each part of a tuple with names has a name", "(; a...)" => "`...` and `=>` in a tuple with names",
                                 "(; :a => 1)" => "`...` and `=>` in a tuple with names", "(x = 1, x = 2)" => "there are two parts with the name x", "(; a, a = 2)" => "there are two parts with the name a",
                                 "(_ = 1,)" => "`_` can not be a name", "(x = c,)" => "", "(x = y = 1,)" => "an assignment is a statement", "@NamedTuple{x::Int, x::Int}[]" => "there are two parts with the name x",
                                 "@NamedTuple{1}[]" => "write the type of a tuple with names as", "NamedTuple{(:x,),Tuple{Int}}[]" => "write the type of a tuple with names as", "@Other{x::Int}[]" => "",
                                 "@ NamedTuple{x::Int}[]" => "this is not in the language", "@#= c =#NamedTuple{x::Int}[]" => "this is not in the language", "@NamedTuple {x::Int}[]" => "this is not in the language",
                                 "NamedTuple(b)" => "write a tuple with names as `(width = 3, height = 4)`", "@NamedTuple{x::Int}((1,))" => "write a tuple with names as `(width = 3, height = 4)`")
            message == "" || @test is_rejected(in_function("return $value"), 2, message)
        end
        # A struct in the type of a part is a use, and the name of a part is none.
        names = Compiler.make_names()
        reading = Compiler.read_definitions("function f(x::@NamedTuple{Box::Vector{Item},y::Int})\n return (Box = 1, Other = x.y)\nend", names)
        @test isempty(reading.error_lines)
        uses = Compiler.collect_uses(names, only(reading.definitions).tree)
        @test [names.texts[Compiler.get_used_name(names, use)] for use in uses if use.role == Compiler.USE_TYPE] == ["Item"]
        @test !any(use -> names.texts[Compiler.get_used_name(names, use)] in ("Box", "Other"), uses)
        Compiler.set_used_name!(names, only(use for use in uses if use.role == Compiler.USE_TYPE), Compiler.get_number!(names, "Thing"))
        @test names.texts[only(reading.definitions).tree.children[1].children[1].children[1].name] == "NamedTuple{:Box,:y,Tuple{Vector{Thing},Int}}"
    end

    @testset "each path returns, and each statement can run" begin
        @test isempty(find_read_errors("function f()\nend"))
        @test is_rejected("function f()::Int\nend", 1, "ends without `return`")
        @test is_rejected(in_function("if b\nreturn 1\nend"), 1, "ends without `return`")
        @test is_rejected(in_function("if b\nreturn 1\nelseif b\nx = 1\nelse\nreturn 2\nend"), 1, "ends without `return`")
        @test is_rejected(in_function("return 1\nreturn 2"), 3, "can never run")
        @test is_rejected(in_function("if b\nreturn 1\nelse\nreturn 2\nend\nx = 3"), 7, "can never run")
        @test is_rejected(in_function("while true\nend\nreturn 1"), 4, "can never run")
        @test is_rejected(in_function("while b\nbreak\na = 1\nend\nreturn 1"), 4, "can never run")
        @test is_rejected(in_function("error(\"\")\nreturn 1"), 3, "can never run")
        @test is_rejected(in_function("while true\nif b\nbreak\nend\nreturn 1\nend"), 1, "ends without `return`")
    end

    @testset "each path gives a variable its value before a read" begin
        @test is_rejected(in_function("if b\nx = 1\nend\nreturn x"), 5, "before it has a value")
        @test is_rejected(in_function("if b\nx = 1\nelse\ny = 1\nend\nreturn x"), 7, "before it has a value")
        @test is_rejected(in_function("y = x\nx = 1\nreturn y"), 2, "before it has a value")
        @test is_rejected(in_function("x = x\nreturn x"), 2, "before it has a value")
        @test is_rejected(in_function("if b\nx = 1\nelse\nreturn x\nend\nreturn x"), 5, "before it has a value")
        @test isempty(find_read_errors(in_function("if b\nx = 1\nelse\nreturn 0\nend\nreturn x")))
        # Julia has a new variable in each pass of a loop, when only the loop assigns it.
        @test is_rejected(in_function("while b\nx = 1\nend\nreturn x"), 5, "before it has a value")
        @test is_rejected(in_function("for i in 1:3\nx = 1\nend\nreturn x"), 5, "before it has a value")
        @test is_rejected(in_function("for i in 1:3\nif i > 1\na = x\nend\nx = 1\nend\nreturn 1"), 4, "before it has a value")
    end

    @testset "a condition stands at the start of the body of a method" begin
        @test isempty(find_read_errors(in_function("requires(a > 0 && b)\nprovides(r -> r > a)\nreturn a")))
        @test isempty(find_read_errors(in_function("# what the caller gives\nrequires(b)\nreturn a")))
        @test is_rejected(in_function("x = 1\nrequires(a > 0)\nreturn x"), 3, "a `requires` stands only at the start of the body of a method, before each other statement")
        @test is_rejected(in_function("if b\nrequires(a > 0)\nend\nreturn a"), 3, "a `requires` stands only at the start of the body of a method")
        @test is_rejected(in_function("provides(r -> r > 0)\nrequires(a > 0)\nreturn a"), 3, "each `requires` stands before each `provides`")
        @test is_rejected(in_function("requires(a > 0 b)\nreturn a"), 2, "a `requires` has one condition, and `)` is missing after it")
        # A condition can have a level, 1 or 2, as a second argument.
        @test isempty(find_read_errors(in_function("requires(a > 0, 2)\nprovides(r -> r > a, 1)\nprovides(a > 0, 2)\nreturn a")))
        @test is_rejected(in_function("requires(a > 0, b)\nreturn a"), 2, "the level of a condition is 1 or 2")
        @test is_rejected(in_function("provides(r -> r > a, 3)\nreturn a"), 2, "the level of a condition is 1 or 2")
        @test is_rejected(in_function("requires(a > 0, 0)\nreturn a"), 2, "the level of a condition is 1 or 2")
        @test is_rejected(in_function("requires(a > 0, 2, 1)\nreturn a"), 2, "`)` is missing after the level of a `requires`")
        @test is_rejected(in_function("requires(x > 0)\nx = a\nreturn x"), 2, "a path reads x before it has a value")
        @test is_rejected(in_function("requires (a > 0)\nreturn a"), 2, "a new line or `;` is missing between two statements")
        # The name of the result is new in the method.
        @test is_rejected(in_function("provides(a -> a > 0)\nreturn a"), 2, "the result needs a name that no argument and no variable has, a is one")
        @test is_rejected(in_function("provides(x -> x > 0)\nx = a\nreturn x"), 2, "the result needs a name that no argument and no variable has, x is one")
        # `requires` and `provides` are no names of a variable or of a function, but a field can have them.
        @test is_rejected(in_function("x = requires(a)\nreturn a"), 2, "`requires` can not be a name here")
        @test is_rejected("function provides(a::Int)\n    return a\nend", 1, "`provides` can not be a name here")
        @test isempty(find_read_errors("struct Contract\n    requires::Int\n    provides::Bool\nend\nfunction f(c::Contract)\n    return c.requires\nend"))
        # Only the join of the parts of a method reads the mark of an argument.
        @test is_rejected(in_function("x = var\"#1\"\nreturn a"), 2, "a name can not be in quotes")
    end

    @testset "`try`, `catch`, `finally`, `throw` and `rethrow`" begin
        @test isempty(find_read_errors(in_function("try\nx = a\ncatch exception\nreturn 1\nfinally\na = 2\nend\nreturn a")))
        @test isempty(find_read_errors(in_function("try\na = 1\nfinally\nfor i in 1:3\nbreak\nend\nend\nreturn a")))
        @test isempty(find_read_errors(in_function("try\nreturn a\ncatch\nthrow(a)\nend")))
        @test is_rejected(in_function("x = try\na\ncatch\nend\nreturn x"), 2, "a `try` is a statement and gives no value")
        @test is_rejected(in_function("try\na = 1\ncatch\na = 2\nelse\na = 3\nend\nreturn a"), 2, "an `else` of a `try` is not in the language")
        @test is_rejected(in_function("try\na = 1\nend\nreturn a"), 4, "a `try` needs a `catch` or a `finally`")
        # A jump out of a `finally` would hide the exception that the `finally` throws again.
        @test is_rejected(in_function("try\na = 1\nfinally\nreturn a\nend"), 5, "a `finally` block runs to its end")
        @test is_rejected(in_function("for i in 1:a\ntry\na = i\nfinally\nbreak\nend\nend\nreturn a"), 6, "a `finally` block runs to its end")
        @test is_rejected(in_function("for i in 1:a\ntry\na = i\nfinally\ncontinue\nend\nend\nreturn a"), 6, "a `finally` block runs to its end")
        @test is_rejected(in_function("if b\nrethrow()\nend\nreturn a"), 3, "`rethrow()` is only in a `catch` block")
        @test is_rejected(in_function("try\na = 1\ncatch\nrethrow(a)\nend\nreturn a"), 5, "`rethrow` takes no value")
        @test is_rejected(in_function("return catch_backtrace()"), 2, "`catch_backtrace()` is only in a `catch` block")
        @test is_rejected(in_function("try\na = 1\nfinally\nf(catch_backtrace())\nend\nreturn a"), 5, "`catch_backtrace()` is only in a `catch` block")
        @test is_rejected(in_function("try\na = 1\ncatch\nf(catch_backtrace(a))\nend\nreturn a"), 5, "`catch_backtrace` takes no value")
        @test is_rejected("function catch_backtrace()\n    return 1\nend", 1, "catch_backtrace is a function of the language")
        # A variable that gets its first value in a `try` or a `catch` has no value after it, as in Julia.
        @test is_rejected(in_function("try\nx = 1\ncatch\nx = 2\nend\nreturn x"), 7, "a path reads x before it has a value")
        @test is_rejected(in_function("try\nthrow(a)\ncatch\nthrow(a)\nend\nreturn a"), 7, "this can never run")
        @test is_rejected("struct ErrorException\n    msg::String\nend", 1, "ErrorException is a type of the language")
        @test is_rejected("abstract type Exception end", 1, "Exception is a type of the language")
    end

    @testset "a `declares` stands after the conditions of a method" begin
        @test isempty(find_read_errors(in_function("declares(terminates)\nreturn a")))
        @test isempty(find_read_errors(in_function("requires(a > 0)\nprovides(r -> r > a)\n# why it ends\ndeclares(terminates, decreases = a)\ndeclares(pure)\nreturn a")))
        @test isempty(find_read_errors(in_function("declares(terminates, decreases = a, bound = a + 1)\nreturn a")))
        place = "a `declares` stands only at the start of the body of a method, after each condition and before each other statement, and as the first statement of a `while`"
        @test is_rejected(in_function("x = 1\ndeclares(terminates)\nreturn x"), 3, place)
        @test is_rejected(in_function("if b\ndeclares(terminates)\nend\nreturn a"), 3, place)
        @test is_rejected(in_function("declares(terminates)\nrequires(a > 0)\nreturn a"), 3, "each condition stands before each `declares`")
        @test is_rejected(in_function("declares(terminates)\nprovides(r -> r > 0)\nreturn a"), 3, "each condition stands before each `declares`")
        @test is_rejected(in_function("declares()\nreturn a"), 2, "a `declares` starts with the name of a fact, as in `declares(terminates)`")
        @test is_rejected(in_function("declares(1)\nreturn a"), 2, "a `declares` starts with the name of a fact")
        for value in ("is_positive(a)", "a > 0", "a.b", "f() do\n return 1\n end")
            @test is_rejected(in_function("declares($value)\nreturn a"), 2, "a `declares` starts with the name of a fact")
        end
        # A value without a name stands before each value with a name.
        @test isempty(find_read_errors(in_function("declares(writes, a, b)\nreturn a")))
        @test isempty(find_read_errors(in_function("declares(terminates, a + 1, decreases = a)\nreturn a")))
        @test is_rejected(in_function("declares(terminates, decreases = a, b)\nreturn a"), 2,
                          "a value of a `declares` without a name stands before each value with a name, as in `declares(writes, counter)`")
        @test is_rejected(in_function("declares(terminates, decreases = a b)\nreturn a"), 2, "`,` or `)` is missing in a `declares`")
        @test is_rejected(in_function("declares (terminates)\nreturn a"), 2, "a new line or `;` is missing between two statements")
        # A value reads the values of the call, as a `requires` does.
        @test is_rejected(in_function("declares(terminates, decreases = x)\nx = a\nreturn x"), 2, "a path reads x before it has a value")
        # The first statement of a `while` can be a `declares`, which reads the variables that have a value there.
        @test isempty(find_read_errors(in_function("x = a\nwhile x > 0\n# why it ends\ndeclares(ends, measure = x)\nx = x - 1\nend\nreturn x")))
        @test is_rejected(in_function("while a > 0\ndeclares(ends, measure = x)\nx = 1\na = a - x\nend\nreturn a"), 3, "a path reads x before it has a value")
        @test is_rejected(in_function("while a > 0\na = a - 1\ndeclares(ends, measure = a)\nend\nreturn a"), 4, place)
        @test is_rejected(in_function("while a > 0\ndeclares(ends, measure = a)\ndeclares(ends, measure = a)\na = a - 1\nend\nreturn a"), 4, place)
        @test is_rejected(in_function("for x in 1:a\ndeclares(ends, measure = x)\na = x\nend\nreturn a"), 3, place)
        # The line of a function with its set. Its first name is the function.
        @test isempty(find_read_errors("function area end\nkeeps(width, Algorithm, ends)\nkeeps(height, reads_only)"))
        for text in ("keeps(area)", "keeps()", "keeps(area, 1)", "keeps(area; ends)")
            @test is_rejected(text, 1, "write the restrictions of a function as `keeps(area, Algorithm, ends)`")
        end
        @test is_rejected("function area end\nkeeps(area, ends)", 2, "the text defines area two times")
        @test is_rejected("keeps(length, ends)", 1, "length is a function of the language")
        @test is_rejected("keeps(area, ends) + 1", 1, "the top level holds only")
        # `declares` is no name of a variable or of a function, but a field can have it.
        @test is_rejected(in_function("x = declares(a)\nreturn a"), 2, "`declares` can not be a name here")
        @test is_rejected("function declares(a::Int)\n    return a\nend", 1, "`declares` can not be a name here")
        @test isempty(find_read_errors("struct Contract\n    declares::Int\nend\nfunction f(c::Contract)\n    return c.declares\nend"))
    end

    @testset "a `keeps` stands after the declarations of a method, and a set of restrictions is a constant" begin
        @test isempty(find_read_errors(in_function("keeps(ends)\nreturn a")))
        @test isempty(find_read_errors(in_function("requires(a > 0)\ndeclares(pure)\n# the smaller language\nkeeps(Algorithm, reads_only)\nreturn a")))
        place = "a `keeps` stands only at the start of the body of a method, one time, after each `declares` and before each other statement"
        @test is_rejected(in_function("x = 1\nkeeps(ends)\nreturn x"), 3, place)
        @test is_rejected(in_function("if b\nkeeps(ends)\nend\nreturn a"), 3, place)
        @test is_rejected(in_function("while a > 0\nkeeps(ends)\na = a - 1\nend\nreturn a"), 3, place)
        @test is_rejected(in_function("keeps(ends)\nkeeps(reads_only)\nreturn a"), 3, place)
        @test is_rejected(in_function("keeps(ends)\ndeclares(pure)\nreturn a"), 3, place)
        @test is_rejected(in_function("keeps(ends)\nrequires(a > 0)\nreturn a"), 3, place)
        form = "write the restrictions of a method as `keeps(Algorithm, ends)`"
        @test is_rejected(in_function("keeps()\nreturn a"), 2, form)
        @test is_rejected(in_function("keeps(1)\nreturn a"), 2, form)
        @test is_rejected(in_function("keeps(ends; reads_only)\nreturn a"), 2, form)
        # A word is a restriction also when a variable has its name. Another name of a variable is an error.
        @test isempty(find_read_errors("function f(ends::Int)\n    keeps(ends)\n    return ends\nend"))
        @test is_rejected(in_function("keeps(a)\nreturn a"), 2, "a is a variable here")
        @test isempty(find_read_errors("function f(a::ends) where {ends}\n    keeps(ends)\n    return a\nend"))
        @test is_rejected("function f(a::T) where {T}\n    keeps(T)\n    return a\nend", 2, "T is a type parameter here")
        @test is_rejected(in_function("keeps(x)\nx = a\nreturn x"), 2, "x is a variable here")
        @test isempty(find_read_errors("const Algorithm = restrictions(no_outside_effect, ends)\nconst Query = restrictions(Algorithm, reads_only)"))
        form = "write a set of restrictions as `const Algorithm = restrictions(no_outside_effect, exact_types)`"
        @test is_rejected("const Algorithm = restrictions()", 1, form)
        @test is_rejected("const Algorithm = restrictions(ends, 1)", 1, form)
        @test is_rejected("const ends = restrictions(reads_only)", 1, "`ends` is a restriction of the language, so it can not be the name of a set")
        @test isempty(find_read_errors("const ends = 1"))
        # The two words are no names of a variable or of a function, but a field can have them.
        @test is_rejected(in_function("x = keeps(ends)\nreturn a"), 2, "`keeps` can not be a name here")
        @test is_rejected(in_function("x = restrictions(ends)\nreturn a"), 2, "`restrictions` can not be a name here; `restrictions(…)` stands only as the value of a constant")
        @test is_rejected("function keeps(a::Int)\n    return a\nend", 1, "`keeps` can not be a name here")
        @test is_rejected("const restrictions = 1", 1, "`restrictions` can not be a name here")
        @test isempty(find_read_errors("struct Contract\n    keeps::Int\n    restrictions::Int\nend\nfunction f(c::Contract)\n    return c.keeps + c.restrictions\nend"))
    end

    @testset "a `maintains` gives the condition of a struct" begin
        list = "mutable struct List\n items::Vector{Int}\n count::Int\nend\n"
        @test get_slot.(read_definitions(list * "# the items in use\nmaintains(List, list -> list.count <= length(list.items))")) == ["List", "maintains(List)"]
        @test get_slot.(read_definitions("maintains(List, (list,) -> list.count > 0); $list")) == ["maintains(List)", "List"]
        form = "write what each value of a struct keeps as `maintains(List, list -> list.count <= length(list.items))`, with the struct and one condition"
        for text in ("maintains()", "maintains(List)", "maintains(List, true)", "maintains(list -> list.count > 0)", "maintains(List, list -> list.count > 0, 2)",
                     "maintains(List, () -> true)", "maintains(List, (list, other) -> true)", "maintains(List, list::List -> true)", "maintains(1, list -> true)",
                     "maintains(List; list -> true)", "maintains = 1", "maintains", "maintains(List, list -> list.count > 0) && true", "maintains(List, list -> return list.count > 0)",
                     "function maintains(list::List)\n return true\nend", "function Base.maintains(list::List)\n return true\nend")
            @test is_rejected(text, 1, form)
        end
        for type in ("Int", "Vector{Int}", "Any", "String")
            @test is_rejected("maintains($type, value -> true)", 1, "a `maintains` names a struct of the program")
        end
        @test get_slot.(read_definitions("maintains(Box{Int}, box -> box.size > 0)\nmaintains(Box, box -> box.size > 0)")) == ["maintains(Box{Int})", "maintains(Box)"]
        @test is_rejected("maintains(List, list -> list.count > 0)\nmaintains(List, list -> list.count < 9)", 2,
                          "the text defines maintains(List) two times; write one `maintains` for a struct, with `&&` between its conditions")
        @test is_rejected("maintains(List, list -> has_all(item -> item > 0, list))", 1, "a condition and a `declares` hold no closure")
        @test is_rejected("maintains(List, list -> begin\n list.count = 1\n true\nend)", 1, form)
        # An error in a definition ends before the next `maintains`.
        @test length(find_read_errors("struct List\n count::\nend\nmaintains(List, list -> )")) == 2
        # The word is no other name, but a field can have it.
        @test is_rejected(in_function("return maintains(a)"), 2, "`maintains` can not be a name here; a `maintains` stands only at the top level")
        @test is_rejected(in_function("maintains(List, list -> true)\nreturn a"), 2, "`maintains` can not be a name here")
        @test is_rejected(in_function("maintains = a\nreturn a"), 2, "`maintains` can not be a name here")
        @test is_rejected(in_function("return hasmethod(maintains, Tuple{Int})"), 2, "`maintains` can not be a name here")
        @test is_rejected("const maintains = 1", 1, "`maintains` can not be a name here")
        @test is_rejected("keeps(maintains, ends)", 1, "`maintains` can not be a name here") && is_rejected("function maintains end", 1, "`maintains` can not be a name here")
        @test isempty(find_read_errors("struct Rule\n maintains::Int\nend\nfunction f(rule::Rule)\n return rule.maintains\nend"))
    end

    @testset "a text with an error gives each error with its line" begin
        errors = find_read_errors("# a comment\nstruct A\n x::Dict{}\nend\n\nfunction f()\n return 0x10\nend\n")
        @test [error.line for error in errors] == [3, 7]
        @test first(find_read_errors("function f()\n x = = 1\n return x\nend\n")).line == 2
        @test first(find_read_errors("function f()\n return 1\n")).line == 3
        @test occursin("line 1: ", sprint(showerror, ReadException(find_read_errors("x = 1"))))
    end

    @testset "a `\\` as the last byte of the text leaves a text or a letter in quotes without an end" begin
        @test is_rejected("const A = \"a\\", 1, "this text has no end")
        @test is_rejected("const A = '\\", 1, "this letter in quotes has no end")
    end

    @testset "a definition keeps its comments" begin
        text = """
        # the head of the text

        # about A, é
        struct A end; struct B end # about B

        #= a comment
        on two lines =#
        function f() # in f
            # é
            return 1
        end ; # after f
        """
        definitions = read_definitions(text)
        @test [definition.text for definition in definitions] == [
            "# the head of the text\n\n# about A, é\nstruct A end", "struct B end # about B",
            "#= a comment\non two lines =#\nfunction f() # in f\n    # é\n    return 1\nend ; # after f"]
        @test [definition.line for definition in definitions] == [4, 1, 3]
        for definition in definitions
            @test only(read_definitions(definition.text)).text == definition.text
        end
        @test is_rejected(text * "\n# the end\n", 13, "no definition is below this comment")
    end
end
