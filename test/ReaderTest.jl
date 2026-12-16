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
                     "return -9223372036854775808", "return 9223372036854775807")
            @test isempty(find_read_errors(in_function(body)))
        end
        @test isempty(find_read_errors("struct Empty\nend"))
        @test isempty(find_read_errors("struct A; x::Int; end; struct B; a::A; end"))
        @test isempty(find_read_errors("function f(a::Int)::Bool\n return a < 1\nend"))
    end

    @testset "the top level holds only struct and function" begin
        for text in ("x = 1", "const x = 1", "f(1)", "abstract type A end", "macro m() end", "@show 1", "import A", "module A end", "if true\nend")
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

    @testset "a struct has typed fields and can not change" begin
        @test is_rejected("mutable struct A\n x::Int\nend", 1, "mutable")
        @test is_rejected("struct A{T}\nend", 1, "without type parameters")
        @test is_rejected("struct A <: B\nend", 1, "without a supertype")
        @test is_rejected("struct A\n x\nend", 2, "`name::Type`")
        @test is_rejected("struct A\n x::Int\n const y::Int\nend", 3, "`name::Type`")
        @test is_rejected("struct A\n x::Int\n A() = new(1)\nend", 3, "`name::Type`")
        @test is_rejected("struct A\n x::Vector{Int}\nend", 2, "a type is")
        @test is_rejected("struct A\n x::Int\n x::Bool\nend", 3, "two fields")
        @test is_rejected("struct Int\nend", 1, "is a type of the language")
    end

    @testset "a function has typed arguments" begin
        for signature in ("f(x)", "f(::Int)", "f(x::Int = 1)", "f(x::Int...)", "f(; x::Int)")
            @test is_rejected("function $signature\n return 1\nend", 1, "`name::Type`")
        end
        for signature in ("(x::Int)", "Base.f()", "f(x::Int) where T")
            @test is_rejected("function $signature\n return 1\nend", 1, "write a function as")
        end
        @test is_rejected("function f end", 1, "write a function as")
        @test is_rejected("function f(x::Int, x::Bool)\n return 1\nend", 1, "two arguments")
        @test is_rejected("function f()::Vector{Int}\n return 1\nend", 1, "a type is")
        @test is_rejected("function f(State::State)::State\n return State\nend", 1, "is a variable here")
    end

    @testset "a name means the same as in Julia" begin
        for name in ("+", "eval", "include", "Int", "Vector", "Int32")
            @test any(error -> error.line == 1, find_read_errors("function $name(x::Int)\n return 1\nend"))
        end
        for name in ("_", "__", "ccall", "cglobal", "var\"a b\"")
            @test !isempty(find_read_errors("function $name(x::Int)\n return 1\nend"))
            @test !isempty(find_read_errors("function f($name::Int)\n return 1\nend"))
            @test !isempty(find_read_errors(in_function("$name = 1\nreturn 1")))
        end
        @test is_rejected(in_function("g = 3\nreturn g(g)"), 3, "g is a variable here")
        @test is_rejected(in_function("return a(1)"), 2, "a is a variable here")
        @test is_rejected(in_function("return position"), 2, "no variable position")
    end

    @testset "a statement is an assignment, an if or a return" begin
        @test is_rejected(in_function("while b\nend\nreturn 1"), 2, "no loops")
        @test is_rejected(in_function("for i in a\nend\nreturn 1"), 2, "no loops")
        @test is_rejected(in_function("a += 1\nreturn a"), 2, "write the whole assignment")
        @test is_rejected(in_function("x::Int = 1\nreturn 1"), 2, "only a variable")
        @test is_rejected(in_function("x, y = a\nreturn 1"), 2, "only a variable")
        @test is_rejected(in_function("f(a).x = 1\nreturn 1"), 2, "only a variable")
        @test is_rejected(in_function("f(a, b)\nreturn 1"), 2, "nothing uses this value")
        @test is_rejected(in_function("return"), 2, "needs a value")
        for statement in ("global x", "local x", "try\nfinally\nend", "let\nend", "begin\nend", "@show a", "throw(a)")
            @test any(error -> error.line == 2, find_read_errors(in_function("$statement\nreturn 1")))
        end
    end

    @testset "an expression is in the table of the language" begin
        for (expression, message) in (
                "a / 2" => "the operators are", "a > 2" => "the operators are", "a != 2" => "the operators are",
                "!b" => "the operators are", "a in a" => "the operators are", "a'" => "the operators are",
                "-a" => "`0 - value`", "+a" => "two values", "==(a, a, a)" => "two values", "<(a)" => "two values",
                "1 < a < 3" => "two values at a time", "b && b" => "write an `if`", "b || b" => "write an `if`",
                "b ? 1 : 2" => "gives no value", "(x = 1)" => "gives no value",
                "1.5" => "decimal `Int`", "1.5f0" => "decimal `Int`", "0x10" => "decimal `Int`", "0b1" => "decimal `Int`",
                "\"text\"" => "no text values", "'c'" => "no text values",
                "2a" => "not in the language", "[a]" => "not in the language", "(a, a)" => "not in the language",
                "f(a...)" => "not in the language", "f(a; b)" => "not in the language", "f(a = 1)" => "gives no value",
                "a .+ a" => "not in the language", "x -> x" => "not in the language", ":a" => "not in the language",
                "Base.f(a)" => "not in the language", "a[1]" => "not in the language", "f{Int}(a)" => "not in the language",
                "9223372036854775808" => "64 bits", "-9223372036854775809" => "64 bits")
            @test is_rejected(in_function("return $expression"), 2, message)
        end
    end

    @testset "each path returns, and each statement can run" begin
        @test is_rejected("function f()\nend", 1, "ends without `return`")
        @test is_rejected(in_function("x = 1"), 1, "ends without `return`")
        @test is_rejected(in_function("if b\nreturn 1\nend"), 1, "ends without `return`")
        @test is_rejected(in_function("if b\nreturn 1\nelseif b\nx = 1\nelse\nreturn 2\nend"), 1, "ends without `return`")
        @test is_rejected(in_function("return 1\nreturn 2"), 3, "can never run")
        @test is_rejected(in_function("if b\nreturn 1\nelse\nreturn 2\nend\nx = 3"), 7, "can never run")
    end

    @testset "each path gives a variable its value before a read" begin
        @test is_rejected(in_function("if b\nx = 1\nend\nreturn x"), 5, "before it has a value")
        @test is_rejected(in_function("if b\nx = 1\nelse\ny = 1\nend\nreturn x"), 7, "before it has a value")
        @test is_rejected(in_function("y = x\nx = 1\nreturn y"), 2, "before it has a value")
        @test is_rejected(in_function("x = x\nreturn x"), 2, "before it has a value")
        @test is_rejected(in_function("if b\nx = 1\nelse\nreturn x\nend\nreturn x"), 5, "before it has a value")
        @test isempty(find_read_errors(in_function("if b\nx = 1\nelse\nreturn 0\nend\nreturn x")))
    end

    @testset "a text with an error gives each error with its line" begin
        errors = find_read_errors("# a comment\nstruct A\n x\nend\n\nfunction f()\n return 1.5\nend\n")
        @test [error.line for error in errors] == [3, 7]
        @test first(find_read_errors("function f()\n x = = 1\n return x\nend\n")).line == 2
        @test first(find_read_errors("function f()\n return 1\n")).line == 3
        @test occursin("line 1: ", sprint(showerror, ReadException(find_read_errors("x = 1"))))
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
        @test definitions[3].body[1].line == 5
        for definition in definitions
            @test only(read_definitions(definition.text)).text == definition.text
        end
        @test is_rejected(text * "\n# the end\n", 13, "no definition is below this comment")
    end
end
