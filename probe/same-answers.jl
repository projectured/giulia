# Does one program give the same answers in each store, whatever numbers its things have? The plan is plan/pending/the-compiler-names-all-and-never-picks-one.md.
#
#   julia --project probe/same-answers.jl examples                    the small programs of this file, each in 20 new stores; with `--only <text>` those with the text in their names
#   julia --project probe/same-answers.jl circles 500                 500 random programs in which methods with open types call each other without a written type
#   julia --project probe/same-answers.jl language 500                500 random programs of the tests, most of them with some errors
#   julia --project probe/same-answers.jl circles 1 --seed 1017       one of these programs, with its text
#   julia --project probe/same-answers.jl text <file.gl> --stores 3   the program in a file, or the ones in many files
#   julia --project probe/same-answers.jl instances                   a request to an instance whose variable holds a function with two errors
#   julia --project probe/same-answers.jl large <file.gl> --answers <folder> --library <folder>
#                                                                     a large program on two branches of one new store: the answers of `set` and `test` go into files
#   julia --project probe/same-answers.jl answers <file.tsv> <file.tsv>
#                                                                     the differences between such files
#   julia --project probe/same-answers.jl shrink <file.gl> <place>    the smallest part of the program in a file with a difference at a place of this form, such as `set.errors[·]`
#
# Each store has another value of `GIULIA_SEED`, so the things of a program have other long numbers, and the compiler reads them in another order. Each program is on a branch of its own. The probe
# compares each part of the answers of `set`, `test`, `show` with its callers, `uses`, `explain`, and `explain --facts`. With `--build yes`, it also runs each function `run_…` as an executable.
# A difference of the kind `order` goes away when each list has the order of the alphabet. One of the kind `content` stays. The table at the end has one line for each form of a difference, with the
# smallest program that shows it. With `--programs <folder>`, the probe writes these programs into files. The exit code is 1 when a content differs.
#
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("InstanceUse", "LanguageText", "NamedProgram", "NewServerUse", "RandomLanguageProgram", "ServerUse")

"A program with a name, which the probe puts on one branch of each store."
struct Case
    name::String
    text::String
end

# ---------------------------------------------------------------------------------------------------------------- the small programs

const SHAPES = """
    abstract type Shape end
    struct Box <: Shape
        inner::Any
    end
    struct Ring <: Shape
        inner::Any
    end
    struct Tube <: Shape
        inner::Any
    end
    function hide(x)::Any
        return x
    end
    """

