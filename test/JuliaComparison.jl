# Runs a program of the language in stock Julia, so that a test can compare the two.

load_helpers("StockJulia")

"""
Define a program in a new module of Julia. A definition comes after the types that it names. Julia can not define a field whose type comes later, as in two
structs that name each other, or whose type has no definition, so such a field takes each value. To interpret saves the time of the compiler. Each function
calls `start_call` with its slot when it starts. Without `converts_fields`, a default constructor takes only values of the types of the fields, as in the
language.
"""
function load_in_julia(program; is_interpreted = false, start_call = nothing, converts_fields = true)
    julia_module = add_language_functions!(Module(:Program))
    is_interpreted && Core.eval(julia_module, :(Base.Experimental.@compiler_options compile = min optimize = 0 infer = false))
    loaded = Set{String}()
    has_type(type, definition) = all(name -> name == definition.name || Base.invokelatest(isdefined, julia_module, Symbol(name)), find_type_names(type))
    function load(definition)
        get_slot(definition) in loaded && return
        push!(loaded, get_slot(definition))
        for type in find_types(definition), name in find_type_names(type)
            type_definition = get(program.definitions, name, nothing)
            type_definition === nothing || load(type_definition)
        end
        expression = add_condition_checks(Meta.parseall(definition.text))
        if start_call !== nothing && definition isa FunctionDefinition
            body = only(filter(part -> Meta.isexpr(part, :function), expression.args)).args[2]
            pushfirst!(body.args, Expr(:call, start_call, get_slot(definition)))
        end
        is_type_definition(definition) && hide_types!(type -> !has_type(type, definition), expression, definition)
        definition isa StructDefinition && !converts_fields && add_exact_constructor!(expression)
        Core.eval(julia_module, expression)
    end
    foreach(load, values(program.definitions))
    return julia_module
end

"Take the types that `is_hidden` names out of the expression of a type: a field has the type `Any` then, and so has the supertype."
function hide_types!(is_hidden, expression, definition)
    part = only(filter(part -> Meta.isexpr(part, (:struct, :abstract)), expression.args))
    head = definition isa StructDefinition ? 2 : 1
    is_hidden(definition.supertype) && (part.args[head] = part.args[head].args[1])
    definition isa StructDefinition || return
    hidden = [Symbol(field.name) for field in definition.fields if is_hidden(field.type)]
    foreach(field -> Meta.isexpr(field, :(::)) && field.args[1] in hidden && (field.args[2] = :Any), part.args[3].args)
end

"""
Give a struct a constructor that takes only values of the types of its fields. Julia then makes no default constructor, which converts a value, such as a `Bool`
for a field `Int`.
"""
function add_exact_constructor!(expression)
    part = only(filter(part -> Meta.isexpr(part, :struct), expression.args))
    head, body = part.args[2], part.args[3]
    any(member -> Meta.isexpr(member, (:function, :(=))), body.args) && return
    fields = filter(member -> member isa Symbol || Meta.isexpr(member, :(::)), body.args)
    names = [field isa Symbol ? field : field.args[1] for field in fields]
    push!(body.args, Expr(:function, Expr(:call, Meta.isexpr(head, :<:) ? head.args[1] : head, fields...), Expr(:block, Expr(:call, :new, names...))))
end

"The types that the head of a definition names."
find_types(definition::StructDefinition) = [definition.supertype; [field.type for field in definition.fields]]
find_types(definition::Giulia.AbstractTypeDefinition) = [definition.supertype]
find_types(definition::FunctionDefinition) = [[argument.type for argument in definition.arguments]; something(definition.result_type, String[])]
find_types(::Giulia.Definition) = String[]

"The name of a type of Julia in the language."
describe_type(type) = type === Int ? "Int" : type <: Vector ? "Vector{$(describe_type(eltype(type)))}" : type === Ptr{UInt8} ? "Ptr{UInt8}" : string(nameof(type))

"The result type that the checker finds for each function of a program, by slot."
find_result_types(program) =
    Dict(slot => check.result_type for (slot, check) in check_program(program) if check isa FunctionCheck)

"The result type that Julia finds for each function of a program, by slot. A function that never ends has none."
function find_julia_result_types(program)
    julia_module = load_in_julia(program)
    find_type(name) = Core.eval(julia_module, Meta.parse(name))
    return Base.invokelatest() do
        Dict(slot => begin
                 argument_types = Tuple{(find_type(argument.type) for argument in definition.arguments)...}
                 type = only(Base.return_types(getglobal(julia_module, Symbol(definition.name)), argument_types))
                 type === Union{} ? "no result" : describe_type(type)
             end for (slot, definition) in program.definitions if definition isa FunctionDefinition)
    end
end

"""
The text of a program in an order that Julia can run: the constants are first, a type comes after its supertype and after the types of its
fields, the scoped values, which can name a type, and the functions come after the types, and the tests are last.
"""
function write_julia_program(program::Giulia.Program)
    definitions = [program.definitions[slot] for slot in sort!(collect(keys(program.definitions)))]
    types = Giulia.Definition[]
    foreach(definition -> is_type_definition(definition) && add_type!(types, program, definition), definitions)
    functions = filter(definition -> definition isa FunctionDefinition, definitions)
    constants = filter(definition -> definition isa Giulia.ConstantDefinition, definitions)
    is_scoped(definition) = contains(definition.text, "= ScopedValue")
    parts = [filter(!is_scoped, constants); types; filter(is_scoped, constants); filter(!Giulia.is_test, functions); filter(Giulia.is_test, functions)]
    return join((definition.text * "\n" for definition in parts), '\n')
end

is_type_definition(definition) = definition isa Union{StructDefinition,Giulia.AbstractTypeDefinition}

function add_type!(types::Vector{Giulia.Definition}, program::Giulia.Program, definition, visited::Set{String} = Set{String}())
    (definition in types || definition.name in visited) && return
    push!(visited, definition.name)
    for type in find_types(definition), name in find_type_names(type)
        held = get(program.definitions, name, nothing)
        held !== nothing && is_type_definition(held) && add_type!(types, program, held, visited)
    end
    push!(types, definition)
end

"The names in the text of a type, such as `Nothing` and `Label` in `Union{Nothing,Label}`."
find_type_names(type::String) = [part.match for part in eachmatch(r"\w+", type)]
