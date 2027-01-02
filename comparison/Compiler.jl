# The functions of the compiler that the definitions of the folder `test` call, with the answers of its process.

"The compiler as the definitions of the folder `test` see it. A name of a node is a number of the one table of names, as in the compiler."
module Compiler

using ..Main: Giulia, ROOT_FOLDER, ask_compiler, load_definitions

"Take each constant and some other definitions of a file of the compiler."
load_compiler_definitions(file, names...) =
    load_definitions(joinpath(ROOT_FOLDER, "compiler", "$file.gl"), collect(String, names); is_wanted = name -> name == uppercase(name), into = @__MODULE__, change = Giulia.add_condition_checks)

load_definitions(joinpath(ROOT_FOLDER, "compiler", "Text.gl"); into = @__MODULE__, change = Giulia.add_condition_checks)
load_compiler_definitions("Token", "is_digit", "find_open_quote")
load_definitions(joinpath(ROOT_FOLDER, "compiler", "FixedNames.gl"), ["FIRST_TYPE", "LAST_FUNCTION", "NAME_ASSIGN", "NAME_QUESTION", "NAME_PRESERVE", "NAME_AND", "NAME_OR", "NAME_IF", "NAME_HASMETHOD", "NAME_WHICH", "NAME_TYPE_TYPE", "NAME_PAIR_KEYWORDS"]; into = @__MODULE__)
load_compiler_definitions("Node", "TextReader", "read_integer")
load_compiler_definitions("Field", "append_field!", "append_number_field!", "skip_field!", "read_field!", "read_number_field!")
load_compiler_definitions("Printer")
load_compiler_definitions("Question")
load_compiler_definitions("Bound")
load_compiler_definitions("Request", "make_request_text", "make_formed_request_text")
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
    first::Int                               # the place of its first byte in the text, or 0
end

Node(kind, name, children) = Node(kind, name, children, 0)

const (JULIA_NAMES, JULIA_MACROS, NAMES) = let
    names, macros, lines... = ask_compiler("names")
    parts = split.(lines, ' '; limit = 2)
    texts = String.(last.(parts))
    names, macros, NameTable(texts, Dict(text => number for (number, text) in enumerate(texts)), parse.(Int, first.(parts)))
end

const NAME_EXCEPTION, NAME_SYMBOL, NAME_TUPLE, NAME_NAMED_TUPLE = "Exception", "Symbol", "Tuple", "NamedTuple"

make_names() = NAMES
find_number(table, text) = get(table.numbers, text, 0)
get_rank(number) = get(NAMES.ranks, number, 0)   # `read_node` adds the names of a text behind the fixed ones, and only a fixed one has a rank
get_method_name(names, number) = names.texts[number]
has_noinline(node) = node.kind == NODE_FUNCTION && last(node.children).kind == NODE_NOINLINE

# The reader puts the values of a call with a list into one tuple, and its keywords into another one. These functions of the compiler give each value and each keyword of the text.
const NAME_DOTS = NAMES.numbers["..."]
for (file, names...) in (("Node", "is_guard", "is_conditional", "is_enclosed_assignment", "is_preserve_block", "is_keyword_pairs", "takes_value", "get_guarded_statement", "is_own_test"), ("ClosureCheck", "join_nodes"), ("Stop", "copy_nodes"), ("Printer", "open_keywords", "get_written_test"), ("Reader", "is_list_of_names", "has_list", "list_given_values"))
    load_definitions(joinpath(ROOT_FOLDER, "compiler", "$file.gl"), collect(String, names); into = @__MODULE__, change = Giulia.add_condition_checks)
end

# The name of a float is its bits as the compiler reads them.
read_float_bits(text, first, last) = parse(Int, SubString(text, 2))
is_single_float_text(text, first, last) = startswith(text, 's')

"The number of a name in the one table, which gets a new one at its end."
function get_name_number(name)
    isempty(name) && return 0
    return get!(NAMES.numbers, name) do
        push!(NAMES.texts, name)
        return length(NAMES.texts)
    end
end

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
        number = get_name_number(name)
    end
    first = parse(Int, readuntil(input, ' '))
    return Node(kind, number, [read_node(input) for _ in 1:parse(Int, readuntil(input, ' '))], first)
end

# The words of a command, as the checker of the compiler reads them from the text of the literal.
const TextTable = NameTable
make_node(kind, name, children) = Node(kind, name isa String ? get_name_number(name) : name, children)
load_definitions(joinpath(ROOT_FOLDER, "compiler", "Parser.gl"), ["get_letter_size", "is_long_text"]; into = @__MODULE__, change = Giulia.add_condition_checks)
load_definitions(joinpath(ROOT_FOLDER, "compiler", "Query.gl"), ["find_part"]; into = @__MODULE__, change = Giulia.add_condition_checks)
load_compiler_definitions("PatternLiteral", "find_pattern_end", "read_pattern_text", "get_pattern_flags")
load_compiler_definitions("Command", "CommandReading", "read_command_words", "read_command_escape!", "read_command_letter!", "end_command_text!", "end_command_word!")

"The definitions of a text, each one with its tree and its notes, or the errors of the text. `comment` is the one of the whole text."
struct Reading
    text::String
    names::NameTable
    comment::String
    definitions::Vector{@NamedTuple{tree::Node, notes::Vector{@NamedTuple{node::Int, kind::Int, text::String}}}}
    error_lines::Vector{Int}
    error_messages::Vector{String}
end

"The lines and the messages of the errors behind the first line of an answer."
function read_errors(answer)
    errors = split.(split(answer, '\n')[2:end], ' '; limit = 2)
    return parse.(Int, first.(errors)), String.(last.(errors))
end

"The trees of the definitions of a text, or `nothing` for a text with errors, from an answer to the question `trees`."
function read_trees(answer)
    input = IOBuffer(answer)
    read(input, Char) == 'e' && return nothing
    trees = Node[]
    while !eof(input)
        push!(trees, read_node(input))
    end
    return trees
end

function read_definitions(text, names)
    answer = only(ask_compiler("trees", [text]))
    trees = read_trees(answer)
    trees === nothing && return Reading(text, NAMES, "", [], read_errors(answer)...)
    comment, notes... = ask_compiler("notes", [text])
    definitions = [(; tree, notes = @NamedTuple{node::Int, kind::Int, text::String}[]) for tree in trees]
    for note in notes
        definition, node, kind, note_text = split(note, ' '; limit = 4)
        push!(definitions[parse(Int, definition)].notes, (; node = parse(Int, node), kind = parse(Int, kind), text = String(note_text)))
    end
    return Reading(text, NAMES, comment, definitions, Int[], String[])
end

print_definitions(reading) = only(ask_compiler("prints", [reading.text]))

# The questions about the program that is open in the process of the compiler. A name of the program is its text here.
get_number!(names, text) = text
is_subtype(program, type, other) = only(ask_compiler("subtypes", ["$(ncodeunits(type)) $type$other"])) == "true"

"Whether a value of a type can have different types."
is_open_type(program, type) = first(ask_compiler("types", [type])) == "open"

"The types of the parts of a value of an exact type."
ask_layout(program, type) = (; field_types = ask_compiler("types", [type])[2:end])

"The bytes that the steps of a method make, and the first step whose bytes the compiler does not know, or 0. `text` is the answer about its local facts."
function read_local_facts(program, text)
    made_bytes, unknown_make = parse.(Int, split(only(ask_compiler("local bytes", [text])), ' '))
    return (; made_bytes, unknown_make)
end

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
