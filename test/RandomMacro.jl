# Random programs with macros: the definition of a macro, calls of macros as definitions, as statements and as values, and code in a `quote` with values in it.

"""
Where a piece of code stands. In a function, only the variables of the function have a value. In code for a macro, values stand as statements. Definitions stand only in the code of a
`quote` and in a call between the definitions, and not in another definition or in a block of a statement there.
"""
struct MacroPlace
    random::MersenneTwister
    is_in_code::Bool
    is_in_quote::Bool
    holds_definitions::Bool
end

const VARIABLES = ("a", "b", "c", "list")
const TYPE_NAMES = ("Int", "String", "Any", "Vector{Int}", "Union{Nothing,Int}", "Box{Int}", "Tuple{Int,String}", "Symbol", "Item")

choose(place::MacroPlace, values) = rand(place.random, values)
is_chosen(place::MacroPlace, chance) = rand(place.random) < chance
enter_code(place::MacroPlace) = MacroPlace(place.random, true, place.is_in_quote, place.holds_definitions)
enter_quote(place::MacroPlace) = MacroPlace(place.random, true, true, true)
enter_definition(place::MacroPlace) = MacroPlace(place.random, place.is_in_code, place.is_in_quote, false)
"The place of the value of a `\$`: it is code outside of the `quote`."
leave_quote(place::MacroPlace) = MacroPlace(place.random, false, false, false)

"A `\$` with a value: a variable, or a value in parentheses."
function make_dollar(place, depth)
    is_chosen(place, 0.6) && return "\$" * choose(place, VARIABLES)
    return "\$(" * make_macro_value(leave_quote(place), depth - 1) * ")"
end

make_name(place, names = ("name", "size", "x", "y")) = place.is_in_quote && is_chosen(place, 0.2) ? make_dollar(place, 0) : choose(place, names)

function make_macro_type(place)
    place.is_in_quote && is_chosen(place, 0.25) || return choose(place, TYPE_NAMES)
    value = make_dollar(place, 1)
    return replace(choose(place, ("@", "Vector{@}", "Union{@,Nothing}", "Union{Vector{@},Int}", "Box{Int,@}", "Tuple{@,Int}", "Val{@}", "typeof(@)", "Vector{typeof(@)}")), "@" => value)
end

"The values of a call, an array or a tuple. A list with `...` can be one of them."
function make_values(place, depth, count)
    make(index) = is_chosen(place, 0.1) ? choose(place, VARIABLES) * "..." : place.is_in_quote && is_chosen(place, 0.1) ? "\$(list...)" : make_macro_value(place, depth - 1)
    return join(map(make, 1:count), choose(place, (", ", ", ", ",", ",\n  ")))
end

