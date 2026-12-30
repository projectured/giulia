# Random programs with the own property methods of the editor, compared with stock Julia, and random edits of these methods, compared with a new program.
#
# A document has a cell in most of its fields, and the type of a cell is a type parameter, an abstract type or `Any`. A map has a few names and hands each other name on to the value inside it, by an own method or by one method
# for all maps. A reference hands each name on and wraps a document that comes from a read. The program uses the names of the text, the names of `fieldnames` and names from texts, on types that the compiler knows and on open values.

load_helpers("LanguageRun", "LanguageText", "PropertyComparison")

const DOCUMENT_START = """
    abstract type Holder end
    struct FixedCell{T} <: Holder
        value::T
    end
    mutable struct OpenCell{T} <: Holder
        value::T
    end
    mutable struct ActiveCell <: Holder
        value::Any
    end
    function Base.getindex(cell::Holder)
        return cell.value
    end
    function Base.setindex!(cell::Holder, value)
        cell.value = value
        return cell
    end
    function Base.setindex!(cell::FixedCell, value)
        error("a fixed cell keeps its value")
    end
    abstract type Doc end
    abstract type Wrap end
    struct Choice
        path::String
        is_live::Bool
    end
    function open_choice(value)
        if value isa Choice
            if value.is_live
                return value.path
            end
            return nothing
        end
        return value
    end
    function check_value(object, name::Symbol, value)
        if value isa Holder
            throw(ArgumentError(string("the name ", name, " can not have a cell")))
        end
        return value
    end
    struct Referenced
        document::Any
        path::Vector{Any}
    end
    function get_document(value)
        if value isa Referenced
            return getfield(value, :document)
        end
        return value
    end
    function add_step(object::Referenced, step, value)
        if value isa Doc
            path = copy(getfield(object, :path))
            push!(path, step)
            return Referenced(value, path)
        end
        return value
    end
    function Base.getproperty(object::Referenced, name::Symbol)
        document = get_document(object)
        value = getproperty(document, name)
        if !hasfield(typeof(document), name)
            return value
        end
        return add_step(object, string(name), value)
    end
    function Base.setproperty!(object::Referenced, name::Symbol, value)
        return setproperty!(get_document(object), name, get_document(value))
    end
    function Base.propertynames(object::Referenced, private::Bool = false)::Any
        return propertynames(get_document(object), private)
    end
    function tell(value)::String
        if value isa Int
            return string("Int ", value)
        elseif value isa Float64
            return string("Float64 ", value)
        elseif value isa String
            return string("String ", value)
        elseif value isa Bool
            return string("Bool ", value)
        elseif value isa Nothing
            return "nothing"
        elseif value isa Holder
            return string("cell of ", tell(value.value))
        elseif value isa Choice
            return string("Choice ", value.path)
        elseif value isa Referenced
            return string("reference with ", length(getfield(value, :path)), " steps to ", tell(getfield(value, :document)))
        elseif value isa Vector{Any}
            shown = "values"
            for item in value
                shown = string(shown, ":", tell(item))
            end
            return shown
        elseif value isa Vector{Int}
            return string("numbers ", length(value))
        end
        return string(nameof(typeof(value)))
    end
    function explain(exception)::String
        if exception isa FieldError
            return string("FieldError ", exception.field)
        elseif exception isa ErrorException
            return exception.msg
        elseif exception isa ArgumentError
            return exception.msg
        elseif exception isa MethodError
            return "MethodError"
        elseif exception isa InexactError
            return "InexactError"
        elseif exception isa TypeError
            return "TypeError"
        end
        return "another exception"
    end
    function list_names(names)::String
        shown = "names"
        for name in names
            shown = string(shown, " ", name)
        end
        return shown
    end
    function has_name(names::Vector{Symbol}, name::Symbol)::Bool
        for other in names
            if other === name
                return true
            end
        end
        return false
    end
    function find_unique_names(names)::Vector{Symbol}
        kept = Symbol[]
        for name in names
            if !has_name(kept, name)
                push!(kept, name)
            end
        end
        return kept
    end
    function read_named(value, name::Symbol)::String
        try
            return tell(getproperty(value, name))
        catch exception
            return explain(exception)
        end
    end
    function write_named(value, name::Symbol, new_value)::String
        try
            setproperty!(value, name, new_value)
        catch exception
            return explain(exception)
        end
        return read_named(value, name)
    end
    function set_when_new!(value, name::Symbol, new_value)::String
        try
            isequal(getproperty(value, name), new_value) || setproperty!(value, name, new_value)
        catch exception
            return explain(exception)
        end
        return read_named(value, name)
    end
    function read_fields(value)::String
        shown = string(nameof(typeof(value)))
        for name in fieldnames(typeof(value))
            shown = string(shown, " ", name, "=", read_named(value, name), hasproperty(value, name), hasfield(typeof(value), name))
        end
        return shown
    end
    function read_texts(value)::String
        shown = "texts"
        for text in ["title", "count", "nope"]
            name = Symbol(text)
            shown = string(shown, " ", text, "=", read_named(value, name), hasproperty(value, name))
        end
        return shown
    end
    """

