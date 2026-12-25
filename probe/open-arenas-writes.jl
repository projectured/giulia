# Says for how many writes in the blocks of a run the compiler can show that the owner of the place lies in the same block: the probe of the open arenas, step 7 of the
# plan plan/pending/a-part-of-a-program-runs-without-a-search.md. It reads `<name>.arenas` and `<name>.slots`, which `open-arenas.sh` and `early-release.jl` wrote.
#
#   own       the method itself makes the owner with a constructor or an array, so the facts of this one method are enough
#   called    the owner can also be a new value of a called method, so the summaries of the called methods are needed
#   other     the owner is an argument, a part of one, or a value that nothing says
#
#   julia --project=<checkout> probe/open-arenas-writes.jl <folder> <name of a program> ...
include("early-release-objects.jl")

function classify_write(method, node)
    facts, solution = method.facts, method.solution
    solution.is_known || return "other"
    own = foldl(|, (solution.made[step] for step in eachindex(facts.kinds) if facts.kinds[step] == C.STEP_NEW); init = 0)
    called = foldl(|, (solution.made[step] | solution.parts[step] | solution.others[step] for step in eachindex(facts.kinds) if facts.kinds[step] == C.STEP_CALL); init = 0)
    owners = foldl(|, (solution.values[facts.targets[step]] for step in eachindex(facts.kinds) if facts.kinds[step] == C.STEP_STORE && facts.nodes[step] == node); init = 0)
    owners == 0 && return "other"
    owners & ~own == 0 && return "own"
    return owners & ~(own | called) == 0 ? "called" : "other"
end

function write_classes(folder, name)
    text, _, _ = PROGRAMS[name]()
    program = C.make_program()
    reading = C.read_definitions(text, program.names)
    for (index, definition) in enumerate(reading.definitions)
        C.set_definition!(program, definition.slot, C.get_read_definition_text(reading, index))
    end
    C.update_program!(program)
    names = Dict(parse(Int, number) => String(slot) for (number, slot) in (split(line, '\t') for line in eachline(joinpath(folder, "$name.slots"))))
    methods, writes, in_block, sites = Dict{Int,Any}(), Dict{String,Int}(), Dict{String,Int}(), Dict{String,Int}()
    largest = Tuple{Int,String,String}[]
    for line in eachline(joinpath(folder, "$name.arenas"))
        startswith(line, "W ") || continue
        slot, node, type, _, count, same, _, _, _, _ = parse.(Int, split(line)[2:end])
        count == 0 && continue
        method = get!(() -> slot == 0 ? nothing : solve_method(program, C.get_number!(program.names, names[slot])), methods, slot)
        class = method === nothing ? "other" : classify_write(method, node)
        writes[class] = get(writes, class, 0) + count
        in_block[class] = get(in_block, class, 0) + same
        sites[class] = get(sites, class, 0) + 1
        push!(largest, (count, class, "$(get(names, slot, "a write of the machine")) $(names[type])"))
    end
    println("$name: class, places, writes of references in blocks, of these with the owner in the same block")
    foreach(class -> println("   ", rpad(class, 8), lpad(get(sites, class, 0), 6), lpad(get(writes, class, 0), 12), lpad(get(in_block, class, 0), 12)), ("own", "called", "other"))
    foreach(entry -> println("   ", lpad(entry[1], 10), "  ", rpad(entry[2], 8), entry[3]), first(sort!(largest; rev = true), 25))
end

foreach(name -> write_classes(ARGS[1], name), ARGS[2:end])