function make_macro_value(place, depth)
    if depth <= 0 || is_chosen(place, 0.25)
        place.is_in_quote && is_chosen(place, 0.4) && return make_dollar(place, 0)
        return choose(place, (VARIABLES..., "1", "2.5", "true", "\"text\"", "\"a \$b c\"", "`log 'a \$1' \$c`", ":name", "'x'", "nothing", "0x1f", "0x0102", "2a", "2.5b"))
    end
    make(rest = depth - 1) = make_macro_value(place, rest)
    is_chosen(place, 0.15) && return make_block_value(place, depth - 1)
    is_chosen(place, 0.08) && return make_close_value(place, depth - 1)
    choice = choose(place, 1:(place.is_in_code ? 22 : 18))
    choice >= 21 && return make_written_function(place, depth - 1)
    choice == 16 && return make_chain(place, depth)
    choice == 17 && return string(choose(place, VARIABLES), choose(place, (" ≤ ", " ≥ ", " ≠ ")), make(0))
    choice == 18 && return string(choose(place, ("@inline", "@inbounds")), "(", is_chosen(place, 0.4) ? make_block_value(place, depth - 1) : choose(place, ("f1(a)", "a[1]", "a + b", "f2(a)[b]")), ")")
    choice == 3 && is_chosen(place, 0.2) && return string("f(x)(", make_values(place, depth, choose(place, 0:2)), "; size = ", make(0), choose(place, ("", ", options...")), ")")
    choice <= 3 && return string("f", choose(place, 1:3), "(", make_values(place, depth, choose(place, 0:3)), ")")
    choice == 4 && is_chosen(place, 0.2) && return string("(", choose(place, ("+", "-", "*", "==", "<=", "!")), ")(", choose(place, VARIABLES), "..., ", make_values(place, depth, 1), ")")
    choice == 4 && is_chosen(place, 0.2) && return string(choose(place, ("+", "-", "*", "==", "÷", "!")), "(", choose(place, VARIABLES), "...", is_chosen(place, 0.5) ? ")" : ", $(make_values(place, depth, 1)))")
    choice == 4 && return string("(", make(), ")", choose(place, (" + ", " * ", " == ", " && ", " - ", " | ")), "(", make(), ")")
    choice == 5 && return string(choose(place, VARIABLES), choose(place, (" + ", " * ", " < ", " || ", " => ")), make(0))
    choice == 6 && return string(choose(place, VARIABLES), ".", make_name(place))
    # In an index, `begin` is the first place.
    choice == 7 && return string(choose(place, VARIABLES), "[", make_macro_value(MacroPlace(place.random, false, place.is_in_quote, false), 0), "]")
    choice == 8 && is_chosen(place, 0.3) && return make_list_rule(place, depth)
    choice == 8 && return string("[", make_values(place, depth, choose(place, 1:3)), "]")
    choice == 9 && return string("(", make_values(place, depth, choose(place, 2:3)), ")")
    choice == 10 && return string("(", choose(place, ("x", "(x, y)", "(x::Int)", "_", "(_, x, _::Int)", "()", "(x; size)", "(x; size::Int = 2)", "(x, y; size = 2, options...)", "(; size = 2)")), " -> ", make(), ")")
    choice == 11 && return string("f(", choose(place, VARIABLES), ") do x\n", make_macro_block(place, depth - 1), "\nend")
    choice in (12, 13) && return make_enclosed_call(place, depth - 1)
    choice in (14, 15) && return place.is_in_quote ? make_dollar(place, depth) : make_quote(place, depth - 1)
    choice == 19 && return string("(", choose(place, VARIABLES), "::", make_macro_type(place), ")")
    return string("f(begin\n", make_code_block(enter_definition(place), depth - 1), "\nend, 1)")
end

"A function without a name, in one of the forms that code for a macro keeps."
function make_written_function(place, depth)
    arguments = choose(place, ("x", "(x, y)", "(x, y = 2)", "(x; size = 2)", "()"))
    list = startswith(arguments, "(") ? arguments : "($arguments)"
    block() = make_macro_block(place, depth)
    return choose(place, (() -> "($arguments -> return $(make_macro_value(place, depth)))", () -> "($arguments -> return)", () -> "($arguments -> begin\n$(block())\nend)",
                          () -> "($arguments -> $(make_let_head(place, depth))\n$(block())\nend)", () -> "($arguments -> @inbounds begin\n$(block())\nend)", () -> "(function $list\n$(block())\nend)",
                          () -> "f1(function $list\n$(block())\nend, $(make_values(place, depth, 1)))", () -> "($(choose(place, ("f2(a)", "|>(f1)", "f1(a; size = 1)"))) do x, y\n$(block())\nend)"))()
end

"A local function in one of the forms that code for a macro keeps. No other function has its name."
function make_written_local_function(place, depth)
    head = string("g", choose(place, 10000:99999), choose(place, ("(x)", "(x, y = 2)", "(x; size = 2)", "()", "(x)::Int")))
    return choose(place, (() -> "$head = $(make_macro_value(place, depth))", () -> "$head = return $(make_macro_value(place, depth))", () -> "$head = begin\n$(make_macro_block(place, depth))\nend",
                          () -> "$(choose(place, ("", "", "@inline ", "@inbounds ")))(function $head\n$(make_macro_block(place, depth))\nend)"))()
end

"A new variable of a `let`, which can hide another one."
function make_new_variable(place, depth)
    name() = make_name(place, ("a", "b", "x", "size"))
    type() = is_chosen(place, 0.2) ? "::$(make_macro_type(place))" : ""
    return choose(place, (() -> string(name(), type()), () -> string(name(), type(), " = ", make_macro_value(place, depth)), () -> string(name(), " = ", make_macro_value(place, 0)),
                          () -> string("(first, ", choose(place, ("other", "_")), ") = ", make_macro_value(place, depth)), () -> string("g", choose(place, 1:99), "(x) = ", make_macro_value(place, depth))))()
end

