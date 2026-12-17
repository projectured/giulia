# One real use of each of the 32 macros of the projectured editor, as it is today and in the form of the plan: a call
# that contains only ordinary code. Each entry says what the macro asks of the main program and which names it makes.
#
# The check reads the sources of the editor with the parser of Julia. For each new form it tests this:
#   the text of today is in the sources, and the new form is one call of the same macro;
#   each name is a variable or a definition of the call, a thing of the editor or of Julia, or one of the listed NEW things;
#   each field `object.field` has an object of a known type, and this type or a macro of it has the field;
#   each name that the macro makes today, and that other code uses, is written in the call or is a made field.
# Run in the folder of projectured-julia: julia --startup-file=no <path>/real-macros.jl

# Functions that the new forms need and that the editor has only as syntax of a macro.
const NEW = Dict(
    :get_position => "the place between two characters or elements, today `value{0}`",
    :get_field => "a field whose name is a value, today `field(e)`",
    :get_printed_part => "a part that a projection printed, today `proj(p, inner)`",
    :at => "a place and the rest of the path after it, today `P.rest...` and `P.^(rest)`")

# `folder` is where the text of today is, `asks` the questions about the main program, `around` the variables of the
# code around the call with their types, and `makes` the names that other code uses.
struct Entry; name::Symbol; folder::String; today::String; new::String; asks::Vector{Pair{Symbol,Symbol}}; makes::Vector{Pair{Symbol,Symbol}}; around::Dict{Symbol,Any}; note::String; end
const ENTRIES = Entry[]
const NONE = Pair{Symbol,Symbol}[]
add(name, today, new; folder = "source", asks = NONE, makes = NONE, around = NONE, note = "") = push!(ENTRIES, Entry(name, folder, strip(today), strip(new), asks, makes, Dict{Symbol,Any}(around), note))

# ── structs ─────────────────────────────────────────────────────────────────
add(:document, raw"""
@document struct JsonObjectEntry <: JsonDocument
    key::String
    value::Document
end
""", raw"""
@document struct JsonObjectEntry <: JsonDocument
    key::String
    value::Document
end
"""; makes = [:selection => :field, :mouse_target => :field], note = "the same text; `MCCellVector` and the other names of layouts are definitions in the call when other code uses them")
add(:projection, raw"""
@projection UntrackedCell struct JsonNullToSyntaxLeaf
    style::StyleText = get_json_style(nothing, :null_text)
end
""", raw"""
@projection UntrackedCell struct JsonNullToSyntaxLeaf
    style::StyleText = get_json_style(nothing, :null_text)
end
"""; note = "the same text; the macro adds the supertype `Projection`")
add(:iomap, raw"""
@iomap struct FocusCyclingIoMap
    projection::Any
    input::Any
    output::Any
    child_iomap::Any
end
""", raw"""
@iomap struct FocusCyclingIoMap
    projection::Any
    input::Any
    output::Any
    child_iomap::Any
end
"""; note = "the same text")
add(:cell_struct, raw"""
@cell_struct struct TextSpanReferenceStep <: ReferenceStep
    start::Int
    stop::Int
end
""", raw"""
@cell_struct struct TextSpanReferenceStep <: ReferenceStep
    start::Int
    stop::Int
end
"""; note = "the same text")
add(:settings, raw"""
@settings struct HistorySettings
    "Undo steps: the most steps that each history keeps."
    undo_capacity::Int = 100 in 10:10000
end
""", raw"""
@settings struct HistorySettings
    "Undo steps: the most steps that each history keeps."
    undo_capacity::Int = 100 in 10:10000
end
"""; asks = [:name => :HistorySettings], makes = [:selection => :field, :mouse_target => :field, :is_used => :field],
    note = "the same text; `name(thing)` gives the text \"history\" of a settings file")
add(:theme, raw"""
@theme struct TaskTheme
    "The width and the height of a button of a pane of tasks: Run all, Stop, Run again."
    button_size::ControlSize = ControlSize(Point2D(0, 30))
""", raw"""
@theme begin
    struct TaskTheme
        "The width and the height of a button of a pane of tasks: Run all, Stop, Run again."
        button_size::ControlSize = ControlSize(Point2D(0, 30))
    end
    struct ScaledTaskTheme end
    function get_task_style end
end
"""; asks = [:name => :TaskTheme], makes = [:ScaledTaskTheme => :name, :get_task_style => :name, :selection => :field, :mouse_target => :field, :theme => :field, :appearance => :field],
    note = "`name(field)` gives the text of a theme that a person edits")
