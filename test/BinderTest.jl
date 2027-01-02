# The things of a program: which thing each name of a text means, what each command edits, and how a program is shown.

using Giulia: EditException, edit_program, run_branch_tests!, show_names

load_helpers("BinderComparison", "Example", "NamedProgram", "ServerUse")

const SEEDS = make_seed_source(50)

"Do a command of an agent with a checked program. Return the checked program after it, and the edit."
function change(checked, command, parameters...; input = "")
    edited = edit_program(Giulia.make_edit(command, collect(String, parameters), input), checked, SEEDS())
    return make_checked_program(edited.program, checked), edited
end

set(checked, text, group...) = first(change(checked, "set", group...; input = text))
start_program(text, group...) = set(make_checked_program(Giulia.EMPTY_PROGRAM.program), text, group...)

"Why a command is refused, without the numbers of things."
function refuse(checked, command, parameters...; input = "")
    try
        change(checked, command, parameters...; input)
        return "it is not refused"
    catch exception
        exception isa EditException && return hide_numbers(exception.message)
        exception isa ReadException && return only(exception.errors).message
        rethrow()
    end
end

"The text of one thing, as an agent reads it."
show_thing(checked, reference) = Giulia.show_text(checked, only(Giulia.find_things(checked, reference)))
get_exact_name(checked, reference) = only(show_names(checked, ["~" * only(Giulia.find_things(checked, reference))]))
get_errors(checked) = sort!([hide_numbers(error.message) for slot in keys(checked.checks) for error in Giulia.describe_errors(checked, slot)])
count_parts(edited) = length(edited.changes)

"Whether a part came with a request, or changed because a name has its thing now."
get_version_kind(edited, change) = change.part == Giulia.PART_CONTENT && !(change.thing in edited.given) && !(change.thing in keys(edited.program.names)) ? "bound" : "given"

const MOTION = """
    struct Car
        speed::Int
    end

    struct Boat
        speed::Int
    end

    const LIMIT = 100

    function slow(speed::Int)
        return speed - 1
    end

    function move(car::Car, boat::Boat)
        return slow(car.speed) + boat.speed + LIMIT
    end
    """

