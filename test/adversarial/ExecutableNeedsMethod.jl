# A look at the joined branch `editor-build-speed`, before its land. `giulia build` now searches the values for an open call by the names of their types (`server/ExecutableSlots.gl`). Each program here makes a value only
# in one way, and an open call selects a method for it by a type above the type of the value, or by a type that only the run makes. A file that misses the method ends with an internal error. Stock Julia gives the output.
#
#   julia --project test/runtests.jl test/adversarial/ExecutableNeedsMethod.jl

load_helpers("NewServerUse", "InstanceUse", "ExecutableComparison", "CallComparison", "LanguageRun", "LanguageText")

const NEED_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "list.gl", "range.gl", "array.gl", "function.gl", "text.gl", "character.gl",
                                                   "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl", "conversion.gl", "iterator.gl", "view.gl"]), "\n") * "\n" * TEXT_FUNCTIONS

const NEED_START = """
    abstract type Shape end
    struct Small <: Shape
        number::Int
    end
    struct Other <: Shape
        text::String
    end
    struct Kind{T}
    end
    struct Held{T}
        value::T
    end
    @noinline function make_small(number::Int)
        return Small(number)
    end
    @noinline function hide(value::Any)::Any
        return value
    end
    """

"A method of `describe_N` for a type, which only a value of this type needs, and a call of it with a value."
select(type, value; rest = "") = """
    $rest
    @noinline function describe_N(value)::String
        return "another"
    end
    @noinline function describe_N(value::$type)::String
        text = "selected"
        for index in 1:2
            text = string(text, " ", index)
        end
        return text
    end
    @noinline function start_N()
        values = Any[$value, 2.5]
        println(describe_N(values[1]), " ", describe_N(values[2]))
    end
    """

"The same, but the program makes the value with `hold_N` from an open value, so only the run knows its type."
select_made(type, made; value = "Small(1)", rest = "") = """
    $rest
    @noinline function hold_N(value)
        return $made
    end
    @noinline function describe_N(value)::String
        return "another"
    end
    @noinline function describe_N(value::$type)::String
        text = "selected"
        for index in 1:2
            text = string(text, " ", index)
        end
        return text
    end
    @noinline function start_N()
        values = Any[$value, 2.5]
        println(describe_N(hold_N(values[1])), " ", describe_N(hold_N(values[2])))
    end
    """

const LIST = """
    struct Row_N <: AbstractVector{Small}
        items::Vector{Small}
    end
    function Base.length(row::Row_N)
        return length(row.items)
    end
    function Base.getindex(row::Row_N, place::Int)
        return row.items[place]
    end
    """

const RADIUS = """
    struct Radius_N
        size::Int
    end
    function Base.convert(::Type{Radius_N}, value::Int)
        return Radius_N(value * 2)
    end
    function Base.convert(::Type{Radius_N}, value::String)
        return Radius_N(ncodeunits(value))
    end
    """

