# names.py write <seed> <count> <programs.json> <file.jl>: random functions with a `let` or a `local` whose variable has the name of a thing, and their stages
# names.py run <server> <programs.json> <answers of julia> <texts.json> [<from> <to>]: the stages in a store; each value must be that of stock Julia, and a new name of a thing must not change it
# names.py check <programs.json> <answers of julia> <texts.json> <file.jl>: the shown texts after a new name, for stock Julia
import json,os,random,re,subprocess,sys,tempfile,time,shutil
MORE=float(os.environ.get('MORE','.25'))      # how often a statement gives the variable another value; above .25, a second block with the same name can follow
HEAD='''function tell(value)::String
    return string(value)
end

'''
# The kind of the thing: the variable, the definition, another version of it, and a use of the thing that gives an Int.
KINDS={'function':('limit','function limit(x::Int)::Int\n    return 10 * x\nend\n','function limit(x::Int)::Int\n    return 30 * x\nend\n','limit(2)'),
 'function without an argument':('limit','function limit()::Int\n    return 10\nend\n','function limit()::Int\n    return 30\nend\n','limit()'),
 'generic function':('limit','function limit(x::T) where {T}\n    return x\nend\n','function limit(x::T) where {T}\n    return x + x\nend\n','limit(3)'),
 'constant':('limit','const limit = 7\n','const limit = 9\n','(limit + 0)'),
 'constant list':('limit','const limit = [7, 8]\n','const limit = [9, 8]\n','limit[1]'),
 'struct':('Limit','struct Limit\n    size::Int\nend\n','struct Limit\n    size::Float64\nend\n','Limit(4).size'),
 'struct type':('Limit','struct Limit\n    size::Int\nend\n','struct Limit\n    size::Int\n    more::Int\nend\n','fieldcount(Limit)'),
 'type of the language':('Int','','','Int(3)'),'function of the language':('length','','','length("abc")'),
 'type parameter':('T','','','sizeof(T)'),'argument':('limit','','','limit'),'nothing':('limit','','','4'),
 'variable':('limit','','','limit')}
