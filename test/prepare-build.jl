# Makes what the test files and the comparisons share: the package, the server and the prepared store. At GitHub, one job does it for all others:
#
#   julia --project test/prepare-build.jl
#
# A server or a store without a build is no fault here. The first test file that needs it makes it and shows the error.

include("Workers.jl")
include("TestFiles.jl")
build_package()
prepare_test_store(build_test_server(); time_limit = 360)
