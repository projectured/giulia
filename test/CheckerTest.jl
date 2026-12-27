# A chain of calls that is too long for one test in Giulia, and the lines `precompile`, which stock Julia knows too. The types and the messages of the checker are in
# `CheckerTest.gl`, and the folder `comparison` compares the types with stock Julia.

@testset "a long chain of calls" begin
    text = join("function f$i()\n return f$(i + 1)()\nend\n" for i in 1:10_000) * "function f10001()\n return 1\nend\n"
    @test Giulia.check_program(Giulia.make_program(text))["f1()"].result_type == "Int"
end

const PRECOMPILE_PROGRAM = """
mutable struct Cell{T}
    value::T
end
struct Row{T<:Real}
    first::T
end
abstract type Shape end
struct Dot <: Shape
    size::Int
end
function peek(cell::Cell{T}) where {T}
    return cell.value
end
function put(cell::Cell{T}, value) where {T}
    return cell
end
function apply(compute::Function, cell::Cell{T}) where {T}
    return compute(cell.value)
end
function swap(cell::Cell{T}, value::T) where {T}
    return value
end
function find_sides(shape::Shape)
    return 1
end
function join(a::Shape, b::Dot)
    return 1
end
function join(a::Dot, b::Shape)
    return 2
end
function draw(shape::Dot; size::Int = 1)
    return size
end
function start()
    return 1
end
function Base.getindex(cell::Cell{T}) where {T}
    return cell.value
end
"""

"Whether stock Julia compiles a method for a line. It gives `false` for a list that no call of a method can have, and it stops when a name is missing."
is_compiled_in_julia(program_module, line) = try
    Core.eval(program_module, Meta.parse(line))
catch exception
    exception isa Union{UndefVarError,TypeError} || rethrow()
    false
end

@testset "each right line `precompile` compiles a method in stock Julia" begin
    # The last check of a program stays in memory, and the one above has 2.7 GB. A small check takes its place.
    Giulia.check_program(Giulia.make_program(PRECOMPILE_PROGRAM))
    GC.gc()
    functions = ["peek", "put", "swap", "apply", "find_sides", "join", "draw", "start", "getindex", "Dot", "Cell", "Cell{Any}", "Row{Int}", "gone"]
    open_types = ["Any", "Real", "Shape", "Cell", "Union{Nothing,Int}"]
    types = [open_types; "Int"; "Nothing"; "Dot"; "Cell{Any}"; "Cell{Int}"; "Cell{Shape}"; "Cell{Union{Nothing,Int}}"; "Row{Int}"; "Row{String}"; "Vector{Int}"; "Tuple{Int,Dot}"; "Missing1"]
    function_types = ["Function", "typeof(peek)", "typeof(length)"]
    type_lists = [[String[]]; [[type] for type in types]; vec([[first, second] for first in types, second in types])]
    function_lists = vec([[first, second] for first in function_types, second in types])
    program_module = Module()
    foreach(definition -> Core.eval(program_module, definition), Meta.parseall(PRECOMPILE_PROGRAM).args)
    right_count = named_count = 0
    for name in functions
        lists = name == "apply" ? function_lists : type_lists
        get_line(list) = "precompile($name, ($(join(list, ", "))$(length(list) == 1 ? "," : "")))"
        get_check(list) = checks["precompile($(join([name; replace.(list, r"^typeof\((.*)\)$" => s"Typeof {\1}")], ", ")))"]
        checks = Giulia.check_program(Giulia.make_program(PRECOMPILE_PROGRAM * join(map(get_line, lists), '\n')))
        is_right(list) = (check = get_check(list); isempty(check.errors) && check.blocked_by === nothing)
        # Julia cuts a list with the types of the method, so it can take an open type. The error of Giulia then names the type to write.
        names_type(list) = any(error -> endswith(error.message, "the only type that fits the method here"), get_check(list).errors)
        @test filter(list -> name != "getindex" && any(in(["Function"; open_types]), list) && names_type(list) != is_compiled_in_julia(program_module, get_line(list)), lists) == []
        named_count += count(names_type, lists)
        # Julia has more methods of `getindex`, and a `Dot(value)` for each value, which can throw.
        can_differ(list) = name in ("getindex", "Dot") || any(in(["Function"; open_types]), list)
        is_compiled(list) = is_compiled_in_julia(program_module, get_line(list))
        @test filter(list -> is_right(list) != is_compiled(list) && (is_right(list) || !can_differ(list)), lists) == []
        right_count += count(is_right, lists)
    end
    @test right_count == 104
    @test named_count == 6
end
