# A thin layer over the LLVM library, which `Library.jl` finds.

struct LlvmException <: Exception
    message::String
end

Base.showerror(io::IO, exception::LlvmException) = print(io, "LlvmException: ", exception.message)

const TARGET_TRIPLE = "x86_64-unknown-linux-gnu"
const OPTIMIZATION_LEVEL, RELOCATION_PIC, CODE_MODEL_SMALL, OBJECT_FILE = 2, 2, 3, 1

function take_llvm_message!(message::Cstring)
    text = unsafe_string(message)
    @ccall libllvm.LLVMDisposeMessage(message::Cstring)::Cvoid
    return text
end

const get_llvm_version = OncePerProcess{VersionNumber}(() -> read_llvm_version(Libdl.dlopen(libllvm)))

"""
The kind of the processor: its name, and its features as LLVM writes them, such as `+avx2,-avx512f`. The list depends on the version of LLVM.
"""
const get_processor = OncePerProcess{Tuple{String,String}}() do
    name = take_llvm_message!(@ccall libllvm.LLVMGetHostCPUName()::Cstring)
    features = take_llvm_message!(@ccall libllvm.LLVMGetHostCPUFeatures()::Cstring)
    return name, features
end

const get_target = OncePerProcess{Ptr{Cvoid}}() do
    @ccall libllvm.LLVMInitializeX86TargetInfo()::Cvoid
    @ccall libllvm.LLVMInitializeX86Target()::Cvoid
    @ccall libllvm.LLVMInitializeX86TargetMC()::Cvoid
    @ccall libllvm.LLVMInitializeX86AsmPrinter()::Cvoid
    target, message = Ref{Ptr{Cvoid}}(C_NULL), Ref{Cstring}(C_NULL)
    status = @ccall libllvm.LLVMGetTargetFromTriple(TARGET_TRIPLE::Cstring, target::Ptr{Ptr{Cvoid}}, message::Ptr{Cstring})::Cint
    status == 0 || throw(LlvmException(take_llvm_message!(message[])))
    return target[]
end

# Each processor of the kind x86-64 runs code for this one.
const GENERAL_PROCESSOR = "x86-64", ""

"""
Call a function with the LLVM object that makes machine code for a processor, which is the one of this machine when nothing else is said. One
task at a time can use the object.
"""
function with_target_machine(action::Function, (name, features)::Tuple{String,String} = get_processor())
    machine = @ccall libllvm.LLVMCreateTargetMachine(get_target()::Ptr{Cvoid}, TARGET_TRIPLE::Cstring, name::Cstring, features::Cstring,
                                                     OPTIMIZATION_LEVEL::Cint, RELOCATION_PIC::Cint, CODE_MODEL_SMALL::Cint)::Ptr{Cvoid}
    try
        return action(machine)
    finally
        @ccall libllvm.LLVMDisposeTargetMachine(machine::Ptr{Cvoid})::Cvoid
    end
end

"The size and the place of each value in memory, for this processor."
const get_data_layout = OncePerProcess{Ptr{Cvoid}}() do
    with_target_machine(machine -> @ccall libllvm.LLVMCreateTargetDataLayout(machine::Ptr{Cvoid})::Ptr{Cvoid})
end

"""
Compile an LLVM text to an object file, and return the bytes of the file. `machine` comes from `with_target_machine`.
"""
function compile_llvm_text(text::String, machine::Ptr{Cvoid})
    context = @ccall libllvm.LLVMContextCreate()::Ptr{Cvoid}
    options = @ccall libllvm.LLVMCreatePassBuilderOptions()::Ptr{Cvoid}
    try
        llvm_module = parse_llvm_text(context, text)
        # Other threads can collect their memory during the two long calls.
        failure = @ccall gc_safe = true libllvm.LLVMRunPasses(llvm_module::Ptr{Cvoid}, "verify,default<O2>"::Cstring, machine::Ptr{Cvoid}, options::Ptr{Cvoid})::Ptr{Cvoid}
        failure == C_NULL || throw(LlvmException(unsafe_string(@ccall libllvm.LLVMGetErrorMessage(failure::Ptr{Cvoid})::Cstring)))
        buffer, message = Ref{Ptr{Cvoid}}(C_NULL), Ref{Cstring}(C_NULL)
        status = @ccall gc_safe = true libllvm.LLVMTargetMachineEmitToMemoryBuffer(machine::Ptr{Cvoid}, llvm_module::Ptr{Cvoid}, OBJECT_FILE::Cint,
                                                                                   message::Ptr{Cstring}, buffer::Ptr{Ptr{Cvoid}})::Cint
        status == 0 || throw(LlvmException(take_llvm_message!(message[])))
        start = @ccall libllvm.LLVMGetBufferStart(buffer[]::Ptr{Cvoid})::Ptr{UInt8}
        size = @ccall libllvm.LLVMGetBufferSize(buffer[]::Ptr{Cvoid})::Csize_t
        object = copy(unsafe_wrap(Array, start, size))
        @ccall libllvm.LLVMDisposeMemoryBuffer(buffer[]::Ptr{Cvoid})::Cvoid
        return object
    finally
        @ccall libllvm.LLVMDisposePassBuilderOptions(options::Ptr{Cvoid})::Cvoid
        @ccall libllvm.LLVMContextDispose(context::Ptr{Cvoid})::Cvoid       # it also frees the module
    end
end

function parse_llvm_text(context::Ptr{Cvoid}, text::String)
    # The parser takes the buffer and frees it.
    buffer = @ccall libllvm.LLVMCreateMemoryBufferWithMemoryRangeCopy(text::Ptr{UInt8}, sizeof(text)::Csize_t, "text"::Cstring)::Ptr{Cvoid}
    llvm_module, message = Ref{Ptr{Cvoid}}(C_NULL), Ref{Cstring}(C_NULL)
    status = @ccall libllvm.LLVMParseIRInContext(context::Ptr{Cvoid}, buffer::Ptr{Cvoid}, llvm_module::Ptr{Ptr{Cvoid}}, message::Ptr{Cstring})::Cint
    status == 0 || throw(LlvmException(take_llvm_message!(message[])))
    # Without these two, the optimizer uses another layout of memory than the code generator.
    @ccall libllvm.LLVMSetTarget(llvm_module[]::Ptr{Cvoid}, TARGET_TRIPLE::Cstring)::Cvoid
    @ccall libllvm.LLVMSetModuleDataLayout(llvm_module[]::Ptr{Cvoid}, get_data_layout()::Ptr{Cvoid})::Cvoid
    return llvm_module[]
end
