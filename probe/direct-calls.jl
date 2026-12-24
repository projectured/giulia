# What would direct calls save in an executable? This probe makes three forms of one program, the compiler with the function `compile_text`:
#
#   table    the code of the tests: each function alone, with copies of the small functions, and each other call through the program table
#   direct   the same, but a call goes directly to the function; LLVM still optimizes each function alone
#   module   all functions in one module for LLVM, with direct calls; LLVM decides which functions it copies
#
# Each form exists with and without the marks that a function writes when it starts. The code is for each processor of the kind x86-64, as
# in an executable. The run process runs each form, and the program compiles the source of the compiler. All results must be equal.
#
#   julia --project probe/direct-calls.jl <folder> [<rounds>]
#
# The columns: the size of the code; its calls through an address, and its direct calls; the time of LLVM on one core; the instructions of
# one run; the cycles of the processor that a run needs outside of the system; the wall time of a run, with the start of the process; and the part of
# it inside of the system, which is for the most part new memory. Two numbers are the least one and the median of all rounds.

include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("LanguageRun")

using Giulia: GENERAL_PROCESSOR, OBJECT_FILE, libllvm, parse_llvm_text, take_llvm_message!
using Statistics: median

const COMPILE_TEXT = match(r"const COMPILE_TEXT = \"\"\"\n(.*?)\n    \"\"\""s, read(joinpath(dirname(@__DIR__), "test", "CompilerExecutable.jl"), String))[1]
const SOURCE = CompilerInJulia.SOURCE * COMPILE_TEXT * "\n"
const START = "compile_text(String)"
const CALLER = r"define internal ([^\n]*@f\d+\([^\n]*\)) alwaysinline #0 \{\n  %e = .*?\n\}\n"s       # the code that calls a function through the table
const HELPER = r"define internal [^\n]*@[a-z_]+\(.*?\n\}\n"s
const MARK = r"  %x1 = getelementptr i8, ptr %table, i64 -\d+\n  store i8 1, ptr %x1\n"
const ATTRIBUTES = Compiler.LLVM_ATTRIBUTES
const INTERNAL_LINKAGE = 8

"The text for LLVM of each function that the start function can reach, with the numbers of the slots. The start function is the first one."
function get_texts(numbers; settings...)
    program = ask_about(SOURCE; settings...)
    isempty(find_errors(program)) || error("the compiler has errors")
    slots, texts = [START], String[]
    for slot in slots
        code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
        called = [program.names.texts[name] for name in code.slots]
        push!(texts, Compiler.fill_slot_numbers(code.text, [get!(() -> length(numbers) + 1, numbers, name) for name in called]))
        append!(slots, setdiff(called, slots))
    end
    return slots, texts
end

function optimize!(llvm_module, machine)
    options = @ccall libllvm.LLVMCreatePassBuilderOptions()::Ptr{Cvoid}
    failure = @ccall libllvm.LLVMRunPasses(llvm_module::Ptr{Cvoid}, "verify,default<O2>"::Cstring, machine::Ptr{Cvoid}, options::Ptr{Cvoid})::Ptr{Cvoid}
    failure == C_NULL || error(unsafe_string(@ccall libllvm.LLVMGetErrorMessage(failure::Ptr{Cvoid})::Cstring))
    @ccall libllvm.LLVMDisposePassBuilderOptions(options::Ptr{Cvoid})::Cvoid
end

function emit_object(llvm_module, machine)
    buffer, message = Ref{Ptr{Cvoid}}(C_NULL), Ref{Cstring}(C_NULL)
    status = @ccall libllvm.LLVMTargetMachineEmitToMemoryBuffer(machine::Ptr{Cvoid}, llvm_module::Ptr{Cvoid}, OBJECT_FILE::Cint,
                                                                message::Ptr{Cstring}, buffer::Ptr{Ptr{Cvoid}})::Cint
    status == 0 || error(take_llvm_message!(message[]))
    start = @ccall libllvm.LLVMGetBufferStart(buffer[]::Ptr{Cvoid})::Ptr{UInt8}
    return copy(unsafe_wrap(Array, start, @ccall libllvm.LLVMGetBufferSize(buffer[]::Ptr{Cvoid})::Csize_t))
