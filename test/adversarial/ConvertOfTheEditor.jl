# The own methods of `convert` that ProjecturEd has in `source/`, as small copies in one program: a referenced document, a length of a theme, a list of cells, a collection and a list that does not change. Each place gets
# an exact value and an open one, and some places have nothing to do with these methods. Stock Julia gives the results. The look belongs to the branch `own-convert`, before its land.
#
#   julia --project test/runtests.jl test/adversarial/ConvertOfTheEditor.jl

include("programs/PlacePrograms.jl")

const EDITOR_PROGRAM = """
    abstract type Document end
    abstract type Reference end
    struct Page <: Document
        size::Int
    end
    struct Note <: Document
        text::String
    end
    struct Place <: Reference
        index::Int
    end
    struct ReferencedDocument
        document::Document
        reference::Reference
    end
    function Base.convert(::Type{T}, x::ReferencedDocument) where {T<:Document}
        return convert(T, x.document)
    end
    function Base.convert(::Type{T}, x::ReferencedDocument) where {T<:Reference}
        return convert(T, x.reference)
    end
    struct Inset
        size::Int
    end
    abstract type ThemeLength end
    struct Spacing{T} <: ThemeLength
        value::T
    end
    struct Radius{T} <: ThemeLength
        value::T
    end
    function Base.convert(::Type{Spacing}, value::Union{Real,Inset})
        return Spacing(value)
    end
    function Base.convert(::Type{Radius}, value::Union{Real,Inset})
        return Radius(value)
    end
    struct CellVector{T} <: Document
        items::Vector{T}
    end
    struct ListNode <: Document
        value::Any
    end
    function Base.convert(::Type{V}, list::CellVector) where {V<:AbstractVector}
        return convert(V, list.items)
    end
    function Base.convert(::Type{Union{CellVector,ListNode}}, items::AbstractVector)
        return CellVector(items)
    end
    struct ImmutableList{T} <: AbstractVector{T}
        items::Vector{T}
    end
    function Base.length(list::ImmutableList)
        return length(list.items)
    end
    function Base.getindex(list::ImmutableList, index::Int)
        return list.items[index]
    end
    function Base.convert(::Type{ImmutableList{T}}, items::AbstractVector) where {T}
        if items isa ImmutableList{T}
            return items
        end
        return ImmutableList{T}(items)
    end
    struct Theme
        gap::Spacing
        corner::Radius
    end
    mutable struct Holder
        document::Document
        page::Page
        slot::Union{Nothing,Page}
        reference::Reference
        pages::Vector{Page}
        list::Vector
        items::AbstractVector
        collection::Union{CellVector,ListNode}
        columns::ImmutableList{String}
        name::String
        width::Float64
        value::Any
    end
    function make_holder()
        return Holder(Page(1), Page(1), nothing, Place(1), Page[], Any[], Any[], ListNode(1), ImmutableList{String}(String[]), "", 0.0, nothing)
    end
    function make_reference()
        return ReferencedDocument(Page(7), Place(8))
    end
    function get_page(value)::Page
        return value
    end
    function get_reference(value)::Reference
        return value
    end
    function add_item(items::Vector{T}, value) where {T}
        push!(items, value)
        return items
    end
    """

