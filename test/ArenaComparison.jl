# Random programs with open arenas, compared with stock Julia, where a block is the call of its function.
#
# Each program makes items, writes them into older and younger ones, and leaves its blocks at their end, with an exception or with a value. A log has the values that the program sees and whether
# two items are the same one. Each function calls only functions before it, and each loop has at most 3 passes, so each run ends.

load_helpers("LanguageRun", "LanguageText")

const ARENA_START = """
    struct Couple
        first::String
        second::Any
    end
    mutable struct Item
        name::String
        next::Union{Item, Nothing}
        value::Any
        parts::Vector{Item}
        couple::Couple
    end
    struct Fault <: Exception
        item::Item
        name::String
    end
    const CURRENT = ScopedValue{Any}(nothing)
    function make_name(text::String, number::Int)
        if ncodeunits(text) > 12
            return string("n", number)
        end
        return string(text, number)
    end
    function make_item(name::String)
        return Item(name, nothing, nothing, Item[], Couple(name, nothing))
    end
    function get_next(item::Item)
        next = item.next
        if next === nothing
            return item
        end
        return next
    end
    function get_part(item::Item, number::Int)
        if length(item.parts) == 0
            return item
        end
        return item.parts[rem(number, length(item.parts)) + 1]
    end
    function get_held(value, item::Item)::Item
        if value isa Item
            return value
        elseif value isa Couple
            return get_held(value.second, item)
        elseif value isa Vector{Item} && length(value) > 0
            return value[1]
        end
        return item
    end
    function show_value(value, depth::Int)::String
        if value isa Item
            return show_item(value, depth)
        elseif value isa Couple
            return string("<", value.first, " ", show_value(value.second, depth), ">")
        elseif value isa Vector{Item}
            texts = String[]
            for item in value
                push!(texts, show_item(item, depth))
            end
            return string("[", join_texts(texts, ","), "]")
        elseif value isa String
            return value
        elseif value isa Int
            return string(value)
        end
        return "-"
    end
    function show_item(item::Item, depth::Int)::String
        if depth == 0
            return item.name
        end
        return string("(", item.name, " ", show_value(item.next, depth - 1), " ", show_value(item.value, depth - 1), " ", show_value(item.parts, depth - 1), " ", show_value(item.couple, depth - 1), ")")
    end
    function add_part!(item::Item, part::Item)
        if length(item.parts) < 6
            push!(item.parts, part)
        elseif length(item.parts) == 6
            item.parts[3] = part
            pop!(item.parts)
        end
        return nothing
    end
    function waste(count::Int)
        total = 0
        for number in 1:count
            total = total + length([number, number])
        end
        return total
    end
    # A new item with `count` others behind it.
    function make_chain(name::String, count::Int)
        item = make_item(name)
        for number in 1:count
            next = make_item(make_name(name, number))
            next.next = item
            item = next
        end
        return item
    end
    function make_garbage()
        return length(Vector{Int}(undef, 60000))
    end
    # Dead values of 72 MB in the common memory, where the log lies. A search with the normal limits comes after 64 MB there. A run does this at most three times.
    function fill_common(log::Vector{String})
        count = 0
        for line in log
            if line == "filled"
                count = count + 1
            end
        end
        if count < 3
            push!(log, "filled")
            for number in 1:150
                make_beside(make_garbage, log)
            end
        end
        return nothing
    end
    """

# At the safety level 2, each value of these types waits for a check after a write. The conditions always hold, so the program gives the results of stock Julia.
const ARENA_CONDITIONS = """
    maintains(Couple, couple -> ncodeunits(couple.first) >= 0)
    maintains(Item, item -> length(item.parts) + ncodeunits(item.couple.first) >= 0)
    """

mutable struct ArenaGenerator
    const random::MersenneTwister
    function_count::Int                      # the functions that the text can call: f1 to this number
    call_count::Int                          # the calls that the function can still hold
    task_count::Int                          # the tasks that the function can still hold
    fill_count::Int                          # the steps with a search that gives up that the program can still hold
    place::Int                               # gives each line of the log and each variable a number of its own
end

choose(generator::ArenaGenerator, values) = rand(generator.random, values)
make_place!(generator::ArenaGenerator) = generator.place += 1