add(:content_view, raw"""
@content_view SyntaxNode struct SyntaxNodeView <: ContentView
    collapsed::Bool = false
end
""", raw"""
@content_view SyntaxNode struct SyntaxNodeView <: ContentView
    collapsed::Bool = false
end
"""; asks = [:content => :SyntaxNode], makes = [:viewed => :field, :children => :copy, :selection => :field, :mouse_target => :field],
    note = "the same text; the field `children` of the view is the field of `SyntaxNode` with its number")
add(:domain, raw"""
@domain Json
""", raw"""
@domain begin
    abstract type JsonDocument <: Document end
    struct JsonNothing <: JsonDocument end
    struct JsonInsertion <: JsonDocument
        value::String = ""
    end
end
"""; asks = [:name => :JsonDocument], makes = [:JsonDocument => :name, :JsonNothing => :name, :JsonInsertion => :name, :value => :name, :selection => :field, :mouse_target => :field],
    note = "`name(thing)` gives the texts that a person reads")
add(:document_preset, raw"""
@document_preset dm_cell_document [C]
""", raw"""
macro dm_cell_document(definition)
    return quote
        @document [:C] $definition
    end
end
"""; folder = "test", note = "no use in the source; it is an ordinary macro of the macro program, so the macro is not needed")

# ── methods for a type ──────────────────────────────────────────────────────
add(:_printer_only, raw"""
@_printer_only WidgetIconToGraphicsCanvas
""", raw"""
@_printer_only WidgetIconToGraphicsCanvas
"""; note = "the same text")
add(:forward_protocol, raw"""
@forward_protocol [Base.length, Base.isempty, Base.firstindex,
                   Base.lastindex, Base.eachindex] on CellVector to elements
""", raw"""
@forward_protocol [length, isempty, firstindex, lastindex, eachindex] (list::CellVector) -> list.elements
""")
add(:forward_vector_protocol, raw"""
@forward_vector_protocol on JsonArray to elements
""", raw"""
@forward_vector_protocol (array::JsonArray) -> array.elements
""")
add(:adapt_map_protocol, raw"""
@adapt_map_protocol on JsonObject to entries with JsonObjectEntry(key, value)
""", raw"""
@adapt_map_protocol (object::JsonObject) -> object.entries (entry::JsonObjectEntry) -> entry.key (entry::JsonObjectEntry) -> entry.value
""")
add(:insertion, raw"""
@insertion JsonArray       = @selected JsonArray([JsonInsertion()]) elements[1]
""", raw"""
@insertion JsonArray @selected JsonArray([JsonInsertion()]) (array::JsonArray) -> array.elements[1]
""")
add(:command, raw"""
@command ReachPaneToolCommand(type::Type, make::Function) "Show the tool"
""", raw"""
@command struct ReachPaneToolCommand
    type::Type
    make::Function
end "Show the tool"
"""; makes = [:ReachPaneToolCommand => :name, :type => :name, :make => :name])
add(:gestures, raw"""
@gestures JsonDocument begin
    when(_json_replaceable(doc, sel))
    KeyPress('n') => "Replace with null"   => replace_selected_document(doc, @selected JsonNull())
    KeyPress('f') => "Replace with false"  => replace_selected_document(doc, make_insertion_document(JsonBool))
    KeyPress('t') => "Replace with true"   => replace_selected_document(doc, @selected JsonBool(true))
    KeyPress('"') => "Replace with a string" => replace_selected_document(doc, make_insertion_document(JsonString))
    KeyPress('[') => "Replace with an array" => replace_selected_document(doc, make_insertion_document(JsonArray))
    KeyPress(':') => "Replace with an object entry" => replace_selected_document(doc, make_insertion_document(JsonObjectEntry))
    KeyPress('{') => "Replace with an object" => replace_selected_document(doc, make_insertion_document(JsonObject))
    when(KeyPress(c), isdigit(c)) => "Replace with a number" =>
        replace_selected_document(doc, @selected JsonNumber(parse(Int, string(c))) value{1})
end
""", raw"""
@gestures (document::JsonDocument, selection) -> if _json_replaceable(document, selection)
    KeyPress('n') => "Replace with null" => replace_selected_document(document, @selected JsonNull())
    KeyPress('f') => "Replace with false" => replace_selected_document(document, make_insertion_document(JsonBool))
    KeyPress('t') => "Replace with true" => replace_selected_document(document, @selected JsonBool(true))
    KeyPress('"') => "Replace with a string" => replace_selected_document(document, make_insertion_document(JsonString))
    KeyPress('[') => "Replace with an array" => replace_selected_document(document, make_insertion_document(JsonArray))
    KeyPress(':') => "Replace with an object entry" => replace_selected_document(document, make_insertion_document(JsonObjectEntry))
    KeyPress('{') => "Replace with an object" => replace_selected_document(document, make_insertion_document(JsonObject))
    (event::KeyPress) -> if isdigit(event.char)
        "Replace with a number" =>
            replace_selected_document(document, @selected JsonNumber(parse(Int, string(event.char))) (number::JsonNumber) -> get_position(number.value, 1))
    end
end
"""; asks = [:content => :KeyPress], note = "today `doc`, `sel` and `answer` are names that the macro gives; they become arguments")
add(:gesture_set, raw"""
@gesture_set probe_clipboard begin
    KeyDown(:c; ctrl)              => "Copy"          => MarkOperation(:copy)
    KeyDown(:v; ctrl)              => "Paste"         => MarkOperation(:paste)
end
""", raw"""
const probe_clipboard = @gesture_set (document, selection) -> begin
    KeyDown(:c; ctrl = true) => "Copy" => MarkOperation(:copy)
    KeyDown(:v; ctrl = true) => "Paste" => MarkOperation(:paste)
end
"""; folder = "test", asks = [:content => :KeyDown], around = [:MarkOperation => nothing], note = "no use in the source; the macro gives a value, and the constant is ordinary code")

