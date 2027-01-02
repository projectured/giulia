# A method of a program for a fold of the library, such as `reduce(vcat, tables)`, beside stock Julia.

load_helpers("LibraryCalls")

"A method of `reduce` whose union has a list of tables and a tuple of them."
const TABLE_FOLD = """
    abstract type Table end
    struct SmallTable <: Table
        rows::Vector{Int}
    end
    function reduce(::typeof(vcat), tables::Union{AbstractVector{<:Table},Tuple{Table,Vararg{Table}}})::SmallTable
        return SmallTable(reduce(vcat, [table.rows for table in tables]))
    end
    """

@testset "an own method of `reduce` with a union of a list and a tuple wins against the methods of the library" begin
    library = CALL_LIBRARY * read_groups("fold.gl", "iterator.gl", "generator.gl")
    bodies = ["return string(reduce(vcat, $tables).rows)" for tables in ("[SmallTable([1]), SmallTable([2, 3])]", "(SmallTable([1]), SmallTable([2, 3]))", "Table[SmallTable([1]), SmallTable([4])]")]
    @test compare_bodies(library, TABLE_FOLD, [bodies; "return string(reduce(vcat, [[1], [2, 3]]))"]; julia_head = "import Base: reduce\n") == []
end
