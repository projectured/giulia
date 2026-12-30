import os
FOLDER=os.path.dirname(os.path.abspath(__file__)) if '__file__' in globals() else os.environ['REACH_FOLDER']
exec(open(FOLDER+'/four.py').read().split('CASES=[]')[0])
CASES=[]
def c(title,text,value,edits=None,expect=None): CASES.append((title,EQ+'\n'+text+t(value),edits or [EQ2],expect or [E]))
AB='Own(1), Own(2)'
A2=f('apply(action::Function, x, y)::Bool','return action(x, y)')
A1=f('apply_one(action::Function, x)','return action(x)')

c('value: in a constant',USE+'const ACTION = use\n\n'+A2,'apply(ACTION, %s)'%AB)
c('value: a closure in a constant',USE+'const ACTION = (x, y) -> use(x, y)\n\n'+A2,'apply(ACTION, %s)'%AB)
c('value: a list in a constant',USE+'const ACTIONS = Function[use]\n\n','ACTIONS[1](%s)'%AB)
c('value: by a result',USE+f('other(x::T, y::T) where {T}','return false')+A2+f('choose(first::Bool)::Function','if first','    return use','end','return other'),'apply(choose(true), %s)'%AB)
c('value: by a result without a type',USE+f('choose()','return use')+A2,'apply(choose(), %s)'%AB)
c('value: a variable that changes',USE+f('other(x::T, y::T) where {T}','return false')+A2+f('run_it(first::Bool)::Bool','action::Function = other','if first','    action = use','end','return apply(action, %s)'%AB),'run_it(true)')
c('value: a field that changes','mutable struct Cell\n    action::Function\nend\n\n'+USE+f('other(x::T, y::T) where {T}','return false')+f('run_it()::Bool','cell = Cell(other)','cell.action = use','return cell.action(%s)'%AB),'run_it()')
