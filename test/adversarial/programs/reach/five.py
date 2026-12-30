import os
FOLDER=os.path.dirname(os.path.abspath(__file__)) if '__file__' in globals() else os.environ['REACH_FOLDER']
exec(open(FOLDER+'/four.py').read().split('CASES=[]')[0])
CASES=[]
def c(title,text,value,edits=None,expect=None): CASES.append((title,EQ+'\n'+text+t(value),edits or [EQ2],expect or [E]))
AB='Own(1), Own(2)'
AP=f('apply(action::F, x::T)::Bool where {F, T}','return action(x)')
c('closure to a generic method',AP,'apply(z -> z == Own(2), Own(1))')
c('closure of a generic method to a generic method',AP+f('use(x::T, y::T)::Bool where {T}','return apply(z -> z == y, x)'),'use(%s)'%AB)
c('NOT: another struct in a closure',OEQ+'\n'+AP+f('use(x::T, y::T)::Bool where {T}','return apply(z -> z == y, x)'),'use(Other(1), Other(2))',None,['!'+E])
c('open value: a generic function',USE,'hide(use)(%s)'%AB)
c('open value: a function with open arguments',f('use(x, y)','return x == y'),'hide(use)(%s)'%AB)
c('open value: a function with written types',f('use(x::Own, y::Own)','return x == y'),'hide(use)(%s)'%AB)
c('open value: a generic function in a field','struct Task1\n    action::Function\nend\n\n'+USE,'Task1(use).action(%s)'%AB)
c('open value: a generic function in a list',USE,'Function[use][1](%s)'%AB)
c('open value: a closure that calls a generic function',USE,'hide((x, y) -> use(x, y))(%s)'%AB)
c('a generic function to a method without a type parameter',USE+f('apply2(action::Function, x, y)::Bool','return action(x, y)'),'apply2(use, %s)'%AB)
SA='struct Same\n    count::Int\nend\n\n'
c('open callable struct: written types',SA+f('(same::Same)(x::Own, y::Own)','return x == y'),'hide(Same(1))(%s)'%AB)
c('open callable struct: open types',SA+f('(same::Same)(x, y)','return x == y'),'hide(Same(1))(%s)'%AB)
c('open callable struct: T',SA+f('(same::Same)(x::T, y::T) where {T}','return x == y'),'hide(Same(1))(%s)'%AB)
c('callable struct in a field of type Any',SA+'struct Holder\n    action::Any\nend\n\n'+f('(same::Same)(x::Own, y::Own)','return x == y'),'Holder(Same(1)).action(%s)'%AB)
c('known callable struct: written types',SA+f('(same::Same)(x::Own, y::Own)','return x == y'),'Same(1)(%s)'%AB)
SH='abstract type Shape end\n\nstruct Circle <: Shape\n    size::Int\nend\n\nstruct Square <: Shape\n    size::Int\nend\n\n'
AREA=f('get_area(shape::Circle)::Int','return shape.size')+f('get_area(shape::Square)::Int','return shape.size * shape.size')
c('NOT: another subtype',SH+AREA+f('use(shape::S) where {S<:Shape}','return get_area(shape)'),'use(Circle(3)) == 3',[f('get_area(shape::Square)::Int','return 0')],['!get_area(Square)'])
