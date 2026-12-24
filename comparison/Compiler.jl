# The functions of the compiler that the definitions of the folder `test` call, with the answers of its process.

"The compiler as the definitions of the folder `test` see it. A name of a node is a number of the one table of names, as in the compiler."
module Compiler

using ..Main: Giulia, ROOT_FOLDER, ask_compiler, load_definitions

"Take each constant and some other definitions of a file of the compiler."
load_compiler_definitions(file, names...) =
    load_definitions(joinpath(ROOT_FOLDER, "compiler", "$file.gl"), collect(String, names); is_wanted = name -> name == uppercase(name), into = @__MODULE__, change = Giulia.add_condition_checks)

load_definitions(joinpath(ROOT_FOLDER, "compiler", "Text.gl"); into = @__MODULE__, change = Giulia.add_condition_checks)
load_compiler_definitions("Token", "is_digit")
load_compiler_definitions("Node", "TextReader", "read_integer")
load_compiler_definitions("Field", "skip_field!", "read_field!", "read_number_field!")
load_compiler_definitions("Question")
load_compiler_definitions("Summary", "Summary", "fill_facts", "make_unknown_summary", "read_keepers!", "read_texts!", "read_summary", "read_fact_value", "has_object",
                          "is_make_step", "is_outside_keeper")

"The names with their numbers and with their ranks as operators."
struct NameTable
    texts::Vector{String}
    numbers::Dict{String,Int}
    ranks::Vector{Int}
end

struct Node
    kind::Int
    name::Int
    children::Vector{Node}
end

const (JULIA_NAMES, NAMES) = let
    names, lines... = ask_compiler("names")
    parts = split.(lines, ' '; limit = 2)
    texts = String.(last.(parts))
    names, NameTable(texts, Dict(text => number for (number, text) in enumerate(texts)), parse.(Int, first.(parts)))
end

const NAME_EXCEPTION, NAME_SYMBOL = "Exception", "Symbol"

make_names() = NAMES
find_number(table, text) = get(table.numbers, text, 0)
get_rank(number) = NAMES.ranks[number]
get_method_name(names, number) = names.texts[number]
has_noinline(node) = node.kind == NODE_FUNCTION && last(node.children).kind == NODE_NOINLINE
is_guard(node) = node.kind == NODE_IF && node.name != 0
get_guarded_statement(node) = first(node.children[NAMES.texts[node.name] == "&&" ? 2 : 3].children)

# The name of a float is its bits as the compiler reads them.
read_float_bits(text, first, last) = parse(Int, SubString(text, 2))
is_single_float_text(text, first, last) = startswith(text, 's')

"Read a node from the text that the driver writes."
function read_node(input)
    kind = 0
    sign = read(input, Char)
    while isdigit(sign)
        kind = 10 * kind + (sign - '0')
        sign = read(input, Char)
    end
    number = parse(Int, readuntil(input, ' '))
    if sign == ':'
        name = String(read(input, number))
        number = isempty(name) ? 0 : get!(NAMES.numbers, name) do
            push!(NAMES.texts, name)
            return length(NAMES.texts)
        end
    end
    return Node(kind, number, [read_node(input) for _ in 1:parse(Int, readuntil(input, ' '))])
end

"The trees of the definitions of a text, and the messages of its errors, from an answer of the driver."
function read_trees(answer)
    input = IOBuffer(answer)
    read(input, Char) == 'e' && return nothing, split(read(input, String), '\n')
    trees = Node[]
    while !eof(input)
        push!(trees, read_node(input))
    end
    return trees, SubString{String}[]
end

# The questions about the program that is open in the process of the compiler. A name of the program is its text here.
get_number!(names, text) = text
is_subtype(program, type, other) = only(ask_compiler("subtypes", ["$(ncodeunits(type)) $type$other"])) == "true"

"The step of a method that a fact names as its cause: its kind and the name that it is about."
function find_cause_step(program, slot, step)
    kind, name = split(only(ask_compiler("causes", ["$step $slot"])), ' '; limit = 2)
    return (; kind = parse(Int, kind), name)
end

"The text for LLVM of an answer about the code of a method."
function read_code(program, text)
    isempty(text) && return (; text)
    reader = TextReader(text, 1)
    read_texts!(reader)                      # the slots that the code names
    return (; text = read_field!(reader))
end

end
