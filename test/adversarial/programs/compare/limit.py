# limit.py <server> <seed> <count> [<answers>]: comparisons of two branches whose answer has about as many characters as an answer can have. The answer must have the lines when they fit, and the names when not,
# and each form must say the same change for each thing. The file <answers> gets each answer, so that `cmp` compares two servers.
import json,os,random,re,shutil,subprocess,sys,tempfile,time,collections
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-'); LIMIT=10000; r=random.Random(int(sys.argv[2])); C=collections.Counter()
ANSWERS=open(sys.argv[4],'w') if len(sys.argv)>4 else None; WIDE=random.Random(int(sys.argv[2])+1).random()<.5      # WIDE: comments and texts with letters of more than one byte
def raw(*w,text=None):
    kw=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    a=subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**kw).stdout.rstrip('\n')
    if ANSWERS and w[0]=='compare': ANSWERS.write(' '.join(w)[:200]+'\n'+a+'\n')
    return a
def ask(*w,text=None):
    a=raw(*w,text=text)
    try: return json.loads(a)
    except Exception: print('NO ANSWER',w,a[:300]); return {'error':a[:300]}
# An edit of the last program of a branch.
NOW={}
def edit(what,b,*w,text=None):
    if b not in NOW: NOW[b]=ask('compare',b,b)['program']
    y=ask(what,b,'--from',str(NOW[b]),*w,text=text)
    if 'program' in y: NOW[b]=y['program']
    else: C[f'{what}: '+str(y)[:150]]+=1
    return y
# A thing and its other version, by the kind of the change. `later`, `Later` and `LATER` have no definition in the first program.
def thing(kind,n):
    a=r.choice('abcdefgh')+str(n); w=r.choice(['größe','名前','𝑥','é','😀']) if WIDE else 'c'
    if kind=='bound call': return a,f'function {a}()\n    return later()\nend\n',None
    if kind=='bound type': return a,f'function {a}(x::Later)\n    return 1\nend\n',None
    if kind=='bound constant': return a,f'function {a}()\n    return LATER + {n}\nend\n',None
    if kind=='bound in a comment': return a,f'# {a} calls later {w}\nfunction {a}()\n    return later() + LATER\nend\n',None
    if kind=='number': return a,f'function {a}()\n    return 1\nend\n',f'function {a}()\n    return 2\nend\n'
    if kind=='comment': return a,f'function {a}()\n    return {n}\nend\n',f'# {w}\nfunction {a}()\n    return {n}\nend\n'
    if kind=='local': return a,f'function {a}()\n    x = 1\n    return x\nend\n',f'function {a}()\n    y = 1\n    return y\nend\n'
    if kind=='local with the name of a thing': return a,f'function {a}(later::Int)\n    return later\nend\n',None
    if kind=='number and bound': return a,f'function {a}()\n    return later() + 1\nend\n',f'function {a}()\n    return later() + 2\nend\n'
    if kind=='escape': return a,f'function {a}()\n    return "{w}"\nend\n',f'function {a}()\n    return "\\n\\"{n}"\nend\n'
    if kind=='signs': return a,f'function {a}()\n    return "a\\t\\\\"\nend\n',f'function {a}()\n    return "\\\\\\"\\t{w}"\nend\n'
    if kind=='struct': return a.upper(),f'struct {a.upper()}\n    x::Int\nend\n',f'struct {a.upper()}\n    y::Int\nend\n'
    if kind=='added': return a,None,f'function {a}()\n    return 1\nend\n'
    if kind in('removed','renamed'): return a,f'function {a}()\n    return 1\nend\n',None
