# short.py <programs> <new> <main>: the calls where the two servers differ or the answer is another one than in Julia, in short kinds
import json,sys,collections,re
t=open(sys.argv[1]).read(); START,rest=t.split('%%START\n'); programs=[x.split('%%EXPECT\n') for x in rest.split('%%END\n') if x.strip()]
def load(p): return {json.loads(l)[0]:json.loads(l)[1:] for l in open(p)}
A,B=load(sys.argv[2]),load(sys.argv[3]); C=collections.Counter(); shown=collections.Counter(); LIM=int(sys.argv[4]) if len(sys.argv)>4 else 2
def kind(answers,k,i,want):
    r=answers[k]
    if r[0]=='REFUSED': return 'edit refused'
    x=r[0].get('test_%s()'%i)
    if x is None: return 'right'
    o,m=x
    if o=='failed': return 'another method' if want not in('none','ambiguous') else 'no error'
    if 'accepts fewer' in m or 'fewer types' in m or 'ambiguous' in m: return 'refused, no winner'
    if 'there is no pick' in m or 'no method fits' in m: return 'no method'
    if 'the selection of' in m: return 'refused, selection not in the language'
    if 'not in the language' in m: return 'refused, not in the language'
    return o+': '+re.sub(r'pick[^ ]*','pick',re.sub(r'\d+','N',m))[:60]
for k,(text,expected) in enumerate(programs):
    if k not in A or k not in B: continue
    for l in expected.strip().split('\n'):
        i,want,call=l.split(' ',2); w=want if want in('none','ambiguous','throws') else 'winner'; a,b=kind(A,k,i,want),kind(B,k,i,want)
        key=(w,'new: '+a,'main: '+b); C[key]+=1
        good={'winner':'right','none':'no method','ambiguous':'refused, no winner','throws':'x'}[w]
        if (a!=b or a in('another method','no error') or (a=='no method' and w=='winner')) and a!=good and shown[key]<LIM:
            shown[key]+=1; maker=re.search(r'make_(\d+)',call); m=maker and re.search(r'function make_%s\(\)::(.*)\n    return (.*)'%maker[1],text)
            print('--',key,'program',k,call,m and m[1],m and m[2],'Julia:',want,'| said:',str((A[k][0].get('test_%s()'%i) if A[k][0]!='REFUSED' else A[k][1]))[:400]); [print('     ',n+1,h) for n,h in enumerate(re.findall(r'function (pick\(.*)',text))]
print(); [print(n,*k,sep=' | ') for k,n in C.most_common()]