@testset "which thing a name means" begin
    @testset "what a definition defines" begin
        start = start_program(MOTION)
        @test isempty(get_errors(start))
        checked, edited = change(start, "set"; input = "function slow(value::Int)\n return value - 2\nend")
        @test count_parts(edited) == 1 && length(checked.program.contents) == length(start.program.contents)       # the same method
        @test count_parts(last(change(start, "set"; input = "function slow(value::Int)\n return value - 2\nend"))) == 1     # the same edit again, from the same program
        checked, edited = change(start, "set"; input = "function slow(car::Car)\n return car.speed - 2\nend")
        @test count_parts(edited) == 2                                                                             # a new method: its content and its place
        checked, edited = change(start, "set"; input = "function fast()\n return 9\nend")
        @test count_parts(edited) == 6                                                                             # also the name of a new function, and its number
        # The number decides, and a name with it is a new name.
        number = get_exact_name(start, "slow")[5:end]
        checked, edited = change(start, "set"; input = "function slower$number(speed::Int)\n return speed - 1\nend")
        @test count_parts(edited) == 1 && contains(show_thing(checked, "move(Car, Boat)"), "return slower(car.speed)")
        # A name that the compiler had before is a new name too.
        checked, edited = change(checked, "set"; input = "function slow$number(speed::Int)\n return speed - 1\nend")
        @test count_parts(edited) == 1 && contains(show_thing(checked, "move(Car, Boat)"), "return slow(car.speed)")
        number = get_exact_name(start, "Car.speed")[6:end]
        checked, edited = change(start, "set"; input = "struct Car\n pace$number::Int\nend")
        @test count_parts(edited) == 1 && contains(show_thing(checked, "move(Car, Boat)"), "return slow(car.pace) + boat.speed + LIMIT")
        # The old name before the number is no new name.
        checked, edited = change(start, "set"; input = "function $(get_exact_name(start, "slow"))(speed::Int)\n return speed - 3\nend")
        @test count_parts(edited) == 1 && show_thing(checked, "slow(Int)") == "function slow(speed::Int)\n    return speed - 3\nend"
        # Without the number, the struct has another field, and the old one is deleted.
        checked = set(start, "struct Car\n pace::Int\nend")
        @test get_errors(checked) == ["Car has no field speedₙ"]
        @test contains(show_thing(checked, "move(Car, Boat)"), "car.speed$number")
    end

    @testset "what a use means" begin
        # An argument or a variable comes before the things of the program.
        checked = set(start_program(MOTION), "function use(slow::Int)\n LIMIT = slow + 1\n return LIMIT\nend")
        text = show_thing(checked, "use(Int)")
        checked, _ = change(first(change(checked, "rename", "slow", "slower")), "rename", "LIMIT", "BOUND")
        @test isempty(get_errors(checked)) && show_thing(checked, "use(Int)") == text
        @test contains(show_thing(checked, "move(Car, Boat)"), "BOUND")
        # A name of a thing that a variable hides has its number.
        checked, _ = change(checked, "rename", "slower", "boat")
        number = get_exact_name(checked, "boat")[5:end]
        @test contains(show_thing(checked, "move(Car, Boat)"), "return boat$number(car.speed) + boat.speed + BOUND")
        # The type of the object decides the field. A use can come before its thing in a text.
        checked = start_program("function read(a::A, b::B, c::C)\n return a.x + b.x + c.a.x\nend\nstruct C\n a::A\nend\nstruct A\n x::Int\nend\nstruct B\n x::Int\nend")
        checked, _ = change(checked, "rename", "A.x", "y")
        @test isempty(get_errors(checked)) && contains(show_thing(checked, "read(A, B, C)"), "a.y + b.x + c.a.y")
        # A field keeps its thing when its object has another type, and then it has an error.
        checked = set(checked, "struct C\n a::B\nend")
        @test get_errors(checked) == ["B has no field yₙ"]
        @test contains(show_thing(checked, "read(A, B, C)"), "a.y + b.x + c.a.$(get_exact_name(checked, "A.y"))")
        checked = set(checked, replace(show_thing(checked, "read(A, B, C)"), r"y[₀-₉]+" => "x"))
        @test isempty(get_errors(checked)) && contains(show_thing(checked, "read(A, B, C)"), "a.y + b.x + c.a.x")
    end

    @testset "a use in code that never runs" begin
        text = "abstract type Shape end\nabstract type Round <: Shape end\nstruct Box <: Round\n size::Int\nend\n" *
               "function read(x::Round)\n if x isa Box\n  return x.size\n end\n return 0\nend"
        # The checker gives no object to the use, so a field keeps the thing that it has, and its text has the number.
        checked = set(start_program(text), "struct Box <: Shape\n size::Int\nend")
        @test isempty(get_errors(checked)) && contains(show_thing(checked, "read(Round)"), "return x.$(get_exact_name(checked, "Box.size"))\n")
        _, edited = change(checked, "set"; input = show_thing(checked, "read(Round)"))
        @test count_parts(edited) == 0
        # A new use stays a name until the code can run.
        checked = start_program(replace(text, "Box <: Round" => "Box <: Shape"))
        @test isempty(get_errors(checked)) && contains(show_thing(checked, "read(Round)"), "return x.size\n")
        checked, _ = change(set(checked, "struct Box <: Round\n size::Int\nend"), "rename", "Box.size", "width")
        @test isempty(get_errors(checked)) && contains(show_thing(checked, "read(Round)"), "return x.width\n")
    end

    @testset "the names in a closure and in a local function" begin
        # An argument of a closure is a variable only in the closure, and a name that no closure around it has means its thing.
        text = "function use(count::Int)\n    add(slow) = slow + LIMIT\n    run(count) do step\n        total = add(slow(step))\n        return total::Int\n    end\n    return each -> LIMIT + slow(each)\nend"
        checked = set(start_program(MOTION), text)
        number = get_exact_name(checked, "slow")[5:end]
        @test show_thing(checked, "use(Int)") == replace(text, "slow(" => "slow$number(")                          # a closure has a variable `slow`
        @test count_parts(last(change(checked, "set"; input = show_thing(checked, "use(Int)")))) == 0
        checked, _ = change(first(change(checked, "rename", "slow", "slower")), "rename", "LIMIT", "BOUND")
        @test show_thing(checked, "use(Int)") == replace(text, "slow(" => "slower(", "LIMIT" => "BOUND")
        # A new name that a variable of a closure or a local function has gets its number.
        for name in ("total", "each", "add")
            renamed, _ = change(checked, "rename", "slower", name)
            shown = show_thing(renamed, "use(Int)")
            @test shown == replace(text, "slow(" => "$name$number(", "LIMIT" => "BOUND")
            @test count_parts(last(change(renamed, "set"; input = shown))) == 0
        end
    end

    @testset "a struct before the elements of an array" begin
        checked = set(start_program(MOTION), "function list(car::Car)\n return [Car[car, car], Vector{Car}[Car[]][1], Vector{Car}(undef, 2)][end]\nend")
        checked, edited = change(checked, "rename", "Car", "Truck")
        @test count_parts(edited) == 1 && isempty(get_errors(checked))
        @test show_thing(checked, "list(Truck)") == "function list(car::Truck)\n    return [Truck[car, car], Vector{Truck}[Truck[]][1], Vector{Truck}(undef, 2)][end]\nend"
    end

    @testset "the type of a variable" begin
        checked = set(start_program(MOTION), "function give(car::Car)\n found::Union{Nothing,Car} = nothing\n found = car\n return found\nend")
        checked, edited = change(checked, "rename", "Car", "Truck")
        @test count_parts(edited) == 1 && isempty(get_errors(checked))
        @test show_thing(checked, "give(Truck)") == "function give(car::Truck)\n    found::Union{Nothing,Truck} = nothing\n    found = car\n    return found\nend"
    end

    @testset "the names in a text" begin
        text = "function use(count::Int)\n    return \"\$LIMIT of \$(slow(count) + LIMIT): \$count\"\nend"
        checked = set(start_program(MOTION), text)
        @test isempty(get_errors(checked)) && show_thing(checked, "use(Int)") == text
        checked, _ = change(first(change(checked, "rename", "slow", "slower")), "rename", "LIMIT", "BOUND")
        @test show_thing(checked, "use(Int)") == replace(text, "slow" => "slower", "LIMIT" => "BOUND")
        # A new name that a variable has gets its number, and the text reads back as the same program.
        renamed, _ = change(checked, "rename", "BOUND", "count")
        number = get_exact_name(renamed, "count")[6:end]
        shown = show_thing(renamed, "use(Int)")
        @test contains(shown, "slower(count) + count$number)") && startswith(shown, "function use(count::Int)\n    return \"\$") && !contains(shown, "BOUND")
        @test count_parts(last(change(renamed, "set"; input = shown))) == 0
    end

    @testset "the names in a type with braces, and those of the type parameters" begin
        text = """
            abstract type Item end

            struct Car <: Item
                speed::Int
            end

            struct Box{T<:Item}
                value::T
            end

            const Cars = Box{Car}

            function find(boxes::Vector{Box{T}}, other::S, ::Type{Car})::T where {T<:Item, S<:Vector{T}}
                found = Box{Car}(other)
                list = Box{Car}[]
                add = (value::Box{T}) -> T(value)
                is_known = hasmethod(find, Tuple{Car, Box{T}, Type{Car}})
                return found isa Box{<:Car} || T === Car || is_known
            end

            function Box{T}(value::T, car::Car) where {T<:Item}
                return Box{T}(value)
            end

            function Box{Car}(speed::Int)
                return Box{Car}(Car(speed))
            end

            struct Couple{A, B}
                first::A
                second::B

                function Couple(value, car::Car)
                    return new{typeof(value), Box{Car}}(value, Box{Car}(car))
                end
            end
            """
        # A new name of a type is in each place of it, and a type parameter is no thing.
        checked = start_program(text)
        @test show_thing(checked, "main.gl") == text
        slot = "find(Vector{Box{#1<:Item}}, Vector{#1}, Type{Car})"
        names = ["Car" => "Truck", "Box" => "Crate", "Item" => "Thing", "find" => "seek"]
        renamed = foldl((checked, (old, new)) -> first(change(checked, "rename", old, new)), names; init = checked)
        new_text(text) = replace(text, (Regex("\\b$old\\b") => new for (old, new) in names)...)
        @test show_thing(renamed, "main.gl") == new_text(text)
        for method in (slot, "Box{#1<:Item}(#1, Car)", "Box{Car}(Int)")
            @test show_thing(renamed, new_text(method)) == new_text(show_thing(checked, method))
        end
        # A variable hides a thing in the braces of `new`, where `typeof` names it.
        covered, _ = change(checked, "rename", "find", "value")
        shown = show_thing(covered, "Couple(Any, Car)")
        @test shown == show_thing(checked, "Couple(Any, Car)") && contains(shown, "new{typeof(value), Box{Car}}(value, ")
        @test count_parts(last(change(covered, "set"; input = shown))) == 0
        # A type parameter hides also the name before the braces, and the text leads back.
        covered, _ = change(checked, "rename", "Box", "T")
        shown = show_thing(covered, "T{#1<:Item}(#1, Car)")
        @test occursin(r"^function T[₀-₉]+\{T\}\(value::T, car::Car\) where \{T<:Item\}\n    return T[₀-₉]+\{T\}\(value\)\nend$", shown)
        @test count_parts(last(change(covered, "set"; input = shown))) == 0
        # A struct can have the name of a type that only the compiler makes, such as that of a closure.
        reading_text = text * "\nfunction read(box::Box{Car})\n    return 1\nend\n"
        for name in ("Closure", "Typeof", "Shared")
            named = start_program(replace(reading_text, "Box" => name))
            @test show_thing(named, "main.gl") == replace(reading_text, "Box" => name) && !any(contains(name), get_errors(named))
            @test show_thing(first(change(named, "rename", name, "Box")), "main.gl") == reading_text
        end
        # A thing with the name of a type parameter has its number where the type parameter hides it, and the text leads back.
        hidden, _ = change(checked, "rename", "Car", "T")
        number = get_exact_name(hidden, "T")[2:end]
        shown = show_thing(hidden, replace(slot, "Car" => "T"))
        @test shown == replace(show_thing(checked, slot), r"\bCar\b" => "T$number")
        @test count_parts(last(change(hidden, "set"; input = shown))) == 0
        @test contains(show_thing(hidden, "main.gl"), "const Cars = Box{T}\n")
        # Another name of a type parameter is an edit of the same method, and so is the other text of one slot.
        _, edited = change(checked, "set"; input = replace(show_thing(checked, slot), r"\bT\b" => "K", r"\bS\b" => "A"))
        @test count_parts(edited) == 1
        same = start_program("abstract type Item end\nfunction read(x::Item, list::Vector)\n return 1\nend")
        same, edited = change(same, "set"; input = "function read(x::A, list::Vector{B}) where {A<:Item, B}\n return 1\nend")
        @test count_parts(edited) == 1 && show_thing(same, "read(Item, Vector)") == "function read(x::A, list::Vector{B}) where {A<:Item, B}\n    return 1\nend"
        # Another limit is another method.
        @test count_parts(last(change(same, "set"; input = "function read(x::A, list::Vector{B}) where {A<:Item, B<:Item}\n return 1\nend"))) == 2
        # A deleted thing keeps its number in a limit and in braces, and `bind` puts another thing there.
        deleted, _ = change(checked, "delete", "Item")
        number = get_exact_name(checked, "Item")
        @test show_thing(deleted, replace(slot, "Item" => number)) == replace(show_thing(checked, slot), "Item" => number)
        bound, _ = change(set(deleted, "abstract type Base end"), "bind", number, "Base")
        @test show_thing(bound, replace(slot, "Item" => "Base")) == replace(show_thing(checked, slot), "Item" => "Base")
    end

    @testset "a struct in the type of an array" begin
        checked = set(start_program(MOTION), "function stop(cars::Vector{Car}, all::Vector{Vector{Car}})\n return length(cars) + cars[1].speed\nend\nfunction use(cars::Vector{Car}, all::Vector{Vector{Car}})\n return stop(cars, all)\nend")
        checked, edited = change(checked, "rename", "Car", "Truck")
        @test count_parts(edited) == 1 && isempty(get_errors(checked))
        @test startswith(show_thing(checked, "stop(Vector{Truck}, Vector{Vector{Truck}})"), "function stop(cars::Vector{Truck}, all::Vector{Vector{Truck}})")
        @test refuse(checked, "delete", "stop(Vector{Boat}, Vector{Vector{Truck}})") == "the program has no stop(Vector{Boat}, Vector{Vector{Truck}})"
        # The same types are the same method, also when the text has the number of the struct.
        number = get_exact_name(checked, "Truck")[6:end]
        checked, edited = change(checked, "set"; input = "function stop(list::Vector{Truck$number}, all::Vector{Vector{Truck}})\n return 1\nend")
        @test count_parts(edited) == 1 && show_thing(checked, "stop(Vector{Truck},Vector{Vector{Truck}})") == "function stop(list::Vector{Truck}, all::Vector{Vector{Truck}})\n    return 1\nend"
        checked, _ = change(checked, "delete", "Truck")
        @test "Truckₙ was deleted" in get_errors(checked)
        checked, _ = change(checked, "bind", "Truck$number", "Boat")
        @test isempty(filter(contains("Truck"), get_errors(checked))) && startswith(show_thing(checked, "use(Vector{Boat}, Vector{Vector{Boat}})"), "function use(cars::Vector{Boat}, all::Vector{Vector{Boat}})")
    end

    @testset "two things with one name" begin
        checked, _ = change(set(start_program(MOTION), "function fast(speed::Int)\n return speed + 1\nend"), "rename", "fast", "slow")
        use = "function use()\n return slow(1)\nend"
        @test refuse(checked, "set"; input = use) == "more than one thing has the name slow: slowₙ, slowₙ; write one of them, as `slowₙ`"
        @test refuse(checked, "delete", "slow") == "more than one thing has the name slow: slowₙ, slowₙ; write its number too"
        # Each use has its number now, and a text that says the number means this thing.
        text = show_thing(checked, "move(Car, Boat)")
        name = match(r"return (slow[₀-₉]+)\(car.speed\)", text)[1]
        @test count_parts(last(change(checked, "set"; input = text))) == 0
        checked = set(checked, replace(use, "slow" => name))
        checked, _ = change(checked, "rename", name, "slower")
        @test contains(show_thing(checked, "use()"), "return slower(1)") && contains(show_thing(checked, "move(Car, Boat)"), "slower(car.speed)")
        @test isempty(get_errors(checked))
        # Two fields of one struct.
        checked = set(start_program("struct P\n x::Int\n y::Int\nend\nfunction sum(p::P)\n return p.x + p.y\nend"), "function other(p::P)\n return p.y\nend")
        checked, _ = change(checked, "rename", "P.y", "x")
        @test length(unique(match.(r"x[₀-₉]+", split(show_thing(checked, "sum(P)"), '+')))) == 2
        @test refuse(checked, "set"; input = "function other(p::P)\n return p.x\nend") == "P has more than one field x: xₙ, xₙ"
        @test startswith(refuse(checked, "set"; input = "struct P\n x::Int\nend"), "more than one thing has the name x: xₙ, xₙ")
    end

    @testset "a method of a struct" begin
        # The method belongs to the thing of the struct, also when it stands before the struct in a text.
        method = "function Car(fast::Bool)\n return Car(1)\nend"
        for checked in (set(start_program(MOTION), method), start_program(method * "\n" * MOTION))
            @test isempty(get_errors(checked))
            @test length(Giulia.find_things(checked, "Car")) == 1
            @test show_thing(checked, "Car(Bool)") == "function Car(fast::Bool)\n    return Car(1)\nend"
            renamed = first(change(checked, "rename", "Car", "Auto"))
            @test show_thing(renamed, "Auto(Bool)") == "function Auto(fast::Bool)\n    return Auto(1)\nend"
            @test show_thing(renamed, "move(Auto, Boat)") == "function move(car::Auto, boat::Boat)\n    return slow(car.speed) + boat.speed + LIMIT\nend"
            # The struct goes with its methods.
            deleted = first(change(checked, "delete", "Car"))
            @test isempty(Giulia.find_things(deleted, "Car(Bool)")) && isempty(Giulia.find_things(deleted, "Car"))
        end
        # A method that makes the value with `new` stands inside its struct. One that does not stands after it, where Julia gives it the same meaning.
        inner = "struct Box\n    size::Int\n\n    function Box(text::String)\n        return new(ncodeunits(text))\n    end\nend"
        outer = "function Box(fast::Bool)\n    return Box(\"a\")\nend"
        checked = start_program(replace(inner, "\n\n" => "\n" * replace(outer, "\n" => "\n    ") * "\n"))
        @test isempty(get_errors(checked)) && show_thing(checked, "Box") == inner && show_thing(checked, "Box(Bool)") == outer
        @test Giulia.write_program(checked) == "# group main.gl\n\n" * inner * "\n\n" * outer * "\n"
        @test show_thing(checked, "Box(String)") == "function Box(text::String)\n    return new(ncodeunits(text))\nend"
        # `@noinline` stays before the method, and a new name of the struct is also the name of the method.
        checked = start_program(replace(inner, "function Box" => "@noinline function Box"))
        @test isempty(get_errors(checked)) && show_thing(checked, "Box") == replace(inner, "function Box" => "@noinline function Box")
        renamed = first(change(checked, "rename", "Box", "Crate"))
        @test show_thing(renamed, "Crate(String)") == "@noinline function Crate(text::String)\n    return new(ncodeunits(text))\nend"
        # A whole text keeps the method, and the next one without it deletes it.
        checked = start_program(MOTION * "\n" * method)
        @test show_thing(set(checked, MOTION * "\n" * method), "Car(Bool)") == show_thing(checked, "Car(Bool)")
        # While more than one thing changes, a new method can have the types of the method that goes away. The struct then has both, and its fields
        # come after them when the struct gets another content. A field has no slot, so it is no method with these types.
        before = start_program(MOTION * "\n" * method)
        after = set(first(change(before, "delete", "Car(Bool)")), "struct Car\n speed::Int\n size::Int\nend\nfunction Car(fast::Bool)\n return Car(1, 2)\nend")
        old_method, new_method = only(Giulia.find_things(before, "Car(Bool)")), only(Giulia.find_things(after, "Car(Bool)"))
        order = [new_method, only(Giulia.find_things(after, "Car")), old_method]
        changed = Giulia.find_changed_things(before.program, after.program)
        @test old_method != new_method && issubset(order, changed)
        questions = Giulia.use_program!(Giulia.Questions(), before.program)
        foreach(thing -> Giulia.set_thing!(questions.bound, after.program, thing), [order; collect(setdiff(changed, order))])
        Giulia.set_known!(questions, after.program, changed)
        Compiler.update_program!(questions.program)
        slot = only(filter(slot -> endswith(slot, "(Bool)"), keys(after.checks)))
        check = Giulia.make_check(questions, slot)
        @test isempty(check.errors) && check.result_type == after.checks[slot].result_type
    end

    @testset "a method of an abstract type" begin
        types = "abstract type Shape end\nstruct Round <: Shape\n size::Int\nend"
        set_whole(checked, text) = make_checked_program(Giulia.set_whole_text(checked, "# group main.gl\n\n" * text).program, checked)
        method = "function Shape(size::Int)\n return Round(size)\nend"
        use = "function use()\n return Shape(3).size\nend"
        for checked in (set(start_program(types * "\n" * use), method), start_program(method * "\n" * use * "\n" * types))
            @test isempty(get_errors(checked)) && length(Giulia.find_things(checked, "Shape")) == 1
            @test show_thing(checked, "Shape") == "abstract type Shape end"
            @test show_thing(checked, "Shape(Int)") == "function Shape(size::Int)\n    return Round(size)\nend"
            renamed = first(change(checked, "rename", "Shape", "Form"))
            @test isempty(get_errors(renamed)) && show_thing(renamed, "Form(Int)") == "function Form(size::Int)\n    return Round(size)\nend"
            @test contains(show_thing(renamed, "use()"), "Form(3).size") && contains(show_thing(renamed, "Round"), "Round <: Form")
            # The method goes away alone, and it goes with its type into another group and out of the program.
            deleted = first(change(checked, "delete", "Shape(Int)"))
            @test isempty(Giulia.find_things(deleted, "Shape(Int)")) && show_thing(deleted, "Shape") == "abstract type Shape end"
            moved = first(change(checked, "move", "Shape", "other.gl"))
            @test last(split(Giulia.write_program(moved), "# group other.gl\n\n")) == "abstract type Shape end\n\nfunction Shape(size::Int)\n    return Round(size)\nend\n"
            deleted = first(change(checked, "delete", "Shape"))
            @test isempty(Giulia.find_things(deleted, "Shape(Int)")) && isempty(Giulia.find_things(deleted, "Shape"))
        end
        # The type has no value of its own, so it has no default constructor and no `new`.
        checked = start_program(types * "\n" * use)
        @test get_errors(checked) == ["Shape has no method"]
        # A whole text keeps the method, and the next one without it deletes it. A text without the type keeps the method, as the method of a function.
        checked = start_program(types * "\n" * method)
        thing, type_thing = only(Giulia.find_things(checked, "Shape(Int)")), only(Giulia.find_things(checked, "Shape"))
        for text in (types * "\n" * method, method * "\n" * types)
            whole = set_whole(checked, text)
            @test only(Giulia.find_things(whole, "Shape(Int)")) == thing && only(Giulia.find_things(whole, "Shape")) == type_thing
        end
        whole = set_whole(checked, types)
        @test isempty(Giulia.find_things(whole, "Shape(Int)")) && only(Giulia.find_things(whole, "Shape")) == type_thing
        whole = set_whole(checked, "struct Round\n size::Int\nend\n" * method)
        @test isempty(get_errors(whole)) && !contains(Giulia.write_program(whole), "abstract type") && show_thing(whole, "Shape(Int)") == show_thing(checked, "Shape(Int)")
    end

    @testset "a constant that has a method in a program of an older version" begin
        checked = make_constant(start_program("function limit(x::Int)\n return x\nend\nconst OTHER = 1"), "limit", 3)
        try_save(checked) = try Giulia.get_saved_files(checked); "it is not refused" catch exception; exception isa EditException || rethrow(); hide_numbers(exception.message) end
        @test try_save(checked) == "no load could read these files, because the file `numbers` has no line for limit(Int); delete this definition, or write it again"
        deleted = first(change(checked, "delete", "limit(Int)"))
        @test try_save(deleted) == "it is not refused" && show_thing(deleted, "limit") == "const limit = 3"
    end

    # The program of `after`, where some things have the long numbers of things of `before`, as a merge of git in the file `numbers` can give them.
    function exchange_numbers(before, after, names)
        numbers = [only(Giulia.find_things(after, new_name)) => only(Giulia.find_things(before, name)) for (new_name, name) in names]
        move(text::String) = replace(text, numbers...)
        move(content::Giulia.Content) = Giulia.make_content(move(content.text))
        parts = (Dict(move(thing) => move(value) for (thing, value) in getfield(after.program, part)) for part in fieldnames(Giulia.Program)[2:end])
        return Giulia.Program(after.program.definitions, parts...), last.(numbers)
    end

    "The questions of a program after its things changed in an order. The other changed things come behind them."
    function change_things(before, program, order)
        changed = Giulia.find_changed_things(before.program, program)
        @test issubset(order, changed)
        questions = Giulia.use_program!(Giulia.Questions(), before.program)
        foreach(thing -> Giulia.set_thing!(questions.bound, program, thing), [order; collect(setdiff(changed, order))])
        Giulia.set_known!(questions, program, changed)
        Compiler.update_program!(questions.program)
        return questions.program
    end

    # The constant can get its content before the struct loses the field, and the compiler must then forget the field.
    @testset "a constant takes the long number of a field" begin
        before = start_program("struct Box\n size::Int\n more::Int\nend\nfunction area(x::Any)\n return x.size\nend")
        after = set(first(change(before, "set"; input = "struct Box\n more::Int\nend")), "const size = 5")
        program, (field,) = exchange_numbers(before, after, ["size" => "Box.size"])
        box = only(Giulia.find_things(before, "Box"))
        for order in ([field, box], [box, field])
            questions = change_things(before, program, order)
            name = Compiler.get_question!(questions, Compiler.ASK_FIELD_STRUCTS, Compiler.get_number!(questions.names, "size"))
            @test questions.answers.texts[questions.questions[name].answer] == ""
        end
    end

    # The constructor can lose its content last. The field `a` has then its slot already, and the field `b` is a function without one.
    @testset "a function takes the long number of a struct, and its method that of a field" begin
        before = start_program("struct Box\n a::Int\n b::Int\n function Box(x::Int)\n  return new(x, x)\n end\nend")
        after = start_program("function area(x::Int)\n return x + 7\nend\nfunction turn(x::Bool)\n return x\nend\nconst SIZE = 5")
        program, (box, method, other, constructor) = exchange_numbers(before, after, ["area" => "Box", "area(Int)" => "Box.a", "turn" => "Box.b", "SIZE" => "Box(Int)"])
        for order in ([method, other, constructor], [constructor, other, method])
            questions = change_things(before, program, order)
            @test contains(Compiler.get_input_text!(questions, Compiler.ASK_SOURCE, Compiler.get_number!(questions.names, "$box(Int)")), "7")
        end
    end

    @testset "a method of a function of the language" begin
        checked = start_program("""
            struct Color
                red::Int
            end

            mutable struct Stack
                items::Vector{Int}
            end

            function Base.length(stack::Stack)
                return length(stack.items)
            end

            function Base.:(==)(a::Color, b::Color)
                return a.red == b.red
            end

            function Base.:(==)(a::Stack, b::Stack)
                return length(a) == length(b)
            end

            function has_color(colors::Vector{Color}, color::Color)
                return length(colors) > 0 && colors[1] == color
            end
            """)
        @test isempty(get_errors(checked))
        text = "function Base.:(==)(a::Color, b::Color)\n    return a.red == b.red\nend"
        for reference in ("==(Color, Color)", "Base.:(==)(Color, Color)")
            @test show_thing(checked, reference) == text
        end
        for reference in ("length(Stack)", "Base.length(Stack)", "length", "Base.length")
            @test show_thing(checked, reference) == "function Base.length(stack::Stack)\n    return length(stack.items)\nend"
        end
        # Such a function has no number and no comment, because it is in each program.
        @test Giulia.use_things(bound -> hide_numbers(Compiler.list_things(bound, Compiler.find_things(bound, "=="))), checked) == "==(Color, Color), ==(Stack, Stack)"
        for reference in ("sqrt", "length(Color)", "Base.has_color", "<(Color, Color)", "Base.:(", "Base.", "Base.:(length")
            @test refuse(checked, "delete", reference) == "the program has no $reference"
        end
        # The method has one place in the program, and the function has none: no name, no number and no content.
        next, edited = change(checked, "set"; input = "function Base.:<(a::Color, b::Color)\n return a.red < b.red\nend")
        @test count_parts(edited) == 2 && isempty(get_errors(next))
        next, edited = change(next, "set"; input = "function Base.:<(first::Color, second::Color)\n return first.red > second.red\nend")
        @test count_parts(edited) == 1
        next, edited = change(next, "rename", "Color", "Paint")
        @test count_parts(edited) == 1 && show_thing(next, "==(Paint, Paint)") == replace(text, "Color" => "Paint")
        next, edited = change(next, "move", "==(Paint, Paint)", "paint.gl")
        @test count_parts(edited) == 4 && show_thing(next, "paint.gl") == replace(text, "Color" => "Paint") * "\n"
        next, _ = change(next, "delete", "==(Paint, Paint)")
        @test refuse(next, "delete", "==(Paint, Paint)") == "the program has no ==(Paint, Paint)"
        # The name alone means the method of the program, when it has only one.
        next, _ = change(checked, "delete", "length")
        @test refuse(next, "delete", "length") == "the program has no length" && get_errors(next) == ["length needs an array or a text, a gives Stack", "length needs an array or a text, b gives Stack"]
        for (arguments, message) in (
                ("rename", "length", "count") => "length is a method; its name is that of the function length",
                ("rename", "length(Stack)", "count") => "length(Stack) is a method; its name is that of the function length",
                ("rename", "has_color", "length") => "length is a function of the language",
                ("bind", "length", "has_color") => "no definition uses length itself, because it is a method",
                ("bind", "has_color", "length") => "length is a method, so a definition can not use it",
                ("delete", "==") => "more than one thing has the name ==: ==(Color, Color), ==(Stack, Stack)")
            @test startswith(refuse(checked, arguments...), message)
        end
        @test startswith(refuse(checked, "set"; input = "function length(stack::Stack)\n return 1\nend"), "`function length(stack::Stack)`: length is a function of the language; a method of it")
        @test startswith(refuse(checked, "set"; input = "function Base.length end"), "`function Base.length end`: write a method of a function of the language as")
        # A new form of the text gives the same program.
        @test show_thing(start_program(show_thing(checked, "main.gl")), "main.gl") == show_thing(checked, "main.gl")
    end

    @testset "the condition of a struct" begin
        checked = start_program("mutable struct List\n    items::Vector{Int}\n    count::Int\nend\n\n# The items in use.\nmaintains(List, list -> list.count <= length(list.items))\n")
        text = "# The items in use.\nmaintains(List, list -> list.count <= length(list.items))"
        @test isempty(get_errors(checked)) && all(reference -> show_thing(checked, reference) == text, ("maintains(List)", "maintains"))
        # A name of a type and a name of a field are no parts of the content, so a new name changes no condition.
        next, edited = change(checked, "rename", "List.count", "size")
        @test count_parts(edited) == 1 && show_thing(next, "maintains(List)") == replace(text, "count" => "size")
        next, edited = change(next, "rename", "List", "Stack")
        @test count_parts(edited) == 1 && show_thing(next, "maintains(Stack)") == replace(text, "count" => "size", "List" => "Stack")
        # A struct has one condition: a new text of it is an edit.
        next, edited = change(checked, "set"; input = "maintains(List, list -> 0 <= list.count)")
        @test count_parts(edited) == 1 && show_thing(next, "maintains(List)") == "maintains(List, list -> 0 <= list.count)"
        next, _ = change(checked, "delete", "maintains(List)")
        @test refuse(next, "delete", "maintains(List)") == "the program has no maintains(List)" && isempty(get_errors(next))
        next, _ = change(checked, "delete", "List")
        @test get_errors(next) == ["Listₙ was deleted"]
        for (arguments, message) in (
                ("rename", "maintains(List)", "count") => "maintains(List) is a method; its name is that of the function maintains",
                ("rename", "List", "maintains") => "`maintains` can not be a name here",
                ("bind", "List", "maintains") => "maintains is a method, so a definition can not use it")
            @test startswith(refuse(checked, arguments...), message)
        end
        @test show_thing(start_program(show_thing(checked, "main.gl")), "main.gl") == show_thing(checked, "main.gl")
    end

    @testset "the types for which a method has a code of its own" begin
        lines = "# The cells of the window.\nprecompile(peek, (Cell{Any},))\n\nprecompile(peek, (Cell{Int},))\n"
        checked = start_program("mutable struct Cell{T}\n    value::T\nend\n\nfunction peek(cell::Cell{T}) where {T}\n    return cell.value\nend\n\n" * lines)
        @test isempty(get_errors(checked)) && endswith(show_thing(checked, "main.gl"), "\nend\n\n" * lines)
        @test show_thing(checked, "precompile(peek, Cell{Any})") == "# The cells of the window.\nprecompile(peek, (Cell{Any},))"
        # The line names the function and the types, so a new name of one of them changes no line.
        next, edited = change(checked, "rename", "peek", "read")
        @test count_parts(edited) == 1 && endswith(show_thing(next, "main.gl"), replace(lines, "peek" => "read"))
        next, edited = change(next, "rename", "Cell", "Box")
        @test count_parts(edited) == 1 && isempty(get_errors(next)) && endswith(show_thing(next, "main.gl"), replace(lines, "peek" => "read", "Cell" => "Box"))
        # A line with another list is another definition, and the same list is the same one.
        next, edited = change(checked, "set"; input = "precompile(peek, (Cell{String},))")
        @test count_parts(edited) == 2 && endswith(show_thing(next, "main.gl"), lines * "\nprecompile(peek, (Cell{String},))\n")
        @test count_parts(last(change(checked, "set"; input = "precompile(peek, (Cell{ Int },))"))) == 0
        next, _ = change(checked, "delete", "precompile(peek, Cell{Any})")
        @test isempty(get_errors(next)) && endswith(show_thing(next, "main.gl"), "\nend\n\nprecompile(peek, (Cell{Int},))\n")
        next, _ = change(checked, "delete", "peek")
        @test get_errors(next) == ["peekₙ was deleted", "peekₙ was deleted"]
        next, _ = change(checked, "delete", "Cell")
        @test count(==("Cellₙ was deleted"), get_errors(next)) == 3
        for (arguments, message) in (
                ("rename", "precompile(peek, Cell{Any})", "count") => "precompile(peek, Cell{Any}) is a method; its name is that of the function precompile",
                ("rename", "peek", "precompile") => "`precompile` can not be a name here",
                ("delete", "precompile") => "more than one thing has the name precompile: precompile(peek, Cell{Any}), precompile(peek, Cell{Int})")
            @test startswith(refuse(checked, arguments...), message)
        end
        @test show_thing(start_program(show_thing(checked, "main.gl")), "main.gl") == show_thing(checked, "main.gl")
    end

    @testset "a line `precompile` that names a function" begin
        line = "precompile(apply, (typeof(increase), Cell{Int}))"
        checked = start_program("struct Cell{T}\n    value::T\nend\n\nfunction apply(compute::Function, cell::Cell{T}) where {T}\n    return compute(cell.value)\nend\n\n" *
                                "function increase(value::Int)\n    return value + 1\nend\n\n" * line * "\n\nprecompile(apply, (typeof(length), Cell{Int}))\n")
        @test isempty(get_errors(checked)) && show_thing(checked, "precompile(apply, typeof(increase), Cell{Int})") == line
        next, edited = change(checked, "rename", "increase", "grow")
        @test count_parts(edited) == 1 && isempty(get_errors(next)) && show_thing(next, "precompile(apply, typeof(grow), Cell{Int})") == replace(line, "increase" => "grow")
        next, _ = change(checked, "delete", "increase")
        @test get_errors(next) == ["increaseₙ was deleted"]
        next, _ = change(checked, "delete", "precompile(apply, typeof(increase), Cell{Int})")
        @test isempty(get_errors(next)) && !contains(show_thing(next, "main.gl"), "typeof(increase)") && contains(show_thing(next, "main.gl"), "typeof(length)")
        @test show_thing(start_program(show_thing(checked, "main.gl")), "main.gl") == show_thing(checked, "main.gl")
    end

    @testset "the type of a function names the function" begin
        text = "function insert(value)\n    return value\nend\n\nfunction change(::typeof(insert), values::Vector{typeof(insert)}, value)\n    return insert(value)\nend\n\n" *
               "struct Held\n    verb::Union{Nothing,typeof(<),typeof(insert)}\nend\n"
        checked = start_program(text)
        slot = "change(typeof(insert), Vector{typeof(insert)}, Any)"
        @test isempty(get_errors(checked)) && show_thing(checked, "main.gl") == text
        next, edited = change(checked, "rename", "insert", "add")
        @test count_parts(edited) == 1 && isempty(get_errors(next))
        @test show_thing(next, replace(slot, "insert" => "add")) == "function change(::typeof(add), values::Vector{typeof(add)}, value)\n    return add(value)\nend"
        @test contains(show_thing(next, "Held"), "verb::Union{Nothing,typeof(<),typeof(add)}")
        @test count_parts(last(change(next, "set"; input = show_thing(next, "Held")))) == 0
        # An argument with the name of the function hides it only in the body. So the text of the head has the number of the function, as for each name that a variable also has.
        checked = start_program("function insert(value)\n    return value\nend\n\nfunction change(::typeof(insert), insert)\n    return insert\nend")
        shown = show_thing(checked, "change(typeof(insert), Any)")
        @test hide_numbers(shown) == "function change(::typeof(insertₙ), insert)\n    return insert\nend"
        @test count_parts(last(change(checked, "set"; input = shown))) == 0
        # A name without a function is open until its function comes.
        checked = start_program("function change(::typeof(insert), value)\n    return value\nend")
        @test get_errors(checked) == ["there is no function insert"]
        checked = set(checked, "function insert(value)\n    return value\nend")
        @test isempty(get_errors(checked)) && contains(show_thing(checked, "change(typeof(insert), Any)"), "::typeof(insert)")
        # A new method is another one only when the function is another one.
        @test count_parts(last(change(checked, "set"; input = "function change(::typeof(insert), value)\n    return 1\nend"))) == 1
        @test count_parts(last(change(checked, "set"; input = "function change(::typeof(+), value)\n    return 1\nend"))) == 2
        next, _ = change(checked, "delete", "insert")
        @test get_errors(next) == ["insertₙ was deleted"]
        @test startswith(refuse(checked, "delete", "change(typeof(remove), Any)"), "the program has no change(typeof(remove), Any)")
    end

    @testset "a field of two structs is an error in both" begin
        start = start_program("struct Box\n size::Int\nend\nstruct Bag\n size::String\nend\nstruct Can\n size::Int\nend\nfunction read(value)\n return value.size\nend\n" *
                              "function test_read()\n return read(Box(1)) == 1\nend")
        describe(names...) = "size is a field of $(names[2]) too; define $(names[1]) or $(names[2]) again, and it gets a field of its own"
        get_shared_errors(checked) = filter(message -> contains(message, "is a field of"), get_errors(checked))
        pair = [describe("Box", "Bag"), describe("Bag", "Box")]
        @test isempty(get_errors(start))
        shared = share_field(start, "Bag", "size", "Box.size")
        @test get_shared_errors(shared) == pair
        # The field has one name in both, and the structs keep their errors.
        checked, _ = change(shared, "rename", "Box.size", "width")
        @test get_shared_errors(checked) == replace.(pair, "size" => "width") && contains(show_thing(checked, "Bag"), "width::String")
        # A new definition of one of them, also with the same text, gives it a field of its own.
        for name in ("Box", "Bag")
            checked = set(shared, show_thing(start, name))
            @test isempty(get_errors(checked)) && all(other -> show_thing(checked, other) == show_thing(start, other), ("Box", "Bag"))
            @test is_same(checked, make_checked_program(checked.program))
            checked, _ = change(shared, "delete", name)
            @test isempty(get_shared_errors(checked))
        end
        # Each of three structs names the other two.
        shared = share_field(shared, "Can", "size", "Box.size")
        @test get_shared_errors(shared) == sort!([describe(names...) for names in Iterators.product(("Box", "Bag", "Can"), ("Box", "Bag", "Can")) if !allequal(names)])
        @test is_same(shared, make_checked_program(shared.program))
        checked = set(shared, show_thing(start, "Can"))
        @test get_shared_errors(checked) == pair && is_same(checked, make_checked_program(checked.program))
    end

    @testset "a struct behind an address of C" begin
        # Its name stands in the type of a field, an argument, a variable, an array, a conversion and a call of C, and as a value.
        text = """
            struct Row
                next::Ptr{Row}
                size::Int32
            end

            function find_row(row::Ptr{Row}, places::Vector{Ptr{Row}})
                next = ccall((:next_row, LIBRARY), Ptr{Row}, (Ptr{Row}, Ptr{Ptr{Row}}), row, places)
                push!(places, Ptr{Row}(C_NULL))
                rows = Ptr{Row}[]
                push!(rows, next)
                return rows[1] == Ptr{Row}(C_NULL + 8) && typeof(rows) === Vector{Ptr{Row}}
            end
            """
        checked = start_program("const LIBRARY = \"librows.so\"\n" * text)
        rename(name) = replace(text, "Row}" => "$name}", "struct Row" => "struct $name")
        method(text) = chomp(last(split(text, "\n\n")))
        @test get_errors(checked) == []
        @test show_thing(checked, "find_row(Ptr{Row}, Vector{Ptr{Row}})") == method(text)
        renamed, edited = change(checked, "rename", "Row", "Line")
        @test count_parts(edited) == 1 && get_errors(renamed) == []
        shown = show_thing(renamed, "find_row(Ptr{Line}, Vector{Ptr{Line}})")
        @test show_thing(renamed, "Line") * "\n\n" * shown * "\n" == rename("Line")
        # The shown text leads back to the same program.
        @test count_parts(last(change(renamed, "set"; input = shown))) == 0
        # The struct goes away, so each use of it is an error.
        deleted, _ = change(checked, "delete", "Row")
        @test !isempty(get_errors(deleted)) && all(message -> contains(message, "Row"), get_errors(deleted))
    end

    @testset "a type parameter gets a limit that a type in braces does not fit" begin
        # The own method makes the call select its method in the run, so the program keeps a question about the default constructor of `Cell{Vector{Int}}`.
        write_cell(limit) = "struct Cell{T$limit}\n    value::Any\nend"
        checked = start_program(write_cell("") * "\n\nfunction Cell{Vector{Int}}(text::String)\n    return 1\nend\n\nfunction make(value)\n    return Cell{Vector{Int}}(value)\nend")
        @test isempty(get_errors(checked))
        limited, _ = change(checked, "set"; input = write_cell("<:Real"))
        @test get_errors(limited) == fill("T of Cell takes only a type below Real, and not Vector{Int}", 2)
        @test isempty(get_errors(set(limited, write_cell(""))))
    end

    @testset "a name that no thing has" begin
        checked = start_program("function use(a::Int)\n return add(a) + LATER + a.count\nend\nfunction other(p::Pair)\n return p.first\nend")
        @test length(get_errors(checked)) == 4
        # It gets its thing as soon as one exists. This is no edit of the agent, and nothing else changes.
        checked, edited = change(checked, "set"; input = "function add(a::Int)\n return a\nend")
        @test sort!([get_version_kind(edited, change) for change in edited.changes]) == ["bound"; fill("given", 6)]
        checked, edited = change(checked, "set"; input = "struct Pair\n first::Int\nend")
        @test contains(show_thing(checked, "other(Pair)"), "p.first")
        checked, _ = change(checked, "rename", "Pair.first", "one")
        @test contains(show_thing(checked, "other(Pair)"), "p.one")
        # A thing that gets this name by a rename is such a thing too.
        checked = set(checked, "const NOW = 1")
        checked, _ = change(checked, "rename", "NOW", "LATER")
        checked, _ = change(checked, "rename", "LATER", "THEN")
        @test contains(show_thing(checked, "use(Int)"), "add(a) + THEN + a.count")
        # Two things at one time are no answer, so the use waits.
        checked = start_program("function use()\n return LATER\nend\nconst A = 1\nconst B = 2")
        checked, _ = change(checked, "bind", "A", "B")                                       # changes nothing
        both = edit_program(checked, SEEDS()) do bound
            Compiler.rename_thing!(bound, "A", "LATER")
            Compiler.rename_thing!(bound, "B", "LATER")
        end
        checked = make_checked_program(both.program, checked)
        @test length(get_errors(checked)) == 1
        @test show_thing(checked, "use()") == "function use()\n    return LATER\nend"
    end

    @testset "a field that a use finds by its name" begin
        shapes = "abstract type Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Circle <: Shape\n size::Int\nend\n"
        checked = start_program(shapes * "function read_size(item::Shape)\n return item.size\nend\nfunction find(text::String)\n return Box(ncodeunits(text))\nend\n" *
                                "function use(text::String)\n item = find(text)\n return item.size\nend")
        @test isempty(get_errors(checked))
        get_thing(reference) = only(Giulia.find_things(checked, reference))
        get_content(reference) = checked.program.contents[get_thing(reference)].text
        get_result(reference) = checked.checks[Giulia.get_thing_slot(checked.program, get_thing(reference))].result_type
        "Do an edit, and count the methods whose body the compiler checks again."
        function count_checks!(command, parameters...; input = "")
            (; program) = Giulia.use_questions!(checked)
            empty!(program.computed)
            checked, _ = change(checked, command, parameters...; input)
            return count(question -> question.kind == Compiler.ASK_BODY, Giulia.use_questions!(checked).program.questions[program.computed])
        end
        # A use of one struct holds the number of the field. An open use keeps its name.
        @test contains(get_content("use(String)"), "item.var\"~") && contains(get_content("read_size(Shape)"), "item.size")
        # Another struct with the field reaches the use only when the type of the result changes.
        @test count_checks!("set"; input = "struct Ball <: Shape\n size::Int\nend") == 0
        @test (count_checks!("set"; input = "struct Point\n size::String\nend"), get_result("read_size(Shape)")) == (0, "Int")
        @test (count_checks!("set"; input = "struct Ball <: Shape\n size::String\nend"), get_result("read_size(Shape)")) == (1, "Any")
        # A new name of a field reaches no open use, so the use finds the fields that still have its name. The compiler has the answer for these fields.
        @test (count_checks!("rename", "Ball.size", "count"), get_result("read_size(Shape)")) == (0, "Int")
        @test count_checks!("rename", "Box.size", "width") == 0 && contains(show_thing(checked, "use(String)"), "item.width")
        @test (count_checks!("rename", "Circle.size", "width"), get_errors(checked)) == (1, ["a value of Shape can be no struct with a field size"])
        @test contains(show_thing(checked, "read_size(Shape)"), "return item.size")
        @test count_checks!("delete", "Ball") == 0
        checked = set(checked, "function read_size(item::Shape)\n return item.width\nend")
        @test isempty(get_errors(checked)) && get_result("read_size(Shape)") == "Int"
        # The use of a field of one struct in a union with `nothing` holds the number too.
        checked = set(checked, "function find(text::String)\n text == \"\" && return nothing\n return Box(ncodeunits(text))\nend")
        @test isempty(get_errors(checked)) && contains(get_content("use(String)"), "item.var\"~")
        # When the object can be of two structs, a use with a number has an error, until an agent writes it again.
        checked = set(checked, "function find(text::String)::Shape\n return Box(ncodeunits(text))\nend")
        @test get_errors(checked) == ["the use holds the field widthₙ of one struct, and item gives Shape; test the value with `isa` first, or write the name without its number"]
        checked = set(checked, "function use(text::String)\n item = find(text)\n return item.width\nend")
        @test isempty(get_errors(checked)) && contains(get_content("use(String)"), "item.width")
        # An open use whose object gets one struct holds the number from then on. This is no edit of the agent.
        checked, edited = change(checked, "set"; input = "function find(text::String)\n return Circle(ncodeunits(text))\nend")
        @test isempty(get_errors(checked)) && contains(get_content("use(String)"), "item.var\"~") && length(edited.given) == 1
        @test get_content("use(String)") != get_content("read_size(Shape)") && contains(get_content("read_size(Shape)"), "item.width")
    end

    @testset "a thing that was deleted" begin
        start = start_program(MOTION)
        number = get_exact_name(start, "slow")[5:end]
        checked, edited = change(start, "delete", "slow")
        @test get_errors(checked) == ["slowₙ was deleted"]
        # It comes back with its number. Another thing with its name is another thing.
        back = set(checked, "function slow$number(speed::Int)\n return speed - 1\nend")
        @test isempty(get_errors(back)) && back.keys == start.keys
        other = set(checked, "function slow(speed::Int)\n return speed - 1\nend")
        @test get_errors(other) == ["slowₙ was deleted"]
        @test contains(show_thing(other, "move(Car, Boat)"), "slow$number(car.speed)")
        bound, edited = change(other, "bind", "slow$number", "slow")
        # The old thing also loses its name and its number, because nothing uses it now.
        @test isempty(get_errors(bound)) && count_parts(edited) == 3
        @test contains(show_thing(bound, "move(Car, Boat)"), "return slow(car.speed)")
        @test refuse(bound, "bind", "slow$number", "slow") == "the program has no slowₙ"
        @test refuse(bound, "set"; input = "function use()\n return slow$number(1)\nend") == "there is no thing with the number of slowₙ"
        # A refused edit gives nothing back.
        gone = first(change(start, "delete", "LIMIT"))
        @test startswith(refuse(gone, "set"; input = "const $(get_exact_name(start, "LIMIT")) = 1\nconst Car = 1"), "Car is a struct")
        gone = set(gone, "const OTHER = 1")
        @test is_same(gone, make_checked_program(gone.program))
        # A field goes with its struct, and it is bound again in the same way.
        checked = set(checked, "struct Boat\n size::Int\nend")
        field = match(r"speed[₀-₉]+", show_thing(checked, "move(Car, Boat)")).match
        for input in ("const $field = 1", "function use()\n return $field\nend")
            @test refuse(checked, "set"; input) == "speedₙ is a field"
        end
        @test refuse(checked, "set"; input = "struct Boat\n Car$number::Int\nend") == "Carₙ is no field of this struct"
        checked, _ = change(checked, "bind", field, "Boat.size")
        @test contains(show_thing(checked, "move(Car, Boat)"), "+ boat.size +")
    end
