# Compares the types that take a number as a part, such as `P1{2,Int}` with a field `parts::NTuple{N,T}`, with stock Julia: random structs, their values, their prints, and the calls of
# methods that name such types. The compiler knows the type of a value, or only the run knows it.

load_helpers("CallComparison", "LanguageRun")

using Random: Xoshiro, shuffle

"A struct of a random program. `N` and `M` are counts of parts, `T` is a type, and `K` is a number, a `Bool` or a type."
struct NumberStruct
    name::String
    parameters::Vector{String}
    field_types::Vector{String}
end

const NUMBER_PARAMETER_LISTS = [["N"], ["N", "T"], ["N", "T"], ["N", "T"], ["T", "N"], ["K"], ["K"], ["K", "T"], ["K", "N", "T"], ["N", "M"], ["N", "M", "T"]]
const COUNT_FIELDS = ["NTuple{N,Int}", "NTuple{N,Int}", "Vector{NTuple{N,Int}}", "Union{Nothing,NTuple{N,Int}}", "Tuple{Int,NTuple{N,Int}}", "Tuple{String,Vararg{Int,N}}"]
const COUNT_TYPE_FIELDS = ["NTuple{N,T}", "NTuple{N,T}", "NTuple{N,T}", "Vector{NTuple{N,T}}", "NTuple{N,Vector{T}}", "Tuple{T,NTuple{N,T}}", "Tuple{T,Vararg{T,N}}"]
const NUMBER_ABSTRACTS = "abstract type Shape{N,T} end\nabstract type Kind{K} end\n"

has_word(text, word) = contains(text, Regex("\\b$word\\b"))
put_words(text, values) = replace(text, r"\b[NMTK]\b" => word -> get(values, word, word))
write_number_type(owner, values) = "$(owner.name){$(join((values[parameter] for parameter in owner.parameters), ","))}"

"A random struct and its definition."
function make_number_struct(random, name)
    parameters = rand(random, NUMBER_PARAMETER_LISTS)
    fields = String[]
    for parameter in parameters
        # A type parameter in no field has no type from the values, so each call names it.
        rand(random, 1:8) == 1 && continue
        if parameter in ("N", "M")
            pool = "T" in parameters && rand(random, 1:4) > 1 ? COUNT_TYPE_FIELDS : COUNT_FIELDS
            push!(fields, replace(rand(random, pool), r"\bN\b" => parameter))
        elseif parameter == "T" && (!any(field -> has_word(field, "T"), fields) || rand(random, Bool))
            push!(fields, rand(random, ["T", "Vector{T}"]))
        end
    end
    (isempty(fields) || rand(random, 1:3) == 1) && push!(fields, rand(random, ["Int", "String"]))
    supertypes = ["", "", "", " <: Kind{$(rand(random, [parameters; "3"; "true"; "Int"]))}"]
    "T" in parameters && "N" in parameters && append!(supertypes, [" <: Shape{N,T}", " <: Shape{N,T}", " <: Shape{2,T}", " <: Shape{N,Int}"])
    mutable = rand(random, 1:4) == 1 ? "mutable " : ""
    text = string(mutable, "struct $name{$(join(parameters, ","))}", rand(random, supertypes), "\n", join("    x$place::$type\n" for (place, type) in enumerate(fields)), "end\n")
    return NumberStruct(name, parameters, fields), text
end

"The number, the `Bool` or the type of each type parameter of a struct for one of its types."
function choose_number_parts(random, owner)
    choose(parameter) = parameter == "T" ? rand(random, ["Int", "Int", "String", "Float64", "Bool", "Any"]) :
                        parameter == "K" ? rand(random, ["0", "3", "3", "-1", "true", "false", "Int", "String"]) : string(rand(random, [0, 1, 2, 2, 3, 4]))
    return Dict(parameter => choose(parameter) for parameter in owner.parameters)
end

"The text of a random value of a type without type parameters."
function make_part_value(random, type)
    make_all(types) = "($(join((string(make_part_value(random, part), ",") for part in types), " ")))"
    type isa Symbol && return type === :Int ? string(rand(random, -3:9)) : type === :String ? rand(random, ["\"a\"", "\"\""]) : type === :Float64 ? rand(random, ["1.5", "-0.0"]) :
                              type === :Bool ? rand(random, ["true", "false"]) : make_part_value(random, rand(random, [:Int, :String, :Float64, :Bool]))
    family, parts = type.args[1], type.args[2:end]
    family === :Vector && return "$(type.args[2])[$(join((make_part_value(random, parts[1]) for _ in 1:rand(random, 0:2)), ", "))]"
    family === :Union && return rand(random, 1:3) == 1 ? "nothing" : make_part_value(random, parts[2])
    family === :NTuple && return parts[1] == 0 ? "()" : make_all(fill(parts[2], parts[1]))
    types = []
    for part in parts
        is_repeated = part isa Expr && part.args[1] === :Vararg
        is_repeated ? append!(types, fill(part.args[2], part.args[3])) : push!(types, part)
    end
    return make_all(types)
