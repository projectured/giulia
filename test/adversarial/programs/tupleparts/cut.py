# cut.py <server> <programs> <program>...: the smallest set of pieces of a program for which the edit gives a fault in the server
import json,os,re,subprocess,sys,tempfile,time,shutil
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-'); P=None
programs=[json.loads(l) for l in open(sys.argv[2])] if not sys.argv[2].endswith('.gl') else []; n=0
def ask(*w,text=None):
    k=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    r=subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**k)
    try: return json.loads(r.stdout)
    except Exception: return {'error':'raw '+r.stdout[:300]+r.stderr[:200]}
def message(pieces):
    global n; n+=1; b=f'c{n}'; ask('branch',b,'main'); y=ask('set',b,'--from','1','m.gl','--whole','--all',text='\n'.join(pieces))
    return str((y.get('errors') or [{'message':y.get('error')}])[0]['message']) if 'program' not in y else ''
try:
    P=subprocess.Popen([sys.argv[1],'start',F],stdout=open(F+'/out','w'),stderr=open(F+'/err','w'),env=dict(os.environ,GIULIA_SEED='0',GIULIA_ORDER_SEED='0'))
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    for k in (map(int,sys.argv[3:]) if programs else [0]):
        p=programs[k] if programs else None; text=p['head']+'\n'+p['calls']+'\n'+'\n'.join(p['methods'][m-1] for m in p['start']) if p else open(sys.argv[2]).read()
        pieces=[x+'\n' for x in re.split(r'\n\n+(?=\S)',re.sub(r'\nend\n(?=\S)','\nend\n\n',text)) if x.strip()]
        print('=====',k,message(pieces)[:200],len(pieces)); fault=lambda q: 'fault in the server' in message(q)
        if not fault(pieces): continue
        again=True
        while again:
            again=False
            for i in range(len(pieces)-1,-1,-1):
                q=pieces[:i]+pieces[i+1:]
                if fault(q): pieces=q; again=True
        print('\n'.join(pieces)); print('-----',message(pieces)[:300])
finally:
    if P: P.kill(); P.wait()
    shutil.rmtree(F,ignore_errors=True)
