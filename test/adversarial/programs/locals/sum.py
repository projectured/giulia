import sys,collections
C=collections.Counter(); E=collections.defaultdict(list)
for l in sys.stdin:
    if ' | ' not in l: print(l.rstrip()[:200]); continue
    n,rest=l.rstrip('\n').split(' | ',1); w,e=rest.rsplit(' | ',1); C[w]+=int(n); E[w]+=eval(e)
for w,n in C.most_common(): print(n,w,E[w][:5])