def build(r,kind,variable):
    N,first,second,OLD=KINDS[kind]
    value=r.choice(['5','5',OLD+' + 1','i0 + 1','tell("ab")']); number=not value.startswith('tell')
    if kind=='type of the language': typed=False
    else: typed=r.random()<.35
    T='::Int' if number else '::String'
    uses=[f'tell({N})',f'"${N}"',f'"<$({N})>"',f'tell((() -> {N})())',f'keep(; {N})',f'keep({N} = {N})',f'tell(({N} = {N},).{N})',f'tell((; {N}).{N})',f'tell(Holder({N}).{N})',f'tell(:{N} === Symbol("{N}"))',
          f'tell([{N} for j in 1:1][1])',f'tell([{N} for {N} in 3:4][2])',f'tell({N} isa Int)',f'tell(map_one({N} -> {N}, 8))',f'tell(map_one(j -> {N}, 8))',f'tell(let {N} = {N}; {N} end)',f'tell({N} === {N})']
    if number: uses+=[f'tell({N} + 1)',f'tell({N} > 2 ? {N} : 0)',f'tell([1, 2, 3][{N} > 3 ? 3 : 2])',f'tell(-{N})',f'tell(2{N})']
    stat=[f'add(x) = tell({N})',f'other = {N}',f'{N} = {N}']+([f'{N} += 1',f'{N} = {N} + 1'] if number else [])
    # A second value of the variable in a scope inside of its own scope.
    if number: stat+=[f'for j in 1:2\n    {N} += j\nend',f'if flag\n    {N} = {N} + 3\nend',f'let\n    {N} = {N} + 4\nend',f'try\n    {N} += 6\ncatch\nend',f'change = () -> ({N} += 7; {N})\nchange()',f'let {N} = {N}\n    {N} += 8\n    r = string(r, {N})\nend',
          f'for j in 1:1\n    local {N} = 50\n    {N} += j\n    r = string(r, {N})\nend']
    lines=[]; shown=[]
    for _ in range(r.randint(1,3)):
        if r.random()<MORE:
            s=r.choice(stat); lines.append(s); lines[-1:]=s.split('\n'); shown.append('add(1)' if s.startswith('add') else 'tell(other)' if s.startswith('other') else f'tell({N})')
        else: shown.append(r.choice(uses))
    result='string('+', " ", '.join(shown)+')'
    islet=r.random()<.6
    t=T if typed else ''
    form=r.randrange(7)
    if islet:
        head,pre=[(f'{N}{t} = {value}',[]),(f'{N}{t} = {value}',[]),(f'{N}{t}',[f'{N} = {value}']),(f'({N}, other2) = ({value}, 1)',[]),(f'other3 = {value}, {N}{t} = other3',[]),(f'{N}{t} = {value}, other4 = {N}',[]),('',[f'{N} = {value}'])][form]
        body=pre+lines+[result]
        block=f'let {head}\n'+'\n'.join('    '+l for l in body)+'\nend'
        short='let '+head+('; ' if head else '; ')+'; '.join(body)+' end'
        use=block if any('\n' in l or l.startswith(('for ','if ','let','try','change')) for l in lines) else r.choice([block,block,short])
        place=r.randrange(12)
        w=[f'r = {use}',f'for i in 1:2\n    r = string(r, {use})\nend',f'try\n    r = {use}\ncatch\n    r = "caught"\nend',f'make = j -> ({use})\nr = make(1)',f'items = [({use}) for i in 1:2]\nr = string(items[1], items[2])',
           f'r = flag ? ({use}) : "none"',f'r = tell({use})',f'if flag\n    r = {use}\nend',f'r = "<$({use})>"',f'r = let k = 1\n{use}\nend',f'r = keep({N} = {use})',f'i = 0\nwhile i < 2\n    i += 1\n    r = string(r, {use})\nend'][place]
        after=r.random()<.7
    else:
        pre=[[f'local {N}{t} = {value}'],[f'local {N}{t} = {value}'],[f'local {N}{t}',f'{N} = {value}'],[f'local {N}{t}',f'if flag',f'    {N} = {value}','else',f'    {N} = {value}','end'],[f'local ({N}, other2) = ({value}, 1)'],[f'local {N}, other3 = {value}, 1'],[f'local {N}{t} = {value}']][form]
        if form==6 and r.random()<.5: pre=[f'(local {N}{t} = {value})']
        body=pre+lines+[f'r = string(r, {result})']; ind=lambda n: '\n'.join('    '*n+l for l in body)
        place=r.randrange(9); after=place!=0 and r.random()<.7
        w=[ind(0),f'for i in 1:2\n{ind(1)}\nend',f'try\n{ind(1)}\ncatch\n    r = "caught"\nend',f'try\n    error("a")\ncatch\n{ind(1)}\nend',f'i = 0\nwhile i < 2\n    i += 1\n{ind(1)}\nend',f'let k = 1\n{ind(1)}\nend',
           'make = function (j)\n'+'\n'.join('    '+l for l in pre+lines+[f'return {result}'])+'\nend\nr = make(1)',f'if flag\n    for i in 1:1\n{ind(2)}\n    end\nend','r = map_one(1) do j\n'+'\n'.join('    '+l for l in pre+lines+[f'return {result}'])+'\nend'][place]
    lines=w.split('\n')
    if r.random()<MORE-.25:
        value2=r.choice(['8','"cd"','i0 + 2']); grow=f'{N} = tell({N})' if value2[0]=='"' else f'{N} += 1'; begin=r.choice([f'local {N} = {value2}',f'local {N}\n    {N} = {value2}'])
        lines+=r.choice([f'for i in 1:2\n    {begin}\n    {grow}\n    r = string(r, "+", {N})\nend',f'try\n    {begin}\n    {grow}\n    r = string(r, "+", {N})\nfinally\nend',f'let\n    {begin}\n    {grow}\n    r = string(r, "+", {N})\nend']).split('\n')
    if after: lines.append(f'r = string(r, " after ", {OLD})')
    if kind=='variable': lines.insert(0,'limit = 6')
    sig={'argument':'i0::Int, flag::Bool, limit::Int','type parameter':'i0::T, flag::Bool'}.get(kind,'i0::Int, flag::Bool'); where=' where {T}' if kind=='type parameter' else ''
    call='work(1, true, 6)' if kind=='argument' else 'work(1, true)'
    more=f'function map_one(f::F, x)::Any where {{F}}\n    return f(x)\nend\n\nstruct Holder\n    {N}::Any\nend\n\nfunction keep(; {N})::String\n    return string("kept ", {N})\nend\n\n'
    text=f'function work({sig})::String{where}\n    r = ""\n'+'\n'.join('    '+l for l in lines)+f'\n    return r\nend\n\nfunction describe()::String\n    return {call}\nend\n'
    # Another thing with a use inside of the block, which can get the name of the variable.
    if variable: text=text.replace(result,'string(zeta(1), " ", '+result[len('string('):]); more+='function zeta(x::Int)::Int\n    return x + 90\nend\n\n'
    return dict(kind=kind,name=N,first=first,second=second,rest=more+text,zeta=variable)
