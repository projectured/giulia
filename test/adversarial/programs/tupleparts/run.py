# run.py <server> <programs> [<from> <to>] [-v]: the programs of gen.jl in a store: each state of an edit chain must give the results of stock Julia, also the kept results of the tests
import json,os,re,subprocess,sys,tempfile,time,shutil,collections
V='-v' in sys.argv; A=[a for a in sys.argv if a!='-v']
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-'); P=None; strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s)
programs=[json.loads(l) for l in open(A[2])]; FROM,TO=(int(A[3]),int(A[4])) if len(A)>4 else (0,10**9); C=collections.Counter(); G=collections.defaultdict(list)
def ask(*w,text=None):
    k=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    r=subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**k)
    try: return json.loads(r.stdout)
    except Exception: return {'error':'raw '+r.stdout[:300]+r.stderr[:200]}
# A reason without the names and types of this program.
def short(m):
    m=re.sub(r'`[^`]*`','`…`',m).replace('(::Reader)','Reader')
    # each group in round brackets behind a name, with the groups inside of it
    while True:
        n=re.sub(r'([\w!+]|\w\{[^()]*\})\((?!…)[^()]*\)( where \{[^}]*\})?',r'\1(…)',m)
        n=re.sub(r'(?<=[\s,])\((?!…)[^()]*\)','…',n) if n==m else n
        if n==m: break
        m=n
    m=re.sub(r'exists as .*','exists as …',m); m=re.sub(r'the methods for (this value|these values) are .*','the methods are …',m); m=re.sub(r'(the type|of type|gives|needs|for) [A-Z@][\w@]*(\{.*?\}+)?(?=[ ,;:]|$)',r'\1 T',m)
    return m[:150]
def report(what,k,step,call,more=''):
    C[what]+=1; G[what].append((k,step,call,more))
REFUSED=('there is no pick','there is no Reader','none of them accepts fewer types','no method fits','there is no method','has no method')
try:
    P=subprocess.Popen([A[1],'start',F],stdout=open(F+'/out','w'),stderr=open(F+'/err','w'),env=dict(os.environ,GIULIA_SEED='0',GIULIA_ORDER_SEED=os.environ.get('CASE_ORDER','0')))
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    for k,p in enumerate(programs):
        if not FROM<=k<TO: continue
        values=[sorted({s[c] for s in p['results']}) for c in range(len(p['results'][0]))]
        # Each call has a test for each of its results in all states, so exactly one of them must pass.
        tests=''.join(f'\nfunction test_{c+1}_{i}()::Bool\n    return call_{c+1}() == {json.dumps(v)}\nend\n' for c,vs in enumerate(values) for i,v in enumerate(vs))
        text=lambda state: p['head']+'\n'+p['calls']+tests+'\n'+'\n'.join(p['methods'][m-1] for m in state)
        b=f'p{k}'; ask('branch',b,'main'); cur='1'; errors={}
        for step,(edit,m) in enumerate(zip(p['edits'],p['numbers'])):
            y=ask('set',b,'--from',cur,'m.gl','--all',text=p['methods'][m-1]) if edit=='add' else ask('set',b,'--from',cur,'m.gl','--whole','--all',text=text(p['states'][step]))
            if 'program' not in y:
                report('EDIT REFUSED: '+short(strip(str((y.get('errors') or [{'message':y.get('error')}])[0]['message']))),k,step,0); break
            cur=str(y['program'])
            for e in y.get('errors',[]): errors[strip(e.get('slot',''))]=strip(e['message'])
            z=ask('test',b,'--all'); z=z.get('tests',z)
            if 'passed' not in z: report('NO TESTS: '+str(z)[:150],k,step,0); break
            row={}
            for q in z.get('problems',[]): row[strip(q['test'])]=(q.get('outcome'),strip(str(q.get('reason',''))))
            for q in z.get('blocked',[]): row[strip(q['test'])]=('blocked',errors.get(strip(q['error_in']),'?'+strip(q['error_in'])))
            for c,vs in enumerate(values):
                want=p['results'][step][c]; at=[row.get(f'test_{c+1}_{i}()') for i in range(len(vs))]; i=vs.index(want)
                if at[i] is None and all(x is not None and x[0]=='failed' for j,x in enumerate(at) if j!=i): C['right']+=1; continue
                x=at[i] if at[i] else ('two tests pass',str(at))
                kind='none' if want=='none' else 'other' if want=='other' else 'a method'
                if x[0]=='failed':
                    got=[v for j,v in enumerate(vs) if at[j] is None]
                    if not got and 'Union{' in want: C['no value of Julia, but the text has a union, whose members can have another order']+=1; continue
                    report(f'ANOTHER VALUE: Julia {kind}, Giulia '+(('none' if got[0]=='none' else 'other' if got[0]=='other' else 'a method') if got else 'a value of no state'),k,step,c+1,f'{want} | {got}')
                elif x[0]=='blocked' and want=='none' and (any(r in x[1] for r in REFUSED) or re.match(r'there is no \S*\(',x[1])): C['refused, and Julia has no method']+=1
                elif x[0]=='blocked' and want=='other' and 'has no field other' in x[1]: C['refused, and Julia has no field']+=1
                else: report(f'{x[0]}, Julia {kind}: '+short(x[1]),k,step,c+1,want+' | '+x[1][:300])
finally:
    if P: P.kill(); P.wait()
    shutil.rmtree(F,ignore_errors=True)
for w,n in C.most_common(): print(n,'|',w,'|',[(k,s,c) for k,s,c,_ in G[w][:4]])
if V:
    for w in G:
        for k,s,c,more in G[w][:3]: print('---',w[:100],k,s,c,more[:400])
