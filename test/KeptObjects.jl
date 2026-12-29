# Checks in stock Julia what the summary of a method says about the objects of its arguments: which of them the result can be or hold, and which
# object can hold another one after the call. An object is an array, a struct that can change, or a text. A struct that can not change is no
# object, because Julia can copy it, so the objects that it holds belong to the object or to the argument that holds the struct. The proofs of the fact
# "makes nothing" are here too: a run at level 2 checks each yes, and the machine code of a method shows each call that takes memory.

load_helpers("LanguageRun")

using Base.ScopedValues: ScopedValue

"An object of a run. Two texts with the same bytes are two objects, so the address names an object. Julia never moves one."
get_address(object) = UInt(ccall(:jl_value_ptr, Ptr{Cvoid}, (Any,), object))
# Julia has only one empty text.
is_object(value) = Giulia.is_content_object(value) || value isa String && !isempty(value)

"Whether a value has no part that can be an object."
is_plain_value(value) = value isa Union{String,Symbol,Type,Module} || isprimitivetype(typeof(value)) || nfields(value) == 0

"Give the object that a value is to `action`, or each object that a struct holds which can not change."
function visit_objects(action, value)
    is_object(value) && return action(value)
    is_plain_value(value) && return nothing
    foreach(index -> isdefined(value, index) && visit_objects(action, getfield(value, index)), 1:nfields(value))
end

"Give each object that an object holds to `action`, but not the objects that these ones hold."
function visit_parts(action, object)
    if object isa Union{Array,GenericMemory}
        isbitstype(eltype(object)) || foreach(place -> isassigned(object, place) && visit_objects(action, object[place]), eachindex(object))
    elseif !(object isa String)
        foreach(index -> isdefined(object, index) && visit_objects(action, getfield(object, index)), 1:nfields(object))
    end
end

"""
A task holds its function, its result, and what each scoped value of the program has in it. The queues of Julia, the tree of the scoped values and those of Julia
itself are no objects of a program.
"""
function visit_parts(action, task::Task)
    foreach(field -> visit_objects(action, getfield(task, field)), (:code, :result))
    scope = getfield(task, :scope)
    scope === nothing || foreach(((name, value),) -> any(known -> known === name, KEPT_CHECK.scoped_values) && visit_objects(action, value), scope.values)
end

list_objects(visit, value) = (objects = Any[]; visit(object -> push!(objects, object), value); objects)

"""
The objects of the arguments of a call before it. `held` has the addresses of the objects that each object holds. `named` has the addresses of
the objects that each object of the summary stands for: an argument, its parts, or what the scoped values have at the start of the call. The objects stay in `objects`, so no new one gets the address of one of them.
"""
struct CallStart
    slot::String
    objects::Dict{UInt,Any}
    held::Dict{UInt,Set{UInt}}
    named::Dict{Int,Set{UInt}}
end

"""
The check of the calls of a program: the summary of each method, the objects of a result, the objects of the constants, which each method reaches without its
arguments, its scoped values, the texts that a literal gave, the faults, and what the check saw. `calls` has the calls of each method that the check read.
"""
mutable struct KeptCheck
    find_summary::Any
    list_results::Any
    const summaries::Dict{String,Any}
    const constants::Set{UInt}
    const scoped_values::Vector{Any}
    const literals::Dict{UInt,String}
    const faults::Vector{String}
    const calls::Dict{String,Int}
    kept::Int                                # the objects of an argument that another object held after a call, and not before it
    results::Int                             # the results that were or held an object of an argument
    fresh::Int                               # the results with an object that the compiler finds fresh
end

const KEPT_CHECK = KeptCheck(nothing, nothing, Dict{String,Any}(), Set{UInt}(), Any[], Dict{UInt,String}(), String[], Dict{String,Int}(), 0, 0, 0)

"Start the check of a program. `find_summary` gives the summary of a slot, and `list_results` the objects of a result of a slot, as `list_result_objects`."
function start_kept_check!(find_summary, list_results)
    foreach(empty!, (KEPT_CHECK.summaries, KEPT_CHECK.constants, KEPT_CHECK.scoped_values, KEPT_CHECK.literals, KEPT_CHECK.faults, KEPT_CHECK.calls))
    KEPT_CHECK.find_summary, KEPT_CHECK.list_results = find_summary, list_results
    KEPT_CHECK.kept = KEPT_CHECK.results = KEPT_CHECK.fresh = 0
    return KEPT_CHECK
end

"The largest number of calls of one method that the check reads."
const CHECKED_CALLS = 30

"""
A definition of a program with the check of each of its calls. Each text in a method is a new text in each call, because Julia gives one object for
each run of a literal, and this object can then also be an argument. A method without a `return` that has a value gives no value in the language, and
stock Julia gives the last one of its body, which the check does not read. What the arguments hold is also checked after a call that throws.
"""
function add_kept_check(expression)
    if Meta.isexpr(expression, :const)
        return :($expression; $add_constant($(expression.args[1].args[1])))
    end
    Meta.isexpr(expression, :function) || return expression
    head, body = copy_texts(expression).args
    slot = describe_run_slot(expression.args[1])
    named_head, arguments = Giulia.name_each_argument(head)
    names = first.(arguments)
    call = Giulia.get_head_call(named_head)
    if Meta.isexpr(call.args[1], :(::))
        # The called value is the first argument of a method of a struct value.
        called = length(call.args[1].args) == 1 ? gensym(:called) : call.args[1].args[1]
        call.args[1] = Expr(:(::), called, last(call.args[1].args))
        pushfirst!(names, called)
    end
    start, result = gensym(:start), gensym(:result)
    return Expr(:function, named_head, quote
        $start = $start_kept_call($slot, Any[$(names...)])
        $result = try
            (() -> $body)()
        catch
            $check_kept_call($start, nothing)
            rethrow()
        end
        $check_kept_call($start, $(has_result(body) ? result : nothing))
        return $result
    end)
end

# A `return` in a closure gives the result of the closure.
has_result(body) = body isa Expr && !(body.head in (:function, :->)) && (Meta.isexpr(body, :return) ? body.args != [nothing] : any(has_result, body.args))
copy_texts(expression) = expression isa String ? Expr(:call, copy_text, expression) :
                         !(expression isa Expr) || Giulia.is_c_call(expression) ? expression : Expr(expression.head, map(copy_texts, expression.args)...)