# ── templates of a projection ───────────────────────────────────────────────
add(:projection_template, raw"""
@projection_template JsonNullToSyntaxLeaf JsonNull (prj, doc) ->
    SyntaxLeaf(TextString("null", prj.style))
""", raw"""
@projection_template (projection::JsonNullToSyntaxLeaf, document::JsonNull) ->
    SyntaxLeaf(TextString("null", projection.style))
""")
add(:rst_flat, raw"""
@rst_flat RstLineBlockToSyntaxNode RstLineBlock (prj, doc, indent) ->
    SyntaxNode(collection(:lines);
               open=TextString(prj.open_marker, prj.marker_style),
               sep=TextString("\n" * indent * prj.open_marker, prj.marker_style),
               indentation=0)
""", raw"""
@rst_flat (projection::RstLineBlockToSyntaxNode, document::RstLineBlock, indent) ->
    SyntaxNode(collection(document.lines);
               open = TextString(projection.open_marker, projection.marker_style),
               sep = TextString("\n" * indent * projection.open_marker, projection.marker_style),
               indentation = 0)
"""; note = "`collection` gets the field and not a symbol with its name, so a new name of the field reaches it")
add(:rst_indented, raw"""
@rst_indented RstLiteralBlockToSyntaxLeaf RstLiteralBlock (prj, doc, outer, inner) ->
    SyntaxLeaf(make_text_block(() -> "::\n\n" * _indent_body(doc.content, inner), prj.style);
               open=TextString("", prj.style))
""", raw"""
@rst_indented (projection::RstLiteralBlockToSyntaxLeaf, document::RstLiteralBlock, outer, inner) ->
    SyntaxLeaf(make_text_block(() -> "::\n\n" * _indent_body(document.content, inner), projection.style);
               open = TextString("", projection.style))
""")