"The head of a `let` up to its block."
make_let_head(place, depth) = strip(string("let ", join([make_new_variable(place, depth) for _ in 1:choose(place, 0:3)], choose(place, (", ", ",", ",\n  ")))))

"A `local`, whose new variables have names that no other variable has."
function make_local(place, depth)
    name() = string("n", choose(place, 1:9999))
    return string("local ", choose(place, (() -> name(), () -> string(name(), " = ", make_macro_value(place, depth)), () -> string(name(), ", ", name()), () -> string(name(), "::", make_macro_type(place), choose(place, ("", " = 1"))),
                                           () -> string(name(), ", ", name(), " = ", make_macro_value(place, depth)), () -> string("g", choose(place, 100:9999), "(x) = ", make_macro_value(place, depth))))())
end

"A `?`, a block, an `if`, a `try`, a `let` or an assignment that gives a value."
function make_block_value(place, depth)
    value() = make_macro_value(place, depth)
    variable() = choose(place, VARIABLES)
    statement() = choose(place, (() -> string(variable(), " = ", value()), () -> string(variable(), " += ", value()), () -> string("f1(", value(), ")"), () -> string(variable(), " && f2(", variable(), ")"), () -> string("g", choose(place, 1:99), "(x) = ", value()),
                                 () -> string("function g", choose(place, 1:99), "(x)\nreturn ", value(), "\nend"), () -> make_local(place, depth)))()
    list(separator) = join([[statement() for _ in 1:choose(place, 0:2)]; value()], separator)
    choice = choose(place, 1:13)
    # Directly behind the `->`, the block is the one of the closure, also with a mark. It gives a value only with `return`, and the reader refuses most blocks without one.
    if choice == 13
        lines = [[statement() for _ in 1:choose(place, 0:2)]; (is_chosen(place, 0.9) ? "return " : "") * value()]
        return string("(x -> ", choose(place, ("", "@inline ", "@inbounds ")), choose(place, ("begin", make_let_head(place, depth))), "\n", join(lines, "\n"), "\nend)")
    end
    choice >= 11 && return string("(", make_let_head(place, depth), "\n", list("\n"), "\nend)")
    choice <= 3 && return string("(", value(), " ? ", value(), choose(place, (" : ", " :\n  ")), value(), ")")
    choice == 4 && return string("(", variable(), " ? ", choose(place, (string(variable(), " = ", value()), string("(", variable(), " = ", value(), ")"), string("(", list("; "), ")"))), " : ", value(), ")")
    choice == 5 && return string("(", statement(), "; ", list("; "), ")")
    choice == 6 && return string("(", statement(), ";)")
    choice == 7 && return string("(begin\n", list("\n"), "\nend)")
    choice == 8 && return string("(if ", value(), "\n", list("\n"), "\n", choose(place, ("", string("elseif ", value(), "\n", list("\n"), "\n"))), "else\n", list("\n"), "\nend)")
    choice == 9 && return string("(try\n", list("\n"), "\ncatch\n", list("\n"), "\nend)")
    return string(variable(), " == (", variable(), " = ", value(), ")")
end

"""
A value whose text is close to that of another value: `-((a, b))` beside `-(a, b)`, a mark before a call with a list, before an assignment in parentheses or before a part of a call,
and a closure in front of or behind a value that runs one time.
"""
function make_close_value(place, depth)
    value(rest = 0) = make_macro_value(place, rest)
    variable() = choose(place, VARIABLES)
    mark() = choose(place, ("@inline", "@inbounds"))
    chain() = string(variable(), choose(place, (" < ", " <= ")), "2", variable(), choose(place, (" < ", " <= ")), value())
    choice = choose(place, 1:9)
    choice == 1 && return string(choose(place, ("-", "!")), "((", value(), ", ", value(depth), "))", choose(place, ("", "[1]")))
    choice == 2 && return string("-((", value(), ", ", value(), ")[", choose(place, ("1", "end")), "])")
    choice == 3 && return string("-(", variable(), ", ", value(), ")")
    choice == 4 && return string("(", variable(), " = ", mark(), " f1(", value(), choose(place, (", b...", "; b...", ", b..., 1", "; size = 1, b...")), ");)")
    choice == 5 && return string("(", mark(), " ", variable(), " = ", variable(), "[1];)")
    choice == 6 && return string("(", variable(), " += ", mark(), "(", variable(), "[1]);)")
    choice == 7 && return string("ccall((:g, LIBC), Int, (Int, Int), ", mark(), "(", variable(), "[1]), ", value(), ")")
    choice == 8 && return string("f(x -> begin\nb = ", chain(), "\nreturn b\nend, ", chain(), choose(place, ("", "; size = $(chain())")), ")")
    return string("f(", chain(), ") do x\nreturn ", chain(), "\nend")
