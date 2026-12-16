"""
The compiler in the folder `compiler`, which is written in the language itself. Here Julia runs it.

In the language, each function marks its slot when it starts. Julia does not do this, so the module puts a mark at the start of
each function: the function `n` writes 1 into `PART_MARKS[n]`.
"""
module NewCompiler

using SHA: sha256

const FILES = ["Text", "TextTable", "FixedNames", "Token", "Node", "Parser", "JuliaNames", "Reader", "Field", "Question", "Layout",
               "Checker", "LlvmHelper", "LlvmText", "LlvmOperation", "CFunction", "CodeText"]
const FOLDER = joinpath(@__DIR__, "..", "..", "compiler")

const PART_MARKS = UInt8[]
const PART_NAMES = String[]
const PART_TEXTS = String[]
const OTHER_TEXTS = String[]                 # the structs and the constants, which each function can depend on

remove_lines(value) = value
remove_lines(expression::Expr) = Expr(expression.head, (remove_lines(argument) for argument in expression.args if !(argument isa LineNumberNode))...)

function get_signature(expression::Expr)
    signature = expression.args[1]
    signature.head === :(::) && (signature = signature.args[1])
    return string(signature.args[1], "(", join((argument.args[2] for argument in signature.args[2:end]), ", "), ")")
end

"Put the mark of a function at its start."
add_mark(expression::Expr, index::Int) =
    Expr(:function, expression.args[1], Expr(:block, :(@inbounds PART_MARKS[$index] = 0x01), expression.args[2].args...))

"Define what an expression of a file of the compiler says."
function define_part(expression)
    expression isa Expr || return
    if expression.head === :function
        push!(PART_MARKS, 0x00)
        push!(PART_NAMES, get_signature(expression))
        push!(PART_TEXTS, string(remove_lines(expression)))
        expression = add_mark(expression, length(PART_MARKS))
    else
        push!(OTHER_TEXTS, string(remove_lines(expression)))
    end
    Core.eval(@__MODULE__, expression)
end

for file in FILES
    path = joinpath(FOLDER, file * ".jl")
    include_dependency(path)
    foreach(define_part, Meta.parseall(read(path, String); filename = path).args)
end

compute_part_version(text::String) = bytes2hex(sha256(string(text, "\n", join(OTHER_TEXTS, "\n"))))
const PART_VERSIONS = map(compute_part_version, PART_TEXTS)

"""
Make the questions about an empty program, with the functions of this compiler as inputs.
"""
function make_marked_program()
    program = make_program()
    program.part_marks = PART_MARKS                # one set of marks, so one task at a time can use the compiler
    for (name, version) in zip(PART_NAMES, PART_VERSIONS)
        number = get_number!(program.names, name)
        push!(program.part_names, number)
        set_input!(program, ASK_COMPILER_PART, number, version)
    end
    return program
end

end
