# The signs `÷` and `%` are other names of `div` and `rem`, as in Julia. The tree of a program has only the function, and the printer writes the sign
# between two values.

load_helpers("GitUse", "LanguageComparison", "LanguageRun", "LanguageText", "NewServerUse")

const SIGNS = ("÷" => "div", "%" => "rem")

"A function with two numbers and the body `body`."
in_two_numbers(body) = "function f(a::Int, b::Int)\n $body\n return a\nend"

"The bodies in which both readers take the sign, with `@` for it. The text behind it is the one of the store, or the same one."
const SIGN_BODIES = [
    "x = a @ b", "x = a@b" => "x = a @ b", "x = a @b" => "x = a @ b", "x = a @\n  b" => "x = a @ b", "x = (a\n @ b)" => "x = a @ b", "x = @(a, b)" => "x = a @ b", "x = (@)(a, b)" => "x = a @ b", "x = 2@3" => "x = 2 @ 3",
    "x = a @ b @ a", "x = a @ (b @ a)", "x = a * b @ a", "x = a * (b @ a)", "x = a @ b * a", "x = (a @ b) ^ a", "x = a ^ b @ a", "x = a + b @ a", "x = (a + b) @ a", "x = -(a @ b)", "x = -a @ b" => "x = (-a) @ b", "x = a @ -b" => "x = a @ (-b)",
    "x = (a & b) @ a", "x = a & b @ a" => "x = (a & b) @ a", "x = a @ (b << a)", "x = a @ b == a", "x = a < b @ a", "x = a @==(b)" => "x = a @ ==(b)", "x = (a @ b).c", "x = (a @ b)::Int", "x = a::Int @ b", "x = a[end @ 2]", "x = \"\$(a @ b)\"",
    "x = [a @b]" => "x = [a @ b]", "x = [a, b @c]" => "x = [a, b @ c]", "x = y -> y @ 2", "x = @(a)" => "x = NAME(a)", "x = @(a, b, a)" => "x = NAME(a, b, a)", "x = @(a, b = 1)" => "x = NAME(a; b = 1)", "x = NAME(a; b)",
    "x = @" => "x = NAME", "x = f(@, a)" => "x = f(NAME, a)", "x = [@, +]" => "x = [NAME, +]", "x = (@) === f" => "x = NAME === f", "x = a @@" => "x = a @ NAME", "x = f(; b = @)" => "x = f(; b = NAME)",
    "a @ b", "NAME(a, b)" => "a @ b", "a == b && a @ b", "a == b || NAME(a, b)" => "a == b || a @ b", "x = a @ b isa Int", "for i in 1:(a @ b)\n end" => "for i in 1:(a @ b)\n    end", "NAME = a @ b\n x = NAME @ 2" => "NAME = a @ b\n    x = NAME @ 2",
    "x = map(NAME -> NAME @ 2, a)", "g(y) = y @ 2", "x = \"@\"", "x = '@'"]

"The bodies in which both readers refuse the sign."
const WRONG_BODIES = ["x = a\n @ b", "a @= b", "x = a .@ b", "x = @.a", "x = a @ * b", "x = a @+ b * ", "@(a, b) = a", "a @ b = a", "@(y) = y", "(@, x) = a", "for @ in a\n end", "x = f(; @)", "x = (; @)", "x = (@, y) -> y", "x = a.@", "x = a.@b", "x = a @ + b", "x = a -@ b", "x = @::Function"]

"The definitions with an own method of the sign, and those in which it is a name."
const SIGN_METHODS = ["function Base.:@(a::Row, b::Int)\n return 1\nend", "function Base.:(@)(a::Row, b::Int)\n return 1\nend", "function Base. :( @ )(a::Row, b::Int)\n return 1\nend"]
const WRONG_METHODS = ["function Base.@(a::Row, b::Row)\n return 1\nend", "function @(a::Row, b::Row)\n return 1\nend", "function (@)(a::Row, b::Row)\n return 1\nend", "function f(@)\n return 1\nend", "const @ = 1", "struct @\n end", "struct A\n a::@\nend", "a @ b"]

@testset "both readers have `$sign` as `$name`" for (sign, name) in SIGNS
    fill_sign(text) = replace(text, "@" => sign, "NAME" => name)
    pairs = [entry isa Pair ? entry : entry => entry for entry in SIGN_BODIES]
    texts = [in_two_numbers(fill_sign(text)) for (text, _) in pairs]
    @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
    @test [text => print_text(text) for (text, (_, printed)) in zip(texts, pairs) if print_text(text) != replace(in_two_numbers(fill_sign(printed)), r"\n +" => "\n    ") * "\n"] == []
    # The text with the name of the function has the same tree.
    @test describe_definitions(in_two_numbers("x = $name(a, $name(b, 2)) + f($name)")) == describe_definitions(in_two_numbers("x = a $sign (b $sign 2) + f($sign)"))
    @test compare_readers(in_two_numbers(fill_sign(text)) for text in WRONG_BODIES) == (; accepted = 0, rejected = length(WRONG_BODIES), stricter = 0, different = 0)
    @test compare_readers(map(fill_sign, SIGN_METHODS)) == (; accepted = 3, rejected = 0, stricter = 0, different = 0)
    @test all(text -> only(read_definitions(fill_sign(text))).name == name, SIGN_METHODS)
    @test print_text(fill_sign(SIGN_METHODS[1])) == "function Base.$name(a::Row, b::Int)\n    return 1\nend\n"
    @test compare_readers(map(fill_sign, WRONG_METHODS)) == (; accepted = 0, rejected = length(WRONG_METHODS), stricter = 0, different = 0)