function copy_text(text::String)
    copied = String(copy(codeunits(text)))
    KEPT_CHECK.literals[get_address(copied)] = copied
    return copied
end
add_constant(value) = visit_objects(object -> push!(KEPT_CHECK.constants, get_address(object)), value)
function add_constant(value::ScopedValue)
    push!(KEPT_CHECK.scoped_values, value)
    add_constant(value.default)
end

"""
The slot of the body of a method, or the code that gives the slot of an exact code from the types that a call gave to the type parameters, such as
`f(Vector) where {Int}`.
"""
function describe_run_slot(head)
    slot = describe_body_slot(head)
    Meta.isexpr(head, :where) || return slot
    names = [parameter isa Symbol ? parameter : parameter.args[1] for parameter in head.args[2:end]]
    return Expr(:call, add_exact_types, slot, (:(@isdefined($name) ? $name : nothing) for name in names)...)
end

"""
The slot of the body of a method: the types of the arguments, and then each keyword with its type. The reader of the compiler gives it, from a text of the
head without the default values and the result type.
"""
function describe_body_slot(head)
    definition = read_definition("function $(write_head(head))\nend\n")
    return definition.names.texts[Compiler.get_body_slot(definition.names, definition.slot, Compiler.list_keywords(definition.tree))]
end

# Julia writes `@NamedTuple{a::Int}` in a form that is not in the language, but not as a name with braces.
function write_head(head)
    call = Giulia.get_head_call(head)
    return replace(string(simplify_head(Meta.isexpr(head, :where) ? Expr(:where, call, head.args[2:end]...) : call)), NAMED_TUPLE_NAME => "@NamedTuple")
end
const NAMED_TUPLE_NAME = "NAMED_TUPLE"
function simplify_head(part)
    part isa Expr || return part
    Meta.isexpr(part, :kw) && return simplify_head(part.args[1])
    Meta.isexpr(part, :macrocall, 3) && part.args[1] === Symbol("@NamedTuple") && return Expr(:curly, Symbol(NAMED_TUPLE_NAME), map(simplify_head, part.args[3].args)...)
    return Expr(part.head, mapreduce(list_simple_parts, vcat, part.args; init = [])...)
end
# Julia writes the last types of a long tuple as `Vararg{Int, 5}` when they are equal.
list_simple_parts(part) = Meta.isexpr(part, :curly, 3) && part.args[1] == :Vararg ? fill(simplify_head(part.args[2]), part.args[3]) : [simplify_head(part)]

function read_definition(text)
    names = Compiler.make_program().names
    reading = Compiler.read_definitions(text, names)
    isempty(reading.error_messages) || error("$(join(reading.error_messages, '\n')) in the text:\n$text")
    return (; names, reading.definitions[1].slot, reading.definitions[1].tree)
end

"The slot of an exact code from the types of Julia. A type parameter without a type is `nothing`. A closure has another name in Julia, so its slot is \"\"."
function add_exact_types(slot, types...)
    any(type -> type isa Type && occursin('#', string(type)), types) && return ""
    return report_check_error(() -> "$slot where {$(join(map(describe_exact_type, types), ", "))}", "", slot)
end

"Run a part of the check. An error of it is a fault of the check, and not a result of the program, whose code calls the check."
function report_check_error(action, other, slot)
    try
        return action()
    catch exception
        push!(KEPT_CHECK.faults, "the check of $slot has an error: $(sprint(showerror, exception))")
        return other
    end
end

const EXACT_TYPES = Dict{Any,String}(nothing => "_")
describe_exact_type(type) = get!(EXACT_TYPES, type) do
    # The names of the language have no module, and `Int64` is `Int`.
    text = replace(string(type), r"\b(\w+\.)+(?=\w)" => "", r"\bInt64\b" => "Int")
    slot = describe_body_slot(Meta.parse("f(value::$text)"))
    return slot[3:end-1]
end

"The objects of the arguments of a call, or `nothing` for a call that the check does not read."
function start_kept_call(slot, arguments)
    count = get(KEPT_CHECK.calls, slot, 0)
    slot != "" && count < CHECKED_CALLS || return nothing
    summary = get!(() -> report_check_error(() -> KEPT_CHECK.find_summary(slot), nothing, slot), KEPT_CHECK.summaries, slot)
    summary === nothing && return nothing
    summary.values[Compiler.FACT_KEEPS_NOTHING] == Compiler.FACT_UNKNOWN && return nothing
    KEPT_CHECK.calls[slot] = count + 1
    start = CallStart(slot, Dict{UInt,Any}(), Dict{UInt,Set{UInt}}(), Dict{Int,Set{UInt}}())
    foreach(((place, argument),) -> read_argument!(start, place, argument), enumerate(arguments))
    # The scoped values are one more argument, a tuple of what they have now.
    read_argument!(start, Compiler.SCOPED_OBJECT, Tuple(value[] for value in KEPT_CHECK.scoped_values))
    return start
end

"Read the objects of an argument, and all that they reach."
function read_argument!(start::CallStart, place, argument)
    roots = list_objects(visit_objects, argument)
    start.named[place] = Set(map(get_address, roots))
    # The parts of a struct that can not change are its objects and all that they reach.
    parts = is_object(argument) ? list_objects(visit_parts, argument) : copy(roots)
    foreach(root -> read_object!(start, root), roots)
    reached = Set{UInt}()
    while !isempty(parts)
        part = pop!(parts)
        get_address(part) in reached && continue
        push!(reached, get_address(part))
        read_object!(start, part)
        append!(parts, list_objects(visit_parts, part))
    end
    start.named[place + Compiler.ARGUMENT_LIMIT] = reached
end

function read_object!(start::CallStart, object)
    address = get_address(object)
    start.objects[address] = object
    start.held[address] = Set(map(get_address, list_objects(visit_parts, object)))
end

"The addresses of the objects that some objects of a summary stand for."
find_named(start::CallStart, bits) = reduce(union, (addresses for (object, addresses) in start.named if Compiler.has_object(bits, object)); init = Set{UInt}())