"Small programs. Each one has one place where the numbers of the things can decide the answer. The controls have no such place."
const EXAMPLES = [
    "control: one method has an error" => """
        function area(shape::Box)
            missing_function(shape)
            return 1
        end
        function show_area(shape::Box)
            return area(shape)
        end
        """,
    "a call that waits for two methods with an error" => """
        function area(shape::Box)
            missing_function(shape)
            return 1
        end
        function area(shape::Ring)
            missing_function(shape)
            return 2
        end
        function show_area(shape::Union{Box,Ring})
            return area(shape)
        end
        function test_area()
            return show_area(Box(1)) == 1
        end
        """,
    "a call of an open value that waits for two methods with an error" => """
        function area(shape::Box)
            missing_function(shape)
            return 1
        end
        function area(shape::Ring)
            missing_function(shape)
            return 2
        end
        function show_area(shape)
            return area(shape)
        end
        function test_area()
            return show_area(Box(1)) == 1
        end
        """,
    "a test that reaches two methods with an error" => """
        function area(shape::Box)::Int
            missing_function(shape)
            return 1
        end
        function area(shape::Ring)::Int
            missing_function(shape)
            return 2
        end
        function test_area()
            return area(hide(Box(1))) == 1
        end
        """,
    "a run with three methods without a winner" => """
        function pick(x::Union{Box,Nothing})
            return 1
        end
        function pick(x::Union{Ring,Nothing})
            return 2
        end
        function pick(x::Union{Tube,Nothing})
            return 3
        end
        function test_pick()
            return pick(hide(nothing)) == 1
        end
        function run_pick()
            pick(hide(nothing))
            return
        end
        """,
    "a warning about two calls without a winner" => """
        function join_two(x::Box, y)
            return 1
        end
        function join_two(x, y::Ring)
            return 2
        end
        function join_two(x::Tube, y)
            return 3
        end
        function test_join()
            return join_two(hide(Box(1)), hide(Box(1))) == 1
        end
        """,
    "an exact call without a winner" => """
        function join_two(x::Box, y)
            return 1
        end
        function join_two(x, y::Ring)
            return 2
        end
        function join_two(x::Shape, y::Shape)
            return 3
        end
        function test_join()
            return join_two(Box(1), Ring(1)) == 1
        end
        """,
    "three methods in a circle" => """
        function draw(shape::Union{Box,Ring})
            return draw_part(shape)
        end
        function draw_part(shape::Box)
            return draw(shape.inner)
        end
        function draw_part(shape::Ring)
            return draw(shape.inner)
        end
        """,
    "a circle of exact calls" => """
        function count_down(x::Int)
            return count_up(x - 1)
        end
        function count_up(x::Int)
            return count_down(x + 1)
        end
        """,
    "two circles with one method in both" => """
        function start(x::Int)
            return go_left(x) + go_right(x)
        end
        function go_left(x::Int)
            return start(x)
        end
        function go_right(x::Int)
            return start(x)
        end
        """,
    "a circle beside a method with an error" => """
        function get_part(x::Box)
            missing_function(x)
            return 1
        end
        function get_part(x::Ring)
            return get_part(x.inner)
        end
        function test_part()
            return get_part(Ring(1)) == 1
        end
        """,
    "a call that no method fits, with three methods" => """
        function area(shape::Box)
            return 1
        end
        function area(shape::Ring)
            return 2
        end
        function area(shape::Tube)
            return 3
        end
        function show_area()
            return area(1)
        end
        """,
    "two results of the methods of an open call" => """
        function make_part(shape::Box)
            return 1
        end
        function make_part(shape::Ring)
            return "a"
        end
        function make_part(shape::Tube)
            return nothing
        end
        function show_part(shape)
            return make_part(shape)
        end
        function count_part(shape)
            return show_part(shape) + 1
        end
        """,
    "a result that no place takes, with two methods" => """
        function make_part(shape::Box)
            return
        end
        function make_part(shape::Ring)
            return
        end
        function show_part(shape)
            x = make_part(shape)
            return x
        end
        """,
    "a declaration that two methods break" => """
        function make_part(shape::Box)
            println("box")
            return 1
        end
        function make_part(shape::Ring)
            println("ring")
            return 2
        end
        function show_part(shape)
            declares(no_outside_effect)
            return make_part(shape)
        end
        """,
    "a declaration that a circle breaks" => """
        function make_part(shape::Box)::Int
            return make_part(shape.inner)
        end
        function make_part(shape::Ring)::Int
            println("ring")
            return make_part(shape.inner)
        end
        function make_part(shape::Tube)::Int
            println("tube")
            return make_part(shape.inner)
        end
        function show_part(shape)::Int
            declares(no_outside_effect)
            return make_part(shape)
        end
        """,
    "a keyword that two methods do not have" => """
        function area(shape::Box)
            return 1
        end
        function area(shape::Ring)
            return 2
        end
        function show_area(shape)
            return area(shape; scale = 2)
        end
        """,
    "two methods with a type that the checker refuses" => """
        function area(kind::Val{1}, shape::Box)
            return 1
        end
        function area(kind::Val{1}, shape::Ring)
            return 2
        end
        function show_area(shape::Tube)
            return area(1, shape)
        end
        """,
    "a question about two methods with a type that the checker refuses" => """
        function area(kind::Val{1}, shape::Box)
            return 1
        end
        function area(kind::Val{1}, shape::Ring)
            return 2
        end
        function has_area(shape)
            return hasmethod(area, Tuple{Int,typeof(shape)})
        end
        """,
    "a question about two methods with a type that does not exist" => """
        function area(other::Box, shape::Missing1)
            return 1
        end
        function area(other::Ring, shape::Missing2)
            return 2
        end
        function has_area(shape)
            return hasmethod(area, Tuple{typeof(shape),typeof(shape)})
        end
        """,
    "a question about types that three methods fit" => """
        function pick(x::Union{Box,Nothing})
            return 1
        end
        function pick(x::Union{Ring,Nothing})
            return 2
        end
        function pick(x::Union{Tube,Nothing})
            return 3
        end
        function has_pick()
            return hasmethod(pick, Tuple{Nothing})
        end
        """,
    "a union of two structs with an error" => """
        struct Bad
            size::Missing1
        end
        struct Worse
            size::Missing2
        end
        struct Pair2
            part::Union{Bad,Worse}
        end
        struct Holder
            pair::Pair2
        end
        function find_size(part::Union{Bad,Worse})
            return 1
        end
        function show_size(x)
            return find_size(x)
        end
        """,
    "two lists of types without a winner" => """
        function join_two(x::Box, y)
            return 1
        end
        function join_two(x, y::Box)
            return 2
        end
        function join_two(x::Ring, y)
            return 3
        end
        function join_two(x, y::Ring)
            return 4
        end
        function show_join(x, y)
            return join_two(x, y)
        end
        """,
    "more lists of types than the search looks at" => join("struct S$index\n    v::Int\nend\nfunction join_two(x::S$index, y)\n    return 1\nend\nfunction join_two(x, y::S$index)\n    return 2\nend\n" for index in 1:9) *
        join("function join_two(x::S$first, y::S$second)\n    return 3\nend\n" for first in 1:9 for second in 1:9 if (first, second) != (4, 7)) * """
        function show_join(x, y)
            return join_two(x, y)
        end
        """,
    "three methods that accept the same calls" => """
        function area(x::Shape, y::Shape)
            return 1
        end
        function area(x::Union{T,Shape}, y::T) where {T<:Shape}
            return 2
        end
        function area(x::T, y::Union{T,Shape}) where {T<:Shape}
            return 3
        end
        """,
    "a tuple that selects between two methods" => """
        function area(shape::Tuple{Box})
            return 1
        end
        function area(shape::Tuple{Ring})
            return 2
        end
        function show_area(shape::Tuple)
            return area(shape)
        end
        """,
    "a function of the language with two methods for tuples as a value" => """
        function Base.:(==)(x::Box, y::Tuple{Int})
            return true
        end
        function Base.:(==)(x::Ring, y::Tuple{Int})
            return true
        end
        function has_equal(xs::Vector{Any}, y)
            action = isequal
            return action(xs[1], y)
        end
        """,
    "two methods of push! that Julia finds ambiguous" => """
        function Base.push!(list, item::Box)
            return 1
        end
        function Base.push!(list, item::Ring)
            return 2
        end
        function add_item(list, item)
            return push!(list, item)
        end
        """,
    "two methods of show with an error" => """
        function Base.show(io::IO, shape::Box)
            missing_function(io)
        end
        function Base.show(io::IO, shape::Ring)
            missing_function(io)
        end
        function make_text(shape)
            return string(shape)
        end
        function test_text()
            return make_text(Box(1)) == "Box"
        end
        """,
    "two methods of == with an error" => """
        function Base.:(==)(x::Box, y::Box)
            return missing_function(x)
        end
        function Base.:(==)(x::Ring, y::Ring)
            return missing_function(x)
        end
        function is_equal(x, y)
            return x == y
        end
        function has_same_value(x, y)
            return isequal(x, y)
        end
        """,
    "two methods of hash with an error" => """
        function Base.hash(x::Box, seed::UInt64)
            return missing_function(x)
        end
        function Base.hash(x::Ring, seed::UInt64)
            return missing_function(x)
        end
        function make_hash(x)
            return hash(x)
        end
        """,
    "two methods of iterate with an error" => """
        function Base.iterate(x::Box)
            return missing_function(x)
        end
        function Base.iterate(x::Box, state::Int)
            return nothing
        end
        function Base.iterate(x::Ring)
            return missing_function(x)
        end
        function Base.iterate(x::Ring, state::Int)
            return nothing
        end
        function count_parts(x)
            count = 0
            for part in x
                count = count + 1
            end
            return count
        end
        """,
    "two methods with the same default values" => """
        function area(shape::Box, size::Int = 1)
            return size
        end
        function area(shape::Box, size::String = "a")
            return 2
        end
        function show_area(shape::Box)
            return area(shape)
        end
        """,
    "a circle of constants" => """
        const FIRST = SECOND + 1
        const SECOND = THIRD + 1
        const THIRD = FIRST + 1
        """,
    "a circle of structs" => """
        struct Leaf
            stem::Stem
        end
        struct Stem
            leaf::Leaf
            root::Root
        end
        struct Root
            stem::Stem
        end
        """,
    "a circle of abstract types" => """
        abstract type Upper <: Lower end
        abstract type Lower <: Middle end
        abstract type Middle <: Upper end
        struct Leaf <: Middle
        end
        """,
    "a circle of names for types" => """
        const FirstName = Vector{SecondName}
        const SecondName = Vector{FirstName}
        function make_name(x::FirstName)
            return 1
        end
        """,
    "a circle through two closures" => """
        function draw(shape::Box)
            action = part -> draw_part(part)
            return action(shape.inner)
        end
        function draw_part(shape::Box)
            action = part -> draw(part)
            return action(shape)
        end
        function draw_part(shape::Ring)
            action = part -> draw(part)
            return action(Box(shape))
        end
        """,
    "a circle with a written type of one method" => """
        function draw(shape)
            return draw_part(shape)
        end
        function draw_part(shape::Box)::Int
            return draw(shape.inner)
        end
        function draw_part(shape::Ring)
            return draw(shape.inner)
        end
        function draw_part(shape::Tube)
            return draw(shape.inner)
        end
        """,
    "a circle beside another circle" => """
        function draw(shape)
            return draw_part(shape)
        end
        function draw_part(shape::Box)
            return draw(shape.inner)
        end
        function draw_part(shape::Ring)
            return draw_part(shape)
        end
        function draw_part(shape::Tube)
            return draw_rest(shape)
        end
        function draw_rest(shape::Tube)
            return draw_rest(shape)
        end
        """,
    "a chain of types that ends in a circle" => """
        function start(shape)
            return follow(shape)
        end
        function follow(shape::Box)
            return start(shape)
        end
        function follow(shape::Ring)
            return missing_function(shape)
        end
        function use(shape)
            return start(shape) + follow(shape)
        end
        """,
    "the facts of a cycle of calls" => """
        function visit(shape)::Int
            return visit_part(shape) + visit_rest(shape)
        end
        function visit_part(shape::Box)::Int
            println("box")
            return visit(shape.inner)
        end
        function visit_part(shape::Ring)::Int
            println("ring")
            return visit(shape.inner)
        end
        function visit_part(shape::Tube)::Int
            error("tube")
        end
        function visit_rest(shape::Tube)::Int
            error("tube")
        end
        function visit_rest(shape::Box)::Int
            return visit(shape.inner)
        end
        """,
    "the facts of a cycle of exact calls" => """
        function visit(shape::Box)::Int
            return visit_left(shape) + visit_right(shape)
        end
        function visit_left(shape::Box)::Int
            println("left")
            return visit(shape)
        end
        function visit_right(shape::Box)::Int
            println("right")
            return visit(shape)
        end
        """,
    "the facts of a method that calls two methods of the same depth" => """
        function measure_left(shape::Box)::Int
            return 1
        end
        function measure_right(shape::Box)::Int
            return 2
        end
        function measure(shape::Box)::Int
            return measure_left(shape) + measure_right(shape)
        end
        """,
    "the facts of a read of a field that three structs have" => """
        struct Narrow
            width::Int
        end
        struct Wide
            width::Float64
        end
        struct Open
            width::Bool
        end
        function read_width(part)::Any
            return part.width
        end
        """,
    "a run with a call that no method fits" => """
        function area(shape::Box)
            return 1
        end
        function area(shape::Ring)
            return 2
        end
        function area(shape::Tube)
            return 3
        end
        function test_area()
            return area(hide(1)) == 1
        end
        """,
    "values that a program makes from its types" => """
        function area(shape::Box)
            return 1
        end
        function area(shape::Ring)
            return 2
        end
        function area(shape::Tube)
            return 3
        end
        function test_values()
            println(subtypes(Shape))
            println(list_argument_types(area, 1))
            println(Union{Tube,Box,Ring}[Box(1)])
            println(hash(Box))
            println(hash(Box(1)))
            println(typeof(area))
            return false
        end
        """,
    "a program that reads the text of a union" => """
        function test_text()
            text = string(typeof(Union{Tube,Box,Ring}[Box(1)]))
            println(text)
            return text == "Vector{Union{Box, Ring, Tube}}"
        end
        """,
    "a condition that two methods can break" => """
        mutable struct List
            count::Int
        end
        mutable struct Stack
            count::Int
        end
        maintains(List, list -> 0 <= list.count)
        maintains(Stack, stack -> 0 <= stack.count)
        function put_count(x::Union{List,Stack}, count::Int)
            x.count = count
            return
        end
        function put_field(x, name::Symbol, value)
            setfield!(x, name, value)
            return
        end
        function test_put()
            put_count(List(1), -1)
            return true
        end
        """,
    "three results of an open call, and one is the type above the others" => """
        function make_part(shape::Box)::Box
            return shape
        end
        function make_part(shape::Ring)::Ring
            return shape
        end
        function make_part(shape::Tube)::Shape
            return shape
        end
        function copy_part(shape)
            return make_part(shape)
        end
        function get_inner(shape)
            return hide(copy_part(shape).inner)
        end
        function take_shape(shape::Shape)
            return 1
        end
        function use_part(shape)
            return take_shape(copy_part(shape))
        end
        """,
    "a call that is an error only for one of the two result types" => """
        function make_part(shape::Box)::Box
            return shape
        end
        function make_part(shape::Ring)::Ring
            return shape
        end
        function make_part(shape::Tube)::Shape
            return shape
        end
        function copy_part(shape)
            return make_part(shape)
        end
        function take_number(count::Int)
            return count
        end
        function count_part(shape)
            return take_number(copy_part(shape))
        end
        function add_part(shape)
            return copy_part(shape) + 1
        end
        function test_part()
            return copy_part(Box(1)) isa Box
        end
        """,
    "a result that is nothing, where a call has one of the two result types" => """
        function make_part(shape::Box)::Box
            return shape
        end
        function make_part(shape::Ring)::Nothing
            return nothing
        end
        function make_part(shape::Tube)::Shape
            return shape
        end
        function copy_part(shape)
            return make_part(shape)
        end
        """,
    "three results of an open call that are tuples" => """
        function make_part(shape::Box)::Tuple{Box,Int}
            return (shape, 1)
        end
        function make_part(shape::Ring)::Tuple{Ring,Int}
            return (shape, 1)
        end
        function make_part(shape::Tube)::Tuple{Shape,Int}
            return (shape, 1)
        end
        function copy_part(shape)
            return make_part(shape)
        end
        """,
    "a union in braces with two types below a third one" => """
        struct Holder
            parts::Vector{Union{Box,Ring,Shape}}
        end
        function count_parts(parts::Vector{Union{Box,Ring,Shape}})
            return length(parts)
        end
        """,
    "a type parameter that two members of a union can give" => """
        function get_first(parts::Vector{Union{Vector{T},Vector{S}}}) where {T,S}
            return T
        end
        function make_parts()
            return Union{Vector{Box},Vector{Ring}}[]
        end
        function find_first()
            return get_first(make_parts())
        end
        function test_first()
            return find_first() === Box
        end
        """,
    "a union of two types below a type of the language" => """
        struct Money <: Signed
            count::Int
        end
        struct Cents <: Signed
            count::Int
        end
        function add_all(x::Union{Money,Cents}, y)
            return 1
        end
        function Base.:(+)(x::Union{Money,Cents}, y)
            return 1
        end
        """,
    "a hash of a type with two methods of ==" => """
        function Base.:(==)(x::Box, y::Shape)
            return true
        end
        function Base.:(==)(x::Shape, y::Box)
            return true
        end
        function make_hash(x::Box)
            return hash(x)
        end
        """,
    "a call of a value with two methods" => """
        function (shape::Box)(count::Int)
            return 1
        end
        function (shape::Box)(text::String)
            return 1
        end
        function (shape::Box)(other::Ring)
            return 1
        end
        function (shape::Box)(other::Tube)
            return 1
        end
        function call_shape(shape::Box)
            return shape(true)
        end
        """,
    "a program without a fault" => """
        function area(shape::Box)
            return 1
        end
        function area(shape::Ring)
            return 2
        end
        function area(shape::Shape)
            return 3
        end
        function show_area(shape::Union{Box,Ring,Tube})
            return area(shape)
        end
        function test_area()
            return show_area(Tube(1)) == 3
        end
        """]

