# How much memory does the projectured editor use in Julia, how long are the pauses of the garbage collector, and how much
# of the heap holds live data?
#
# Run in the folder of projectured-julia, with the compiled packages (julia --startup-file=no
# --compiled-modules=existing --project=environment/all <path>/editor-memory.jl). It needs about 7 minutes.
#
# A key press includes the walk over the new print that `press_key!` makes, as in the other probes of the editor. "Heap" is
# the memory that the collector holds after a full search. Julia prints this number only into its log.
include("editor-codes.jl")
to_megabytes(bytes) = round(bytes / 2^20; digits = 1)

function read_heap_size()
    path = tempname()
    open(path, "w") do log
        redirect_stderr(log) do
            GC.enable_logging(true); GC.gc(); GC.enable_logging(false)
        end
    end
    return parse(Float64, last(collect(eachmatch(r"heap_size ([0-9.]+) MB", read(path, String))))[1])
end

function measure_pause(is_full::Bool)
    start = time_ns(); GC.gc(is_full)
    return (time_ns() - start) / 1e6
end

function report(name)
    GC.gc(); GC.gc()
    live = to_megabytes(Base.gc_live_bytes()); heap = read_heap_size()
    pauses = sort!([measure_pause(true) for _ in 1:7])
    println(rpad(name, 34), "live ", live, " MB, heap ", heap, " MB, full pause ", round.(pauses[[1, 4, 7]]; digits = 1), " ms (least, median, most of 7)"); flush(stdout)
end

function press_keys!(host, count)
    before = Base.gc_num()
    bytes = @allocated(for _ in 1:count; press_key!(host); end)
    return bytes, Base.GC_Diff(Base.gc_num(), before)
end

report("no document")
host = open_json(); press_keys!(host, 100); report("one JSON document, 100 keys")
others = [open_json() for _ in 1:50]; report("50 more documents")
bytes, difference = press_keys!(host, 1000); report("1,000 more keys")
println("  one key: ", to_megabytes(bytes / 1000), " MB in ", round(Int, (difference.poolalloc + difference.malloc) / 1000), " objects; ",
        difference.pause, " pauses (", difference.full_sweep, " full) with ", round(difference.total_time / 1e6), " ms in 1,000 keys"); flush(stdout)
others = nothing; report("the 50 documents are closed")
bytes, difference = press_keys!(host, 1000); report("1,000 more keys")
println("  ", difference.pause, " pauses (", difference.full_sweep, " full) with ", round(difference.total_time / 1e6), " ms in 1,000 keys")
