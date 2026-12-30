import os
FOLDER=os.path.dirname(os.path.abspath(__file__)) if '__file__' in globals() else os.environ['REACH_FOLDER']
exec(open(FOLDER+'/four.py').read().split('CASES=[]')[0])
# A use of a thing inside a form that `language-joined` brings: a block with a value, `let`, `local`, `_`, and a conversion or a comparison that such a form makes without a name in the text.
CASES=[]; SHARED={}
W=f('weigh(own::Own)::Int','return own.size'); W2=W.replace('own.size','10 - own.size'); EQUAL=EQ; LESS=f('Base.isless(a::Own, b::Own)::Bool','return a.size > b.size'); LESS2=LESS.replace('>','<')
TO=f('Base.convert(::Type{Int}, own::Own)::Int','return own.size'); TO2=TO.replace('own.size','10 - own.size'); L='const LIMIT = 1\n\n'; L2='const LIMIT = 9\n'
STEP=f('Base.iterate(own::Own, place::Int = 1)','if place > own.size','    return nothing','end','return (place, place + 1)'); STEP2=STEP.replace('place > own.size','place > own.size + 8')
FORMS={'?':['return flag ? USE : 0'],'the test of a ?':['return USE > 5 ? 9 : 1'],'a ? in a ?':['return flag ? (flag ? USE : 0) : 0'],'begin':['x = begin','    y = 0','    USE + y','end','return x'],'if':['x = if flag','    USE','else','    0','end','return x'],
 'try':['x = try','    USE','catch','    0','end','return x'],'catch':['x = try','    error("a")','catch','    USE','end','return x'],'finally':['x = 0','try','    x = 0','finally','    x = USE','end','return x'],'(a; b)':['return (y = 0; USE + y)'],
 'the value of a let':['return let x = USE','    x','end'],'the block of a let':['return let y = 0','    USE + y','end'],'a let in one line':['return (let y = 0; USE + y end)'],'a let with a type':['return let x::Int = USE','    x','end'],
 'a local':['local x = USE','return x'],'a local without a value':['local x::Int','x = USE','return x'],'a local in a loop':['r = 0','for _ in 1:1','    local x = USE','    r += x','end','return r'],
 'the test of a while':['x = 0','while (x = USE) > 100','end','return x'],'two assignments':['a = b = USE','return a + b - b'],'behind &&':['r = 0','flag && (r = USE)','return r'],'an argument':['return tell((y = USE; y))'],
 'a rule in brackets':['return [let x = USE; x end for _ in 1:1][1]'],'the test of a rule':['return length([1 for v in 1:9 if v <= (y = USE; y)])'],'a text':['return parse_one("$(let x = USE; x end)")'],
 'a closure in a let':['g = let y = 0','    () -> USE + y','end','return g()'],'a closure with a ?':['g = b -> b ? USE : 0','return g(flag)'],'a local function in a let':['return let g() = USE','    g()','end'],'a do block':['return run_one() do','    y = 0','    return USE + y','end'],
 'a tuple with _':['_, x = 0, USE','return x'],'a let in a let':['return let y = 0','    let z = USE','        y + z','    end','end'],'a rest of a try':['x = try','    USE','catch','    0','finally','    flag = false','end','return x']}
HELP=f('tell(x::Int)::Int','return x')+f('run_one(g::G) where {G}','return g()')+f('parse_one(text::String)::Int','return text == "1" ? 1 : 9')
THINGS={'a function':('weigh(own)',W,W2,'weigh(Own)'),'a constant':('LIMIT',L,L2,'LIMIT'),'==':('(own == Own(own.size) ? 1 : 9)',EQUAL,None,None),'<':('(own < Own(5) ? 9 : 1)',LESS,LESS2,'isless(Own, Own)'),
 'a conversion of a let':('(let c::Int = own; c end)',TO,TO2,None),'a loop over an own value':('(n = 0; for _ in own; n += 1; end; n)',STEP,STEP2,None)}
for form,lines in FORMS.items():
    for thing,(use,first,second,name) in THINGS.items():
        if second is None: first,second,name=EQ,EQ2,E
        if thing=='a conversion of a let': name='convert(Type{Int}, Own)'
        if thing=='a loop over an own value': name='iterate(Own, Int)'
        for generic in (False,True):
            text=f('work(own::T, flag::Bool) where {T}' if generic else 'work(own::Own, flag::Bool)',*[l.replace('USE',use) for l in lines])+HELP
            title=f'{form}, {thing}{", generic" if generic else ""}'; SHARED[title]=''; CASES.append((title,first+'\n'+text+t('work(Own(1), true) == (work(Own(1), true) == 1 ? 1 : 0)'),[second],[name]))