end

@testset "a new name" begin
    # A wrong use of each kind, and an error in a struct. Their answers read whether the program has the thing, and not its name.
    wrong_uses = """
        const LIMIT = 100
        struct Car
            speed::Int
        end
        struct Box
            limit::LIMIT
        end
        function slow(speed::Int)
            return speed - 1
        end
        function empty end
        function call_constant()
            return LIMIT(1)
        end
        function call_type()
            return slow(true)
        end
        function call_empty()
            return empty()
        end
        function use_function()
            return slow
        end
        function take_constant(limit::LIMIT)
            return 1
        end
        function read_field(car::Car)
            return car.speed + gone()
        end
        function gone()
            return 1
        end
        """
    checked, _ = change(start_program(wrong_uses), "delete", "gone")
    "The questions that a new name makes the compiler answer again, without those about the name alone and about the compiler."
    function count_answers(name, new_name)
        (; program) = Giulia.use_questions!(checked)
        empty!(program.computed)
        checked, _ = change(checked, "rename", name, new_name)
        return count(question -> !(question.kind in (Compiler.ASK_NAME_ROLE, Compiler.ASK_COMPILER_PARTS)), program.questions[program.computed])
    end
    @test [count_answers(name, "new_$(replace(name, "Car." => ""))") for name in ("LIMIT", "Car.speed", "Car", "Box", "slow", "empty", "call_constant", "read_field")] == zeros(Int, 8)
    @test get_errors(checked) == ["goneₙ was deleted", "new_LIMIT is no function", "new_LIMIT is no type", "new_LIMIT is no type", "new_empty has no method",
                                  "there is no new_slow(Bool); new_slow exists as new_slow(Int)"]
    # A test has rules of its own. The check of the body of a method without an argument reads whether its name is that of a test, and so does
    # the answer about the method, because a test declares that it has no effect outside of the program.
    @test count_answers("call_type", "test_type") == 2
    # The block of methods for a call of a type with an open value reads whether Julia has more constructors for the name, and not the name.
    checked = start_program("struct Pack{T}\n item::T\nend\nfunction pack_open(item)\n return Pack{Int}(item)\nend")
    slot = "methods $(only(Giulia.find_things(checked, "Pack"))){Int}(Any)"
    function read_block(checked)
        (; program) = Giulia.use_questions!(checked)
        name = Compiler.get_number!(program.names, slot)
        Compiler.find_answer!(program, Compiler.get_question!(program, Compiler.ASK_CODE, name))
        return Compiler.ask(program, Compiler.ASK_CODE, name)
    end
    block = read_block(checked)
    @test isempty(find_name_readers(checked))
    @test read_block(first(change(checked, "rename", "Pack", "Parcel"))) == block
    @test read_block(first(change(checked, "rename", "Pack", "Set"))) != block
