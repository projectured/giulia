# try.py <server file> <file.gl>...: the results of all tests of each file, with the complete messages
import json,os,re,subprocess,sys,tempfile,time,shutil
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-'); P=None; strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s)
def ask(*w,text=None):
    k=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    r=subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**k)
    try: return json.loads(r.stdout)
    except Exception: return {'error':'raw '+r.stdout[:600]+r.stderr[:300]}
try:
    P=subprocess.Popen([sys.argv[1],'start',F],stdout=open(F+'/out','w'),stderr=open(F+'/err','w'),env=dict(os.environ,GIULIA_SEED='0',GIULIA_ORDER_SEED='0'))
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    for n,f in enumerate(sys.argv[2:]):
        b=f't{n}'; ask('branch',b,'main'); cur='1'
        # a line with ==== starts an edit that adds definitions
        for part in re.split(r'^====.*\n',open(f).read(),flags=re.M):
            y=ask('set',b,'--from',cur,'m.gl','--all',*(['--whole'] if cur=='1' else []),text=part)
            print('==',os.path.basename(f),y.get('error') or strip(json.dumps([(e.get('slot'),e['message']) for e in y.get('errors',[])],ensure_ascii=False)))
            if 'program' not in y: continue
            cur=str(y['program'])
            z=ask('test',b,'--all'); print(strip(json.dumps(z,ensure_ascii=False))[:3000])
finally:
    if P: P.kill(); P.wait()
    shutil.rmtree(F,ignore_errors=True)
