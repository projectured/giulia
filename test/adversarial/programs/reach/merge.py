# merge.py <server> <cases> [--shared]: merge --only test_a --with-used of each base into an empty branch must give the test the same result; with --shared, the target has the functions of SHARED
import json,os,re,subprocess,sys,tempfile,time,shutil
os.environ['REACH_FOLDER']=os.path.dirname(os.path.abspath(__file__))
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-')
P=subprocess.Popen([sys.argv[1],'start',F],stdout=open(F+'/out','w'),stderr=open(F+'/err','w'),env=dict(os.environ,GIULIA_SEED='0',GIULIA_ORDER_SEED='0'))
strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s)
def ask(*words,text=None):
    k=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    r=subprocess.run([F+'/giulia',*words],capture_output=True,text=True,cwd=F,**k)
    try: return r.returncode,json.loads(r.stdout)
    except Exception: return r.returncode,{'raw':r.stdout[:600]+r.stderr[:200]}
def result(b):
    c,a=ask('test',b,'--all')
    if 'passed' not in a: return str(a)[:300]
    return 'passed' if a['passed']==1 else strip(str([(p.get('outcome'),p.get('reason')) for p in a['problems']]+[('blocked',p['error_in']) for p in a['blocked']]))
try:
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    ns={}; exec(open(sys.argv[2]).read(),ns); bad=0; seen=0
    for k,(title,base,edits,expect) in enumerate(ns['CASES']):
        if title.startswith('add: '): continue
        a,b,m,n='a%d'%k,'b%d'%k,'main','1'
        if '--shared' in sys.argv:
            m='m%d'%k; ask('branch',m,'main'); c,x=ask('set',m,'--from','1','shared.gl','--all',text=ns['START']+ns['SHARED'][title]); base=base.replace(ns['SHARED'][title],'')
            if c: continue
            n=str(x['program'])
        ask('branch',a,m); c,x=ask('set',a,'--from',n,'program.gl','--all',text=('' if m!='main' else ns.get('START',''))+base)
        if c: continue
        ask('branch',b,m); c,x=ask('merge',a,b,'--only','test_a','--with-used','--all')
        ra,rb=result(a),result(b); seen+=1
        if ra!=rb:
            bad+=1; _,l=ask('list',b,'--all'); print('DIFFERENT',title,'|',ra,'->',rb,'| the merge said: errors',strip(str(x.get('errors',x.get('error')))),'| expected',expect)
    print('merges',seen,'different',bad)
finally:
    P.kill(); P.wait(); shutil.rmtree(F)
