# Writes the live values of the projectured editor into files: the type of each value, its size, and the values that it points to.
# `search-memory.c` puts them into its memory and searches them.
#
# Run in the folder of projectured-julia, with the compiled packages:
#   julia --startup-file=no --compiled-modules=existing --project=environment/all <path>/write-live-values.jl <folder for the files> [<count of the other documents, 50>]
# It needs about half a minute and 3 GB of memory.
#
# The walk starts at the open documents with their prints, and reads the memory of each value, as the collector of Julia does. Types,
# methods, modules and symbols are no data in Giulia, so the walk stops there. A value gets the form that it has in Giulia: an array
# is a struct of 24 bytes that points to its elements, and a value without fields needs no memory.
#
# The collector is off between the walks. So a value whose address is in the second walk and not in the first was made by the keys between them. A
# third walk before the last key shows what this key made.
# A file holds, as numbers of 4 bytes: the count of the types, of the values, of the pointers and of the roots; for each type its kind,
# its size, its count of pointers, and their places in words; for each value its type, its count of elements, and its age (bit 0: new,
# bit 1: a constant that the package file holds, bit 2: made by the last key); the pointers of all values, as numbers of values; and the numbers of the values in the order of
# their addresses in Julia. A second file, `<name>.types`, has one line for each type: its count of values, its memory in bytes, and its name in Julia.
include("editor-codes.jl")

const STRUCT, ELEMENTS, TEXT, WEAK = 0, 1, 2, 3
struct TypeForm; kind::Int; size::Int; places::Vector{Int}; type::DataType; end    # places of the pointers, in words from 0
struct Graph
    types::Vector{TypeForm}; type_numbers::Dict{Any,Int}; numbers::Dict{UInt,Int32}; addresses::Vector{UInt}
    value_types::Vector{Int32}; counts::Vector{Int32}; pointers::Vector{Int32}; first_pointers::Vector{Int}; sizes::Vector{Int}
end
Graph() = Graph(TypeForm[], Dict{Any,Int}(), Dict{UInt,Int32}(), UInt[], Int32[], Int32[], Int32[], Int[], Int[])

read_word(address, word = 0) = unsafe_load(Ptr{UInt}(address), word + 1)
read_type(address) = ccall(:jl_typeof, Any, (Ptr{Cvoid},), Ptr{Cvoid}(address))::DataType
is_in_image(address) = ccall(:jl_object_in_image, UInt8, (Ptr{Cvoid},), Ptr{Cvoid}(address)) != 0

struct Layout; size::UInt32; field_count::UInt32; pointer_count::UInt32; first::Int32; alignment::UInt16; flags::UInt16; end
function read_layout(T::DataType)                              # the size, the places of the pointers, and whether an element is a pointer
    address = UInt(getfield(T, :layout)); layout = unsafe_load(Ptr{Layout}(address)); width = (layout.flags >> 1) & 3
    is_pointer = (layout.flags >> 3) & 1 == 1
    (width == 3 || layout.first < 0) && return Int(layout.size), Int[], is_pointer   # no pointers inside, or a layout that only C knows
    start = address + sizeof(Layout) + (2 << width) * layout.field_count
    N = (UInt8, UInt16, UInt32)[width + 1]
    places = Int[unsafe_load(Ptr{N}(start), i) for i in 1:layout.pointer_count]
    return Int(layout.size), places, is_pointer
end

const NO_DATA = Union{Type,TypeVar,Core.TypeName,Module,Method,Core.MethodInstance,Core.CodeInstance,Core.CodeInfo,Symbol,Task,Core.MethodTable,Core.MethodCache}
is_no_data(T) = T <: NO_DATA || T === Core.TypeMapEntry || T === Core.TypeMapLevel || (Base.issingletontype(T) && !(T <: GenericMemory))

function find_type!(graph, T)
    return get!(graph.type_numbers, T) do
        size, places, is_pointer = T === String || T === Core.SimpleVector ? (0, Int[], false) : read_layout(T)
        form = T === String ? TypeForm(TEXT, 1, places, T) :
            T === Core.SimpleVector ? TypeForm(ELEMENTS, 8, [0], T) :
            T === WeakRef ? TypeForm(WEAK, 8, [0], T) :
            T <: GenericMemory ? TypeForm(ELEMENTS, is_pointer ? 8 : size, is_pointer ? [0] : places, T) :
            T <: Array ? TypeForm(STRUCT, 24, [0], T) : TypeForm(STRUCT, size, places, T)
        push!(graph.types, form); length(graph.types)
    end
end

function add_value!(graph, address)                            # the number of the value, or 0 when it is no data
    address == 0 && return Int32(0)
    number = get(graph.numbers, address, Int32(-1)); number >= 0 && return number
    T = read_type(address)
    is_no_data(T) && return (graph.numbers[address] = Int32(0))
    type = find_type!(graph, T)
    count = T === String || T === Core.SimpleVector || T <: GenericMemory ? Int(read_word(address)) : 1
    push!(graph.addresses, address); push!(graph.value_types, type); push!(graph.counts, count)
    return graph.numbers[address] = Int32(length(graph.addresses))
end

