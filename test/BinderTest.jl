# The things of a program: which thing each name of a text means, what each command edits, and how a program is shown.

using Giulia: EditException, edit_program, run_branch_tests!, show_names

load_helpers("Example", "NamedProgram", "ServerUse")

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
        @test count_parts(edited) == 5                                                                             # also the name of a new function
        # The number decides, and a name with it is a new name.
        number = get_exact_name(start, "slow")[5:end]
        checked, edited = change(start, "set"; input = "function var\"slower$number\"(speed::Int)\n return speed - 1\nend")
        @test count_parts(edited) == 1 && contains(show_thing(checked, "move(Car, Boat)"), "return slower(car.speed)")
        number = get_exact_name(start, "Car.speed")[6:end]
        checked, edited = change(start, "set"; input = "struct Car\n var\"pace$number\"::Int\nend")
        @test count_parts(edited) == 1 && contains(show_thing(checked, "move(Car, Boat)"), "return slow(car.pace) + boat.speed + LIMIT")
        # A name that is only a number is no new name.
        checked, edited = change(start, "set"; input = "function var\"$(get_exact_name(start, "slow")[5:end])\"(speed::Int)\n return speed - 3\nend")
        @test count_parts(edited) == 1 && show_thing(checked, "slow(Int)") == "function slow(speed::Int)\n    return speed - 3\nend"
        # Without the number, the struct has another field, and the old one is deleted.
        checked = set(start, "struct Car\n pace::Int\nend")
        @test get_errors(checked) == ["Car has no field speed~"]
        @test contains(show_thing(checked, "move(Car, Boat)"), "car.var\"speed$number\"")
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
        @test contains(show_thing(checked, "move(Car, Boat)"), "return var\"boat$number\"(car.speed) + boat.speed + BOUND")
        # The type of the object decides the field. A use can come before its thing in a text.
        checked = start_program("function read(a::A, b::B, c::C)\n return a.x + b.x + c.a.x\nend\nstruct C\n a::A\nend\nstruct A\n x::Int\nend\nstruct B\n x::Int\nend")
        checked, _ = change(checked, "rename", "A.x", "y")
        @test isempty(get_errors(checked)) && contains(show_thing(checked, "read(A, B, C)"), "a.y + b.x + c.a.y")
        # A field keeps its thing when its object has another type, and then it has an error.
        checked = set(checked, "struct C\n a::B\nend")
        @test get_errors(checked) == ["B has no field y~"]
        @test contains(show_thing(checked, "read(A, B, C)"), "a.y + b.x + c.a.var\"y")
        checked = set(checked, replace(show_thing(checked, "read(A, B, C)"), r"var\"y~\w*\"" => "x"))
        @test isempty(get_errors(checked)) && contains(show_thing(checked, "read(A, B, C)"), "a.y + b.x + c.a.x")
    end

    @testset "a struct in the type of an array" begin
        checked = set(start_program(MOTION), "function stop(cars::Vector{Car}, all::Vector{Vector{Car}})\n return length(cars) + cars[1].speed\nend\nfunction use(cars::Vector{Car}, all::Vector{Vector{Car}})\n return stop(cars, all)\nend")
        checked, edited = change(checked, "rename", "Car", "Truck")
        @test count_parts(edited) == 1 && isempty(get_errors(checked))
        @test startswith(show_thing(checked, "stop(Vector{Truck}, Vector{Vector{Truck}})"), "function stop(cars::Vector{Truck}, all::Vector{Vector{Truck}})")
        @test refuse(checked, "delete", "stop(Vector{Boat}, Vector{Vector{Truck}})") == "the program has no stop(Vector{Boat}, Vector{Vector{Truck}})"
        # The same types are the same method, also when the text has the number of the struct.
        number = get_exact_name(checked, "Truck")[6:end]
        checked, edited = change(checked, "set"; input = "function stop(list::Vector{var\"$number\"}, all::Vector{Vector{Truck}})\n return 1\nend")
        @test count_parts(edited) == 1 && show_thing(checked, "stop(Vector{Truck},Vector{Vector{Truck}})") == "function stop(list::Vector{Truck}, all::Vector{Vector{Truck}})\n    return 1\nend"
        checked, _ = change(checked, "delete", "Truck")
        @test "Truck~ was deleted" in get_errors(checked)
        checked, _ = change(checked, "bind", "Truck$number", "Boat")
        @test isempty(filter(contains("Truck"), get_errors(checked))) && startswith(show_thing(checked, "use(Vector{Boat}, Vector{Vector{Boat}})"), "function use(cars::Vector{Boat}, all::Vector{Vector{Boat}})")
    end

    @testset "two things with one name" begin
        checked, _ = change(set(start_program(MOTION), "function fast(speed::Int)\n return speed + 1\nend"), "rename", "fast", "slow")
        use = "function use()\n return slow(1)\nend"
        @test refuse(checked, "set"; input = use) == "more than one thing has the name slow: slow~, slow~; write one of them, as `var\"slow~\"`"
        @test refuse(checked, "delete", "slow") == "more than one thing has the name slow: slow~, slow~; write its number too"
        # Each use has its number now, and a text that says the number means this thing.
        text = show_thing(checked, "move(Car, Boat)")
        name = match(r"return var\"(slow~\w*)\"\(car.speed\)", text)[1]
        @test count_parts(last(change(checked, "set"; input = text))) == 0
        checked = set(checked, replace(use, "slow" => "var\"$name\""))
        checked, _ = change(checked, "rename", name, "slower")
        @test contains(show_thing(checked, "use()"), "return slower(1)") && contains(show_thing(checked, "move(Car, Boat)"), "slower(car.speed)")
        @test isempty(get_errors(checked))
        # Two fields of one struct.
        checked = set(start_program("struct P\n x::Int\n y::Int\nend\nfunction sum(p::P)\n return p.x + p.y\nend"), "function other(p::P)\n return p.y\nend")
        checked, _ = change(checked, "rename", "P.y", "x")
        @test length(unique(match.(r"x~\w*", split(show_thing(checked, "sum(P)"), '+')))) == 2
        @test refuse(checked, "set"; input = "function other(p::P)\n return p.x\nend") == "P has more than one field x: x~, x~"
        @test startswith(refuse(checked, "set"; input = "struct P\n x::Int\nend"), "more than one thing has the name x: x~, x~")
    end

    @testset "a name that no thing has" begin
        checked = start_program("function use(a::Int)\n return add(a) + LATER + a.count\nend\nfunction other(p::Pair)\n return p.first\nend")
        @test length(get_errors(checked)) == 4
        # It gets its thing as soon as one exists. This is no edit of the agent, and nothing else changes.
        checked, edited = change(checked, "set"; input = "function add(a::Int)\n return a\nend")
        @test sort!([get_version_kind(edited, change) for change in edited.changes]) == ["bound", "given", "given", "given", "given", "given"]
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

    @testset "a thing that was deleted" begin
        start = start_program(MOTION)
        number = get_exact_name(start, "slow")[5:end]
        checked, edited = change(start, "delete", "slow")
        @test get_errors(checked) == ["slow~ was deleted"]
        # It comes back with its number. Another thing with its name is another thing.
        back = set(checked, "function var\"slow$number\"(speed::Int)\n return speed - 1\nend")
        @test isempty(get_errors(back)) && back.keys == start.keys
        other = set(checked, "function slow(speed::Int)\n return speed - 1\nend")
        @test get_errors(other) == ["slow~ was deleted"]
        @test contains(show_thing(other, "move(Car, Boat)"), "var\"slow$number\"(car.speed)")
        bound, edited = change(other, "bind", "slow$number", "slow")
        # The old thing also loses its name, because nothing uses it now.
        @test isempty(get_errors(bound)) && count_parts(edited) == 2
        @test contains(show_thing(bound, "move(Car, Boat)"), "return slow(car.speed)")
        @test refuse(bound, "bind", "slow$number", "slow") == "the program has no slow~"
        @test refuse(bound, "set"; input = "function use()\n return var\"slow$number\"(1)\nend") == "there is no thing with the number ~"
        # A field goes with its struct, and it is bound again in the same way.
        checked = set(checked, "struct Boat\n size::Int\nend")
        field = match(r"speed~\w*", show_thing(checked, "move(Car, Boat)")).match
        checked, _ = change(checked, "bind", field, "Boat.size")
        @test contains(show_thing(checked, "move(Car, Boat)"), "+ boat.size +")
    end