end

"Three or four values with a comparison between each two of them."
function make_chain(place, depth)
    make() = is_chosen(place, 0.5) ? make_macro_value(place, 0) : string("f", choose(place, 1:3), "(", make_values(place, depth, 1), ")")
    signs = [choose(place, (" < ", " <= ", " > ", " == ", " != ", " ≤ ", " ≠ ")) for _ in 1:choose(place, 2:3)]
    return string(make(), map(sign -> sign * make(), signs)...)
end

"An assignment such as `a += 1`, whose place can be a variable, a field or an element."
function make_update(place, depth)
    index() = choose(place, ("1", "end", "end - 1", "b, c", make_macro_value(place, 0), string("f1(", make_macro_value(place, 0), ")")))
    owner() = place.is_in_quote && is_chosen(place, 0.3) ? make_dollar(place, 1) : choose(place, (VARIABLES..., "f2(a)"))
    target = choose(place, (() -> choose(place, VARIABLES), () -> string(owner(), ".", make_name(place)), () -> string(owner(), "[", index(), "]")))()
    return string(target, choose(place, (" += ", " -= ", " *= ", " |= ", " >>>= ", " ÷= ")), make_macro_value(place, depth))
end

"A label in the block of a loop, with or without a jump to it from the same block. No other label has its name, because two labels of a function have different names, and each jump needs its label."
function make_jump(place)
    name = string("again", choose(place, 1:99999))
    return choose(place, ("@label $name", "@label $name\na && @goto $name", "a && @goto $name\n@label $name", "@label $name\n@goto $name"))
end

"A loop with `=`, with more than one variable, or with a mark."
function make_short_loop(place, depth)
    list() = make_macro_value(place, 0)
    head = choose(place, (() -> string("for x = ", list()), () -> string("for x in ", list(), ", y in ", list()), () -> string("for x = ", list(), ", (y, z) = ", list(), ", i in 1:3"), () -> string("@simd for x in ", list())))()
    can_leave = !startswith(head, "@")
    block = join([make_update(place, depth - 1); can_leave && is_chosen(place, 0.5) ? choose(place, ("break", "a && break", "if a\n continue\n end", make_jump(place), make_jump(place), make_jump(place))) : "f1(x)"], "\n")
    return string(head, "\n", block, "\nend")
end

"A list from a rule with one loop or two, each with or without an `if`. It has brackets, or it is an argument of a call, or a value in parentheses."
function make_list_rule(place, depth)
    make_loop() = string(" for ", choose(place, ("x", "(x, y)", "_", make_name(place))), choose(place, (" in ", " = ")), make_macro_value(place, depth - 1), choose(place, ("", string(" if ", make_macro_value(place, depth - 1)))))
    rule = string(make_macro_value(place, depth - 1), join([make_loop() for _ in 1:choose(place, 1:2)]))
    is_chosen(place, 0.4) && return string(choose(place, ("(", "f1(", "f2(1, ")), rule, ")")
    return string(is_chosen(place, 0.3) ? make_macro_type(place) : "", "[", rule, "]")
end

"Code in a `quote`. It has no text above a statement, which Julia reads as a call of a macro of its own."
function make_quote(place, depth)
    inner = enter_quote(place)
    is_chosen(place, 0.5) && return string("quote\n", make_code_block(inner, depth), "\nend")
    code = is_chosen(place, 0.3) ? make_macro_definition(inner, depth) : is_chosen(place, 0.3) ? make_macro_statement(inner, depth) : make_macro_value(inner, max(depth, 1))
    return string(":(", code, ")")
end

is_text(statement) = startswith(statement, '"')

"The statements of a block. In code for a macro, the last one can be a value."
function make_macro_block(place, depth)
    statements = filter(!is_text, [make_macro_statement(place, depth) for _ in 1:choose(place, 1:3)])
    return join([statements; string("return ", make_macro_value(place, depth))], "\n")
end

