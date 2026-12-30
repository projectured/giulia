# callers.py <server> <file for the answers> <folder of the library>: the callers in the answers of many edits, for a comparison of two servers. It changes and deletes functions of the library and gives them another result, and it does the same with own methods of 40 structs.
import json,os,re,sys
me=os.path.dirname(os.path.abspath(__file__)); src=open(me+'/both.py').read()
head=src[:src.index("    ns={}; exec(open(sys.argv[2])")]; tail=src[src.index("finally:"):]
sys.argv=[me+'/both.py',sys.argv[1],'none',sys.argv[2],sys.argv[3]]
body=r'''
    names='== show getproperty length iterate getindex setindex! hash isless convert print join sort filter push! get haskey map sum startswith isempty first last in collect write close'.split()
    texts={}
    for t in re.split(r'\n\n(?=\S)',subprocess.run([F+'/store/giulia','show','lib'],capture_output=True,text=True,cwd=F+'/store',stdin=subprocess.DEVNULL).stdout):
        t=re.sub(r'(?m)\A(#.*\n)+','',t.strip()+'\n'); q=re.match(r'function (?:Base\.)?(?:\:\()?([^\s({\u2080-\u2089)]+)',t)
        if q and q[1] in names and t.rstrip().endswith('\nend') and '\nend\n\n' not in t: texts.setdefault(q[1],[]).append(t)
    n=0; rows=0; big=0; bad=0
    def look(k,what,x):
        global rows,big,bad
        keep(k,what,x); cs=[c for c in x.get('changes',[]) if 'callers' in c]; rows+=len(cs); big=max([big]+[len(c['callers']) for c in cs]); bad+='error' in x or 'raw' in x
        if 'a fault' in str(x) or 'raw' in x: print('LOOK',k,what,strip(str(x))[:300],flush=True)
        return [c['slot'] for c in cs if c.get('change')!='added']
    print('names',{a:len(b) for a,b in texts.items()},flush=True)
    for name in names:
        for t in texts.get(name,[])[:2]:
            n+=1; b='l%d'%n; ask('branch',b,'lib'); lines=t.split('\n'); lines.insert(1,'    unused_number = 0')
            c,x=ask('set',b,'--from',number(b),'--all',text='\n'.join(lines)); slots=[strip(q['slot']) for q in x.get('changes',[]) if 'slot' in q and '(' in q['slot']]
            look(name,'change of the body',x)
            if not slots: continue
            # The function goes away; it gets a result of another type; it takes another type at its first place.
            ask('branch',b+'d','lib'); look(name,'delete '+slots[0],ask('delete',b+'d','--from',number(b+'d'),slots[0],'--all')[1])
            head,rest=t.split('\n',1); head=re.sub(r'\)::.*?(?= where |$)',')',head)
            ask('branch',b+'r','lib'); look(name,'result '+slots[0],ask('set',b+'r','--from',number(b+'r'),'--all',text=head+'\n    return Val(1)\nend\n')[1])
    print('library: edits',n,'rows with callers',rows,'longest list',big,'refused',bad,flush=True)
    rows=big=bad=0; COUNT=40; parts=[]
    for i in range(COUNT):
        parts.append(f"""struct Part{i}
    size::Int
end

function Base.getproperty(part::Part{i}, name::Symbol)
    if name === :double
        return 2 * getfield(part, :size)
    end
    return getfield(part, name)
end

function Base.:(==)(a::Part{i}, b::Part{i})::Bool
    return a.double == b.double
end

function Base.show(io::IO, part::Part{i})
    print(io, "part ", part.double)
end

function use{i}(part::Part{i})
    return part.double + part.size
end

function open{i}(part)
    return part.double
end

function same{i}(a::T, b::T) where {{T<:Part{i}}}
    return a == b
end

function text{i}(part::Part{i}; count::Int = part.size)
    return string(part, count)
end

function next{i}(part::Part{i}, other::Part{i} = Part{i}(part.size + 1))
    return part == other
end
""")
    parts.append("function test_a()::Bool\n    return same3(Part3(1), Part3(1)) && open4(Part5(2)) == 4 && !next7(Part7(1))\nend\n"); whole='\n'.join(parts)
    ask('branch','gen','main'); x=ask('set','gen','--from','1','program.gl','--all',text=whole)[1]; look('gen','first set',x); print('generated: errors',strip(str(x.get('errors',x.get('error'))))[:200],'tests',x.get('tests',{}).get('passed'),flush=True)
    def edit(what,*w,text=None):
        b='g'+str(abs(hash(what))%10**9); b='g'+re.sub(r'\W','',what); ask('branch',b,'gen'); look('gen',what,ask(w[0],b,'--from',number(b),*w[1:],'--all',text=text)[1])
    for i in (0,3,5,39):
        edit(f'prop{i}','set',text=f"function Base.getproperty(part::Part{i}, name::Symbol)\n    return getfield(part, name)\nend\n")
        edit(f'eq{i}','set',text=f"function Base.:(==)(a::Part{i}, b::Part{i})::Bool\n    return false\nend\n")
        edit(f'show{i}','set',text=f'function Base.show(io::IO, part::Part{i})\n    print(io, "other")\nend\n')
        edit(f'delprop{i}','delete',f'getproperty(Part{i}, Symbol)'); edit(f'deleq{i}','delete',f'==(Part{i}, Part{i})'); edit(f'delshow{i}','delete',f'show(IO, Part{i})'); edit(f'delstruct{i}','delete',f'Part{i}')
        edit(f'defaults{i}','set',text=f"function next{i}(part::Part{i}, other::Part{i})\n    return part == other\nend\n")
        edit(f'keyword{i}','set',text=f"function text{i}(part::Part{i}; total::Int = 1)\n    return string(part, total)\nend\n")
        edit(f'general{i}','set',text=f"function same{i}(a::T, b::S) where {{T, S}}\n    return a == b\nend\n")
    edit('newprop','set',text="struct Late\n    size::Int\nend\n\nfunction Base.getproperty(late::Late, name::Symbol)\n    return 1\nend\n")
    edit('openprop','set',text="function Base.getproperty(part::Union{Part1,Part2}, name::Symbol)\n    return 1\nend\n")
    edit('allprops','set','program.gl','--whole',text=whole.replace('2 * getfield','3 * getfield'))
    edit('alltypes','set','program.gl','--whole',text=whole.replace('return 2 * getfield(part, :size)','return "two"'))
    edit('noprops','set','program.gl','--whole',text=re.sub(r'(?s)function Base\.getproperty.*?\nend\n\n','',whole).replace('.double','.size'))
    print('generated: rows with callers',rows,'longest list',big,'refused',bad,flush=True)
'''
exec(compile(head+body+tail,'callers','exec'))