const NEEDS = [
    # The names of the types above the type of a value.
    "AbstractVector of an own list" => select("AbstractVector", "Row_N([Small(1)])"; rest = LIST), "AbstractVector{Small} of an own list" => select("AbstractVector{Small}", "Row_N([Small(1)])"; rest = LIST),
    "AbstractVector{<:Shape} of an own list" => select("AbstractVector{<:Shape}", "Row_N([Small(1)])"; rest = LIST), "a type parameter of an own list" => select("AbstractVector{T}", "Row_N([Small(1)])"; rest = LIST) |> text -> replace(text, "AbstractVector{T})::String" => "AbstractVector{T})::String where {T}"),
    "AbstractVector of a range" => select("AbstractVector", "1:2"), "AbstractVector{Int} of a range" => select("AbstractVector{Int}", "1:2"), "AbstractUnitRange of a range" => select("AbstractUnitRange", "1:2"), "AbstractRange of a range" => select("AbstractRange", "1:2"),
    "OrdinalRange of a range with a step" => select("OrdinalRange", "1:2:5"), "AbstractVector of a list" => select("AbstractVector", "[Small(1)]"), "AbstractArray of a list" => select("AbstractArray", "[Small(1)]"), "Vector of a list" => select("Vector", "[Small(1)]"),
    "Vector{<:Shape} of a list" => select("Vector{<:Shape}", "[Small(1)]"), "Vector{Shape}" => select("Vector{Shape}", "Shape[Small(1)]"), "a list with nothing" => select("Vector{Union{Nothing,Small}}", "Union{Nothing,Small}[Small(1)]"),
    "AbstractString of a text" => select("AbstractString", "\"a\""), "AbstractString of a part of a text" => select("AbstractString", "SubString(\"abc\", 1, 2)"), "Integer" => select("Integer", "1"), "Real" => select("Union{Real,Nothing}", "nothing"),
    "Signed" => select("Signed", "Int32(1)"), "Unsigned" => select("Unsigned", "UInt8(1)"), "AbstractChar" => select("AbstractChar", "'a'"), "Integer of a Bool" => select("Integer", "true"), "Number of an own number" => select("Meters_N", "Meters_N(1)"; rest = "struct Meters_N <: Real\n size::Int\nend"),
    "Real of an own number" => select("Integer", "Meters_N(1)"; rest = "struct Meters_N <: Integer\n size::Int\nend"), "AbstractDict of a Dict" => select("AbstractDict", "Dict(1 => Small(1))"), "AbstractDict of an IdDict" => select("AbstractDict", "IdDict{Any,Any}(1 => 2)"),
    "AbstractSet of a Set" => select("AbstractSet", "Set([1])"), "AbstractDict of an own table" => select("AbstractDict{Int,Small}", "Table_N(1)"; rest = "struct Table_N <: AbstractDict{Int,Small}\n size::Int\nend"),
    "Function of a closure" => select("Function", "number::Int -> Small(number)"), "Function of a function" => select("Function", "make_small"), "Union of a number and a function" => select("Union{Int,Function}", "make_small"), "Union of a function and a list" => select("Union{Function,Vector{Int}}", "make_small"),
    "Function of an own struct" => select("Function", "Adder_N(1)"; rest = "struct Adder_N <: Function\n step::Int\nend"), "Type" => select("Type", "Small"), "Type{Small}" => select("Type{Small}", "Small"), "Type{<:Shape}" => select("Type{<:Shape}", "Small"), "DataType" => select("DataType", "Small"),
    "Type{<:Vector}" => select("Type{<:Vector}", "Vector{Small}"), "UnionAll" => select("UnionAll", "Held"), "Type of a Union" => select("Type{Union{Int,String}}", "Union{Int,String}"), "Union" => select("Union{Int,Type}", "Small"),
    "Exception of BoundsError" => select("Exception", "BoundsError([1], 2)"), "Exception of an own one" => select("Exception", "Stop_N(1)"; rest = "abstract type Fault_N <: Exception end\nstruct Stop_N <: Fault_N\n size::Int\nend"),
    "Ref" => select("Ref", "Ref(Small(1))"), "Ref{Small}" => select("Ref{Small}", "Ref(Small(1))"), "IO of an IOBuffer" => select("IO", "IOBuffer()"), "Pair{<:Any,Small}" => select("Pair{<:Any,Small}", "1 => Small(1)"), "Val" => select("Val{:a}", "Val(:a)"),
    "Tuple" => select("Tuple", "(Small(1), 2)"), "Tuple{Shape,Any}" => select("Tuple{Shape,Any}", "(Small(1), 2)"), "Tuple{Vararg{Small}}" => select("Tuple{Vararg{Small}}", "(Small(1), Small(2))"), "NTuple" => select("NTuple{2,Small}", "(Small(1), Small(2))"),
    "Tuple{}" => select("Tuple{}", "()"), "NamedTuple" => select("NamedTuple", "(a = Small(1),)"), "@NamedTuple" => select("@NamedTuple{a::Small}", "(a = Small(1),)"), "a union with a tuple" => select("Union{Nothing,Tuple{Small,Int}}", "(Small(1), 2)"),
    "Held{Tuple{Small,Int}}" => select("Held{Tuple{Small,Int}}", "Held((Small(1), 2))"), "Held{<:Tuple}" => select("Held{<:Tuple}", "Held((Small(1), 2))"), "Held{<:Shape}" => select("Held{<:Shape}", "Held(Small(1))"),
    "a parameter in a type above" => select("Holder_N{Small}", "Cell_N(Small(1))"; rest = "abstract type Holder_N{T} end\nstruct Cell_N{T} <: Holder_N{T}\n value::T\nend"),
    "two steps to the type above" => select("Upper_N", "Cell_N(Small(1))"; rest = "abstract type Upper_N end\nabstract type Holder_N{T} <: Upper_N end\nstruct Cell_N{T} <: Holder_N{T}\n value::T\nend"),
    # Types that only the run makes.
    "made list" => select_made("Vector{Small}", "[value]"), "made list of the type" => select_made("AbstractVector{Small}", "[value]"), "made Held" => select_made("Held{Small}", "Held(value)"), "made Pair" => select_made("Pair{Small,Small}", "value => value"),
    "made tuple" => select_made("Tuple{Small,Int}", "(value, 1)"), "made tuple in Held" => select_made("Held{Tuple{Small,Int}}", "Held((value, 1))"), "made names in Held" => select_made("Held{@NamedTuple{a::Small}}", "Held((a = value,))"), "made list of tuples" => select_made("Vector{Tuple{Small,Int}}", "[(value, 1)]"),
    "made Ref" => select_made("Ref{Small}", "Ref(value)"), "made Dict" => select_made("Dict{Small,Int}", "Dict(value => 1)"), "made Set" => select_made("AbstractSet{Small}", "Set([value])"), "made Some" => select_made("Some{Small}", "Some(value)"),
    "made type of a tuple" => select_made("Type{Tuple{Small,Int}}", "typeof((value, 1))"), "made Held of the type above" => select_made("Holder_N{Small}", "Cell_N(value)"; rest = "abstract type Holder_N{T} end\nstruct Cell_N{T} <: Holder_N{T}\n value::T\nend"),
    # A type that the program makes first in a field or a tuple, and that a later method names.
    "a function in a field" => """
        struct Button_N{F,G}
            action::F
            others::Vector{G}
        end
        @noinline function press_N(value)
            return value
        end
        @noinline function press_N(value::Button_N)
            actions = Any[value.others[1], 2]
            return actions[1](3)
        end
        @noinline function start_N()
            values = Any[Button_N(make_small, [make_small]), 2]
            println(press_N(values[1]), press_N(values[2]))
        end
        """,
    "a closure in a field with a type parameter" => """
        struct Button_N{F}
            action::F
        end
        @noinline function press_N(value)
            return value
        end
        @noinline function press_N(value::Button_N)
            actions = Any[value.action, 2]
            return actions[1](3)
        end
        @noinline function start_N()
            values = Any[Button_N(number::Int -> Small(number)), 2]
            println(press_N(values[1]), press_N(values[2]))
        end
        """,
    "a function in a tuple" => """
        @noinline function press_N(value)
            return value
        end
        @noinline function press_N(value::Tuple)
            return value[1](value[2])
        end
        @noinline function start_N()
            values = Any[(make_small, 4), 2]
            println(press_N(values[1]), press_N(values[2]))
        end
        """,
    "a function in a tuple with names in a struct" => """
        struct Menu_N{T}
            entries::T
        end
        @noinline function press_N(value, name::Symbol)
            return value
        end
        @noinline function press_N(value::Menu_N, name::Symbol)
            return getfield(value.entries, name)(5)
        end
        @noinline function start_N()
            values = Any[Menu_N((open = make_small, size = 1)), 2]
            println(press_N(values[1], :open), press_N(values[2], :open))
        end
        """,
    "functions in a dictionary" => """
        @noinline function start_N()
            actions = Dict{String,Any}("small" => make_small, "text" => (number -> string(number, "!")))
            for name in ["small", "text"]
                println(actions[name](6))
            end
        end
        """,
    # Methods of functions of the language for own values and for values of the language.
    "length and iterate of an own list" => """
        struct Bag_N
            items::Vector{Any}
        end
        function Base.length(bag::Bag_N)
            return 40 + length(bag.items)
        end
        function Base.iterate(bag::Bag_N, place::Int = 1)
            place > length(bag.items) && return nothing
            return (bag.items[place], place + 1)
        end
        @noinline function start_N()
            for value in Any[Bag_N(Any[Small(1), 2]), [1, 2], "abc", 1:3, (1, 2)]
                println(length(value))
                for item in value
                    println(item)
                end
            end
        end
        """,
    "equality, hash and order of an own value" => """
        struct Name_N
            text::String
        end
        function Base.:(==)(first::Name_N, second::Name_N)
            return lowercase(first.text) == lowercase(second.text)
        end
        function Base.hash(name::Name_N, seed::UInt64)
            return hash(lowercase(name.text), seed)
        end
        function Base.isless(first::Name_N, second::Name_N)
            return isless(lowercase(first.text), lowercase(second.text))
        end
        @noinline function start_N()
            entries = Dict{Any,Int}()
            entries[hide(Name_N("a"))] = 1
            entries[hide(Name_N("A"))] = 2
            entries[(Name_N("b"), 1)] = 3
            entries[(Name_N("B"), 1)] = 4
            println(length(entries), " ", entries[Name_N("a")], " ", entries[(Name_N("b"), 1)])
            values = Any[Name_N("b"), Name_N("A")]
            println(values[1] == values[2], " ", isless(values[2], values[1]), " ", (values[1], 1) == (Name_N("B"), 1), " ", values[1] in Any[1, Name_N("B")])
        end
        """,
    "the text of a value in a tuple in a field" => """
        struct Label_N
            text::String
        end
        function Base.show(io::IO, label::Label_N)
            print(io, "label ", label.text)
        end
        struct Page_N
            parts::Tuple
            more::Any
        end
        @noinline function start_N()
            values = Any[Page_N((Label_N("a"), 1), (left = [Label_N("b")],)), 2]
            println(values[1])
            println(string(values[1].parts), " ", repr(values[1].more))
        end
        """,
    "a convert of an own type" => """
        struct Radius_N
            size::Int
        end
        function Base.convert(::Type{Radius_N}, value::Int)
            return Radius_N(value * 2)
        end
        @noinline function add_N(items::Vector{T}, value) where {T}
            push!(items, value)
            return items
        end
        @noinline function start_N()
            items = Radius_N[]
            push!(items, 4)
            values = Any[items, 5]
            println(items[1].size, " ", length(values))
        end
        """,
    # The place asks for a method of `convert` that only the run selects.
    "a convert of an open value into an element" => """
        $RADIUS
        @noinline function start_N()
            items = Radius_N[Radius_N(1)]
            items[1] = hide(4)
            push!(items, hide("abc"))
            println(items[1].size, " ", items[2].size)
        end
        """,
    "a convert of an open value into a field" => """
        $RADIUS
        mutable struct Disc_N
            radius::Radius_N
            other::Union{Nothing,Radius_N}
        end
        @noinline function start_N()
            disc = Disc_N(hide(4), nothing)
            disc.other = hide("abc")
            println(disc.radius.size, " ", disc.other.size)
        end
        """,
    "a convert in a method with a type parameter" => """
        $RADIUS
        @noinline function add_N(items::Vector{T}, value) where {T}
            push!(items, value)
            return T[value, items[1]]
        end
        @noinline function start_N()
            lists = Any[Radius_N[], Int[], Any[]]
            for list in lists
                println(length(add_N(list, hide(4))))
            end
            println(lists[1][1].size, " ", lists[2][1], " ", lists[3][1])
        end
        """,
    "a convert of a result and of a keyword" => """
        $RADIUS
        @noinline function get_N(value)::Radius_N
            return value
        end
        @noinline function take_N(; radius::Radius_N = Radius_N(1))
            return radius.size
        end
        @noinline function start_N()
            println(get_N(hide(4)).size, " ", get_N(hide("abcd")).size, " ", take_N(; radius = get_N(hide(5))))
        end
        """,
    "a convert into a value of a dictionary" => """
        $RADIUS
        @noinline function start_N()
            entries = Dict{Symbol,Radius_N}()
            entries[:a] = hide(4)
            entries[:b] = hide("abc")
            println(entries[:a].size, " ", entries[:b].size)
        end
        """,
    "a convert that makes a value for another call" => """
        $RADIUS
        @noinline function describe_N(value)::String
            return "another"
        end
        @noinline function describe_N(value::Radius_N)::String
            text = "radius"
            for index in 1:value.size
                text = string(text, index)
            end
            return text
        end
        struct Holder_N{T}
            place::T
        end
        @noinline function start_N()
            holder = Holder_N{Radius_N}(hide(2))
            values = Any[holder.place, 3]
            println(describe_N(values[1]), " ", describe_N(values[2]))
        end
        """,
]

