# kept.py <server> <seed> <programs> <edits> [-v]: random edits of own methods that the run selects for open values. After each edit, the kept results of the tests must be those of a new store with the same text.
import collections,json,os,random,re,shutil,subprocess,sys,tempfile,time
V='-v' in sys.argv; A=[a for a in sys.argv if a!='-v']; R=random.Random(int(A[2])); C=collections.Counter(); strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s)
HEAD='''struct Label
    text::String
end

struct Size
    count::Int
end

function hide(value)::Any
    return value
end

function start_all()::Vector{Any}
    return Any[Label("a"), Label("a"), Label("b"), Size(1), Size(2), (Label("a"), 1), (1, 2), 1, "a", nothing]
end
'''
# The slots: the head of the method, the result type, and its bodies. The third body has an error.
W={'==(L,L)':('Base.:(==)(a::Label, b::Label)','Bool',['a.text == b.text','false','a.word == b.text']),'==(L,Any)':('Base.:(==)(a::Label, b::Size)','Bool',['true','false','a.word']),'==(S,S)':('Base.:(==)(a::Size, b::Size)','Bool',['true','a.count < b.count','find_none(a)']),
 'isless(L,L)':('Base.isless(a::Label, b::Label)','Bool',['a.text < b.text','b.text < a.text','a.word < b.text']),'isless(S,S)':('Base.isless(a::Size, b::Size)','Bool',['a.count < b.count','false','a.word']),'<(S,S)':('Base.:<(a::Size, b::Size)','Bool',['b.count < a.count','true','a.word']),
 '+(L,L)':('Base.:+(a::Label, b::Label)','Label',['Label(string(a.text, b.text))','a','Label(a.word)']),'+(S,S)':('Base.:+(a::Size, b::Size)','Size',['Size(a.count + b.count)','b','a.word']),'length(L)':('Base.length(a::Label)','Int',['3','1','a.word']),
 'getindex(L)':('Base.getindex(a::Label, place::Int)','Int',['place','7','a.word']),'convert':('Base.convert(::Type{Label}, a::Size)','Label',['Label("size")','Label("other")','Label(a.word)']),'property':('Base.getproperty(a::Size, name::Symbol)','Any',['getfield(a, :count)','string(name)','find_none(a)']),
 'hash(L)':('Base.hash(a::Label, seed::UInt64)','UInt64',['seed','hash(a.text, seed)','hash(a.word, seed)']),'in(L)':('Base.in(a::Int, b::Label)','Bool',['true','false','b.word']),
 'pick(L)':('pick(a::Label)','String',['"label"','"other label"','a.word']),'pick(T)':('pick(a::Tuple{Label,Any})','String',['"label pair"','"pair"','a[1].word']),'pick(II)':('pick(a::Tuple{Int,Int})','String',['"ints"','"two"','find_none(a)']),'pick(same)':('pick(a::Tuple{T,T}) where {T}','String',['"same"','"equal"','find_none(a)']),
 'pick(Any)':('pick(a)','String',['"any"','"all"','find_none(a)']),'pick(tuple)':('pick(a::Tuple)','String',['"tuple"','"parts"','find_none(a)'])}
TESTS={'equal':'list[i] == list[j]','same':'isequal(list[i], list[j])','other':'list[i] != list[j]','same_value':'hide(isequal)(list[i], list[j])','equal_value':'hide(==)(list[i], list[j])','lists':'Any[list[i]] == Any[list[j]]','same_lists':'isequal(Any[list[i]], Any[list[j]])','inside':'list[i] in Any[list[j], 5]',
 'tuples':'(list[i], 1) == (list[j], 1)','same_tuples':'isequal((list[i], 1), (list[j], 1))','less':'isless(list[i], list[j])','before':'list[i] < list[j]','sum':'list[i] + list[j]','length':'length(list[i])','index':'list[i][1]','hash':'hash(list[i]) == hash(list[j])','field':'list[i].other',
 'label':'make_label(list[i])','pick':'pick(list[i])','pick_pair':'pick((list[i], list[j]))','pick_value':'hide(pick)(list[i])','pick_list':'pick(Any[list[i]]...)','ask':'hasmethod(pick, Tuple{typeof(x)})','in_label':'1 in list[i]'}
GIVES={'sum':['Label(\"ab\")','Label(\"aa\")','Label(\"a\")','Size(3)','Size(2)'],'length':['3','1'],'index':['1','7'],'field':['1','2','other'],'label':['size','other','a'],**{t:['label','other label','label pair','pair','ints','two','same','equal','any','all','tuple','parts'] for t in('pick','pick_pair','pick_value','pick_list')}}
def method(slot,body,typed):
    h,t,b=W[slot]; w=''
    if ' where ' in h: h,w=h.split(' where '); w=' where '+w
    return f'function {h}{"::"+t if typed else ("::Any" if w else "")}{w}\n    return {b[body]}\nend\n'
