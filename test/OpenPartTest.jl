# The use of a name when the value can be a struct or a tuple with names, and only the run knows which one: `layout.by_key`, `getproperty(layout, name)`,
# `getfield(layout, name)`, `hasproperty(layout, name)`, `propertynames(layout)` and `keys(layout)`. Each call is compared with stock Julia.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText")

# The library for Giulia. Stock Julia has its own functions.
const PART_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]), "\n")

# The fields with one name have different types here, so each use of such a name has the type `Any`.
const PART_STRUCTS = """
    abstract type Layout end
    mutable struct Knot
        number::Int
    end
    struct Gather <: Layout
        spans::Vector{Any}
        by_key::Dict{Any,Any}
        size::Int
    end
    mutable struct Plain
        by_key::Int
        size::String
        spans::Int
        inner::Any
        knot::Any
        text::Any
    end
    # The same value, for a caller that does not know its type.
    function hide(value)::Any
        return value
    end
    """

# With this struct, each use of a property of a value of the type `Any` can call an own method, as in the editor.
const OWN_STRUCT = """
    struct Cell
        content::Any
    end
    struct Sheet <: Layout
        size::Cell
        child_iomaps::Cell
    end
    function Base.getproperty(sheet::Sheet, name::Symbol)
        return getfield(sheet, name).content
    end
    """

const PART_FUNCTIONS = TEXT_FUNCTIONS * """
    @noinline function get_size(layout)
        return layout.size
    end
    @noinline function get_spans(layout)
        return layout.spans
    end
    @noinline function get_inner(layout)
        return layout.inner
    end
    @noinline function get_any(layout, name::Symbol)
        return getproperty(layout, name)
    end
    @noinline function read_any(layout, name)
        return getfield(layout, name)
    end
    @noinline function get_either(layout::Union{Nothing,Layout,NamedTuple})
        return layout.size
    end
    @noinline function find_entry(layout, key)
        return get(layout.by_key, key, nothing)
    end
    function show_type(value)
        return string(value, " ", typeof(value))
    end
    function add_sizes(layouts)
        total = 0
        for layout in layouts
            if hasproperty(layout, :size) && layout.size isa Int
                total = total + layout.size
            end
        end
        return total
    end
    function collect_names(; options...)
        found = Any[]
        for name in keys((; options...))
            push!(found, name)
        end
        return found
    end
    # As `copy_document_fields` of the editor: a name that the struct does not have throws.
    function check_names(node; replacements...)
        changes = (; replacements...)
        field_names = fieldnames(typeof(node))
        for name in keys(changes)
            if !(name in field_names)
                throw(ArgumentError(string("no field ", name)))
            end
        end
        return length(changes)
    end
    function list_names(value)
        found = Any[]
        for name in propertynames(value)
            push!(found, name)
        end
        return found
    end
    # The part is the same object, also after a search for free memory.
    function keep_parts(count::Int)
        knot = Knot(5)
        layouts = Any[]
        for index in 1:count
            push!(layouts, (size = index, inner = (knot = knot, text = string("text ", index)), spans = Any[index]))
        end
        GC.gc()
        total = 0
        for layout in layouts
            layout.inner.knot.number = layout.inner.knot.number + 1
            total = total + layout.size + length(layout.spans) + length(layout.inner.text)
        end
        return string(total, " ", knot.number, " ", get_inner(layouts[1]).knot === knot)
    end
    """

const NAMED_VALUE = "(size = 3, by_key = Dict{Any,Any}(:a => 5), spans = Any[1, \"b\"])"
const READ_CALLS = [
    "show_type(get_size(hide((size = 3,))))", "show_type(get_size(hide((width = 1, size = 2.5))))", "show_type(get_size(hide((size = UInt8(7), b = 1))))", "show_type(get_size(hide((size = 'c',))))",
    "show_type(get_size(hide((size = nothing,))))", "show_type(get_size(hide((size = :name,))))", "show_type(get_size(hide((size = \"text\",))))", "show_type(get_size(hide((size = true, a = 1.5f0))))",
    "string(get_size(hide((size = (1, 2),))))", "string(get_size(hide((size = (a = 1, b = \"b\"),))))", "string(get_size(hide((size = (;),))))", "get_size(hide((size = Any[1, 2],)))[2]",
    "get_size(Gather(Any[], Dict{Any,Any}(), 8)) + 1", "get_size(Plain(1, \"plain\", 4, 5, 6, 7))", "get_size($NAMED_VALUE) + 1", "length(get_spans($NAMED_VALUE))", "get_inner(hide((inner = (inner = 4,),))).inner",
    "get_either(Gather(Any[], Dict{Any,Any}(), 9))",
    "find_entry(Gather(Any[], Dict{Any,Any}(:a => 1), 1), :a)", "find_entry($NAMED_VALUE, :a)", "find_entry($NAMED_VALUE, :b) === nothing",
    "get_any($NAMED_VALUE, :size)", "get_any(hide((a = 1, bc = 2.5)), :bc)", "get_any(Plain(1, \"plain\", 4, 5, 6, 7), :size)", "getproperty(hide((a = 1, size = 2)), :size)",
    "read_any($NAMED_VALUE, :size)", "read_any(hide((a = 1, bc = 2.5)), :bc)", "read_any(hide((a = 1, bc = 2.5)), 2)", "getfield(hide((a = 1, size = 2)), :size)", "getfield(hide((a = 1, size = 2)), hide(:a))",
    "add_sizes(Any[(size = 1,), Plain(1, \"plain\", 4, 5, 6, 7), (width = 5,), (size = \"text\",), Gather(Any[], Dict{Any,Any}(), 7)])", "keep_parts(100)"]
