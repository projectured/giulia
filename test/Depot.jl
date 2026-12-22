# Each process of the tests loads this file before a package.

"""
Keep the code that Julia compiles for the packages in `build/depot` of this project, for this process and for each process that it starts. Julia keeps
the code of only a few projects in one folder, so in a shared folder a build in another worktree deletes the code of this one, and the next command
compiles the package again for 30 s and more. The cache of the machine code of single functions stays shared, because it can have a size of many GB.
"""
function use_own_depot()
    depot = joinpath(dirname(@__DIR__), "build", "depot")
    depot in DEPOT_PATH && return
    cache, link = mkpath(joinpath(first(DEPOT_PATH), "cache")), joinpath(mkpath(depot), "cache")
    try
        islink(link) || symlink(cache, link)
    catch exception
        # Another process can make the link at the same time.
        exception isa Base.IOError && islink(link) || rethrow()
    end
    pushfirst!(DEPOT_PATH, depot)
    ENV["JULIA_DEPOT_PATH"] = join(DEPOT_PATH, ':')
end

use_own_depot()
