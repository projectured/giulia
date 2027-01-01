# Random programs that take a type from a value in many ways and call it, each as an executable, and compared with stock Julia. The builder decides which constructors the file has, so the run of a
# test can not show that one is missing. Each program is small and makes one call, because a second one could bring the constructors that the first one needs.

load_helpers("LanguageRun", "LanguageText", "LibraryCalls", "NewServerUse", "TypeParameterComparison")

# Each struct has a constructor that takes a text. So nearly each call of a type succeeds, and its result names the constructor.
const TYPE_PROGRAM = """
    struct Small
        number::Int
    end

    struct Twice
        count::Int
        function Twice(count)
            return new(2 * count)
        end
    end

    struct Box{T}
        value::T
    end

    struct Duo{A,B}
        first::A
        second::B
    end

    struct Kind{T}
    end

    struct Holder
        box::Union{Nothing,Box{Small}}
        duos::Vector{Duo{Int,Small}}
        twice::Union{Nothing,Twice}
    end

    mutable struct Cell{T}
        items::Vector{T}
        next::Union{Nothing,Cell{T}}
    end

    function Small(value::String)
        return string("a small of ", value)
    end

    function Twice(value::String)
        return string("a twice of ", value)
    end

    function Holder(value::String)
        return string("a holder of ", value)
    end

    function Box{T}(value::String) where {T}
        return string("a box of ", value)
    end

    function Duo{A,B}(value::String) where {A, B}
        return string("a duo of ", value)
    end

    function Kind{T}(value::String) where {T}
        return string("a kind of ", value)
    end

    function Cell{T}(value::String) where {T}
        return string("a cell of ", value)
    end

    function Cell{T}() where {T}
        return Cell{T}(T[], nothing)
    end

    function open_value(value)::Any
        return value
    end

    function make_item(type, value)::Any
        return type(value)
    end

    function make_none(type)::Any
        return type()
    end

    function make_filled(kind, value)::Any
        return kind{typeof(value)}(value)
    end

    function take_element(items::Vector{T})::Any where {T}
        return T
    end

    function take_part(kind::Kind{T})::Any where {T}
        return T
    end

    function take_value(box::Box{T})::Any where {T}
        return T
    end

    function take_second(duo::Duo{A,B})::Any where {A, B}
        return B
    end

    function describe_result(value)::String
        if value isa String
            return value
        end
        return string("a value of ", nameof(typeof(value)))
    end

    @noinline function name_it(value)::Int
        return 0
    end
    """

"The text of a type that takes at most `depth` other types in braces into each other."
function make_type_text(random, depth)
    (depth == 0 || rand(random, 1:3) == 1) && return rand(random, ["Small", "Small", "Twice", "Int", "Holder"])
    part() = make_type_text(random, depth - 1)
    form = rand(random, 1:6)
    form <= 2 && return "Box{$(part())}"
    form == 3 && return "Duo{$(part()),$(part())}"
    form == 4 && return "Vector{$(part())}"
    form == 5 && return "Kind{$(part())}"
    return "Cell{$(make_type_text(random, 0))}"
end

"The text of a value. Most types in braces of it come from values that only the run knows."
function make_typed_value(random, depth)
    depth == 0 && return rand(random, ["Small(1)", "Small(1)", "Twice(3)", "2"])
    part() = "open_value($(make_typed_value(random, depth - 1)))"
    form = rand(random, 1:9)
    form <= 3 && return "Box($(part()))"
    form == 4 && return "Duo($(part()), $(part()))"
    form == 5 && return "Holder(nothing, Duo{Int,Small}[], nothing)"
    form == 6 && return "Kind{$(make_type_text(random, depth - 1))}()"
    form == 7 && return "$(make_type_text(random, depth - 1))[]"
    form == 8 && return "make_filled(open_value(Box), $(part()))"
    return "make_none(open_value(Cell{$(make_type_text(random, 0))}))"
end

"A program whose function `run_type` takes a type from a value and calls it, and methods of `name_it` for random types, which the run can make or not. Its start function prints the result."
function make_type_program(random)
    value = make_typed_value(random, 2)
    type = rand(random, ["typeof(open_value($value))", "typeof(open_value($value)).parameters[1]", "take_value(open_value(Box(open_value($value))))", "take_second(open_value(Duo(1, open_value($value))))",
                         "take_element(open_value($(make_type_text(random, 2))[]))", "take_part(open_value(Kind{$(make_type_text(random, 2))}()))"])
    call = rand(random, 1:4) == 1 ? "make_item(type, $(make_typed_value(random, 1)))" : "make_item(type, \"b\")"
    named = unique(make_type_text(random, 2) for _ in 1:rand(random, 2:8))
    methods = join("\n@noinline function name_it(value::$named_type)::Int\n    return $place\nend\n" for (place, named_type) in pairs(named))
    return """
        $TYPE_PROGRAM$methods
        function run_type()::String
            try
                type::Any = $type
                value = $call
                return string(describe_result(value), " ", name_it(value))
            catch failure
                return string("no value: ", nameof(typeof(failure)))
            end
        end
        """
end

const START_TYPE = "\nfunction start_type(arguments::Vector{String})::Int\n    println(run_type())\n    return 0\nend\n"

"""
Build `count` random programs as executables. Return how many gave a value in stock Julia, how many gave another result than there, and how many calls have a form that Giulia does not have. Such a call
is a difference when Julia gives a value.
"""
function compare_called_types_in_files(random, count)
    values = different = no_form = 0
    mktempdir() do folder
        with_new_server(folder) do send
            # `Vector{Int}(items)` is a method of the library, and each program is a branch of `main`.
            first(send("set", "main"; input = CALL_LIBRARY)) == 0 || error("the library has an error")
            for index in 1:count
                text = make_type_program(random)
                branch = "type-$index"
                send("branch", branch, "main")
                code, answer = send("set", branch; input = text * START_TYPE)
                path = joinpath(folder, branch)
                code == 0 && ((code, answer) = send("build", branch, "start_type(Vector{String})", path))
                if code != 0
                    different += 1
                    println("The edit or the build of a program failed: $(first(answer, 1000))\nin the program:\n$text\n")
                    continue
                end
                expected = Core.eval(define_in_julia(text; is_interpreted = true), :(run_type()))
                found = chomp(read(ignorestatus(pipeline(`$path`; stderr = devnull)), String))
                rm(path)
                has_value = !startswith(expected, "no value: ")
                values += has_value
                if !has_value && found == "no value: MissingFormError"
                    no_form += 1
                elseif found != expected
                    different += 1
                    println("A file gives $(repr(found)), and stock Julia gives $(repr(expected)), in the program:\n$(chopprefix(text, TYPE_PROGRAM))\n")
                end
            end
        end
    end
    return (; values, different, no_form)
end

"The comparisons of a type that only the run knows: `count` programs that call one, and as many types whose parts only the run knows."
function compare_run_types(random, count)
    counts = compare_called_types_in_files(random, count)
    differences, part_counts = compare_types_with_run_parts(random, count)
    foreach(println, differences)
    return (; counts..., different = counts.different + length(differences), types_with_run_parts = part_counts["a type"] - part_counts["a stop"])
end