# ── expressions ─────────────────────────────────────────────────────────────
add(:computation, raw"""
@computation child_iomap.output
""", raw"""
@computation get_iomap_output(child_iomap)
"""; around = [:child_iomap => :IoMap], note = "the same form; the field is in no written type, because `IoMap` is abstract, and the editor has this function for it")
add(:selected, raw"""
@selected JsonString("") value{0}
""", raw"""
@selected JsonString("") (string::JsonString) -> get_position(string.value, 0)
""")
add(:count_performance, raw"""
@count_performance :reads
""", raw"""
@count_performance :reads
"""; note = "the same text; a constant of the macro program says whether it counts")
add(:measure_performance_time, raw"""
@measure_performance_time :probe_time (1 + 2)
""", raw"""
@measure_performance_time :probe_time (1 + 2)
"""; folder = "test", note = "the same text; no use in the source")
add(:gesture_case, raw"""
@gesture_case evt begin
        when(KeyDown(k), evt.modifiers.alt && k in (:up, :down, :left, :right, :home)) => :decline
        when(KeyDown(k), k in (:up, :down, :left, :right) &&
                         is_structural_selection(selection)) => :decline
        when(KeyDown(k), k === :tab || k === :return) => :decline
    end
""", raw"""
@gesture_case event begin
    (key::KeyDown) -> if key.modifiers.alt && key.key in (:up, :down, :left, :right, :home)
        :decline
    end
    (key::KeyDown) -> if key.key in (:up, :down, :left, :right) && is_structural_selection(selection)
        :decline
    end
    (key::KeyDown) -> if key.key === :tab || key.key === :return
        :decline
    end
end
"""; asks = [:content => :KeyDown], around = [:event => nothing, :selection => nothing])

# ── paths ───────────────────────────────────────────────────────────────────
add(:reference, raw"""
@reference ::WidgetSplitPane.elements::CellVector[1]::LayoutConstraint.child::WidgetScrollPane.content.^(rest)
""", raw"""
@reference (pane::WidgetSplitPane) -> at(((pane.elements[1]::LayoutConstraint).child::WidgetScrollPane).content, rest)
"""; around = [:rest => nothing], note = "the type of an element is written as today, because the list holds any document")
add(:reference_step, raw"""
(@reference_step children)
""", raw"""
@reference_step (grid::GridLayout) -> grid.children
""")
add(:reference_case, raw"""
@reference_case reference begin
        ∅ => EmptyReference()
        proj(^(p), inner) => inner
        [j].rest... => begin
            1 <= j <= min(length(iomap.input), length(iomap.child_iomaps)) || return nothing
            child = iomap.child_iomaps[j]
            inner = map_reference_forward(child.projection, child, rest)
            inner === nothing && return nothing
            ConcreteReference(FieldReferenceStep("children"),
                ConcreteReference(ElementReferenceStep(j), inner))
        end
    end
""", raw"""
@reference_case reference begin
    list -> at(list) => EmptyReference()
    (list, inner) -> at(get_printed_part(list, p), inner) => inner
    (list, j, rest) -> at(list[j], rest) => begin
        1 <= j <= min(length(iomap.input), length(iomap.child_iomaps)) || return nothing
        child = iomap.child_iomaps[j]
        inner = map_reference_forward(get_iomap_projection(child), child, rest)
        inner === nothing && return nothing
        ConcreteReference(@reference_step((node::SyntaxNode) -> node.children),
            ConcreteReference(ElementReferenceStep(j), inner))
    end
end
"""; around = [:p => :CollectionCellVectorToSyntax, :iomap => :ChildrenIoMap, :reference => nothing], note = "a variable of a pattern is an argument, so `^(p)` is only `p`; the field `children` is a use and not a text")
add(:reference_rules, raw"""
@reference_rules begin
                buckets[i].capacity => i
                __                  => :miss
            end
""", raw"""
@reference_rules begin
    (state, i) -> get_field(get_field(state, "buckets")[i], "capacity") => i
    (state, rest) -> at(state, rest) => :miss
end
"""; folder = "test", note = "no use in the source; the paths of the test are in no type, so the names of their fields stay texts")
add(:reference_pattern, raw"""
@reference_pattern(field(^(collection))[i])
""", raw"""
@reference_pattern (document, i) -> get_field(document, collection)[i]
"""; around = [:collection => nothing], note = "the name of the field is a value of the running program here")
add(:reference_pattern_str, raw"""
reference_pattern"**.queue.capacity"
""", raw"""
parse_reference_pattern("**.queue.capacity")
"""; folder = "anywhere", note = "no use in the source; the function exists, and the macro only runs it earlier")

# ── the build ───────────────────────────────────────────────────────────────
add(:compile_ahead, raw"""
@compile_ahead begin
""", raw"""
function run_package_workload()
    return nothing
end
"""; folder = "package", note = "not needed: the machine code is in the database")

