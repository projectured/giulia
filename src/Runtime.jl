# Compiles the program in C of the folder `runtime`.

const RUNTIME_FOLDER = joinpath(dirname(@__DIR__), "runtime")

"The C compiler of the machine, with its options. The compiler in Julia compiles its machine code with it."
const C_COMPILER = `cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -fcf-protection=none -rdynamic`

"""
Compile the run process with `runtime/compile.sh`, and put it at a path. A file that has the same version stays. The script writes a new file and
then renames it, so a process that runs keeps the old file.
"""
function build_runtime(path::String)
    version = compute_runtime_version()
    isfile(path) && readchomp(ignorestatus(`$path runtime-version`)) == version && return path
    run(`sh $(joinpath(RUNTIME_FOLDER, "compile.sh")) $path`)
    return path
end

"""
The hash of what makes the run process: each file of `runtime/`, with the script and its options. `compile.sh` computes the same one. The result
of a test depends on it, as on the size of the stack.
"""
compute_runtime_version() = bytes2hex(sha256(string((read(path, String) for path in readdir(RUNTIME_FOLDER; join = true) if !startswith(basename(path), '.'))...)))