end

"Only the start function stays visible, so LLVM knows each caller of the others."
function hide_functions!(llvm_module, start_name)
    current = @ccall libllvm.LLVMGetFirstFunction(llvm_module::Ptr{Cvoid})::Ptr{Cvoid}
    while current != C_NULL
        name = unsafe_string(@ccall libllvm.LLVMGetValueName(current::Ptr{Cvoid})::Cstring)
        is_declaration = (@ccall libllvm.LLVMIsDeclaration(current::Ptr{Cvoid})::Cint) != 0
        is_declaration && !startswith(name, "llvm.") && error("the function $name has no code")
        is_declaration || name == start_name || @ccall libllvm.LLVMSetLinkage(current::Ptr{Cvoid}, INTERNAL_LINKAGE::Cint)::Cvoid
        current = @ccall libllvm.LLVMGetNextFunction(current::Ptr{Cvoid})::Ptr{Cvoid}
    end
end

"Make a module of each text alone, and then one module of them all. The optimizer sees only the single ones."
function link_texts(texts, start_name, machine)
    context = @ccall libllvm.LLVMContextCreate()::Ptr{Cvoid}
    modules = map(texts) do text
        llvm_module = parse_llvm_text(context, text)
        optimize!(llvm_module, machine)
        return llvm_module
    end
    for other in modules[2:end]
        (@ccall libllvm.LLVMLinkModules2(modules[1]::Ptr{Cvoid}, other::Ptr{Cvoid})::Cint) == 0 || error("cannot link the modules")
    end
    hide_functions!(modules[1], start_name)
    return emit_object(modules[1], machine)
end

"One text with all functions. The first one is the start function."
function join_texts(texts)
    helpers = unique(helper.match for text in texts for helper in eachmatch(HELPER, replace(text, CALLER => "")))
    functions = map(text -> replace(text, CALLER => "", HELPER => "", ATTRIBUTES => ""), texts)
    hidden = map(text -> replace(text, r"^define "m => "define internal "), functions[2:end])
    return join([functions[1]; hidden; helpers; ATTRIBUTES])
end

struct Form
    name::String
    blocks::Vector{Pair{Int,Vector{UInt8}}}          # the number of a slot and its code; the first one is the start function
    function_count::Int
    llvm_time::Float64
end

function make_form(name, texts, slots, numbers, has_marks)
    has_marks || (texts = map(text -> replace(text, MARK => ""), texts))
    start_name = "f$(numbers[START])"
    return with_target_machine(GENERAL_PROCESSOR) do machine
        # The first compile of a process also prepares LLVM.
        compile_llvm_text(first(texts), machine)
        if name == "table"
            seconds = @elapsed objects = map(text -> compile_llvm_text(text, machine), texts)
            blocks = [numbers[slot] => make_code_block(object) for (slot, object) in zip(slots, objects)]
        elseif name == "direct"
            declared = map(text -> replace(text, CALLER => s"declare \1 #0\n"), texts)
            seconds = @elapsed object = link_texts(declared, start_name, machine)
            blocks = [numbers[START] => make_code_block(object)]
        else
            text = join_texts(texts)
            seconds = @elapsed object = compile_llvm_text(text, machine)
            blocks = [numbers[START] => make_code_block(object)]
        end
        return Form(name * (has_marks ? "" : ", no marks"), blocks, length(slots), seconds)
    end
end

"Write the code file and the request of `runtime/FunctionRun.c` with one call of the start function. Return the size of the code."
function write_form(path, form, caller_block, slot_count)
    offsets = Int[]
    open("$path.code", "w") do file
        for block in [last.(form.blocks); [caller_block]]
            write(file, zeros(UInt8, mod(-position(file), 64)))
            push!(offsets, position(file))
            write(file, block)
        end
    end
    entries = [number for ((slot, _), offset) in zip(form.blocks, offsets) for number in (slot, offset)]
    header = [slot_count, length(form.blocks), 1, last(offsets), 60_000_000, 2^32]
    write("$path.request", Int64[header; entries; first(first(form.blocks)); ncodeunits(SOURCE)], SOURCE)
    return last(offsets)
