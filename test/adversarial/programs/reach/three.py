START = '''function hide(value)::Any
    return value
end

struct Own
    size::Int
end

'''
def t(body, test): return body+'\nfunction test_a()::Bool\n    return '+test+'\nend\n'
CONVERT='function Base.convert(::Type{Own}, size::Int)::Own\n    return Own(size)\nend\n'
CONVERT2='function Base.convert(::Type{Own}, size::Int)::Own\n    return Own(size + 1)\nend\n'
C='convert(Type{Own}, Int)'
def conv(title, body, test): return [("add: "+title, t(body,test),[CONVERT],[C]),("change: "+title, CONVERT+'\n'+t(body,test),[CONVERT2],[C])]
def own(title, body, test, slot, first, second):
    r=[]
    if first: r.append(("change: "+title, first+'\n'+t(body,test),[second],[slot]))
    r.append(("add: "+title, t(body,test),[second],[slot]))
    return r
CASES=[]
CASES+=conv("a typed variable", 'function change(::Type{T}, value) where {T}\n    result::T = value\n    return result\nend\n','change(Own, 3).size == 3')
CASES+=conv("a typed variable, known value", 'function change(::Type{T}, value::Int) where {T}\n    result::T = value\n    return result\nend\n','change(Own, 3).size == 3')
CASES+=conv("a result", 'function change(::Type{T}, value)::T where {T}\n    return value\nend\n','change(Own, 3).size == 3')
CASES+=conv("a list", 'function change(::Type{T}, value) where {T}\n    return T[value]\nend\n','change(Own, 3)[1].size == 3')
CASES+=conv("push!", 'function change(::Type{T}, value) where {T}\n    items = T[]\n    push!(items, value)\n    return items\nend\n','change(Own, 3)[1].size == 3')
CASES+=conv("push! into an argument", 'function change(items::Vector{T}, value) where {T}\n    push!(items, value)\n    return items\nend\n','change(Own[], 3)[1].size == 3')
CASES+=conv("an index", 'function change(items::Vector{T}, value) where {T}\n    items[1] = value\n    return items\nend\n','change([Own(1)], 3)[1].size == 3')
CASES+=conv("an index, known value", 'function change(items::Vector{T}, value::Int) where {T}\n    items[1] = value\n    return items\nend\n','change([Own(1)], 3)[1].size == 3')
CASES+=conv("a field", 'mutable struct Cell{T}\n    value::T\nend\n\nfunction change(cell::Cell{T}, value) where {T}\n    cell.value = value\n    return cell\nend\n','change(Cell(Own(1)), 3).value.size == 3')
CASES+=conv("a field of a written type", 'mutable struct Cell{T}\n    value::T\nend\n\nfunction change(cell::Cell, value)\n    cell.value = value\n    return cell\nend\n','change(Cell(Own(1)), 3).value.size == 3')
CASES+=conv("a constructor in braces", 'struct Cell{T}\n    value::T\nend\n\nfunction change(::Type{T}, value) where {T}\n    return Cell{T}(value)\nend\n','change(Own, 3).value.size == 3')
CASES+=conv("a union with nothing", 'function change(::Type{T}, value) where {T}\n    result::Union{Nothing,T} = value\n    return result\nend\n','change(Own, 3).size == 3')
CASES+=conv("the list of a comprehension", 'function change(::Type{T}, values) where {T}\n    return T[value for value in values]\nend\n','change(Own, [3])[1].size == 3')
CASES+=conv("a keyword", 'function change(::Type{T}; value::T) where {T}\n    return value\nend\n\nfunction pass(::Type{T}, value) where {T}\n    return change(T; value = convert(T, value))\nend\n','pass(Own, 3).size == 3')
CASES+=conv("a method without a type parameter", 'function change(items::Vector{Own}, value::Int)\n    items[1] = value\n    return items\nend\n','change([Own(1)], 3)[1].size == 3')
CASES+=conv("a method called with a type parameter by another one", 'function change(::Type{T}, value) where {T}\n    result::T = value\n    return result\nend\n\nfunction outer(items::Vector{S}, value) where {S}\n    return change(S, value)\nend\n','outer([Own(1)], 3).size == 3')
S2='function %s\n    return %s\nend\n'
def m(head, a, b): return S2%(head,a), S2%(head,b)
F='function use(x::T, y::T) where {T}\n    return %s\nend\n'
G='function use(x::T) where {T}\n    return %s\nend\n'
a,b=m('Base.:(==)(a::Own, b::Own)::Bool','a.size == b.size','a.size != b.size'); CASES+=own("==",F%'x == y','use(Own(1), Own(2))','==(Own, Own)',a,b)
CASES+=own("isequal",F%'isequal(x, y)','use(Own(1), Own(2))','==(Own, Own)',a,b)
CASES+=own("== of lists of T",'function use(x::Vector{T}, y::Vector{T}) where {T}\n    return x == y\nend\n','use([Own(1)], [Own(2)])','==(Own, Own)',a,b)
CASES+=own("== of tuples of T",F%'(x, 1) == (y, 1)','use(Own(1), Own(2))','==(Own, Own)',a,b)
CASES+=own("== of structs with T",'struct Cell{T}\n    value::T\nend\n\nfunction Base.:(==)(a::Cell{T}, b::Cell{T})::Bool where {T}\n    return a.value == b.value\nend\n\n'+F%'Cell(x) == Cell(y)','use(Own(1), Own(2))','==(Own, Own)',a,b)
CASES+=own("in",'function use(x::T, items::Vector{T}) where {T}\n    return any_same(x, items)\nend\n\nfunction any_same(x, items)\n    for item in items\n        if item == x\n            return true\n        end\n    end\n    return false\nend\n','use(Own(1), [Own(2)])','==(Own, Own)',a,b)
a,b=m('Base.isless(a::Own, b::Own)::Bool','a.size < b.size','a.size > b.size'); CASES+=own("<",F%'x < y','use(Own(1), Own(2))','isless(Own, Own)',a,b)
CASES+=own("isless of tuples of T",F%'isless((x, 1), (y, 1))','use(Own(1), Own(2))','isless(Own, Own)',a,b)
a,b=m('Base.length(a::Own)::Int','a.size','a.size + 1'); CASES+=own("length",G%'length(x)','use(Own(1)) == 1','length(Own)',a,b)
CASES+=own("length by the end of an index",'function Base.getindex(a::Own, place::Int)::Int\n    return place\nend\n\nfunction Base.lastindex(a::Own)::Int\n    return length(a)\nend\n\n'+G%'x[end]','use(Own(1)) == 1','length(Own)',a,b)
a,b=m('Base.getindex(a::Own, place::Int)::Int','place','place + 1'); CASES+=own("getindex",G%'x[1]','use(Own(1)) == 1','getindex(Own, Int)',a,b)
a,b=m('Base.getproperty(a::Own, name::Symbol)','getfield(a, name)','2'); CASES+=own("getproperty",G%'x.size','use(Own(1)) == 1','getproperty(Own, Symbol)',a,b)
a,b=m('Base.propertynames(a::Own)','(:size,)','(:size, :width)'); CASES+=own("propertynames",G%'length(propertynames(x))','use(Own(1)) == 1','propertynames(Own)',a,b)
a,b=m('Base.show(io::IO, a::Own)','print(io, "a")','print(io, "b")'); CASES+=own("string",G%'string(x)','use(Own(1)) == "a"','show(IO, Own)',a,b)
CASES+=own("string of a list of T",'function use(x::T) where {T}\n    return string(T[x])\nend\n','use(Own(1)) == "Own[a]"','show(IO, Own)',a,b)
CASES+=own("interpolation of T",G%'"$x"','use(Own(1)) == "a"','show(IO, Own)',a,b)
CASES+=own("repr of T",G%'repr((x, 1))','use(Own(1)) == "(a, 1)"','show(IO, Own)',a,b)
a,b=m('Base.hash(a::Own, seed::UInt64)::UInt64','UInt64(3)','UInt64(4)'); CASES+=own("hash",G%'hash(x, UInt64(1))','use(Own(1)) == UInt64(3)','hash(Own, UInt64)',a,b)
CASES+=own("hash of a tuple of T",G%'hash((x, 1), UInt64(1))','use(Own(1)) == hash((Own(1), 1), UInt64(1)) && hash((Own(1), 1), UInt64(1)) == hide(hash((hide(Own(5)), 1), UInt64(1)))','hash(Own, UInt64)',a,b)
a='function Base.iterate(a::Own)\n    return (a.size, 0)\nend\n'; b='function Base.iterate(a::Own)\n    return (a.size + 1, 0)\nend\n'
CASES+=own("iterate",'function Base.iterate(a::Own, state)\n    return nothing\nend\n\nfunction use(x::T) where {T}\n    total = 0\n    for item in x\n        total = total + item\n    end\n    return total\nend\n','use(Own(1)) == 1','iterate(Own)',a,b)
CASES+=own("a splat of T",'function Base.iterate(a::Own, state)\n    return nothing\nend\n\nfunction take(value)\n    return value\nend\n\n'+G%'take(x...)','use(Own(1)) == 1','iterate(Own)',a,b)
a,b=m('area(a::Own)','1','2'); CASES+=own("an own function",'function area(a)\n    return 5\nend\n\n'+G%'area(x)','use(Own(1)) == 1','area(Own)',a,b)
CASES+=own("an own function by a type",'function area(a::Type)\n    return 5\nend\n\n'+G%'area(T)','use(Own(1)) == 1','area(Type{Own})',*m('area(::Type{Own})','1','2'))
CASES+=own("an own constructor",'function Own(text::String, more::Int)\n    return Own(more)\nend\n\nfunction use(::Type{T}) where {T}\n    return T("a").size\nend\n','use(Own) == 1','Own(String)',*m('Own(text::String)','Own(1)','Own(2)'))
CASES+=own("a call of a value",G%'x(1)','use(Own(1)) == 1','(::Own)(Int)',*m('(own::Own)(more::Int)','own.size','own.size + more'))
CASES+=own("an arithmetic operator",F%'(x + y).size','use(Own(1), Own(2)) == 3','+(Own, Own)',*m('Base.:(+)(a::Own, b::Own)','Own(a.size + b.size)','Own(0)'))
CASES+=own("print into a buffer",'function use(x::T) where {T}\n    io = IOBuffer()\n    print(io, x)\n    return String(Base.take!(io))\nend\n'.replace('String(Base.take!(io))','length(Base.take!(io))'),'use(Own(1)) == 1','show(IO, Own)',*m('Base.show(io::IO, a::Own)','print(io, "a")','print(io, "bb")'))
