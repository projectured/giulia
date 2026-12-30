# Makes what the test files and the comparisons share: the package and the server. At GitHub, one job does it for all others:
#
#   julia --project test/prepare-build.jl
#
# The prepared store is not here, because at GitHub only one job uses it. A server without a build is no fault here. The first test file that needs it makes it and shows the error.

include("Workers.jl")
include("TestFiles.jl")
build_package()
build_test_server()
