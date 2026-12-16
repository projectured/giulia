# Shows that the chain of the plan works with the LLVM library that Julia loads, and with no other
# package: LLVM makes the machine code of a function, the bytes go into a file, a process maps the
# file as shared code, a function finds another one through the program table, and a change of one
# entry of the table updates the program between two calls. The marks before the table show which
# functions ran. Run: julia --startup-file=no probe/code-chain.jl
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
function text_section(b)  # the .text section of an ELF64 object
    shoff = Int(rd(UInt64, b, 0x28)); n = Int(rd(UInt16, b, 0x3c)); names = Int(rd(UInt16, b, 0x3e))
    h(i) = shoff + 64i; str = Int(rd(UInt64, b, h(names) + 0x18))
    for i in 0:n-1
        at = str + Int(rd(UInt32, b, h(i))); name = String(b[at+1:findnext(==(0x00), b, at+1)-1])
        startswith(name, ".rela.text") && error("the code holds an address")
        name == ".text" && return b[rd(UInt64, b, h(i)+0x18)+1 : rd(UInt64, b, h(i)+0x18)+rd(UInt64, b, h(i)+0x20)]
    end
end
wrap(n) = """
define i64 @wrap(ptr %table, i64 %p) nounwind {
  %mark = getelementptr i8, ptr %table, i64 -1
  store i8 1, ptr %mark
  %far = icmp slt i64 %p, $n
  %r = select i1 %far, i64 %p, i64 0
  ret i64 %r
}
"""
const ADVANCE = """
%State = type { i64, i64 }
define %State @advance(ptr %table, %State %s) nounwind {
  %mark = getelementptr i8, ptr %table, i64 -2
  store i8 1, ptr %mark
  %position = extractvalue %State %s, 0
  %speed = extractvalue %State %s, 1
  %sum = add i64 %position, %speed
  %wrap = load ptr, ptr %table
  %w = call i64 %wrap(ptr %table, i64 %sum)
  %r0 = insertvalue %State poison, i64 %w, 0
  %r1 = insertvalue %State %r0, i64 %speed, 1
  ret %State %r1
}
"""
const ENTRY = """
%State = type { i64, i64 }
define void @advance_entry(ptr %table, ptr %result, ptr %arguments) nounwind {
  %s = load %State, ptr %arguments
  %slot = getelementptr ptr, ptr %table, i64 1
  %f = load ptr, ptr %slot
  %r = call %State %f(ptr %table, %State %s)
  store %State %r, ptr %result
  ret void
}
"""
codes = [text_section(compile(wrap(100))), text_section(compile(ADVANCE)), text_section(compile(ENTRY)), text_section(compile(wrap(50)))]
println("bytes of code: wrap, advance, entry, wrap at 50: ", length.(codes))
file = tempname(); offsets = cumsum([0; [64cld(length(c), 64) for c in codes]])
open(file, "w") do io; for (c, o) in zip(codes, offsets); seek(io, o); write(io, c); end; truncate(io, 4096); end
fd = open(file); base = ccall(:mmap, P, (P, Csize_t, Cint, Cint, Cint, Int64), C_NULL, 4096, 1 | 4, 1, Base.fd(fd), 0)  # read + execute, shared
memory = zeros(UInt64, 8); table = pointer(memory, 5)      # marks before the table, code after it
unsafe_store!(Ptr{P}(table), base + offsets[1], 1); unsafe_store!(Ptr{P}(table), base + offsets[2], 2)
state = Int64[55, 2]
GC.@preserve memory state begin
    for i in 1:2; ccall(base + offsets[3], Cvoid, (P, Ptr{Int64}, Ptr{Int64}), table, state, state); println("state ", state); end
    unsafe_store!(Ptr{P}(table), base + offsets[4], 1)     # the update: one entry of the table
    ccall(base + offsets[3], Cvoid, (P, Ptr{Int64}, Ptr{Int64}), table, state, state); println("state after the update ", state)
    println("marks of slot 0 and slot 1: ", unsafe_load(Ptr{UInt8}(table) - 1), " ", unsafe_load(Ptr{UInt8}(table) - 2))
end
t = [(@elapsed compile(wrap(i))) for i in 1:500]; println("compile of wrap, 500 times: median ", round(1000sort(t)[250], digits=2), " ms, largest ", round(1000maximum(t), digits=2), " ms")
t = [(@elapsed compile(ADVANCE)) for i in 1:500]; println("compile of advance, 500 times: median ", round(1000sort(t)[250], digits=2), " ms")
rm(file)
