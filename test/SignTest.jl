# The signs `÷` and `%` are other names of `div` and `rem`, as in Julia. The tree of a program has only the function, and the printer writes the sign
# between two values. The signs `∘` and `|>` are operators of their own. The language gives them no meaning, so each call is a call of a method of the program.

load_helpers("GitUse", "LanguageComparison", "LanguageRun", "LanguageText", "NewServerUse")

const SIGNS = ("÷" => "div", "%" => "rem")

"The text of the store for a text of definitions."
print_text(text) = Compiler.print_definitions(read_text(text))

"A function with two numbers and the body `body`."
in_two_numbers(body) = "function f(a::Int, b::Int)\n $body\n return a\nend"

"The bodies in which both readers take the sign, with `@` for it. The text behind it is the one of the store, or the same one."
const SIGN_BODIES = [
    "x = a @ b", "x = a@b" => "x = a @ b", "x = a @ + b" => "x = a @ (+b)", "x = a .@ b", "x = a.@b" => "x = a .@ b", "x = a @b" => "x = a @ b", "x = a @\n  b" => "x = a @ b", "x = (a\n @ b)" => "x = a @ b", "x = @(a, b)" => "x = a @ b", "x = (@)(a, b)" => "x = a @ b", "x = 2@3" => "x = 2 @ 3",
    "x = a @ b @ a", "x = a @ (b @ a)", "x = a * b @ a", "x = a * (b @ a)", "x = a @ b * a", "x = (a @ b) ^ a", "x = a ^ b @ a", "x = a + b @ a", "x = (a + b) @ a", "x = -(a @ b)", "x = -a @ b" => "x = (-a) @ b", "x = a @ -b" => "x = a @ (-b)",
    "x = (a & b) @ a", "x = a & b @ a" => "x = (a & b) @ a", "x = a @ (b << a)", "x = a @ b == a", "x = a < b @ a", "x = a @==(b)" => "x = a @ ==(b)", "x = (a @ b).c", "x = (a @ b)::Int", "x = a::Int @ b", "x = a[end @ 2]", "x = \"\$(a @ b)\"",
    "x = [a @b]" => "x = [a @ b]", "x = [a, b @c]" => "x = [a, b @ c]", "x = y -> y @ 2", "x = @(a)" => "x = NAME(a)", "x = @(a, b, a)" => "x = NAME(a, b, a)", "x = @(a, b = 1)" => "x = NAME(a; b = 1)", "x = NAME(a; b)",
    "x = @" => "x = NAME", "x = f(@, a)" => "x = f(NAME, a)", "x = [@, +]" => "x = [NAME, +]", "x = (@) === f" => "x = NAME === f", "x = a @@" => "x = a @ NAME", "x = f(; b = @)" => "x = f(; b = NAME)",
    "a @ b", "NAME(a, b)" => "a @ b", "a == b && a @ b", "a == b || NAME(a, b)" => "a == b || a @ b", "x = a @ b isa Int", "for i in 1:(a @ b)\n end" => "for i in 1:(a @ b)\n    end", "NAME = a @ b\n x = NAME @ 2" => "NAME = a @ b\n    x = NAME @ 2",
    "x = map(NAME -> NAME @ 2, a)", "g(y) = y @ 2", "x = \"@\"", "x = '@'",
    "a @= b", "a @=b" => "a @= b", "a[1] @= b @ 2"]

"The bodies in which both readers refuse the sign."
const WRONG_BODIES = ["x = a\n @ b", "x = a\n .@ b", "x = @.a", "x = a @ * b", "x = a @+ b * ", "@(a, b) = a", "a @ b = a", "@(y) = y", "(@, x) = a", "for @ in a\n end", "x = f(; @)", "x = (; @)", "x = (@, y) -> y", "x = a.@", "x = a .@ * b", "x = a -@ b", "x = @::Function"]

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