end

"A call that makes a value of a struct. Few of them have the values of another type, and about half of the calls give the types only by the values."
function make_number_value(random, owner, values = choose_number_parts(random, owner))
    given = rand(random, 1:12) == 1 ? choose_number_parts(random, owner) : values
    arguments = [make_part_value(random, Meta.parse(put_words(type, given))) for type in owner.field_types]
    is_open = all(parameter -> any(field -> has_word(field, parameter), owner.field_types), owner.parameters)
    return "$(is_open && rand(random, Bool) ? owner.name : write_number_type(owner, values))($(join(arguments, ", ")))"
end

"The type of an argument that takes values of a struct, with its type parameters as names. Another argument can have the same names."
function make_number_pattern(random, owner)
    choice = rand(random, 1:16)
    choice == 1 && return "Any"
    choice == 2 && return owner.name
    choice == 3 && return rand(random, ["Kind{K}", "Kind{3}", "Kind", "Shape{N,T}", "Shape{2}", "Shape{N,Int}", "Shape{<:Any,T}"])
    exact = choose_number_parts(random, owner)
    parts = [rand(random, 1:3) > 1 ? parameter : parameter == "T" ? rand(random, ["<:Real", "Int", "String", "<:Any"]) : rand(random, [exact[parameter], "<:Any"]) for parameter in owner.parameters]
    choice == 4 && pop!(parts)
    type = isempty(parts) ? owner.name : "$(owner.name){$(join(parts, ","))}"
    return choice == 5 ? "Vector{$type}" : choice == 6 ? "Vector{<:$type}" : choice == 7 ? "Union{Nothing,$type}" : type
end

const TUPLE_PATTERNS = ["NTuple{N,T}", "NTuple{N,T}", "NTuple{N,Int}", "NTuple{2,T}", "NTuple{M,Int}", "Tuple{Int,Vararg{Int,N}}", "Tuple{Vararg{Int}}", "Tuple", "Any"]
const TUPLE_VALUES = ["()", "(1,)", "(1, 2)", "(1, 2)", "(3, 4, 5)", "(\"a\", \"b\")", "(1, \"a\")", "(1.5, 2.5)"]
const VAL_PATTERNS = ["Val{N}", "Val{N}", "Val{K}", "Val{2}", "Val", "Any"]
const TUPLE_READS = r"NTuple\{|Vararg\{T|Tuple\{"

"The statement `return` of a method. `types` are those of its arguments, and `names` its type parameters."
function make_number_body(random, place, types, names)
    # The call can leave the `T` of `NTuple{N,T}` or of a union without a type, and then no place uses it.
    shown = filter(name -> name in ("N", "M") && !any(startswith("Union"), types) || any(type -> has_word(type, name) && !contains(type, TUPLE_READS) && !startswith(type, "Union"), types), names)
    # The function `string` takes no type that only the run knows, and a function of the program does.
    parts = ["\"$place\""; [name in ("N", "M") ? name : "show_part($name)" for name in shown]]
    exact = filter(type -> all(name -> !has_word(type, name) || name in shown, names) && !contains(type, "<:") && contains(type, "{") && !startswith(type, "Val"), types)
    if !isempty(exact)
        type = rand(random, exact)
        value = "a$(findfirst(==(type), types))"
        push!(parts, rand(random, ["$value isa $type", "typeof($value) === $type", "typeof($type[$value])", type]))
    end
    number = filter(name -> name in ("N", "M"), shown)
    isempty(number) || push!(parts, rand(random, ["$(number[1]) + 1", "$(number[1]) == 2", "Val{$(number[1])}()"]))
    # A `K` can be a number, a `Bool` or a type.
    "K" in shown && push!(parts, rand(random, ["K === 3", "K == 3", "K isa Int", "K === Int", "K isa Type", "K isa Type && isconcretetype(K)", "K isa Type && nameof(K) === :Int64", "(K, 1)"]))
    return "string($(join(parts, ", \" \", ")))"
end