"The error output without the line about the origin of the file."
drop_origin(text) = first(split(text, r"\n?[^\n]*: made from program"))

@testset "an executable has each method that a call can select" begin
    numbered = [replace(text, r"_N\b" => "_$index") for (index, (name, text)) in enumerate(NEEDS)]
    chosen = parse.(Int, split(get(ENV, "NEEDS", "")))
    isempty(chosen) && (chosen = collect(eachindex(NEEDS)))
    program_module = Module(:Program)
    Core.eval(program_module, Meta.parseall(NEED_START * join(numbered)))
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    found_ends = []
    mktempdir() do folder
        with_new_server(joinpath(folder, "store"); seed = 7) do send
            for index in chosen
                name = first(NEEDS[index])
                path, file = mktemp(folder)
                redirect_stdout(() -> Base.invokelatest(getglobal(program_module, Symbol("start_$index"))), file)
                close(file)
                expected = replace(read(path, String), r"(Main\.)?Program\." => "")
                text = "# group main.gl\n\n" * NEED_LIBRARY * NEED_START * numbered[index] * "function main(words::Vector{String})::Int\n    start_$index()\n    return 0\nend\n"
                code, answer = send("branch", "case$index", "main")
                code, answer = send("set", "case$index", "--whole"; input = text)
                if code != 0 || !contains(answer, "\"errors\": []")
                    println(report, index, "\t", name, "\tREFUSED\t", first(replace(chopprefix(answer, r"^.*?\"errors\": "s), '\n' => ' '), 700))
                    flush(report)
                    continue
                end
                file = joinpath(folder, "file$index")
                code, answer = send("build", "case$index", "main(Vector{String})", file)
                if code != 0
                    println(report, index, "\t", name, "\tNO FILE\t", first(replace(answer, '\n' => ' '), 700))
                    flush(report)
                    continue
                end
                code, output, errors = run_executable(file)
                is_same = (code, output, errors) == (0, expected, "")
                println(report, index, "\t", name, "\t", is_same ? "same" : "DIFFERENT\t$code\t$(repr(output))\t$(repr(expected))\t$(repr(drop_origin(errors)))")
                flush(report)
                is_same || push!(found_ends, name => (code, output, expected, drop_origin(errors)))
            end
        end
    end
    report === devnull || close(report)
    @test found_ends == []
end
