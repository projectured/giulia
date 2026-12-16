# Shows that a function with a constant text and with a table of jumps still gives a block of bytes
# that holds no address. LLVM puts the constants into sections of their own, and the code reaches
# them by the distance. The probe puts code and constants into one block and writes each distance
# into it, so the block is correct at each place. Run: julia --startup-file=no probe/code-block.jl
using Libdl
const L = first(filter(contains("libLLVM"), Libdl.dllist()))
const P = Ptr{Cvoid}
sym(f) = dlsym(dlopen(L), f)
for f in (:LLVMInitializeX86TargetInfo, :LLVMInitializeX86Target, :LLVMInitializeX86TargetMC, :LLVMInitializeX86AsmPrinter)
    ccall(sym(f), Cvoid, ())
end
triple = ccall(sym(:LLVMGetDefaultTargetTriple), Cstring, ())
target = Ref{P}(C_NULL); msg = Ref{Cstring}(C_NULL)
ccall(sym(:LLVMGetTargetFromTriple), Cint, (Cstring, Ptr{P}, Ptr{Cstring}), triple, target, msg) == 0 || error(unsafe_string(msg[]))
machine = ccall(sym(:LLVMCreateTargetMachine), P, (P, Cstring, Cstring, Cstring, Cint, Cint, Cint), target[], triple, "x86-64-v3", "", 2, 2, 3)
function compile(ir)
    c = ccall(sym(:LLVMContextCreate), P, ())
    b = ccall(sym(:LLVMCreateMemoryBufferWithMemoryRangeCopy), P, (Ptr{UInt8}, Csize_t, Cstring), ir, sizeof(ir), "ir")
    m = Ref{P}(C_NULL); e = Ref{Cstring}(C_NULL)
    ccall(sym(:LLVMParseIRInContext), Cint, (P, P, Ptr{P}, Ptr{Cstring}), c, b, m, e) == 0 || error(unsafe_string(e[]))
    o = ccall(sym(:LLVMCreatePassBuilderOptions), P, ())
    r = ccall(sym(:LLVMRunPasses), P, (P, Cstring, P, P), m[], "default<O2>", machine, o); r == C_NULL || error("passes")
    out = Ref{P}(C_NULL)
    ccall(sym(:LLVMTargetMachineEmitToMemoryBuffer), Cint, (P, P, Cint, Ptr{Cstring}, Ptr{P}), machine, m[], 1, e, out) == 0 || error(unsafe_string(e[]))
    n = ccall(sym(:LLVMGetBufferSize), Csize_t, (P,), out[]); p = ccall(sym(:LLVMGetBufferStart), Ptr{UInt8}, (P,), out[])
    bytes = copy(unsafe_wrap(Array, p, n))
    ccall(sym(:LLVMDisposeModule), Cvoid, (P,), m[]); ccall(sym(:LLVMContextDispose), Cvoid, (P,), c)
    bytes
end

rd(T, b, at) = reinterpret(T, b[at+1:at+sizeof(T)])[1]
function block(b)  # code and constants of an ELF64 object in one block, and the number of distances
    shoff = Int(rd(UInt64, b, 0x28)); n = Int(rd(UInt16, b, 0x3c)); names = Int(rd(UInt16, b, 0x3e)); h(i) = shoff + 64i
    str = Int(rd(UInt64, b, h(names) + 0x18)); text(at) = String(b[at+1:findnext(==(0x00), b, at+1)-1])
    name(i) = text(str + Int(rd(UInt32, b, h(i)))); from(i) = Int(rd(UInt64, b, h(i)+0x18)); len(i) = Int(rd(UInt64, b, h(i)+0x20))
    out = UInt8[]; place = Dict{Int,Int}()
    for pass in (".text", ".rodata"), i in 0:n-1
        (startswith(name(i), pass) && len(i) > 0) || continue
        while length(out) % 64 != 0; push!(out, 0xcc); end
        place[i] = length(out); append!(out, b[from(i)+1:from(i)+len(i)])
    end
    symbols = from(only(i for i in 0:n-1 if name(i) == ".symtab")); count = 0
    for i in 0:n-1
        startswith(name(i), ".rela") || continue
        target = Int(rd(UInt32, b, h(i)+0x2c)); haskey(place, target) || continue
        for r in from(i):24:from(i)+len(i)-1
            info = rd(UInt64, b, r+8); kind = info & 0xffffffff; symbol = symbols + 24Int(info >> 32)
            section = Int(rd(UInt16, b, symbol+6)); value = Int(rd(UInt64, b, symbol+8))
            (kind in (2, 4) && haskey(place, section)) || error("the code holds an address: kind $kind, section $section")
            at = place[target] + Int(rd(UInt64, b, r)); d = Int32(place[section] + value + rd(Int64, b, r+16) - at)
            out[at+1:at+4] = reinterpret(UInt8, [d]); count += 1
        end
    end
    out, count, [name(i) for i in sort!(collect(keys(place)))]
end
const IR = """
@text = private unnamed_addr constant [5 x i8] c"hello"
define i64 @f(ptr %table, i64 %kind, i64 %i) nounwind {
  switch i64 %kind, label %other [ i64 0, label %a  i64 1, label %b  i64 2, label %c  i64 3, label %d  i64 4, label %e ]
a:
  %p = getelementptr i8, ptr @text, i64 %i
  %v = load i8, ptr %p
  %w = zext i8 %v to i64
  ret i64 %w
b:
  %s = mul i64 %i, %i
  ret i64 %s
c:
  %t = load i64, ptr %table
  ret i64 %t
d:
  %u = sub i64 1000, %i
  ret i64 %u
e:
  store i64 %i, ptr %table
  ret i64 7
other:
  ret i64 -1
}
"""
code, count, sections = block(compile(IR))
println(length(code), " bytes of code and constants from ", sections, ", distances written: ", count)
fd = tempname(); write(fd, [code; fill(0xcc, 8192 - length(code) - 4096); code; fill(0xcc, 4096 - length(code))])
io = open(fd); base = ccall(:mmap, P, (P, Csize_t, Cint, Cint, Cint, Int64), C_NULL, 8192, 1 | 4, 1, Base.fd(io), 0)
table = [99]
call(at, kind, i) = ccall(at, Int64, (Ptr{Int64}, Int64, Int64), table, kind, i)
for at in (base, base + 4096); println([call(at, 0, 1), call(at, 1, 9), call(at, 2, 0), call(at, 3, 1), call(at, 9, 0)], " expected ", [Int('e'), 81, 99, 999, -1]); end
rm(fd)