end

get_command(path) = pipeline(`$(get_runtime_path()) run-functions $path.code`; stdin = "$path.request")

"The processor time inside of the system of all child processes that ended, in seconds."
function get_system_time()
    usage = zeros(Int64, 18)
    @ccall getrusage((-1)::Cint, usage::Ptr{Int64})::Cint
    return usage[3] + usage[4] / 1e6
end

function measure_run(path)
    start = get_system_time()
    wall = @elapsed run(pipeline(get_command(path); stdout = devnull))
    system = get_system_time() - start
    report = "$path.perf"
    run(pipeline(`perf stat -x, -e instructions:u,cycles:u -o $report $(get_command(path).cmd)`; stdin = "$path.request", stdout = devnull))
    get_count(event) = parse(Int, split(only(filter(contains(event), readlines(report))), ',')[1])
    return (; wall, system, instructions = get_count("instructions"), cycles = get_count("cycles"))
end

"The number of calls through an address and of direct calls in the code of a form."
function count_calls(path)
    lines = readlines(`objdump -D -b binary -m i386:x86-64 $path.code`)
    return count(contains(r"\bcall +\*"), lines), count(contains(r"\bcall +0x"), lines)
end

folder, rounds = mkpath(ARGS[1]), parse(Int, get(ARGS, 2, "30"))
numbers = Dict{String,Int}()
(slots, texts), (single_slots, single_texts) = get_texts(numbers), get_texts(numbers; copy_limit = 0)
issetequal(slots, single_slots) || error("the two forms have other functions")
caller_block = with_target_machine(GENERAL_PROCESSOR) do machine
    make_code_block(compile_llvm_text(get_answer(ask_about(SOURCE), Compiler.ASK_CALLER, "String\nString"), machine))
end
forms = [make_form(name, (name == "module" ? (single_texts, single_slots) : (texts, slots))..., numbers, has_marks) for has_marks in (true, false) for name in ("table", "direct", "module")]
paths = [joinpath(folder, replace(form.name, ", " => "-", ' ' => '-')) for form in forms]
sizes = [write_form(path, form, caller_block, length(numbers)) for (path, form) in zip(paths, forms)]
answers = [read(get_command(path)) for path in paths]
# An answer begins with the outcome and the signal, and then it has the marks, which differ. Its end is the text.
results = map(answers) do answer
    values = reinterpret(Int64, answer[1:24])
    values[1] == 0 && values[2] == 0 || error("a run did not give a result")
    answer[8 * (3 + values[3] + 1) + 1:end]
end
allequal(results) || error("the forms give other results")
println("LLVM $(Giulia.get_llvm_version()); $(length(slots)) functions; each run gives the same $(length(first(results))) bytes; $rounds rounds")
runs = [Vector{NamedTuple}() for _ in forms]
for round in 1:rounds, index in circshift(eachindex(forms), round)
    push!(runs[index], measure_run(paths[index]))
end
show_range(values, factor, digits) = string(round(factor * minimum(values); digits), " / ", round(factor * median(values); digits))
println("| Form | Code, kB | Calls: address / direct | LLVM, s | Instructions, million | Cycles, million | Wall time, ms | In the system, ms |\n|---|---|---|---|---|---|---|---|")
for (form, path, size, measures) in zip(forms, paths, sizes, runs)
    cells = [form.name, round(Int, size / 1000), join(count_calls(path), " / "), round(form.llvm_time; digits = 2), round(median(getfield.(measures, :instructions)) / 1e6; digits = 1),
             show_range(getfield.(measures, :cycles), 1e-6, 1), show_range(getfield.(measures, :wall), 1000, 1), show_range(getfield.(measures, :system), 1000, 1)]
    println("| ", join(cells, " | "), " |")
end
