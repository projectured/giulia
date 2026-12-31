# The functions and the type of the language that stock Julia does not have. Each module of a program gets them, so that the program runs in stock Julia too.

using Giulia: ConditionError, DeclarationError, add_condition_checks
using InteractiveUtils: subtypes

"What the programs printed in stock Julia since the last `take_printed`."
const PRINTED = IOBuffer()

# `call_system` with the C library of the process, as `runtime/File.c` makes the calls.
get_system_result(result) = result < 0 ? -Int(Libc.errno()) : Int(result)

function give_system_bytes(bytes, given)
    length(given) <= length(bytes) && copyto!(resize!(bytes, length(given)), given)
    return length(given)
end

# The place of each number of `struct stat` on a 64-bit PC, and its type.
const STATUS_FIELDS = [(0, UInt64), (8, UInt64), (24, UInt32), (16, UInt64), (28, UInt32), (32, UInt32), (40, UInt64), (48, Int64), (56, Int64), (64, Int64),
                       (88, Int64), (96, Int64), (104, Int64), (112, Int64)]
function give_system_status(result, status, numbers)
    result < 0 && return get_system_result(result)
    length(numbers) < length(STATUS_FIELDS) && return length(STATUS_FIELDS)
    GC.@preserve status foreach(((index, (place, type)),) -> numbers[index] = unsafe_load(Ptr{type}(pointer(status) + place)) % Int, enumerate(STATUS_FIELDS))
    return 0
end

function call_system(name::Symbol, values...)
    any(value -> value isa String && '\0' in value, values) && name != :pwrite && return -4096
    name == :open && return get_system_result(@ccall open(values[1]::Cstring, (values[2] | 0o2000000)::Cint; values[3]::Cuint)::Cint)
    name == :close && return get_system_result(@ccall close(values[1]::Cint)::Cint)
    if name == :pread
        file, bytes, place = values
        count = place < 0 ? (@ccall read(file::Cint, bytes::Ptr{UInt8}, length(bytes)::Csize_t)::Cssize_t) :
                            (@ccall pread(file::Cint, bytes::Ptr{UInt8}, length(bytes)::Csize_t, place::Int64)::Cssize_t)
        count >= 0 && resize!(bytes, count)
        return get_system_result(count)
    elseif name == :pwrite
        file, bytes, place = values
        return get_system_result(place < 0 ? (@ccall write(file::Cint, bytes::Ptr{UInt8}, sizeof(bytes)::Csize_t)::Cssize_t) :
                                             (@ccall pwrite(file::Cint, bytes::Ptr{UInt8}, sizeof(bytes)::Csize_t, place::Int64)::Cssize_t))
    end
    name == :ftruncate && return get_system_result(@ccall ftruncate(values[1]::Cint, values[2]::Int64)::Cint)
    name == :futimens && return get_system_result(@ccall futimens(values[1]::Cint, C_NULL::Ptr{Cvoid})::Cint)
    name == :openread && return get_system_result(@ccall open(values[1]::Cstring, 0o2000000::Cint)::Cint)
    if name in (:getmode, :getlinkmode, :getsize)
        numbers = zeros(Int, 14)
        result = call_system(name == :getlinkmode ? :lstat : :stat, values[1], numbers)
        return result < 0 ? result : numbers[name == :getsize ? 8 : 3]
    end
    status = zeros(UInt8, 256)
    name == :stat && return give_system_status((@ccall stat(values[1]::Cstring, status::Ptr{UInt8})::Cint), status, values[2])
    name == :lstat && return give_system_status((@ccall lstat(values[1]::Cstring, status::Ptr{UInt8})::Cint), status, values[2])
    name == :fstat && return give_system_status((@ccall fstat(values[1]::Cint, status::Ptr{UInt8})::Cint), status, values[2])
    if name in (:scandir, :readlink, :realpath, :getcwd)
        try
            name == :getcwd && return give_system_bytes(values[1], codeunits(pwd()))
            name == :readlink && return give_system_bytes(values[2], codeunits(readlink(values[1])))
            name == :realpath && return give_system_bytes(values[2], codeunits(realpath(values[1])))
            return give_system_bytes(values[2], codeunits(join(name * '\0' for name in readdir(values[1]))))
        catch exception
            return Int(exception.code)
        end
    end
    name == :mkdir && return get_system_result(@ccall mkdir(values[1]::Cstring, values[2]::Cuint)::Cint)
    name == :rmdir && return get_system_result(@ccall rmdir(values[1]::Cstring)::Cint)
    name == :unlink && return get_system_result(@ccall unlink(values[1]::Cstring)::Cint)
    name == :rename && return get_system_result(@ccall rename(values[1]::Cstring, values[2]::Cstring)::Cint)
    name == :symlink && return get_system_result(@ccall symlink(values[1]::Cstring, values[2]::Cstring)::Cint)
    name == :chmod && return get_system_result(@ccall chmod(values[1]::Cstring, values[2]::Cuint)::Cint)
    name == :getrandom && return get_system_result(@ccall getrandom(values[1]::Ptr{UInt8}, length(values[1])::Csize_t, 0::Cuint)::Cssize_t)
    name == :tempdir && return give_system_bytes(values[1], codeunits(tempdir()))
    name == :mkdtemp || error("`call_system` has no function $name")
    length(values[2]) < ncodeunits(values[1]) && return ncodeunits(values[1])
    pattern = Vector{UInt8}(values[1] * '\0')
    result = @ccall mkdtemp(pattern::Ptr{UInt8})::Ptr{UInt8}
    return result == C_NULL ? -Int(Libc.errno()) : give_system_bytes(values[2], pattern[1:end-1])