"""
The old objects among some objects of a run and among all that they hold through new objects, and whether an array or a struct among them is new.
"""
function find_old_objects(start::CallStart, objects)
    old, new, waiting, is_new = Set{UInt}(), Dict{UInt,Any}(), copy(objects), any(object -> !(object isa String || haskey(start.objects, get_address(object))), objects)
    while !isempty(waiting)
        object = pop!(waiting)
        address = get_address(object)
        if haskey(start.objects, address)
            address in KEPT_CHECK.constants || push!(old, address)
        elseif !haskey(new, address)
            new[address] = object
            append!(waiting, list_objects(visit_parts, object))
        end
    end
    return old, is_new
end

"Compare what the result and the objects of the arguments are and hold after a call with the summary of its method."
function check_kept_call(start::CallStart, result)
    summary = KEPT_CHECK.summaries[start.slot]
    summary.values[Compiler.FACT_FRESH_RESULT] == Compiler.FACT_YES && check_fresh_result!(start, summary, result)
    is_old = is_object(result) && haskey(start.objects, get_address(result))
    objects, _ = find_old_objects(start, list_objects(visit_objects, result))
    KEPT_CHECK.results += !isempty(objects)
    # A result that can not change holds the objects of the struct that it is, so `given` counts for it too.
    allowed = find_named(start, is_old ? summary.given : is_object(result) ? summary.held : summary.given | summary.held)
    issubset(objects, allowed) || add_kept_fault!(start, summary, "the result of the type $(typeof(result)) $(is_old ? "is" : "holds")", setdiff(objects, allowed))
    summary.is_kept_known || return nothing
    for (address, object) in start.objects
        objects, is_new = find_old_objects(start, list_objects(visit_parts, object))
        setdiff!(objects, start.held[address])
        isempty(objects) && !is_new && continue
        kept = reduce(|, (kept for (keeper, kept) in zip(summary.keepers, summary.kept_objects) if !Compiler.is_outside_keeper(keeper) && address in start.named[keeper]); init = 0)
        KEPT_CHECK.kept += length(objects)
        issubset(objects, find_named(start, kept)) || add_kept_fault!(start, summary, "an object of the type $(typeof(object)) holds", setdiff(objects, find_named(start, kept)))
        is_new && !Compiler.has_object(kept, Compiler.KEPT_NEW_VALUES) && add_kept_fault!(start, summary, "an object of the type $(typeof(object)) holds a new value", ())
    end
    return nothing
end
check_kept_call(::Nothing, result) = nothing

"""
Check a result that the compiler finds fresh: each object that it gives is new and no text of the program, and after the call only the result refers to it.
"""
function check_fresh_result!(start::CallStart, summary, result)
    objects = KEPT_CHECK.list_results(start.slot, result)
    isempty(objects) && return nothing
    KEPT_CHECK.fresh += 1
    addresses = map(get_address, objects)
    add_fault!(text) = push!(KEPT_CHECK.faults, "after a call of $(start.slot), whose result is fresh for the compiler, the result of the type $(typeof(result)) $text")
    allunique(addresses) || add_fault!("gives one object two times")
    any(address -> haskey(start.objects, address), addresses) && add_fault!("gives an object of an argument")
    any(address -> address in KEPT_CHECK.constants || haskey(KEPT_CHECK.literals, address), addresses) && add_fault!("gives a text of the program")
    seen, waiting = Set{UInt}(), [collect(values(start.objects)); objects]
    while !isempty(waiting)
        object = pop!(waiting)
        get_address(object) in seen && continue
        push!(seen, get_address(object))
        parts = list_objects(visit_parts, object)
        any(part -> get_address(part) in addresses, parts) && return add_fault!("gives an object that an object of the type $(typeof(object)) holds")
        append!(waiting, parts)
    end
    return nothing
end

"The objects of a result of the method in a slot of a program."
list_result_objects(program, slot, result) =
    list_placed_objects(program, Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot)).result_type, result)

"""
The object that a value is in a place of a type, or the objects that it holds when it can not change. A struct or a tuple that can not change lies in a box when
its place has an open type. The box is then the object, which stock Julia does not show, so the list has nothing of this value.
"""
function list_placed_objects(program, type, value)
    is_object(value) && return Any[value]
    (is_plain_value(value) || Compiler.is_open_type(program, type)) && return Any[]
    types = Compiler.ask_layout(program, type).field_types
    # A struct of the language can have other fields in Julia.
    length(types) == nfields(value) || return list_objects(visit_objects, value)
    return Any[object for (index, part) in enumerate(types) for object in list_placed_objects(program, part, getfield(value, index))]
end

function add_kept_fault!(start::CallStart, summary, text, addresses)
    names = [object in (Compiler.SCOPED_OBJECT, Compiler.SCOPED_PARTS) ? "an object of a scoped value" : object > Compiler.ARGUMENT_LIMIT ? "a part of the argument $(object - Compiler.ARGUMENT_LIMIT)" : "the argument $object"
             for (object, named) in sort!(collect(start.named); by = first) if !isdisjoint(named, addresses)]
    push!(KEPT_CHECK.faults, "after a call of $(start.slot), $text $(join(names, " or ")), and its summary has given = $(summary.given), held = $(summary.held), keepers = $(summary.keepers), kept = $(summary.kept_objects)")
    return nothing
end

