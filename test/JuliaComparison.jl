# Runs a program of the language in stock Julia, so that a test can compare the two.

load_helpers("StockJulia")

"The names of the fields of a type without the numbers that two fields of one name have, or no name for a type without values."
list_bare_names(type) = isconcretetype(type) ? [rstrip(in('₀':'₉'), string(name)) for name in fieldnames(type)] : String[]

"""
The functions that ask for the names of the fields, as the language has them. A new name or a merge can give a struct two fields of one name, which no struct of Julia has.
The name says nothing then, so the run ends.
"""
function add_name_functions!(julia_module)
    check_name(type, name) = count(==(string(name)), list_bare_names(type)) > 1 ? throw(FieldError(type, name)) : nothing
    list_names(type) = (allunique(list_bare_names(type)) || throw(FieldError(type, :fields)); fieldnames(type))
    Core.eval(julia_module, :(const fieldnames = $list_names))
    Core.eval(julia_module, :(const hasfield = $((type, name) -> (check_name(type, name); hasfield(type, name)))))
    Core.eval(julia_module, :(const isdefined = $((value, name) -> (check_name(typeof(value), name); isdefined(value, name)))))
end

"""
Define a program in a new module of Julia. A definition comes after the types that it names, and a constructor after its struct, because Julia drops the
methods of a function when a struct takes its name. Julia can not define a field whose type comes later, as in two structs that name each other, or whose type
has no definition, so such a field takes each value. To interpret saves the time of the compiler. Each function calls `start_call` with its slot when it starts.
`get_shown_name` gives the name of a struct that a text of the program shows. A field that a `new` can leave empty follows the rule of the language, by `keep_empty_fields!`.
"""
function load_in_julia(program; is_interpreted = false, start_call = nothing, get_shown_name = identity)
    julia_module = add_language_functions!(Module(:Program))
    add_name_functions!(julia_module)
    is_interpreted && Core.eval(julia_module, :(Base.Experimental.@compiler_options compile = min optimize = 0 infer = false))
    loaded = Set{String}()
    has_type(type, definition) = all(name -> name == definition.name || Base.invokelatest(isdefined, julia_module, Symbol(name)), find_type_names(type))
    function read_expression(definition)
        expression = add_condition_checks(Meta.parseall(definition.text))
        if start_call !== nothing && definition isa FunctionDefinition
            body = only(filter(part -> Meta.isexpr(part, :function), expression.args)).args[2]
            pushfirst!(body.args, Expr(:call, start_call, get_slot(definition)))
        end
        return expression
    end
    function load(definition)
        is_inner_method(definition) && return load(program.definitions[get_struct_name(definition)])
        get_slot(definition) in loaded && return
        push!(loaded, get_slot(definition))
        methods = definition isa StructDefinition ? filter(other -> is_inner_method(other) && get_struct_name(other) == definition.name, collect(values(program.definitions))) : []
        type_names = [name for part in [definition; methods] for type in find_types(part) for name in find_type_names(type)]
        for name in [definition.name; type_names]
            type_definition = get(program.definitions, name, nothing)
            type_definition === nothing || load(type_definition)
        end
        expression = read_expression(definition)
        is_type_definition(definition) && hide_types!(type -> !has_type(type, definition), expression, definition)
        for method in methods
            block = only(filter(part -> Meta.isexpr(part, :struct), expression.args)).args[3]
            append!(block.args, map(remove_struct_name, filter(part -> Meta.isexpr(part, (:function, :(=))), read_expression(method).args)))
        end
        isempty(methods) || keep_empty_fields!(type -> has_type(type, definition) && !(definition.name in find_type_names(type)), julia_module, expression, definition, methods)
        Core.eval(julia_module, expression)
    end
    foreach(load, values(program.definitions))
    can_print_structs(program) && define_named_prints(julia_module, get_shown_name)
    return julia_module
end

"Whether a function is a method of a struct that calls `new`. Julia takes it only inside of the struct."
is_inner_method(definition) = definition isa FunctionDefinition && occursin(r"\bnew[({]", definition.text)

"The head `Raw.reset_size` of a method inside of the struct `Raw` that has the name of another function."
const INNER_HEAD = r"^(function )?([\w!]+)\.(?=[\w!]+\()"m

