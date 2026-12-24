# The functions of the compiler that the comparisons of the folder `test` call, with the answers of the executable.

"The compiler as the definitions of the folder `test` see it. A name of a node is a number of the one table of names, as in the compiler."
module Compiler

using ..Main: ROOT_FOLDER, ask_compiler

# The numbers of the kinds of a node.
for found in eachmatch(r"^const (NODE_\w+) = (\d+)"m, read(joinpath(ROOT_FOLDER, "compiler", "Node.gl"), String))
    @eval const $(Symbol(found[1])) = $(parse(Int, found[2]))
end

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

end
