import json,re,collections
def load(p): return {json.loads(l)[0]:json.loads(l)[1:] for l in open(p)}
def kind(r,i,want):
    if r[0]=='REFUSED': return 'refused'
    x=r[0].get('test_%s()'%i)
    if x is None: return 'right'
    if x[0]=='failed': return 'wrong'
    if 'there is no pick' in x[1] or 'no method fits' in x[1]: return 'no method'
    return 'refused' if x[1] and not x[1].endswith(': ') else 'EMPTY'
total=collections.Counter()
for name in ('big','focus','pairs','t320','t320b'):
    t=open(name+'.txt').read(); START,rest=t.split('%%START\n'); programs=[x.split('%%EXPECT\n') for x in rest.split('%%END\n') if x.strip()]
    A,B=load(name+'-new'),load(name+'-main'); C=collections.Counter(); calls=0; forms=collections.Counter()
    for k,(text,expected) in enumerate(programs):
        if k not in A or k not in B: continue
        for l in expected.strip().split('\n'):
            i,want,call=l.split(' ',2); calls+=1; w=want if want in('none','ambiguous') else 'winner'
            a,b=kind(A[k],i,want),kind(B[k],i,want)
            if a!=b or a in('wrong','EMPTY'):
                C[w,b,a]+=1
                if name=='t320b' and b=='right' and a=='refused':
                    m=re.search(r'make_(\d+)',call); s=re.search(r'function make_%s\(\)::([^{\n]*)'%m[1],text); forms[s[1] if s else call]+=1
    print(name,'calls',calls,'| Julia, main -> new:',*[f'{n} {k[0]}: {k[1]} -> {k[2]};' for k,n in C.most_common()],dict(forms))