"""
The text of a program in which each method that makes no value declares it, and each other one whose bytes the compiler knows declares them, and how many methods do
each of the two. A run at level 2 then ends when such a method made a value or more bytes, so the outcome of its call differs from stock Julia. `change` makes
another number of the bytes.
"""
function declare_made_bytes(program, text; change = identity)
    lines, declared = split(text, '\n'), Dict("makes_nothing" => 0, "makes" => 0)
    parts = Meta.parseall(text).args
    for (place, expression) in zip(parts[1:2:end], parts[2:2:end])
        Meta.isexpr(expression, :function) || continue
        slot = describe_body_slot(expression.args[1])
        # A method with keywords takes no declaration.
        occursin(';', slot) && continue
        value = Compiler.read_fact_value(get_answer(program, Compiler.ASK_MAKES_NOTHING, slot))
        bytes = only(read_made_bytes(program, [slot]))
        # The bytes are 0 exactly when the method makes no value.
        (value in (Compiler.FACT_YES, Compiler.FACT_DECLARED_YES)) == (bytes == 0) || error("$slot makes $bytes bytes, and the fact is $value")
        (value == Compiler.FACT_YES || !(bytes in (nothing, 0))) || continue
        # A declaration stands after the conditions.
        line = place.line
        while occursin(r"^\s*(requires|provides)\(", lines[line + 1])
            line += 1
        end
        lines[line] *= bytes == 0 ? "\n    declares(makes_nothing)" : "\n    declares(makes, bytes = $(change(bytes)))"
        declared[bytes == 0 ? "makes_nothing" : "makes"] += 1
    end
    return join(lines, '\n'), declared["makes_nothing"], declared["makes"]
end

# A call of a function of the machine that takes memory for a value, in a text for LLVM. A symbol is a number, so `make_symbol` is not here.
const MEMORY_CALL = r"call [^\n]*@(make_object|make_array|make_undefined_array|allocate|add_element|copy_array|collect_values|make_text|join_parts|make_tuple|collect_tuple|collect_list|collect_names|take_part|take_named_part|list_field_names|make_backtrace|fix_address|compute_object_number|compute_open_object_id)\("
# The constant of a box, such as that of a number of the text, in a place of an open type.
has_constant_box(text) = contains(text, r"^@b\$0_"m)
# These take memory only for a value that needs a box, for a number that changes, or for the last index of a value of an open type, which the code does not say.
# The run at level 2 checks a method that has one and makes nothing.
const FIELD_CALL = r"call [^\n]*@(read_field|write_field|take_called_field|take_field_at|write_called_field|convert_value|compute_operation)\("

"The bytes and the alignment of a value of a type of LLVM, as `{ i64, [2 x i32], ptr }`, from the place in the text on, and the next place."
function read_type_size(text, place = 1)
    if text[place] == '{'
        place, size, alignment = nextind(text, place), 0, 1
        while true
            place = findnext(character -> !(character in " ,"), text, place)
            text[place] == '}' && return cld(size, alignment) * alignment, alignment, place + 1
            part, part_alignment, place = read_type_size(text, place)
            size, alignment = cld(size, part_alignment) * part_alignment + part, max(alignment, part_alignment)
        end
    elseif text[place] == '['
        count = match(r"\G(\d+) x ", text, place + 1)
        size, alignment, place = read_type_size(text, place + 1 + ncodeunits(count.match))
        return parse(Int, count[1]) * size, alignment, place + 1
    end
    name = match(r"\G\w+", text, place).match
    size = Dict("ptr" => 8, "i64" => 8, "double" => 8, "i32" => 4, "float" => 4, "i16" => 2, "i8" => 1, "i1" => 1)[name]
    return size, size, place + ncodeunits(name)
end

"The bytes of a size in the code: a number, or the constant that LLVM computes for a type."
read_code_size(text) = (found = match(r"getelementptr \((.*), ptr null, i64 1\)", text); found === nothing ? parse(Int, text) : read_type_size(found[1])[1])

"""
The bytes of the objects and of the arrays that the code of a method makes on a way to its end, or `nothing` when it calls another function that takes memory. The code
that LLVM copies into it does not count.
"""
function count_code_bytes(text)
    body = first(split(match(r"^define (?!internal)[^@\n]*@[^\n]*\n(.*)"ms, text)[1], "\n}"))
    blocks = find_ending_blocks(body, true)
    bytes = 0
    round_size(size) = 8 * cld(size, 8)
    for block in blocks, line in split(block, '\n')
        object = match(r"@make_object\(ptr %table, i64 [^,]*, i64 (.*)\)$", line)
        array = match(r"@make_array\(ptr %table, i64 [^,]*, i64 (\d+), i64 (.*)\)$", line)
        if object !== nothing
            bytes += 8 + round_size(read_code_size(object[1]))
        elseif array !== nothing
            bytes += 48 + round_size(parse(Int, array[1]) * read_code_size(array[2]))
        elseif occursin(MEMORY_CALL, line)
            return nothing
        end
    end
    return bytes
end

"""
The blocks of the code of a function from which its end can be reached. Without `comes_back`, those from which a block can be reached that does not end in an exception.
"""
function find_ending_blocks(body, comes_back)
    # The first block of a function of the machine can have no name.
    blocks = Dict("" => "")
    name = ""
    for line in split(body, '\n')
        label = match(r"^([\w.$]+):", line)
        if label === nothing
            blocks[name] *= line * "\n"
        else
            name = String(label[1])
            blocks[name] = ""
        end
    end
    ending = Set(name for (name, block) in blocks if comes_back ? occursin(r"^\s*ret "m, block) : !occursin(r"^\s*unreachable"m, block))
    while true
        before = length(ending)
        union!(ending, name for (name, block) in blocks if any(label -> label[1] in ending, eachmatch(r"label %([\w.$]+)", block)))
        length(ending) == before && break
    end
    return [blocks[name] for name in ending]
end

"""
Whether the code of a method takes memory. This includes the functions that LLVM copies into it. With `comes_back` it counts only the blocks from which the end of the
function can be reached, and else each block that does not end in an exception. Only then a use of a field that the run process finds counts too, and an operation that it computes.
"""
function takes_memory(text; comes_back)
    functions = Dict(match(r"@[^(]*", part).match => first(split(part, "\n}")) for part in split(text, r"^define "m)[2:end])
    method = match(r"^define (?!internal)[^@\n]*(@[^(]*)"m, text)[1]
    pending, seen = [method], Set([method])
    while !isempty(pending)
        for block in find_ending_blocks(split(functions[pop!(pending)], '\n'; limit = 2)[2], comes_back)
            occursin(MEMORY_CALL, block) && return true
            !comes_back && occursin(FIELD_CALL, block) && return true
            for called in eachmatch(r"call [^@\n]*(@f\$\d+)\(", block)
                haskey(functions, called[1]) && !(called[1] in seen) && push!(pending, called[1])
                push!(seen, called[1])
            end
        end
    end
    return false
