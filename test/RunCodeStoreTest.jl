# `run_code` and the program around it: an error leaves the program in work, the program stops new code by its hook, an edit and a `collect` of the store do not hurt a program that runs, and no
# program gets the compiler of another version.

load_helpers("PreparedRunCode")

"Texts that throw an exception, and what the program says about it."
const WRONG_TEXTS = ["foo + 1" => "! UndefVarError UndefVarError: `foo` not defined", "foo(count)" => "! UndefVarError UndefVarError: `foo` not defined",
    "count + \"a\"" => "! CodeException CodeException: `+` needs two numbers, it gets Int and String\n", "count(4)" => "! CodeException CodeException: a call needs a function, count gives Int\n", "length(4)" => "! CodeException CodeException: a call needs a function, length gives Int\n",
    "((x; count = count) -> x + count)(1)" => "! CodeException CodeException: `count`: the default value of the keyword count names count, which is no argument before it",
    "((; length = 2) -> length)()" => "! CodeException CodeException: `length` is a given value, a name of the language and the keyword of a closure; give the keyword or the value another name\n",
    "1 + println(count)" => "! CodeException CodeException: `println(count)`: this call gives no value\n", "error(\"no\")" => "! ErrorException no", "!flag || error(\"no\")" => "! ErrorException no", "x::Int = 3" => "! CodeException CodeException: a variable of the instance has the type of its last value, so write no type here\n", "mixed[9]" => "! BoundsError ", "throw_text()" => "! ErrorException own",
    "call_deep(1000000)" => "! StackOverflowError StackOverflowError:",
    # The language itself has a `show`, and the last value in a closure needs a `return`.
    "show(count)" => "! CodeException CodeException: `show(count)`: `show` needs 2 values", "x -> begin\n    y = x + 1\n    y * y\nend" => "! CodeException CodeException: `y * y`: nothing uses this value",
    "x -> begin\n    count\nend" => "! CodeException CodeException: `count`: nothing uses this value",
    "1 + shout(count)" => "! CodeException CodeException: closure ", "begin\n    greet(string(count))\n    1 + println(count)\nend" => "! CodeException ",
    "Shade(5)" => "! CodeException CodeException: Shade has no method; `reinterpret(Shade, number)` makes a value of this primitive type\n", "reinterpret(Shade, count)" => "! CodeException CodeException: `reinterpret` needs a number with the size of Shade, count gives Int\n",
    "make(1)" => "! MethodError MethodError: no method matching Point{Int64}(::Int64)",
    "Row((size = 2,))" => "! MissingFormError Giulia has no call of the type @NamedTuple{size::Int64} that only the run knows yet",
    # A name in the text of the type has another value in the code, so `make` is a variable.
    "begin\n    Point = 3\n    make[Point]\nend" => "! CodeException CodeException: `kind[a, b]` with a type that is a value needs the method `Base.getindex(kind::Type, values...)` of the library; without it, make the list with `kind[]` and `push!`\n",
    # Only the run finds the function here.
    "1 + functions[2](count)" => "! MissingFormError the called function gives no value, and the place of its call needs one",
    "greet(count)" => "! CodeException CodeException: there is no greet(Int); greet exists as greet(String)\n",
    "x = count > 5 ? 1 : return 3" => "! CodeException CodeException: `run_code` can not run a `return` in the middle of a value; write it as a statement, such as `x > 3 && return x`\n",
    "begin\n    return name\n    count\nend" => "! CodeException CodeException: `count`: this can never run, because no path before it continues\n",
    "function f(x)\n    return x\nend" => "! CodeException CodeException: `run_code` can not run a definition, and this code has a `function`\n",
    # The top of a request holds no `local`.
    "begin\n    local x = count\n    x + 1\nend" => "! CodeException CodeException: `x = count`: `local x` makes a new variable of a function, a loop, a `let` or a `try`",
    "begin\n    const A = 1\n    A\nend" => "! CodeException CodeException: `run_code` can not run a definition, and this code has a `const`\n"]