end

@testset "the parts of a method with conditions" begin
    method = """
        function get_share(part::Int, whole::Int)
            requires(0 <= part && part <= whole)
            provides(share -> 0 <= share && share <= LIMIT)
            return part * LIMIT ÷ whole
        end"""
    parts(edited) = sort!([change.part for change in edited.changes])
    start = start_program("const LIMIT = 100\n\n" * method)
    thing = only(Giulia.find_things(start, "get_share(Int, Int)"))
    @test show_thing(start, "get_share(Int, Int)") == method
    # The content holds no condition, and a condition names an argument by its place.
    @test !contains(start.program.contents[thing].text, "requires") && !contains(start.program.contents[thing].text, "provides")
    @test start.program.requires[thing] == "    requires(0 <= var\"#1\" && var\"#1\" <= var\"#2\")"
    @test startswith(start.program.provides[thing], "    provides(share -> 0 <= share && share <= var\"~")
    @test isempty(change(start, "set"; input = method)[2].changes)
    # Each edit of the table of the plan gives a new version to the parts that the table says.
    edit_parts(old, new) = parts(change(start, "set"; input = replace(method, old => new))[2])
    @test edit_parts("part * LIMIT", "LIMIT * part") == [Giulia.PART_CONTENT]
    @test edit_parts("share <= LIMIT", "share < LIMIT") == [Giulia.PART_PROVIDES]
    @test edit_parts("    requires(0 <= part && part <= whole)\n", "") == [Giulia.PART_REQUIRES]
    @test edit_parts("    requires(", "    # what the caller gives\n    requires(") == [Giulia.PART_REQUIRES]
    @test edit_parts("part", "piece") == [Giulia.PART_CONTENT]
    # A comment above a condition belongs to its part, also a comment of two lines with a quote in it.
    noted = set(start, replace(method, "    requires(" => "    #= what the \"caller\n    gives =#\n    requires("))
    shown = show_thing(noted, "get_share(Int, Int)")
    @test contains(shown, "    # what the \"caller\n    # gives\n    requires(0 <= part && part <= whole)\n") && isempty(change(noted, "set"; input = shown)[2].changes)
    renamed, edited = change(start, "rename", "LIMIT", "CAP")
    @test parts(edited) == [Giulia.PART_NAME]
    @test show_thing(renamed, "get_share(Int, Int)") == replace(method, "LIMIT" => "CAP")
    # A method without a body can have conditions. A use in a condition is a use of the method, so a deleted thing gives the method an error.
    empty = "function check(part::Int)\n    requires(part <= LIMIT)\nend"
    @test show_thing(set(start, empty), "check(Int)") == empty
    deleted, _ = change(set(start_program("const LIMIT = 100"), empty), "delete", "LIMIT")
    @test get_errors(deleted) == ["LIMITₙ was deleted"]
