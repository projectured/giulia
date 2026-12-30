# closures.py <server> <folder of the library>: closures that an instance keeps, beside new closures of the same place in the text, before and after an update. It prints each question whose answer changes.
import json,os,shutil,subprocess,sys,tempfile,time
F=tempfile.mkdtemp(prefix='giulia-adversarial-light-')
def raw(*w,text=None):
    kw=dict(input=text) if text is not None else dict(stdin=subprocess.DEVNULL)
    return subprocess.run([F+'/giulia',*w],capture_output=True,text=True,cwd=F,**kw).stdout.rstrip('\n')
def ask(*w,text=None):
    a=raw(*w,text=text)
    try: return json.loads(a)
    except Exception: return {'error':a[:300]}
PROGRAM='''abstract type Item end

struct Box <: Item
    size::Int
end

struct Held{F}
    test::F
end

function scale()::Int
    return 1
end

function make(x)
    return y -> y + x + scale()
end

function make_other(value::T) where {T}
    return other -> other + 1
end

function make_type(value::T) where {T}
    return () -> T
end

function hold(limit::Int)
    return Held(v -> v < limit)
end

function make_box(box::Box)
    return () -> box.size
end

function make_let(x::Int)
    f = let limit = x + 1
        v -> v > limit ? v : limit
    end
    return f
end

function make_generator(x::Int)
    return (v + x for v in [1, 2, 3])
end

function make_item(item::Item)
    return () -> item
end
'''
KEEP=['a = make(3)','b = make_other("s")','c = hold(4)','t = make_type(1)','box = make_box(Box(2))','l = make_let(5)','g = make_generator(2)','i = make_item(Box(3))','d = Dict{Any,Int}(a => 1, b => 2, c => 3, l => 4)','ta = typeof(a)','tc = typeof(c)','list = Any[make(3), make_other(1)]']
ASK={'a === make(3)':'true','make(3) === a':'true','a == make(3)':'true','objectid(a) == objectid(make(3))':'true','hash(a) == hash(make(3))':'true','a === make(4)':'false','a === make(3.0)':'false','b === make_other(1)':'true','b === make_other("s")':'true',
 'c === hold(4)':'true','c === hold(5)':'false','c.test === hold(4).test':'true','t === make_type(2)':'true','t === make_type("s")':'false','box === make_box(Box(2))':'true','l === make_let(5)':'true','l === make_let(6)':'false','i === make_item(Box(3))':'true',
 'get(d, make(3), 0)':'1','get(d, make_other(2.0), 0)':'2','get(d, hold(4), 0)':'3','get(d, make_let(5), 0)':'4','ta === typeof(make(3))':'true','tc === typeof(hold(4))':'true','typeof(b) === typeof(make_other(7))':'true','list[1] === a':'true','list[2] === b':'true',
 'a(1) == make(3)(1)':'true','findfirst(x -> x === make_other(:a), list)':'2','sum(g) == sum(make_generator(2))':'true','isequal(c, hold(4))':'true','in(make(3), list)':'true'}
EDITS=[('nothing',[]),('another function that the closure calls',[('set','function scale()::Int\n    return 2\nend\n')]),('a comment in the method',[('set','function make(x)\n    # a comment\n    return y -> y + x + scale()\nend\n')]),
 ('another statement in the method',[('set','function make(x)\n    println("make")\n    return y -> y + x + scale()\nend\n')]),('a new name of the method',[('rename','make','build'),('rename','build','make')]),('a new name of a variable',[('set','function make_other(thing::T) where {T}\n    return other -> other + 1\nend\n')]),
 ('a new method beside it',[('set','function make(x::Symbol)\n    return y -> y\nend\n')]),('a type above the type',[('set','abstract type Thing end\n\nabstract type Item <: Thing end\n')]),('a deleted function that comes back',[('delete','scale'),('set','function scale()::Int\n    return 3\nend\n')]),
 ('a struct with another name and back',[('rename','Held','Kept'),('rename','Kept','Held')]),('a new method of ==',[('set','function Base.:(==)(a::Box, b::Box)\n    return a.size == b.size\nend\n')]),('a deleted method that comes back',[('delete','make_other(Any)'),('set','function make_other(value::T) where {T}\n    return other -> other + 1\nend\n')])]
S=None
try:
    S=subprocess.Popen([sys.argv[1],'start',F],stdout=open(F+'/out','w'),stderr=subprocess.STDOUT,env=dict(os.environ,GIULIA_SEED='0'))
    for i in range(300):
        if 'The server is ready' in open(F+'/out').read(): break
        time.sleep(0.1)
    n=ask('load',sys.argv[2],'main')['program'] if len(sys.argv)>2 else 1      # the folder of the library
    y=ask('set','main','--from',str(n),'main.gl',text=PROGRAM); print('set',str(y.get('errors',y))[:600]); right=wrong=0
    for n,(title,edits) in enumerate(EDITS):
        b=f'b{n}'; ask('branch',b,'main'); y=ask('start',b,b)
        if 'error' in y: print('start',y)
        for k in KEEP:
            y=ask('evaluate',b,k)
            if 'error' in y or y.get('outcome','passed') not in('passed','ran'): print('KEEP',title,k,str(y)[:300])
        def check(when):
            global right,wrong
            for q,want in ASK.items():
                y=ask('evaluate',b,q); got=str(y.get('value'))
                if got==want: right+=1
                else: wrong+=1; print('OTHER ANSWER',when,title,'|',q,'|',want,'|',got if got!='None' else str(y)[:260])
        if n==0: check('before')
        now=ask('compare',b,b)['program']
        for e in edits:
            y=ask(e[0],b,'--from',str(now),*([] if e[0]=='set' else e[1:]),text=e[1] if e[0]=='set' else None)
            if 'program' in y: now=y['program']
            else: print('EDIT',title,str(y)[:300])
        y=ask('update',b)
        if ('error' in y or 'old_values' in y or y.get('update')=='refused') and n: print('UPDATE',title,str(y)[:500])
        if n: check('after')
        ask('stop',b)
    print(right,'right',wrong,'other')
finally:
    if S: S.kill(); S.wait()
    subprocess.run(['true']); shutil.rmtree(F,ignore_errors=True)
