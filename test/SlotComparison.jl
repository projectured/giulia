# The random comparison of the slots of methods with type parameters: two signatures have one slot exactly when Julia finds that the types of their
# arguments are equal, so that the second method replaces the first one.

module SlotTypes
abstract type Item end
struct Car <: Item end
struct Box{T} end
struct Couple{K, V} end
end

"Make a random signature, as the types of its arguments and its type parameters. The few forms make many signatures with equal types."
function make_random_signature(random)
    count = rand(random, 0:2)
    names = shuffle(random, ["T", "S"])[1:count]
    limits = ["", "<:Item", "<:Vector{<:Item}"]
    parameters = map(1:count) do index
        limit = index == 2 && rand(random) < 0.5 ? rand(random, ("<:$(names[1])", "<:Vector{$(names[1])}", "<:Box{<:$(names[1])}")) : rand(random, limits)
        return names[index] * limit
    end
    function make_type(depth)
        choice = rand(random)
        choice < 0.45 && count > 0 && return rand(random, names)
        (choice < 0.6 || depth == 0) && return rand(random, ("Int", "Item", "Car"))
        return make_braces_type(depth)
    end
    function make_part(depth)
        is_limit, type = rand(random) < 0.3, make_type(depth)
        # A union with a type parameter as a member can not be a limit.
        return is_limit && !(type in ("Union{Nothing,T}", "Union{Nothing,S}")) ? "<:" * type : type
    end
    function make_braces_type(depth)
        choice = rand(random, 1:7)
        choice == 1 && return rand(random, ("Vector", "Box", "Type"))
        choice == 2 && return "Union{Nothing,$(make_type(depth - 1))}"
        choice == 4 && return "Tuple{$(join((make_type(depth - 1) for _ in 1:rand(random, 0:2)), ", "))}"
        choice == 3 && return "Couple{$(make_part(depth - 1)),$(make_part(depth - 1))}"
        return "$(rand(random, ("Vector", "Box", "Type"))){$(make_part(depth - 1))}"
    end
    return [make_type(2) for _ in 1:rand(random, 1:2)], parameters
end

write_signature(types, parameters) = "f($(join("::" .* types, ", ")))" * (isempty(parameters) ? "" : " where {$(join(parameters, ", "))}")
find_slot(signature) = get_slot(only(read_definitions("function $signature\n return 1\nend")))
find_julia_type((types, parameters)) = Core.eval(SlotTypes, Meta.parse("Tuple{$(join(types, ", "))}" * (isempty(parameters) ? "" : " where {$(join(parameters, ", "))}")))

"""
Compare each two of `count` random signatures. Return how many pairs have one slot, how many of them have other types in Julia, and how many pairs have
equal types in Julia and two slots.
"""
function compare_slots(random, count)
    signatures = unique!([make_random_signature(random) for _ in 1:count])
    slots = [find_slot(write_signature(signature...)) for signature in signatures]
    types = find_julia_type.(signatures)
    same = joined = split = 0
    for index in eachindex(signatures), other in 1:(index - 1)
        is_same_slot, is_same_type = slots[index] == slots[other], types[index] == types[other]
        same += is_same_slot
        is_same_slot == is_same_type && continue
        joined += is_same_slot
        split += !is_same_slot
        joined + split <= 10 && println(is_same_slot ? "one slot, two types: " : "one type, two slots: ", write_signature(signatures[index]...), " | ", write_signature(signatures[other]...), " | ", slots[index], " | ", slots[other])
    end
    return (; same, joined, split)
end
