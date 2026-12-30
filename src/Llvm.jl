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
    # LLVM follows the values of the variables for a debugger. Its older way ends at once in a function without variables, and the newer one does not.
    options = ["giulia", "-experimental-debug-variable-locations=false"]
    @ccall libllvm.LLVMParseCommandLineOptions(length(options)::Cint, options::Ptr{Cstring}, C_NULL::Ptr{Cvoid})::Cvoid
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
Compile an LLVM text to an object file, and return the bytes of the file. `machine` comes from `with_target_machine`. When the caller gives `chains`,
the object file describes the calls of the function, and `chains` gets the last part of the table of `server/CallTable.gl`. A function whose tables would
hold addresses is compiled a second time, without tables. Only the text decides this, so the same text always gives the same object file.
"""
function compile_llvm_text(text::String, machine::Ptr{Cvoid}, chains::Union{Vector{Int},Nothing} = nothing)
    object = compile_object(text, machine, chains)
    has_changed_section(object) || return object
    chains === nothing || empty!(chains)
    return compile_object(text, machine, chains; can_have_tables = false)
end

function compile_object(text::String, machine::Ptr{Cvoid}, chains::Union{Vector{Int},Nothing}; can_have_tables::Bool = true)
    context = @ccall libllvm.LLVMContextCreate()::Ptr{Cvoid}
    options = @ccall libllvm.LLVMCreatePassBuilderOptions()::Ptr{Cvoid}
    try
        llvm_module = parse_llvm_text(context, text)
        main_function = chains === nothing ? C_NULL : number_calls!(context, llvm_module)
        can_have_tables || forbid_tables!(context, llvm_module)
        # Other threads can collect their memory during the two long calls.
        failure = @ccall gc_safe = true libllvm.LLVMRunPasses(llvm_module::Ptr{Cvoid}, "verify,default<O2>"::Cstring, machine::Ptr{Cvoid}, options::Ptr{Cvoid})::Ptr{Cvoid}
        failure == C_NULL || throw(LlvmException(unsafe_string(@ccall libllvm.LLVMGetErrorMessage(failure::Ptr{Cvoid})::Cstring)))
        chains === nothing || number_chains!(chains, context, main_function)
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

"Compile an LLVM text. Return the block of its function as the code file of a store has it, with the table of its calls."
function compile_stored_block(text::String, machine::Ptr{Cvoid})
    chains = Int[]
    object = compile_llvm_text(text, machine, chains)
    return make_stored_block(object, chains)
end

function parse_llvm_text(context::Ptr{Cvoid}, text::String)
    whole = text * CompilerInJulia.LLVM_TEXT_END
    # The parser takes the buffer and frees it.
    buffer = @ccall libllvm.LLVMCreateMemoryBufferWithMemoryRangeCopy(whole::Ptr{UInt8}, sizeof(whole)::Csize_t, "text"::Cstring)::Ptr{Cvoid}
    llvm_module, message = Ref{Ptr{Cvoid}}(C_NULL), Ref{Cstring}(C_NULL)
    status = @ccall libllvm.LLVMParseIRInContext(context::Ptr{Cvoid}, buffer::Ptr{Cvoid}, llvm_module::Ptr{Ptr{Cvoid}}, message::Ptr{Cstring})::Cint
    status == 0 || throw(LlvmException(take_llvm_message!(message[])))
    # Without these two, the optimizer uses another layout of memory than the code generator.
    @ccall libllvm.LLVMSetTarget(llvm_module[]::Ptr{Cvoid}, TARGET_TRIPLE::Cstring)::Cvoid
    @ccall libllvm.LLVMSetModuleDataLayout(llvm_module[]::Ptr{Cvoid}, get_data_layout()::Ptr{Cvoid})::Cvoid
    return llvm_module[]
end

"""
Give each function of a module the attribute that forbids tables, also the small functions that LLVM copies into the first one.
"""
function forbid_tables!(context::Ptr{Cvoid}, llvm_module::Ptr{Cvoid})
    word, value = "no-jump-tables", "true"
    attribute = @ccall libllvm.LLVMCreateStringAttribute(context::Ptr{Cvoid}, word::Cstring, sizeof(word)::Cuint, value::Cstring, sizeof(value)::Cuint)::Ptr{Cvoid}
    current = @ccall libllvm.LLVMGetFirstFunction(llvm_module::Ptr{Cvoid})::Ptr{Cvoid}
    while current != C_NULL
        if @ccall(libllvm.LLVMGetFirstBasicBlock(current::Ptr{Cvoid})::Ptr{Cvoid}) != C_NULL
            @ccall libllvm.LLVMAddAttributeAtIndex(current::Ptr{Cvoid}, WHOLE_FUNCTION::Cuint, attribute::Ptr{Cvoid})::Cvoid
        end
        current = @ccall libllvm.LLVMGetNextFunction(current::Ptr{Cvoid})::Ptr{Cvoid}
    end
end

# ------------------------------------------------------------------------------------------------------------------------------ the calls of a function

# The place of the attributes of a function or of a call itself, and numbers of LLVM for the description of a function for a debugger.
const WHOLE_FUNCTION = typemax(Cuint)
const LANGUAGE_C, ONLY_LINES, NEEDED_FLAG, DEBUG_VERSION, FRAMES_AT_EACH_PLACE = 1, 3, 1, 3, 2
const EXPRESSION_WORD = "expressions"        # the attribute of a function whose calls have expressions, as `compiler/CodeText.gl` writes it
const TRACED_WORD = "traced"                 # the attribute of a function whose code needs no table of its calls

"""
Give each call its place among the calls of its function, before the optimizer copies the small functions and moves the calls. LLVM keeps the place as
the line of the call. The scope of the line is the function, and the line of the scope is the number of its slot, or 0 for a function whose calls have no
expressions. No two calls become one, because each call must keep its line. Return the function of the module that the others belong to, or `C_NULL`
when the module has only data or needs no table of its calls.
"""
function number_calls!(context::Ptr{Cvoid}, llvm_module::Ptr{Cvoid})
    main_function = current = @ccall libllvm.LLVMGetFirstFunction(llvm_module::Ptr{Cvoid})::Ptr{Cvoid}
    (main_function == C_NULL || has_word(main_function, TRACED_WORD)) && return C_NULL
    builder = @ccall libllvm.LLVMCreateDIBuilder(llvm_module::Ptr{Cvoid})::Ptr{Cvoid}
    file = @ccall libllvm.LLVMDIBuilderCreateFile(builder::Ptr{Cvoid}, "f"::Cstring, 1::Csize_t, ""::Cstring, 0::Csize_t)::Ptr{Cvoid}
    @ccall libllvm.LLVMDIBuilderCreateCompileUnit(builder::Ptr{Cvoid}, LANGUAGE_C::Cint, file::Ptr{Cvoid}, ""::Cstring, 0::Csize_t, 1::Cint, ""::Cstring, 0::Csize_t, 0::Cuint,
                                                  ""::Cstring, 0::Csize_t, ONLY_LINES::Cint, 0::Cuint, 0::Cint, 0::Cint, ""::Cstring, 0::Csize_t, ""::Cstring, 0::Csize_t)::Ptr{Cvoid}
    type = @ccall libllvm.LLVMDIBuilderCreateSubroutineType(builder::Ptr{Cvoid}, file::Ptr{Cvoid}, C_NULL::Ptr{Cvoid}, 0::Cuint, 0::Cint)::Ptr{Cvoid}
    number_type = @ccall libllvm.LLVMInt32TypeInContext(context::Ptr{Cvoid})::Ptr{Cvoid}
    version = @ccall libllvm.LLVMConstInt(number_type::Ptr{Cvoid}, DEBUG_VERSION::Culonglong, 0::Cint)::Ptr{Cvoid}
    @ccall libllvm.LLVMAddModuleFlag(llvm_module::Ptr{Cvoid}, NEEDED_FLAG::Cint, "Debug Info Version"::Cstring, 18::Csize_t,
                                     @ccall(libllvm.LLVMValueAsMetadata(version::Ptr{Cvoid})::Ptr{Cvoid})::Ptr{Cvoid})::Cvoid
    apart, frames = make_llvm_attribute(context, "nomerge", 0), make_llvm_attribute(context, "uwtable", FRAMES_AT_EACH_PLACE)
    while current != C_NULL
        if @ccall(libllvm.LLVMGetFirstBasicBlock(current::Ptr{Cvoid})::Ptr{Cvoid}) != C_NULL
            @ccall libllvm.LLVMAddAttributeAtIndex(current::Ptr{Cvoid}, WHOLE_FUNCTION::Cuint, frames::Ptr{Cvoid})::Cvoid
            scope, slot = C_NULL, find_expression_slot(current)
            if slot != 0 || current == main_function
                scope = @ccall libllvm.LLVMDIBuilderCreateFunction(builder::Ptr{Cvoid}, file::Ptr{Cvoid}, "f"::Cstring, 1::Csize_t, ""::Cstring, 0::Csize_t, file::Ptr{Cvoid}, slot::Cuint,
                                                                   type::Ptr{Cvoid}, 0::Cint, 1::Cint, 0::Cuint, 0::Cint, 1::Cint)::Ptr{Cvoid}
                @ccall libllvm.LLVMSetSubprogram(current::Ptr{Cvoid}, scope::Ptr{Cvoid})::Cvoid
            end
            count = 0
            foreach_instruction(current) do instruction
                @ccall(libllvm.LLVMIsACallInst(instruction::Ptr{Cvoid})::Ptr{Cvoid}) == C_NULL && return
                count += 1
                @ccall libllvm.LLVMAddCallSiteAttribute(instruction::Ptr{Cvoid}, WHOLE_FUNCTION::Cuint, apart::Ptr{Cvoid})::Cvoid
                scope == C_NULL || set_line!(context, instruction, count, scope)
            end
        end
        current = @ccall libllvm.LLVMGetNextFunction(current::Ptr{Cvoid})::Ptr{Cvoid}
    end
    @ccall libllvm.LLVMDIBuilderFinalize(builder::Ptr{Cvoid})::Cvoid
    @ccall libllvm.LLVMDisposeDIBuilder(builder::Ptr{Cvoid})::Cvoid
    return main_function
end

function make_llvm_attribute(context::Ptr{Cvoid}, name::String, value::Int)
    kind = @ccall libllvm.LLVMGetEnumAttributeKindForName(name::Cstring, sizeof(name)::Csize_t)::Cuint
    return @ccall libllvm.LLVMCreateEnumAttribute(context::Ptr{Cvoid}, kind::Cuint, value::Culonglong)::Ptr{Cvoid}
end

"Whether a function has a word among its attributes."
has_word(llvm_function::Ptr{Cvoid}, word) =
    @ccall(libllvm.LLVMGetStringAttributeAtIndex(llvm_function::Ptr{Cvoid}, WHOLE_FUNCTION::Cuint, word::Cstring, sizeof(word)::Cuint)::Ptr{Cvoid}) != C_NULL

"The number of the slot of a function whose calls have expressions, or 0. Its name is `f` and the number."
function find_expression_slot(llvm_function::Ptr{Cvoid})
    has_word(llvm_function, EXPRESSION_WORD) || return 0
    size = Ref{Csize_t}(0)
    name = @ccall libllvm.LLVMGetValueName2(llvm_function::Ptr{Cvoid}, size::Ptr{Csize_t})::Ptr{UInt8}
    return parse(Int, chopprefix(unsafe_string(name, size[]), "f"))
end

function foreach_instruction(action::Function, llvm_function::Ptr{Cvoid})
    block = @ccall libllvm.LLVMGetFirstBasicBlock(llvm_function::Ptr{Cvoid})::Ptr{Cvoid}
    while block != C_NULL
        instruction = @ccall libllvm.LLVMGetFirstInstruction(block::Ptr{Cvoid})::Ptr{Cvoid}
        while instruction != C_NULL
            action(instruction)
            instruction = @ccall libllvm.LLVMGetNextInstruction(instruction::Ptr{Cvoid})::Ptr{Cvoid}
        end
        block = @ccall libllvm.LLVMGetNextBasicBlock(block::Ptr{Cvoid})::Ptr{Cvoid}
    end
end

function set_line!(context::Ptr{Cvoid}, instruction::Ptr{Cvoid}, line::Int, scope::Ptr{Cvoid})
    place = @ccall libllvm.LLVMDIBuilderCreateDebugLocation(context::Ptr{Cvoid}, line::Cuint, 0::Cuint, scope::Ptr{Cvoid}, C_NULL::Ptr{Cvoid})::Ptr{Cvoid}
    @ccall libllvm.LLVMInstructionSetDebugLoc(instruction::Ptr{Cvoid}, place::Ptr{Cvoid})::Cvoid
end

"""
Give each call of the optimized functions a chain, as `server/CallTable.gl` describes it. The place of its first number in the list `chains` becomes the line
of the call.
"""
function number_chains!(chains::Vector{Int}, context::Ptr{Cvoid}, main_function::Ptr{Cvoid})
    current = main_function
    while current != C_NULL
        scope = @ccall libllvm.LLVMGetSubprogram(current::Ptr{Cvoid})::Ptr{Cvoid}
        foreach_instruction(current) do instruction
            place = @ccall libllvm.LLVMInstructionGetDebugLoc(instruction::Ptr{Cvoid})::Ptr{Cvoid}
            place == C_NULL && return
            if @ccall(libllvm.LLVMIsACallInst(instruction::Ptr{Cvoid})::Ptr{Cvoid}) == C_NULL
                @ccall libllvm.LLVMInstructionSetDebugLoc(instruction::Ptr{Cvoid}, C_NULL::Ptr{Cvoid})::Cvoid
            else
                set_line!(context, instruction, add_chain!(chains, place, current == main_function), scope)
            end
        end
        current = @ccall libllvm.LLVMGetNextFunction(current::Ptr{Cvoid})::Ptr{Cvoid}
    end
end

"""
Add the chain of a call to the list. Return the place of its first number. LLVM gives the innermost call first. A copy that calls itself has code of its own
behind the main function, and then it is the last copy of the chain.
"""
function add_chain!(chains::Vector{Int}, place::Ptr{Cvoid}, is_main::Bool)
    steps = Int[]
    while place != C_NULL
        scope = @ccall libllvm.LLVMDILocationGetScope(place::Ptr{Cvoid})::Ptr{Cvoid}
        push!(steps, @ccall(libllvm.LLVMDISubprogramGetLine(scope::Ptr{Cvoid})::Cuint), @ccall(libllvm.LLVMDILocationGetLine(place::Ptr{Cvoid})::Cuint))
        place = @ccall libllvm.LLVMDILocationGetInlinedAt(place::Ptr{Cvoid})::Ptr{Cvoid}
    end
    first_place = length(chains) + 1
    own_slot, own_call = is_main ? splice!(steps, length(steps)-1:length(steps)) : (0, 0)
    push!(chains, length(steps) ÷ 2, steps..., own_slot == 0 ? 0 : own_call)
    return first_place
end
