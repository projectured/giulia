# `similar`: an array without items that has the kind, the item type or the size of another array. Each call gives in Giulia what it gives in stock Julia.

load_helpers("MatrixPrograms")

"The arrays that the calls take. Each one has the name `items` in a body."
const SIMILAR_ARRAYS = ["[1, 2, 3]", "[text, \"b\"]", "Any[1, text]", "Union{Nothing,Int}[1, nothing]", "Int[]", "2:4", "1:2:7", "UInt8(1):UInt8(3)", "view([1, 2, 3], 2:3)", "view(view([text, \"b\", \"c\"], 1:2), [2])", "trues(3)",
                        "view(trues(3), 1:2)", "make_matrix(2, 3)", "view(make_matrix(2, 3), 1:2, 2:3)", "view(make_matrix(2, 3), 1, :)", "falses(2, 3)", "view(falses(2, 3), 1:2, 1:2)", "codeunits(\"abc\")", "hide([1.5, 2.5])", "hide(trues(2))"]

"The calls of `similar` for each array."
const SIMILAR_CALLS = split_calls("""
    similar(items)
    similar(items, Float64)
    similar(items, String)
    similar(items, Bool)
    similar(items, 5)
    similar(items, Int32(0))
    similar(items, Bool, 0x04)
    similar(items, Symbol, 2)
    similar(items, 2, 4)
    similar(items, Bool, 2, Int32(1))
    similar(items, (3,))
    similar(items, Union{Nothing,String}, (1, 2))
    similar(items, hide(String), hide(2))
    """)

"The functions of the bodies. A place of numbers has any bits in Julia, so the text of such an array has no items."
const SIMILAR_FUNCTIONS = """
    function describe_array(items)::String
        return string(typeof(items), size(items), isbitstype(eltype(items)) ? "" : string([isassigned(items, place) for place in 1:length(items)]))
    end
    struct Named
        name::String
    end
    struct Row{T} <: AbstractVector{T}
        items::Vector{T}
    end
    size(row::Row) = (length(row.items),)
    Base.getindex(row::Row, place::Int) = row.items[place]
    struct Shelf <: AbstractVector{String}
        items::Vector{String}
    end
    size(shelf::Shelf) = (length(shelf.items),)
    Base.getindex(shelf::Shelf, place::Int) = shelf.items[place]
    similar(shelf::Shelf, ::Type{String}, size::Tuple{Int}) = Shelf(fill("new", size[1]))
    """

"Bodies that write into the new array, that read a place without an item, and that give their own array type a method."
const SIMILAR_BODIES = [
    "items = [text, \"b\"]\ncopied = similar(items)\nfor place in 1:length(items)\n    copied[place] = items[place]\nend\npush!(copied, \"c\")\nreturn string(copied, items)",
    "return string(fill!(similar(trues(2)), true), fill!(similar(1:3, Float64), 1.5), fill!(similar(make_matrix(2, 2)), 7))",
    "return describe_array(similar(Vector{String}, 2)) * describe_array(similar(Vector{Int}, Int32(3))) * describe_array(similar(hide(Vector{String}), 2))",
    "return string(similar([Named(text)], 1)[1].name)",
    "return string(similar([1, 2], String, 2, 1)[2, 1])",
    "return describe_array(similar(Row([1, 2]))) * describe_array(similar(Row([text]), 3)) * describe_array(similar(Row([text]), Named))",
    "shelf = Shelf([text, \"b\"])\nreturn string(similar(shelf), similar(shelf, 3), similar(shelf, String), typeof(similar(shelf, Int)), typeof(similar(hide(shelf))), typeof(similar(view(shelf, 1:1))))",
    "return string(similar(hide(text)))",
    "return string(similar([1], hide(\"a\")))"]

@testset "`similar` gives the array of stock Julia" begin
    library = string(MATRIX_LIBRARY, "\n", read_groups("codeunits.gl", "similar.gl"))
    bodies = [["items = $array\nreturn string($(join(("describe_array($call)" for call in SIMILAR_CALLS), ", \" \", ")))" for array in SIMILAR_ARRAYS]; SIMILAR_BODIES]
    @test compare_matrix_bodies(bodies; library, text = MATRIX_TYPES * SIMILAR_FUNCTIONS) == []
end
