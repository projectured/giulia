# Runs a program of the language in stock Julia, so that a test can compare the two.

"""
Define a program in a new module of Julia. A struct comes after the structs that it holds. To interpret saves the time of
the compiler. Each function calls `start_call` with its slot when it starts.
"""
function load_in_julia(program; is_interpreted = false, start_call = nothing)
    julia_module = Module(:Program)
    is_interpreted && Core.eval(julia_module, :(Base.Experimental.@compiler_options compile = min optimize = 0 infer = false))
    loaded = Set{String}()
    function load(definition)
        get_slot(definition) in loaded && return
        push!(loaded, get_slot(definition))
        fields = definition isa StructDefinition ? definition.fields : definition.arguments
        foreach(field -> haskey(program.definitions, field.type) && load(program.definitions[field.type]), fields)
        if definition isa FunctionDefinition && definition.result_type !== nothing && haskey(program.definitions, definition.result_type)
            load(program.definitions[definition.result_type])
        end
        expression = Meta.parseall(definition.text)
        if start_call !== nothing && definition isa FunctionDefinition
            body = only(filter(part -> Meta.isexpr(part, :function), expression.args)).args[2]
            pushfirst!(body.args, Expr(:call, start_call, get_slot(definition)))
        end
        Core.eval(julia_module, expression)
    end
    foreach(load, values(program.definitions))
    return julia_module
end

"The result type that Julia finds for each function of a program, by slot. A function that never ends has none."
function find_julia_result_types(program)
    julia_module = load_in_julia(program)
    find_type(name) = name == "Int" ? Int : name == "Bool" ? Bool : getglobal(julia_module, Symbol(name))
    return Base.invokelatest() do
        Dict(slot => begin
                 argument_types = Tuple{(find_type(argument.type) for argument in definition.arguments)...}
                 type = only(Base.return_types(getglobal(julia_module, Symbol(definition.name)), argument_types))
                 type === Union{} ? "no result" : type === Int ? "Int" : string(nameof(type))
             end for (slot, definition) in program.definitions if definition isa FunctionDefinition)
    end
end
