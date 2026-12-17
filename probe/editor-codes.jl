# The tools of one-code-costs.jl and general-code-costs.jl. Both measure the projectured editor in Julia, to decide how
# Giulia compiles a method whose arguments have no exact type.
#
# `define_again!` gives a method of the editor one machine code for its declared types, or one for each exact type as
# Julia does. An argument with a type parameter always gets one code for each type.
#
# `add_switch!` gives a method two ways. For a known list of values of its type parameters it calls the exact code, and
# for each other list one general code, which gets the type parameters as values. Julia decides this when it compiles the
# caller, so the switch needs no test at run time. It can still cost time, because Julia then copies less code into the
# callers. So compare only two runs that have the same switches.
using ProjecturedExample, ProjecturedKernel, ProjecturedPlatform, ProjecturedKernelTest, Statistics
using ProjecturedKernel.CellModule: ReactiveCell
using ProjecturedKernel.ProjectionModule: print_document, read_intent
using ProjecturedKernel.IntentModule: Intent
using ProjecturedKernel.EventModule: KeyPress
using ProjecturedKernel.OperationModule: evaluate_operation
using ProjecturedKernel.SelectionModule: replace_selection!
using ProjecturedKernel.ReferenceModule: @reference

find_root(m::Module) = (p = parentmodule(m); p === m || p === Main ? m : find_root(p))
show_whole(x) = replace(sprint(show, x; context = :module => Core), '\t' => ' ')          # each name with its module
get_key(m::Method) = string(m.name, " ", m.file, ":", m.line, " ", show_whole(m.sig))
show_short(m::Method) = string(m.name, " ", basename(string(m.file)), ":", m.line)
function find_methods(is_wanted)                                # the table also keeps a method that was replaced
    found = Dict{String,Method}()
    Base.visit(Core.methodtable) do m
        m isa Method && is_wanted(m) && (k = get_key(m); !haskey(found, k) || found[k].primary_world < m.primary_world) && (found[k] = m)
        return true
    end
    return [found[k] for k in sort!(collect(keys(found)))]
end
has_source(m) = !(isdefined(m, :generator) && m.generator !== nothing) && isdefined(m, :source) && m.source !== nothing
is_editor_module(name) = startswith(name, "Projectured") && !endswith(name, "Test")
find_editor_methods() = find_methods(m -> is_editor_module(string(find_root(m.module))) && has_source(m))
# The functions of the library of Julia that work with arrays, dictionaries, sets and iterators of any type.
const LIBRARY_FILES = Set(split("array.jl abstractarray.jl abstractarraymath.jl arraymath.jl dict.jl abstractdict.jl set.jl " *
    "abstractset.jl iterators.jl genericmemory.jl reduce.jl reducedim.jl accumulate.jl sort.jl iddict.jl idset.jl generator.jl " *
    "subarray.jl multidimensional.jl some.jl indices.jl refpointer.jl refvalue.jl weakkeydict.jl pair.jl tuple.jl namedtuple.jl " *
    "range.jl views.jl bitarray.jl"))
find_library_methods() = find_methods(m -> find_root(m.module) === Base && m.sig isa UnionAll && basename(string(m.file)) in LIBRARY_FILES && has_source(m))

# ── one code for each method ────────────────────────────────────────────────
get_argument_types(m) = Any[Base.unwrap_unionall(m.sig).parameters...]
get_variables(m) = (v = TypeVar[]; t = m.sig; while t isa UnionAll; push!(v, t.var); t = t.body; end; v)
get_element(t) = t isa Core.TypeofVararg ? (isdefined(t, :T) ? t.T : Any) : t
is_exact_argument(t) = (t = get_element(t); t isa TypeVar || Base.has_free_typevars(t) || isconcretetype(t))
has_open_argument(m) = !all(is_exact_argument, get_argument_types(m)[2:min(end, 33)])       # one code can serve several types
function define!(m, types, variables, source, has_one_code)
    ccall(:jl_set_module_nospecialize, Cvoid, (Any, Cint), m.module, has_one_code)
    place = LineNumberNode(Int(m.line), m.file)
    ccall(:jl_method_def, Any, (Any, Ptr{Cvoid}, Any, Any), Core.svec(Core.svec(types...), Core.svec(variables...), place), C_NULL, source, m.module)
    ccall(:jl_set_module_nospecialize, Cvoid, (Any, Cint), m.module, 0)
    return nothing
end
function define_again!(m::Method, has_one_code::Bool)
    source = Base.uncompressed_ir(m); source.nospecializeinfer = has_one_code || m.nospecializeinfer
    define!(m, get_argument_types(m), get_variables(m), source, has_one_code)