list_examples() = [Case(name, SHAPES * text) for (name, text) in EXAMPLES]

# ---------------------------------------------------------------------------------------------------------------- the random programs

const CIRCLE_TYPES = """
    abstract type Shape end
    abstract type Flat <: Shape end
    struct A1 <: Flat
        v::Any
    end
    struct A2 <: Flat
        v::Any
    end
    struct A3 <: Shape
        v::Any
    end
    struct P1{T} <: Shape
        v::Any
        w::T
    end
    function hide(x)::Any
        return x
    end
    """
const CIRCLE_ARGUMENTS = ["x::A1" => "x.v", "x::A2" => "x.v", "x::A3" => "x.v", "x::P1" => "x.v", "x::P1{T}" => "x.v", "x::P1{Int}" => "x.v", "x::Flat" => "x.v", "x::Shape" => "x.v", "x::Union{A1,A2}" => "x.v",
                          "x::Union{A1,Nothing}" => "x", "x::Union{A3,Nothing}" => "x", "x::Int" => "x", "x::Vector{Int}" => "x[1]", "x" => "x"]

"""
A random program in which methods with open types call each other. Most methods have no written result type. Some have an error of their own, and some have a second argument, so two methods can fit
a call without a winner.
"""
function make_circle_program(random)
    names = ["f$index" for index in 1:rand(random, 1:4)]
    texts = Dict{String,String}()
    for _ in 1:rand(random, 3:9)
        name, (argument, value) = rand(random, names), rand(random, CIRCLE_ARGUMENTS)
        second = rand(random) < 0.15 ? rand(random, (", y", ", y::A1", ", y::Shape")) : ""
        result = rand(random) < 0.2 ? rand(random, ("::Any", "::Int")) : ""
        bound = contains(argument, "{T}") ? " where {T}" : ""
        call() = (other = rand(random, names); rand(random) < 0.2 ? "$other($value, hide($value))" : rand(random) < 0.3 ? "$other(hide($value))" : "$other($value)")
        lines = String[]
        rand(random) < 0.15 && push!(lines, rand(random, ("missing_function(x)", "x.missing", "println(\"text\")", "hide(x, x)")))
        for _ in 1:rand(random, 0:2)
            push!(lines, rand(random, ("y1 = $(call())", call(), "x isa Int && return $(call())", "action = z -> $(call())\n    action(1)")))
        end
        push!(lines, "return " * (result == "::Int" ? "1" : rand(random, ("1", "\"a\"", "nothing", call(), call(), call(), call()))))
        texts["$name($argument$second"] = "function $name($argument$second)$result$bound\n    $(join(lines, "\n    "))\nend\n"
    end
    text = CIRCLE_TYPES * join(texts[key] for key in sort!(collect(keys(texts))))
    for index in 1:rand(random, 1:3)
        value = rand(random, ("A1(A2(1))", "A2(1)", "A3(nothing)", "P1{Int}(A1(1), 2)", "nothing", "1", "[1]"))
        text *= "function test_$index()\n    x = $(rand(random, names))($(rand(random, (value, "hide($value)"))))\n    return x === nothing || x !== nothing\nend\n"
    end
    return text