"An expression for an item. `names` holds the variables with items."
function make_arena_item(generator, names, depth = 0)
    inner() = make_arena_item(generator, names, depth + 1)
    simple = (() -> choose(generator, names), () -> choose(generator, names), () -> "get_next($(choose(generator, names)))", () -> "get_part($(choose(generator, names)), $(choose(generator, 0:5)))",
              () -> "get_held($(choose(generator, names)).value, $(choose(generator, names)))", () -> "get_held(CURRENT[], $(choose(generator, names)))")
    depth > 1 && return choose(generator, simple)()
    return choose(generator, (simple..., () -> "make_item($(make_arena_text(generator, names)))",
                              () -> "Item($(make_arena_text(generator, names)), $(inner()), $(make_arena_value(generator, names, depth + 1)), $(make_arena_list(generator, names, depth + 1)), " *
                                    "Couple(\"c\", $(make_arena_value(generator, names, depth + 1))))"))()
end

function make_arena_text(generator, names)
    return choose(generator, (() -> "\"$(choose(generator, 'a':'f'))\"", () -> "$(choose(generator, names)).name", () -> "make_name($(choose(generator, names)).name, $(choose(generator, 1:9)))",
                              () -> "make_name($(choose(generator, names)).couple.first, $(choose(generator, 1:9)))"))()
end

make_arena_list(generator, names, depth = 0) = choose(generator, (() -> "Item[]", () -> "$(choose(generator, names)).parts", () -> "[$(join((make_arena_item(generator, names, depth + 1) for _ in 1:choose(generator, 1:3)), ", "))]"))()

"An expression for a value of an open type."
function make_arena_value(generator, names, depth = 0)
    return choose(generator, (() -> "nothing", () -> string(choose(generator, 1:9)), () -> make_arena_text(generator, names), () -> make_arena_item(generator, names, depth + 1), () -> make_arena_list(generator, names, depth + 1),
                              () -> "Couple($(make_arena_text(generator, names)), $(depth > 1 ? "1" : make_arena_value(generator, names, depth + 1)))", () -> "$(choose(generator, names)).couple",
                              () -> "$(choose(generator, names)).value"))()
end