end

# ── the switch between exact code and general code ──────────────────────────
struct Template{I} end; struct Exact{I} end; struct General{I} end
struct Mark; number::Int; end                                   # stands for a type parameter in a template
const SWITCHED = Method[]                                       # the number of a switch => its method
const LISTS = Any[]; const LIST_NUMBERS = Dict{Any,Int}()       # (number of the switch, value, ...) => its number
const KNOWN = Set{String}(); const USES_GENERAL = Ref(false)    # the lists of values that have exact code
const CALLS = zeros(Int, 200_000); const CALLS_POINTER = pointer(CALLS); const COUNTS_CALLS = Ref(false)
show_list(list) = string(get_key(SWITCHED[list[1]]), "\t", join(map(show_whole, list[2:end]), " | "))
function find_code(number, values)
    list = (number, values...)
    n = get!(LIST_NUMBERS, list) do; push!(LISTS, list); length(LISTS); end
    return Core.tuple(n, USES_GENERAL[] && !(show_list(list) in KNOWN))
end
@generated choose(::Val{I}, values...) where {I} = find_code(I, Any[v.parameters[1] for v in values])
@inline count_call(n) = (Core.Intrinsics.pointerset(CALLS_POINTER, Core.Intrinsics.add_int(Core.Intrinsics.pointerref(CALLS_POINTER, n, 1), 1), n, 1); nothing)

change(f, x) = (y = f(x); y !== x ? y : x isa Expr ? Expr(x.head, Any[change(f, a) for a in x.args]...) :
    x isa Core.ReturnNode && isdefined(x, :val) ? Core.ReturnNode(change(f, x.val)) :
    x isa Core.GotoIfNot ? Core.GotoIfNot(change(f, x.cond), x.dest) : x isa Core.NewvarNode ? Core.NewvarNode(change(f, x.slot)) : x)
# The body gets one argument more, and `count` values of type parameters when it is the general code.
function add_arguments(source, count)
    source = copy(source)
    move(x) = x isa Core.SlotNumber ? Core.SlotNumber(x.id + 1 + count) : count > 0 && x isa Expr && x.head === :static_parameter ? Core.SlotNumber(x.args[1] + 1) : x
    source.code = Any[change(move, s) for s in source.code]
    source.slotnames = vcat(:code, [Symbol("type", i) for i in 1:count], source.slotnames)
    source.slotflags = vcat(fill(0x08, 1 + count), source.slotflags); source.nargs += 1 + count
    return source
end
wrap(t, sig) = t isa Core.TypeofVararg ? (isdefined(t, :T) ? Vararg{wrap(t.T, sig)} : t) : Base.has_free_typevars(t) ? Base.rewrap_unionall(t, sig) : t
# A call of C needs its types when it is compiled, so such a method has no general code here.
mentions(a) = a isa TypeVar || a isa Core.SimpleVector && any(mentions, a) || a isa Type && Base.has_free_typevars(a) || a isa Expr && (a.head === :static_parameter || any(mentions, a.args))
calls_c(x) = x isa Expr && (x.head in (:foreigncall, :cfunction) && any(mentions, x.args) || any(calls_c, x.args))
# `adds_parameters`: each argument with an abstract type first gets a type parameter of its own.
function add_switch!(m::Method, adds_parameters::Bool)
    types = get_argument_types(m); declared = copy(types); variables = get_variables(m); source = Base.uncompressed_ir(m)
    any(t -> t isa Core.TypeofVararg && isdefined(t, :N), types) && return false
    any(calls_c, source.code) && return false
    adds_parameters && for i in 2:length(types)
        t = types[i]; (t isa Core.TypeofVararg || is_exact_argument(t) || t <: Type) && continue
        push!(variables, TypeVar(Symbol("A", i), t)); types[i] = variables[end]
    end
    isempty(variables) && return false
    push!(SWITCHED, m); number = length(SWITCHED); count = length(variables)
    define!(m, Any[Exact{number}, types...], variables, add_arguments(source, 0), false)
    general = add_arguments(source, count); general.nospecializeinfer = true
    define!(m, Any[General{number}, fill(Any, count)..., (wrap(t, m.sig) for t in declared)...], TypeVar[], general, true)
    names = [Symbol("a", i) for i in 2:length(types)]; formal = Any[m.isva && n == names[end] ? Expr(:..., n) : n for n in names]
    template = Main.eval(quote
        function (self::Template{$number})($(formal...))
            n = choose($(Val(number)), $([:(Val{$(Mark(j))}()) for j in 1:count]...))
            $(COUNTS_CALLS[] ? :(count_call(Core.getfield(n, 1))) : nothing)
            Core.getfield(n, 2) ? General{$number}()($([Mark(j) for j in 1:count]...), self, $(formal...)) : Exact{$number}()(self, $(formal...))
        end
        which(Template{$number}(), $(Tuple{Any[m.isva && n == names[end] ? Vararg{Any} : Any for n in names]...}))
    end)
    body = Base.uncompressed_ir(template); body.propagate_inbounds = source.propagate_inbounds
    body.code = Any[change(x -> x isa Mark ? Expr(:static_parameter, x.number) : x, s) for s in body.code]
    define!(m, types, variables, body, false)
    return true
