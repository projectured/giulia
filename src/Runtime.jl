# Compiles the program in C of the folder `runtime`.

const RUNTIME_FOLDER = joinpath(dirname(@__DIR__), "runtime")

const C_COMPILER = `cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -rdynamic`

"""
Compile the run process with the C compiler of the machine, and put it at a path. A file that has the same version stays.
"""
function build_runtime(path::String)
    version = compute_runtime_version()
    isfile(path) && readchomp(ignorestatus(`$path runtime-version`)) == version && return path
    sources = filter(endswith(".c"), readdir(RUNTIME_FOLDER; join = true))
    run(`$C_COMPILER -DRUNTIME_VERSION="\"$version\"" -o $path.new $sources`)
    mv("$path.new", path; force = true)                          # a process that runs keeps the old file
    return path
end

"The hash of what makes the run process. The result of a test depends on it, as on the size of the stack."
compute_runtime_version() =
    bytes2hex(sha256(string(C_COMPILER, (read(path, String) for path in readdir(RUNTIME_FOLDER; join = true))...)))
