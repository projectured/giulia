START = '''function hide(value)::Any
    return value
end

'''
CASES = [
("own showerror of the reason", '''struct Broken <: Exception
    code::Int
end

function Base.showerror(io::IO, exception::Broken)
    print(io, "broken ", exception.code)
end

function test_a()
    throw(Broken(3))
end
''', ['''function Base.showerror(io::IO, exception::Broken)
    print(io, "very broken ", exception.code)
end
'''], ['showerror(IO, Broken)']),
("a new showerror of the reason", '''struct Broken <: Exception
    code::Int
end

function test_a()
    throw(Broken(3))
end
''', ['''function Base.showerror(io::IO, exception::Broken)
    print(io, "very broken ", exception.code)
end
'''], ['showerror(IO, Broken)']),
("a new showerror for an abstract type above", '''abstract type Fault <: Exception end

struct Broken <: Fault
    code::Int
end

function test_a()
    throw(hide(Broken(3)))
end
''', ['''function Base.showerror(io::IO, exception::Fault)
    print(io, "a fault")
end
'''], ['showerror(IO, Fault)']),
("a new show in the reason of the default showerror", '''struct Part
    size::Int
end

struct Broken <: Exception
    part::Part
end

function test_a()
    throw(Broken(Part(3)))
end
''', ['''function Base.show(io::IO, part::Part)
    print(io, "part ", part.size)
end
'''], ['show(IO, Part)']),
("a new show for an array of open values", '''struct Part
    size::Int
end

function test_a()
    return string(Any[hide(Part(3))]) == "Any[Part(3)]"
end
''', ['''function Base.show(io::IO, part::Part)
    print(io, "part ", part.size)
end
'''], ['show(IO, Part)']),
("a new convert into a field of an open struct", '''struct Meter
    size::Int
end

struct Box{T}
    value::T
end

function make_box(::Type{T}, value) where {T}
    return Box{T}(value)
end

function test_a()
    return make_box(Meter, hide(3)).value.size == 3
end
''', ['''function Base.convert(::Type{Meter}, size::Int)::Meter
    return Meter(size)
end
'''], ['convert(Type{Meter}, Int)']),
("a new convert into an element", '''struct Meter
    size::Int
end

function put(list, value)
    push!(list, value)
    return list
end

function test_a()
    return put(hide(Meter[]), hide(3))[1].size == 3
end
''', ['''function Base.convert(::Type{Meter}, size::Int)::Meter
    return Meter(size)
end
'''], ['convert(Type{Meter}, Int)']),
("a new convert by setfield of an open value", '''struct Meter
    size::Int
end

mutable struct Desk
    width::Meter
end

function put(desk, name, value)
    setfield!(desk, name, value)
    return desk
end

function change(desk, value)
    desk.width = value
    return desk
end

function test_a()
    return change(hide(Desk(Meter(1))), hide(3)).width.size == 3
end
''', ['''function Base.convert(::Type{Meter}, size::Int)::Meter
    return Meter(size)
end
'''], ['convert(Type{Meter}, Int)']),
("subtypes of a type that only the run knows", '''abstract type Shape end

struct Circle <: Shape
    size::Int
end

function count_below(type)
    return length(subtypes(type))
end

function test_a()
    return count_below(hide(Shape)) == 1
end
''', ['''struct Square <: Shape
    size::Int
end
'''], ['Square']),
("subtypes of the type above a value", '''abstract type Shape end

struct Circle <: Shape
    size::Int
end

function test_a()
    return length(subtypes(supertype(typeof(hide(Circle(1)))))) == 1
end
''', ['''struct Square <: Shape
    size::Int
end
'''], ['Square']),
("subtypes with a type parameter", '''abstract type Shape end

struct Circle <: Shape
    size::Int
end

function count_below(::Type{T}) where {T}
    return length(subtypes(T))
end

function test_a()
    return count_below(Shape) == 1
end
''', ['''abstract type Round <: Shape end
'''], ['Round']),
("subtypes below subtypes by a loop", '''abstract type Shape end

abstract type Round <: Shape end

struct Circle <: Round
    size::Int
end

function count_all(type::DataType)
    count = 1
    for below in subtypes(type)
        count = count + count_all(below)
    end
    return count
end

function test_a()
    return count_all(Shape) == 3
end
''', ['''struct Ball <: Round
    size::Int
end
'''], ['Ball']),
("list_argument_types of an open function", '''function area(x::Int)
    return x
end

function test_a()
    return length(list_argument_types(hide(area), 1)) == 1
end
''', ['''function area(x::String)
    return 0
end
'''], ['area(String)']),
("hasmethod with an abstract type", '''abstract type Shape end

struct Circle <: Shape
    size::Int
end

function area(x::Int)
    return x
end

function test_a()
    return !hasmethod(area, Tuple{Circle})
end
''', ['''function area(x::Shape)
    return 0
end
'''], ['area(Shape)']),
("a call of an open value of an abstract type", '''abstract type Shape end

struct Circle <: Shape
    size::Int
end

function call_it(shape)
    return shape(2)
end

function test_a()
    return call_it(hide(Circle(1))) == 3
end
''', ['''function (shape::Shape)(more::Int)
    return shape.size + more
end
'''], ['(::Shape)(Int)']),
("a helper of a macro", '''function choose_number()
    return 3
end

macro pick()
    return choose_number()
end

function test_a()
    return @pick() == 3
end
''', ['''function choose_number()
    return 4
end
'''], ['choose_number()']),
("a constant of a macro", '''const LIMIT = 3

macro pick()
    return LIMIT
end

function get_it()
    return @pick()
end

function test_a()
    return get_it() == 3
end
''', ['''const LIMIT = 4
'''], ['LIMIT']),
("a method that a macro selects", '''function describe(x)
    return 1
end

macro pick(value)
    return describe(value)
end

function test_a()
    return @pick(a) == 1
end
''', ['''function describe(x::Symbol)
    return 2
end
'''], ['describe(Symbol)']),
("a rename in a text of a value", '''struct Box
    size::Int
end

function test_a()
    return string(hide(Box(1))) == "Box(1)"
end
''', [('rename Box Crate', None)], ['Crate']),
("a rename of a field in propertynames", '''struct Box
    size::Int
end

function test_a()
    return propertynames(hide(Box(1))) == (:size,)
end
''', [('rename Box.size width', None)], ['Box.width']),
("a rename of a function in nameof", '''function area(x::Int)
    return x
end

function test_a()
    return nameof(hide(area)) == :area
end
''', [('rename area surface', None)], ['surface']),
("a rename of a type in the name of a subtype", '''abstract type Shape end

struct Circle <: Shape
    size::Int
end

function test_a()
    return string(subtypes(hide(Shape))) == "Any[Circle]"
end
''', [('rename Circle Ring', None)], ['Ring']),
("a scoped value by a computed constant", '''function get_start()
    return 3
end

const DEPTH = ScopedValue(get_start())

function test_a()
    return DEPTH[] == 3
end
''', ['''function get_start()
    return 4
end
'''], ['get_start()']),
("maintains with an own index", '''struct Items
    list::Vector{Int}
end

function Base.getindex(items::Items, place::Int)::Int
    return items.list[place]
end

struct Page
    items::Items
    maintains items[1] > 0
end

function test_a()
    return Page(Items([1])).items.list[1] == 1
end
''', ['''function Base.getindex(items::Items, place::Int)::Int
    return items.list[place] - 1
end
'''], ['getindex(Items, Int)']),
("an own iterate by a loop over an open value", '''struct Items
    list::Vector{Int}
end

function add_all(items)
    total = 0
    for item in items
        total = total + item
    end
    return total
end

function test_a()
    return add_all(hide(Items([1, 2]))) == 3
end
''', ['''function Base.iterate(items::Items)
    return iterate(items.list)
end

function Base.iterate(items::Items, state)
    return iterate(items.list, state)
end
'''], ['iterate(Items)', 'iterate(Items, Any)']),
("an own iterate by a splat of an open value", '''struct Items
    list::Vector{Int}
end

function add(a, b)
    return a + b
end

function test_a()
    return add(hide(Items([1, 2]))...) == 3
end
''', ['''function Base.iterate(items::Items)
    return iterate(items.list)
end

function Base.iterate(items::Items, state)
    return iterate(items.list, state)
end
'''], ['iterate(Items)', 'iterate(Items, Any)']),
("an own iterate by an assignment of two names", '''struct Items
    list::Vector{Int}
end

function test_a()
    a, b = hide(Items([1, 2]))
    return a + b == 3
end
''', ['''function Base.iterate(items::Items)
    return iterate(items.list)
end

function Base.iterate(items::Items, state)
    return iterate(items.list, state)
end
'''], ['iterate(Items)', 'iterate(Items, Any)']),
("an own equality in tuples", '''struct Own
    size::Int
    name::String
end

function test_a()
    return (hide(Own(1, "a")), 1) == (Own(1, "b"), 1)
end
''', ['''function Base.:(==)(a::Own, b::Own)::Bool
    return a.size == b.size
end
'''], ['==(Own, Own)']),
("an own equality in an array of open values", '''struct Own
    size::Int
    name::String
end

function is_same(a, b)
    return a == b
end

function test_a()
    return is_same(hide(Any[Own(1, "a")]), hide(Any[Own(1, "b")]))
end
''', ['''function Base.:(==)(a::Own, b::Own)::Bool
    return a.size == b.size
end
'''], ['==(Own, Own)']),
("an own order in tuples", '''struct Own
    size::Int
end

function test_a()
    return (hide(Own(1)), 1) < (Own(2), 1)
end
''', ['''function Base.isless(a::Own, b::Own)::Bool
    return a.size < b.size
end
'''], ['isless(Own, Own)']),
("an own hash", '''struct Own
    size::Int
end

function test_a()
    return hash(hide(Own(1))) == hash(hide((Own(1), 2)[1])) && hash(hide(Own(1)), UInt64(0)) != UInt64(7)
end
''', ['''function Base.hash(own::Own, seed::UInt64)::UInt64
    return UInt64(7)
end
'''], ['hash(Own, UInt64)']),
("an own hasproperty by propertynames", '''struct Own
    size::Int
end

function test_a()
    return hasproperty(hide(Own(1)), :size)
end
''', ['''function Base.propertynames(own::Own)
    return (:width,)
end
'''], ['propertynames(Own)']),
("an own setproperty of an open value", '''mutable struct Own
    size::Int
end

function change(own)
    own.size = 2
    return own
end

function test_a()
    return getfield(change(hide(Own(1))), :size) == 2
end
''', ['''function Base.setproperty!(own::Own, name::Symbol, value)
    return value
end
'''], ['setproperty!(Own, Symbol, Any)']),
("an invoke with types", '''function area(x::Any)
    return 1
end

function test_a()
    return invoke(area, Tuple{Any}, 2) == 1
end
''', ['''function area(x::Any)
    return 2
end
'''], ['area(Any)']),
("a default value of a keyword", '''function get_size()
    return 3
end

function area(; size = get_size())
    return size
end

function test_a()
    return hide(area)() == 3
end
''', ['''function get_size()
    return 4
end
'''], ['get_size()']),
("a method for a type of a function", '''function area(x)
    return 1
end

function apply(action, x)
    return action(x)
end

function test_a()
    return apply(hide(area), 1) == 1
end
''', ['''function apply(::typeof(area), x)
    return 2
end
'''], ['apply(typeof(area), Any)']),
("an alias of a union", '''const Number2 = Union{Int,Float64}

function area(x::Number2)
    return 1
end

function area(x)
    return 2
end

function test_a()
    return area(hide(1.5)) == 1
end
''', ['''const Number2 = Union{Int,String}
'''], ['Number2']),
("a type goes above another one", '''abstract type Shape end

abstract type Round end

struct Circle <: Round
    size::Int
end

function area(x::Shape)
    return 1
end

function area(x)
    return 2
end

function test_a()
    return area(hide(Circle(1))) == 2
end
''', ['''abstract type Round <: Shape end
'''], ['Round']),
("an own write for an own output", '''struct Quiet <: IO
    parts::Vector{String}
end

function Base.write(io::Quiet, text::String)::Int
    push!(io.parts, text)
    return ncodeunits(text)
end

function test_a()
    quiet = Quiet(String[])
    print(hide(quiet), "a", 1)
    return length(quiet.parts) > 0 && quiet.parts[1] == "a"
end
''', ['''function Base.write(io::Quiet, text::String)::Int
    push!(io.parts, "b")
    return ncodeunits(text)
end
'''], ['write(Quiet, String)']),
]
