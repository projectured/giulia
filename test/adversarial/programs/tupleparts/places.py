# places.py <server> <file> [-v]: the functions of places.jl, 40 in each program. A function with an error is blocked and counts as refused.
import collections,json,os,re,shutil,subprocess,sys,tempfile,time
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-'); P=None; strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s); C=collections.Counter(); G=collections.defaultdict(list)
def ask(*w,text=None):
    k=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    r=subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**k)
    try: return json.loads(r.stdout)
    except Exception: return {'error':'raw '+r.stdout[:300]+r.stderr[:200]}
L=[json.loads(l) for l in open(sys.argv[2])]; HEAD=L.pop(0)['head']; n=0
def run(part):
    global n; n+=1; b=f'p{n}'; ask('branch',b,'main')
    text=HEAD+''.join(x['text']+f'function test_{x["k"]}()\n    return ask_{x["k"]}() == {json.dumps(x["result"])}\nend\n' for x in part)
    y=ask('set',b,'--from','1','m.gl','--whole',text=text)
    if 'program' not in y:
        m=strip(str((y.get('errors') or [{'message':y.get('error')}])[0]['message']))
        if len(part)==1: C['refused text: '+m[:90]]+=1; G['refused text: '+m[:90]].append(part[0]); return
        h=len(part)//2; run(part[:h]); run(part[h:]); return
    e={strip(x.get('slot') or ''):strip(x['message']) for x in y.get('errors',[])}; z=ask('test',b,'--all'); z=z.get('tests',z)
    if 'passed' not in z or z.get('error'): C['NO TESTS '+str(z)[:200]]+=1; G['NO TESTS '+str(z)[:200]]+=part; return
    C['right']+=z['passed']; K={x['k']:x for x in part}
    for q in z.get('blocked',[]):
        x=K[int(re.search(r'\d+',q['test'])[0])]; w='refused, Julia '+('an error' if x['result']=='error' else 'a value')+': '+re.sub(r'(needs|gives|is|for) \S+|\S*\{.*\}|(ask|make|take|Row|Pen)_?\d+','…',e.get(strip(q['error_in']),'?'))[:90]; x['message']=e.get(strip(q['error_in'])); C[w]+=1; G[w].append(x)
    for q in z.get('problems',[]):
        x=K[int(re.search(r'\d+',q['test'])[0])]; w='OTHER: '+str(q.get('outcome'))+' '+strip(str(q.get('reason','')))[:110]; C[w]+=1; G[w].append(x)
try:
    P=subprocess.Popen([sys.argv[1],'start',F],stdout=open(F+'/out','w'),stderr=open(F+'/err','w'),env=dict(os.environ,GIULIA_SEED='0'))
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    for i in range(0,len(L),40): run(L[i:i+40])
finally:
    if P: P.kill(); P.wait()
    shutil.rmtree(F,ignore_errors=True)
for w,m in C.most_common(): print(m,'|',w)
for w in G:
    if '-v' in sys.argv and (w[:5]=='OTHER' or w[:2]=='NO' or 'fault' in w or 'Julia a value' in w or w[:12]=='refused text'):
        for x in G[w][:2]: print('---',w[:120],'| Julia:',x['result']); print(x.get('message')); print(x['text'])