end

@testset "the commands" begin
    @testset "each edit of the table of the plan" begin
        with_server() do server
            "Do an edit of the example, and return the new versions in the store, the functions that compile, and the tests that run."
            function count_work(edits...)
                foreach(((arguments, input),) -> ask_good(arguments...; input), edits)
                rows = Giulia.run_query!(server.store.database, "SELECT 1 FROM changes WHERE program = ?", get_program_number(server.store, "main"))
                report = run_branch_tests!(server, "main")
                return length(rows), length(report.compiled), length(report.ran)
            end
            ask_good(arguments...; input = "") = (answer = ask_server(server, arguments...; input); answer.is_good || error(answer.text); answer.text)
            edit(arguments...; input = "") = (arguments, input)
            wrap = String(match(r"function wrap.*?\nend\n"s, EXAMPLE).match)
            # A struct; 7 functions with a method each; a group. A method has no name, and a group and a field have no place.
            @test count_work(edit("set", "main"; input = EXAMPLE)) == (3 + 2 + 7 * 5 + 2, 7, 4)
            @test count_work(edit("rename", "main", "wrap", "turn")) == (1, 0, 0)
            @test count_work(edit("rename", "main", "State.speed", "velocity")) == (1, 0, 0)
            @test count_work(edit("rename", "main", "State", "Body")) == (1, 0, 0)
            @test count_work(edit("set", "main"; input = "function turn(place::Int)\n    if place < 100\n        return place\n    else\n        return 0\n    end\nend")) == (1, 0, 0)
            @test count_work(edit("set", "main"; input = "# The state.\nstruct Body\n    position::Int\n    velocity::Int\nend")) == (1, 0, 0)
            ask_good("set", "main", "motion.jl"; input = "const LIMIT = 100")
            @test count_work(edit("move", "main", "Body", "motion.jl")) == (1, 0, 0)
            @test count_work(edit("move", "main", "turn", "motion.jl", "LIMIT")) == (2, 0, 0)
            ask_good("rename", "main", "turn", "wrap")
            number = get_exact_name(get_checked_program(server.store, "main"), "wrap")[5:end]
            ask_good("delete", "main", "wrap")
            @test length(run_branch_tests!(server, "main").obstacles) == 3
            @test count_work(edit("set", "main"; input = replace(wrap, "wrap" => "var\"wrap$number\""))) == (4, 0, 0)
            ask_good("delete", "main", "wrap")
            @test count_work(edit("set", "main"; input = wrap)) == (5, 0, 0)
            @test length(run_branch_tests!(server, "main").obstacles) == 3
            @test count_work(edit("bind", "main", "wrap$number", "wrap"))[[1, 3]] == (3, 3)                    # `advance`, `test_wrap`, and the old name
            # A test is a function whose name says so.
            @test count_work(edit("rename", "main", "test_wrap", "check_wrap")) == (1, 0, 0)
            @test length(run_branch_tests!(server, "main").results) == 3
            @test count_work(edit("rename", "main", "check_wrap", "test_again")) == (1, 0, 0)                  # its result is kept
            # An edit of a program that is not the last one changes nothing.
            number = get_program_number(server.store, "main")
            for arguments in (["set"], ["rename", "wrap", "w"], ["delete", "wrap"], ["move", "wrap", "main.jl"], ["bind", "wrap", "advance"])
                for from in (string(number - 1), string(number + 1), "wrap", "")
                    answer = Giulia.answer_request!(server, [arguments[1]; "main"; "--from"; from; arguments[2:end]], "const C = 1")
                    @test !answer.is_good && contains(answer.text, "the branch main has the program $number now, and the request is from the program $from;")
                end
                @test Giulia.answer_request!(server, [arguments[1]; "main"; arguments[2:end]], "const C = 1").text == Giulia.USAGE
            end
            @test get_program_number(server.store, "main") == number
        end
    end

    @testset "what is refused" begin
        checked = set(set(start_program(MOTION), "function slow(car::Car)\n return car.speed\nend"), "# The motion.\n\nconst STEP = 1", "motion.jl")
        checked, _ = change(checked, "delete", "LIMIT")
        limit = match(r"LIMIT~\w*", show_thing(checked, "move(Car, Boat)")).match
        wrong_names = ["1a" => "`1a` is no name", "a b" => "`a b` is no name", "" => "`` is no name", "end" => "`end` is a word of the language, so it can not be a name",
                       "slow~k3f9a2m7qd" => "`slow~` is no name", "a.b" => "`a.b` is no name", "__" => "`__` can not be a name",
                       "Int" => "Int is a type of the language", "push!" => "push! is a function of the language"]
        for (name, message) in wrong_names
            @test startswith(refuse(checked, "rename", name in ("Int",) ? "Car" : "slow", name), message)
        end
        refusals = [
            ("rename", "nothing_at_all", "a") => "the program has no nothing_at_all",
            ("rename", "slow(Int)", "a") => "slow(Int) is a method; its name is that of the function slow~",
            ("rename", "motion.jl", "motion") => "`motion` is no name of a group, such as `motion.jl` or `model/motion.jl`",
            ("rename", "Car.size", "a") => "the program has no Car.size",
            ("rename", "slow(Bool)", "a") => "the program has no slow(Bool)",
            ("rename", "slow(Int", "a") => "the program has no slow(Int",
            ("rename", "slow(Int) ", "a") => "the program has no slow(Int) ",
            ("rename", "slow(a Int)", "a") => "the program has no slow(a Int)",
            ("rename", "slow~k3f9a2m7qd", "a") => "the program has no slow~",
            ("rename", limit, "a") => "LIMIT~ was deleted",
            ("delete", limit) => "LIMIT~ was deleted",
            ("delete", "Car.speed") => "Car.speed is a field; write its struct without it",
            ("delete", "motion.jl") => "the group motion.jl is not empty",
            ("bind", "slow(Int)", "move") => "no definition uses slow(Int) itself, because it is a method",
            ("bind", "motion.jl", "move") => "no definition uses motion.jl itself, because it is a group",
            ("bind", "slow", "move(Car, Boat)") => "move(Car, Boat) is a method, so a definition can not use it",
            ("bind", "slow", "Car.speed") => "a field can take only the uses of another field",
            ("bind", "Car.speed", "slow") => "a field can take only the uses of another field",
            ("bind", "slow", limit) => "LIMIT~ was deleted",
            ("move", "Car.speed", "motion.jl") => "Car.speed has no place in a group",
            ("move", "motion.jl", "main.jl") => "motion.jl has no place in a group",
            ("move", limit, "motion.jl") => "$(hide_numbers(limit)) has no place in a group",
            ("move", "Car", "motion") => "`motion` is no name of a group, such as `motion.jl` or `model/motion.jl`",
            ("move", "Car", "motion.jl", "Boat") => "Boat is no other thing in the group motion.jl",
            ("move", "Car", "main.jl", "STEP") => "STEP is no other thing in the group main.jl",
            ("move", "Car", "main.jl", "Car") => "Car is no other thing in the group main.jl",
            ("move", "slow", "main.jl", "slow(Int)") => "slow(Int) is no other thing in the group main.jl"]
        for (arguments, message) in refusals
            @test refuse(checked, arguments...) == message
        end
        texts = [
            "const slow = 1" => "slow is a function, and the text has a constant with this name",
            "struct STEP\n x::Int\nend" => "STEP is a constant, and the text has a struct with this name",
            "function Car(x::Bool)\n return 1\nend" => "Car is a struct, and the text has a function with this name",
            "const A = 1\nconst B = 2\nfunction f(c::Car)\n return 1\nend\nfunction f(car::Car)\n return 1\nend" => "the text defines f(Car) two times",
            "function f()\n return var\"f~k3f9a2m7qd\"()\nend" => "there is no thing with the number ~",
            "function f(c::Car)\n return c.var\"speed~k3f9a2m7qd\"\nend" => "there is no thing with the number ~",
            "struct Boat\n var\"speed~k3f9a2m7qd\"::Int\nend" => "there is no thing with the number ~",
            "struct Boat\n var\"speed$(get_exact_name(checked, "Car.speed")[6:end])\"::Int\nend" => "speed~ is no field of this struct",
            "struct Boat\n speed::Int\n var\"size$(get_exact_name(checked, "Boat.speed")[6:end])\"::Int\nend" => "the text has the field size~ two times",
            "function f(c::Car)\n return c.var\"$(get_exact_name(checked, "slow"))\"\nend" => "slow~ is no field",
            "# A comment of the group.\n\nconst A = 1" => "the first comment belongs to a group; name the group, or remove the empty line after the comment"]
        for (input, message) in texts
            @test startswith(refuse(checked, "set"; input), message)
        end
        for name in ("motion", ".jl", "model/.jl", "/motion.jl", "model//motion.jl", "mo tion.jl", "motion.jl/", "../motion.jl", "motion.Jl")
            @test startswith(refuse(checked, "set", name; input = "const A = 1"), "`$name` is no name of a group")
        end
        @test refuse(checked, "set"; input = "const A =") != "it is not refused"
        # The compiler has the program of before again.
        @test show_thing(checked, "motion.jl") == "# The motion.\n\nconst STEP = 1\n"
        @test Giulia.compute_keys(checked.program, check_program(checked.program)) == checked.keys
    end