"""
The text of some statements. `names` holds the variables with items. A block and a closure can give the variables of the text around them other items, so such a variable has a box that both share.
"""
function make_arena_statements(generator, names, depth; can_wait = true)
    indent = "    "^depth
    lines = String[]
    names = copy(names)
    item() = make_arena_item(generator, names)
    name() = choose(generator, names)
    inside(; can_wait = can_wait) = make_arena_statements(generator, names, depth + 1; can_wait)
    make_block(; can_wait = can_wait) = "$(inside(; can_wait))$indent    return $(item())\n"
    function add_item!(value)
        variable = "i$(make_place!(generator))"
        push!(lines, "$variable = $value")
        push!(names, variable)
    end
    for _ in 1:choose(generator, 1:(depth < 3 ? 6 : 4))
        kind = choose(generator, 1:(generator.fill_count > 0 ? 56 : 47))
        if kind > 47
            # With the normal limits, the first search of the common memory comes in `waste`. It gives up, because the ballast has more than 2 MB. The search of `GC.gc()` goes to its end.
            generator.fill_count -= 1
            ballast, chain = "b$(make_place!(generator))", "i$(make_place!(generator))"
            make_chain() = "make_chain($(make_arena_text(generator, names)), $(choose(generator, 1:40)))"
            fill = ["$ballast = Vector{Int}(undef, 300000)", "fill_common(log)", "waste(3000)", "push!(log, string(length($ballast)))"]
            if kind < 53
                # The pages of the first arena go to the second one, whose values lie at other places.
                add_item!("run_in_arena() do\n$indent    $chain = $(make_chain())\n$(join("$indent    $line\n" for line in fill))$(indent)    return $(choose(generator, (chain, "get_next($chain)", name())))\n$(indent)end")
                next = [chain; ["$chain$letter" for letter in 'a':'e']]
                add_item!("run_in_arena() do\n$indent    $chain = $(make_chain())\n$(join("$indent    $(next[index]) = get_next($(next[index - 1]))\n" for index in 2:6))$(inside())$indent    GC.gc()\n" *
                          "$indent    push!(log, string($(join(("show_item($item, 1)" for item in next), ", "))))\n$indent    return $(choose(generator, (next[3], next[6], name())))\n$(indent)end")
            else
                # A search of the arena can come before the search that gives up.
                append!(lines, [choose(generator, (["search_arena()"], String[])); fill])
                add_item!("run_in_arena() do\n$(make_block())$(indent)end")
                push!(lines, "GC.gc()")
            end
        elseif kind <= 3
            add_item!(item())
        elseif kind <= 5
            push!(lines, "$(name()).name = $(make_arena_text(generator, names))")
        elseif kind <= 7
            push!(lines, "$(name()).next = $(choose(generator, (item, () -> "nothing"))())")
        elseif kind <= 9
            push!(lines, "$(name()).value = $(make_arena_value(generator, names))")
        elseif kind == 10
            push!(lines, "$(name()).couple = Couple($(make_arena_text(generator, names)), $(make_arena_value(generator, names)))")
        elseif kind == 11
            push!(lines, "$(name()).parts = $(make_arena_list(generator, names))")
        elseif kind <= 14
            push!(lines, "add_part!($(name()), $(item()))")
        elseif kind <= 16
            push!(lines, "push!(log, show_item($(item()), 2))")
        elseif kind == 17
            push!(lines, "push!(log, string($(make_place!(generator)), \" \", $(item()) === $(item())))")
        elseif kind <= 21 && depth < 6
            limit = choose(generator, ("", "", "search_after = 100", "search_after = 100000"))
            if choose(generator, 1:3) > 1
                add_item!("run_in_arena($limit) do\n$(make_block())$(indent)end")
            else
                push!(lines, "run_in_arena($limit) do\n$(inside())$(indent)end")
            end
        elseif kind <= 23 && depth < 6
            add_item!("make_beside($(item())) do\n$(make_block())$(indent)end")
        elseif kind == 24
            owner = name()
            push!(lines, choose(generator, ("$owner.parts = place_beside($owner, $(make_arena_list(generator, names)))", "$owner.next = place_beside($owner, $(item()))", "$owner.value = place_beside($(item()), $(make_arena_value(generator, names)))")))
        elseif kind <= 26 && depth < 5
            text = "try\n$(inside())"
            choose(generator, 1:3) > 1 && (text *= "$indent    throw(Fault($(item()), $(make_arena_text(generator, names))))\n")
            variable = "e$(make_place!(generator))"
            text *= "$(indent)catch $variable\n$indent    if $variable isa Fault\n$indent        push!(log, string($variable.name, show_item($variable.item, 1)))\n$indent        $(name()).next = $variable.item\n$indent    end\n"
            choose(generator, 1:3) == 1 && (text *= "$(indent)finally\n$(inside())")
            push!(lines, "$text$(indent)end")
        elseif kind == 27 && depth < 5
            push!(lines, "for number in 1:$(choose(generator, 1:3))\n$(inside())$(indent)end")
        elseif kind == 28 && generator.function_count > 0 && generator.call_count > 0
            generator.call_count -= 1
            add_item!("f$(choose(generator, 1:generator.function_count))(log, $(item()), $(item()))")
        elseif kind == 29
            push!(lines, choose(generator, ("search_arena()", "set_search_limit!($(choose(generator, (0, 1000, 100000))))", "waste($(choose(generator, (3, 100, 1000))))", "waste($(choose(generator, (3, 100, 1000))))")))
        elseif kind == 30 && depth < 5
            add_item!("with(CURRENT => $(make_arena_value(generator, names))) do\n$(make_block())$(indent)end")
        elseif kind <= 32 && depth < 5
            closure = "c$(make_place!(generator))"
            push!(lines, "$closure = () -> begin\n$(make_block(; can_wait = false))$(indent)end")
            add_item!(choose(generator, ("$closure()", "run_in_arena($closure)", "make_beside($closure, $(item()))")))
        elseif kind == 33 && can_wait && depth < 4 && generator.task_count > 0
            generator.task_count -= 1
            task = "t$(make_place!(generator))"
            push!(lines, "$task = @async begin\n$(inside())$indent    yield()\n$indent    return $(item())\n$(indent)end")
            push!(lines, choose(generator, ("yield()", "waste(50)", "$(name()).next = nothing")))
            add_item!("fetch($task)::Item")
        elseif kind == 34 && can_wait
            push!(lines, "yield()")
        elseif kind <= 36
            written = filter(startswith('i'), names)
            isempty(written) || push!(lines, "$(choose(generator, written)) = $(item())")
        elseif kind <= 38
            # The check of a write into a value whose type only the run knows is in the run process.
            open = "o$(make_place!(generator))"
            push!(lines, "$open = Any[$(item())][1]")
            push!(lines, choose(generator, ("$open.next = $(item())", "$open.value = $(make_arena_value(generator, names))", "$open.couple = Any[Couple($(make_arena_text(generator, names)), $(item()))][1]", "push!($open.parts, $(item()))",
                                            "if length($open.parts) > 0\n$indent    $open.parts[1] = $(item())\n$(indent)end", "setfield!($open, :value, $(make_arena_value(generator, names)))")))
        elseif kind == 39
            push!(lines, choose(generator, ("setfield!($(name()), :next, $(item()))", "setfield!($(name()), :couple, Couple($(make_arena_text(generator, names)), $(item())))", "setproperty!($(name()), :value, $(make_arena_value(generator, names)))")))
        elseif kind in 43:44 && depth < 6
            # The result of a block is a struct with two references in the registers, or a value of an open type.
            result = "v$(make_place!(generator))"
            value = kind == 43 ? "Couple($(make_arena_text(generator, names)), $(item()))" : make_arena_value(generator, names)
            push!(lines, "$result = run_in_arena() do\n$(inside())$indent    return $value\n$(indent)end")
            push!(lines, "push!(log, show_value($result, 2))")
            add_item!("get_held($result, $(name()))")
        elseif kind == 45 && can_wait && depth < 5 && generator.task_count > 0
            # Another task runs while the new values of the block refer to values of the arena around it.
            generator.task_count -= 1
            part, held, task = "p$(make_place!(generator))", "h$(make_place!(generator))", "t$(make_place!(generator))"
            own() = choose(generator, (part, part, item()))
            add_item!("run_in_arena() do\n$indent    $part = make_item($(make_arena_text(generator, names)))\n$indent    return make_beside($(name())) do\n" *
                      "$indent        $held = Item(\"h\", $(own()), $(make_arena_value(generator, names)), [$(own())], Couple(\"h\", $(own())))\n" *
                      "$indent        $task = @async $(choose(generator, ("waste(3)", "waste(100)", "GC.gc()")))\n$indent        wait($task)\n" *
                      "$indent        return $(choose(generator, (held, "Item(\"g\", $held, nothing, [$held], Couple(\"g\", $held))")))\n$indent    end\n$(indent)end")
        elseif kind == 46 && can_wait && depth < 4 && generator.task_count > 0
            # The task goes on after the end of the arena where it started.
            generator.task_count -= 1
            late = "q$(make_place!(generator))"
            push!(lines, "$late = Item[]")
            push!(lines, "run_in_arena() do\n$(inside(; can_wait = false))$indent    @async begin\n$indent        yield()\n$(make_arena_statements(generator, names, depth + 2; can_wait = false))$indent        push!($late, $(item()))\n$indent    end\n$(indent)end")
            push!(lines, "waste($(choose(generator, (3, 100))))")
            push!(lines, "while length($late) == 0\n$indent    yield()\n$(indent)end")
            add_item!("$late[1]")
        elseif kind >= 40
            # A list of values of an open type or of structs that can not change, in an item that a later block can write.
            list = "l$(make_place!(generator))"
            element() = isodd(kind) ? make_arena_value(generator, names) : "Couple($(make_arena_text(generator, names)), $(item()))"
            push!(lines, "$list = $(isodd(kind) ? "Any" : "")[$(element())]")
            write() = choose(generator, ("$list[1] = $(element())", "push!($list, $(element()))"))
            push!(lines, "run_in_arena() do\n$(inside())$indent    $(write())\n$indent    $(write())\n$(indent)end")
            add_item!("get_held($list[length($list)], $(name()))")
            push!(lines, "push!(log, show_value($list[1], 2))")
        end
    end
    return join("$indent$line\n" for line in lines)
