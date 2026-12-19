# Builds the server into the folder `build`, or into the folder that the argument names:
#     julia --project --threads auto server/build.jl [<folder>]
using Giulia

println(Giulia.build_server(isempty(ARGS) ? joinpath(dirname(@__DIR__), "build") : only(ARGS)))
