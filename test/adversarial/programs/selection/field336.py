# field336.py cases <file.jl>: write the Julia file; field336.py run <server> <answers of julia>: the same stages in a store
import json,os,re,subprocess,sys,tempfile,time,shutil
HEAD='''abstract type Shape end

function hide(value)::Any
    return value
end

function tell(value)::String
    if value === Int
        return "Int"
    elseif value === String
        return "String"
    elseif value === Float64
        return "Float64"
    elseif value === Any
        return "Any"
    elseif value === Real
        return "Real"
    elseif value === Integer
        return "Integer"
    elseif value === Number
        return "Number"
    elseif value isa Bool
        if value
            return "yes"
        end
        return "no"
    elseif value isa Int
        return string("int ", value)
    elseif value isa Float64
        return string("float ", value)
    elseif value isa String
        return string("text ", value)
    elseif value isa Type
        return "a type"
    end
    return "other"
end

function list_all(names)::String
    text = ""
    for name in names
        text = string(text, name, " ")
    end
    return text
end

'''
def st(name,fields,head='struct',params='{T}',above=''):
    return f"{head} {name}{params}{above}\n"+''.join(f"    {f}\n" for f in fields)+"end\n\n"
c,k='content::T','count::Int'
TWO=[('start',[c,k]),('type',[c,'count::Float64']),('open',[c,'count::Any']),('name',[c,'number::Int']),('order',['count::Int',c]),('new',[c,k,'more::Int']),('less',[c])]
SAFE=[('start',[c,k]),('type',[c,'count::Float64']),('open',[c,'count::Any']),('real',[c,'count::Real']),('name',[c,'number::Int']),('swap',['count::T','content::Int'])]
CASES=[]
def case(title,stages,rest): CASES.append((title,stages,rest))
one=lambda stages,**o: [(n,st('Case',f,**o)) for n,f in stages]
for title,e in [('fieldtype','tell(fieldtype(hide(Case)::Type, hide(:count)::Symbol))'),('fieldtype of Case{Int}','tell(fieldtype(hide(Case{Int})::Type, hide(:count)::Symbol))'),
        ('hasfield','tell(hasfield(hide(Case)::Type, hide(:count)::Symbol))'),('hasfield of Case{String}','tell(hasfield(hide(Case{String})::Type, hide(:count)::Symbol))'),
        ('fieldcount','tell(fieldcount(hide(Case{Int})::DataType))'),('fieldnames','list_all(fieldnames(hide(Case{Int})::DataType))'),
        ('name made from texts','tell(hasfield(hide(Case)::Type, Symbol(string("cou", "nt"))))')]:
    case(title,one(TWO),f'function describe()::String\n    return {e}\nend\n')