end

"""
The methods of a program whose fact "makes nothing" is not that of their code. A yes is wrong if a call that comes back takes memory. A no because of a step of the method
itself is wrong if no step takes memory. Three causes of a no do not count: a `catch`, which takes the exception from a function that no other step calls, `Symbol(text)`,
which has the code of a symbol in the text of the program, and a box that is a constant of the code: the facts know this for a number of the text, and not for a value such
as `UInt64(127)`. It is also wrong when the code of a method makes more bytes than its facts say. Each way through a `finally` has a copy of its code, so a method with
one does not count here.
"""
function find_memory_differences(program)
    # The name of a line `precompile` ends with a `)` too, but the line has no code.
    methods = filter(slot -> endswith(slot, ')') && !startswith(slot, "precompile("), get_slots(program))
    return filter(methods) do slot
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        value, step = summary.values[Compiler.FACT_MAKES_NOTHING], summary.causes[Compiler.FACT_MAKES_NOTHING]
        value in (Compiler.FACT_YES, Compiler.FACT_NO) || return false
        if value == Compiler.FACT_NO
            cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), step)
            Compiler.is_make_step(cause.kind) && !(cause.name in (Compiler.NAME_EXCEPTION, Compiler.NAME_SYMBOL)) || return false
        end
        text = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot)).text
        facts = Compiler.read_local_facts(program, get_answer(program, Compiler.ASK_LOCAL_FACTS, slot))
        if facts.unknown_make == 0 && !contains(get_answer(program, Compiler.ASK_SOURCE, slot), "finally")
            bytes = count_code_bytes(text)
            bytes === nothing || bytes <= facts.made_bytes || return true
        end
        value == Compiler.FACT_YES && return takes_memory(text; comes_back = true)
        return !takes_memory(text; comes_back = false) && !(cause.kind == Compiler.STEP_MAKE_BOX && has_constant_box(text))
    end
end

# The random programs of this check. Their values are objects of a few types, and their functions put them into each other, so many calls let an object of an
# argument hold one of another argument. Each function `k1` to `k6` can call each other one, with a smaller `depth`, so there are cycles of calls too. They also call
# the functions of this text, each of which needs one rule of the summaries: a write into one argument that a read of another argument sees, a part of a part of an
# argument, a new value that a result or an argument holds and that holds an argument, a write into a part of an argument, a closure that puts a value into
# an argument or into a shared variable, or that a result or an argument holds, and a call of a struct without the braces of its type parameters.
const OBJECT_PROGRAM = """
    mutable struct Item
        name::String
        items::Vector{Item}
        other::Any
    end
    struct Both
        item::Item
        items::Vector{Item}
    end
    struct Box{T}
        value::T
    end
    mutable struct Cell{T}
        value::T
    end
    function get_item(items::Vector{Item}, item::Item)::Item
        if length(items) > 0
            return items[length(items)]
        end
        return item
    end
    function read_other(item::Item, other::Item, value::Item)::Any
        item.other = value
        return other.other
    end
    function get_deep(item::Item)::Item
        return get_item(get_item(item.items, item).items, item)
    end
    function make_holder(item::Item)::Item
        return Item("h", [item], nothing)
    end
    function read_holder(item::Item)::Item
        holder = Item("g", [make_holder(item)], nothing)
        return get_deep(holder)
    end
    function read_held(item::Item)::Vector{Item}
        holder = make_holder(item)
        return holder.items
    end
    function keep_new(item::Item, value::Item)
        item.items = [make_holder(value)]
    end
    function read_kept(item::Item, value::Item)::Vector{Item}
        keep_new(item, value)
        return item.items
    end
    function keep_in_part(items::Vector{Item}, item::Item, value::Item)
        part = get_item(items, item)
        part.other = value
    end
    function keep_by_closure(item::Item, value::Item)
        function put(given::Item)
            item.other = given
        end
        put(value)
    end
    function keep_closure(item::Item, value::Item)
        current = value
        item.other = () -> current
        current = Item("c", [value], nothing)
    end
    function read_shared(item::Item, value::Item)::Item
        current = item
        put = (given::Item) -> begin
            current = given
        end
        put(value)
        return current
    end
    function make_reader(item::Item, value::Item)::Any
        read = () -> item
        if length(value.items) > 1
            item = value
        end
        return read
    end
    function read_box(item::Item)::Item
        cell = Cell(Box(item))
        return cell.value.value
    end
    """
# The functions of this text with the types of their arguments and of their result. They have no `depth`.
const OBJECT_FUNCTIONS = [("read_other", ["Item", "Item", "Item"], "Any"), ("get_deep", ["Item"], "Item"), ("make_holder", ["Item"], "Item"),
                          ("read_holder", ["Item"], "Item"), ("read_held", ["Item"], "Vector{Item}"), ("keep_new", ["Item", "Item"], ""),
                          ("read_kept", ["Item", "Item"], "Vector{Item}"), ("keep_in_part", ["Vector{Item}", "Item", "Item"], ""),
                          ("keep_by_closure", ["Item", "Item"], ""), ("keep_closure", ["Item", "Item"], ""), ("read_shared", ["Item", "Item"], "Item"),
                          ("make_reader", ["Item", "Item"], "Any"), ("read_box", ["Item"], "Item")]
const OBJECT_TYPES = ("Item", "Item", "Item", "Item", "Vector{Item}", "Vector{Item}", "Any", "Any", "Both", "String", "Vector{Any}")

"""
A form of the language that only some of the random programs have: its text, its functions as in `OBJECT_FUNCTIONS`, those that only `run_objects` calls, because the
compiler does not know what they keep and so not what their callers keep, and the types of its values.
"""
struct ObjectForm
    name::String
    text::String
    functions::Vector{Tuple{String,Vector{String},String}}
    run_functions::Vector{Tuple{String,Vector{String},String}}
    types::Vector{String}
end

