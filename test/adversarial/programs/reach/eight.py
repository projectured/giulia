import os
FOLDER=os.path.dirname(os.path.abspath(__file__)) if '__file__' in globals() else os.environ['REACH_FOLDER']
exec(open(FOLDER+'/four.py').read().split('CASES=[]')[0])
CASES=[]
def c(title,text,value,edits=None,expect=None): CASES.append((title,EQ+'\n'+text+t(value),edits or [EQ2],expect or [E]))
AB='Own(1), Own(2)'
A2=f('apply(action::Function, x, y)::Bool','return action(x, y)')
A1=f('apply_one(action::Function, x)','return action(x)')

SA='struct Same\n    count::Int\nend\n\n'; M='(::Same)(Own, Own)'
CALL=f('(same::Same)(x::Own, y::Own)','return x == y')
HOLD='struct Holder\n    action::Any\nend\n\n'
c('callable: with T','struct Same{T}\n    other::T\nend\n\n'+f('(same::Same{T})(x::T) where {T}','return x == same.other')+HOLD,'Holder(Same(Own(2))).action(Own(1))')
c('callable: below Function','struct Same <: Function\n    count::Int\nend\n\n'+CALL+A2,'apply(Same(1), %s)'%AB)
c('callable: below Function in a list','struct Same <: Function\n    count::Int\nend\n\n'+CALL,'Function[Same(1)][1](%s)'%AB)
c('callable: a result without a type',SA+CALL+f('choose()::Any','return Same(1)'),'choose()(%s)'%AB)
c('callable: a constant',SA+CALL+'const SAME = Same(1)\n\n','hide(SAME)(%s)'%AB)
c('callable: a union with nothing',SA+CALL+'struct Maybe\n    action::Union{Nothing,Same}\nend\n\n'+f('run_it(maybe::Maybe)::Bool','action = maybe.action','if action === nothing','    return false','end','return action(%s)'%AB),'run_it(Maybe(Same(1)))')
c('callable: two deep in open fields',SA+CALL+HOLD,'Holder(Holder(Same(1))).action.action(%s)'%AB)
c('callable: a field that changes',SA+CALL+'mutable struct Cell\n    action::Any\nend\n\n'+f('run_it()::Bool','cell = Cell(1)','cell.action = Same(1)','return cell.action(%s)'%AB),'run_it()')
c('callable: an own function behind it',SA+f('compare_them(x, y)','return x == y')+f('(same::Same)(x, y)','return compare_them(x, y)')+HOLD,'Holder(Same(1)).action(%s)'%AB)
c('callable: a keyword',SA+f('(same::Same)(x::Own; other::Own)','return x == other')+HOLD,'Holder(Same(1)).action(Own(1); other = Own(2))')
c('callable: a list of arguments',SA+f('(same::Same)(items::Own...)','return items[1] == items[2]')+HOLD,'Holder(Same(1)).action(%s)'%AB)
c('callable: a closure around it',SA+CALL+f('make_it(action)::Any','return (x, y) -> action(x, y)'),'make_it(Same(1))(%s)'%AB)
c('callable: T as the type of the field',SA+CALL+'struct Box{F}\n    action::F\nend\n\n','Box(Same(1)).action(%s)'%AB)
c('callable: a generic method takes it',SA+CALL+f('apply(action::F, x, y)::Bool where {F}','return action(x, y)'),'apply(Same(1), %s)'%AB)
c('callable: a generic method takes an open one',SA+CALL+f('apply(action::F, x, y)::Bool where {F}','return action(x, y)'),'apply(hide(Same(1)), %s)'%AB)
AC='abstract type Action end\n\nstruct Same <: Action\n    count::Int\nend\n\nstruct Never <: Action\n    count::Int\nend\n\n'
c('callable: two structs below one type',AC+CALL+f('(never::Never)(x::Own, y::Own)','return false')+f('count_true(actions::Vector{Action})::Int','total = 0','for action in actions','    if action(%s)'%AB,'        total = total + 1','    end','end','return total'),'count_true(Action[Same(1), Never(1)]) == 1')
c('callable: the method of the other struct',AC+CALL+f('(never::Never)(x::Own, y::Own)','return false')+f('count_true(actions::Vector{Action})::Int','total = 0','for action in actions','    if action(%s)'%AB,'        total = total + 1','    end','end','return total'),'count_true(Action[Same(1), Never(1)]) == 1',[f('(never::Never)(x::Own, y::Own)','return true')],['(::Never)(Own, Own)'])
c('callable: a new special method',SA+f('(same::Same)(x, y)','return true')+HOLD,'Holder(Same(1)).action(%s)'%AB,[f('(same::Same)(x::Own, y::Own)','return false')],[M])
