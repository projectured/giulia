# What Giulia did with a check, and the reasons why it refuses one, from its messages.

using Base.JuliaSyntax: JuliaSyntax, @K_str

"What a message of Giulia says about a check: the kind of the thing that is missing, and its name. `plan` is the plan that brings it, or an empty text."
struct TestReason
    kind::String
    name::String
end

"Between two messages of one check."
const MESSAGE_END = " ⏎ "

"What a call says that would make a number with more than 64 bits. No value of Giulia has the type in it (library.md, \"The types of the large numbers\")."
const LARGE_NUMBER = r"`(\w+)` is a type for numbers with more than 64 bits, which Giulia does not have"

"""
What Giulia did with the program of a check, and its message. `answer` is the value of the JSON text that the server gave.

- `passes`: the test of the check runs and passes.
- `refused`: Giulia does not take the program, or the test stops at a call that would make a number with more than 64 bits.
- `differs`: the test runs and does not pass, so Giulia gives another result than Julia.
- `fault`: the server stopped its work at a fault of its own. This is never the answer to a program, so it is not `refused`.
"""
function read_result(answer, text)
    answer isa Dict || return "refused", first(text, 300)
    startswith(get(answer, "error", ""), "a fault in the server") && return "fault", answer["error"]
    isempty(get(answer, "errors", [])) || return "refused", join(unique(String[entry["message"] for entry in answer["errors"]]), MESSAGE_END)
    haskey(answer, "tests") || return "refused", first(text, 300)
    # a function of the file such as `test_old()` is a test of Giulia too
    isempty(answer["tests"]["problems"]) && return answer["tests"]["passed"] > 0 ? ("passes", "") : ("refused", "the test does not run")
    problem = first(answer["tests"]["problems"])
    message = strip(string(problem["outcome"], ": ", get(problem, "exception", ""), " ", get(problem, "reason", "")), [':', ' '])
    return occursin(LARGE_NUMBER, message) ? "refused" : "differs", message
end

"The different reasons of a refused check, in the order of the messages."
list_reasons(row::TestRow) = unique(map(read_reason, split(row.message, MESSAGE_END)))

const TYPE_WITH_PARAMETERS = "a name with type parameters for a type, as `Pairs{T} = Vector{Pair{T}}`"

# One message of Giulia can stand for more than one missing form. The code in it says which one: the start of the message, the code, and the reason.
const REASONS_BY_CODE = [
    (r"^write `@inline` or `@inbounds`", r"^@inbounds begin\b", "a mark before a block"),
    (r"^the top level holds only", r"^\w+\{[^()]*\} = ", TYPE_WITH_PARAMETERS),
    (r"^the top level holds only", r"^@generated\b", "the macro @generated"),
    (r"^the top level holds only", r"^@enum\b", "the macro @enum"),
    (r"^the top level holds only", r"^[\w.]*@\w+", "a mark or a macro before a method"),
    (r"^the top level holds only", r"^((bare)?module|using|import|export|public)\b", "a module, or a name from one"),
    (r"^the top level holds only", r"^typegroup\b", "`typegroup`"),
    (r"^the top level holds only", r"^primitive\b", "`primitive type`"),
    (r"^the top level holds only", r"", "code that runs at the top level"),
    (r"^write each field as", r"^const ", "a `const` field"),
    (r"^write each field as", r"^@atomic\b", "an `@atomic` field"),
    (r"^write each field as", r"=", "a default value of a field"),
    (r"^write each argument as", r"\.\.\.$", "a variable number of arguments"),
    (r"^write each argument as", r"^\(", "a tuple in the place of an argument"),
    (r"^only a variable, a field or an element", r"^\w+\{", TYPE_WITH_PARAMETERS),
    (r"^only a variable, a field or an element", r"^\w+::", "a variable with a written type"),
    (r"^`Val` takes", r"", "a value as a type parameter")]