KINDS=['bound call','bound type','bound constant','bound in a comment','number','comment','local','local with the name of a thing','number and bound','escape','signs','struct','added','removed','renamed']
LATER='function later()::Int\n    return 5\nend\n\nstruct Later\n    size::Int\nend\n\nconst LATER = 7\n'
P=None
try:
    P=subprocess.Popen([sys.argv[1],'start',F],stdout=open(F+'/out','w'),stderr=subprocess.STDOUT,env=dict(os.environ,GIULIA_SEED='0'))
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    for case in range(int(sys.argv[3])):
        kinds=[r.choice(KINDS)] if r.random()<.4 else r.sample(KINDS,r.randint(2,5)); a,b=f'a{case}',f'b{case}'; ask('branch',a,'main')
        things=[(k,*thing(k,n)) for n in range(300) for k in [r.choice(kinds)]]
        # The number of things that gives about the size of a full answer: from the answer about 40 of them.
        def make(things,a,b):
            edit('set',a,'m.gl','--whole',text='\n'.join(t[2] for t in things if t[2]) or 'const Z = 1\n'); ask('branch',b,a)
            edit('set',b,'m.gl','--whole',text=LATER+'\n'+'\n'.join(t[3] or t[2] for t in things if t[0]!='removed'))
            for t in [t for t in things if t[0]=='renamed'][:12]: edit('rename',b,t[1],'z'+t[1])
        make(things[:40],a,b); size=len(json.dumps(ask('compare',a,b,'--all')['changes'],ensure_ascii=False)); most=min(299,max(5,int(LIMIT/(size/40))+3))
        for step in range(2):
            c,d=f'c{case}_{step}',f'd{case}_{step}'; ask('branch',c,'main'); make(things[:most],c,d)
            # A text in one more definition moves the size to each side of the limit.
            for extra in ([None] if step==0 else [-3,-2,-1,0,1,2]):
                if extra is not None:
                    base=len(json.dumps(ask('compare',c,d,'--all')['changes'],ensure_ascii=False)); now=re.search(r'function pad\(\)\n    return "(x*)"',raw('show',d,'pad') or ''); k=len(now[1]) if now else 0
                    if not now: edit('set',d,'m.gl',text='function pad()\n    return "x"\nend\n'); base=len(json.dumps(ask('compare',c,d,'--all')['changes'],ensure_ascii=False)); k=1
                    if k+LIMIT+extra-base<0: C['too large']+=1; continue
                    edit('set',d,'m.gl',text=f'function pad()\n    return "{"x"*(k+LIMIT+extra-base)}"\nend\n')
                whole=raw('compare',c,d,'--all'); full=json.loads(whole)['changes']; m=re.search(r'"changes": (\[.*\])\}$',whole); size=len(m[1]) if m else -1
                now_all=set(map(str,full)); short=ask('compare',c,d); names=ask('compare',c,d,'--names','--all'); counts=ask('compare',c,d,'--counts','--all')
                if step==1: C[f'size {size-LIMIT:+d}']+=1
                want='changes' if size<=LIMIT else 'groups'
                if want not in short: C['WRONG FORM']+=1; print('WRONG FORM',sys.argv[2],case,kinds,size,str(short)[:200])
                elif want=='changes' and short['changes']!=full: C['OTHER LINES']+=1; print('OTHER LINES',case,kinds,size)
                else: C['right form']+=1
                by=collections.Counter(e['change'] for e in full); got=collections.Counter()
                for g in names['groups']:
                    for key,v in g.items():
                        if isinstance(v,list): got[key]+=len(v)
                if +by!=+got: C['OTHER NAMES']+=1; print('OTHER NAMES',case,kinds,dict(by),dict(got))
                got=collections.Counter()
                for g in counts['groups']:
                    for key,v in g.items():
                        if isinstance(v,int): got[key]+=v
                if +by!=+got: C['OTHER COUNTS']+=1; print('OTHER COUNTS',case,kinds,dict(by),dict(got))
                # A part: the changes in a group, or those that a function reaches.
                called=[e for e in things[:most] if e[0] in('bound call','number','local','number and bound','escape','signs')][::2]
                if step==1 and extra==-3 and called:
                    use='function use_some()\n'+''.join(f'    x{i} = {e[1]}()\n' for i,e in enumerate(called))+'    return x0\nend\n'
                    for x in (c,d): NOW.pop(x,None); edit('set',x,'use.gl',text=use)
                if step==1:
                    now_all=set(map(str,ask('compare',c,d,'--all')['changes'])); some_names=[e[1] for e in things[:most:3] if e[0] not in('removed','renamed','added')][:60]
                    for part in (['--in','m.gl'],['--in','use.gl'],['--reached-by','use_some'] if called else ['--in','m.gl'],some_names or ['--in','m.gl']):
                        w=raw('compare',c,d,*part,'--all'); m=re.search(r'"changes": (\[.*\])\}$',w)
                        if not m: C['part: '+w[:100]]+=1; continue
                        some=json.loads(w)['changes']; short=ask('compare',c,d,*part); names=ask('compare',c,d,*part,'--names','--all')
                        if ('changes' if len(m[1])<=LIMIT else 'groups') not in short or 'changes' in short and short['changes']!=some: C['WRONG PART']+=1; print('WRONG PART',sys.argv[2],part[:2],len(m[1]),str(short)[:200])
                        else: C['right part, '+part[0][:12] if part[0][0]=='-' else 'right part, names']+=1
                        if any(e not in now_all for e in map(str,some)): C['PART NOT IN ALL']+=1; print('PART NOT IN ALL',part[:2])
                        if part[0]=='--reached-by':
                            got={e['slot'].split('(')[0] for e in some}; want={e[1] for e in called if any(z['slot'].split('(')[0]==e[1] for z in full)}
                            if want-got: C['REACHED LOST']+=1; print('REACHED LOST',sys.argv[2],sorted(want-got)[:5])
                        by=sum(len(v) for g in names.get('groups',[]) for v in g.values() if isinstance(v,list))
                        if by!=len(some): C['PART NAMES']+=1; print('PART NAMES',sys.argv[2],part[:2],by,len(some))
                if step==0: most=max(3,min(299,int(most*(LIMIT-900)/max(size,1))))
finally:
    if P: P.kill(); P.wait()
    shutil.rmtree(F)
for k,v in C.most_common(): print(v,k)
