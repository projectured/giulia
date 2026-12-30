# show.py <programs> <program> <step> <call>: one call of gen.jl with the methods of its state
import json,re,sys
p=[json.loads(l) for l in open(sys.argv[1])][int(sys.argv[2])]; step=int(sys.argv[3]); c=int(sys.argv[4])
t=p['calls']; a=t.index(f'function call_{c}('); print(t[a:t.index('    catch',a)]); print('\n'.join(p['methods'][m-1] for m in p['states'][step])); print('edits',list(zip(p['edits'],p['numbers']))[:step+1]); print('Julia',[s[c-1] for s in p['results']])
