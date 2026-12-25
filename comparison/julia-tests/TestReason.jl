# The reasons why Giulia refuses a check, from its messages.

using Base.JuliaSyntax: JuliaSyntax, @K_str

"What a message of Giulia says about a check: the kind of the thing that is missing, and its name. `plan` is the plan that brings it, or an empty text."
struct TestReason
    kind::String
    name::String
end

"Between two messages of one check."
const MESSAGE_END = " ⏎ "

"The different reasons of a refused check, in the order of the messages."
list_reasons(row::TestRow) = unique(map(read_reason, split(row.message, MESSAGE_END)))

"""
The reason in a message, without the code of the check. A name of Julia that Giulia does not have is a function, an exception, a type or a value of `Base`,
and each other reason is a form of the language.
"""
function read_reason(message::AbstractString)
    found = match(r"^there is no (?:function or struct|variable or constant|type) (@?[^\s{]+)", message)
    found === nothing || return describe_missing_name(String(found[1]))
    text = replace(message, r"^`(?:[^`]|``)*`: " => "")                    # the code that the message is about
    text == "this is not in the language" && return TestReason("form", describe_form(message))
    startswith(text, "the operators are") && return TestReason("form", string("the operator ", describe_form(message)))
    text = replace(text, r"^a type is `Int`.*" => "a type that Giulia does not have", r"it gets .*" => "it gets …", r"^(\w+) is a variable here" => "a name is a variable here",
        r"^a path reads \w+ before" => "a path reads a variable before", r"a local function has one method, and \w+" => "a local function has one method, and f")
    return TestReason("form", String(first(text, 110)))
end

function describe_missing_name(name)
    symbol = Symbol(name)
    isdefined(Base, symbol) || return TestReason("name", "a name that `Base` does not have")
    value = getglobal(Base, symbol)
    return TestReason(value isa Type ? (value <: Exception ? "exception" : "type") : value isa Function ? "function" : "value", name)
end

"The form of the code in a message, as the parser of Julia names it."
function describe_form(message)
    code = match(r"^`((?:[^`]|``)*)`: ", message)
    code === nothing && return "?"
    startswith(code[1], r"let\b") && return "let"
    found = match(r"^@[\w.]+", code[1])
    found === nothing || return string("the macro ", found.match)
    tree = try JuliaSyntax.parsestmt(JuliaSyntax.SyntaxNode, String(code[1]); version = v"1.14", ignore_errors = true) catch; return "?" end
    while JuliaSyntax.kind(tree) == K"wrapper" && JuliaSyntax.numchildren(tree) > 0
        tree = JuliaSyntax.children(tree)[1]
    end
    kind = JuliaSyntax.kind(tree)
    kind in (K"call", K"dotcall") && JuliaSyntax.is_infix_op_call(tree) &&
        return string(JuliaSyntax.sourcetext(JuliaSyntax.children(tree)[2]), kind == K"dotcall" ? " with a dot" : "")
    return string(kind)
end

"The plan of Giulia that brings a missing thing, or an empty text."
function find_plan(reason::TestReason)
    text = string(reason.kind, ": ", reason.name)
    place = findfirst(((pattern, _),) -> occursin(pattern, text), PLANS)
    return place === nothing ? "" : last(PLANS[place])
end
