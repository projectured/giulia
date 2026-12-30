START = '''function hide(value)::Any
    return value
end

'''
SHAPES='''abstract type Shape end

struct Circle <: Shape
    size::Int
end

'''
ROUND='''abstract type Round <: Shape end
'''
SQUARE='''struct Square <: Shape
    size::Int
end
'''
def sub(body, test): return SHAPES+body+'\nfunction test_a()\n    return '+test+'\nend\n'
CASES = [
("P1 ::Type{T}, a new struct", sub('function count_below(::Type{T}) where {T}\n    return length(subtypes(T))\nend\n','count_below(Shape) == 1'), [SQUARE], ['Square']),
("P2 ::Type{T}, a removed struct", sub('function count_below(::Type{T}) where {T}\n    return length(subtypes(T))\nend\n\nstruct Dot <: Shape end\n','count_below(Shape) == 2'), [('delete Dot',None)], ['Dot']),
("P3 T with a limit", sub('function count_below(::Type{T}) where {T<:Shape}\n    return length(subtypes(T))\nend\n','count_below(Shape) == 1'), [SQUARE], ['Square']),
("P4 the parameter of a struct", sub('struct Shelf{T}\n    items::Vector{T}\nend\n\nfunction count_below(shelf::Shelf{T}) where {T}\n    return length(subtypes(T))\nend\n','count_below(Shelf{Shape}(Shape[])) == 1'), [SQUARE], ['Square']),
("P5 the elements of an array", sub('function count_below(items::Vector{T}) where {T}\n    return length(subtypes(T))\nend\n','count_below(Shape[Circle(1)]) == 1'), [SQUARE], ['Square']),
("P6 supertype of T", sub('function count_beside(value::T) where {T}\n    return length(subtypes(supertype(T)))\nend\n','count_beside(Circle(1)) == 1'), [SQUARE], ['Square']),
("P7 a tested type", sub('function count_below(type)\n    if type isa Type\n        return length(subtypes(type))\n    end\n    return 0\nend\n','count_below(hide(Shape)) == 1'), [SQUARE], ['Square']),
("P8 a DataType", sub('function count_below(type::DataType)\n    return length(subtypes(type))\nend\n','count_below(Shape) == 1'), [SQUARE], ['Square']),
("P9 a type that no text of the test names", sub('function count_below(type::DataType)\n    return length(subtypes(type))\nend\n\nstruct Entry\n    type::DataType\nend\n\nconst ENTRY = Entry(Shape)\n','count_below(ENTRY.type) == 1'), [SQUARE], ['Square']),
("P10 T in braces of an abstract type", 'abstract type Holder{T} end\n\nstruct Hand <: Holder{Int}\n    size::Int\nend\n\nfunction count_below(::Type{T}) where {T}\n    return length(subtypes(Holder{T}))\nend\n\nfunction test_a()\n    return count_below(Int) == 1\nend\n', ['struct Foot <: Holder{Int}\n    size::Int\nend\n'], ['Foot']),
("P11 T of an open value", sub('function count_below(::Type{T}) where {T}\n    return length(subtypes(T))\nend\n','count_below(hide(Shape)) == 1'), [SQUARE], ['Square']),
("list_argument_types of a name", 'function area(x::Int)\n    return x\nend\n\nfunction test_a()\n    return length(list_argument_types(area, 1)) == 1\nend\n', ['function area(x::String)\n    return 0\nend\n'], ['area(String)']),
("list_argument_types gives types, whose subtypes a run reads", SHAPES+'function area(x::Shape)\n    return x\nend\n\nfunction test_a()\n    return length(subtypes(list_argument_types(area, 1)[1])) == 1\nend\n', [SQUARE], ['Square']),
("hasmethod with T", 'struct Own\n    size::Int\nend\n\nfunction area(x::Int)\n    return x\nend\n\nfunction has_area(::Type{T}) where {T}\n    return hasmethod(area, Tuple{T})\nend\n\nfunction test_a()\n    return !has_area(Own)\nend\n', ['function area(x::Own)\n    return 0\nend\n'], ['area(Own)']),
("hasmethod of a function of the language with T", 'struct Own\n    size::Int\nend\n\nfunction has_length(::Type{T}) where {T}\n    return hasmethod(length, Tuple{T})\nend\n\nfunction test_a()\n    return !has_length(Own)\nend\n', ['function Base.length(x::Own)\n    return 0\nend\n'], ['length(Own)']),
("hasmethod of a function of the language", 'struct Own\n    size::Int\nend\n\nfunction test_a()\n    return !hasmethod(length, Tuple{Own})\nend\n', ['function Base.length(x::Own)\n    return 0\nend\n'], ['length(Own)']),
("hasmethod of iterate with an open type", 'struct Own\n    size::Int\nend\n\nfunction has_iterate(value)\n    return hasmethod(iterate, Tuple{typeof(value)})\nend\n\nfunction test_a()\n    return !has_iterate(hide(Own(1)))\nend\n', ['function Base.iterate(x::Own)\n    return nothing\nend\n'], ['iterate(Own)']),
("a function of the language as a value", 'struct Own\n    size::Int\nend\n\nfunction apply(action, value)\n    return action(value)\nend\n\nfunction test_a()\n    return apply(hide(length), hide(Own(2))) == 2\nend\n', ['function Base.length(x::Own)\n    return x.size\nend\n'], ['length(Own)']),
("an operator as a value", 'struct Own\n    size::Int\nend\n\nfunction apply(action, a, b)\n    return action(a, b)\nend\n\nfunction test_a()\n    return apply(==, hide(Own(2)), hide(Own(3)))\nend\n', ['function Base.:(==)(a::Own, b::Own)::Bool\n    return true\nend\n'], ['==(Own, Own)']),
("a constructor by T", 'struct Own\n    size::Int\nend\n\nfunction make(::Type{T}, value) where {T}\n    return T(value)\nend\n\nfunction test_a()\n    return make(Own, "ab").size == 2\nend\n', ['function Own(text::String)\n    return Own(ncodeunits(text))\nend\n'], ['Own(String)']),
("a constructor by an open type", 'struct Own\n    size::Int\nend\n\nfunction make(type, value)\n    return type(value)\nend\n\nfunction test_a()\n    return make(hide(Own), "ab").size == 2\nend\n', ['function Own(text::String)\n    return Own(ncodeunits(text))\nend\n'], ['Own(String)']),
("convert by T", 'struct Own\n    size::Int\nend\n\nfunction change(::Type{T}, value) where {T}\n    return convert(T, value)\nend\n\nfunction test_a()\n    return change(Own, 3).size == 3\nend\n', ['function Base.convert(::Type{Own}, size::Int)::Own\n    return Own(size)\nend\n'], ['convert(Type{Own}, Int)']),
("convert by a typed variable with T", 'struct Own\n    size::Int\nend\n\nfunction change(::Type{T}, value) where {T}\n    result::T = value\n    return result\nend\n\nfunction test_a()\n    return change(Own, 3).size == 3\nend\n', ['function Base.convert(::Type{Own}, size::Int)::Own\n    return Own(size)\nend\n'], ['convert(Type{Own}, Int)']),
("convert by a result type T", 'struct Own\n    size::Int\nend\n\nfunction change(::Type{T}, value)::T where {T}\n    return value\nend\n\nfunction test_a()\n    return change(Own, 3).size == 3\nend\n', ['function Base.convert(::Type{Own}, size::Int)::Own\n    return Own(size)\nend\n'], ['convert(Type{Own}, Int)']),
("convert by a list with T", 'struct Own\n    size::Int\nend\n\nfunction change(::Type{T}, value) where {T}\n    return T[value]\nend\n\nfunction test_a()\n    return change(Own, 3)[1].size == 3\nend\n', ['function Base.convert(::Type{Own}, size::Int)::Own\n    return Own(size)\nend\n'], ['convert(Type{Own}, Int)']),
("a scoped value with a convert", 'struct Own\n    size::Int\nend\n\nconst DEPTH = ScopedValue{Union{Nothing,Own}}(nothing)\n\nfunction read_depth()\n    depth = DEPTH[]\n    return depth isa Own ? depth.size : 0\nend\n\nfunction test_a()\n    return with(read_depth, DEPTH => hide(3)) == 3\nend\n'.replace('    return depth isa Own ? depth.size : 0\n','    if depth isa Own\n        return depth.size\n    end\n    return 0\n'), ['function Base.convert(::Type{Union{Nothing,Own}}, size::Int)\n    return Own(size)\nend\n'], ['convert(Type{Union{Nothing,Own}}, Int)']),
("an own showerror of the reason", 'struct Broken <: Exception\n    code::Int\nend\n\nfunction Base.showerror(io::IO, exception::Broken)\n    print(io, "broken ", exception.code)\nend\n\nfunction test_a()::Bool\n    if hide(1) == 1\n        throw(Broken(3))\n    end\n    return true\nend\n', ['function Base.showerror(io::IO, exception::Broken)\n    print(io, "very broken ", exception.code)\nend\n'], ['showerror(IO, Broken)']),
("a new showerror of the reason", 'struct Broken <: Exception\n    code::Int\nend\n\nfunction test_a()::Bool\n    if hide(1) == 1\n        throw(Broken(3))\n    end\n    return true\nend\n', ['function Base.showerror(io::IO, exception::Broken)\n    print(io, "very broken ", exception.code)\nend\n'], ['showerror(IO, Broken)']),
("a new showerror of an abstract type, open value", 'abstract type Fault <: Exception end\n\nstruct Broken <: Fault\n    code::Int\nend\n\nfunction test_a()::Bool\n    throw(hide(Broken(3)))\nend\n', ['function Base.showerror(io::IO, exception::Fault)\n    print(io, "a fault")\nend\n'], ['showerror(IO, Fault)']),
("a new show in the default text of an exception", 'struct Part\n    size::Int\nend\n\nstruct Broken <: Exception\n    part::Part\nend\n\nfunction test_a()::Bool\n    if hide(1) == 1\n        throw(Broken(Part(3)))\n    end\n    return true\nend\n', ['function Base.show(io::IO, part::Part)\n    print(io, "part ", part.size)\nend\n'], ['show(IO, Part)']),
("a new show in the reason of an index error", 'struct Part\n    size::Int\nend\n\nfunction test_a()::Bool\n    return hide([Part(1)])[2].size == 1\nend\n', ['function Base.show(io::IO, part::Part)\n    print(io, "part ", part.size)\nend\n'], ['show(IO, Part)']),
("a new method in the reason of a missing method", 'function area(x::Int)\n    return true\nend\n\nfunction test_a()::Bool\n    return area(hide("a"))\nend\n', ['function area(x::Float64)\n    return true\nend\n'], ['area(Float64)']),
("a renamed type in a reason", 'struct Part\n    size::Int\nend\n\nfunction area(x::Int)\n    return true\nend\n\nfunction test_a()::Bool\n    return area(hide(Part(1)))\nend\n', [('rename Part Piece',None)], ['Piece']),
]
