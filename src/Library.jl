# Finds the libraries of the system: LLVM makes the machine code, and SQLite holds the store.

struct LibraryException <: Exception
    message::String
end

Base.showerror(io::IO, exception::LibraryException) = print(io, "LibraryException: ", exception.message)

"""
The way to a library. The process looks for the file when it calls the library for the first time, so a build of the package says nothing
about the files of this machine.
"""
struct LibrarySearch
    find_path::Function
end

Base.string(search::LibrarySearch) = search.find_path()

# The whole suite of the tests passed with each of these versions.
const LLVM_VERSIONS = 20:23

"""
The path of the newest LLVM library of the system, or the one that the variable `GIULIA_LLVM` names. `versions` are those that fit.
"""
function find_llvm(chosen_path::String = get(ENV, "GIULIA_LLVM", ""); versions = LLVM_VERSIONS)
    range = "from $(first(versions)) to $(last(versions))"
    if !isempty(chosen_path)
        version = try
            read_llvm_version(Libdl.dlopen(chosen_path))
        catch exception
            throw(LibraryException("GIULIA_LLVM names no library of LLVM: $(exception isa ErrorException ? exception.msg : exception)"))
        end
        version.major in versions || throw(LibraryException("GIULIA_LLVM names the version $version of LLVM, and Giulia works with a version $range"))
        return chosen_path
    end
    for number in reverse(versions), path in ("libLLVM-$number.so", "libLLVM.so.$number.1")
        library = Libdl.dlopen(path; throw_error = false)
        library !== nothing && read_llvm_version(library).major == number && return path
    end
    throw(LibraryException("the system has no library of LLVM with a version $range; install one, which Ubuntu has in the packages " *
                           "libllvm$(first(versions)) to libllvm$(last(versions)), or put the path of the library into the variable GIULIA_LLVM"))
end

function read_llvm_version(library::Ptr{Cvoid})
    numbers = Ref{Cuint}(0), Ref{Cuint}(0), Ref{Cuint}(0)
    @ccall $(Libdl.dlsym(library, :LLVMGetVersion))(numbers[1]::Ptr{Cuint}, numbers[2]::Ptr{Cuint}, numbers[3]::Ptr{Cuint})::Cvoid
    return VersionNumber(getindex.(numbers)...)
end

"The name of the SQLite library, when the system has it."
function find_sqlite(name::String = "libsqlite3.so.0")
    Libdl.dlopen(name; throw_error = false) === nothing || return name
    throw(LibraryException("the system has no library $name; install SQLite, such as the package libsqlite3-0 of Ubuntu"))
end

const libllvm = Libdl.LazyLibrary(LibrarySearch(find_llvm))
const libsqlite = Libdl.LazyLibrary(LibrarySearch(find_sqlite))
