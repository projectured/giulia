# After an update, a dictionary can have its entries in the wrong places, because the number of a key changed or because two keys are equal now. Which answer of the
# compiler says so? The probe makes a program with a key, its hash and its comparison, makes one edit of it, and compares the answers of the compiler
# before and after the edit. Both programs also run, so a number that changed without a changed answer shows.
#
# Run: julia --project probe/dictionary-questions.jl
#
# "in reach" are the functions and the types whose code or description the code of the hash and of the comparison needs, at any depth. The columns `hash`, `objectid` and
# `equal keys` say what a run of both programs gives for one key. A
# `?` stands where the probe gave the types other numbers, which a store never does.
using Giulia
include("../test/Setup.jl")
load_helpers("LanguageRun")

const PROGRAM = """
const SEED = 17

struct Owner
    id::Int
    level::Int
end

struct Key
    name::String
    number::Int
    color::Int
    owner::Any
end

function fold_text(text::String)
    return text
end

function mix_numbers(first::UInt64, second::UInt64)
    return first * UInt64(31) + second
end

function compute_hash(key::Key)
    return mix_numbers(objectid(fold_text(key.name)), objectid(key.number + SEED))
end

function is_equal(first::Key, second::Key)
    return fold_text(first.name) == fold_text(second.name) && first.number == second.number
end

function make_key()
    return Key("Label", 7, 3, Owner(1, 2))
end

function show_numbers(text::String)
    key = make_key()
    bytes = UInt8[]
    append_number!(bytes, compute_hash(key))
    append_number!(bytes, objectid(key))
    append_number!(bytes, UInt64(is_equal(key, Key("label", 7, 4, Owner(1, 2)))))
    append_number!(bytes, UInt64(is_equal(key, Key("Label", 8, 4, Owner(1, 2)))))
    return String(copy(bytes))
end

function append_number!(bytes::Vector{UInt8}, number::UInt64)
    for place in 0:15
        push!(bytes, UInt8(97) + UInt8((number >>> (4 * place)) & UInt64(15)))
    end
    push!(bytes, UInt8(32))
    return nothing
end
"""
const DROP_COLOR = ["    color::Int\n" => "", "\"Label\", 7, 3," => "\"Label\", 7,", "\"label\", 7, 4," => "\"label\", 7,", "\"Label\", 8, 4," => "\"Label\", 8,"]
const EDITS = [
    "the key loses a field" => DROP_COLOR,
    "the body of the hash" => ["key.number + SEED" => "key.number - SEED"],
    "a function that the hash calls" => ["first * UInt64(31)" => "first * UInt64(37)"],
    "a constant that the hash reads" => ["const SEED = 17" => "const SEED = 18"],
    "a function that only the comparison changes for" => ["first.number == second.number" => "first.number <= second.number"],
    "a struct inside of an open field of the key loses a field" => ["    level::Int\n" => "", "Owner(1, 2)" => "Owner(1)"],
    "the key can change now" => ["struct Key" => "mutable struct Key"],
    "a function that the hash does not call" => ["return Key(\"Label\"" => "SEED == 0 && return Key(\"\", 0, 0, Owner(0, 0))\n    return Key(\"Label\""],
]
apply(edits) = foldl((text, edit) -> (occursin(first(edit), text) || error("no text ", first(edit)); replace(text, edit)), edits; init = PROGRAM)

struct Answers; layout::String; hash_code::String; reach::Dict{String,String}; numbers::Vector{String}; type_numbers::Vector{Int}; end
function find_answers(text)
    program = ask_about(text); errors = find_errors(program)
    isempty(errors) || error(errors)
    read_slot(slot) = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
    reach = Dict{String,String}(); work = ["compute_hash(Key)", "is_equal(Key, Key)", "type Key"]
    while !isempty(work)
        slot = pop!(work); haskey(reach, slot) && continue
        code = read_slot(slot); reach[slot] = code.text
        append!(work, [program.names.texts[name] for name in code.slots])
    end
    compiled = compile_program(text)
    type_numbers = [compiled.slot_numbers["type $name"] for name in ("Key", "Owner")]     # a store never changes them
    result = only(run_calls(compiled, ["show_numbers" => ""]))
    result.outcome == Giulia.passed || error(result.text)
    words = split(result.text)
    return Answers(get_answer(program, Compiler.ASK_LAYOUT, "Key"), reach["compute_hash(Key)"], reach, [words[1], words[2], words[3] * words[4]], type_numbers)
end

const BEFORE = find_answers(PROGRAM)
say(is_changed) = is_changed ? "changes" : "-"
println(rpad("the edit", 58), join(rpad.(["fields of Key", "code of hash", "hash", "objectid", "equal keys"], 15)), "in reach")
for (name, edits) in EDITS
    after = find_answers(apply(edits))
    changed = sort!([slot for slot in union(keys(BEFORE.reach), keys(after.reach)) if get(BEFORE.reach, slot, "") != get(after.reach, slot, "")])
    columns = [BEFORE.layout != after.layout; BEFORE.hash_code != after.hash_code; BEFORE.numbers .!= after.numbers]
    texts = say.(columns); after.type_numbers == BEFORE.type_numbers || (texts[4] = "?")
    println(rpad(name, 58), join(rpad.(texts, 15)), isempty(changed) ? "-" : join(changed, ", "))
end