"The bodies in which both readers take `∘` and `|>`, as `SIGN_BODIES`."
const OPEN_SIGN_BODIES = [
    "x = a @ b", "x = a@b" => "x = a @ b", "x = a .@ b", "x = a.@b" => "x = a .@ b", "x = a @b" => "x = a @ b", "x = a @\n  b" => "x = a @ b", "x = (a\n @ b)" => "x = a @ b", "x = @(a, b)" => "x = a @ b", "x = (@)(a, b)" => "x = a @ b",
    "x = a @ b @ a", "x = a @ (b @ a)", "x = -(a @ b)", "x = !a @ b", "x = !(a @ b)", "x = (a @ b)(a)", "x = (a @ b).c", "x = (a @ b)::Int", "x = a::Int @ b",
    "x = a @==(b)" => "x = a @ ==(b)", "x = ==(a) @ b", "x = \"\$(a @ b)\"", "x = [a @b]" => "x = [a @ b]", "x = [a, b @c]" => "x = [a, b @ c]", "x = a ^ b @ a", "x = (a @ b) ^ a",
    "x = y -> y @ b", "x = a @ y -> y @ b" => "x = a @ (y -> y @ b)", "x = a @ (y -> y) @ b", "x = a @ !" => "x = a @ (!)", "x = (-) @ b", "x = (@) @ b",
    "x = @", "x = f(@, a)", "x = [@, +]", "x = (@) === f", "x = f(; b = @)", "g(y) = y @ b", "x = \"@\"", "x = a < (b @ a)" => "x = a < b @ a", "for i in a @ b\n end" => "for i in a @ b\n    end"]

"The bodies with the rank of one of the two signs. `∘` binds as `*`, and `|>` binds less than `:` and more than `==`."
const COMPOSE_BODIES = ["x = a ∘ + b" => "x = a ∘ (+b)", "x = -a ∘ b" => "x = (-a) ∘ b", "x = a * b ∘ a", "x = a * (b ∘ a)", "x = a ∘ b ÷ a", "x = a + b ∘ a", "x = (a + b) ∘ a", "x = a & b ∘ a" => "x = (a & b) ∘ a", "x = a ∘ (b & a)", "x = a ∘ b |> a", "x = a ∘ (b |> a)", "x = '∘'"]
const PIPE_BODIES = [
    "x = a |> + b" => "x = a |> +b", "x = -a |> b", "x = a + b |> a", "x = a + (b |> a)", "x = a * b |> a ∘ b", "x = a == b |> a", "x = (a == b) |> a", "x = a |> b == a", "x = a == b && b |> a", "x = (a == b && b) |> a", "x = a | b |> a" => "x = (a | b) |> a",
    "a |> b", "|>(a, b)" => "a |> b", "a |> b |> a", "a == b && a |> b", "a == b || a |> b", "a |> y -> f(y)" => "a |> (y -> f(y))", "x = y -> (a == b && y |> b)" => "x = y -> a == b && y |> b", "a == b && return a |> b"]

"The bodies in which both readers refuse the two signs."
const WRONG_OPEN_BODIES = ["x = a\n @ b", "x = @ a", "@= b", "a @= b", "x = a\n .@ b", "x = @.a", "x = a @ * b", "@(a, b) = a", "a @ b = a", "@(y) = y", "@ = a", "(@, x) = a", "for @ in a\n end", "x = f(; @)", "x = (; @)", "x = (@, y) -> y",
    "x = a.@", "x = a .@ * b", "x = a -@ b", "x = @::Function", "x = !@b", "x = @[1]"]

