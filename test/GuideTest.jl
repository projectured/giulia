# The section "The language" of the guide for an agent says which forms of Julia are missing. Each such sentence stands in a table here, with a program that uses the form and one that uses the form
# which the guide names in its place. A form that works makes its row fail, and then the guide must lose the sentence. A new sentence without a row fails too.

load_helpers("LanguageRun", "LanguageText")

const GUIDE_FOLDER = dirname(@__DIR__)
const GUIDE_SECTION = replace(match(r"^## The language$(.*?)(?=^## |\z)"ms, read(joinpath(GUIDE_FOLDER, "documentation", "guide", "agent-guide.md"), String))[1], r"\s+" => " ")
const GUIDE_LIBRARY = join(map(read_library_group, filter(endswith(".gl"), readdir(joinpath(GUIDE_FOLDER, "library", "library")))), "\n")

# The code of a row is the body of a function with these arguments, or a definition when it starts in this way. `NUMBER` makes a name of a row its own.
const GUIDE_ARGUMENTS = "items::Vector{Int}, text::String, flag::Bool, count::Int"
is_definition(code) = startswith(code, r"function |struct |const |module |using |\"")
write_guide_function(code, number) = replace(is_definition(code) ? code : "function use_NUMBER($GUIDE_ARGUMENTS)\n$(replace(code, r"^"m => "    "))\nend", "NUMBER" => number) * "\n"

# The sentence of the guide, the code with the missing form, and the code that the guide names in its place.
const MISSING_FORMS = [
    ("`if` has no value", ["size = if flag\n    1\nelse\n    2\nend\nreturn size"], "size = 1\nif flag\n    size = 2\nend\nreturn size"),
    ("there is no `a ? b : c`", ["return flag ? 1 : 2"], "if flag\n    return 1\nend\nreturn 2"),
    ("there is no `a = b = 1`", ["first = other = 1\nreturn first + other"], "first = 1\nother = 1\nreturn first + other"),
    ("it cannot contain `\$name`", ["\"The size of \$name.\"\nfunction use_NUMBER()\n    return 1\nend"], "\"The size of a name.\"\nfunction use_NUMBER()\n    return 1\nend"),
    ("Write `UInt8(x & 255)` instead of `x % UInt8`", ["return count % UInt8"], "return UInt8(count & 255)"),
    ("You cannot pass a type as the function in such a call", ["return foldr(Pair, items)"], "return foldr((step, rest) -> Pair(step, rest), items)"),
    ("All pairs in `Dict(\"a\" => 1, \"b\" => 2)` must have the same type", ["return Dict(\"a\" => 1, \"b\" => :c)"], "return Dict{String,Any}(\"a\" => 1, \"b\" => :c)"),
    ("There is no `Dict(k => v for …)`", ["return Dict(item => 1 for item in items)"], "table = Dict{Int,Int}()\nfor item in items\n    table[item] = 1\nend\nreturn table"),
    ("A function that calls itself needs an explicit result type", ["function use_NUMBER(x::Int)\n    return use_NUMBER(x)\nend"], "function use_NUMBER(x::Int)::Int\n    return use_NUMBER(x)\nend"),
    ("`push!(NAMES, \"a\")` is an error if `NAMES` is a constant", ["const NAMES_NUMBER = String[]\nfunction use_NUMBER()\n    push!(NAMES_NUMBER, \"a\")\nend"],
     "const NAMES_NUMBER = String[]\nfunction use_NUMBER()\n    push!(copy(NAMES_NUMBER), \"a\")\nend"),
    ("Keep the brackets", ["return sum(size * 2 for size in items)"], "return sum([size * 2 for size in items if size > 1])::Int + length(Any[size for size in items])"),
    ("There are no broadcasts, no matrices and no modules, and no `using`", ["return items .+ 1", "return [1 2; 3 4]", "module Tools\nend", "using Random"], "return [item + 1 for item in items]"),
    ("There is no `map` for arrays", ["return map(item -> item + 1, items)"], "return items"),
    ("but no `base`", ["return parse(Int, text; base = 16)", "return tryparse(Int, text; base = 16)"], "return parse(Int, text)"),
    ("must be a statement of its own", ["result = println(count)\nreturn result"], "println(count)\nprintln(stderr, text)"),
    ("only `parse` and `tryparse` need `String(part)`", ["return parse(Int, strip(text))", "return tryparse(Int, strip(text))"], "return parse(Int, String(strip(text)) * text * '1') + length(text * strip(text))"),
    ("there is no `r\"…\"` yet", ["return match(r\"[a-z]+\", text)"], "return match(Regex(\"[a-z]+\"), text)"),
    ("There is no `cd`", ["cd(text)"], "return readdir(text)"),
    ("There is no `Channel{Int}(8)`, `@lock`, `@sync` or `@spawn`",
     ["return Channel{Int}(8)", "owned = ReentrantLock()\n@lock owned println(text)", "@sync println(text)", "return @spawn println(text)"],
     "owned = ReentrantLock()\nlock(owned) do\n    println(text)\nend\nreturn Channel(8)"),
]