end

"A random program of the tests. Most programs get calls of a function that is not there, so some of their methods have an error, and each second one gets tests that run it."
function make_damaged_program(random)
    text, runs = make_language_program(random)
    heads = [found.offset + ncodeunits(found.match) for found in eachmatch(r"^function [^\n]*\n"m, text)]
    chosen = rand(random) < 0.8 ? sort!(rand(random, heads, rand(random, 1:4)); rev = true) : Int[]
    for (index, place) in enumerate(chosen)
        text = text[1:prevind(text, place)] * "    missing_function_$index()\n" * text[place:end]
    end
    if rand(random, Bool)
        text *= join("function test_$name()\n    return $name(\"3 14 15\") != \"\"\nend\n" for name in runs)
    end
    return TEXT_FUNCTIONS * text
end

# ---------------------------------------------------------------------------------------------------------------- the answers

# The text of a method, such as `isless(Color, Color)` or `area(Union{Box,Tuple{Int}})`.
const METHOD = r"[^\s(\x60]+\((?:[^()]|\([^()]*\))*\)"
const LIST_STARTS = r"the methods for these values are |the methods for this value are |exists as |calls itself through |gives a closure of its own to "

sort_methods(list, separator) = join(sort([found.match for found in eachmatch(METHOD, list)]), separator)