@testset "both readers have `$sign`" for (sign, bodies, letters) in (("∘", COMPOSE_BODIES, 1), ("|>", PIPE_BODIES, 2))
    fill_sign(text) = replace(text, "@" => sign)
    pairs = [entry isa Pair ? entry : entry => entry for entry in [OPEN_SIGN_BODIES; bodies]]
    texts = [in_two_numbers(fill_sign(text)) for (text, _) in pairs]
    @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
    @test [text => print_text(text) for (text, (_, printed)) in zip(texts, pairs) if print_text(text) != replace(in_two_numbers(fill_sign(printed)), r"\n +" => "\n    ") * "\n"] == []
    @test compare_readers(in_two_numbers(fill_sign(text)) for text in WRONG_OPEN_BODIES) == (; accepted = 0, rejected = length(WRONG_OPEN_BODIES), stricter = 0, different = 0)
    methods = [SIGN_METHODS; "function Base.:@(a, b)\n return 1\nend"; "function Base.:(@)(a::Any, b::Function)\n return 1\nend"]
    @test compare_readers(map(fill_sign, methods)) == (; accepted = length(methods), rejected = 0, stricter = 0, different = 0)
    @test all(text -> only(read_definitions(fill_sign(text))).name == sign, methods)
    @test print_text(fill_sign(methods[1])) == "function Base.:($sign)(a::Row, b::Int)\n    return 1\nend\n"
    @test compare_readers(map(fill_sign, WRONG_METHODS)) == (; accepted = 0, rejected = length(WRONG_METHODS), stricter = 0, different = 0)
    # The language has no call with another count of values, and Julia has some of them.
    for body in ("x = @(a)", "x = @(a, b, a)", "x = @()")
        @test only(find_messages(in_two_numbers(fill_sign(body)))) |> endswith("`$sign` needs two values")
    end
    @test only(find_messages(fill_sign("function Base.:(@)(a)\n return 1\nend"))) |> endswith("a method of `Base.:($sign)` has two arguments, as the operator")
    # The sign has the width of its letters.
    for length in (Compiler.LINE_LIMIT, Compiler.LINE_LIMIT + 1)
        name = "n"^(length - textwidth("    return first  ") - letters)
        text = "function f(first::Int)\n    return first $sign $name\nend\n"
        @test (print_text(text) == text) == (length == Compiler.LINE_LIMIT)
    end
end

@testset "`x |> f` can be a statement, and nothing uses the value of `f ∘ g`" begin
    @test find_messages(in_two_numbers("a |> b")) == [] && only(find_messages(in_two_numbers("a ∘ b"))) |> contains("nothing uses this value")
end

@testset "a sign that the store writes as the name of its function needs this name" begin
    for body in ("div = 3\n x = f(÷, a)", "x = f(÷, a)\n div = 3", "x = y -> f(÷, y)\n div = 3", "div = 3\n x = ÷(a; b = 1)", "x = map(div -> f(÷, div), a)")
        @test only(find_messages(in_two_numbers(body))) |> endswith("this is the function `div`, and `div` is a variable here; give the variable another name")
    end
    @test find_messages(in_two_numbers("x = map(div -> div ÷ 2, a)\n y = f(÷, a)")) == []
    # A letter can stand where `÷` can. Only `⊻` has an assignment.
    for (sign, name) in ("⊻" => "xor", "⊼" => "nand", "⊽" => "nor", "≈" => "isapprox", "∈" => "in", "∉" => "∉")
        bodies = filter(body -> sign == "⊻" || !contains(body, "@="), [[entry isa Pair ? entry.first : entry for entry in SIGN_BODIES]; WRONG_BODIES])
        @test compare_readers([in_two_numbers(replace(body, "@" => sign, "NAME" => name)) for body in bodies]).different == 0
    end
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
    # So do a local function and a `return` between two statements in parentheses, and the sign behind each one is the `;`.
    write_statement(start, count) = in_two_numbers("x = f((local $start = first_function($("n"^count), b - a); 2a))")
    write_return(count) = "macro m(a, b)\n return quote\n  f((return first_function($("n"^count), a - b); 2a))\n end\nend"
    texts = [[write_statement(start, count) for start in ("g(y)", "g", "g::Int", "g(y)::Int") for count in 1:80]; write_return.(1:80)]
    @test [text => fault for (text, fault) in zip(texts, map(find_printer_fault, texts)) if fault !== nothing] == []
end

"The values that can stand directly behind a sign. The first ones have a number before another value, and Julia multiplies these two."
const SIGNED_PRODUCTS = ["2b", "2(b)", "2f(b)", "2b[1]", "2(b)[1]", "2b^2", "2(b)^2", "2b.c", "1.5b", "0x1f(b)", "-2b", "2^2b"]
const SIGNED_VALUES = ["2", "b", "f(b)", "b[1]", "2[1]", "b^2", "2^b", "b.c", "(2b)", "(2)", "-2", "-b"]