"The definitions of a text that the reader takes, or `nothing` when it refuses the text."
function read_guide_code(code)
    try
        reading = Giulia.Compiler.read_definitions(code, Giulia.Compiler.make_program().names)
        return isempty(reading.error_lines) ? code : nothing
    catch exception
        exception isa ErrorException || rethrow()
        return nothing
    end
end

"""
The warnings of the functions `use_1`, `use_2` and so on, in the form of `find_errors`. A form that ends the run gives a warning at the edit and no error. The warning
is in the answer about the code that the call needs, such as `foldr(Any, Any) where {…}`, so the search goes through each code that the compiler makes.
"""
function find_guide_warnings(program)
    warnings = Tuple{String,Int,String}[]
    for slot in filter(startswith("use_"), get_slots(program))
        slots = [slot]
        for called in slots
            text = get_answer(program, Compiler.ASK_FUNCTION, called)
            text == "" && continue
            answer = Compiler.read_function_answer(program, text)
            append!(warnings, [(slot, 0, message) for message in answer.warning_messages])
            append!(slots, filter(name -> Giulia.is_made_slot(name) && contains(name, '(') && !(name in slots), unique(program.names.texts[answer.called_slots])))
        end
    end
    return warnings
end

@testset "the guide for an agent names no form as missing that works" begin
    rest = GUIDE_SECTION
    for (sentence, _, _) in MISSING_FORMS
        @test (sentence, contains(GUIDE_SECTION, sentence)) == (sentence, true)
        rest = replace(rest, sentence => "")
    end
    # Each other sentence of this kind needs a row.
    @test [found.match for found in eachmatch(r"([Tt]here (is|are) no |\bno `).{0,60}", rest)] == []

    # One program has the library and all codes that the reader takes, because the check of the library costs more than all rows.
    numbers = Dict{Int,Tuple{String,String,Bool}}()
    texts = [GUIDE_LIBRARY]
    refused = Set{Int}()
    for (sentence, missing_codes, right_code) in MISSING_FORMS, (code, is_right) in [missing_codes .=> false; right_code => true]
        number = length(numbers) + 1
        numbers[number] = (sentence, code, is_right)
        text = read_guide_code(write_guide_function(code, number))
        text === nothing ? push!(refused, number) : push!(texts, text)
    end
    program = ask_about(join(texts, "\n"))
    errors = [find_errors(program); find_guide_warnings(program)]
    for (slot, _, message) in errors
        found = match(r"\buse_(\d+)\(", slot)
        found === nothing ? (@test (slot, message) == ("", "")) : push!(refused, parse(Int, found[1]))
    end
    haskey(ENV, "LOOK") && write(ENV["LOOK"], join(("$slot\t$line\t$message\n" for (slot, line, message) in errors)), join(("$number\t$(number in refused)\t$(numbers[number])\n" for number in 1:length(numbers))))
    works = [(sentence, code) for (number, (sentence, code, is_right)) in sort!(collect(numbers)) if !is_right && !(number in refused)]
    @test works == []
    fails = [(sentence, code) for (number, (sentence, code, is_right)) in sort!(collect(numbers)) if is_right && number in refused]
    @test fails == []
end