@testset "run_code in a program that goes on" begin
    with_run_code_program() do ask, store
        @testset "a text with an error leaves the program in work" begin
            for (text, start) in WRONG_TEXTS
                @test startswith(ask(text), start) || (println(text, "\n", ask(text)); false)
                @test ask("count + 1") == "4\n"
            end
        end
        @testset "a value of another type gives the variable of the code a wider type, and the program keeps its value" begin
            @test ask("begin\n    greet(string(count))\n    count = \"a\"\nend") == "hello 3\n\"a\"\n"
            @test ask("count + 1") == "4\n"
        end
        @testset "a function whose first call comes at the end of the stack leaves the program in work" begin
            @test (ask("count_full_stacks()"), ask("call_late(3)")) == ("10\n", "7\n")
        end
        @testset "the names can come in a list, and a value of one code can go into another one" begin
            @test ask("lists") == "2.5 5 6\n0.5 $(repr(2 * sqrt(4) + 0.5))\n! CodeException CodeException: a `Code` with the head `comparison` and 5 parts is no code of the language; `parse_code` gives the code of a text\n"
        end
        @testset "the program calls the hook while new code runs, and an exception of the hook stops the code" begin
            @test ask("hook") == "! InterruptException InterruptException: 4\nend\n! InterruptException InterruptException: 4\n10 true\n"
        end
        @testset "the compiler can forget the program, and the store can change" begin
            @test ask("forget") == "forgotten\n" && ask("hide(deep).value.value.value.x + LIMIT") == "41.5\n" && ask("closure(4)") == "5\n"
            with_new_server(store) do send
                @test first(send("set", RUN_CODE_BRANCH; input = "const LIMIT = 50")) == 0
                @test first(send("collect")) == 0
                @test ask("LIMIT + 3") == "43\n" && ask("sum_with(x -> double(x), 4)") == "20.0\n"
            end
        end
        @testset "a program with the compiler of another version can not have new code" begin
            with_new_server(store) do send
                @test first(send("set", RUN_CODE_BRANCH; input = "const COMPILER_HASH = \"another version\"")) == 0
                code, answer = send("build", RUN_CODE_BRANCH, "answer_texts()", joinpath(store, "run"); limit = 120)
                @test code == 1 && contains(answer, "the program has the compiler of another version of Giulia, so it can not run new code; `giulia merge giulia-compiler <branch> --known --with-used` brings")
            end
        end
        # The program has only what the build looks at. It stands for a program with the whole compiler, whose text is 5 MB.
        @testset "the build names a way that helps when a merge can not change the compiler, and looks at each compiler of a program" begin
            with_new_server(store) do send
                build() = send("build", "text", "start()", joinpath(store, "text"); limit = 120)
                give(text) = @test first(send("set", "text"; input = text)) == 0
                @test first(send("branch", "text", "main")) == 0
                give("const COMPILER_HASH = \"another version\"\n\nfunction open_own_store()\n    return 1\nend\n\nfunction start()\n    println(open_own_store())\n    return\nend\n")
                @test first(send("merge", "giulia-compiler", "text", "--known", "--with-used"; limit = 120)) == 0
                code, answer = build()
                @test code == 1 && contains(answer, "its compiler came in as a text, so a merge can not change it. Give the branch its text without the groups that `giulia list giulia-compiler --all` names") || (println(answer); false)
                # A second compiler beside the first one.
                @test first(send("merge", "giulia-compiler", "text", "--only", "open_own_store", "COMPILER_HASH", "--with-used"; limit = 120)) == 0
                code, answer = build()
                @test code == 1 && contains(answer, r"The other version is that of COMPILER_HASH[₀-₉]+") || (println(answer); false)
                name = match(r"COMPILER_HASH[₀-₉]+", answer).match
                hash = match(r"COMPILER_HASH = (?:\\\\)?\\?\"([^\"\\]+)", last(send("show", "giulia-compiler", "COMPILER_HASH")))[1]
                give("const $name = \"$hash\"\n")
                code, answer = build()
                @test code == 0 || (println(answer); false)
            end
        end
        # Such a check comes from a newer server. Its answers do not hold in the program: here it says that each function gives a text.
        @testset "a program takes no answer from a check of another compiler" begin
            run_store_query(store, "INSERT INTO compilers VALUES (1000, 'another version', '')")
            run_store_query(store, "UPDATE checks SET compiler = 1000")
            run_store_query(store, "UPDATE states SET answer = (SELECT number FROM texts WHERE text = 'String') WHERE question % $KIND_ROOM = $(Giulia.CompilerInJulia.ASK_RESULT_TYPE)")
            @test ask("forget") == "forgotten\n" && ask("sum_with(x -> double(x) + 1, 4)") == "24.0\n"
        end
    end
end