def module(k,text): return f'module {k}\n{HEAD}{text}\nend\nprintln("{k} ", try repr(Base.invokelatest({k}.describe)) catch e; "THROWS "*string(typeof(e)) end)\n'
mode=sys.argv[1]
if mode=='write':
    r=random.Random(int(sys.argv[2])); P=[]; kinds=list(KINDS)
    for k in range(int(sys.argv[3])): P.append(build(r,kinds[k%len(kinds)],r.random()<.3))
    json.dump(P,open(sys.argv[4],'w')); out=open(sys.argv[5],'w')
    # An error of the syntax must not end the file.
    for k,p in enumerate(P):
        for j,d in enumerate((p['first'],p['second'])):
            if j and not d: continue
            out.write(f'try include_string(Main, {json.dumps(module(f"M{k}_{j}",d+chr(10)+p["rest"])).replace("$",chr(92)+"$")}) catch e; println("M{k}_{j} REFUSED ", replace(first(sprint(showerror, e), 200), "\\n" => " ")) end\n')
    sys.exit()
P=json.load(open(sys.argv[2] if mode=='check' else sys.argv[3])); J={}
for l in open(sys.argv[3] if mode=='check' else sys.argv[4]):
    if l.startswith('M'): a,b=l.rstrip('\n').split(' ',1); J[a]=b
if mode=='check':
    out=open(sys.argv[5],'w')
    for l in open(sys.argv[4]):
        k,step,text=json.loads(l)
        text+='\n'+''.join(f'const {n} = {re.sub("[₀-₉]+$","",n)}\n' for n in sorted(set(re.findall(r'\w*[^\W₀₁₂₃₄₅₆₇₈₉][₀₁₂₃₄₅₆₇₈₉]+',text))))
        out.write(f'try include_string(Main, {json.dumps(module(f"M{k}_{step}",text)).replace("$",chr(92)+"$")}) catch e; println("M{k}_{step} REFUSED ", replace(first(sprint(showerror, e), 200), "\\n" => " ")) end\n')
    sys.exit()
FROM,TO=(int(sys.argv[6]),int(sys.argv[7])) if len(sys.argv)>7 else (0,10**9)
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-'); S=None; strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s); texts=open(sys.argv[5],'a')
def raw(*w,text=None):
    kw=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    return subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**kw).stdout
def ask(*w,text=None):
    a=raw(*w,text=text)
    try: return json.loads(a)
    except Exception: return {'error':'raw '+a[:300]}
