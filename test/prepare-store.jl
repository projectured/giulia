# Makes a store that test files copy, when it is not there for the files of now. `runtests.jl` calls it before the test files, with the name of the helper file that has the store:
#
#   julia --project test/prepare-store.jl PreparedStore
#   julia --project test/prepare-store.jl PreparedMerge

include("Workers.jl")
watch_input()
include("Setup.jl")
const HELPER = only(ARGS)
load_helpers(HELPER)
(HELPER == "PreparedMerge" ? with_merge_store : with_prepared_store)(() -> nothing; is_checked = true)
