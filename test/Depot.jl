# Each process of the tests loads this file before a package.

# The most bytes of machine code that Julia keeps for the tests of one project. The file can have two times this size.
const MACHINE_CODE_SIZE = 256 * 2^20

"""
Keep the code that Julia compiles for the packages in `build/depot` of this project, for this process and for each process that it starts. Julia keeps
the code of only a few projects in one folder, so in a shared folder a build in another worktree deletes the code of this one, and the next command
compiles the package again for 30 s and more.

The machine code of single functions goes into `build/machine-code`, for each process that this one starts. The file that all projects of the machine share can be
full, and a test file that makes new code in each run then needs two to three times the instructions. A copy of the project uses the folder of the project that made it.
"""
function use_own_depot()
    build = joinpath(dirname(@__DIR__), "build")
    depot = joinpath(build, "depot")
    depot in DEPOT_PATH && return
    get!(() -> mkpath(joinpath(build, "machine-code")), ENV, "JULIA_OBJCACHE_PATH")
    ENV["JULIA_OBJCACHE_CAPACITY"] = string(MACHINE_CODE_SIZE)
    pushfirst!(DEPOT_PATH, mkpath(depot))
    ENV["JULIA_DEPOT_PATH"] = join(DEPOT_PATH, ':')
end

use_own_depot()