# ── the things of the editor ────────────────────────────────────────────────
struct Thing; kind::Symbol; fields::Vector{Pair{Symbol,Any}}; above::Any; end
const THINGS = Dict{Symbol,Thing}(); const USES = Dict{Symbol,Int}()
get_head(e) = e isa Expr && e.head in (:<:, :curly, :where, :(::)) ? get_head(e.args[1]) : e isa Expr && e.head === :. && e.args[end] isa QuoteNode ? e.args[end].value : e isa Symbol ? e : nothing
function read_fields(block)
    found = Pair{Symbol,Any}[]
    for a in block.args
        a isa Expr && a.head === :(=) && (a = a.args[1]); a isa Expr && a.head === :const && (a = a.args[1])
        a isa Symbol ? push!(found, a => nothing) : a isa Expr && a.head === :(::) && a.args[1] isa Symbol && push!(found, a.args[1] => a.args[2])
    end
    return found
end
define!(name, kind, fields = Pair{Symbol,Any}[], above = nothing) = name isa Symbol && (haskey(THINGS, name) && THINGS[name].kind === :struct || (THINGS[name] = Thing(kind, fields, above)))
function read_things(e, maker = nothing)
    e isa Expr || return
    if e.head === :struct; define!(get_head(e.args[2]), :struct, read_fields(e.args[3]), maker)
    elseif e.head === :abstract; define!(get_head(e.args[1]), :abstract)
    elseif e.head === :macro && e.args[1] isa Expr; define!(Symbol("@", e.args[1].args[1]), :macro)
    elseif e.head in (:function, :(=)) && e.args[1] isa Expr && e.args[1].head in (:call, :where, :(::))
        s = e.args[1]; while s.head in (:where, :(::)) && s.args[1] isa Expr; s = s.args[1]; end; s.head === :call && define!(get_head(s.args[1]), :function); return       # a function in it is no thing
    elseif e.head === :function; define!(get_head(e.args[1]), :function); return
    elseif e.head === :const && e.args[1] isa Expr && e.args[1].head === :(=); define!(e.args[1].args[1], :constant); return
    end
    if e.head === :macrocall && e.args[1] === Symbol("@domain")       # the names that a call of the new form writes
        for part in ("Document", "Nothing", "Insertion"); define!(Symbol(e.args[3], part), :struct, part == "Insertion" ? Pair{Symbol,Any}[:value => :String] : Pair{Symbol,Any}[], Symbol("@domain")); end
    elseif e.head === :macrocall && e.args[1] === Symbol("@theme") && e.args[3] isa Expr
        name = string(get_head(e.args[3].args[2])); stem = lowercase(replace(chopsuffix(name, "Theme"), r"(?<=[a-z0-9])(?=[A-Z])" => "_")); define!(Symbol("get_", stem, "_style"), :function); define!(Symbol("Scaled", name), :struct)
    end
    maker = e.head === :macrocall ? get_head(e.args[1] isa GlobalRef ? nothing : e.args[1]) : maker
    for a in e.args; read_things(a, maker); end
end
count_uses(e) = e isa Expr && (e.head === :macrocall && e.args[1] isa Symbol && (USES[e.args[1]] = get(USES, e.args[1], 0) + 1); foreach(count_uses, e.args))
# The fields that a macro adds to a struct, and that other code uses (the entries above name them).
get_made_fields(maker) = Symbol[n for x in ENTRIES if maker === Symbol("@", x.name) for (n, k) in x.makes if k === :field]

# ── the check of a new form ─────────────────────────────────────────────────
mutable struct Found; bound::Int; open::Vector{String}; unknown::Vector{Symbol}; new::Set{Symbol}; defined::Dict{Symbol,Thing}; asked::Set{Symbol}; end
get_struct(f, t) = t isa Symbol ? get(f.defined, t, get(THINGS, t, nothing)) : nothing
function find_type(f, variables, e)
    e isa Symbol && return get(variables, e, nothing)
    e isa Expr && e.head === :(::) && return e.args[end]
    e isa Expr && e.head === :. && e.args[2] isa QuoteNode || return nothing
    s = get_struct(f, find_type(f, variables, e.args[1])); s === nothing && return nothing
    for (n, t) in s.fields; n === e.args[2].value && return t; end
    return nothing