end

# ── what is measured ────────────────────────────────────────────────────────
# Hardware counters of this thread, without the system. The count of the instructions does not depend on other work. They
# need `sysctl kernel.perf_event_paranoid=1`.
function open_counter(kind)
    a = zeros(UInt8, 112); p = pointer(a)
    GC.@preserve a begin
        unsafe_store!(Ptr{UInt32}(p + 4), UInt32(112)); unsafe_store!(Ptr{UInt64}(p + 8), UInt64(kind)); unsafe_store!(Ptr{UInt64}(p + 40), UInt64(3) << 5)
        file = ccall(:syscall, Clong, (Clong, Ptr{UInt8}, Cint, Cint, Cint, Culong), 298, a, 0, -1, -1, 0)
    end
    file < 0 && error("no counter: ", Base.Libc.strerror())
    return Cint(file)
end
const COUNTERS = (open_counter(1), open_counter(0)); const COUNT = Ref{UInt64}(0)
@noinline read_counter(i) = (ccall(:read, Cssize_t, (Cint, Ptr{UInt64}, Csize_t), COUNTERS[i], COUNT, 8) == 8 || error("read"); Int(COUNT[]))
read_counters() = (instructions = read_counter(1), cycles = read_counter(2), time = Int(time_ns()))
get_example(name) = only(filter(e -> e.name == name, collect(ProjecturedExample.domain_examples)))
function read_all(root)                                         # reads each cell of the printed document, as a paint does
    seen = IdDict{Any,Nothing}(); work = Any[root]
    while !isempty(work)
        x = pop!(work)
        (x === nothing || x isa Union{Number,AbstractString,Symbol,Type,Module,Function,AbstractDict,WeakRef,Ptr} || isbits(x)) && continue
        haskey(seen, x) && continue; seen[x] = nothing
        if x isa ReactiveCell; push!(work, x[])
        elseif x isa AbstractArray; for i in eachindex(x); isassigned(x, i) && push!(work, x[i]); end
        else for i in 1:nfields(x); isdefined(x, i) && push!(work, getfield(x, i)); end; end
    end
end
mutable struct Host; document::Any; iomap::Any; projection::Any; end
function open_json()
    e = get_example("json"); document = e.document; projection = e.projection
    replace_selection!(document, @reference(document, entries[1].value.value{2}))
    host = Host(document, print_document(projection, document), projection); read_all(host.iomap.output)
    return host
end
# From the key to the complete new print, without a window. The walk over the print is measured again and taken off.
function press_key!(host)
    a = read_counters()
    operation = read_intent(host.projection, nothing, Intent(KeyPress('x'; time = 0.0)), host.iomap).operation
    operation === nothing && error("the key gives no operation")
    evaluate_operation(host, operation); host.iomap = print_document(host.projection, host.document)
    read_all(host.iomap.output); b = read_counters(); read_all(host.iomap.output); c = read_counters()
    return map((a, b, c) -> 2b - a - c, a, b, c)
end
print_xml() = (e = get_example("xml"); a = read_counters(); read_all(print_document(e.projection, e.document).output); map(-, read_counters(), a))
show_median(name, v) = println(rpad(name, 24), join([string(round(median(getfield.(v, k)) / 1e6; digits = 1), " ", u) for (k, u) in (:instructions => "M instructions", :cycles => "M cycles", :time => "ms")], ", "))
function measure()
    t = time(); host = open_json(); press_key!(host); println("first print and first key ", round(time() - t; digits = 1), " s")
    for _ in 1:150; press_key!(host); end; GC.gc()
    show_median("a key press, JSON", [press_key!(host) for _ in 1:200])
    for _ in 1:5; print_xml(); end; GC.gc(); show_median("open and print, XML", [print_xml() for _ in 1:20]); flush(stdout)
end