# An expression with `X`, and the value for `X`. Each one runs with the value as it is and with `hide(value)`.
const EDITOR_USES = [
    ("let holder = make_holder()\n holder.document = X\n return string(holder.document)\n end", ["make_reference()", "Page(3)", "CellVector([1])", "5"]), ("let holder = make_holder()\n holder.page = X\n return string(holder.page)\n end", ["make_reference()", "Page(3)", "ReferencedDocument(Note(\"a\"), Place(1))", "Note(\"a\")"]),
    ("let holder = make_holder()\n holder.slot = X\n return string(holder.slot)\n end", ["make_reference()", "Page(3)", "nothing"]), ("let holder = make_holder()\n holder.reference = X\n return string(holder.reference)\n end", ["make_reference()", "Place(3)"]),
    ("let holder = make_holder()\n holder.pages = X\n return string(holder.pages)\n end", ["CellVector([Page(1)])", "CellVector(Any[Page(1)])", "Page[Page(2)]", "Any[Page(2)]"]), ("let holder = make_holder()\n holder.list = X\n return string(holder.list)\n end", ["CellVector([Page(1)])", "[1, 2]"]),
    ("let holder = make_holder()\n holder.items = X\n return string(length(holder.items))\n end", ["CellVector([Page(1)])", "[1, 2]", "1:3", "ImmutableList{String}([\"a\"])"]), ("let holder = make_holder()\n holder.collection = X\n return string(holder.collection)\n end", ["[1, 2]", "CellVector([1])", "ListNode(2)", "1:2"]),
    ("let holder = make_holder()\n holder.columns = X\n return string(length(holder.columns), holder.columns.items)\n end", ["[\"a\", \"b\"]", "ImmutableList{String}([\"a\"])", "Any[\"a\"]", "CellVector([\"a\"])"]), ("return string(Theme(X, 2))", ["4", "2.5", "Inset(3)", "Spacing(1)", "\"a\""]), ("return string(Theme(1, X).corner)", ["4", "Inset(3)", "Radius(1.5)"]),
    ("return string(get_page(X))", ["make_reference()", "Page(3)", "Note(\"a\")"]), ("return string(get_reference(X))", ["make_reference()", "Place(3)"]), ("return string(Page[X])", ["make_reference()", "Page(3)"]), ("return string(Document[X, Page(1)])", ["make_reference()", "Note(\"a\")"]),
    ("return string(add_item(Page[], X))", ["make_reference()", "Page(3)"]), ("return string(add_item(Any[], X))", ["make_reference()", "(1, 2)"]), ("return string(convert(Page, X))", ["make_reference()", "Page(3)"]), ("return string(convert(Vector{Int}, X))", ["CellVector([1])", "[1.0]"]),
    ("let entries = Dict{String,Page}()\n entries[\"a\"] = X\n return string(entries[\"a\"])\n end", ["make_reference()", "Page(3)"]), ("let places = Page[Page(1)]\n counts = [0]\n places[1], counts[1] = X, 1\n return string(places)\n end", ["make_reference()", "Page(3)"]),
    # Places that have nothing to do with the methods.
    ("let holder = make_holder()\n holder.name = X\n return holder.name\n end", ["\"b\"", "1"]), ("let holder = make_holder()\n holder.width = X\n return string(holder.width)\n end", ["2", "1.5"]), ("let holder = make_holder()\n holder.value = X\n return string(holder.value)\n end", ["(1, 2)", "make_reference()"]),
    ("let texts = [\"a\"]\n texts[1] = X\n return texts[1]\n end", ["\"b\""]), ("let pairs = Tuple{Int,Int}[]\n push!(pairs, X)\n return string(pairs)\n end", ["(1, 2)"]), ("let entries = Dict{Symbol,Float64}()\n entries[:a] = X\n return string(entries[:a])\n end", ["2", "1.5"]),
    ("let slots = Union{Nothing,Int}[nothing]\n slots[1] = X\n return string(slots)\n end", ["2", "nothing"])]

"The body of a function from an expression with `let`, which needs no `let` there."
get_body(use) = startswith(use, "let ") ? chopsuffix(chopprefix(use, "let "), "\n end") : use

@testset "the methods of `convert` that ProjecturEd has" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    calls = [(replace(get_body(use), "X" => given), string(replace(first(split(use, "\n return")), "let holder = make_holder()\n " => "", '\n' => ';'), " with ", given)) for (use, values) in EDITOR_USES for value in values for given in (value, "hide($value)")]
    make_function(index) = "function use_$index()::String\n $(calls[index][1])\nend\nfunction try_$index(text::String)::String\n try\n  return use_$index()\n catch exception\n  exception isa MethodError && return \"MethodError\"\n  return \"another exception\"\n end\nend\n"
    refused = Dict{Int,String}()
    wrong = []
    for (slot, line, message) in find_errors(ask_about(PLACE_LIBRARY * PLACE_START * EDITOR_PROGRAM * join(make_function.(eachindex(calls)))))
        found = match(r"^(?:use|try)_(\d+)\(", slot)
        found === nothing ? (println(report, "?\t", slot, " line ", line, "\t", message); push!(wrong, slot => message)) : get!(refused, parse(Int, found[1]), message)
    end
    program_module = Module(:Program)
    Core.eval(program_module, Meta.parseall(PLACE_START * EDITOR_PROGRAM * join(make_function.(eachindex(calls)))))
    for index in sort!(collect(keys(refused)))
        expected = Base.invokelatest(Core.eval(program_module, Symbol("try_$index")), "")
        println(report, "refused\t", calls[index][2], "\tJulia: ", expected, "\t", replace(refused[index], '\n' => ' '))
        # An exact value that never fits gives an error of the edit.
        expected == "MethodError" || push!(wrong, calls[index][2] => refused[index])
    end
    taken = [index for index in eachindex(calls) if !haskey(refused, index)]
    differences = find_differences(PLACE_START * EDITOR_PROGRAM * join(make_function.(taken)), ["try_$index" => "" for index in taken]; known_text = PLACE_LIBRARY)
    for ((slot, _), expected, result) in differences
        name = calls[parse(Int, chopprefix(slot, "try_"))][2]
        println(report, "DIFFERENT\t", name, "\tJulia: ", expected[2], "\t", result.outcome, " ", replace(result.text, '\n' => ' '))
        push!(wrong, name => (expected, result.outcome, result.text))
    end
    println(report, length(taken) - length(differences), " of ", length(calls), " the same")
    report === devnull || close(report)
    @test wrong == []
end
