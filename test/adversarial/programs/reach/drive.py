# drive.py <server> <cases file> [--library]: for each case two branches; when the edit moves a result of a test, --reached-by of the test must name the edited things
import glob,json,os,re,subprocess,sys,tempfile,time,shutil
S=os.path.dirname(os.path.abspath(__file__)); T=S+'/../../../..'; os.environ['REACH_FOLDER']=S
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-')
env=dict(os.environ,GIULIA_SEED='0',GIULIA_ORDER_SEED='0')
P=subprocess.Popen([sys.argv[1],'start',F],stdout=open(F+'/out','w'),stderr=open(F+'/err','w'),env=env)
strip=lambda s: re.sub('[₀₁₂₃₄₅₆₇₈₉]+','',s)
def ask(*words,text=None):
    k=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    r=subprocess.run([F+'/giulia',*words],capture_output=True,text=True,cwd=F,**k)
    try: return r.returncode,json.loads(r.stdout)
    except Exception: return r.returncode,{'raw':r.stdout[:600]+r.stderr[:200]}
def number(b):
    r=subprocess.run([F+'/giulia','show',b],capture_output=True,text=True,cwd=F,stdin=subprocess.DEVNULL).stdout
    return re.match(r'# program (\d+)',r).group(1)
def results(b):
    c,a=ask('test',b,'--all')
    if 'passed' not in a: return {'?':json.dumps(a)[:300]}
    d={}
    for p in a['problems']: d[p['test']]=strip(p.get('outcome','')+' '+str(p.get('reason','')))
    for p in a['blocked']: d[p['test']]='blocked by '+strip(p['error_in'])
    return d
def forms(a,b,*w):
    _,n=ask('compare',a,b,*w,'--names','--all'); _,c=ask('compare',a,b,*w,'--counts','--all'); _,l=ask('compare',a,b,*w,'--all'); return n,c,l
def check_forms(n,c,l):
    bad=[]
    if 'groups' not in n or 'groups' not in c or 'changes' not in l: return ['no forms: %s %s %s'%(str(n)[:200],str(c)[:200],str(l)[:200])]
    names=sorted((k,x) for g in n['groups'] for k,v in g.items() if k!='group' for x in v)
    lines=sorted((x['change'],x.get('slot') or x.get('group')) for x in l['changes'])
    if names!=lines: bad.append('NAMES AND LINES: only names %s only lines %s'%([x for x in names if x not in lines],[x for x in lines if x not in names]))
    cn=[(g['group'],{k:len(v) for k,v in g.items() if k!='group'}) for g in n['groups']]; cc=[(g['group'],{k:v for k,v in g.items() if k!='group'}) for g in c['groups']]
    if cn!=cc: bad.append('COUNTS %s NAMES %s'%(cc,cn))
    return bad
try:
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    start='main'
    if '--library' in sys.argv:
        lib='\n\n'.join(strip(open(f).read()) for f in sorted(glob.glob(T+'/library/library/*.gl')))
        c,a=ask('set','main','--from','1','library.gl',text=lib); assert c==0,str(a)[:500]
    ns={}; exec(open(sys.argv[2]).read(),ns)
    missed=0; still=0
    for k,(title,base,edits,expect) in enumerate(ns['CASES']):
        a,b='a%d'%k,'b%d'%k
        ask('branch',a,'main'); c,x=ask('set',a,'--from',number(a),'program.gl','--all',text=ns.get('START','')+base)
        if c: print('##',title,'BASE REFUSED',str(x)[:400]); continue
        ask('branch',b,a)
        for e in edits:
            w,text=(e[0],e[1]) if isinstance(e,tuple) else ('set',e)
            words=w.split(' ')
            group=['program.gl'] if words==['set'] else []
            c,x=ask(words[0],b,'--from',number(b),*words[1:],*group,'--all',text=text)
            if c: print('##',title,'EDIT REFUSED',w,str(x)[:400])
        ra,rb=results(a),results(b)
        moved=[t for t in sorted(set(ra)|set(rb)) if ra.get(t)!=rb.get(t)]
        bad=check_forms(*forms(a,b))
        if not moved: still+=1; print('##',title,'NOT MOVED',ra,rb,[e.get('message') for e in x.get('errors',[])][:4])
        for t in moved:
            n,cc,l=forms(a,b,'--reached-by',t); bad+=check_forms(n,cc,l)
            got=[strip(x) for g in n.get('groups',[]) for kk,v in g.items() if kk!='group' for x in v]
            lost=[e for e in expect if e not in got]
            if lost: missed+=1
            print('MISSED' if lost else 'ok    ',title,'|',t,':',ra.get(t,'passed'),'->',rb.get(t,'passed'),'|',got,('LOST %s'%lost) if lost else '')
        no=[e[1:] for e in expect if e.startswith('!')]
        if no:
            still-=1; n,_,_=forms(a,b,'--reached-by','test_a'); got=[strip(x) for g in n.get('groups',[]) for kk,v in g.items() if kk!='group' for x in v]
            print('TOO MUCH' if set(no)&set(got) else 'ok     ',title,got,ra)
        if 'use' in base and k<3 or title.startswith('NOT: another struct, b'):
            n,_,_=forms(a,b,'--reached-by','use'); print('   by use:',title,[strip(x) for g in n.get('groups',[]) for kk,v in g.items() if kk!='group' for x in v] or str(n)[:200])
        for x in bad: print('   FORMS',x)
    print('cases',len(ns['CASES']),'missed',missed,'not moved',still)
finally:
    P.kill(); P.wait(); shutil.rmtree(F)