"""
The reason in a message, without the code of the check. A name of Julia that Giulia does not have is a function, an exception, a type or a value of `Base`,
and each other reason is a form of the language.
"""
function read_reason(message::AbstractString)
    found = match(r"^there is no (?:function or struct|variable or constant|type) (@?[^\s{]+)", message)
    found === nothing && (found = match(LARGE_NUMBER, message))
    found === nothing || return describe_missing_name(String(found[1]))
    occursin(r"^the macro `[^`]*` can not run yet", message) && return TestReason("form", "a definition of a macro")
    found = match(r"^`(@[^`]+)` is a macro, and Giulia can not run a macro call", message)
    found === nothing || return TestReason("form", string("the macro ", found[1]))
    startswith(message, "a `quote` makes code for a macro") && return TestReason("form", "a `quote`")
    text = replace(message, r"^`(?:[^`]|``)*`: " => "")                    # the code that the message is about
    text == "this is not in the language" && return TestReason("form", describe_form(message))
    code = match(r"^`((?:[^`]|``)*)`: ", message)
    place = code === nothing ? nothing : findfirst(((start, pattern, _),) -> occursin(start, text) && occursin(pattern, code[1]), REASONS_BY_CODE)
    place === nothing || return TestReason("form", last(REASONS_BY_CODE[place]))
    startswith(text, "the operators are") && return TestReason("form", describe_form(message))
    text = replace(text, r"^a type is `Int`.*" => "a type that Giulia does not have", r"it gets .*" => "it gets …", r"^(\w+) is a variable here" => "a name is a variable here",
        r"^a path reads \w+ before" => "a path reads a variable before", r"a local function has one method, and \w+" => "a local function has one method, and f",
        r"^the text defines .* two times" => "the text defines a name two times", r"^a path through \w+ ends" => "a path through f ends", r"^the type (\w+)\{.*?\} (?=is|as)" => s"the type \1{…} ")
    return TestReason("form", String(first(text, 110)))
end

function describe_missing_name(name)
    symbol = Symbol(name)
    isdefined(Base, symbol) || return TestReason("name", "a name that `Base` does not have")
    value = getglobal(Base, symbol)
    return TestReason(value isa Type ? (value <: Exception ? "exception" : "type") : value isa Function ? "function" : "value", name)
end

# The names of the forms that the parser of Julia names in another way. The report of the converter of the editor uses the same names.
const FORM_NAMES = Dict(kind => name for (name, kinds) in (
    "a list from a rule" => "generator comprehension typed_comprehension filter",
    "a matrix" => "vcat hcat ncat row nrow typed_vcat typed_hcat typed_ncat",
    "a block with a value" => "block begin",
    "`f.(items)`, or an operator with a dot" => "dotcall",
    "`f(items...)`" => "...",
    "`local`" => "local",
    "`global`" => "global",
    "a call that the language does not have" => "call",
    "a type that the language does not have" => "curly") for kind in split(kinds))

"The form of the code in a message, by the parser of Julia."
function describe_form(message)
    code = match(r"^`((?:[^`]|``)*)`: ", message)
    code === nothing && return "?"
    startswith(code[1], r"let\b") && return "let"
    startswith(code[1], r"r\"") && return "a regular expression"
    occursin(r"^(?!begin\b).* for .+( in |=)", code[1]) && return "a list from a rule"
    found = match(r"^@[\w.]+", code[1])
    found === nothing || return string("the macro ", found.match)
    tree = try JuliaSyntax.parsestmt(JuliaSyntax.SyntaxNode, String(code[1]); version = v"1.14", ignore_errors = true) catch; return "?" end
    while JuliaSyntax.kind(tree) == K"wrapper" && JuliaSyntax.numchildren(tree) > 0
        tree = JuliaSyntax.children(tree)[1]
    end
    kind = JuliaSyntax.kind(tree)
    kind == K"call" && JuliaSyntax.is_infix_op_call(tree) && return string("the operator `", JuliaSyntax.sourcetext(JuliaSyntax.children(tree)[2]), "`")
    return get(FORM_NAMES, string(kind), string(kind))
end

"The plan of Giulia that brings a missing thing, or an empty text."
function find_plan(reason::TestReason)
    text = string(reason.kind, ": ", reason.name)
    place = findfirst(((pattern, _),) -> occursin(pattern, text), PLANS)
    return place === nothing ? "" : last(PLANS[place])
end