const DOCUMENT_NAMES = ["title", "count", "items", "selection", "body"]

"A field of a random type: `has_cell` says that its value is in a cell, and `type` is its written type, or `nothing` for a type parameter of its own with the limit `limit`."
struct DocumentField
    name::String
    has_cell::Bool
    type::Union{Nothing,String}
    limit::String
end

"A random document or map. `values` has the text of each field for two values of the type, and `reads` the names that a use of both values can read."
struct DocumentType
    name::String
    is_map::Bool
    is_mutable::Bool
    fields::Vector{DocumentField}
    values::Vector{Vector{String}}
    reads::Vector{String}
end

list_parameters(type::DocumentType) = [string('A' + index - 1) for (index, field) in enumerate(filter(field -> field.type === nothing, type.fields))]

"A random value for a field or for a write, which can be a document of the types before it."
function write_document_value(random, known)
    values = ["3", "2.5", "\"text\"", "true", "nothing", "Any[1, \"two\"]", "[1, 2, 3]", "Choice(\"a.b\", true)", "Choice(\"c\", false)"]
    documents = ["make_$(type.name)_$index()" for type in known if !type.is_map for index in 1:2]
    return !isempty(documents) && rand(random) < 0.3 ? rand(random, documents) : rand(random, values)
end

"A value of a random type for the place of a type parameter. A later write converts to this type, and Giulia does not convert to `Nothing` or from one type of an array to another one."
function write_typed_value(random, known)
    while true
        value = write_document_value(random, known)
        value == "nothing" || endswith(value, ']') || return value
    end
end

function write_field_value(random, field::DocumentField, known)
    if !field.has_cell
        field.type == "Int" && return "3"
        field.type == "Union{Nothing,String}" && return rand(random, ("nothing", "\"text\""))
        return field.type === nothing ? write_typed_value(random, known) : write_document_value(random, known)
    end
    kind = field.type == "ActiveCell" ? "ActiveCell" : rand(random, ("FixedCell", "OpenCell", "OpenCell{Any}", "ActiveCell"))
    return "$kind($(kind == "OpenCell" ? write_typed_value(random, known) : write_document_value(random, known)))"
end

function make_document_type(random, name, known)
    all_cells = rand(random) < 0.6
    fields = map(shuffle(random, DOCUMENT_NAMES)[1:rand(random, 1:4)]) do field_name
        has_cell = all_cells || rand(random, Bool)
        type = rand(random, has_cell ? (nothing, nothing, nothing, "Holder", "ActiveCell", "Any") : (nothing, nothing, "Int", "Any", "Union{Nothing,String}"))
        return DocumentField(field_name, has_cell, type, type === nothing && has_cell && rand(random, Bool) ? "<:Holder" : "")
    end
    values = [[write_field_value(random, field, known) for field in fields] for _ in 1:2]
    return DocumentType(name, false, rand(random) < 0.3, fields, values, [field.name for field in fields])