const OBJECT_FORMS = [
    ObjectForm("catch", """
        struct Carried <: Exception
            item::Item
        end
        function throw_item(item::Item, value::Item)::Item
            if length(value.items) > 1
                return value
            end
            throw(Carried(item))
        end
        function catch_item(item::Item, value::Item)::Item
            try
                return throw_item(item, value)
            catch exception
                if exception isa Carried
                    return exception.item
                end
            end
            return value
        end
        function keep_caught(item::Item, value::Item)
            try
                throw_item(value, item)
            catch exception
                item.other = exception
            end
        end
        function read_after_catch(items::Vector{Item}, item::Item)::Item
            current = item
            try
                current = items[1]
                current = items[9]
            catch
                return current
            end
            return current
        end
        function keep_at_end(item::Item, value::Item)::Item
            try
                return get_item(item.items, value)
            finally
                item.other = value
            end
        end
        function keep_and_throw(item::Item, value::Item)
            item.items = [value]
            throw_item(value, item)
        end
        function catch_kept(item::Item, value::Item)
            try
                keep_and_throw(item, value)
            catch
                push!(item.items, value)
            end
        end
        """,
        [("catch_item", ["Item", "Item"], "Item"), ("keep_caught", ["Item", "Item"], ""), ("read_after_catch", ["Vector{Item}", "Item"], "Item"),
         ("keep_at_end", ["Item", "Item"], "Item"), ("catch_kept", ["Item", "Item"], "")], [], []),
    ObjectForm("Ref", """
        function make_reference(item::Item)::Ref{Item}
            return Ref(item)
        end
        function read_reference(item::Item, value::Item)::Item
            reference = Ref(item)
            reference[] = value
            return reference[]
        end
        function keep_reference(item::Item, value::Item)
            item.other = Ref(value)
        end
        function change_reference(reference::Ref{Item}, item::Item)::Item
            old = reference[]
            reference[] = item
            return old
        end
        function keep_by_reference(item::Item, value::Item)
            reference = Ref{Any}(nothing)
            item.other = reference
            reference[] = value
        end
        """,
        [("make_reference", ["Item"], "Ref{Item}"), ("read_reference", ["Item", "Item"], "Item"), ("keep_reference", ["Item", "Item"], ""),
         ("change_reference", ["Ref{Item}", "Item"], "Item"), ("keep_by_reference", ["Item", "Item"], "")], [], ["Ref{Item}", "Ref{Item}"]),
    ObjectForm("with", """
        const CURRENT = ScopedValue{Union{Item,Nothing}}(nothing)
        const OUTER = ScopedValue{Union{Item,Nothing}}(nothing)
        const LEVEL = ScopedValue(0)
        function read_current(item::Item)::Item
            current = CURRENT[]
            if current isa Item
                return current
            end
            return item
        end
        function keep_current(item::Item)
            current = CURRENT[]
            if current isa Item
                item.other = current
            end
        end
        function change_current(item::Item)
            current = CURRENT[]
            if current isa Item
                push!(current.items, item)
            end
        end
        function read_in_scope(item::Item, value::Item)::Item
            return with(() -> read_current(value), CURRENT => item)
        end
        function keep_in_scope(item::Item, value::Item)
            with(() -> keep_current(value), CURRENT => item)
        end
        function make_in_scope(item::Item, value::Item)::Item
            return with(() -> make_holder(value), CURRENT => item)
        end
        function keep_both(item::Item)
            outer = OUTER[]
            if outer isa Item
                outer.items = [item]
            end
            keep_current(item)
        end
        function keep_in_outer(item::Item, value::Item)
            with(() -> keep_both(value), CURRENT => item)
        end
        function keep_in_scopes(item::Item, value::Item)
            with(() -> keep_in_outer(item, value), OUTER => value)
        end
        function read_level(item::Item, value::Item)::Item
            return with(LEVEL => 1) do
                if LEVEL[] > length(value.items)
                    return value
                end
                return item
            end
        end
        function keep_at_level(item::Item, value::Item)
            with(LEVEL => 2) do
                item.other = value
            end
        end
        """,
        [("read_current", ["Item"], "Item"), ("keep_current", ["Item"], ""), ("change_current", ["Item"], ""), ("read_in_scope", ["Item", "Item"], "Item"),
         ("keep_in_scope", ["Item", "Item"], ""), ("make_in_scope", ["Item", "Item"], "Item"), ("keep_both", ["Item"], ""),
         ("keep_in_outer", ["Item", "Item"], ""), ("keep_in_scopes", ["Item", "Item"], ""), ("read_level", ["Item", "Item"], "Item"),
         ("keep_at_level", ["Item", "Item"], "")], [], []),
    ObjectForm("Task", """
        const TASK_ITEM = ScopedValue{Union{Item,Nothing}}(nothing)
        function make_task(item::Item)::Task
            return Task(() -> item)
        end
        function make_empty_task()::Task
            return Task(() -> nothing)
        end
        function make_task_in_scope(item::Item)::Task
            return with(() -> Task(() -> nothing), TASK_ITEM => item)
        end
        function call_task_in_scope(item::Item)::Task
            return with(make_empty_task, TASK_ITEM => item)
        end
        function keep_empty_task(item::Item)
            item.other = Task(() -> nothing)
        end
        function keep_task_in_scope(item::Item, value::Item)
            with(() -> keep_empty_task(item), TASK_ITEM => value)
        end
        function start_task_in_scope(item::Item)::Task
            return with(() -> (@async nothing), TASK_ITEM => item)
        end
        function keep_task(item::Item, value::Item)
            item.other = Task(() -> value)
        end
        function fetch_item(item::Item, value::Item)::Item
            task = @async get_item(item.items, value)
            return fetch(task)::Item
        end
        function keep_by_task(item::Item, value::Item)
            task = @async begin
                item.other = value
            end
            wait(task)
        end
        """,
        [("make_task", ["Item"], "Task"), ("make_empty_task", String[], "Task"), ("make_task_in_scope", ["Item"], "Task"), ("call_task_in_scope", ["Item"], "Task"),
         ("keep_empty_task", ["Item"], ""), ("keep_task_in_scope", ["Item", "Item"], ""), ("start_task_in_scope", ["Item"], "Task"), ("keep_task", ["Item", "Item"], "")],
        [("fetch_item", ["Item", "Item"], "Item"), ("keep_by_task", ["Item", "Item"], "")], ["Task"])]