end

"""
The text of a random program without the functions of `Text.gl`: 1 to 4 functions, and one function `run` that calls the last one inside and outside of an arena. With `gives_up`, it can have
steps after which the first search of the common memory gives up.
"""
function make_arena_program(random; gives_up = false)
    generator = ArenaGenerator(random, 0, 0, 0, gives_up ? 3 : 0, 0)
    functions = map(1:choose(generator, 1:4)) do index
        generator.call_count = generator.task_count = 2
        body = make_arena_statements(generator, ["x", "y"], 1)
        result = make_arena_item(generator, ["x", "y"])
        generator.function_count = index
        "function f$index(log::Vector{String}, x::Item, y::Item)::Item\n$(body)    push!(log, string(show_item(x, 2), show_item(y, 1)))\n    return $result\nend\n"
    end
    last_function = "f$(length(functions))"
    run = """
        function run(text::String)
            log = String[]
            x = make_item(text)
            y = make_item("y")
            try
                x = $last_function(log, x, y)
                z = run_in_arena() do
                    return $last_function(log, y, x)
                end
                waste(100)
                push!(log, string(show_item(x, 2), show_item(y, 2), show_item(z, 2)))
            catch exception
                if exception isa Fault
                    push!(log, string("fault ", show_item(exception.item, 2)))
                end
            end
            waste(100)
            push!(log, show_item(y, 3))
            return join_texts(log, "; ")
        end
        """
    return join([ARENA_START; choose(generator, ("", ARENA_CONDITIONS)); functions; run], "\n")