@testset "a sign before a number with a value behind it stands before the number alone" begin
    make_texts(signs, values) = [in_two_numbers(text) for sign in signs for value in values for text in ("x = $sign$value", "x = a + $sign$value * b", "x = f($sign$value, a)")]
    values = [SIGNED_PRODUCTS; SIGNED_VALUES]
    # The signs of `.--2` are `.--`, which is no operator.
    texts = filter(!contains(".--"), make_texts([".-", ".+", ".~", ".!", ".-.-", ".~.-"], values))
    @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
    @test [text => fault for (text, fault) in zip(texts, map(find_printer_fault, texts)) if fault !== nothing] == []
    @test print_text(in_two_numbers("x = .~2b")) == print_text(in_two_numbers("x = (.~2) * b"))
    # Without a dot, the language wants the `*`, but `-2b` is the product of a number with its sign.
    @test compare_readers(make_texts(["-", "+", "~", "!", "- ", "~-", "!.-", "-.~"], values)).different == 0
    @test only(find_messages(in_two_numbers("x = ~2b"))) |> contains("write `*` between these two values")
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
    function Base.:⊻(turn::Turn, count::Int)
        return Turn(turn.angle ⊻ count)
    end
    function Base.in(count::Int, turn::Turn)
        return count == turn.angle
    end
    function Base.isapprox(turn::Turn, other::Turn)
        return abs_difference(turn.angle, other.angle) < 2
    end
    abs_difference(a::Int, b::Int) = a < b ? b - a : a - b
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
    function run_letters(text::String)
        a = parse(Int, text)
        change = ⊻
        b = a ⊻ 12 + 1
        b ⊻= 9
        return string(a ⊻ 5, " ", b, " ", UInt8(200) ⊻ 0x36, " ", true ⊻ (a > 2), " ", 4 * a ⊻ 1, " ", change(a, 3), " ", combine(⊻, [a, 3, 2]), " ", ⊻(a, 4), " ", (Turn(a) ⊻ 3).angle, " ",
                      a ∈ Turn(1), " ", a ∈ Turn(1) == true, " ", Turn(a) ≈ Turn(0), " ", 1 ∈ Turn(1) == (a < 5))
    end
    function run_numbers(text::String)
        a = parse(Int, text)
        return string((a + 0.5) ÷ 2, " ", 7.5 % a, " ", UInt8(200) ÷ UInt8(7), " ", Int32(a) % 5, " ", a ÷ 2 * 3 % 4 + a, " ", 100 ÷ a, " ", -a % 3, " ", a ^ 2 ÷ 5)
    end
    """
const SIGN_CALLS = [name => text for name in ("run_variables", "run_values", "run_struct", "run_letters", "run_numbers") for text in ("100", "-37", "1", "0")]

@testset "a program with the signs gives the results of stock Julia" begin
    for is_direct in (false, true)
        @test find_differences(SIGN_TEXT, SIGN_CALLS; is_direct) == []
    end
end

"The groups of the library with the methods of the two signs."
const OPEN_SIGN_METHODS = read_library_group("number.gl") * "\n" * read_library_group("array.gl") * "\n" * read_library_group("function.gl") * "\n"

"A program that needs the methods. Stock Julia gets only this text, because it has the methods in `Base`."
const OPEN_SIGN_TEXT = """
    struct Turn
        angle::Int
    end
    struct Waiting <: Function
        value::String
    end
    function (waiting::Waiting)(value)
        return value === waiting.value
    end
    # Two methods with their own meaning.
    function Base.:∘(first::Turn, second::Turn)
        return Turn(first.angle * 10 + second.angle)
    end
    function Base.:|>(turn::Turn, count::Int)::Int
        return turn.angle - count
    end
    function double(value::Int)
        return value * 2
    end
    function count_bytes(value)
        if value isa String
            return ncodeunits(value)
        end
        return 0
    end
    function keep(value)
        return value
    end
    function call_with(operation, first, second)
        return operation(first, second)
    end
    function make_log(log::Vector{String}, name::String, value)
        push!(log, name)
        return value
    end
    function run_turns(text::String)
        count = ncodeunits(text)
        items = Any[Turn(count), Turn(2), Turn(3)]
        turn = Turn(count) ∘ Turn(1) ∘ Turn(4)
        other = (items[1] ∘ (items[2] ∘ items[3]))::Turn
        third = call_with(∘, items[2], Turn(count))::Turn
        return string(turn.angle, " ", other.angle, " ", third.angle, " ", turn |> 3, " ", (items[2] |> count)::Int, " ", call_with(|>, items[3], 1)::Int)
    end
    function run_functions(text::String)
        count = ncodeunits(text)
        items = Any[text, count, double, count_bytes, -]
        both = double ∘ count_bytes
        three = double ∘ double ∘ count_bytes
        closure = (value -> value::Int + count) ∘ double
        opened = call_with(∘, items[3], items[4])
        return string(both(text)::Int, " ", three(text)::Int, " ", closure(5)::Int, " ", opened(items[1])::Int, " ", (Waiting("ab") ∘ keep)(text)::Bool, " ", ((-) ∘ double)(4)::Int, " ",
                      (items[5] ∘ items[3])(items[2])::Int, " ", both isa Function)
    end
    function run_pipes(text::String)
        count = ncodeunits(text)
        items = Any[text, count, double, count_bytes]
        first = (text |> count_bytes |> double)::Int
        second = (items[2] |> items[3])::Int
        third = (count |> value -> value + 1)::Int
        fourth = (text |> double ∘ count_bytes)::Int
        is_equal = (count |> double)::Int == count * 2 && (text |> Waiting("a"))::Bool
        return string(first, " ", second, " ", third, " ", fourth, " ", is_equal, " ", (call_with(|>, count, items[3]))::Int, " ", (text |> keep)::String)
    end
    function run_statements(text::String)
        log = String[]
        add = name -> push!(log, name)
        text |> add
        text == "a" && "guard" |> add
        text == "a" || "other" |> add
        give = name -> name |> add
        give("closure")
        for name in ["b", "c"]
            name |> add
        end
        text |> name -> push!(log, name)
        return join_names(log)
    end
    function join_names(log::Vector{String})
        line = ""
        for name in log
            line = string(line, name, ",")
        end
        return line
    end
    function run_order(text::String)
        log = String[]
        result = (make_log(log, "value", text) |> make_log(log, "function", value -> make_log(log, "call", count_bytes(value))))::Int
        composed = make_log(log, "outer", double) ∘ make_log(log, "inner", value -> make_log(log, "run", count_bytes(value)))
        make_log(log, "argument", result)
        return string(composed(text)::Int, " ", join_names(log))
    end
    function run_no_function(text::String)
        return string((text |> ncodeunits(text))::Int)
    end
    function run_one_value(text::String)
        call_one = (operation, value) -> operation(value)
        try
            call_one(|>, text)
        catch exception
            return string(exception isa MethodError)
        end
        return text
    end
    function run_wrong_value(text::String)
        return string((text |> double)::Int)
    end
    function run_wrong_function(text::String)
        composed = text ∘ double
        return string(composed(ncodeunits(text))::Int)
    end
    """
const OPEN_SIGN_CALLS = [name => text for name in ("run_turns", "run_functions", "run_pipes", "run_statements", "run_order", "run_no_function", "run_one_value", "run_wrong_value") for text in ("", "a", "ab")]

@testset "a program with `∘` and `|>` gives the results of stock Julia" begin
    for is_direct in (false, true)
        program = compile_program(OPEN_SIGN_METHODS * OPEN_SIGN_TEXT; is_direct)
        @test find_differences(program, OPEN_SIGN_TEXT, OPEN_SIGN_CALLS) == []
        # A text in place of a function: both throw a `MethodError`, and Giulia says what is wrong.
        wrong = find_differences(program, OPEN_SIGN_TEXT, ["run_wrong_function" => "ab"])
        @test [(expected, result.exception, result.text) for (_, expected, result) in wrong] ==
              [((Giulia.stopped, "no method fits", "MethodError"), "MethodError", "a call needs a function, the value gives String")]
    end
end

@testset "a call of `∘` or `|>` without a method says what the program can write" begin
    compose = "; `f ∘ g` needs a method of the program, such as `function Base.:(∘)(f, g)`, or a closure `x -> f(g(x))`"
    pipe = "; `value |> f` needs a method of the program, such as `function Base.:(|>)(value, f)`, or the call `f(value)`"
    find_message(body, before = "") = last(only(find_errors(ask_about("$(before)function f(a::Int, b)\n $body\n return a\nend"))))
    @test find_message("x = ncodeunits ∘ length") |> endswith("there is no method ∘(Typeof {ncodeunits}, Typeof {length})$compose")
    @test find_message("x = a ∘ 2.5") |> endswith("there is no method ∘(Int, Float64)$compose")
    @test find_message("x = b ∘ b") |> endswith("there is no method ∘(Any, Any)$compose")
    @test find_message("x = a |> (x -> x)") |> contains(r"there is no method \|>\(Int, Closure .*" * pipe)
    @test find_message("a |> b") |> endswith("there is no method |>(Int, Any)$pipe")
    # A value with an error has one message.
    @test find_message("x = (a + \"\") ∘ a") |> contains("`+` needs two numbers")
    turn = "struct Turn\n angle::Int\nend\nfunction Base.:∘(first::Turn, second::Turn)\n return first\nend\n"
    @test find_message("x = Turn(1) ∘ a", turn) |> endswith("there is no ∘(Turn, Int); the methods for these values are ∘(Turn, Turn)")
    @test find_message("x = a ∘ a", turn) |> endswith("there is no method ∘(Int, Int)$compose")
    # Only the run knows that no method takes the values. Julia has a method for them, so no `catch` takes the end of the run.
    text = turn * "function run(text::String)\n items = Any[Turn(1), text]\n try\n  x = items[1] ∘ items[2]\n catch\n  return \"caught\"\n end\n return text\nend\n"
    result = only(run_calls(compile_program(text), ["run" => "a"]))
    @test result.text == "Giulia has no `∘` of `Turn` with 2 values yet, and Julia has one"
end

@testset "a command takes the signs, and rem takes no type" begin
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            ask(arguments...; input = "") = last(send(arguments...; input))
            ask("set", "main"; input = "struct Turn\n    angle::Int\nend\nfunction Base.:÷(turn::Turn, count::Int)\n    return Turn(turn.angle ÷ count)\nend\nfunction half(turn::Turn)\n    return div(turn, 2)\nend\nfunction Base.:⊻(turn::Turn, count::Int)\n    return Turn(turn.angle ⊻ count)\nend\n" *
                "function Base.:∉(count::Int, turn::Turn)\n    return turn.angle != count\nend\nfunction mix(turn::Turn)\n    return 3 ∉ turn ⊻ 2\nend\n")
            for reference in ("div", "÷", "Base.:÷", "Base.:(÷)", "÷(Turn, Int)", "Base.:÷(Turn, Int)", "Base.div(Turn, Int)")
                @test contains(ask("show", "main", reference), "function Base.div(turn::Turn, count::Int)\\n    return Turn(turn.angle ÷ count)\\nend")
            end
            @test contains(ask("show", "main", "half"), "    return turn ÷ 2\\n")
            @test contains(ask("show", "main", "mix"), "    return 3 ∉ turn ⊻ 2\\n")
            @test all(reference -> contains(ask("show", "main", reference), "function Base.xor(turn::Turn, count::Int)"), ("xor", "⊻", "Base.:⊻", "⊻(Turn, Int)"))
            @test all(reference -> contains(ask("show", "main", reference), "function Base.:(∉)(count::Int, turn::Turn)"), ("∉", "Base.:∉", "Base.:(∉)", "∉(Int, Turn)"))

            # A load takes only the text that a save writes, so it refuses the files of a version that wrote the name of the function.
            clone = joinpath(folder, "clone")
            mkpath(clone)
            git(clone, "init", "-q", "-b", "main")
            path = joinpath(clone, "main.gl")
            ask("save", "main", clone), commit_folder(clone)
            text = read(path, String)
            @test contains(text, "turn ÷ 2") && contains(text, "3 ∉ turn ⊻ 2") && contains(ask("load", clone, "same"), "\"errors\": []")
            write(path, replace(text, "turn ÷ 2" => "div(turn, 2)")), write_hash(clone), commit_folder(clone)
            @test contains(ask("load", clone, "older"), "are no program: another program would come from main.gl")

            @test contains(ask("set", "main"; input = "function take_low(x::Int)\n    return rem(x, UInt8)\nend\n"), "\"errors\": []")
            @test contains(ask("show", "main", "take_low"), "return x % UInt8")
        end
    end
end
