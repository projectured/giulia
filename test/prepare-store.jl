# Makes the store that the files of `PreparedStore.jl` copy, when it is not there for the files of now. `runtests.jl` calls it before the test files:
#
#   julia --project test/prepare-store.jl

include("Workers.jl")
watch_input()
include("Setup.jl")
load_helpers("PreparedStore")
with_prepared_store(() -> nothing; is_checked = true)