end

@testset "a sign that the store writes as the name of its function needs this name" begin
    for body in ("div = 3\n x = f(÷, a)", "x = f(÷, a)\n div = 3", "x = y -> f(÷, y)\n div = 3", "div = 3\n x = ÷(a; b = 1)", "x = map(div -> f(÷, div), a)")
        @test only(find_messages(in_two_numbers(body))) |> endswith("this is the function `div`, and `div` is a variable here; give the variable another name")
    end
    @test find_messages(in_two_numbers("x = map(div -> div ÷ 2, a)\n y = f(÷, a)")) == []
    # The parser of Julia does not know the variables.
    @test compare_readers([in_two_numbers("rem = 3\n x = f(%, a)")]) == (; accepted = 0, rejected = 0, stricter = 1, different = 0)
end

@testset "a long line ends behind the sign" begin
    # The sign has two bytes and the width of one letter.
    for sign in ("÷", "%", "*"), length in (Compiler.LINE_LIMIT, Compiler.LINE_LIMIT + 1)
        name = "n"^(length - textwidth("    return first $sign "))
        text = "function f(first::Int)\n    return first $sign $name\nend\n"
        @test (print_text(text) == text) == (length == Compiler.LINE_LIMIT)
    end
end

const SIGN_TEXT = """
    struct Turn
        angle::Int
    end
    function Base.:÷(turn::Turn, count::Int)
        return Turn(turn.angle ÷ count)
    end
    function Base.:(%)(turn::Turn, count::Int)
        return Turn(turn.angle % count)
    end
    function combine(operation, items::Vector{Int})::Int
        result = items[1]
        for index in 2:length(items)
            result = operation(result, items[index])::Int
        end
        return result
    end
    function run_variables(text::String)
        a = parse(Int, text)
        rem = a % 7
        div = a ÷ 3
        add = y -> (y::Int % 5 + rem)::Int
        change = function (y::Int)
            div = y ÷ 2
            return div ÷ 2 + div
        end
        return string(rem % 3, " ", add(a)::Int, " ", div ÷ 2, " ", change(a)::Int, " ", div)
    end
    function run_values(text::String)
        a = parse(Int, text)
        divide = ÷
        return string(divide(a, 3), " ", combine(÷, [a, 3, 2]), " ", combine(%, [a, 100, 7]), " ", ÷(a, 4), " ", (%)(a, 4))
    end
    function run_struct(text::String)
        turn = Turn(parse(Int, text))
        items = Any[turn, turn.angle]
        return string((turn ÷ 2).angle, " ", (turn % 5).angle, " ", div(turn, 3).angle, " ", ((items[1] ÷ 2)::Turn).angle, " ", (items[2] % 3)::Int)
    end
    function run_numbers(text::String)
        a = parse(Int, text)
        return string((a + 0.5) ÷ 2, " ", 7.5 % a, " ", UInt8(200) ÷ UInt8(7), " ", Int32(a) % 5, " ", a ÷ 2 * 3 % 4 + a, " ", 100 ÷ a, " ", -a % 3, " ", a ^ 2 ÷ 5)
    end
    """
const SIGN_CALLS = [name => text for name in ("run_variables", "run_values", "run_struct", "run_numbers") for text in ("100", "-37", "1", "0")]

@testset "a program with the signs gives the results of stock Julia" begin
    for is_direct in (false, true)
        @test find_differences(SIGN_TEXT, SIGN_CALLS; is_direct) == []
    end
end

@testset "a command takes the signs, and rem takes no type" begin
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            ask(arguments...; input = "") = last(send(arguments...; input))
            ask("set", "main"; input = "struct Turn\n    angle::Int\nend\nfunction Base.:÷(turn::Turn, count::Int)\n    return Turn(turn.angle ÷ count)\nend\nfunction half(turn::Turn)\n    return div(turn, 2)\nend\n")
            for reference in ("div", "÷", "Base.:÷", "Base.:(÷)", "÷(Turn, Int)", "Base.:÷(Turn, Int)", "Base.div(Turn, Int)")
                @test contains(ask("show", "main", reference), "function Base.div(turn::Turn, count::Int)\\n    return Turn(turn.angle ÷ count)\\nend")
            end
            @test contains(ask("show", "main", "half"), "    return turn ÷ 2\\n")

            # A load takes only the text that a save writes, so it refuses the files of a version that wrote the name of the function.
            clone = joinpath(folder, "clone")
            mkpath(clone)
            git(clone, "init", "-q", "-b", "main")
            path = joinpath(clone, "main.gl")
            ask("save", "main", clone), commit_folder(clone)
            text = read(path, String)
            @test contains(text, "turn ÷ 2") && contains(ask("load", clone, "same"), "\"errors\": []")
            write(path, replace(text, "turn ÷ 2" => "div(turn, 2)")), write_hash(clone), commit_folder(clone)
            @test contains(ask("load", clone, "older"), "are no program: another program would come from main.gl")

            answer = ask("set", "main"; input = "function take_low(x::Int)\n    return x % UInt8\nend\n")
            @test contains(answer, "`rem` takes no type in the language yet; write the low bits of a number with `&`, such as `UInt8(x & 255)`")
        end
    end
end