import collections; C=collections.Counter(); G=collections.defaultdict(list)
def report(what,k,step,more): C[what]+=1; G[what].append((k,step,more))
try:
    S=subprocess.Popen([sys.argv[2],'start',F],stdout=open(F+'/out','w'),stderr=open(F+'/err','w'),env=dict(os.environ,GIULIA_SEED='0',GIULIA_ORDER_SEED=os.environ.get('CASE_ORDER','0')))
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    n=ask('set','main','--from','1','start.gl','--all',text=HEAD)['program']
    for k,p in enumerate(P):
        if not FROM<=k<TO: continue
        w0=J.get(f'M{k}_0','missing'); w1=J.get(f'M{k}_1',w0); bad=lambda w: w[:1]!='"'
        values=sorted({w for w in (w0,w1) if not bad(w)}); tests=''.join(f'\nfunction test_{i}()::Bool\n    return describe() == {w}\nend\n' for i,w in enumerate(values))
        b=f'p{k}'; ask('branch',b,'main'); y=ask('set',b,'--from',str(n),'program.gl','--all',text=p['first']+'\n'+p['rest']+(tests or '\nfunction test_0()::Bool\n    return describe() == ""\nend\n'))
        if 'errors' in y and 'program' not in y or 'error' in y:
            m=strip(str((y.get('errors') or [{'message':y.get('error')}])[0]['message'])); report('refused, and Julia '+('refuses' if 'REFUSED' in w0 else 'throws' if 'THROWS' in w0 else 'runs')+': '+re.sub(r'`[^`]*`','`…`',m)[:110],k,0,m); continue
        cur=str(y['program'])
        def good(y,want,step):
            z=ask('test',b,'--all'); z=z.get('tests',z); wrong={strip(q['test']):(q.get('outcome'),strip(str(q.get('reason','')))) for q in z.get('problems',[])}
            for q in z.get('blocked',[]): wrong[strip(q['test'])]=('blocked',strip(q['error_in']))
            e=[strip(e['message']) for e in y.get('errors',[])]
            if bad(want):
                if not wrong and values: report('no error, and Julia has one',k,step,want)
                elif not values and not e and 'stopped' not in str(wrong): report('no error, and Julia has one',k,step,want+str(wrong))
                else: C['an error in both']+=1
                return False
            i=values.index(want); ok=f'test_{i}()' not in wrong and all(f'test_{j}()' in wrong for j in range(len(values)) if j!=i)
            if ok: C['right']+=1; return True
            if e: report('error, and Julia runs: '+re.sub(r'`[^`]*`','`…`',e[0])[:110],k,step,e[0]); return False
            w=wrong.get(f'test_{i}()'); report('ANOTHER VALUE' if w and w[0]=='failed' else 'stopped: '+str(w)[:100],k,step,want); return False
        ok=good(y,w0,'start')
        def show(step):
            t=raw('show',b); t='\n'.join(l for l in t.split('\n') if not l.startswith('#')); texts.write(json.dumps([k,step,t])+'\n')
            y=ask('set',b,'--from',cur,'program.gl','--all',text=t)
            if y.get('changes')!=[]: report('the shown text is another program for `set`',k,step,strip(str(y))[:300])
            if 'program' in y: globals().update(cur=str(y['program']))
        def do(step,want,*c,text=None):
            global cur
            y=ask(c[0],b,'--from',cur,*c[1:],'--all',text=text)
            if 'program' not in y: report(f'{step} refused: '+re.sub(r'`[^`]*`|\b(limit|Limit|bound|work\S*|zeta)\b','…',strip(str(y.get('errors') or y.get('error'))))[:150],k,step,str(y)[:300]); return None
            cur=str(y['program']); return good(y,want,step)
        if not ok: continue
        if p['second']:
            if do('edit',w1,'set','program.gl',text=p['second']) and do('back',w0,'set','program.gl',text=p['first']):
                if do('rename',w0,'rename',p['name'],'Bound' if p['name'][0]=='L' else 'bound') is not None: show('rename')
                if do('rename back',w0,'rename','Bound' if p['name'][0]=='L' else 'bound',p['name']) is not None: show('rename_back')
        if p['zeta'] and p['kind'] in ('nothing','argument','variable','type parameter'):
            if do('zeta gets the name',w0,'rename','zeta',p['name']) is not None: show('zeta')
        if p['kind']=='nothing': do('a new thing with the name',w0,'set','program.gl',text='function limit(x::Int)::Int\n    return 10 * x\nend\n') if not p['zeta'] else None
finally:
    if S: S.kill(); S.wait()
    shutil.rmtree(F)
for w,n in C.most_common(): print(n,'|',w,'|',[(k,s) for k,s,_ in G[w][:4]])
