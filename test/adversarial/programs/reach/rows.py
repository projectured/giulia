# rows.py <server> <cases file>: the rows of `missing` and the number `with_used` of each merge
import os,sys
src=open(os.path.dirname(os.path.abspath(__file__))+'/drive.py').read()
head=src[:src.index("    ns={}; exec(open(sys.argv[2])")]; tail=src[src.index("finally:"):]
body='''
    ns={}; exec(open(sys.argv[2]).read(),ns)
    for k,(title,base,edits,expect) in enumerate(ns['CASES']):
        a,b='a%d'%k,'b%d'%k; ask('branch',a,'main')
        if ask('set',a,'--from',number(a),'program.gl','--all',text=ns['START']+base)[0]: continue
        ask('branch',b,'main'); x=ask('merge',a,b,'--only','test_a','--all')[1]; m=[strip(y['definition']) for y in x.get('missing',[])]
        y=ask('merge',a,b,'--only','test_a','--with-used','--all')[1]; new=[strip(z['slot']) for z in y.get('changes',[]) if z['slot']!='program.gl']
        flag='' if x.get('with_used')==len(set(new)-{'test_a()'}) and y.get('with_used')==0 and y.get('missing')==[] and len(m)==len(set(m)) else 'LOOK '
        c0,z=ask('test',a,'--all'); print('  source',title,'errors',strip(str(ask('show',a,'--errors')[1]))[:200],results(a),z.get('passed')); print(flag+title,'| missing',m,'with_used',x.get('with_used'),'| came',new,'| after',y.get('with_used'),y.get('missing'),strip(str(y.get('errors',y.get('error'))))[:160])
'''
exec(compile(head+body+tail,'rows','exec'))