def test(n,k,i,j,e): return f'function test_{n}_{k}()\n    list = start_all()\n    i = {i}\n    j = {j}\n    x = list[i]\n    return string({TESTS[k]}) == {json.dumps(e)}\nend\n'
class Store:
    def __init__(s):
        s.f=tempfile.mkdtemp(prefix='giulia-adversarial-light-'); s.p=subprocess.Popen([A[1],'start',s.f],stdout=open(s.f+'/out','w'),stderr=open(s.f+'/err','w'),env=dict(os.environ,GIULIA_SEED='0'))
        for i in range(300):
            if 'The server is ready' in open(s.f+'/out').read(): break
            time.sleep(0.05)
    def ask(s,*w,text=None):
        k=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
        r=subprocess.run([s.f+'/giulia',*w],capture_output=True,text=True,cwd=s.f,**k)
        try: return json.loads(r.stdout)
        except Exception: return {'error':'raw '+r.stdout[:300]+r.stderr[:200]}
    def close(s): s.p.kill(); s.p.wait(); shutil.rmtree(s.f,ignore_errors=True)
def results(z):
    z=z.get('tests',z); D={'error':strip(str(z.get('error')))}; D['passed']=z.get('passed')
    for q in z.get('problems',[]): D[strip(q['test'])]=(q.get('outcome'),strip(str(q.get('exception',''))))
    for q in z.get('blocked',[]): D[strip(q['test'])]=('blocked',)     # the named method can be another one of the errors
    return D
for k in range(int(A[3])):
    s=Store(); state={}
    for slot in W:
        if R.random()<0.55: state[slot]=(R.choice([0,0,1,2]) if R.random()<0.4 else R.choice([0,1]),R.random()<0.6)
    names=[(n,t,R.randint(1,10),R.randint(1,10)) for n,t in enumerate(R.sample(sorted(TESTS),12)+R.choices(sorted(TESTS),k=6))]
    label='function make_label(value)::String\n    label::Label = value\n    return label.text\nend\n'
    tests=''.join(test(n,t,i if R.random()<0.3 else R.choice([1,2,3,6,7]),j if R.random()<0.3 else R.choice([1,2,3,6,7]),R.choice(GIVES.get(t,['true']))) for n,t,i,j in names)
    y=s.ask('set','main','--from','1','m.gl','--whole',text=HEAD+label+tests+''.join(method(a,*b) for a,b in state.items())); cur=y.get('program'); log=[]
    if cur is None: C['START '+strip(str(y))[:200]]+=1; s.close(); continue
    s.ask('test','main','--all')
    for step in range(int(A[4])):
        slot=R.choice(sorted(W)); old=state.get(slot)
        if old and R.random()<0.3:
            text=method(slot,*old); names_of=s.ask('list','main') if False else None
            del state[slot]; y=s.ask('set','main','--from',str(cur),'m.gl','--whole',text=HEAD+label+tests+''.join(method(a,*b) for a,b in state.items())); log.append('delete '+slot)
        else:
            new=(R.choice([0,0,0,1,1,1,2]),R.random()<0.6)
            if new==old: continue
            state[slot]=new; y=s.ask('set','main','--from',str(cur),'m.gl',text=method(slot,*new)); log.append(f'set {slot} {new}')
        if 'program' not in y: C['EDIT '+strip(str(y))[:150]]+=1; print('EDIT',k,step,log[-3:],strip(str(y))[:300]); open(f'kept-{A[2]}-{k}-{step}.gl','w').write(HEAD+label+tests+''.join(method(a,*b) for a,b in state.items())) if V else 0; break
        cur=y['program']; got=results(s.ask('test','main'))
        n=Store(); whole=HEAD+label+tests+''.join(method(a,*b) for a,b in state.items()); y2=n.ask('set','main','--from','1','m.gl','--whole',text=whole); want=results(n.ask('test','main')) if 'program' in y2 else {'error':str(y2)[:200]}; n.close()
        if got==want and got['error']=='None': C['equal']+=1; C['tests that pass']+=got['passed'] or 0; C['tests blocked']+=sum(1 for v in got.values() if v==('blocked',)); C['tests with a problem']+=sum(1 for v in got.values() if isinstance(v,tuple) and v!=('blocked',))
        else:
            C['DIFFERENT']+=1; d={q:(got.get(q),want.get(q)) for q in set(got)|set(want) if got.get(q)!=want.get(q)}; print('DIFFERENT',k,step,log[-4:],'kept, new:',str(d)[:500],'errors',got['error'][:200],want['error'][:200])
            if V: open(f'kept-{A[2]}-{k}-{step}.gl','w').write(whole)
            break
    s.close()
print(dict(C))
