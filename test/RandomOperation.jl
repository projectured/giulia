# Random own methods of the functions and operators of the language, such as `Base.:(==)(a::S1, b::S1)`, for the programs of the random comparisons.
#
# A generator has the methods that a new function can call in `functions`, and in `planned` those that come later. A function before an own `==` can
# not compare two values with it, also not through `!=`, because the method can call this function, and then the call has no end.

# The operators with the numbers of their arguments, and the ones among them with a result that must be a `Bool`, because other operators use it.
const OPERATORS = ["+" => 2, "-" => 2, "-" => 1, "*" => 2, "/" => 2, "&" => 2, "|" => 2, "!" => 1, "<<" => 2, ">>" => 2, ">>>" => 2, "∘" => 2, "|>" => 2, "in" => 2,
                   "==" => 2, "==" => 2, "==" => 2, "!=" => 2, "<" => 2, "<=" => 2, ">" => 2, ">=" => 2]
const COMPARISON_NAMES = ["==", "!=", "<", "<=", ">", ">=", "isless", "isequal"]

is_operator_name(name) = any(==(name) ∘ first, OPERATORS)
is_comparison_name(name) = name in COMPARISON_NAMES

"The name of a function in the definition of a method: with `Base.` for a function of the language that takes own methods."
write_method_name(name, language_names) = is_operator_name(name) ? "Base.:($name)" : name in language_names ? "Base.$name" : name

"""
The name and the arguments of a method. The name `::` stands for the call of a value, as in `(a1::S1)(a2::Int)`, where the value is the first argument.
"""
function write_method_head(name, language_names, arguments)
    name == "::" || return "$(write_method_name(name, language_names))($arguments)"
    called, others = split("$arguments, ", ", "; limit = 2)
    return "($called)($(chopsuffix(others, ", ")))"
end

"A call of a function or an operator with some values, as a value that a `.` or a `[` can follow."
function write_call(name, values, keywords = "")
    name == "getindex" && return "$(first(values))[$(join(values[2:end], ", "))]"
    name == "::" && return "$(first(values))($(join(values[2:end], ", ")))"
    name == "setindex!" && return "$(values[1])[$(join(values[3:end], ", "))] = $(values[2])"
    is_operator_name(name) || return "$name($(join(values, ", "))$keywords)"
    return length(values) == 1 ? "($name($(only(values))))" : "($(values[1]) $name $(values[2]))"
end

has_planned(generator, name, types...) = (name, collect(String, types)) in generator.planned
has_own_method(generator, name, types...) =
    any(other -> other.name == name && collect(String, types) in list_method_types(other), generator.functions)

"""
Whether a function can compare two values of two types with an operator now: with an own method that exists, or with a fallback of the language whose own
methods exist. `can_be_same(name, type, other)` says whether two values without an own `==` have the same `===` in each system. Its name is the
function that compares their parts: `==`, or `isequal` for a call of `isequal`.
"""
function can_compare(can_be_same, generator, name, type, other)
    has_planned(generator, name, type, other) && return false
    has_own_method(generator, name, type, other) && return true
    needs_own_method(generator, name, type, other) && return false
    check(name, types...) = can_compare(can_be_same, generator, name, types...)
    name == "==" && return can_be_same("==", type, other)
    name == "!=" && return check("==", type, other)
    name == "isequal" && return can_compare((_, types...) -> can_be_same("isequal", types...), generator, "==", type, other)
    name == "<" && return check("isless", type, other)
    name == ">" && return check("<", other, type)
    name == "<=" && return check("<", type, other) && check("==", type, other)
    name == ">=" && return check("<=", other, type)
    return false
end

"Whether Julia compares two values of two types only with an own method. A generator with structs below the abstract types of the language has a method of it."
needs_own_method(generator, name, type, other) = false

"The operators that can compare two values of two types now."
list_comparisons(can_be_same, generator, type, other) =
    [name for name in COMPARISON_NAMES if can_compare(can_be_same, generator, name, type, other)]