end

const KEY_CHARACTERS = "0123456789abcdefghijklmnopqrstuvwxyz"

@testset "the places" begin
    @testset "between two keys there is another one" begin
        random = MersenneTwister(51)
        for _ in 1:200
            keys = String[]
            for _ in 1:40
                place = rand(random) < 0.5 ? rand(random, 0:min(1, length(keys))) : rand(random, 0:length(keys))
                low, high = get(keys, place, ""), get(keys, place + 1, "")
                key = rand(random) < 0.8 || high != "" ? Compiler.make_middle_key(low, high) :
                      Compiler.make_counted_key(Compiler.make_key_start(low, rand(random, 0:1295)), rand(random, 1:35))
                low < key && (high == "" || key < high) && !endswith(key, '0') && all(in(KEY_CHARACTERS), key) || error("$key is not between $low and $high")
                insert!(keys, place + 1, key)
            end
        end
        @test issorted([Compiler.make_counted_key("000100", count) for count in 1:Compiler.START_COUNT]) && !any(endswith(Compiler.make_counted_key("000100", count), '0') for count in 1:Compiler.START_COUNT)
        @test Compiler.make_key_start("zzzz", 0) > "zzzz" && Compiler.make_key_start("zzzzz7", 0) > "zzzzz7"
    end

    @testset "the order of the things of a group" begin
        random = MersenneTwister(52)
        names = string.("C", 1:40)
        checked = start_program(join("const $name = 1\n" for name in names), "a.jl")
        get_order() = [match[1] for match in eachmatch(r"^const (\w+)"m, show_thing(checked, "a.jl"))]
        @test get_order() == names
        for _ in 1:200
            name, other = shuffle(random, names)[1:2]
            filter!(!=(name), names)
            if rand(random) < 0.2
                checked, edited = change(checked, "move", name, "a.jl")
                push!(names, name)
            else
                checked, edited = change(checked, "move", name, "a.jl", other)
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
        @test list("main.jl") == ["f(x::Int)", "f(x::Bool)", "A", "B"]
        # A new method stands behind the things of the group of its function, and a thing behind a function is behind its methods.
        checked = set(checked, "function f(a::Int, b::Int)\n return 3\nend\nconst C = 3")
        @test list("main.jl") == ["f(x::Int)", "f(x::Bool)", "A", "B", "f(a::Int, b::Int)", "C"]
        checked, _ = change(checked, "move", "C", "main.jl", "f")
        @test list("main.jl") == ["f(x::Int)", "f(x::Bool)", "C", "A", "B", "f(a::Int, b::Int)"]
        checked, _ = change(checked, "move", "f", "other.jl")
        @test list("other.jl") == ["f(x::Int)", "f(x::Bool)", "f(a::Int, b::Int)"] && list("main.jl") == ["C", "A", "B"]
        checked, _ = change(checked, "move", "f(Bool)", "main.jl", "C")
        @test list("main.jl") == ["C", "f(x::Bool)", "A", "B"]
        # A group that the request names takes also the new method of a function in another group.
        checked = set(checked, "function f()\n return 4\nend\nfunction f(x::Int)\n return 5\nend", "third.jl")
        @test list("third.jl") == ["f()"]
        # The comment of a function makes its line necessary.
        checked = set(checked, "# All kinds of f.\nfunction f end")
        @test startswith(show_thing(checked, "other.jl"), "# All kinds of f.\nfunction f end\n\nfunction f(x::Int)\n    return 5\n")
        checked, _ = change(checked, "rename", "third.jl", "model/last.jl")
        @test list("model/last.jl") == ["f()"]
        checked, _ = change(first(change(checked, "delete", "f()")), "delete", "model/last.jl")
        @test sort!([name for name in values(checked.program.names) if endswith(name, ".jl")]) == ["main.jl", "other.jl"]
    end

    @testset "two things with one key" begin
        checked = start_program("const A = 1\nconst B = 2\nconst C = 3\nconst D = 4")
        (; program) = checked
        get_number(name) = only(Giulia.find_things(checked, name))
        changes = [Giulia.PartChange(get_number("C"), Giulia.PART_PLACE, program.places[get_number("B")])]
        checked = make_checked_program(Giulia.apply_changes(identity, program, changes), checked)
        order() = [match[1] for match in eachmatch(r"^const (\w+)"m, show_thing(checked, "main.jl"))]
        pair = order()[2:3]
        @test order() == ["A"; pair; "D"]
        checked, _ = change(checked, "move", "A", "main.jl", pair[1])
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

        # Move one step.
        function move(car::Car)
            return car.speed + LIMIT    # never more than that
        end
        """
    checked = start_program(text, "motion.jl")
    @test replace(show_thing(checked, "motion.jl"), r"  +#" => "  #") == replace(text, r"  +#" => "  #")
    @test count_parts(last(change(checked, "set", "motion.jl"; input = show_thing(checked, "motion.jl")))) == 0
    # A name that is longer can break a line, and the lines of errors are those of the text that is shown.
    checked = set(checked, "function use(car::Car)\n    if car.speed < 1\n        return 1\n    end\n    return $(join(("move(car)" for _ in 1:9), " + ")) + missing_name\nend")
    lines(checked) = [error.line for error in Giulia.describe_errors(checked, only(slot for slot in keys(checked.checks) if !isempty(checked.checks[slot].errors)))]
    before = lines(checked)
    checked, _ = change(checked, "rename", "move", "move_this_car_for_one_step")
    @test only(before) < only(lines(checked))
    @test contains(split(show_thing(checked, "use(Car)"), '\n')[only(lines(checked))], "missing_name")
end

"""
The uses in a content, in their order: the number of a thing, or a name that has none. A name behind a `.` is the name of a field.
"""
find_content_names(content) = [String(match.match) for match in eachmatch(r"\.?(?:var\"~\w+\"|(?<![\w\"])[A-Za-z_]\w*)", content.text)]

# The names of random things. Each kind has some of its own, so that most texts are not refused, and it can have one of another kind.
const RANDOM_NAMES = Dict("struct" => ["A", "B", "C"], "function" => ["f", "g", "h", "i"], "constant" => ["k", "l", "m"], "field" => ["a", "b", "c"])
choose_name(random, kind) = rand(random, RANDOM_NAMES[rand(random) < 0.03 ? rand(random, sort!(collect(keys(RANDOM_NAMES)))) : kind])

"Make a random definition, where the same few names come again and again. A name can have the number of a thing."
function make_random_text(random, checked)
    function make_name(kind)
        name = choose_name(random, kind)
        things = [thing for (thing, other) in checked.program.names if other == name && haskey(checked.program.contents, thing)]
        (length(things) > 1 || rand(random) < 0.1) && !isempty(things) && return "var\"$name$(rand(random, sort!(things)))\""
        return name
    end
    type() = rand(random) < 0.5 ? "Int" : make_name("struct")
    function make_value(depth)
        choice = rand(random, 1:(depth == 0 ? 3 : 6))
        choice == 1 && return string(rand(random, 0:9))
        choice == 2 && return make_name("constant")
        choice == 3 && return "x.$(choose_name(random, "field"))"
        choice == 4 && return "x"
        return "$(make_name("function"))($(join((make_value(depth - 1) for _ in 1:rand(random, 0:2)), ", ")))"
    end
    choice = rand(random, 1:7)
    choice == 1 && return "const $(make_name("constant")) = $(rand(random, 0:9))"
    choice <= 3 && return "struct $(make_name("struct"))\n" * join(" $field::$(type())\n" for field in shuffle(random, RANDOM_NAMES["field"])[1:rand(random, 0:3)]) * "end"
    # An argument or a variable can have the name of a thing.
    argument, variable = rand(random) < 0.7 ? "x" : choose_name(random, "function"), choose_name(random, "constant")
    return "function $(make_name("function"))($argument::$(type()))\n $variable = $(make_value(1))\n return $(make_value(2))\nend"
end

"""
Make random edits of one program. After each one, the names of each content that did not come with the request have the things that they had. Only a
name without a thing can get one, and `bind` changes one thing into another. Return how many edits were made, refused, and bound an open name.
"""
function check_random_edits(random, edit_count)
    counts = Dict(name => 0 for name in (:made, :refused, :opened, :shown, :valid))
    checked = make_checked_program(Giulia.EMPTY_PROGRAM.program)
    for _ in 1:edit_count
        (; program) = checked
        references = sort!([show_names(checked, ["~" * thing for thing in keys(program.contents)]); [only(show_names(checked, ["~" * thing])) for thing in keys(program.names)]])
        choice, exchange = rand(random), nothing
        arguments, input = if choice < 0.5 || isempty(references)
            ["set"], join((make_random_text(random, checked) for _ in 1:rand(random, 1:3)), "\n")
        elseif choice < 0.65
            ["rename", rand(random, references), choose_name(random, rand(random, ["struct", "function", "constant", "field"]))], ""
        elseif choice < 0.75
            ["delete", rand(random, references)], ""
        elseif choice < 0.85
            ["move", rand(random, references), rand(random, ["main.jl", "other.jl"])], ""
        else
            exchange = [rand(random, references), rand(random, references)]
            ["bind"; exchange], ""
        end
        edited = try
            edit_program(Giulia.make_edit(arguments[1], arguments[2:end], input), checked, rand(random, UInt64))
        catch exception
            exception isa Union{EditException,ReadException} || rethrow()
            counts[:refused] += 1
            continue
        end
        counts[:made] += 1
        after = make_checked_program(edited.program, checked)
        exchange === nothing || (exchange = ["var\"$(only(Giulia.find_things(checked, reference)))\"" for reference in exchange])
        get_live_things(name) = [thing for (thing, other) in after.program.names if other == name && haskey(after.program.contents, thing)]
        for (thing, content) in program.contents
            new_content = get(after.program.contents, thing, nothing)
            (new_content === nothing || thing in edited.given || new_content === content) && continue
            for (old_name, new_name) in zip(find_content_names(content), find_content_names(new_content))
                old_name == new_name && continue
                if contains(old_name, '~')
                    exchange !== nothing && lstrip(old_name, '.') == exchange[1] && lstrip(new_name, '.') == exchange[2] || error("$old_name is $new_name now, after $arguments $input")
                else
                    number = match(r"~\w+", new_name).match
                    after.program.names[number] == lstrip(old_name, '.') || error("$old_name got a thing with another name")
                    startswith(old_name, '.') || get_live_things(old_name) == [number] || error("$old_name got one of more things")
                    counts[:opened] += 1
                end
            end
        end
        # No name waits for its thing when there is one, and the checks are those of a new compiler.
        for content in values(after.program.contents), name in find_content_names(content)
            any(name in names for names in values(RANDOM_NAMES)) && length(get_live_things(name)) == 1 || continue
            contains(content.text, Regex("\\b$name(::| = )")) || error("$name has no thing in $(content.text)")
        end
        is_same(after, make_checked_program(after.program)) || error("the checks are not those of a new compiler")
        # The text that an agent sees leads back to the same things.
        if rand(random) < 0.2
            counts[:shown] += 1
            for (thing, content) in after.program.contents
                Giulia.is_group(content) && continue
                text = Giulia.show_text(after, thing)
                changes = edit_program(Giulia.make_edit("set", String[], text), after).changes
                isempty(changes) || error("the text does not lead back: $text")
            end
            after = make_checked_program(after.program, after)
        end
        counts[:valid] += count(is_valid, values(after.checks))
        checked = after
    end
    return counts
end

@testset "random edits keep the thing of each name" begin
    counts = check_random_edits(MersenneTwister(53), parse(Int, get(ENV, "GIULIA_EDITS", "1500")))
    @test counts[:made] > 700 && counts[:refused] > 500 && counts[:opened] > 50 && counts[:shown] > 100 && counts[:valid] > 4counts[:made]
end