"The text of a union with its members in the order of the alphabet, also the members of a union in the braces of a member."
function sort_union(text)
    members = [sort_names(found.match) for found in eachmatch(r"(?:[^{},]|(\{(?:[^{}]|(?1))*\}))+", chop(text; head = 6, tail = 1))]
    return "Union{$(join(sort(strip.(members)), ','))}"
end

"""
A text in which each list of names has the order of the alphabet: the members of a union, the methods of a function, those of a call without a winner, those of a circle, and the parts of a message
with many errors.
"""
function sort_names(text)
    text = replace(text, r"Union(\{(?:[^{}]|(?1))*\})" => sort_union)
    text = replace(text, Regex("(?<=$(LIST_STARTS.pattern))$(METHOD.pattern)(, $(METHOD.pattern))+") => list -> sort_methods(list, ", "))
    text = replace(text, Regex("(?<= fits )$(METHOD.pattern)( and $(METHOD.pattern))+") => list -> sort_methods(list, " and "))
    return contains(text, " has no keyword ") ? join(sort(split(text, "; ")), "; ") : text
end

"The text of a value of an answer. With `is_sorted`, each list, also the ones in the text of a message, has the order of the alphabet."
function write_part(value, is_sorted)
    value isa AbstractDict && return "{" * join(("$key: $(write_part(value[key], is_sorted))" for key in sort!(collect(keys(value)))), ", ") * "}"
    if value isa AbstractVector
        parts = [write_part(part, is_sorted) for part in value]
        return "[" * join(is_sorted ? sort!(parts) : parts, ", ") * "]"
    end
    return is_sorted ? sort_names(string(value)) : string(value)
end

const NAME_KEYS = ("slot", "test", "thing", "method")

"The name of an entry of a list: the definition, the test or the thing that it is about, or `nothing`."
function find_entry_name(value)
    value isa AbstractDict || return nothing
    for key in NAME_KEYS
        haskey(value, key) && return string(value[key])
    end
    return nothing
end

# The numbers of the programs, the counts of the compiled functions, which show only what the store had before, and the times.
const LEFT_OUT = ("program", "code", "compiled", "compiled_count", "newer", "time", "seconds", "milliseconds", "run")

"Put each part of an answer into a list, as its place and its value. An entry of a list that is about a definition has the place of this definition."
function list_parts!(parts, place, value)
    if value isa AbstractDict
        foreach(key -> key in LEFT_OUT || list_parts!(parts, "$place.$key", value[key]), sort!(collect(keys(value))))
    elseif value isa AbstractVector && !isempty(value) && all(entry -> find_entry_name(entry) !== nothing, value)
        names = find_entry_name.(value)
        push!(parts, "$place, the order" => names)
        for name in unique(names)
            entries = [filter(pair -> !(first(pair) in NAME_KEYS), entry) for entry in value[names .== name]]
            length(entries) == 1 ? list_parts!(parts, "$place[$name]", only(entries)) : push!(parts, "$place[$name]" => entries)
        end
    else
        push!(parts, place => value)
    end
    return parts
end

"The functions of the program in a text, each one time."
list_function_names(text) = unique(found[1] for found in eachmatch(r"^function ([\w.!]+)\("m, text))