function make_code_block(place, depth)
    make() = place.holds_definitions && is_chosen(place, 0.25) ? make_macro_definition(place, depth) : make_macro_statement(place, depth)
    return join(filter(!is_text, [make() for _ in 1:choose(place, 0:3)]), choose(place, ("\n", "\n\n", "\n")))
end

function make_macro_statement(place, depth)
    value() = make_macro_value(place, depth)
    choice = choose(place, 1:(place.is_in_code ? 18 : 14))
    choice == 18 && return make_written_local_function(place, depth)
    choice == 17 && return string(make_let_head(place, depth), "\n", make_macro_statement(place, depth - 1), "\nend")
    choice == 16 && return make_local(place, depth)
    is_chosen(place, 0.06) && return make_close_statement(place, depth)
    choice == 10 && return make_update(place, depth)
    choice == 11 && return make_short_loop(place, depth)
    choice == 12 && return string(choose(place, ("@inline ", "@inbounds ")), choose(place, ("a = f1(b)", "f1(a, b)", "a[1] = b", "a.name += 1", "begin\n f1(a)\n a[1] = b\nend", "if a\n f1(b)\nend",
                                                                                                "a = $(make_block_value(place, depth - 1))")))
    choice <= 2 && return string(place.is_in_quote && is_chosen(place, 0.3) ? make_dollar(place, 0) : choose(place, VARIABLES),
                                 place.is_in_code && is_chosen(place, 0.2) ? "::$(make_macro_type(place)) = " : " = ", value())
    choice <= 5 && return make_line_call(place, depth)
    choice == 6 && return string("if ", make_macro_value(place, 0), "\n", choose(place, VARIABLES), " = ", value(), "\nend")
    choice == 7 && return string("for x in ", choose(place, VARIABLES), "\n", make_line_call(place, depth - 1), "\nend")
    choice == 8 && return string("f(", make_values(place, depth, 2), ")")
    choice == 9 && return string(choose(place, VARIABLES), choose(place, (" && ", " || ")), choose(place, (make_line_call(place, 0), "f(1)", "(a = 1)", "(a += 1)")))
    place.is_in_code || choice <= 12 || return choice == 13 ? string(make_let_head(place, depth), "\n", make_line_call(place, depth - 1), "\nend") : make_local(place, depth)
    choice == 13 && return string(choose(place, ("(a, b)", "(a, _)", "_")), " = ", value())
    choice == 14 && return string("return ", value())
    return value()
end

"A local function with a block behind the `=`, or a mark before the only statement behind an `else`."
function make_close_statement(place, depth)
    # Outside of the code for a macro, a block of lines gives a value only with `return`.
    result = place.is_in_code ? "" : "return "
    value() = result * make_macro_value(place, depth - 1)
    name = string("g", choose(place, 100:9999))
    choice = choose(place, 1:4)
    choice == 1 && return string(name, "(x) = begin\nf1(x)\n", value(), "\nend")
    choice == 2 && return string(name, "(x)::Int = try\n", result, "f1(x)\ncatch\n", value(), "\nend")
    choice == 3 && return string("function ", name, "(x)\nf1(x)\nreturn ", make_macro_value(place, depth - 1), "\nend")
    return string("if a\nf1(b)\nelse\n", choose(place, ("@inline ", "@inbounds ")), "if b\nf1(a[1])\nend\nend")
end

"The value of a constant, or a `ScopedValue` that has it as its first value."
function make_first_value(place, value)
    is_chosen(place, 0.7) && return value
    return is_chosen(place, 0.5) ? "ScopedValue($value)" : "ScopedValue{$(make_macro_type(place))}($value)"
end

"The methods of a struct, in each form that code for a macro keeps."
make_inner_methods(place, name) = ("$name(x) = new(x)", "@inline $name(@nospecialize(x), y) = new(x)", "$name(x) = begin\nf1(x)\nreturn new(x)\nend", "function $name(x)\nf1(x)\nreturn new(x)\nend")

