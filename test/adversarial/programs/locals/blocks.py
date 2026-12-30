import itertools
blocks={'for':('for i in 1:2','end'),'while':('i = 0\n    while i < 2\n        i += 1','end'),'try':('try','catch\n        r = 100\n    end'),'catch':('try\n        error("a")\n    catch','end'),'finally':('try\n        r += 1\n    finally','end'),'let':('let k = 1','end'),'if':('if r == 0','end'),
 'for in a closure':('run = () -> begin\n        s = 0\n        for i in 1:2','    s += limit\n        end\n        return s\n    end\n    r += run()'),'let in for':('for i in 1:2\n        let k = 1','end\n    end')}
bodies={'one assignment':'local limit = 5\n        r += limit','a second assignment':'local limit = 5\n        limit = limit + 1\n        r += limit','+=':'local limit = 5\n        limit += 1\n        r += limit','without a value':'local limit\n        limit = 5\n        r += limit',
 'let head':'let limit = 5\n            limit += 1\n            r += limit\n        end','let body':'let\n            limit = 5\n            limit += 1\n            r += limit\n        end'}
things={'constant':('const limit = 7\n\n','limit'),'function':('function limit()::Int\n    return 7\nend\n\n','limit()')}
places={'after':('','    r += {}\n'),'before':('    r += {}\n',''),'none':('','')}
P=[]
for (b,(h,e)),(c,t),(d,(text,use)),(p,(x,y)) in itertools.product(blocks.items(),bodies.items(),things.items(),places.items()):
    if b=='for in a closure' and 'let' in c: continue
    P.append((f'{b} | {c} | {d} | {p}',text+f'function work()::Int\n    r = 0\n{x.format(use)}    {h}\n        {t}\n    {e}\n{y.format(use)}    return r\nend\n'))
import sys,json,subprocess
if sys.argv[1]=='julia':
    for n,(t,s) in enumerate(P): print(f'try include_string(Main, {json.dumps(f"module N{n}"+chr(10)+s+"end")}); println("{n} ", Base.invokelatest(getglobal(Main,:N{n}).work)) catch e; println("{n} ERROR ", typeof(e)) end')
else:
    J=dict(l.rstrip().split(' ',1) for l in open('small.julia'))
    if sys.argv[1]=='write':
        print('%%\n'.join(s+(f'\nfunction test_a()::Bool\n    return work() == {J[str(n)]}\nend\n' if 'ERROR' not in J[str(n)] else '') for n,(t,s) in enumerate(P)),end='')
    else:
        import re,collections; C=collections.defaultdict(list)
        for l in open(sys.argv[2]):
            m=re.match(r'(\d+) (.*)',l)
            if not m: continue
            n=m[1]; g='passed' if '"passed": 1' in m[2] else (re.search(r'"message": "([^"]*)',m[2]) or [0,m[2][:80]])[1]
            w='Julia '+('runs' if 'ERROR' not in J[n] else J[n]); C[w,g].append(P[int(n)][0])
        for k,v in C.items():
            print(len(v),k)
            if k[1]!='passed': [print('     ',x) for x in v[:60]]