"""
The parts of all answers about one program, which the probe puts on a new branch. `library` is the branch with the functions that the program needs beside its own text. A large program gets only
the answers of `set` and `test`.
"""
function ask_all(send, branch, case; library = "main", is_large = false, is_built = false)
    parts = Pair{String,Any}[]
    # The check of a large program needs minutes.
    send_long(arguments...; options...) = send(arguments...; limit = 1200, options...)
    number = ask_json(send, "branch", branch, library)["program"]
    answer = ask_json(send_long, "set", branch, "--from", string(number), "--all"; input = (startswith(case.text, "# group ") ? "" : "# group a.gl\n\n") * case.text)
    list_parts!(parts, "set", answer)
    haskey(answer, "changes") || return parts
    list_parts!(parts, "test", ask_json(send_long, "test", branch, "--all"))
    is_large && return parts
    slots = [entry["slot"] for entry in answer["changes"] if entry["slot"] != "a.gl"]
    list_parts!(parts, "uses", ask_json(send, "uses", branch, unique(first.(split.(slots, '(')))..., "--all"))
    list_parts!(parts, "show", ask_json(send, "show", branch, slots...))
    for name in list_function_names(case.text)
        if startswith(name, "test_")
            list_parts!(parts, "explain[$name()]", ask_json(send, "explain", branch, "$name()"))
        elseif startswith(name, "run_")
            is_built && push!(parts, "executable[$name()]" => run_executable(send, branch, name))
        else
            list_parts!(parts, "facts[$name]", ask_json(send, "explain", branch, name, "--facts"))
        end
    end
    return parts
end

"What the executable of a function gives: its exit code and what it prints, or the answer of `build` without one. The text of an executable ends with a line that names the program."
function run_executable(send, branch, name)
    return mktempdir() do folder
        path = joinpath(folder, "test")
        answer = ask_json(send, "build", branch, "$name()", path)
        isfile(path) || return delete!(answer, "program")
        errors = IOBuffer()
        process = run(pipeline(ignorestatus(`$path`); stdout = devnull, stderr = errors))
        return Dict("exit" => process.exitcode, "errors" => first(split(String(take!(errors)), '\n')))
    end
end

"For each program and each place of its answers, the values with the stores that gave them."
const Variants = Dict{Tuple{Int,String},Dict{String,Vector{Int}}}

make_variants() = Dict{Bool,Variants}(false => Variants(), true => Variants())

"Add the parts of the answers about the program with the number `index` in one store. The names in a place have one order of the members of a union."
function add_parts!(found, index, parts, store)
    for (place, value) in parts, is_sorted in (false, true)
        push!(get!(() -> Int[], get!(() -> Dict{String,Vector{Int}}(), found[is_sorted], (index, sort_names(place))), write_part(value, is_sorted)), store)
    end
end

"Give all programs to one new store after the other."
function compare_stores(cases, stores; options...)
    found = make_variants()
    for store in stores
        seconds = @elapsed mktempdir() do folder
            # The seeds of two stores have a distance that is larger than the number of programs in one store, so no two programs get the same numbers.
            with_new_server(folder; seed = 1_000_000 * store) do send
                for (index, case) in enumerate(cases)
                    parts = ask_all(send, "case$index", case; options...)
                    # A request that stops with a fault of the server is a fault of its own, also when each store has it.
                    for (place, value) in parts
                        value isa AbstractString && contains(value, "a fault in the server") && println("store $store, $(case.name), $place: $value")
                    end
                    add_parts!(found, index, parts, store)
                end
            end
        end
        println("store $store: ", round(seconds; digits = 1), " s")
        flush(stdout)
    end
    return found
end

# ---------------------------------------------------------------------------------------------------------------- an instance

"The program of an instance whose variable holds a function with two methods, for the texts of the two methods."
make_instance_program(first_body, second_body) = """
    struct Box
        size::Int
    end
    struct Ring
        size::Int
    end
    struct Cell
        compute::Function
    end
    function triple(value::Box)
        return $first_body
    end
    function triple(value::Ring)
        return $second_body
    end
    function make_cell()
        return Cell(triple)
    end
    """

"What an instance of each new store says about a request after both methods of the function in its variable got an error."
function compare_instances(stores)
    found = make_variants()
    for store in stores
        mktempdir() do folder
            with_new_server(folder; seed = 1_000_000 * store) do send
                ask_json(send, "set", "main"; input = make_instance_program("3 * value.size", "4 * value.size"))
                ask_json(send, "start", "main", "a")
                ask_json(send, "evaluate", "a", "cell = make_cell()")
                ask_json(send, "set", "main"; input = make_instance_program("3 * other", "4 * another"))
                ask_json(send, "update", "a")
                parts = Pair{String,Any}[]
                list_parts!(parts, "evaluate", ask_json(send, "evaluate", "a", "cell.compute(Box(4))"))
                ask_json(send, "stop", "a")
                add_parts!(found, 1, parts, store)
            end
        end
    end
    return found
end

# ---------------------------------------------------------------------------------------------------------------- a large program

"A program without the definitions that have one of some lines. A definition starts after an empty line, at the start of its line."
function remove_definitions(text, refused_lines)
    lines = split(text, '\n')
    starts = [index for index in eachindex(lines) if index == 1 || isempty(lines[index-1]) && !isempty(lines[index]) && !startswith(lines[index], ' ')]
    refused = Set(searchsortedlast(starts, line) for line in refused_lines)
    kept = [lines[start:(place < length(starts) ? starts[place+1] - 1 : end)] for (place, start) in enumerate(starts) if !(place in refused)]
    return join(reduce(vcat, kept), '\n')
end

