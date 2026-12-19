# Runs a program of the language in stock Julia, so that a test can compare the two.

load_helpers("StockJulia")

"""
Define a program in a new module of Julia. A definition comes after the structs that its types name. To interpret saves the time of
the compiler. Each function calls `start_call` with its slot when it starts.
"""
function load_in_julia(program; is_interpreted = false, start_call = nothing)
    julia_module = add_language_functions!(Module(:Program))
    is_interpreted && Core.eval(julia_module, :(Base.Experimental.@compiler_options compile = min optimize = 0 infer = false))
    loaded = Set{String}()
    function load(definition)
        get_slot(definition) in loaded && return
        push!(loaded, get_slot(definition))
        for type in find_types(definition)
            struct_definition = get(program.definitions, get_innermost_type(type), nothing)
            struct_definition === nothing || load(struct_definition)
        end
        expression = add_condition_checks(Meta.parseall(definition.text))
        if start_call !== nothing && definition isa FunctionDefinition
            body = only(filter(part -> Meta.isexpr(part, :function), expression.args)).args[2]
            pushfirst!(body.args, Expr(:call, start_call, get_slot(definition)))
        end
        Core.eval(julia_module, expression)
    end
    foreach(load, values(program.definitions))
    return julia_module
end

"The types that the head of a definition names."
find_types(definition::StructDefinition) = [field.type for field in definition.fields]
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
The text of a program in an order that Julia can run: the constants are first, a struct comes after those that it holds, the functions
come after the structs, and the tests are last.
"""
function write_julia_program(program::Giulia.Program)
    definitions = [program.definitions[slot] for slot in sort!(collect(keys(program.definitions)))]
    structs = StructDefinition[]
    foreach(definition -> definition isa StructDefinition && add_struct!(structs, program, definition), definitions)
    functions = filter(definition -> definition isa FunctionDefinition, definitions)
    constants = filter(definition -> definition isa Giulia.ConstantDefinition, definitions)
    parts = [constants; structs; filter(!Giulia.is_test, functions); filter(Giulia.is_test, functions)]
    return join((definition.text * "\n" for definition in parts), '\n')
end

function add_struct!(structs::Vector{StructDefinition}, program::Giulia.Program, definition::StructDefinition, visited::Set{String} = Set{String}())
    (definition in structs || definition.name in visited) && return
    push!(visited, definition.name)
    for field in definition.fields
        held = get(program.definitions, get_innermost_type(field.type), nothing)
        held === nothing || add_struct!(structs, program, held, visited)
    end
    push!(structs, definition)
end

"The type of the elements of an array, also of an array of arrays. Each other type stays."
get_innermost_type(type::String) = startswith(type, "Vector{") ? get_innermost_type(type[8:end-1]) : type