end

"A map: its value `inner` is a document, a map before it, or a reference to a document."
function make_map_type(random, name, known)
    has_cell = rand(random, Bool)
    fields = [DocumentField("output", has_cell, has_cell ? rand(random, (nothing, "ActiveCell", "Any")) : rand(random, (nothing, "Any")), ""), DocumentField("inner", false, rand(random, (nothing, "Any")), "")]
    rand(random, Bool) && push!(fields, DocumentField("count", false, "Int", ""))
    inners = [(rand(random, known), rand(random, 1:2), rand(random) < 0.2) for _ in 1:2]
    values = map(inners) do (type, index, is_reference)
        inner = "make_$(type.name)_$index()"
        return [field.name == "inner" ? is_reference && !type.is_map ? "Referenced($inner, Any[])" : inner : write_field_value(random, field, known) for field in fields]
    end
    reads = union([field.name for field in fields], intersect((type.reads for (type, _, _) in inners)...))
    return DocumentType(name, true, rand(random) < 0.5, fields, values, reads)
end

"The type of a document, as the head of an own method has it: its name, or its name with type parameters and their `where`."
function write_document_head(random, type::DocumentType)
    parameters = list_parameters(type)
    isempty(parameters) || rand(random) < 0.6 ? (type.name, "") : ("$(type.name){$(join(parameters, ", "))}", " where {$(join(write_parameters(type), ", "))}")
end

write_parameters(type::DocumentType) = [parameter * field.limit for (parameter, field) in zip(list_parameters(type), filter(field -> field.type === nothing, type.fields))]

"The own methods of a document, in a random form."
function write_document_methods(random, type::DocumentType)
    texts = String[]
    names, cells = [field.name for field in type.fields], [field.name for field in type.fields if field.has_cell]
    head, where_text = write_document_head(random, type)
    read = isempty(cells) ? "    return getfield(object, name)\n" : length(cells) == length(names) ? "    return getfield(object, name)[]\n" :
           "    if $(make_test(cells))\n        return getfield(object, name)[]\n    end\n    return getfield(object, name)\n"
    first_part, result = "", ""
    if "selection" in cells && rand(random) < 0.7
        first_part = "    if name === :selection\n        return open_choice(getfield(object, name)[])\n    end\n"
    elseif rand(random) < 0.3
        # The name can be one of a field or another one. The language finds one exact type for the values of a method, or the text writes the result.
        result = "::Any"
        first_part = "    if name === :$(rand(random, DOCUMENT_NAMES))\n        return $(rand(random, ("string(\"made \", name)", "tell(getfield(object, :$(rand(random, names))))", "7")))\n    end\n"
    end
    rand(random) < 0.9 && push!(texts, "function Base.getproperty(object::$head, name::Symbol)$result$where_text\n$first_part$read\nend\n")
    # A write into a struct that can not change ends the run in Giulia, so only a `mutable struct` has the write of the language. It would put another value in the place of a cell.
    form = rand(random, type.is_mutable && isempty(cells) ? ("checked", "plain") : ("checked", "checked", "cell"))
    if form != "plain"
        stored = form == "checked" ? "check_value(object, name, value)" : "value"
        write = "stored = $stored\n    getfield(object, name)[] = stored\n    return stored"
        if length(cells) != length(names)
            write = (isempty(cells) ? "" : "if $(make_test(cells))\n        getfield(object, name)[] = $stored\n        return value\n    end\n    ") *
                    (type.is_mutable ? "return setfield!(object, name, convert(fieldtype(typeof(object), name), value))" : "error(string(\"no change of \", name))")
        end
        push!(texts, "function Base.setproperty!(object::$head, name::Symbol, value)$where_text\n    $write\nend\n")
    end
    return texts