"""
The random structs and calls that give another result than in stock Julia, and the counts: `structs`, `calls`, the calls that the compiler refuses as Julia does, those of the known limits of
the language, and those without a winner. `count` is the number of the structs, and each one has about 12 values and calls.
"""
function compare_number_parameters(random, count)
    program_module = Module()
    definitions = NUMBER_ABSTRACTS
    owners = map(1:count) do index
        owner, text = make_number_struct(random, "P$index")
        definitions *= text
        return owner
    end
    Core.eval(program_module, Meta.parseall(definitions))
    definitions *= "function hide(value::Any)::Any\n    return value\nend\nfunction show_part(value::Any)\n    return string(value)\nend\n"
    expressions = String[]
    for (number, owner) in enumerate(owners)
        name = "f$number"
        others = rand(random, ["none", "none", "none", "same", "tuple", "val"])
        make_types() = (types = [make_number_pattern(random, owner)]; others == "none" || push!(types, others == "same" ? make_number_pattern(random, owner) :
                                                                                               rand(random, others == "tuple" ? TUPLE_PATTERNS : VAL_PATTERNS)); types)
        lists = unique([make_types() for _ in 1:rand(random, 1:4)])
        names = [filter(parameter -> any(type -> has_word(type, parameter), types), ["N", "M", "T", "K"]) for types in lists]
        heads = [string(name, "(", join(("a$place::$type" for (place, type) in enumerate(types)), ", "), ")", isempty(found) ? "" : " where {$(join(found, ","))}") for (types, found) in zip(lists, names)]
        foreach(head -> Core.eval(program_module, Meta.parse("$head = 1")), heads)
        # Two texts of one method, such as `f(a1::P1)` and `f(a1::P1{N}) where {N}`, are no test of the selection.
        length(methods(Core.eval(program_module, Symbol(name)))) == length(heads) || resize!(heads, 1)
        for (place, head) in enumerate(heads)
            definitions *= "function $head\n    return $(make_number_body(random, place, lists[place], names[place]))\nend\n"
        end
        for _ in 1:4
            value = make_number_value(random, owner)
            push!(expressions, "repr($(rand(random, Bool) ? value : "hide($value)"))", "string(typeof($value))")
        end
        for _ in 1:8
            values = choose_number_parts(random, owner)
            value = make_number_value(random, owner, values)
            rand(random, 1:8) == 1 && (value = "[$value]")
            arguments = [rand(random, Bool) ? value : "hide($value)"]
            count_text = get(values, "N", "2")
            others == "same" && push!(arguments, make_number_value(random, owner, rand(random, Bool) ? values : choose_number_parts(random, owner)))
            others == "tuple" && push!(arguments, rand(random, TUPLE_VALUES))
            others == "val" && push!(arguments, "Val($(rand(random, [count_text, count_text, "2", "true", ":a"])))")
            push!(expressions, "$name($(join(arguments, ", ")))")
        end
    end
    return compare_number_calls(definitions, expressions)
end

"The refusals of the compiler that stand for a rule of the language, and not for a difference: a part of a later step, or a call without a winner by the types."
const KNOWN_NUMBER_LIMITS = ("is not in the language yet", "only the run knows whether ", "none of them accepts fewer types")
# The language changes no tuple and no array into one of another type, as Julia does for `Point{2,Float64}((1, 2))`.
is_changed_list(message) = contains(message, r"^field \w+ needs .*(Tuple|Vector)\{.*, the value gives (Tuple|Vector)\b")
const SURE_NUMBER_ERRORS = ("there is no ", " no type, so write the type in braces behind ", " has no value: ", "the value gives ")

function compare_number_calls(definitions, expressions)
    runs = ["""
        function run_$index(text::String)
            try
                return $expression
            catch exception
                if exception isa MethodError
                    return "no method"
                end
                return "another"
            end
        end
        """ for (index, expression) in enumerate(expressions)]
    refused = Dict(slot => message for (slot, _, message) in find_errors(ask_about(string(definitions, runs...))))
    counts = Dict(name => 0 for name in ("structs", "calls", "refused", "limits", "stopped"))
    counts["structs"] = count("struct ", definitions)
    differences = String[]
    program_module = define_in_julia(string(definitions, runs...); is_interpreted = true)
    for (slot, message) in refused
        startswith(slot, "run_") || push!(differences, "$slot: the compiler refuses the definition: $message")
    end
    kept = Int[]
    for index in eachindex(runs)
        message = get(refused, "run_$index(String)", "")
        if message == ""
            push!(kept, index)
        elseif any(part -> contains(message, part), KNOWN_NUMBER_LIMITS) || is_changed_list(message)
            counts["limits"] += 1
        else
            _, expected, _ = run_in_julia(program_module, "run_$index", "")
            is_known = any(part -> contains(message, part), SURE_NUMBER_ERRORS)
            is_known && expected in ("no method", "another") || push!(differences, "$(expressions[index]): Julia gives $expected, and the compiler $message")
            counts["refused"] += 1
        end
    end
    counts["calls"] = length(kept)
    isempty(differences) || return differences, counts
    text = string(definitions, runs[kept]...)
    for ((name, _), (_, expected, _), result) in find_differences(text, ["run_$index" => "" for index in kept]; is_interpreted = true)
        is_limit = contains(result.text, "is not in the language yet") || endswith(result.text, "Julia can prefer one of them, and the language does not know which one")
        if is_limit
            counts["stopped"] += 1
        else
            push!(differences, "$(expressions[parse(Int, chopprefix(name, "run_"))]): Julia gives $expected, and the run $(result.text)")
        end
    end
    return differences, counts
end