for how,sig in [('Any','value'),('Case','value::Case'),('Case{Int}','value::Case{Int}'),('a type parameter','value::T'),('Union{Case,Nothing}','value::Union{Case,Nothing}'),('Union{Case{Int},Case{String}}','value::Union{Case{Int},Case{String}}')]:
    w=' where {T}' if '::T' in sig else ''
    for title,e in [('getfield','tell(getfield(value, name))'),('isdefined','tell(isdefined(value, name))'),('getproperty','tell(getproperty(value, name))'),('hasproperty','tell(hasproperty(value, name))'),('fieldtype','tell(fieldtype(typeof(value), name))'),('hasfield','tell(hasfield(typeof(value), name))')]:
        case(f'{title} through {how}',one(SAFE),f'''function look({sig}, name::Symbol)::String{w}
    try
        return {e}
    catch error
        return "an error"
    end
end

function describe()::String
    return look(Case{{Int}}(1, 2), Symbol(string("cou", "nt")))
end
''')
# through an abstract type and a union of two structs; the edit is in one of them
two=lambda stages: [(n,st('Case',f,above=' <: Shape')) for n,f in stages]
for how,sig in [('Shape','value::Shape'),('Union{Case,Ring}','value::Union{Case,Ring}'),('Union{Case{Int},Ring{Int}}','value::Union{Case{Int},Ring{Int}}'),('Union{Ring,Case{T}}','value::Union{Ring,Case{T}}'),('Any','value')]:
    w=' where {T}' if '{T}' in sig else ''
    if w: continue
    for title,e in [('getfield','tell(getfield(value, name))'),('isdefined','tell(isdefined(value, name))'),('hasproperty','tell(hasproperty(value, name))'),('getproperty','tell(getproperty(value, name))')]:
        case(f'{title} of two structs through {how}',two(SAFE),st('Ring',['size::T','count::String'],above=' <: Shape')+f'''function look({sig}, name::Symbol)::String{w}
    try
        return {e}
    catch error
        return "an error"
    end
end

function describe()::String
    text = ""
    for value in Any[Case{{Int}}(1, 2), Ring{{Int}}(3, "four")]
        text = string(text, look(value{'::'+sig.split('::')[1+0] if 0 else ''}, Symbol(string("cou", "nt"))), ", ")
    end
    return text
end
''')
case('getfield in a vector of the abstract type',two(SAFE),st('Ring',['size::T','count::String'],above=' <: Shape')+'''function describe()::String
    text = ""
    name = Symbol(string("cou", "nt"))
    for value in Shape[Case{Int}(1, 2), Ring{Int}(3, "four")]
        if isdefined(value, name)
            text = string(text, tell(getfield(value, name)), ", ")
        else
            text = string(text, "none, ")
        end
    end
    return text
end
''')
case('a write through the abstract type',[(n,st('Case',f,head='mutable struct',above=' <: Shape')) for n,f in SAFE],'''function change!(value::Shape, name::Symbol)::String
    try
        setfield!(value, name, 7)
        return tell(getfield(value, name))
    catch error
        return "an error"
    end
end

function describe()::String
    return change!(Case{Int}(1, 2), Symbol(string("cou", "nt")))
end
''')
case('setproperty! through Any',[(n,st('Case',f,head='mutable struct')) for n,f in SAFE],'''function change!(value, name::Symbol)::String
    try
        setproperty!(value, name, 7)
        return tell(getproperty(value, name))
    catch error
        return "an error"
    end
end

function describe()::String
    return change!(Case{Int}(1, 2), Symbol(string("cou", "nt")))
end
''')
LIMIT=[('start','{T<:Number}'),('integer','{T<:Integer}'),('all','{T}'),('two','{T<:Real}')]
for title,e in [('of the struct','tell(fieldtype(hide(Case)::Type, hide(:content)::Symbol))'),('of a value','tell(fieldtype(typeof(hide(Case{Int}(1, 2))), hide(:content)::Symbol))')]:
    case('limit '+title,[(n,st('Case',[c,k],params=p)) for n,p in LIMIT],f'function describe()::String\n    return {e}\nend\n')
case('one of two parameters open',[(n,st('Case',f,params='{S,T}')) for n,f in [('start',['content::S','count::T']),('swap',['content::T','count::S']),('type',['content::S','count::Int']),('name',['content::S','number::T'])]],'''function describe()::String
    type = hide(Case{Int})::Type
    name = Symbol(string("cou", "nt"))
    if hasfield(type, name)
        return tell(fieldtype(type, name))
    end
    return "none"
end
''')
case('a struct in a struct',one(TWO),'''struct Outer{S}
    part::S
end

function describe()::String
    type = fieldtype(hide(Outer{Case{Int}})::Type, hide(:part)::Symbol)
    return tell(hasfield(type, Symbol(string("cou", "nt"))))
end
''')
case('a constant with the names',one(TWO),'''const NAMES = [Symbol(string("cou", "nt")), Symbol(string("mo", "re"))]

function describe()::String
    text = ""
    for name in NAMES
        text = string(text, tell(hasfield(hide(Case{Int})::Type, name)), " ")
    end
    return text
end
''')
case('the struct becomes mutable',[('start',st('Case',[c,k])),('mutable',st('Case',[c,k],head='mutable struct')),('const',"mutable struct Case{T}\n    content::T\n    const count::Int\nend\n\n")],'''function describe()::String
    value = hide(Case{Int}(1, 2))
    try
        setfield!(value, Symbol(string("cou", "nt")), 5)
        return tell(getfield(value, Symbol(string("cou", "nt"))))
    catch error
        return "an error"
    end
end
''')
if sys.argv[1]=='cases':
    out=open(sys.argv[2],'w')
    for i,(t,stages,rest) in enumerate(CASES):
        for j,(n,s) in enumerate(stages):
            out.write(f'module M{i}_{j}\n{HEAD}{s}{rest}end\ntry\n println({i}, " ", {j}, " ", Base.invokelatest(M{i}_{j}.describe))\ncatch e\n println({i}, " ", {j}, " THROWS ", typeof(e))\nend\n')
    print(len(CASES),'cases'); sys.exit()