end

"The method of a map for `getproperty`. `type` is the type of the map in the text, which can be a type parameter."
function write_map_read(random, head, where_text, type, cells)
    read = isempty(cells) ? "" : "    if name === :output\n        return getfield(object, name)[]\n    end\n"
    return "function Base.getproperty(object::$head, name::Symbol)$where_text\n$read    if hasfield($type, name)\n        return getfield(object, name)\n    end\n    return getproperty($(rand(random, ("getfield(object, :inner)", "get_document(getfield(object, :inner))"))), name)\nend\n"
end

"The own methods of a map, in a random form. A map without a method of its own has the general method for `Wrap`."
function write_map_methods(random, type::DocumentType)
    texts = String[]
    head, where_text = write_document_head(random, type)
    cells = [field.name for field in type.fields if field.has_cell]
    # The general method does not open the cell of `output`, so a map with a cell needs its own method.
    (!isempty(cells) || rand(random, Bool)) && push!(texts, write_map_read(random, head, where_text, type.name, cells))
    names = rand(random, ("general", "general", "unique", "tuple", "question"))
    if names == "unique"
        push!(texts, "function Base.propertynames(object::$head, private::Bool = false)::Any$where_text\n    return find_unique_names((fieldnames($(type.name))..., propertynames(getfield(object, :inner), private)...))\nend\n")
    elseif names == "tuple"
        push!(texts, "function Base.propertynames(object::$head)$where_text\n    return (:output, :$(rand(random, DOCUMENT_NAMES)))\nend\n")
    elseif names == "question"
        push!(texts, "function Base.hasproperty(object::$head, name::Symbol)::Bool$where_text\n    return hasfield($(type.name), name) || hasproperty(getfield(object, :inner), name)\nend\n")
    end
    if !type.is_mutable || !isempty(cells) || rand(random, Bool)
        own = (isempty(cells) ? "" : "if name === :output\n            getfield(object, name)[] = value\n            return value\n        end\n        ") * (type.is_mutable ? "return setfield!(object, name, convert(fieldtype(typeof(object), name), value))" : "error(string(\"no change of \", name))")
        push!(texts, "function Base.setproperty!(object::$head, name::Symbol, value)$where_text\n    if hasfield($(type.name), name)\n        $own\n    end\n    return setproperty!(getfield(object, :inner), name, value)\nend\n")
    end
    return texts
end

"The general methods of all maps."
function write_general_methods(random)
    texts = [write_map_read(random, "T", " where {T<:Wrap}", "T", String[])]
    rand(random, Bool) && push!(texts, "function Base.propertynames(object::Wrap, private::Bool = false)::Any\n    names = [:general]\n    for name in propertynames(getfield(object, :inner), private)\n        push!(names, name)\n    end\n    return names\nend\n")
    return texts
end

"The definition of a type, and the functions that make its two values."
function write_document_type(type::DocumentType)
    parameters, next = write_parameters(type), Iterators.Stateful(list_parameters(type))
    lines = ["    $(field.name)::$(field.type === nothing ? popfirst!(next) : field.type)\n" for field in type.fields]
    head = isempty(parameters) ? type.name : "$(type.name){$(join(parameters, ", "))}"
    return ["$(type.is_mutable ? "mutable " : "")struct $head <: $(type.is_map ? "Wrap" : "Doc")\n$(join(lines))end\n";
            ["function make_$(type.name)_$index()\n    return $(type.name)($(join(values, ", ")))\nend\n" for (index, values) in enumerate(type.values)]]
end