"""
Put a large program on some branches of one new store, and write the parts of the answers about each branch into a file of `answer_folder`: a place, the value with its order, and the value with each
list in the order of the alphabet. A branch has other long numbers than the one before. With a folder in `library`, the store loads it first. No branch starts that would end after `seconds`.
"""
function write_large_answers(case, store, branch_count, library, seconds, answer_folder)
    mkpath(answer_folder)
    start, longest = time(), 0.0
    mktempdir() do folder
        with_new_server(folder; seed = 1_000_000 * store) do send
            source = "main"
            if !isempty(library)
                code, answer = send("load", library, "library"; limit = 1200)
                code == 0 || error("the store did not load the library: $answer")
                source = "library"
                println("the library: ", round(time() - start; digits = 1), " s")
            end
            for branch in 1:branch_count
                time() - start + 1.2 * longest < seconds || break
                branch_seconds = @elapsed parts = ask_all(send, "case$branch", case; library = source, is_large = true)
                # The reader refuses the whole text because of some definitions. The program is then the text without them.
                round_count = 0
                while (place = findfirst(((name, _),) -> name == "set.errors", parts)) !== nothing && !isempty(last(parts[place])) && round_count < 40
                    round_count += 1
                    refused_lines = [error["line"] for error in last(parts[place])]
                    case = Case(case.name, remove_definitions(case.text, refused_lines))
                    println("round $round_count: without the definitions with $(length(refused_lines)) refused lines, $(count('\n', case.text)) lines")
                    flush(stdout)
                    branch_seconds = @elapsed parts = ask_all(send, "case$branch-$round_count", case; library = source, is_large = true)
                end
                longest = max(longest, branch_seconds)
                open(joinpath(answer_folder, "$(case.name)-$store-$branch.tsv"), "w") do file
                    for (place, value) in parts
                        println(file, join(replace.((place, write_part(value, false), write_part(value, true)), '\t' => ' ', '\n' => '⏎'), '\t'))
                    end
                end
                errors = count(((place, _),) -> occursin(r"^set\.errors\[.*\]\.line$", place), parts)
                println("store $store, branch $branch: $(round(branch_seconds; digits = 1)) s, $errors definitions with one error, ",
                        join(("$place $value" for (place, value) in parts if contains(place, r"^set\.\w+(_count|\.passed)$")), ", "))
                flush(stdout)
            end
        end
    end
end

"The parts of the answers in some files, each one as a store of its own."
function read_answers(paths)
    found = make_variants()
    for (store, path) in enumerate(paths), line in eachline(path)
        place, value, sorted_value = split(line, '\t')
        for (is_sorted, text) in (false => value, true => sorted_value)
            push!(get!(() -> Int[], get!(() -> Dict{String,Vector{Int}}(), found[is_sorted], (1, sort_names(place))), String(text)), store)
        end
    end
    return found
end

# ---------------------------------------------------------------------------------------------------------------- the report

"The place of a part without the names in it."
find_place_form(place) = replace(place, r"\[(?:[^\[\]]|\[[^\]]*\])*\]" => "[·]")

"The form of a text: each name of a definition is `·`, and each number is `#`."
function find_form(text)
    text = replace(text, r"\"(?:[^\"\\]|\\.)*\"" => "\"…\"")
    text = replace(text, r"[\w!.]+(\{[^()]*?\})?\((?:[^()]|\([^()]*\))*\)( where \{[^}]*\})?" => "·")
    text = replace(text, r"·(, ·)+" => "·, …")
    return first(replace(text, r"\b\d+\b" => "#"), 200)
end

"The places of the answers that some stores give in another way, or not at all: those with another content, and those with only another order."
function find_differences(found, stores)
    is_different(values) = length(values) > 1 || length(only(Base.values(values))) < length(stores)
    content = Dict(key => values for (key, values) in found[true] if is_different(values))
    order = Dict(key => values for (key, values) in found[false] if is_different(values) && !haskey(content, key))
    return (; content, order)
end

"Print the values of one place with the counts of the stores that gave them."
function print_values(values, store_count)
    for (value, seen) in sort!(collect(values); by = pair -> (-length(last(pair)), first(pair)))
        println("      ", lpad(length(seen), 3), " stores: ", first(replace(value, '\n' => "⏎"), 400))
    end
    missing_count = store_count - sum(length, Base.values(values))
    missing_count > 0 && println("      ", lpad(missing_count, 3), " stores: the answer does not have this part")
end

# The places where a choice of the compiler shows first. Each other place follows from one of them.
const FIRST_PLACES = [r"^set\.error", r"^set\.warnings", r"^set\.tests\.problems", r"^set\.changes.*result", r"^show.*blocked_by", r"^show", r"^set", r"^facts", r"^executable", r"^explain", r""]

"""
The differences of each program, one for each choice: a place, its values, and the count of all places with this choice. A choice of the compiler divides the stores in one way, so two places that
divide the stores in the same way show the same choice.
"""
function find_choices(places)
    choices = Dict{Tuple{Int,Set{Vector{Int}}},Vector{String}}()
    for ((index, place), values) in places
        push!(get!(() -> String[], choices, (index, Set(Base.values(values)))), place)
    end
    return map(sort!(collect(choices); by = ((key, uses),) -> (key[1], minimum(uses)))) do ((index, _), uses)
        place = argmin(place -> (findfirst(start -> contains(place, start), FIRST_PLACES), endswith(place, "the order"), place), uses)
        return (; index, place, values = places[(index, place)], count = length(uses))
    end
end

