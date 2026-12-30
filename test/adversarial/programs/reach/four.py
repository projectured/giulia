START='''function hide(value)::Any
    return value
end

struct Own
    size::Int
end

struct Other
    size::Int
end

'''
EQ='function Base.:(==)(a::Own, b::Own)::Bool\n    return a.size + 1 == b.size\nend\n'
EQ2=EQ.replace('a.size + 1 == b.size','a.size == b.size')
OEQ=EQ.replace('::Own','::Other'); OEQ2=EQ2.replace('::Own','::Other')
E='==(Own, Own)'; O='==(Other, Other)'
t=lambda v: '\nfunction test_a()::Bool\n    return '+v+'\nend\n'
f=lambda head,*lines: 'function '+head+'\n'+''.join('    '+l+'\n' for l in lines)+'end\n\n'
USE=f('use(x::T, y::T) where {T}','return x == y')
CASES=[]
def c(title,text,value,edits=None,expect=None): CASES.append((title,EQ+'\n'+text+t(value),edits or [EQ2],expect or [E]))
AB='Own(1), Own(2)'
c('closure in a generic method',f('use(x::T, y::T) where {T}','same = z -> z == y','return same(x)'),'use(%s)'%AB)
c('closure to a generic method',f('apply(action::F, x::T) where {F, T}','return action(x)'),'apply(z -> z == Own(2), Own(1))')
c('closure of a generic method to a generic method',f('apply(action::F, x::T) where {F, T}','return action(x)')+f('use(x::T, y::T) where {T}','return apply(z -> z == y, x)'),'use(%s)'%AB)
c('do block',f('apply(action::F, x::T) where {F, T}','return action(x)'),'use(%s)'%AB) if 0 else None
c('a generic function as a value',USE+f('apply(action::F, x::T, y::T) where {F, T}','return action(x, y)'),'apply(use, %s)'%AB)
c('a generic function as an open value',USE,'hide(use)(%s)'%AB)
c('an operator as a value in a generic method',f('apply(action::F, x::T, y::T) where {F, T}','return action(x, y)'),'apply(==, %s)'%AB)
c('three levels',USE+f('second(x::T, y::T) where {T}','return use(x, y)')+f('third(x::S, y::S) where {S}','return second(x, y)'),'third(%s)'%AB)
c('levels with a list',USE+f('second(items::Vector{T}) where {T}','return use(items[1], items[2])'),'second([%s])'%AB)
c('open call of a generic method',USE,'use(hide(Own(1)), hide(Own(2)))')
c('open call with one open value',USE,'use(Own(1), hide(Own(2)))')
c('open call by a second method',USE+f('second(x, y)','return use(x, y)'),'second(%s)'%AB)
c('keyword',f('use(x::T; other::T) where {T}','return x == other'),'use(Own(1); other = Own(2))')
c('open keyword',f('use(x::T; other) where {T}','return x == other'),'use(Own(1); other = Own(2))')
c('default value',f('use(x::T, y::T = x) where {T}','return !(x == y)'),'use(Own(1))')
c('default value that calls',f('make_next(x::T)::T where {T}','return T(x.size + 1)')+f('use(x::T, y::T = make_next(x)) where {T}','return x == y'),'use(Own(1))')
c('constructor of a generic struct','struct Cell{T}\n    value::T\n    same::Bool\nend\n\n'+f('Cell(x::T, y::T) where {T}','return Cell{T}(x, x == y)'),'Cell(%s).same'%AB)
c('inner constructor','struct Cell{T}\n    same::Bool\n\n    function Cell{T}(x::T, y::T) where {T}\n        return new{T}(x == y)\n    end\nend\n\n','Cell{Own}(%s).same'%AB)
c('inner constructor by a generic method','struct Cell{T}\n    same::Bool\n\n    function Cell{T}(x::T, y::T) where {T}\n        return new{T}(x == y)\n    end\nend\n\n'+f('use(x::T, y::T) where {T}','return Cell{T}(x, y).same'),'use(%s)'%AB)
c('recursion',f('count_same(items::Vector{T}, other::T, place::Int)::Int where {T}','if place > length(items)','    return 0','elseif items[place] == other','    return 1 + count_same(items, other, place + 1)','end','return count_same(items, other, place + 1)'),'count_same([Own(1), Own(3)], Own(2), 1) == 1')
c('two methods in a circle',f('first_step(x::T, y::T, count::Int)::Bool where {T}','if count == 0','    return x == y','end','return second_step(x, y, count - 1)')+f('second_step(x::T, y::T, count::Int)::Bool where {T}','return first_step(x, y, count)'),'first_step(%s, 2)'%AB)
c('Val beside T',f('use(::Val{N}, x::T, y::T) where {N, T}','if N == 1','    return x == y','end','return false'),'use(Val(1), %s)'%AB)
c('own == of a generic struct','struct Cell{T}\n    value::T\nend\n\n'+f('Base.:(==)(a::Cell{T}, b::Cell{T})::Bool where {T}','return a.value == b.value'),'Cell(Own(1)) == Cell(Own(2))')
c('own == of a generic struct, two deep','struct Cell{T}\n    value::T\nend\n\n'+f('Base.:(==)(a::Cell{T}, b::Cell{T})::Bool where {T}','return a.value == b.value'),'Cell(Cell(Own(1))) == Cell(Cell(Own(2)))')
c('own == of a generic struct in a list','struct Cell{T}\n    value::T\nend\n\n'+f('Base.:(==)(a::Cell{T}, b::Cell{T})::Bool where {T}','return a.value == b.value'),'[Cell(Own(1))] == [Cell(Own(2))]')
c('list of arguments',f('use(items::T...) where {T}','return items[1] == items[2]'),'use(%s)'%AB)
c('call with a list',USE,'use((%s)...)'%AB)
c('union with nothing',f('use(x::Union{Nothing,T}, y::T) where {T}','if x === nothing','    return false','end','return x == y'),'use(%s)'%AB)
c('comprehension',f('use(items::Vector{T}, y::T) where {T}','return [x == y for x in items]'),'use([Own(1)], Own(2)) == [true]')
c('comprehension with a condition',f('use(items::Vector{T}, y::T) where {T}','return length([x for x in items if x == y])'),'use([Own(1)], Own(2)) == 1')
c('!=',f('use(x::T, y::T) where {T}','return x != y'),'!use(%s)'%AB)
c('a callable struct','struct Same\n    count::Int\nend\n\n'+f('(same::Same)(x::T, y::T) where {T}','return x == y'),'Same(1)(%s)'%AB)
c('an open callable struct','struct Same\n    count::Int\nend\n\n'+f('(same::Same)(x::T, y::T) where {T}','return x == y'),'hide(Same(1))(%s)'%AB)
c('a list of open values',USE,'all_same(Any[Own(1), Own(2)])') if 0 else None
c('a loop over open values',f('count_it(x::T)::Int where {T}','if x == x','    return 0','end','return 1')+f('count_all(items::Vector{Any})::Int','total = 0','for item in items','    total = total + count_it(item)','end','return total'),'count_all(Any[1, Own(1)]) == 1')
c('an exception in between',f('use(x::T, y::T) where {T}','try','    return x == y','catch','    return false','end'),'use(%s)'%AB)
c('a helper of the own ==',f('compare_sizes(a::Int, b::Int)::Bool','return a + 1 == b')+USE,'use(Other(1), Other(2))',[f('compare_sizes(a::Int, b::Int)::Bool','return a == b')],['compare_sizes(Int, Int)'])
CASES[-1]=(CASES[-1][0],'function Base.:(==)(a::Other, b::Other)::Bool\n    return compare_sizes(a.size, b.size)\nend\n\n'+CASES[-1][1],CASES[-1][2],CASES[-1][3])
c('a constant of the own ==',USE,'use(Other(1), Other(2))',['const STEP = 0\n'],['STEP'])
CASES[-1]=(CASES[-1][0],'const STEP = 1\n\nfunction Base.:(==)(a::Other, b::Other)::Bool\n    return a.size + STEP == b.size\nend\n\n'+CASES[-1][1],CASES[-1][2],CASES[-1][3])
c('a new special method',USE,'use(%s)'%AB,[f('use(x::Own, y::Own)','return false')],['use(Own, Own)'])
c('a new special method two deep',USE+f('second(x::T, y::T) where {T}','return use(x, y)'),'second(%s)'%AB,[f('use(x::Own, y::Own)','return false')],['use(Own, Own)'])
c('a new special method for an open call',USE,'use(hide(Own(1)), hide(Own(2)))',[f('use(x::Own, y::Own)','return false')],['use(Own, Own)'])
SH='abstract type Shape end\n\nstruct Circle <: Shape\n    size::Int\nend\n\nstruct Square <: Shape\n    size::Int\nend\n\n'
AREA=f('get_area(shape::Circle)::Int','return shape.size')+f('get_area(shape::Square)::Int','return shape.size * shape.size')
c('a method of a subtype by a limit',SH+AREA+f('use(shape::S) where {S<:Shape}','return get_area(shape)'),'use(Square(3)) == 9',[f('get_area(shape::Square)::Int','return 0')],['get_area(Square)'])
c('a method of a subtype by a list',SH+AREA+f('use(shape::S)::Int where {S<:Shape}','return get_area(shape)')+f('add_all(shapes::Vector{Shape})::Int','total = 0','for shape in shapes','    total = total + use(shape)','end','return total'),'add_all(Shape[Circle(1), Square(3)]) == 10',[f('get_area(shape::Square)::Int','return 0')],['get_area(Square)'])
c('a condition on T',SH+f('is_shape(::Type{T})::Bool where {T}','return T <: Shape')+f('use(x::T) where {T}','return is_shape(T)'),'use(Circle(1))',['struct Circle\n    size::Int\nend\n'],['Circle'])
c('typeof(x) as a constructor',f('use(x::T) where {T}','return typeof(x)(x.size + 1)'),'use(Other(1)).size == 2',['struct Other\n    size::Int\n\n    function Other(size::Int)\n        return new(0)\n    end\nend\n'],['Other'])
c('a set into a list','struct Cell{T}\n    items::Vector{T}\nend\n\n'+f('Base.setindex!(cell::Cell{T}, value::T, place::Int) where {T}','cell.items[place] = value','return cell')+f('use(cell::Cell{T}, value::T) where {T}','cell[1] = value','return cell.items[1] == value'),'!use(Cell([Own(1)]), Own(2))')
c('generic show in generic show','struct Cell{T}\n    value::T\nend\n\n'+f('Base.show(io::IO, cell::Cell{T}) where {T}','print(io, "<", cell.value, ">")')+f('Base.show(io::IO, own::Own)','print(io, "own")')+f('use(x::T) where {T}','return string(x)'),'use(Cell(Own(1))) == "<own>"',[f('Base.show(io::IO, own::Own)','print(io, "other")')],['show(IO, Own)'])
c('a generic method of the language that calls iterate',f('Base.length(own::Own)::Int','return own.size')+f('Base.iterate(own::Own, state::Int = 1)','if state > own.size','    return nothing','end','return (state, state + 1)')+f('add_all(items::T)::Int where {T}','total = 0','for item in items','    total = total + item','end','return total'),'add_all(Own(3)) == 6',[f('Base.iterate(own::Own, state::Int = 1)','return nothing')],['iterate(Own, Int)'])
# too much
N=lambda *names: ['!'+n for n in names]
c('NOT: only numbers',USE,'use(1, 1)',None,N(E))
c('NOT: another struct',OEQ+'\n'+USE,'use(Other(1), Other(2))',None,N(E))
c('NOT: another struct in a closure',OEQ+'\n'+f('apply(action::F, x::T) where {F, T}','return action(x)')+f('use(x::T, y::T) where {T}','return apply(z -> z == y, x)'),'use(Other(1), Other(2))',None,N(E))
c('NOT: another struct, three levels',OEQ+'\n'+USE+f('second(x::T, y::T) where {T}','return use(x, y)'),'second(Other(1), Other(2))',None,N(E))
c('NOT: another type in a list',USE+f('second(items::Vector{T}) where {T}','return use(items[1], items[2])'),'second(["a", "a"])',None,N(E))
c('NOT: another subtype',SH+AREA+f('use(shape::S) where {S<:Shape}','return get_area(shape)'),'use(Circle(3)) == 3',[f('get_area(shape::Square)::Int','return 0')],N('get_area(Square)'))