end
function check_names(f, variables, e)
    if e isa Symbol
        haskey(variables, e) || haskey(f.defined, e) || haskey(THINGS, e) || isdefined(Base, e) || e in (:end,) && return
        (haskey(variables, e) || haskey(f.defined, e) || haskey(THINGS, e) || isdefined(Base, e)) || (haskey(NEW, e) ? push!(f.new, e) : push!(f.unknown, e)); return
    end
    e isa Expr || return
    if e.head === :->
        inner = copy(variables); arguments = e.args[1] isa Expr && e.args[1].head === :tuple ? e.args[1].args : Any[e.args[1]]
        for a in arguments; a isa Symbol ? (inner[a] = nothing) : (inner[a.args[1]] = a.args[2]; check_names(f, variables, a.args[2])); end
        return check_names(f, inner, e.args[2])
    elseif e.head === :. && e.args[2] isa QuoteNode
        field = e.args[2].value; t = find_type(f, variables, e.args[1]); s = get_struct(f, t)
        if s !== nothing && (any(x -> x[1] === field, s.fields) || field in get_made_fields(s.above)); f.bound += 1; else push!(f.open, string(e)); end
        return check_names(f, variables, e.args[1])
    elseif e.head === :(=) && e.args[1] isa Symbol; check_names(f, variables, e.args[2]); variables[e.args[1]] = nothing; return
    elseif e.head === :kw; return check_names(f, variables, e.args[2])
    elseif e.head === :struct
        for (_, t) in read_fields(e.args[3]); check_names(f, variables, t); end
        for a in e.args[3].args; a isa Expr && a.head === :(=) && check_names(f, variables, a.args[2]); end
        return e.args[2] isa Expr ? check_names(f, variables, e.args[2].args[2]) : nothing
    elseif e.head === :abstract; return check_names(f, variables, e.args[1].args[2])
    elseif e.head === :macro; return check_names(f, Dict{Symbol,Any}(a => nothing for a in e.args[1].args[2:end]), e.args[2])
    elseif e.head === :function; return length(e.args) > 1 ? check_names(f, variables, e.args[2]) : nothing
    end
    for a in e.args; check_names(f, variables, a); end
end
collect_definitions!(f, e) = e isa Expr && (e.head === :struct ? (f.defined[get_head(e.args[2])] = Thing(:struct, read_fields(e.args[3]), nothing)) : e.head === :abstract ? (f.defined[get_head(e.args[1])] = Thing(:abstract, [], nothing)) :
    e.head === :function ? (f.defined[get_head(e.args[1] isa Expr && e.args[1].head === :call ? e.args[1].args[1] : e.args[1])] = Thing(:function, [], nothing)) : e.head === :const ? (f.defined[e.args[1].args[1]] = Thing(:constant, [], nothing)) :
    e.head === :macro ? (f.defined[e.args[1].args[1]] = Thing(:macro, [], nothing)) : nothing; foreach(a -> collect_definitions!(f, a), e.args))

# The uses of a field that a macro made, in ordinary code: all, the ones whose object is an argument `x::T` with a struct
# `T` that does not write the field, and the files.
function count_made_uses(trees)
    made = unique(n for x in ENTRIES if x.name in (:document, :settings) for (n, k) in x.makes if k === :field); all = Dict(n => 0 for n in made); known = copy(all); files = Dict(n => Set{String}() for n in made)
    function walk(e, types, path)
        e isa Expr || return; e.head === :quote && return
        if e.head === :function && length(e.args) > 1 || e.head === :(=) && e.args[1] isa Expr && e.args[1].head in (:call, :where, :(::))
            types = copy(types); s = e.args[1]; while s isa Expr && s.head in (:where, :(::)); s = s.args[1]; end
            s isa Expr && for a in s.args; a isa Expr && a.head === :kw && (a = a.args[1]); a isa Expr && a.head === :(::) && length(a.args) == 2 && a.args[1] isa Symbol && (types[a.args[1]] = get_head(a.args[2])); end
        end
        if e.head === :. && length(e.args) == 2 && e.args[2] isa QuoteNode && e.args[2].value in made
            n = e.args[2].value; all[n] += 1; push!(files[n], path); t = get(THINGS, get(types, e.args[1], nothing), nothing)
            t !== nothing && t.kind === :struct && !any(x -> x[1] === n, t.fields) && (known[n] += 1)
        end
        foreach(a -> walk(a, types, path), e.args)
    end
    foreach(((path, tree),) -> walk(tree, Dict{Any,Any}(), path), trees)
    for n in made; println("uses of the made field `$n` in ordinary code: $(all[n]) in $(length(files[n])) files; in $(known[n]) of them the code says a struct whose macro makes the field"); end