end

@testset "a condition names a type parameter by its place" begin
    method = """
        function get_first(list::Vector{T}, other::S) where {T, S<:Vector{T}}
            requires(list[1] isa T)
            provides(found -> found isa Union{Nothing,T} && Box{T} === S)
            declares(ends(measure = T(other)))
            return list[1]
        end"""
    parts(edited) = sort!([change.part for change in edited.changes])
    start = start_program("struct Box\n size::Int\nend\n" * method)
    slot = "get_first(Vector{#1}, Vector{#1})"
    thing = only(Giulia.find_things(start, slot))
    @test show_thing(start, slot) == method
    @test start.program.requires[thing] == "    requires(var\"#1\"[1] isa var\"#T1\")"
    @test replace(start.program.provides[thing], r"~\w+" => "~N") == "    provides(found -> found isa Union{Nothing,var\"#T1\"} && var\"~N\"{var\"#T1\"} === var\"#T2\")"
    @test start.program.declares[thing] == "    declares(ends(measure = var\"#T1\"(var\"#2\")))"
    @test isempty(change(start, "set"; input = method)[2].changes)
    edit_parts(changes...) = parts(change(start, "set"; input = replace(method, changes...))[2])
    @test edit_parts(r"\bT\b" => "K") == [Giulia.PART_CONTENT]                      # another name of the type parameter
    @test edit_parts(r"\bT\b" => "K", r"\bS\b" => "T") == [Giulia.PART_CONTENT]
    @test edit_parts("list[1] isa T" => "list[1] isa S") == [Giulia.PART_REQUIRES]
    @test edit_parts("Nothing,T" => "Nothing,S") == [Giulia.PART_PROVIDES]
    @test edit_parts("measure = T" => "measure = S") == [Giulia.PART_DECLARES]
    renamed, edited = change(start, "rename", "Box", "Crate")
    @test parts(edited) == [Giulia.PART_NAME] && show_thing(renamed, slot) == replace(method, "Box" => "Crate")

    # The types of the exceptions that can leave a method are uses, and a type parameter among them has its place.
    method = "function fail(x::T) where {T<:Exception}\n    declares(throws(T, Box{T}, Box))\n    throw(x)\nend"
    start = start_program("struct Box\n size::Int\nend\n" * method)
    slot = "fail(Exception)"
    @test show_thing(start, slot) == method
    @test replace(start.program.declares[only(Giulia.find_things(start, slot))], r"~\w+" => "~N") ==
          "    declares(throws(var\"#T1\", var\"~N\"{var\"#T1\"}, var\"~N\"))"
    @test parts(change(start, "set"; input = replace(method, r"\bT\b" => "K"))[2]) == [Giulia.PART_CONTENT]
    @test show_thing(change(start, "rename", "Box", "Crate")[1], slot) == replace(method, "Box" => "Crate")
    @test show_thing(change(start, "rename", "Box", "T")[1], slot) == replace(method, r"\bBox\b" => "T$(get_exact_name(change(start, "rename", "Box", "T")[1], "T")[2:end])")
