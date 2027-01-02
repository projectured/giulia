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

"The first number of the version of LLVM that made the seed in git."
read_seed_llvm_number() = parse(Int, first(split(read(joinpath(@__DIR__, "..", "seed", "llvm-version"), String), '.')))

"""
The path of the LLVM library that the variable `GIULIA_LLVM` names, or of the version `best` of the system, or of its newest version. `versions` are those that fit. Without the variable, a server in the
language takes the same one, because its first start takes the machine code of the seed.
"""
function find_llvm(chosen_path::String = get(ENV, "GIULIA_LLVM", ""); versions = LLVM_VERSIONS, best = read_seed_llvm_number())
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
    for number in [filter(==(best), versions); reverse(versions)], path in ("libLLVM-$number.so", "libLLVM.so.$number.1")
        library = Libdl.dlopen(path; throw_error = false)
        library !== nothing && read_llvm_version(library).major == number && return path
    end
    throw(LibraryException("the system has no library of LLVM with a version $range; install one, which Ubuntu has in the packages " *
                           "libllvm$(first(versions)) to libllvm$(last(versions)), or put the path of the library into the variable GIULIA_LLVM" *
                           (best in versions ? ". The best one is libllvm$best, which made the code of this server" : "")))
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