"The struct that an inner method makes: the one before its name, or the one with its name."
function get_struct_name(definition)
    head = match(INNER_HEAD, definition.text)
    return head === nothing || head[2] == "Base" ? definition.name : String(head[2])
end

"An inner method without the struct before its name, as it stands inside of the struct."
function remove_struct_name(method)
    signature = method.args[1]
    while !Meta.isexpr(signature, :call)
        signature = signature.args[1]
    end
    name = signature.args[1]
    Meta.isexpr(name, :., 2) && name.args[1] !== :Base && (signature.args[1] = name.args[2].value)
    return method
end

"Whether a program can write the name of a struct into a text."
can_print_structs(program) = any(definition -> occursin(r"\b(repr|string)\(|\$", definition.text), values(program.definitions))

"Let the print of each struct without an own `show` write the name that the language shows, and no module."
function define_named_prints(julia_module, get_shown_name)
    for name in Base.invokelatest(names, julia_module; all = true)
        type = Base.invokelatest(isdefined, julia_module, name) ? Base.invokelatest(getglobal, julia_module, name) : nothing
        type isa DataType && isstructtype(type) && parentmodule(type) === julia_module || continue
        parentmodule(Base.invokelatest(which, show, Tuple{IO,type})) === julia_module && continue
        Core.eval(julia_module, :(Base.show(io::IO, value::$type) = $print_struct(io, value, $(get_shown_name(string(name))))))
    end
end

function print_struct(io, value, name)
    print(io, name, "(")
    for index in 1:nfields(value)
        index > 1 && print(io, ", ")
        isdefined(value, index) ? show(io, getfield(value, index)) : print(io, "#undef")
    end
    print(io, ")")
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

"A type that has no value. A union with it is an address in Julia, and takes the same values as without it."
mutable struct NoValue
    NoValue() = throw(ArgumentError("no value of this type exists"))
end

"""
Let Julia keep each field as an address that a `new` can leave empty and that is in the last row of the table in "A field without a value" of `language.md`: its type is a union of
numbers without `Nothing`, or a struct or a tuple that holds a union of numbers and no address. The language throws an `UndefRefError` for a read of the empty field, and Julia
gives a value with any bits. For an address, Julia throws too. `is_known` says whether the module has each type that a text names.
"""
function keep_empty_fields!(is_known, julia_module, expression, definition, methods)
    has_other_rule(type::DataType) = Base.allocatedinline(type) && !isbitstype(type) && Base.datatype_pointerfree(type)
    has_other_rule(type) = Base.isbitsunion(type) && !(Nothing <: type)
    value_count = minimum(method -> count_new_values(Meta.parseall(method.text)), methods)
    places = Dict(Symbol(field.name) => place for (place, field) in enumerate(definition.fields) if place > value_count && is_known(field.type))
    for field in only(filter(part -> Meta.isexpr(part, :struct), expression.args)).args[3].args
        Meta.isexpr(field, :(::)) && haskey(places, field.args[1]) || continue
        has_other_rule(Core.eval(julia_module, field.args[2])) && (field.args[2] = Expr(:curly, Union, field.args[2], NoValue))
    end
end

"The smallest number of values that a `new` in an expression gives. A list of values, as in `new(values...)`, counts as no value."
function count_new_values(expression)
    expression isa Expr || return typemax(Int)
    is_new = Meta.isexpr(expression, :call) && (expression.args[1] === :new || Meta.isexpr(expression.args[1], :curly) && expression.args[1].args[1] === :new)
    return min(is_new ? count(value -> !Meta.isexpr(value, :...), expression.args[2:end]) : typemax(Int), minimum(count_new_values, expression.args; init = typemax(Int)))
end

"The types that the head of a definition names."
find_types(definition::StructDefinition) = [definition.supertype; [field.type for field in definition.fields]]
find_types(definition::Giulia.AbstractTypeDefinition) = [definition.supertype]
find_types(definition::FunctionDefinition) = [[argument.type for argument in definition.arguments]; something(definition.result_type, String[])]
find_types(::Giulia.Definition) = String[]

"The result type that the checker finds for each function of a program, by slot."
find_result_types(program) =
    Dict(slot => check.result_type for (slot, check) in check_program(program) if check isa FunctionCheck)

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