end

@testset "the `declares` of a method is a part of its own" begin
    method = """
        function get_share(part::Int, whole::Int)
            requires(0 <= part && part <= whole)
            # the part gets small
            declares(terminates(decreases = part + LIMIT))
            return part * LIMIT ÷ whole
        end"""
    parts(edited) = sort!([change.part for change in edited.changes])
    start = start_program("const LIMIT = 100\n\n" * method)
    thing = only(Giulia.find_things(start, "get_share(Int, Int)"))
    @test show_thing(start, "get_share(Int, Int)") == method
    # The content holds no declaration. A declaration names an argument by its place and a thing by its number, and its comment belongs to it.
    @test !contains(start.program.contents[thing].text, "declares") && !contains(start.program.requires[thing], "declares")
    @test startswith(start.program.declares[thing], "    # the part gets small\n    declares(terminates(decreases = var\"#1\" + var\"~")
    @test isempty(change(start, "set"; input = method)[2].changes)
    # No fact takes a declaration, so each one is an error of its method.
    @test get_errors(start) == ["`terminates` is no fact that a method can declare"]
    edit_parts(old, new) = parts(change(start, "set"; input = replace(method, old => new))[2])
    @test edit_parts("part + LIMIT", "part") == [Giulia.PART_DECLARES]
    @test edit_parts("    # the part gets small\n    declares(terminates(decreases = part + LIMIT))\n", "") == [Giulia.PART_DECLARES]
    @test edit_parts("part * LIMIT", "LIMIT * part") == [Giulia.PART_CONTENT]
    @test edit_parts("part <= whole", "part < whole") == [Giulia.PART_REQUIRES]
    @test edit_parts("whole", "total") == [Giulia.PART_CONTENT]
    @test edit_parts("the part gets", "the share gets") == [Giulia.PART_DECLARES]
    without = set(start, replace(method, "    # the part gets small\n    declares(terminates(decreases = part + LIMIT))\n" => ""))
    @test !haskey(without.program.declares, thing) && isempty(get_errors(without))
    # A use in a declaration is a use of the method: a new name of the thing is in the text, and a deleted thing gives the method an error.
    renamed, edited = change(start, "rename", "LIMIT", "CAP")
    @test parts(edited) == [Giulia.PART_NAME]
    @test show_thing(renamed, "get_share(Int, Int)") == replace(method, "LIMIT" => "CAP")
    only_declared = "function check(part::Int)\n    declares(terminates(decreases = LIMIT))\n    return part\nend"
    deleted, _ = change(set(start_program("const LIMIT = 100"), only_declared), "delete", "LIMIT")
    @test get_errors(deleted) == ["LIMITₙ was deleted", "`terminates` is no fact that a method can declare"]
    # The name of a fact and the name of a value are no names of things.
    named = set(start_program("const terminates = 1\nconst decreases = 2"), "function check(part::Int)\n    declares(terminates(decreases = part))\n    return part\nend")
    @test named.program.declares[only(Giulia.find_things(named, "check(Int)"))] == "    declares(terminates(decreases = var\"#1\"))"
    # A value without a name is a use too: an argument by its place, and a field with its struct by their numbers. So a new name of the
    # struct or of the field is in the text.
    count = "function count!(counter::Counter)\n    declares(writes(counter, Counter.total))\n    counter.total = 1\n    return counter\nend"
    counted = start_program("mutable struct Counter\n    total::Int\nend\n\n" * count)
    @test isempty(get_errors(counted)) && show_thing(counted, "count!(Counter)") == count
    @test replace(counted.program.declares[only(Giulia.find_things(counted, "count!(Counter)"))], r"~[a-z0-9]+" => "~N") ==
          "    declares(writes(var\"#1\", var\"~N\".var\"~N\"))"
    renamed = first(change(first(change(counted, "rename", "Counter.total", "sum")), "rename", "Counter", "Tally"))
    @test isempty(get_errors(renamed)) && show_thing(renamed, "count!(Tally)") == replace(count, "Counter" => "Tally", "total" => "sum")
    without_field = set(counted, "mutable struct Counter\n    count::Int\nend")
    @test "Counter has no field totalₙ" in get_errors(without_field)
    # The struct goes away, so the field of the declaration names no field of a struct. The shown text keeps the number of the field, and
    # it leads back to the same program.
    method = only(Giulia.find_things(counted, "count!(Counter)"))
    without_struct, _ = change(counted, "delete", "Counter")
    shown = Giulia.show_text(without_struct, method)
    @test occursin(r"\.total[₀-₉]+\)", shown)
    @test isempty(Giulia.edit_program(Giulia.make_edit("set", String[], shown), without_struct).changes)
end