end
function main()
    texts = Dict{String,String}()
    for (kind, folder) in (("source", "source"), ("test", "test"), ("package", "package")), (root, _, files) in walkdir(folder), file in files
        endswith(file, ".jl") && (texts[joinpath(root, file)] = read(joinpath(root, file), String))
    end
    trees = [path => Meta.parseall(text) for (path, text) in texts if startswith(path, "source")]; for (_, e) in trees; read_things(e); count_uses(e); end
    macros = sort!([string(k)[2:end] for (k, t) in THINGS if t.kind === :macro]); println(length(THINGS), " things of the editor, macros: ", length(macros)); wrong = 0
    squeeze(s) = replace(s, r"\s+" => " "); all_text = Dict(k => squeeze(join((t for (p, t) in texts if k == "anywhere" || startswith(p, k)), "\n")) for k in ("source", "test", "package", "anywhere"))
    println("| macro | uses in the source | the same text | asks | makes, and other code uses it | fields that bind | new functions |\n|---|---|---|---|---|---|---|")
    total = zeros(Int, 3)
    for x in sort(ENTRIES, by = x -> string(x.name))
        f = Found(0, [], [], Set(), Dict(), Set()); e = Meta.parse(x.new); fail(what) = (wrong += 1; println("WRONG ", x.name, ": ", what))
        occursin(squeeze(x.today), all_text[x.folder]) || fail("the text of today is not in the files")
        e isa Expr && e.head in (:error, :incomplete) && fail("the new form does not parse"); collect_definitions!(f, e); check_names(f, copy(x.around), e)
        isempty(f.unknown) || fail("no thing has the name $(join(unique(f.unknown), ", "))"); isempty(f.open) || fail("no field for $(join(f.open, ", "))")
        for (q, n) in x.asks; get_struct(f, n) === nothing && fail("no agent wrote $n"); end
        is_needed = !(x.name in (:document_preset, :compile_ahead, :reference_pattern_str)); is_needed && !occursin("@$(x.name) ", x.new) && fail("no call of the macro")
        for (n, kind) in x.makes; kind === :name && !haskey(f.defined, n) && !any(t -> any(y -> y[1] === n, t.fields), values(f.defined)) && fail("the call does not write $n"); end
        is_same = squeeze(x.today) == squeeze(x.new); total .+= (is_same, f.bound, !is_needed)
        println("| `@$(x.name)` | $(get(USES, Symbol("@", x.name), 0)) | $(is_same ? "yes" : !is_needed ? "no macro" : "-") | $(isempty(x.asks) ? "-" : join(("`$q($n)`" for (q, n) in x.asks), ", ")) | $(isempty(x.makes) ? "-" : join(("`$n`" * (k === :name ? " (written)" : k === :copy ? " (copied)" : "") for (n, k) in x.makes), ", ")) | $(f.bound) | $(isempty(f.new) ? "-" : join(("`$n`" for n in sort!(collect(f.new))), ", ")) |")
    end
    names = Set(string(x.name) for x in ENTRIES); missing = setdiff(macros, names, ["shape", "show"])
    same = Set(Symbol("@", x.name) for x in ENTRIES if squeeze(x.today) == squeeze(x.new)); println("uses in the source: ", sum(values(filter(x -> haskey(THINGS, x[1]), USES))), ", of macros with the same text: ", sum(get(USES, n, 0) for n in same))
    println(length(ENTRIES), " macros, the same text ", total[1], ", no macro any more ", total[3], ", fields that bind ", total[2], ", without an entry: ", join(missing, ", "), "\nwrong: ", wrong); count_made_uses(trees); return wrong
end
abspath(PROGRAM_FILE) == @__FILE__() && exit(main() == 0 ? 0 : 1)
