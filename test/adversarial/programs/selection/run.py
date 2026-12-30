# run.py <server> <programs> <answers>: what each call gives in Giulia
import json,os,re,subprocess,sys,tempfile,time,shutil
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-'); P=None
strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s)
t=open(sys.argv[2]).read(); START,rest=t.split('%%START\n'); programs=[x.split('%%EXPECT\n') for x in rest.split('%%END\n') if x.strip()]
FROM,TO=(int(sys.argv[4]),int(sys.argv[5])) if len(sys.argv)>5 else (0,10**9)
out=open(sys.argv[3],'w')
def ask(*w,text=None):
    k=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    r=subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**k)
    try: return json.loads(r.stdout)
    except Exception: return {'error':'raw '+r.stdout[:300]+r.stderr[:200]}
try:
    P=subprocess.Popen([sys.argv[1],'start',F],stdout=open(F+'/out','w'),stderr=open(F+'/err','w'),env=dict(os.environ,GIULIA_SEED='0',GIULIA_ORDER_SEED=os.environ.get('CASE_ORDER','0')))
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    first=ask('set','main','--from','1','start.gl','--all',text=START); n=first['program']
    for k,(text,expected) in enumerate(programs):
        if not FROM<=k<TO: continue
        b='p%d'%k; ask('branch',b,'main'); y=ask('set',b,'--from',str(n),'program.gl','--all',text=text); row={}
        if 'error' in y: out.write(json.dumps([k,'REFUSED',strip(y['error'])])+'\n'); continue
        errors={}
        for e in y.get('errors',[]): errors.setdefault(strip(e.get('slot','')),strip(e['message']))
        a=y.get('tests') or {}
        for p in a.get('problems',[]): row[p['test']]=(p.get('outcome'),strip(str(p.get('reason',''))))
        for p in a.get('blocked',[]): row[p['test']]=('blocked',strip(errors.get(p['test'],p['error_in']+': '+errors.get(strip(p['error_in']),''))))
        out.write(json.dumps([k,row,a.get('passed'),[v for s,v in errors.items() if not s.startswith('test_')]])+'\n')
        ask('branch','--delete',b) if 0 else None
finally:
    if P: P.kill(); P.wait()
    shutil.rmtree(F)