const NAME_CALLS = [
    "hasproperty(hide((a = 1, bc = 2)), :bc)", "hasproperty(hide((a = 1, bc = 2)), :b)", "hasproperty(hide((;)), :a)", "hasproperty(hide((a = 1,)), hide(:a)::Symbol)", "hasproperty(hide(Knot(1)), :number)",
    "string(propertynames(hide((a = 1, bc = 2.5))))", "string(propertynames(hide((;))))", "propertynames(hide((a = 1,))) === (:a,)", "propertynames(hide(Knot(1))) === (:number,)", "string(list_names(hide((b = 1, a = 2))))",
    "string(list_names((b = 1, a = 2)))", "string(list_names(hide((;))))", "length(propertynames(hide((a = 1, b = 2, c = 3))))",
    "keys((a = 1, b = 2)) === (:a, :b)", "string(keys((;)))", "string(keys(hide((a = 1, b = \"x\"))))", "keys(hide((a = 1, b = \"x\")))[2] === :b", "string(keys(hide((;))))", "string(collect_names(; a = 1, b = \"x\"))",
    "string(collect_names())", "string(collect_names(; hide((b = 1, a = 2))...))", "check_names(Knot(1); number = 5)", "check_names(Knot(1))", "string(length(keys(Dict(:a => 1))))"]
# Each of these uses has the type `Any` only in a program with an own `getproperty`: the names are in no other struct, or all structs that the value can be have one type for them.
const OWN_CALLS = ["get_either((size = 6,))", "get_either((size = \"text\",))", "get_children((child_iomaps = Any[\"a\", \"b\"],))[2]", "get_children(Sheet(Cell(4), Cell(5)))", "get_size(Sheet(Cell(4), Cell(5)))", "get_indentation(hide((indentation = 4, width = 1)))",
                   "get_either(Sheet(Cell(\"sheet\"), Cell(5)))", "get_any(Sheet(Cell(4), Cell(5)), :child_iomaps)", "hasproperty(Sheet(Cell(4), Cell(5)), :size)"]
const OWN_FUNCTIONS = """
    @noinline function get_children(iomap)
        return iomap.child_iomaps
    end
    @noinline function get_indentation(style)
        return style.indentation
    end
    """

"The calls whose result is not that of stock Julia."
function find_part_differences(program, calls; copy_limit = Compiler.COPY_LIMIT)
    text, runs = make_call_program(program, ["string($call)" for call in calls])
    @test find_errors(ask_about(PART_LIBRARY * text)) == []
    return [calls[parse(Int, chopprefix(call, "run_"))] => (expected, result.text) for ((call, _), expected, result) in find_differences(text, runs; known_text = PART_LIBRARY, copy_limit)]
end

@testset "a use of a name takes a tuple with names, copies of small functions: $has_copies" for has_copies in (true, false)
    copy_limit = has_copies ? Compiler.COPY_LIMIT : 0
    @test find_part_differences(PART_STRUCTS * PART_FUNCTIONS, [READ_CALLS; NAME_CALLS]; copy_limit) == []
    @test find_part_differences(PART_STRUCTS * OWN_STRUCT * PART_FUNCTIONS * OWN_FUNCTIONS, [READ_CALLS; NAME_CALLS; OWN_CALLS]; copy_limit) == []
end

@testset "a name that the tuple does not have throws, and a question about the names of a tuple without names ends the run" begin
    wrong_calls = ["get_size(hide((a = 1, b = 2)))", "get_any((a = 1, b = 2), :size)", "read_any((a = 1, b = 2), :size)", "getfield(hide((a = 1, b = 2)), :size)", "get_size(hide((;)))", "get_any((;), :size)",
                   "get_size(hide((1, 2)))", "get_any((1, \"a\"), :size)"]
    no_names = "takes no tuple in the place of an open type; test it with `isa` first"
    cases = ["hasproperty(hide((1, 2)), :size)" => "`hasproperty` $no_names", "propertynames(hide((1, 2)))" => "`propertynames` $no_names"]
    catches = """
        function take(compute)
            try
                return string(compute())
            catch exception
                if exception isa FieldError
                    return string(exception.type, " has no ", exception.field)
                end
                return "a catch"
            end
        end
        """
    for structs in (PART_STRUCTS, PART_STRUCTS * OWN_STRUCT)
        @test find_part_differences(structs * PART_FUNCTIONS * catches, ["take(() -> $call)" for call in wrong_calls]) == []
        text, runs = make_call_program(structs * PART_FUNCTIONS * catches, ["take(() -> $call)" for (call, _) in cases])
        results = run_calls(compile_program(PART_LIBRARY * text), runs)
        @test [first(pair) => result.text for (pair, result) in zip(cases, results)] == cases
        @test all(result -> result.outcome == Giulia.stopped, results)
    end
end

# With one type for all fields of the name, the code of the use expects this type.
@testset "a use whose type is that of the fields takes no tuple with names" begin
    structs = "struct Label\n size::Int\n note::Union{Nothing,Int}\nend\nfunction hide(value)::Any\n return value\nend\n"
    text, runs = make_call_program(TEXT_FUNCTIONS * structs, ["string($use)" for use in ("hide((size = 1,)).size", "hide((note = \"a\",)).note", "getfield(hide((note = \"a\",)), :note)")])
    results = run_calls(compile_program(text), runs)
    @test [result.text for result in results] == ["the value is a tuple with names; test it with `isa NamedTuple` before the use of its part $name" for name in ("size", "note", "note")]
end

@testset "the facts of these uses say where their code takes memory" begin
    text, _ = make_call_program(PART_STRUCTS * PART_FUNCTIONS, ["string($call)" for call in [READ_CALLS; NAME_CALLS]])
    @test find_memory_differences(ask_about(PART_LIBRARY * text)) == []
end