@testset "the `keeps` of a method is a part of its own, and a set of restrictions is a thing" begin
    method = """
        function get_share(part::Int, whole::Int)
            requires(0 <= part && part <= whole)
            declares(ends(measure = part))
            # the smaller language
            keeps(Algorithm, !writes)
            return part * 100 ÷ whole
        end"""
    parts(edited) = sort!([change.part for change in edited.changes])
    start = start_program("const Algorithm = restrictions(!outside_effect)\n\n" * method)
    thing = only(Giulia.find_things(start, "get_share(Int, Int)"))
    @test show_thing(start, "get_share(Int, Int)") == method
    @test !contains(start.program.contents[thing].text, "keeps") && !contains(start.program.declares[thing], "keeps")
    @test replace(start.program.keeps[thing], r"~[a-z0-9]+" => "~N") == "    # the smaller language\n    keeps(var\"~N\", !writes)"
    @test isempty(change(start, "set"; input = method)[2].changes) && isempty(get_errors(start))
    edit_parts(old, new) = parts(change(start, "set"; input = replace(method, old => new))[2])
    @test edit_parts(", !writes", "") == edit_parts("smaller", "small") == [Giulia.PART_KEEPS]
    @test edit_parts("    # the smaller language\n    keeps(Algorithm, !writes)\n", "") == [Giulia.PART_KEEPS]
    @test edit_parts("part * 100", "100 * part") == [Giulia.PART_CONTENT] && edit_parts("measure = part", "measure = whole") == [Giulia.PART_DECLARES]
    # An argument with the name of a word changes nothing in the part.
    named = set(start, replace(method, "part" => "ends"))
    @test named.program.keeps[thing] == start.program.keeps[thing] && show_thing(named, "get_share(Int, Int)") == replace(method, "part" => "ends")
    # A type parameter with the name of a word changes nothing either.
    generic = "function hold(value::ends)::ends where {ends}\n    keeps(Algorithm, ends)\n    return value\nend"
    held = set(start, generic)
    @test show_thing(held, "hold(Any)") == generic && isempty(change(held, "set"; input = generic)[2].changes)
    @test replace(held.program.keeps[only(Giulia.find_things(held, "hold(Any)"))], r"~[a-z0-9]+" => "~N") == "    keeps(var\"~N\", ends)"
    @test isempty(get_errors(held))
    # A set has uses as each other thing: a new name is in the text, and each method that keeps a deleted set gets an error.
    renamed, edited = change(start, "rename", "Algorithm", "Computation")
    @test parts(edited) == [Giulia.PART_NAME] && show_thing(renamed, "get_share(Int, Int)") == replace(method, "Algorithm" => "Computation")
    @test get_errors(first(change(start, "delete", "Algorithm"))) == ["Algorithmₙ was deleted"]
    outer = set(start, "const Query = restrictions(Algorithm, ends)")
    @test get_errors(first(change(outer, "delete", "Algorithm"))) == ["Algorithmₙ was deleted", "Algorithmₙ was deleted"]
    @test contains(show_thing(first(change(outer, "rename", "Algorithm", "Computation")), "Query"), "restrictions(Computation, ends)")
    @test get_errors(set(start, "const Algorithm = 1")) == ["Algorithm is no set of restrictions"]
    # A word of the language is no name of a set, and a variable with the name of a set gives the set its number in the text.
    @test_throws "`ends` is a restriction of the language, so it can not be the name of a set" change(start, "rename", "Algorithm", "ends")
    @test_throws "`condition` is a set of the language, so it can not be the name of a set" change(start, "rename", "Algorithm", "condition")
    @test isempty(get_errors(first(change(start_program("const Limit = 1"), "rename", "Limit", "ends"))))
    hidden = set(start, replace(method, "whole" => "Computation"))
    hidden = first(change(hidden, "rename", "Algorithm", "Computation"))
    shown = Giulia.show_text(hidden, thing)
    @test occursin(r"keeps\(Computation[₀-₉]+, !writes\)", shown)
    @test isempty(Giulia.edit_program(Giulia.make_edit("set", String[], shown), hidden).changes) && isempty(get_errors(hidden))
end

@testset "the line of a function has the set of the function" begin
    line = "# The size of a shape.\nkeeps(area, Algorithm, !writes)"
    method = "function area(size::Int)\n    return size * size\nend"
    parts(edited) = sort!([change.part for change in edited.changes])
    start = start_program("const Algorithm = restrictions(!outside_effect)\n\n$line\n\n$method")
    thing = only(Giulia.find_things(start, "area"))
    show_line(checked) = Giulia.show_text(checked, thing)
    @test show_line(start) == line && isempty(get_errors(start))
    @test replace(start.program.contents[thing].text, r"~[a-z0-9]+" => "~N") == "# The size of a shape.\nfunction var\"~N\" end"
    @test replace(start.program.keeps[thing], r"~[a-z0-9]+" => "~N") == "    keeps(var\"~N\", !writes)"
    # The set and the comment are parts of their own, and a method changes neither.
    @test isempty(change(start, "set"; input = line)[2].changes) && isempty(change(start, "set"; input = method)[2].changes)
    @test parts(change(start, "set"; input = replace(line, ", !writes" => ""))[2]) == [Giulia.PART_KEEPS]
    @test parts(change(start, "set"; input = replace(line, "size" => "area"))[2]) == [Giulia.PART_CONTENT]
    other, edited = change(start, "set"; input = "function area(size::Float64)\n    return size * size\nend")
    @test show_line(other) == line && !(thing in [change.thing for change in edited.changes])
    # The line without the set takes the set away, and a line with a set gives a function one.
    without, edited = change(start, "set"; input = "# The size of a shape.\nfunction area end")
    @test parts(edited) == [Giulia.PART_KEEPS] && show_line(without) == "# The size of a shape.\nfunction area end"
    @test parts(change(without, "set"; input = line)[2]) == [Giulia.PART_KEEPS]
    # A set has the line as its use: a new name is in the line, and the line has the error about a deleted set.
    renamed = first(change(first(change(start, "rename", "Algorithm", "Computation")), "rename", "area", "surface"))
    @test show_line(renamed) == replace(line, "Algorithm" => "Computation", "area" => "surface") && isempty(get_errors(renamed))
    @test get_errors(first(change(start, "delete", "Algorithm"))) == ["Algorithmₙ was deleted"]
    @test get_errors(set(start, "keeps(area, Absent)")) == ["there is no restriction and no set Absent"]
    @test get_errors(set(start, "const Algorithm = 1")) == ["Algorithm is no set of restrictions"]
    # A struct and a type have no set.
    @test contains(refuse(set(start, "struct Box\n    size::Int\nend"), "set"; input = "keeps(Box, ends)"), "Box is a struct, and the text has a function with this name")
end

@testset "a second method takes the calls that give a type parameter no type" begin
    # `find_rest(Missing)` gives `T` no type. The first method uses `T`, so the program needs the second method for this call.
    first_method, second_method = "function find_rest(::Type{Union{Missing,T}}) where {T}\n    return T\nend", "function find_rest(::Type{Missing})\n    return Union{}\nend"
    get_warnings(checked) = [warning.message for (slot, check) in checked.checks if check isa Giulia.FunctionCheck for warning in Giulia.describe_warnings(checked, slot)]
    lost = ["a call can leave T without a type, and this place uses it, so the run can stop there; `@isdefined(T)` says whether it has one"]
    alone = start_program(first_method)
    @test get_warnings(alone) == lost && isempty(get_errors(alone))
    both = set(alone, second_method)
    @test isempty(get_warnings(both)) && isempty(get_warnings(start_program("$second_method\n\n$first_method\n")))
    @test get_warnings(first(change(both, "delete", "find_rest(Type{Missing})"))) == lost
end