SERVER,ANS=sys.argv[2:4]; J={}
for l in open(ANS):
    i,j,a=l.rstrip('\n').split(' ',2); J[int(i),int(j)]=a
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-'); P=None
strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s)
def ask(*w,text=None):
    kw=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    r=subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**kw)
    try: return json.loads(r.stdout)
    except Exception: return {'error':'raw '+r.stdout[:300]+r.stderr[:200]}
count=bad=same=0; seen=set()
try:
    P=subprocess.Popen([SERVER,'start',F],stdout=open(F+'/out','w'),stderr=open(F+'/err','w'),env=dict(os.environ,GIULIA_SEED='0',GIULIA_ORDER_SEED=os.environ.get('CASE_ORDER','0')))
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    n=ask('set','main','--from','1','start.gl','--all',text=HEAD); print(str(n)[:300]) if 'program' not in n else None; n=n['program']
    for i,(t,stages,rest) in enumerate(CASES):
        answers=sorted({J[i,j] for j in range(len(stages)) if not J[i,j].startswith('THROWS')})
        tests=''.join(f'\nfunction test_{a}()::Bool\n    return describe() == {json.dumps(x)}\nend\n' for a,x in enumerate(answers))
        b=f'p{i}'; ask('branch',b,'main'); y=ask('set',b,'--from',str(n),'program.gl','--all',text=stages[0][1]+rest+tests)
        if 'error' in y: print(i,t,'REFUSED',strip(y['error'])[:300]); continue
        cur=y.get('program',n); order=[0]+[j for j in range(1,len(stages))]+[0]+list(range(len(stages)-1,0,-1))
        for step,j in enumerate(order):
            if step:
                y=ask('set',b,'--from',str(cur),'program.gl','--all',text=stages[j][1])
                if 'error' in y: print(i,t,stages[j][0],'REFUSED',strip(y['error'])[:200]); continue
                cur=y.get('program',cur)
            z=ask('test',b,'--all'); tt=z.get('tests',z); problems={strip(p['test']):p for p in tt.get('problems',[])}; blocked=tt.get('blocked',[])
            good=[a for a,x in enumerate(answers) if f'test_{a}()' not in problems and not any(strip(p['test'])==f'test_{a}()' for p in blocked)]
            want=J[i,j]; count+=1
            if [answers[a] for a in good]!=[want] and not (want.startswith('THROWS') and not good):
                bad+=1; key=(i,j); 
                if key in seen: continue
                seen.add(key); why=[strip(e['message']) for e in y.get('errors',[])][:1] or sorted({strip(str(p.get('reason','')))[:160] for p in problems.values()})[:2]
                print('DIFFERENT',i,t,'| stage',stages[j][0],'step',step,'| julia',want,'| giulia',[answers[a] for a in good],why)
finally:
    if P: P.kill(); P.wait()
    shutil.rmtree(F)
print(count,'stages,',bad,'differences,',len(CASES),'cases')