"The functions that use a type: with the written type, with no written type, and with the value that a function just made."
function write_document_uses(type::DocumentType)
    write_reads(x) = join("    shown = string(shown, \" $name \", tell($x.$name), tell(getproperty($x, :$name)))\n" for name in type.reads)
    fields = join("    shown = string(shown, tell(getfield(x, :$(field.name))), hasproperty(x, :$(field.name)))\n" for field in type.fields)
    # Each value has a variable of its own, so the compiler knows its whole type.
    made = join("    $x = make_$(type.name)_$index()\n    shown = string(shown, read_$(type.name)($x), read_exact_$(type.name)($x))\n$(write_reads(x))    shown = string(shown, read_fields($x), read_texts($x), list_names(propertynames($x)), list_names(propertynames($x, true)))\n" for (index, x) in enumerate(("first", "second")))
    return ["function read_$(type.name)(x::$(type.name))::String\n    shown = \"\"\n$(write_reads("x"))$fields    return shown\nend\n",
            "function read_exact_$(type.name)(x)::String\n    shown = \"\"\n$(write_reads("x"))$fields    return shown\nend\n",
            "function use_$(type.name)()::String\n    shown = \"$(type.name)\"\n$made    return shown\nend\n"]
end

"The functions that use open values: each name of the text, a guard with `hasproperty`, an update, a function that keeps the value, lists of values, and unions."
function write_open_document_uses(types, new_values)
    texts = String[]
    for name in DOCUMENT_NAMES
        push!(texts, "function open_$name(value)::String\n    try\n        return tell(value.$name)\n    catch exception\n        return explain(exception)\n    end\nend\n",
              "function guard_$name(value)::String\n    if hasproperty(value, :$name)\n        return open_$name(value)\n    end\n    return \"no $name\"\nend\n",
              "function keep_$name(value)\n    return () -> value.$name\nend\n",
              "function later_$name(value)::String\n    read = keep_$name(value)\n    try\n        return tell(read())\n    catch exception\n        return explain(exception)\n    end\nend\n",
              "function update_$name(value)::String\n    try\n        value.$name += 1\n    catch exception\n        return explain(exception)\n    end\n    return open_$name(value)\nend\n")
    end
    makers = [["make_$(type.name)_$index()" for type in types for index in 1:2]; ["Referenced(make_$(type.name)_1(), Any[])" for type in types if !type.is_map]]
    push!(texts, "function make_value(kind::Int)::Any\n$(join("    if kind == $index\n        return $maker\n    end\n" for (index, maker) in enumerate(makers)))    return 0\nend\n",
          "function run_known(text::String)\n    return string(text, $(join(("use_$(type.name)()" for type in types), ", ")))\nend\n")
    # A union with one struct has the code of this struct, and a union of two structs selects it in the run.
    calls = String[]
    for (number, (first_type, other)) in enumerate(zip(types, circshift(types, 1))), (union, values) in ("Nothing,$(first_type.name)" => ["nothing", "make_$(first_type.name)_1()"], "$(first_type.name),$(other.name)" => ["make_$(first_type.name)_2()", "make_$(other.name)_1()"])
        name = "$number$(length(calls))"
        push!(texts, "function union_$name(value::Union{$union})::String\n    try\n        return tell(value.$(first(first_type.reads)))\n    catch exception\n        return explain(exception)\n    end\nend\n")
        append!(calls, ("union_$name($value)" for value in values))
    end
    push!(texts, "function run_unions(text::String)\n    return string(text, $(join(calls, ", ")))\nend\n")
    opens = join("        shown = string(shown, \" $name \", open_$name(value), guard_$name(value), later_$name(value), update_$name(value))\n" for name in DOCUMENT_NAMES)
    push!(texts, "function run_open(text::String)\n    shown = text\n    for kind in 1:$(length(makers))\n        value = make_value(kind)\n        shown = string(shown, \"|\", read_fields(value), read_texts(value), list_names(propertynames(value)), list_names(propertynames(value, true)))\n$opens    end\n    return shown\nend\n",
          """
          function run_writes(text::String)
              shown = text
              for kind in 1:$(length(makers))
                  for name in ($(join((":$name" for name in [DOCUMENT_NAMES; "output"; "nope"]), ", ")))
                      for new_value in Any[$(join(new_values, ", "))]
                          shown = string(shown, " ", kind, name, write_named(make_value(kind), name, new_value), set_when_new!(make_value(kind), name, new_value))
                      end
                  end
              end
              return shown
          end
          """,
          """
          function run_lists(text::String)
              values = Any[make_value(kind) for kind in 1:$(length(makers))]
              titles = [open_title(value) for value in values if hasproperty(value, :title)]
              counts = [guard_count(value) for value in values]
              found = Any[value for value in values if hasproperty(value, :selection) && open_selection(value) != "nothing"]
              return string(text, list_names(titles), list_names(counts), length(found))
          end
          """)
    return texts