function walk!(graph, roots)
    weak = Int[]
    foreach(root -> add_value!(graph, UInt(ccall(:jl_value_ptr, Ptr{Cvoid}, (Any,), root))), roots)
    value = 0
    while (value += 1) <= length(graph.addresses)              # the values in the order in which the walk finds them
        address, form, count = graph.addresses[value], graph.types[graph.value_types[value]], Int(graph.counts[value])
        push!(graph.first_pointers, length(graph.pointers))
        push!(graph.sizes, form.kind == STRUCT || form.kind == WEAK ? form.size : 8 + count * form.size)
        if form.kind == WEAK
            push!(weak, value); push!(graph.pointers, 0)
        elseif form.kind == STRUCT
            places = form.type <: Array ? [1] : form.places    # the second word of an array is its memory
            for place in places; push!(graph.pointers, add_value!(graph, read_word(address, place))); end
        elseif form.kind == ELEMENTS && !isempty(form.places)
            start = form.type === Core.SimpleVector ? address + 8 : UInt(read_word(address, 1))
            for i in 0:count-1, place in form.places; push!(graph.pointers, add_value!(graph, read_word(start + i * form.size, place))); end
        end
    end
    for value in weak                                          # only a value that something else holds
        graph.pointers[graph.first_pointers[value]+1] = get(graph.numbers, read_word(graph.addresses[value]), Int32(0))
    end
    return graph
end

get_memory(graph, value) = 8 + (graph.sizes[value] + 7) & -8     # with the 8 bytes before each value
function report(name, graph, old, before_last)
    bytes = sum(v -> get_memory(graph, v), eachindex(graph.sizes)); constants = findall(is_in_image, graph.addresses); new = findall(a -> !haskey(old, a), graph.addresses)
    println(name, ": ", length(graph.sizes), " values, ", to_megabytes(bytes), " MB, ", length(graph.pointers), " places of pointers with ", count(>(0), graph.pointers),
            " pointers; constants of the packages: ", length(constants), " values, ", to_megabytes(sum(v -> get_memory(graph, v), constants; init = 0)),
            " MB; made by the last keys: ", length(new), " values, ", to_megabytes(sum(v -> get_memory(graph, v), new; init = 0)), " MB, ", count(a -> !haskey(before_last, a), graph.addresses), " of them by the last one; largest value ", maximum(graph.sizes), " bytes")
    memory = zeros(Int, length(graph.types)); counts = zero(memory)
    for v in eachindex(graph.sizes); t = graph.value_types[v]; memory[t] += get_memory(graph, v); counts[t] += 1; end
    for t in partialsortperm(memory, 1:min(8, length(memory)); rev = true); println("    ", lpad(to_megabytes(memory[t]), 6), " MB ", lpad(counts[t], 8), " ", first(string(graph.types[t].type), 110)); end
    flush(stdout)
end
to_megabytes(bytes) = round(bytes / 2^20; digits = 1)

function write_graph(path, graph, root_count, old, before_last)
    open(path, "w") do file
        put(numbers...) = foreach(n -> write(file, UInt32(n)), numbers)
        put(length(graph.types), length(graph.sizes), length(graph.pointers), root_count)
        for form in graph.types; put(form.kind, form.size, length(form.places), form.places...); end
        for v in eachindex(graph.sizes); put(graph.value_types[v] - 1, graph.counts[v], !haskey(old, graph.addresses[v]) + 2is_in_image(graph.addresses[v]) + 4 * !haskey(before_last, graph.addresses[v])); end
        write(file, reinterpret(UInt32, graph.pointers)); write(file, UInt32.(sortperm(graph.addresses)))
    end
end
function write_types(path, graph)
    memory = zeros(Int, length(graph.types)); counts = zero(memory)
    for v in eachindex(graph.sizes); t = graph.value_types[v]; memory[t] += get_memory(graph, v); counts[t] += 1; end
    open(path, "w") do file
        for t in eachindex(graph.types); println(file, counts[t], '\t', memory[t], '\t', graph.types[t].type); end
    end
end

find_numbers(roots) = walk!(Graph(), roots).numbers
function measure_state(name, roots, hosts, key_count)
    GC.gc(); GC.gc(); GC.enable(false)
    old = find_numbers(roots); for _ in 2:key_count; foreach(press_key!, hosts); end
    before_last = find_numbers(roots); foreach(press_key!, hosts)
    graph = walk!(Graph(), roots)
    report(name, graph, old, before_last); write_graph(joinpath(ARGS[1], name * ".values"), graph, length(roots), old, before_last)
    write_types(joinpath(ARGS[1], name * ".types"), graph)
    GC.enable(true)
end

# Each constant of the packages of the editor that is data, without the examples. In Giulia, such a value is a part of the program, or the program makes it at its start.
function find_constants()
    constants = Any[]; modules = Set{Module}(filter(m -> is_editor_module(string(m)) && string(m) != "ProjecturedExample", collect(values(Base.loaded_modules)))); work = collect(modules)
    while !isempty(work)
        m = pop!(work)
        for name in names(m; all = true)
            (isdefined(m, name) && isconst(m, name)) || continue
            x = getglobal(m, name)
            x isa Module && (parentmodule(x) === m && !(x in modules) && (push!(modules, x); push!(work, x)); continue)
            (x isa NO_DATA || Base.issingletontype(typeof(x))) || push!(constants, x)
        end
    end
    return constants
end

host = open_json(); for _ in 1:100; press_key!(host); end
GC.gc(); GC.gc()                                               # `Base.summarysize` follows a weak reference, also to a dead value
println("the document and its print, as `Base.summarysize` counts: ", to_megabytes(Base.summarysize(host; exclude = NO_DATA)), " MB")
measure_state("one-document", Any[host], [host], 54)
const OTHERS = length(ARGS) > 1 ? parse(Int, ARGS[2]) : 50
others = [open_json() for _ in 1:OTHERS]
measure_state(string(OTHERS + 1, "-documents"), Any[host; others], [host], 54)
others = nothing
constants = find_constants(); println(length(constants), " constants of the editor")
measure_state("one-document-with-constants", Any[host; constants], [host], 54)