# A program has each form with this chance, so there are also programs with one form and with none.
const FORM_CHANCE = 0.4

"""
The functions of a program that can be called, each with the types of its arguments and of its result, the forms of the program, and the calls that the text of a
function can still get.
"""
mutable struct ObjectGenerator
    const random::MersenneTwister
    const functions::Vector{Tuple{String,Vector{String},String}}
    const forms::Vector{ObjectForm}
    call_count::Int
    variable_count::Int
end

has_form(generator, name) = any(form -> form.name == name, generator.forms)
list_object_types(forms) = [collect(String, OBJECT_TYPES); mapreduce(form -> form.types, vcat, forms; init = String[])]

"A random value of a type, as a text. `variables` has the type of each variable."
function make_object(generator, variables, type, depth)
    (; random) = generator
    make(other) = make_object(generator, variables, other, depth - 1)
    names = [name for (name, other) in variables if other == type]
    !isempty(names) && rand(random) < (depth > 0 ? 0.4 : 0.9) && return rand(random, names)
    callable = [callee for callee in generator.functions if callee[3] == type]
    if depth > 0 && generator.call_count > 0 && !isempty(callable) && rand(random) < 0.3
        return make_object_call(generator, variables, rand(random, callable), depth)
    end
    choice = rand(random)
    if type == "Item"
        depth <= 0 && return "Item(\"a\", Item[], nothing)"
        has_form(generator, "Ref") && rand(random) < 0.2 && return "$(make("Ref{Item}"))[]"
        choice < 0.3 && return "Item($(make("String")), $(make("Vector{Item}")), $(make(rand(random, list_object_types(generator.forms)))))"
        return choice < 0.4 ? "$(make("Both")).item" : "get_item($(make("Vector{Item}")), $(make("Item")))"
    elseif type == "Vector{Item}"
        depth <= 0 && return "Item[]"
        choice < 0.2 && return "[$(join((make("Item") for _ in 1:rand(random, 1:2)), ", "))]"
        return choice < 0.35 ? "copy($(make("Vector{Item}")))" : choice < 0.9 ? "$(make("Item")).items" : "$(make("Both")).items"
    elseif type == "Both"
        return "Both($(make("Item")), $(make("Vector{Item}")))"
    elseif type == "String"
        return depth <= 0 || choice < 0.4 ? "\"b\"" : "$(make("Item")).name"
    elseif type == "Vector{Any}"
        return depth <= 0 || choice < 0.7 ? "Any[]" : "copy($(make("Vector{Any}")))"
    elseif type == "Ref{Item}"
        return "Ref($(make("Item")))"
    elseif type == "Task"
        return depth <= 0 ? "Task(() -> nothing)" : "Task(() -> $(make("Item")))"
    end
    return "$(make("Item")).other"
end

"A call. Most of its values are variables, so two of them are often one object."
function make_object_call(generator, variables, (name, argument_types, _), depth)
    generator.call_count -= 1
    values = [make_object(generator, variables, type, rand(generator.random) < 0.6 ? 0 : depth - 1) for type in argument_types]
    startswith(name, 'k') && isdigit(last(name)) && push!(values, "depth - 1")
    return "$name($(join(values, ", ")))"
end

"The text of some random statements. A variable that a block makes is not there after the block."
function make_object_statements!(generator, variables, count, depth)
    (; random) = generator
    make(type) = make_object(generator, variables, type, rand(random, 1:3))
    # Most writes go into a variable or into what it holds, because a new value goes away after the statement.
    make_target(type) = make_object(generator, variables, type, rand(random, 0:1))
    types = list_object_types(generator.forms)
    lines = String[]
    for _ in 1:count
        if !isempty(generator.forms) && rand(random) < 0.25
            append!(lines, make_form_statement!(generator, variables, rand(random, generator.forms).name, depth))
            continue
        end
        choice = rand(random)
        if choice < 0.2
            element = rand(random, ("Item", "Any"))
            push!(lines, "push!($(make_target("Vector{$element}")), $(make(element == "Any" ? rand(random, types) : element)))")
        elseif choice < 0.4
            field, type = rand(random, (("name", "String"), ("items", "Vector{Item}"), ("other", rand(random, types))))
            push!(lines, "$(make_target("Item")).$field = $(make(type))")
        elseif choice < 0.65
            type = rand(random, types)
            names = [name for (name, other) in variables if other == type && !startswith(name, 'e')]
            # A variable of type `Any` keeps the type of its first value, which is a field.
            name = !isempty(names) && rand(random) < 0.5 ? rand(random, names) : "v$(generator.variable_count += 1)"
            push!(lines, "$name = $(make(type))")
            any(((other, _),) -> other == name, variables) || push!(variables, name => type)
        elseif choice < 0.75 && depth > 0
            body = make_object_statements!(generator, copy(variables), rand(random, 1:2), depth - 1)
            append!(lines, ["if length($(make("Vector{Item}"))) > $(rand(random, 0:1))"; body])
            rand(random) < 0.5 && append!(lines, ["else"; make_object_statements!(generator, copy(variables), rand(random, 1:2), depth - 1)])
            push!(lines, "end")
        elseif choice < 0.85 && depth > 0
            # The loop has at most 3 passes, because its body and the calls in it can add elements to the array.
            name = "e$(generator.variable_count += 1)"
            body = make_object_statements!(generator, [variables; name => "Item"], rand(random, 1:2), depth - 1)
            append!(lines, ["count$name = 0"; "for $name in $(make("Vector{Item}"))"; "count$name = count$name + 1"; "if count$name > 3"; "break"; "end"; body; "end"])
        elseif choice < 0.92 && depth > 0 && any(((_, type),) -> type == "Any", variables)
            name = rand(random, [name for (name, type) in variables if type == "Any"])
            # In the block, the variable is the value of its narrow type, so no statement of the block gives it another one.
            narrow = "e$(generator.variable_count += 1)"
            block_variables = [filter(((other, _),) -> other != name, variables); narrow => "Item"]
            append!(lines, ["if $name isa Item"; "$narrow = $name"; make_object_statements!(generator, block_variables, rand(random, 1:2), depth - 1); "end"])
        elseif generator.call_count > 0
            push!(lines, make_object_call(generator, variables, rand(random, generator.functions), 2))
        end
    end
    return lines
