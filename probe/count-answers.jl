# Counts what all answers of a program give to the store, and what an edit of one definition reaches. The programs are the example, the compiler
# itself, and a program with 10,000 functions that call each other as a tree.
#
#   julia --project=. probe/count-answers.jl
using Giulia
const Compiler = Giulia.Compiler
include(joinpath(@__DIR__, "..", "test", "Example.jl"))

const KINDS = ["SOURCE", "METHODS", "COMPILER_PART", "SETTING", "LIBRARY", "NAME", "CONSTANTS", "COMPILER_PARTS", "TREE", "LAYOUT", "RESULT_TYPE", "FUNCTION",
               "COPY", "CODE", "CALLER", "TRACED_CODE", "NAME_ROLE"]
const FUNCTION_COUNT = 10_000

"Put the texts of some groups into an empty program, and check it one time."
function check_groups(groups)
    empty = Giulia.make_checked_program(Giulia.EMPTY_PROGRAM.program)
    program, last_number = empty.program, Ref(0)
    for (name, text) in groups
        program = Giulia.edit_program(bound -> Compiler.set_text!(bound, text, name), empty.questions, program, hash(name), last_number).program
    end
    time = @elapsed checked = Giulia.make_checked_program(program, empty)
    return checked, time
end

get_quantile(values, part) = sort(values)[clamp(ceil(Int, part * length(values)), 1, length(values))]
describe(values) = "median $(get_quantile(values, 0.5)), 90 % $(get_quantile(values, 0.9)), largest $(maximum(values))"

function report(title, groups)
    checked, time = check_groups(groups)
    (; program) = checked.questions
    sizes = [ncodeunits(text) for text in program.answers.texts]
    questions = [(; question.kind, question.answer, reads = collect(question.reads)[1:2:end], readers = collect(question.readers)) for question in program.questions]
    println("$title: $(length(checked.keys)) functions, $(length(questions)) questions, $(length(sizes)) answers with $(round(sum(sizes) / 1e6; digits = 1)) MB, ",
            "$(sum(question -> length(question.reads), questions)) reads, $(round(Giulia.get_used_size(checked.questions) / 1e6; digits = 1)) MB of memory, ",
            "checked in $(round(time; digits = 2)) s")
    for kind in eachindex(KINDS)
        found = filter(question -> question.kind == kind, questions)
        isempty(found) && continue
        answers = unique(question.answer for question in found if question.answer > 0)
        println("  ", rpad(KINDS[kind], 16), lpad(length(found), 7), " questions ", lpad(length(answers), 7), " different answers ",
                lpad(round(sum(answer -> sizes[answer], answers; init = 0) / 1e6; digits = 2), 6), " MB")
    end
    marked = map(filter(index -> questions[index].kind == 1, eachindex(questions))) do source
        seen, waiting = Set([source]), [source]
        while !isempty(waiting)
            foreach(reader -> reader in seen || (push!(seen, reader); push!(waiting, reader)), questions[pop!(waiting)].readers)
        end
        return length(seen) - 1
    end
    println("  questions that an edit of one definition reaches: ", describe(marked))
end

report("the example", ["main.gl" => EXAMPLE])
report("the compiler", [file * ".gl" => read(joinpath(@__DIR__, "..", "compiler", file * ".gl"), String) for file in Giulia.CompilerInJulia.FILES])
count = FUNCTION_COUNT - 8
calls(index) = join((" + work_$next(x)" for next in (2index, 2index + 1) if next <= count))
report("$FUNCTION_COUNT functions", ["main.gl" => EXAMPLE * join("function work_$index(x::Int)\n    return x + $index$(calls(index))\nend\n" for index in 1:count)])
