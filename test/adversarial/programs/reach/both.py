# both.py <server> <cases file> <file for the answers> [<folder of the library>]: each answer of `set`, `compare --reached-by` and `merge --with-used`, for a comparison of two servers, and what is wrong with them
import json,os,re,subprocess,sys,tempfile,time,shutil
os.environ['REACH_FOLDER']=os.path.dirname(os.path.abspath(__file__))
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-')
seed=os.environ.get('CASE_SEED','0'); env=dict(os.environ,GIULIA_SEED=seed,GIULIA_ORDER_SEED=seed)
P=None; strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s)
def ask(*words,text=None):
    k=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    r=subprocess.run([F+'/store/giulia',*words],capture_output=True,text=True,cwd=F+'/store',**k)
    try: return r.returncode,json.loads(r.stdout)
    except Exception: return r.returncode,{'raw':r.stdout[:600]+r.stderr[:200]}
def number(b): return re.match(r'# program (\d+)',subprocess.run([F+'/store/giulia','show',b],capture_output=True,text=True,cwd=F+'/store',stdin=subprocess.DEVNULL).stdout).group(1)
def result(b):
    a=ask('test',b,'--all')[1]
    if 'passed' not in a: return str(a)[:300]
    return 'passed' if a['passed']==1 and not a['problems'] else strip(str([(p.get('outcome'),p.get('reason')) for p in a['problems']]+[('blocked',p['error_in']) for p in a['blocked']]))
out=open(sys.argv[3],'w')
def keep(k,what,answer): out.write(json.dumps([k,what,answer],sort_keys=True,ensure_ascii=False)+'\n')
try:
    os.mkdir(F+'/store'); P=subprocess.Popen([sys.argv[1],'start',F+'/store'],stdout=open(F+'/out','w'),stderr=open(F+'/err','w'),env=env)
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    start='main'
    if len(sys.argv)>4:
        G=F+'/r'; os.mkdir(G); shutil.copytree(sys.argv[4],G+'/library'); e=dict(os.environ,GIT_AUTHOR_NAME='agent',GIT_AUTHOR_EMAIL='agent',GIT_COMMITTER_NAME='agent',GIT_COMMITTER_EMAIL='agent',GIT_CONFIG_GLOBAL='/dev/null',GIT_CONFIG_SYSTEM='/dev/null',GIT_AUTHOR_DATE='2026-01-01T00:00:00Z',GIT_COMMITTER_DATE='2026-01-01T00:00:00Z')
        for c in (['init','-q','-b','main'],['add','-A'],['commit','-q','-m','edit']): subprocess.run(['git','-C',G]+c,env=e,check=True)
        start='lib'; ask('branch','lib','main'); x=ask('load',G+'/library','lib')[1]; assert 'program' in x,str(x)[:300]
    ns={}; exec(open(sys.argv[2]).read(),ns); n=dict(cases=0,moved=0,missed=0,merges=0,different=0)
    for k,(title,base,edits,expect) in enumerate(ns['CASES']):
        a,b,m='a%d'%k,'b%d'%k,'m%d'%k; ask('branch',a,start); c,x=ask('set',a,'--from',number(a),'program.gl','--all',text=ns.get('START','')+base); keep(k,'set base',x); n['cases']+=1
        if c or x.get('errors'): print('BASE',title,strip(str(x.get('error') or [q['message'] for q in x['errors']]))[:260],flush=True)
        if c: continue
        ask('branch',b,a)
        for e in edits:
            w,text=(e[0].split(' '),e[1]) if isinstance(e,tuple) else (['set'],e)
            c,x=ask(w[0],b,'--from',number(b),*w[1:],*(['program.gl'] if w==['set'] else []),'--all',text=text); keep(k,'edit',x)
            if 'a fault in the server' in str(x): print('FAULT',title,strip(str(x))[:260],flush=True)
        ra,rb=result(a),result(b); y=ask('compare',a,b,'--reached-by','test_a','--names','--all')[1]; keep(k,'reached',y)
        if ra!=rb:
            n['moved']+=1; got=[strip(x) for g in y.get('groups',[]) for kk,v in g.items() if kk!='group' for x in v]; lost=[x for x in expect if x not in got and x[0]!='!']
            if lost: n['missed']+=1; print('MISSED',title,ra,'->',rb,'|',got or str(y)[:200],flush=True)
        else: print('NOT MOVED',title,ra,flush=True)
        ask('branch',m,start); x=ask('merge',a,m,'--only','test_a','--with-used','--all')[1]; keep(k,'merge',x); rm=result(m); n['merges']+=1
        if rm!=ra: n['different']+=1; print('DIFFERENT',title,ra,'->',rm,strip(str(x.get('errors',x.get('error'))))[:200],flush=True)
    print(os.path.basename(sys.argv[2]),n)
finally:
    if P: P.kill(); P.wait()
    shutil.rmtree(F)
