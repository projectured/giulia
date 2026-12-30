import sys
p,c=sys.argv[1:3]
J=dict(l.rstrip('\n').split(' ',1) for l in open(p) if l[0]=='M'); bad=n=0
for l in open(c):
    if l[0]!='M': continue
    a,b=l.rstrip('\n').split(' ',1); k=a.split('_')[0]; n+=1
    if b!=J[k+'_0']: bad+=1; print('SHOWN TEXT IS ANOTHER PROGRAM',a,J[k+'_0'],'->',b[:160])
print(n,'shown texts',bad,'bad')