"A definition in code for a macro."
function make_macro_definition(place, depth)
    place = enter_definition(place)
    name, type = make_name(place, ("Item", "Entry")), () -> make_macro_type(place)
    choice = choose(place, 1:6)
    if choice <= 2
        fields = [choose(place, ("$(make_name(place)) # note", "$(make_name(place))::$(type())", "$(make_name(place))::$(type()) = $(make_macro_value(place, depth - 1))", "\"the text of a field\"\nz$index::Int", (startswith(name, "\$(") ? () : make_inner_methods(place, name))...)) for index in 1:choose(place, 0:4)]
        place.is_in_quote && is_chosen(place, 0.3) && push!(fields, "\$(list...)")
        # Two fields of one struct have two names.
        fields = unique(field -> first(split(field, r"::| ")), fields)
        return string(choose(place, ("struct ", "mutable struct ")), name, choose(place, ("", " <: Document", "{T}")), "\n", join(fields, "\n"), "\nend")
    end
    choice == 3 && return string(choose(place, ("", "", "@inline ")), "function ", name, "(x::", type(), choose(place, ("", ", @nospecialize(z)")), ", y", choose(place, ("", " = 1", "...")), ")\n", make_macro_block(place, depth - 1), "\nend")
    choice == 4 && return string("const ", name, is_chosen(place, 0.2) ? "::$(type()) = $(make_macro_value(place, depth))" : " = $(make_first_value(place, make_macro_value(place, depth)))")
    choice == 5 && return string("abstract type ", name, " end")
    return string("function ", name, " end")
end

"A part of a macro call, which can stand behind a space."
function make_part(place, depth)
    code = enter_code(place)
    choice = choose(place, 1:12)
    choice == 1 && place.holds_definitions && return make_macro_definition(code, depth)
    choice == 2 && return string("begin\n", make_code_block(code, depth - 1), "\nend")
    choice == 3 && return string(is_chosen(place, 0.3) ? "x::$(make_macro_type(code)) = " : "x = ", make_macro_value(code, depth))
    choice == 4 && return string("x::", make_macro_type(code))
    choice == 5 && return "list..."
    choice == 6 && return choose(place, ("!a", "(-a)", place.is_in_quote ? "[a]" : ":(a + 1)", "a - 1", "a:b", "(a, b) = c", "(return a)", "x -> x"))
    return make_macro_value(code, depth)
end

make_macro_name(place) = choose(place, ("@document", "@wrap_at", "@log", "@n"))

"Two parts in the line of a call: one that ends with `end`, with or without parentheses, and behind it one whose first sign can also stand between two values or behind a value."
function make_close_parts(place, depth)
    code = enter_code(place)
    head = choose(place, ("x -> begin", "(x, y = 2) -> begin", "x -> @inbounds begin", "x -> let y = a", "function (x)", "function (x; size = 2)", "f1(a) do x", "begin", "if a", "let x = a", "try\nf1(a)\ncatch"))
    value = string(head, "\n", make_macro_block(code, depth - 1), "\nend")
    return [is_chosen(place, 0.4) ? "($value)" : value; choose(place, (":(a + 1)", ":a", ":(!a)", "!a", "!(a + b)", "[a, 1]", "[1]", "(a, b)", "(a + b)", "(-a)", "\"text\"", "\"a \$b\"", "`log 'a'`", "::Int", "x -> !x"))]
end

"`@name part other`. Julia reads a `begin` before an operator as a part of its own, and a text directly behind the name of a macro is a part too."
make_line_call(place, depth) = join([make_macro_name(place); is_chosen(place, 0.15) ? make_close_parts(place, depth) : make_parts(place, depth)], " ")
make_enclosed_call(place, depth) = string(make_macro_name(place), "(", join(make_parts(place, depth), ", "), ")")

"The parts of a call. Only the last one can be a constant or a function with a mark."
function make_parts(place, depth)
    parts = [make_part(place, depth) for _ in 1:choose(place, 0:3)]
    return [part for (index, part) in enumerate(parts) if index == length(parts) || !startswith(part, r"const|@inline function")]
end

"A random text with one to four definitions, each with a macro."
function make_macro_text(random)
    place = MacroPlace(random, false, false, false)
    definitions = map(1:choose(place, 1:4)) do index
        choice = choose(place, 1:5)
        choice == 1 && return make_line_call(MacroPlace(random, false, false, true), 2)
        choice == 2 && return string("const VALUE$index = ", make_enclosed_call(place, 2))
        choice == 3 && return "macro made$index end"
        head = choice == 4 ? "macro made$index" : "function make$index"
        return string(head, "(a, b, c, list)\n", make_macro_block(place, 3), "\nend")
    end
    return join(definitions, choose(place, ("\n\n", "\n", "\n# a comment\n")))
end