end

# The functions of the arenas: a block is the call of its function, and no search depends on them.
run_in_arena(f; search_after::Int = 0) = f()
make_beside(f, owner) = f()
place_beside(owner, value) = value
search_arena() = nothing
set_search_limit!(size::Int) = size < 0 ? throw(ArgumentError("a count of bytes below 0")) : nothing

print_in_memory(values...) = print(PRINTED, values...)
print_in_memory(io::IO, values...) = print(io, values...)
print_line_in_memory(values...) = println(PRINTED, values...)
print_line_in_memory(io::IO, values...) = println(io, values...)
take_printed() = String(take!(PRINTED))

"""
Give a module of a program the type `ConditionError`, a `print` and a `println` that write to `PRINTED` without an `IO`, and `fix_address!` and `free_address!` with a list of its own. Julia does not move a value, so a fix only keeps the value
alive. The list lives as long as the module, and a run of the machine starts with an empty list. Only a program that does not free what it fixes
sees this difference. `ScopedValue` and `with` are names of a module of Julia that a program does not name. `list_argument_types` gives the types of the methods that the
module has. `get_type_without_braces` gives the type of Julia that stands for `Box`, for `Vector` or for `NamedTuple`. `stop_at_missing_form` throws an `ErrorException` with its text.
"""
function add_language_functions!(julia_module::Module)
    fixed = IdDict{Any,Int}()
    function fix_address!(value)
        fixed[value] = get(fixed, value, 0) + 1
        return nothing
    end
    function free_address!(value)
        count = get(fixed, value, 0)
        count == 0 && error("`free_address!` of a value that is not fixed")
        if count == 1
            delete!(fixed, value)
        else
            fixed[value] = count - 1
        end
        return nothing
    end
    # A type of the module has the name of the module before it, unless the module is `Main`.
    get_type_text(type) = replace(string(type), "$julia_module." => "")
    function list_argument_types(f, place)
        signatures = [Base.unwrap_unionall(method.sig).parameters for method in methods(f, julia_module)]
        types = unique(signature[place+1] for signature in signatures if place < length(signature))
        return sort!(collect(DataType, types); by = get_type_text)
    end
    Core.eval(julia_module, :(const list_argument_types = $list_argument_types))
    get_type_without_braces(type::Type) = type <: Vector ? Vector : Base.typename(type).wrapper
    Core.eval(julia_module, :(const get_type_without_braces = $get_type_without_braces))
    stop_at_missing_form(text::String) = error(text)
    Core.eval(julia_module, :(const stop_at_missing_form = $stop_at_missing_form))
    # Without a module, `subtypes` looks only into the modules that a package or `Main` holds.
    find_subtypes(type::Type) = subtypes(julia_module, type)
    Core.eval(julia_module, :(const subtypes = $find_subtypes))
    Core.eval(julia_module, :(const fix_address! = $fix_address!))
    Core.eval(julia_module, :(const free_address! = $free_address!))
    Core.eval(julia_module, :(const print = $print_in_memory))
    Core.eval(julia_module, :(const call_system = $call_system))
    Core.eval(julia_module, :(const println = $print_line_in_memory))
    Core.eval(julia_module, :(const ConditionError = $ConditionError))
    foreach(f -> Core.eval(julia_module, :(const $(nameof(f)) = $f)), (run_in_arena, make_beside, place_beside, search_arena, set_search_limit!))
    Core.eval(julia_module, :(using Base.ScopedValues: ScopedValue, with))
    Core.eval(julia_module, :(import Random))
    return julia_module
end