end

"A random program: its types, which stay, and the methods for each type, which an edit can change."
function make_document_program(random)
    types = DocumentType[]
    foreach(index -> push!(types, make_document_type(random, "D$index", types)), 1:rand(random, 2:3))
    foreach(index -> push!(types, make_map_type(random, "M$index", types)), 1:rand(random, 1:3))
    methods = Dict(type.name => write_own_methods(random, type) for type in types)
    methods["Wrap"] = write_general_methods(random)
    return types, methods, [[write_document_value(random, types) for _ in 1:2]; rand(random, ("FixedCell(1)", "2.0", "Symbol(\"text\")"))]
end

write_own_methods(random, type::DocumentType) = type.is_map ? write_map_methods(random, type) : write_document_methods(random, type)

"The definitions of a program, each one with its own text."
function write_document_program(types, methods, new_values)
    return [reduce(vcat, write_document_type.(types)); reduce(vcat, (methods[name] for name in sort!(collect(keys(methods))))); reduce(vcat, write_document_uses.(types)); write_open_document_uses(types, new_values)]
end

"The differences between random programs with documents and stock Julia, each one with its program."
function compare_document_programs(random, count)
    found = Any[]
    for _ in 1:count
        text = DOCUMENT_START * join(write_document_program(make_document_program(random)...))
        differences = find_differences(text, [name => "" for name in ("run_known", "run_open", "run_writes", "run_lists", "run_unions")]; known_text = TEXT_FUNCTIONS, known = PROPERTY_TEXT_MODULE, is_interpreted = true)
        isempty(differences) || push!(found, text => differences)
    end
    return found
end

"The differences after random edits of `count` programs with documents: one type gets other own methods, or the general methods change."
function compare_document_edits(random, count, edit_count)
    return reduce(vcat, map(1:count) do _
        types, methods, new_values = make_document_program(random)
        edit! = function ()
            index = rand(random, 0:length(types))
            index == 0 ? (methods["Wrap"] = write_general_methods(random)) : (methods[types[index].name] = write_own_methods(random, types[index]))
            return write_document_program(types, methods, new_values)
        end
        return compare_edited_answers(random, TEXT_FUNCTIONS * DOCUMENT_START, write_document_program(types, methods, new_values), edit!, edit_count; types = [[type.name for type in types]; "Wrap"; "Doc"; "Any"])
    end; init = Any[])
end

"""
Compare random programs with own properties with stock Julia, and random edits of their methods with new programs. `document_count` programs have the property methods of the editor.
"""
function compare_properties(random, program_count, document_count, edited_count, edit_count)
    found = [compare_property_programs(random, program_count); compare_document_programs(random, document_count); compare_property_edits(random, edited_count, edit_count);
             compare_document_edits(random, 1, edit_count); compare_open_property_edits(random, edited_count, edit_count)]
    foreach(((text, differences),) -> println("These differ: ", join(differences, '\n'), "\nin the program:\n$text\n"), found)
    return (; programs = program_count + document_count, edits = (2 * edited_count + 1) * edit_count, different = length(found))
end
