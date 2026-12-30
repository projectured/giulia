# lib.py <server> <library> <file.gl>: the tests of a file with the library, and an executable with the same tests
import json,os,re,shutil,subprocess,sys,tempfile,time
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-'); strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s)
def raw(*w,text=None):
    kw=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    r=subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**kw); return r.stdout.rstrip('\n') or r.stderr
def ask(*w,text=None):
    a=raw(*w,text=text)
    try: return json.loads(a)
    except Exception: return {'error':a[:600]}
S=None
try:
    S=subprocess.Popen([sys.argv[1],'start',F],stdout=open(F+'/out','w'),stderr=subprocess.STDOUT,env=dict(os.environ,GIULIA_SEED='0'))
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    y=ask('load',sys.argv[2],'main'); n=y.get('program'); print('load',{k:v for k,v in y.items() if k!='skipped'},len(y.get('skipped',[])),str(y.get('skipped',[])[-1:])[:900],flush=True)
    text=open(sys.argv[3]).read(); names=re.findall(r'^function (test_\w+)\(\)',text,re.M)
    text+='\nfunction print_all()\n'+''.join(f'    println("{t} ", {t}())\n' for t in names)+'end\n'
    ask('branch','p','main'); y=ask('set','p','--from',str(n),'main.gl','--all',text=text)
    for e in y.get('errors',[]): print('ERROR',strip(str(e.get('slot'))),'|',strip(e['message'])[:400])
    if 'program' not in y: print(str(y)[:800])
    z=ask('test','p'); print('tests',strip(json.dumps({k:v for k,v in z.items() if k not in('used',)},ensure_ascii=False))[:6000],flush=True)
    b=raw('build','p','print_all()','all'); print('build',b[:400],flush=True)
    if os.path.exists(F+'/all'):
        r=subprocess.run([F+'/all'],capture_output=True,text=True); print(r.returncode,'\n'.join(l for l in r.stdout.split('\n') if not l.endswith(' true')),r.stderr[:500],r.stdout.count(' true'),'true')
finally:
    if S: S.kill(); S.wait()
    shutil.rmtree(F,ignore_errors=True)
