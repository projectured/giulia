# groups.py <server>: comparisons with many groups, so that also the names or the counts do not fit. What the answer shows and its `left_out` must be all changes, for each form and each part.
import json,os,re,shutil,subprocess,sys,tempfile,time
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-')
def raw(*w,text=None):
    kw=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    return subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**kw).stdout.rstrip('\n')
def ask(*w,text=None): return json.loads(raw(*w,text=text))
P=subprocess.Popen([sys.argv[1],'start',F],stdout=open(F+'/out','w'),stderr=subprocess.STDOUT,env=dict(os.environ,GIULIA_SEED='0'))
count=lambda g:sum(len(v) if isinstance(v,list) else v for k,v in g.items() if k!='group')
try:
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    bad=good=0
    for groups,each in ((10,30),(60,5),(150,2),(190,1),(230,1),(240,1),(250,1),(260,1),(400,1),(400,3)):
        a,b=f'a{groups}_{each}',f'b{groups}_{each}'; ask('branch',a,'main')
        text=lambda n:'\n'.join(f'# group part{g}.gl\n\n'+'\n'.join(f'function f{g}_{k}()\n    return {n if (g+k)%7 or n==1 else 1}\nend\n' for k in range(each)) for g in range(groups))
        y=ask('set',a,'--from','1','--whole',text=text(1)); ask('branch',b,a); ask('set',b,'--from',str(y['program']),'--whole',text=text(2)+f'\n# group use.gl\n\nfunction use_all()\n'+''.join(f'    x{g} = f{g}_0()\n' for g in range(0,groups,2))+'    return x0\nend\n')
        for part in ([],['--reached-by','use_all'],['--in',*[f'part{g}.gl' for g in range(0,groups,3)]]):
            full=ask('compare',a,b,*part,'--all')['changes']; N=len(full); shown=[]
            for form in ([],['--names'],['--counts'],['--names','--all'],['--counts','--all']):
                x=ask('compare',a,b,*part,*form); out=x.get('left_out',0); kind='changes' if 'changes' in x else 'groups'; size=len(json.dumps(x[kind],ensure_ascii=False))
                if kind=='changes': have=len(x[kind]); ok=out==0 and have==N
                else:
                    have=sum(map(count,x[kind])); all_groups=len(ask('compare',a,b,*part,*(form or ['--counts']),*([] if '--all' in form else ['--all']))['groups'])
                    ok=(out==0 and have==N) or (out>0 and (len(x[kind])+out==all_groups or have+out==N))
                    if '--all' in form and out: ok=False
                good+=ok; bad+=not ok; shown.append(f"{' '.join(form) or 'none'}: {kind} {'names' if kind=='groups' and any(isinstance(v,list) for g in x[kind] for v in g.values()) else ''} shows {have} of {N}, left_out {out}, {size} characters{'' if ok else '  WRONG'}")
            print(groups,'groups',each,'each',part[:1],'|',' | '.join(shown))
    print('right',good,'wrong',bad)
finally: P.kill(); P.wait(); shutil.rmtree(F,ignore_errors=True)