end

# The settings of a program with a search that gives up: with a setting of the tests, no search gives up.
const NORMAL_LIMITS = ("GIULIA_SEARCH_EACH" => nothing, "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => nothing)
const ARENA_TEXT_MODULE = define_in_julia(TEXT_FUNCTIONS)
# Each program runs with one of them. The first one is that of a usual run.
const ARENA_CHOICES = (("GIULIA_SEARCH_EACH" => nothing, "GIULIA_MOVE_ALL" => nothing), ("GIULIA_CHECK_MEMORY" => "1",), ("GIULIA_CHECK_MEMORY" => "1", "GIULIA_SEARCH_EACH" => "1"), ("GIULIA_SEARCH_EACH" => "20",), ("GIULIA_SEARCH_EACH" => "100", "GIULIA_SEARCH_EACH_CHECKS" => "1"),
                       ("GIULIA_CHECK_MEMORY" => "1", "GIULIA_JOIN_EACH" => "1"), ("GIULIA_CHECK_MEMORY" => "1", "GIULIA_JOIN_EACH" => "3"), ("GIULIA_CHECK_MEMORY" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_SEARCH_EACH" => "50"),
                       ("GIULIA_SEARCH_THREADS" => "3", "GIULIA_SEARCH_EACH" => "30"), ("GIULIA_ARENAS" => "0",))

"Run `count` random programs with open arenas, and compare each call with stock Julia. A quarter of them have steps with a search that gives up, and `fills` counts these steps."
function compare_arena_programs(random, count)
    calls = different = fills = 0
    for _ in 1:count
        gives_up = rand(random, 1:4) == 1
        text = make_arena_program(random; gives_up)
        fills += length(collect(eachmatch(r"^ *fill_common\(log\)$"m, text)))
        program_calls = ["run" => argument for argument in ("", "a", "héllo")]
        settings = (; copy_limit = rand(random, (Compiler.COPY_LIMIT, 0)), safety_level = rand(random, 1:2))
        choice = gives_up ? (NORMAL_LIMITS..., "GIULIA_CHECK_MEMORY" => rand(random, (nothing, "1"))) : rand(random, ARENA_CHOICES)
        differences = withenv(choice...) do
            find_differences(text, program_calls; known_text = TEXT_FUNCTIONS, known = ARENA_TEXT_MODULE, is_interpreted = true, time_limit = 2.0, settings...)
        end
        calls += length(program_calls)
        different += length(differences)
        isempty(differences) || println("These calls differ with $settings and $choice: ", join(differences, '\n'), "\nin the program:\n$text\n")
    end
    return (; calls, different, fills)
end