"Print one line for each form of a choice, with its count and the smallest program that shows it. Return the number of the programs with a difference of the content."
function report(cases, found, stores, folder)
    differences = find_differences(found, stores)
    for (kind, places) in pairs(differences)
        choices = find_choices(places)
        forms = Dict{String,typeof(choices)}()
        for choice in choices
            is_text = endswith(choice.place, r"\.(message|reason|errors|step)")
            form = find_place_form(choice.place) * (is_text ? ": " * join(sort!(unique(find_form.(keys(choice.values)))), " | ") : "")
            push!(get!(() -> empty(choices), forms, form), choice)
        end
        println("\n$kind: $(length(unique(first.(keys(places))))) of $(length(cases)) programs, $(length(choices)) choices, $(length(places)) parts")
        for (number, (form, uses)) in enumerate(sort!(collect(forms); by = pair -> (-length(last(pair)), first(pair))))
            choice = argmin(choice -> (ncodeunits(cases[choice.index].text), choice.place), uses)
            println("  $number. $form\n    $(length(unique(choice.index for choice in uses))) programs. The smallest one is $(cases[choice.index].name), $(choice.place), and $(choice.count - 1) other places")
            print_values(choice.values, length(stores))
            isempty(folder) || write(joinpath(mkpath(folder), "$kind-$number.gl"), cases[choice.index].text)
        end
    end
    return length(unique(first.(keys(differences.content))))
end

"""
Print the choices of each program, and for a program without one the errors, the warnings and what blocks its functions. So a reader sees whether a small program shows its place.
"""
function report_programs(cases, found, stores)
    differences = find_differences(found, stores)
    for (index, case) in enumerate(cases)
        println("\n", case.name)
        for (kind, places) in pairs(differences), choice in find_choices(filter(pair -> first(first(pair)) == index, places))
            println("  $kind: $(choice.place), and $(choice.count - 1) other places")
            print_values(choice.values, length(stores))
        end
        any(key -> first(key) == index, keys(differences.content)) && continue
        for ((number, place), values) in sort!(collect(found[true]); by = first)
            number == index && contains(place, r"^(set\.(errors|warnings|error|message)|set\.tests\.\w+\[.*(reason|error_in)|show\.things\[.*blocked_by|executable|evaluate)") && !contains(place, "the order") || continue
            value = first(keys(values))
            value in ("nothing", "[]") || println("  equal: $place: ", first(replace(value, '\n' => "⏎"), 260))
        end
    end
end

# ---------------------------------------------------------------------------------------------------------------- the smallest program

"""
The smallest part of a program whose answers have a difference at a place of one form. The search takes one definition out after the other, and puts the program on many branches of one store, whose
things have other numbers on each branch.
"""
function shrink_program(text, form, kind; branch_count = 24)
    return mktempdir() do folder
        with_new_server(folder; seed = 7) do send
            branch_number = 0
            function has_difference(parts)
                found = make_variants()
                for index in 1:branch_count
                    branch_number += 1
                    add_parts!(found, 1, ask_all(send, "part$branch_number", Case("part", join(parts))), index)
                    index in (6, branch_count) && any(((_, place),) -> find_place_form(place) == form, keys(find_differences(found, 1:index)[kind])) && return true
                end
                return false
            end
            parts = [found.match for found in eachmatch(r"^(?:(?:mutable )?struct|function|module)\b.*?^end\n+|^[^\n]*\n+"ms, text)]
            has_difference(parts) || return error("the program has no difference at a place of the form $form")
            size = length(parts) ÷ 2
            while size > 0
                start = 1
                while start <= length(parts)
                    fewer = [parts[1:start-1]; parts[min(start + size, end + 1):end]]
                    has_difference(fewer) ? (parts = fewer) : (start += size)
                end
                size ÷= 2
            end
            return join(parts)
        end
    end
end

function main(arguments)
    options = Dict("--stores" => "20", "--seed" => "1", "--first-store" => "1", "--build" => "no", "--programs" => "", "--by-program" => "no", "--only" => "", "--kind" => "content",
                   "--library" => "", "--branches" => "2", "--seconds" => "800", "--answers" => "")
    names = String[]
    while !isempty(arguments)
        argument = popfirst!(arguments)
        startswith(argument, "--") ? (options[argument] = popfirst!(arguments)) : push!(names, argument)
    end
    kind = popfirst!(names)
    seed, first_store = parse(Int, options["--seed"]), parse(Int, options["--first-store"])
    if kind == "shrink"
        println(shrink_program(read(names[1], String), names[2], Symbol(options["--kind"])))
        return 0
    elseif kind == "large"
        write_large_answers(Case(first(splitext(basename(names[1]))), read(names[1], String)), first_store, parse(Int, options["--branches"]), options["--library"], parse(Int, options["--seconds"]),
                            options["--answers"])
        return 0
    elseif kind == "answers"
        return report([Case("the program", "")], read_answers(names), eachindex(names), "") == 0 ? 0 : 1
    end
    stores = first_store:(first_store + parse(Int, options["--stores"]) - 1)
    if kind == "instances"
        cases = [Case("an instance with a function that has two methods with an error", make_instance_program("3 * other", "4 * another"))]
        found = compare_instances(stores)
        report_programs(cases, found, stores)
        return report(cases, found, stores, "") == 0 ? 0 : 1
    end
    count = kind in ("circles", "language") ? parse(Int, names[1]) : 0
    make(make_text) = [Case("$kind $number", make_text(MersenneTwister(number))) for number in seed:(seed + count - 1)]
    cases = kind == "examples" ? filter(case -> contains(case.name, options["--only"]), list_examples()) : kind == "circles" ? make(make_circle_program) : kind == "language" ? make(make_damaged_program) :
            [Case(basename(name), read(name, String)) for name in names]
    count == 1 && println(only(cases).text)
    found = compare_stores(cases, stores; is_built = options["--build"] == "yes")
    println("$(length(cases)) programs, $(length(stores)) stores, $(length(found[true])) parts of the answers")
    options["--by-program"] == "yes" && report_programs(cases, found, stores)
    return report(cases, found, stores, options["--programs"]) == 0 ? 0 : 1
end

exit(main(copy(ARGS)))