end

"A random statement of a form, as its lines."
function make_form_statement!(generator, variables, form, depth)
    (; random) = generator
    make(type) = make_object(generator, variables, type, rand(random, 1:3))
    # What a block gives a variable that it makes is not there after it.
    make_block(more...) = make_object_statements!(generator, [variables; more...], rand(random, 1:2), depth - 1)
    form == "Ref" && return ["$(make_object(generator, variables, "Ref{Item}", rand(random, 0:1)))[] = $(make("Item"))"]
    form == "Task" && return ["$(make_object(generator, variables, "Item", rand(random, 0:1))).other = $(make("Task"))"]
    depth > 0 || return String[]
    name = "e$(generator.variable_count += 1)"
    if form == "catch"
        throwing = rand(random) < 0.7 ? ["throw_item($(make("Item")), $(make("Item")))"] : String[]
        caught = ["if exception$name isa Carried"; "$name = exception$name.item"; make_block(name => "Item"); "end"]
        last_block = rand(random) < 0.3 ? ["finally"; make_block()] : String[]
        return ["try"; make_block(); throwing; make_block(); "catch exception$name"; caught; last_block; "end"]
    end
    rand(random) < 0.4 && return ["$name = $(rand(random, ("CURRENT", "OUTER")))[]"; "if $name isa Item"; make_block(name => "Item"); "end"]
    pairs = join(("$scoped => $(make("Item"))" for scoped in rand(random, (["CURRENT"], ["OUTER"], ["CURRENT", "OUTER"]))), ", ")
    return ["with($pairs) do"; make_block(); "end"]
end

"A random program of objects with its forms. Its function `run_objects` gets a text and gives one."
function make_object_program(random, forms = filter(_ -> rand(random) < FORM_CHANCE, OBJECT_FORMS))
    types = list_object_types(forms)
    own_functions = [("k$index", String[rand(random, types) for _ in 1:rand(random, 1:4)], rand(random, types)) for index in 1:6]
    form_functions = mapreduce(form -> form.functions, vcat, forms; init = [])
    functions = [own_functions; OBJECT_FUNCTIONS; form_functions]
    parts = [OBJECT_PROGRAM; [form.text for form in forms]]
    for (name, argument_types, result_type) in own_functions
        generator = ObjectGenerator(random, functions, forms, 2, 0)
        variables = ["a$place" => type for (place, type) in enumerate(argument_types)]
        base = make_object(ObjectGenerator(random, [], [], 0, 0), variables, result_type, 1)
        lines = make_object_statements!(generator, variables, rand(random, 1:3), 1)
        push!(parts, "function $name($(join(("a$place::$type" for (place, type) in enumerate(argument_types)), ", ")), depth::Int)::$result_type\n" *
                     "if depth <= 0\nreturn $base\nend\n$(join(lines, '\n'))\nreturn $(make_object(generator, variables, result_type, rand(random, 1:4)))\nend\n")
    end
    # Each function of the text gets one call at least.
    called_functions = [OBJECT_FUNCTIONS; form_functions; mapreduce(form -> form.run_functions, vcat, forms; init = [])]
    generator = ObjectGenerator(random, functions, forms, 12 + length(called_functions), 0)
    variables = ["text" => "String", "items" => "Vector{Item}", "item" => "Item", "others" => "Vector{Any}"]
    lines = [make_object_statements!(generator, variables, 12, 2); [make_object_call(generator, variables, callee, 1) for callee in shuffle(random, called_functions)]]
    push!(parts, "function run_objects(text::String)::String\ndepth = 3\nitems = Item[]\nitem = Item(text, items, nothing)\nothers = Any[]\n$(join(lines, '\n'))\nreturn text\nend\n")
    return (; text = join(parts, '\n'), forms)
end

"""
Run `count` random programs of objects in stock Julia, and compare what the result and the objects of the arguments hold after each call with the summaries
of the compiler. Return the calls that the check read, the results that were or held an object of an argument, the objects that something kept, the
fresh results with an object, the calls of the functions of each form, and the differences. `change!` can make the summary of each slot wrong, which shows that the
check finds a wrong one. Each program has the `given_forms`, or random ones.
"""
function compare_kept_objects(random, count; change! = nothing, given_forms = nothing)
    checked = results = kept = fresh = different = 0
    form_calls = Dict(form.name => 0 for form in OBJECT_FORMS)
    for _ in 1:count
        (; text, forms) = given_forms === nothing ? make_object_program(random) : make_object_program(random, given_forms)
        # In stock Julia, `Ref` is not a part of the program.
        program = ask_about(any(form -> form.name == "Ref", forms) ? read_library_group("reference.gl") * "\n" * text : text)
        errors = find_errors(program)
        isempty(errors) || error("$(join(errors, '\n')) in the program:\n$text")
        check = start_kept_check!((slot, result) -> list_result_objects(program, slot, result)) do slot
            summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
            change! === nothing || change!(slot, summary)
            return summary
        end
        outcome, reason, _ = run_in_julia(define_in_julia(text; is_interpreted = true, change = add_kept_check), "run_objects", "text")
        outcome == Giulia.passed || error("$reason in the program:\n$text")
        checked, results, kept, different = checked + sum(values(check.calls)), results + check.results, kept + check.kept, different + length(check.faults)
        fresh += check.fresh
        for form in forms
            form_calls[form.name] += sum(calls for (slot, calls) in check.calls if is_function_of_form(form, slot); init = 0)
        end
        isempty(check.faults) || change! !== nothing || println("The objects differ from the summary: ", join(unique(check.faults), '\n'), "\nin the program:\n$text\n")
    end
    return (; checked, results, kept, fresh, caught = form_calls["catch"], references = form_calls["Ref"], scoped = form_calls["with"], tasks = form_calls["Task"], different)
end

"Whether the method in a slot is one of the functions of a form."
is_function_of_form(form::ObjectForm, slot) = any(((name, _, _),) -> startswith(slot, "$name("), form.functions)