@testset "the commands" begin
    @testset "each edit of the table of the plan" begin
        with_server() do server
            "Do edits of the example, and return the new versions in the store, the functions that the compiler checks again, those that compile, and the tests that run."
            function count_work(edits...)
                known = get(server.branches, "main", nothing)
                known === nothing || empty!(known.checked.questions.program.computed)
                answers = join(ask_good(arguments...; input) for (arguments, input) in edits)
                rows = Giulia.run_query!(server.store.database, "SELECT 1 FROM changes WHERE program = ?", get_program_number(server.store, "main"))
                report = run_branch_tests!(server, "main")
                (; questions) = report.checked
                # Most edits run the tests, and after `rename` and `move` `run_branch_tests!` does it.
                find_work(name) = length(getfield(report, Symbol(name))) + sum(parse(Int, found[1]) for found in eachmatch(Regex("\"$(name)_count\": (\\d+)"), answers); init = 0)
                return length(rows), count(question -> question.kind == Compiler.ASK_BODY, questions.program.questions[questions.program.computed]), find_work("compiled"), find_work("ran")
            end
            ask_good(arguments...; input = "") = (answer = ask_server(server, arguments...; input); answer.is_good || error(answer.text); answer.text)
            edit(arguments...; input = "") = (arguments, input)
            wrap = String(match(r"function wrap.*?\nend\n"s, EXAMPLE).match)
            # A struct; its two fields; 7 functions with a method each; a group. A method has no name and no short number, and a group and a field have no
            # place. The compiler checks 4 functions two times: first to find the things that their fields mean, and then with the numbers of these.
            @test count_work(edit("set", "main"; input = EXAMPLE)) == (4 + 2 * 2 + 7 * 6 + 3, 7 + 4, 7, 4)
            @test count_work(edit("rename", "main", "wrap", "turn")) == (1, 0, 0, 0)
            @test count_work(edit("rename", "main", "State.speed", "velocity")) == (1, 0, 0, 0)
            @test count_work(edit("rename", "main", "State", "Body")) == (1, 0, 0, 0)
            @test count_work(edit("set", "main"; input = "function turn(place::Int)\n    if place < 100\n        return place\n    else\n        return 0\n    end\nend")) == (1, 1, 0, 0)
            @test count_work(edit("set", "main"; input = "# The state.\nstruct Body\n    position::Int\n    velocity::Int\nend")) == (1, 0, 0, 0)
            ask_good("set", "main", "motion.gl"; input = "const LIMIT = 100")
            @test count_work(edit("move", "main", "Body", "motion.gl")) == (1, 0, 0, 0)
            @test count_work(edit("move", "main", "turn", "motion.gl", "LIMIT")) == (2, 0, 0, 0)
            ask_good("rename", "main", "turn", "wrap")
            number = get_exact_name(get_checked_program(server.store, "main"), "wrap")[5:end]
            ask_good("delete", "main", "wrap")
            @test length(run_branch_tests!(server, "main").obstacles) == 3
            @test count_work(edit("set", "main"; input = replace(wrap, "wrap" => "wrap$number"))) == (4, 0, 0, 0)
            ask_good("delete", "main", "wrap")
            @test count_work(edit("set", "main"; input = wrap)) == (6, 1, 0, 0)
            @test length(run_branch_tests!(server, "main").obstacles) == 3
            @test count_work(edit("bind", "main", "wrap$number", "wrap"))[[1, 4]] == (4, 3)                    # `advance`, `test_wrap`, the old name and its number
            # A test is a function whose name says so, so the compiler checks such a function again.
            @test count_work(edit("rename", "main", "test_wrap", "check_wrap")) == (1, 1, 0, 0)
            @test length(run_branch_tests!(server, "main").results) == 3
            @test count_work(edit("rename", "main", "check_wrap", "test_again")) == (1, 0, 0, 0)               # its result is kept
            # An edit names a program in the history of the branch.
            number = get_program_number(server.store, "main")
            for arguments in (["set"], ["rename", "wrap", "w"], ["delete", "wrap"], ["move", "wrap", "main.gl"], ["bind", "wrap", "advance"])
                for from in (string(number + 1), "0", "-1", "wrap", "")
                    answer = Giulia.answer_request!(server, [arguments[1]; "main"; "--from"; from; arguments[2:end]], "const C = 1")
                    @test !answer.is_good && answer.text == """{"error": "the history of the branch main has no program $from; read the program again"}\n"""
                end
                @test Giulia.answer_request!(server, [arguments[1]; "main"; arguments[2:end]], "const C = 1").text == Giulia.write_usage(arguments[1])
            end
            @test get_program_number(server.store, "main") == number
        end
    end

    @testset "what is refused" begin
        checked = set(set(start_program(MOTION), "function slow(car::Car)\n return car.speed\nend"), "# The motion.\n\nconst STEP = 1", "motion.gl")
        checked, _ = change(checked, "delete", "LIMIT")
        limit = match(r"LIMIT[₀-₉]+", show_thing(checked, "move(Car, Boat)")).match
        wrong_names = ["1a" => "`1a` is no name", "a b" => "`a b` is no name", "" => "`` is no name", "end" => "`end` is a word of the language, so it can not be a name",
                       "slow₄₁₂" => "`slowₙ` is no name", "~k3f9a2m7qd" => "`~k3f9a2m7qd` is no name", "a.b" => "`a.b` is no name", "__" => "`__` can not be a name",
                       "Int" => "Int is a type of the language", "push!" => "push! is a function of the language"]
        for (name, message) in wrong_names
            @test startswith(refuse(checked, "rename", name in ("Int",) ? "Car" : "slow", name), message)
        end
        refusals = [
            ("rename", "nothing_at_all", "a") => "the program has no nothing_at_all",
            ("rename", "slow(Int)", "a") => "slow(Int) is a method; its name is that of the function slowₙ",
            ("rename", "motion.gl", "motion") => "`motion` is no name of a group, such as `motion.gl` or `model/motion.gl`",
            ("rename", "Car.size", "a") => "the program has no Car.size",
            ("rename", "slow(Bool)", "a") => "the program has no slow(Bool)",
            ("rename", "slow(Int", "a") => "the program has no slow(Int",
            ("rename", "slow(Int) ", "a") => "the program has no slow(Int) ",
            ("rename", "slow(a Int)", "a") => "the program has no slow(a Int)",
            ("rename", "slow₄₁₂", "a") => "the program has no slowₙ",
            ("rename", limit, "a") => "LIMITₙ was deleted",
            ("delete", limit) => "LIMITₙ was deleted",
            ("delete", "Car.speed") => "Car.speed is a field; write its struct without it",
            ("delete", "motion.gl") => "the group motion.gl is not empty",
            ("bind", "slow(Int)", "move") => "no definition uses slow(Int) itself, because it is a method",
            ("bind", "motion.gl", "move") => "no definition uses motion.gl itself, because it is a group",
            ("bind", "slow", "move(Car, Boat)") => "move(Car, Boat) is a method, so a definition can not use it",
            ("bind", "slow", "Car.speed") => "a field can take only the uses of another field",
            ("bind", "Car.speed", "slow") => "a field can take only the uses of another field",
            ("bind", "slow", limit) => "LIMITₙ was deleted",
            ("move", "Car.speed", "motion.gl") => "Car.speed has no place in a group",
            ("move", "motion.gl", "main.gl") => "motion.gl has no place in a group",
            ("move", limit, "motion.gl") => "$(hide_numbers(limit)) has no place in a group",
            ("move", "Car", "motion") => "`motion` is no name of a group, such as `motion.gl` or `model/motion.gl`",
            ("move", "Car", "motion.gl", "Boat") => "Boat is no other thing in the group motion.gl",
            ("move", "Car", "main.gl", "STEP") => "STEP is no other thing in the group main.gl",
            ("move", "Car", "main.gl", "Car") => "Car is no other thing in the group main.gl",
            ("move", "slow", "main.gl", "slow(Int)") => "slow(Int) is no other thing in the group main.gl"]
        for (arguments, message) in refusals
            @test refuse(checked, arguments...) == message
        end
        texts = [
            "const slow = 1" => "slow is a function, and the text has a constant with this name",
            "struct STEP\n x::Int\nend" => "STEP is a constant, and the text has a struct with this name",
            "function Car end" => "Car is a struct, and the text has a function with this name",
            "const A = 1\nconst B = 2\nfunction f(c::Car)\n return 1\nend\nfunction f(car::Car)\n return 1\nend" => "the text defines f(Car) two times",
            "function f()\n return f₄₁₂()\nend" => "there is no thing with the number of fₙ",
            "function f()\n return f₀()\nend" => "there is no thing with the number of fₙ",
            "function f(c::Car)\n return c.speed₄₁₂\nend" => "there is no thing with the number of speedₙ",
            "struct Boat\n speed₄₁₂::Int\nend" => "there is no thing with the number of speedₙ",
            "struct Boat\n $(get_exact_name(checked, "Car.speed"))::Int\nend" => "speedₙ is no field of this struct",
            "struct Boat\n speed::Int\n size$(get_exact_name(checked, "Boat.speed")[6:end])::Int\nend" => "the text has the field sizeₙ two times",
            "function f(c::Car)\n return c.$(get_exact_name(checked, "slow"))\nend" => "slowₙ is no field",
            "function f()\n return $(get_exact_name(checked, "Car.speed"))\nend" => "speedₙ is a field",
            "function f()\n return slow$(get_exact_name(checked, "Car")[4:end])(1)\nend" => "the number of Carₙ stands behind the name slow",
            "# A comment of the group.\n\nconst A = 1" => "the first comment belongs to a group; name the group, or remove the empty line after the comment",
            "# group motion\n\nconst A = 1" => "`motion` is no name of a group, such as `motion.gl` or `model/motion.gl`",
            "\r\n# group Motion.GL\r\n# How a body moves.\r\n\r\nconst A = 1" => "`Motion.GL` is no name of a group, such as `motion.gl` or `model/motion.gl`",
            "# group \t\n" => "`` is no name of a group"]
        for (input, message) in texts
            @test startswith(refuse(checked, "set"; input), message)
        end
        for name in ("motion", ".gl", "model/.gl", "/motion.gl", "model//motion.gl", "mo tion.gl", "motion.gl/", "../motion.gl", "motion.Gl", "motion.jl")
            @test startswith(refuse(checked, "set", name; input = "const A = 1"), "`$name` is no name of a group")
        end
        @test refuse(checked, "set"; input = "const A =") != "it is not refused"
        # The compiler has the program of before again.
        @test show_thing(checked, "motion.gl") == "# The motion.\n\nconst STEP = 1\n"
        @test Giulia.compute_keys(checked.program, check_program(checked.program)) == checked.keys
    end
end
@testset "the places" begin
    @testset "the order of the things of a group" begin
        random = MersenneTwister(52)
        names = string.("C", 1:40)
        checked = start_program(join("const $name = 1\n" for name in names), "a.gl")
        get_order() = [match[1] for match in eachmatch(r"^const (\w+)"m, show_thing(checked, "a.gl"))]
        @test get_order() == names
        for _ in 1:200
            name, other = shuffle(random, names)[1:2]
            filter!(!=(name), names)
            if rand(random) < 0.2
                checked, edited = change(checked, "move", name, "a.gl")
                push!(names, name)
            else
                checked, edited = change(checked, "move", name, "a.gl", other)
                insert!(names, findfirst(==(other), names) + 1, name)
            end
            count_parts(edited) == 1 || error("a move changed more than one place")
        end
        @test get_order() == names
    end

    @testset "two edits put their things at different places" begin
        start = start_program("const A = 1")
        places = [first(values(filter(((thing, _),) -> thing in edited.given, edited.program.places))) for edited in (last(change(start, "set"; input = "const $name = 1")) for name in ("B", "C"))]
        @test places[1] != places[2] && places[1][1:15] == places[2][1:15]                  # the group, and the same number behind the last thing
    end

    @testset "functions, their methods, and groups" begin
        checked = start_program("function f(x::Int)\n return 1\nend\nfunction f(x::Bool)\n return 2\nend\nconst A = 1\nconst B = 2")
        list(group) = [something(match[1], match[2]) for match in eachmatch(r"^(?:const (\w+)|function (.*))"m, show_thing(checked, group))]
        @test list("main.gl") == ["f(x::Int)", "f(x::Bool)", "A", "B"]
        # A new method stands behind the things of the group of its function, and a thing behind a function is behind its methods.
        checked = set(checked, "function f(a::Int, b::Int)\n return 3\nend\nconst C = 3")
        @test list("main.gl") == ["f(x::Int)", "f(x::Bool)", "A", "B", "f(a::Int, b::Int)", "C"]
        checked, _ = change(checked, "move", "C", "main.gl", "f")
        @test list("main.gl") == ["f(x::Int)", "f(x::Bool)", "C", "A", "B", "f(a::Int, b::Int)"]
        checked, _ = change(checked, "move", "f", "other.gl")
        @test list("other.gl") == ["f(x::Int)", "f(x::Bool)", "f(a::Int, b::Int)"] && list("main.gl") == ["C", "A", "B"]
        checked, _ = change(checked, "move", "f(Bool)", "main.gl", "C")
        @test list("main.gl") == ["C", "f(x::Bool)", "A", "B"]
        # A group that the request names takes also the new method of a function in another group.
        checked = set(checked, "function f()\n return 4\nend\nfunction f(x::Int)\n return 5\nend", "third.gl")
        @test list("third.gl") == ["f()"]
        # The comment of a function makes its line necessary.
        checked = set(checked, "# All kinds of f.\nfunction f end")
        @test startswith(show_thing(checked, "other.gl"), "# All kinds of f.\nfunction f end\n\nfunction f(x::Int)\n    return 5\n")
        checked, _ = change(checked, "rename", "third.gl", "model/last.gl")
        @test list("model/last.gl") == ["f()"]
        checked, _ = change(first(change(checked, "delete", "f()")), "delete", "model/last.gl")
        @test sort!([name for name in values(checked.program.names) if endswith(name, ".gl")]) == ["main.gl", "other.gl"]
    end

    @testset "two things with one key" begin
        checked = start_program("const A = 1\nconst B = 2\nconst C = 3\nconst D = 4")
        (; program) = checked
        get_number(name) = only(Giulia.find_things(checked, name))
        changes = [Giulia.PartChange(get_number("C"), Giulia.PART_PLACE, program.places[get_number("B")])]
        checked = make_checked_program(Giulia.apply_changes(identity, program, changes), checked)
        order() = [match[1] for match in eachmatch(r"^const (\w+)"m, show_thing(checked, "main.gl"))]
        pair = order()[2:3]
        @test order() == ["A"; pair; "D"]
        checked, _ = change(checked, "move", "A", "main.gl", pair[1])
        @test order() == [pair; "A"; "D"]
    end
end

@testset "the text that an agent sees" begin
    text = """
        # The motion of one body.
        # It has two parts.

        # A car.
        struct Car
            speed::Int                  # in steps
        end

        const LIMIT = 1_000
        const START = "\\x1b[1m\\u00e9"

        # The help of the program.
        function get_help()
            return \"\"\"
                move CAR

                  It moves the "car".
                \"\"\"
        end

        # Move one step.
        function move(car::Car)
            return car.speed + LIMIT    # never more than that
        end
        """
    checked = start_program(text, "motion.gl")
    @test replace(show_thing(checked, "motion.gl"), r"  +#" => "  #") == replace(text, r"  +#" => "  #")
    @test count_parts(last(change(checked, "set", "motion.gl"; input = show_thing(checked, "motion.gl")))) == 0
    # A name that is longer can break a line, and the lines of errors are those of the text that is shown.
    checked = set(checked, "function use(car::Car)\n    if car.speed < 1\n        return 1\n    end\n    return $(join(("move(car)" for _ in 1:9), " + ")) + missing_name\nend")
    lines(checked) = [error.line for error in Giulia.describe_errors(checked, only(slot for slot in keys(checked.checks) if !isempty(checked.checks[slot].errors)))]
    before = lines(checked)
    checked, _ = change(checked, "rename", "move", "move_this_car_for_one_step")
    @test only(before) < only(lines(checked))
    @test contains(split(show_thing(checked, "use(Car)"), '\n')[only(lines(checked))], "missing_name")
end

@testset "random edits keep the thing of each name" begin
    counts = check_random_edits(MersenneTwister(514), 460)
    # The edits do each thing often enough.
    least = Dict(:made => 180, :refused => 160, :opened => 13, :shown => 30, :valid => 4counts[:made], :other_name => 3)
    @test Dict(name => (counts[name], number) for (name, number) in least if counts[name] <= number) == Dict()
end
