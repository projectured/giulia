# The texts that use the whole language: programs, the definitions of the compiler, and pieces of text for each place of a definition.

const TEXT_FUNCTIONS = read(joinpath(CompilerInJulia.FOLDER, "Text.gl"), String)
const DESCRIPTION_FUNCTIONS = TEXT_FUNCTIONS * read(joinpath(@__DIR__, "Descriptions.gl"), String)
const LANGUAGE_PROGRAM = DESCRIPTION_FUNCTIONS * read(joinpath(@__DIR__, "LanguageProgram.gl"), String)

"The text of a group of the library without the numbers of the names and without the first comment, which belongs to the group."
read_library_group(name) = replace(read(joinpath(dirname(@__DIR__), "library", "library", name), String), r"[₀-₉]+" => "", r"^(#.*\n)+\n" => "")

"The groups of the library with a method of `convert`, and those that they use."
const CONVERT_LIBRARY = string(join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "list.gl", "range.gl", "array.gl", "function.gl", "text.gl", "character.gl",
                                                              "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl", "conversion.gl"]), "\n"), "\n", TEXT_FUNCTIONS)

# The struct of a pair and the method of `a => b`, for a program that needs nothing more of the group of the library. Stock Julia has its own ones.
const PAIR_TEXT = """
    struct Pair{A, B}
        first::A
        second::B
    end
    function Base.:(=>)(first::A, second::B)::Pair{A,B} where {A, B}
        return Pair{A,B}(first, second)
    end
    """

# Each form of a closure, of a local function, of the call of a value, of the type of a value, and of a scoped value.
const CLOSURE_PROGRAM = """
    # How deep the walk is.
    const DEPTH = ScopedValue(0)                 # each call adds one
    const NAMES = ScopedValue{Union{Nothing,Vector{String}}}(nothing)

    function walk(limit::Int)::Int
        names = String[]
        with(DEPTH => DEPTH[] + 1, NAMES => names) do
            # The last call finds the limit.
            DEPTH[] < limit && walk(limit)
        end
        size = with(() -> walk(limit - DEPTH[]), DEPTH => limit)
        return size + with(get_size, NAMES => nothing) + with(NAMES => ["a", "b"], DEPTH => 0) do
            size = walk(1)
            return size
        end
    end

    # Sum the places of the boxes.
    function sum_places(boxes::Vector{Box}, limit::Int, show!)::Int
        total = 0
        count = 0                                # the boxes that count
        # A local function with one value, and one with a block.
        is_wide(box) = box.size > limit
        function add!(size::Int)::Int            # adds one
            total = total + size
            size > limit || return 0
            return add!(size - limit)
        end
        each(boxes) do box                       # each box
            # only the wide ones
            is_wide(box)::Bool || return
            add!(box.size)
            show!(box.name)
        end
        each(() -> (count = count + 1), boxes)
        each(box -> is_wide(box) && push!(boxes, box), boxes)
        sizes = map(boxes, function (box::Box, scale::Int)
            size = box.size * scale
            return size
        end)
        return total + count
    end

    function make_tools(limit, tools::Vector{Tool})
        tools[1].show(limit)(2)
        tools[1].width::Int > (limit - 1)::Int && tools[1].show(limit)
        choose = (a, b::Int) -> a -> b -> a + b + limit
        if any(tools) do tool
            size = tool.width
            return size > limit && !tool.is_open(size)::Bool
        end
            return [() -> nothing, choose(1, 2), x -> x, (::Int, x) -> x]
        end
        return call(limit; on_click = (x::Int) -> x, on_key = function (key, count)
            # The keys come one by one.
            for index in 1:count
                push!(key, index)
            end
            return map(key) do
                return try_all(key)
                # the last one
            end
        end, name = :tools)
    end

    # Keywords in the call of a value, in a closure and in a local function.
    function draw_all(draw::Function, tools::Vector{Tool}; options...)
        size = 3
        paint(text; width::Int = size, options...) = draw(text; width, options...)
        function show!(; text, limit = text)     # the text
            # Only its keywords.
            return tools[1].show(text; limit, size = limit)
        end
        resize = (a, b::Int; size::Int, scale = size) -> a * size + b * scale
        show!(; text = "a")
        draw(; size)
        each(tools; count = 2) do tool
            tool.show(; limit = 1)
        end
        tools[2].show(1, 2; limit = 3) do key
            push!(tools, key)
            return key
        end
        pick = (; a = 1, b...) -> a
        take = (; a) -> a
        return [paint("text"; (width = 2,)...), resize(1, 2; size = 4), pick, take]
    end
    """

# Each form of a type parameter, of a type with something in braces, and of a name for a type.
const TYPE_PARAMETER_PROGRAM = """
    # A box of one value.
    struct Box{T}
        value::T                                 # the value
    end

    mutable struct Couple{K, V<:Item} <: Base{K,Vector{V}}
        first::K
        second::Union{Nothing,V}
        others::Vector{Couple{K,<:Item}}

        # Without a second value.
        function Couple(first::K) where {K}
            return new{K,Item}(first, nothing, Couple{K,<:Item}[])
        end

        function Couple(first, others::Vector{Couple{K,<:Item}}) where {K}
            second = others[1].second
            return new{K, typeof(second)}(first, second, others) # the second type is that of a value
        end
    end

    abstract type Base{K, V} end

    abstract type List{T<:Union{Nothing,Item}} <: Base{Int,T} end

    const Cell = Box{Any}

    const Size = Int

    const Shapes = Union{Nothing,Box{<:Item},Vector}

    # The type of a function stands at each place of a type.
    function change(::typeof(double), verb::Union{Nothing,typeof(+)} = nothing; other::typeof(<) = <)::typeof(double)
        verbs = Vector{typeof(double)}(undef, 1)
        verb = verbs[1]::typeof(double) # as it is
        return hasmethod(change, Tuple{typeof(double), typeof(verb)}) || Box{typeof(!)}(!) isa Box{<:typeof(double)}
    end

    # The first value that fits.
    function find_value(boxes::Vector{Box{T}}, other::S, ::Type{T}; size::S = 3)::Union{Nothing,T} where {T, S<:Vector{T}} # or nothing
        for box in boxes
            box isa Box{Int} && return box.value::T
            box isa Couple{Int,<:Item} && return T(size)
        end
        return Box{T}(other)
    end

    function draw(::Val{K}, theme::Val{:dark}, places::Val{-1}, flag::Val{true}, any::Val, type::Type, box::Box, items::Vector{T}) where {K, T}
        values = Vector{T}[]
        push!(values, T[])
        name = K
        kind = Box{Vector{T}}
        draw(Val(:dark), Val{:dark}(), Val{K}(), Val{12}(), Couple{T,Item}(name; size = 3), NTuple{2,Int}(values), NTuple{K,T}(values), kind)
        is_known = hasmethod(draw, Tuple{Box{T}, Type{Int}, Val{:dark}, Val{K}, Vector{<:T}})
        first = invoke(draw, Tuple{Val{K},Vector{<:T}}, kind, (values, name)::Tuple{Vector,Type{T}})
        return Couple{T,Item}(1) do value::Box{T}
            return T(value)
        end
    end

    # The count of the parts is a type parameter, and a number is a part of a type.
    struct Point{N,T} <: Shape{N,true}
        parts::NTuple{N,T}
        others::Tuple{String,Vararg{Vector{T},N}}
    end

    function rebuild(point::Point{N,T}, other::Point{2,<:Real}, tag::Tag{-3}) where {N, T}
        for index in 1:N
            point isa Point{N,Int} && return Tag{false}(index + N)
        end
        return Point{N,T}(point.parts)::Point{N,T}
    end

    @noinline function wrap(a, b::Vector{<:Vector{<:Any}}, c::Couple{Int,<:Any}, d::Tuple{S,NTuple{2,T}}) where S<:T where {T<:Any}
        return Box{Couple{<:S,T}}(a)
    end
    """

"The definitions of a program that has an empty line between two of them. An empty line in a definition comes before an indented line."
split_definitions(program) = String.(split(program, r"\n\n(?=\S)"))

# What each value of a struct keeps.
const MAINTAINED_PROGRAM = """
    mutable struct List
        items::Vector{Int}
        count::Int                               # the items in use
    end

    # The place of the last item is in the array.
    maintains(List, list -> 0 <= list.count && list.count <= length(list.items)) # each method

    struct Share
        value::Int
    end

    maintains(Share, share -> is_share(share.value))
    """

# Each form of a macro: its line, its methods with a `quote`, and its calls as a definition, as a statement and as a value.
const MACRO_PROGRAM = """
    # The macro makes a function that goes back to 1 behind a limit.
    macro wrap_at end

    macro wrap_at(limit, target)
        name = get_name(target)                  # the word behind `function`
        fields = [:first, :second]
        return quote
            # One step.
            function \$name(position::Int, rest::\$(find_type(limit))...)
                if position == \$limit
                    return \$(is_number(limit) || :(get_start(\$limit)))
                end
                @log "a step" position
                return position + 1              # the next place
            end

            mutable struct \$(join_names(name, "State")) <: State{\$limit}
                position::Union{Nothing,\$name} = \$limit
                \$(fields...)
            end
        end
    end

    macro log(parts...)
        parts == () && return :(\$(first(parts)).\$name = [\$(parts...)])
        return :(print_line(\$(parts...)))
    end

    @wrap_at 100 function wrap end               # up to 100

    @domain begin
        abstract type JsonDocument <: Document end

        struct JsonNothing <: JsonDocument       # `null`
        end

        const START = [1, 2]
    end

    @document struct JsonBool <: JsonDocument
        "What the user sees."
        value::Bool = true
        # The steps back.
        undo_capacity::Int = 100
    end

    @save_state

    const TABLE = @make_table(Int, 4)

    function find_place(places::Vector{Int}, value)
        @log "a line" value
        count = @count(place -> place == value, places) + 1
        value == 0 && @log count
        @gestures begin
            KeyPress('n') => "a new line" => count
            value.name => (() -> tell(2))
        end
        return @find_case(value, begin
            1 => "one"
        end)
    end
    """

# Each form of a text with values in it.
const JOINED_TEXT_PROGRAM = """
    # Write a line about each box.
    function write_lines(boxes::Vector{Box}, limit::Int)::String
        lines = ""
        for index in 1:length(boxes)
            box = boxes[index]                   # one box
            line = "\$index: \$(box.name) has \$(box.size)\$(limit)mm"
            box.size > limit && (line = "\$line!=\\\$\$limit")
            lines = "\$lines\$(line)\\n\$(string(' ', "(\$(index + 1))", nothing))"
        end
        return lines
    end

    function write_table(name::String, limit::Int)
        text = "\$(")") \$("\\"\$name\\"")
    \$name.size \$(name)[1] \$name(\$(limit * 2 - 1)) \$(f(name, "a", 'b')) \$(limit == 1 || !g(limit))
    "
        return string(text, "\$text", string(), 1.5, :size, "\$(limit)é\$(limit)_\$limit\\\\")
    end

    function write_report(name::String, limit::Int)
        lines = \"\"\"
            The list of \$name:

              - \$(f(name, "a")) and "\$limit"
            \"\"\"
        return f(lines, \"\"\"\$name has \$(limit)mm\"\"\", \"\"\"\$limit
              \\\$ \$(f("a \$name"))
            \$(name)é\"\"\")
    end
    """

# Each form of a tuple: its types, its values, the places that get its parts, and the names in a loop and in an argument.
const TUPLE_PROGRAM = """
    struct Line
        first::Tuple{Int,Int}
        corners::NTuple{4,Point}
        notes::Vector{Tuple{String,Any}}
        empty::Tuple{}
        mixed::Union{Nothing,Tuple{Int,Tuple{Label}}}
    end

    # Take pairs apart.
    function sum_pairs(pairs::Vector{Tuple{Int,Int}}, line::Line)::Tuple{Int,String}
        total, text = 0, "none"
        for (left, right) in pairs               # each pair
            total = total + left * right
        end
        for (only,) in [(1,), (2,)]
            total = total + only
        end
        for part in (1, "a", nothing)
            tell(part)
        end
        pairs[1], line.first = (3, 4), pairs[2]
        (first,) = get_one()
        _, second = pairs[1]
        first, second = second, first
        x[first], line.first, _ = get_three(line)
        pair = (first, second)
        pair[1] == 3 || return (total, text)
        pair == (4, 3) && return ()
        first > 3 && ((first, second) = (second, first))
        return (pair[2], text)
    end

    function make_pairs(pairs, others)
        add = map(((left, right),) -> left + right, pairs)
        more = map(((left, _)::Tuple{Int,Any}, scale::Int) -> (left, scale), pairs, others)
        each(pairs) do (left, right)
            tell(left)
            tell(right)
        end
        each(pairs, others) do (left, right), other::Int
            total = left + right
            tell((total, other))
        end
        return [(x -> (x, x))(1), ((),), (add, (more,)), (Tuple{Int,Int}[], NTuple{4,Int}[])]
    end
    """

# Each form of a task: `@async` with a value and with a block, a task that starts later, a wait, and the condition on which tasks wait.
const TASK_PROGRAM = """
    # A gate that opens one time.
    mutable struct Gate
        is_open::Bool
        change::Base.Condition                   # the tasks that wait
        tasks::Vector{Task}
    end

    function Base.wait(gate::Gate)
        while !gate.is_open
            wait(gate.change)
        end
        return
    end

    # Compute both parts, each one in its task.
    function compute_parts(gate::Gate, change::Union{Nothing,Base.Condition}, items)::Tuple{Int,Int}
        first = @async compute_part(items, 1)    # the first part
        second = @async begin
            # The gate opens after the first part.
            wait(gate)
            return compute_part(items, 2) + fetch(first)::Int
        end
        late = Task(() -> notify(gate.change, 5; all = false))
        push!(gate.tasks, @async yield())
        push!(gate.tasks, schedule(late))
        tasks = [(@async wait(late)), Task(get_one), schedule(Task(get_one), Stop(); error = true)]
        gate.is_open = notify(gate.change) == 0
        disable_sigint() do
            notify(gate.change)
        end
        try
            wait(second)
        catch exception
            exception isa TaskFailedException && throw(exception.task.exception)
            schedule(second, InterruptException(); error = true)
        end
        each(items) do item
            @async tell(item)
            push!(tasks, @async begin
                for part in item
                    current_task().state === :done && return
                    yield()
                end
            end)
        end
        return (fetch(first), fetch(second))
    end

    # What many tasks count.
    mutable struct Tally{T}
        "The finished parts."
        @atomic count::Int
        @atomic last::Union{Nothing,T}           # the last part
        @atomic other
        name::String
    end

    function count_parts(tally::Tally, items)::Int
        for item in items
            push!(tally.tasks, Threads.@spawn count_part(tally, item))
            push!(tally.tasks, Threads.@spawn :interactive begin
                wait(item)
                @atomic find_tally(item).count += 1
            end)
        end
        size = @atomic tally.count
        @atomic tally.count += size              # one step
        @atomic tally.count = @atomic(tally.count) + 2
        size = (@atomicswap :monotonic tally.count = size + 1) + @atomic(:acquire, tally.count)
        isempty(items) || @atomic tally.last = items[1]
        task = (Threads.@spawn yield()).queue
        GC.@preserve items tally write_parts(pointer(items), tally) # in one line
        first = GC.@preserve items begin         # the first one
            # from its address
            address = pointer(items)
            unsafe_load(address)
            # the end
        end
        GC.@preserve tally for item in items
            size = (GC.@preserve item read_size(item)) + size # one part
        end
        ccall(:jl_set_task_tid, Cint, (Any, Cint), task, size - 1)
        return @atomic(tally.count) == 1 ? size : @atomic tally.count
    end
    """

# Each form of a tuple with names: its types, its values, and the read of a part.
const NAMED_TUPLE_PROGRAM = """
    struct Frame
        size::@NamedTuple{width::Int,height::Int}
        style::NamedTuple
        notes::Vector{@NamedTuple{text::String,value}}
        empty::@NamedTuple{}
        mixed::Union{Nothing,@NamedTuple{a::Tuple{Int,@NamedTuple{b::Label}}}}
    end

    # Make a frame.
    function make_frame(width::Int, frame::Frame, style::NamedTuple)::@NamedTuple{width::Int,frame}
        size = (width = width + 1, height = 4)   # its size
        note = (text = "a",)
        rows = [(name = :a, list = nothing), (name = :b, list = (; width))]
        size = (; width, height = size.height)
        style isa @NamedTuple{color::Int} && return (; width, frame)
        for row in rows
            tell((size[1], row.name))
        end
        found = @NamedTuple{name::Symbol,list::Union{Nothing,Symbol}}[]
        tell((;))
        draw((a = (b = (c = 1,),),), (1, (d = 2,)); style = (line = 1, fill = x -> x))
        return (; width = size.width, frame)
    end
    """

# Each form of a command, and the one name of a sign that a field can have.
const COMMAND_PROGRAM = """
    # A program that runs, with its input as `in`.
    mutable struct Runner
        in::IO
        commands::Vector{Cmd}
        out::IO
    end

    function make_runner(in_file::IO)
        return Runner(in_file, [`git`, ``], stdout)
    end

    # Make the command of a log.
    function make_log(folder::String, names::Vector{String}, limit::Int)
        command = `git -C \$folder log "--format=%h %s" -n\$(limit + 1) '*.jl' \$names` # each name is a word
        limit > 5 && (command = `\$command --name='\$folder' "\$folder/a b"c\\ d ''`)
        run(command; wait = false).exitcode == 0 && return getfield(command, :in)
        return success(`grep -c "\\"\\\$x\\\\" \$(names[1])/\$(limit)é`)
    end

    # The first word of a line, and a pattern with each sign that a text without `\$` has.
    const WORD = r"^\\s*(\\w+)"m

    function find_words(line::String, patterns::Vector{Regex} = [WORD, r""])
        line = replace(line, r"([a-z0-9])([A-Z])" => s"\\1 \\2", r"\\"\\\$(\\(|x)é\\\\"ix => "")
        (r"a").pattern == "\$(match(r"a|\\"b", line))" && push!(patterns, r"\\\\")
        return [found.match for pattern in patterns for found in eachmatch(pattern, line)]
    end

    function close_input(runner::Runner)
        write(runner.in, "end")
        runner.in = stdout
        for in_file in [runner.in, runner.out]
            close(in_file)
        end
        return runner.in === runner.out && !(runner.in isa IOBuffer)
    end
    """

# Each form of an argument and of a keyword that takes each other value of a call, and of a call, an array and a tuple with names with the elements of a list.
const LIST_CALL_PROGRAM = """
    struct Row
        cells::Vector{Int}
    end

    function Row(cells::Int...)
        return new(collect_cells(cells...))
    end

    struct Box{T}
        value::T
    end

    function collect_cells(cells...)
        return Int[]
    end

    function count_cells(title::String, ::Vector{Int}, cells::Union{Nothing,Int}...; limit::Int = 3,
                         name = title)::Int
        return length(cells) + limit
    end

    function join_cells(first::T, second::T = first, rest::T...) where {T}
        return (first, second, rest...)
    end

    function (row::Row)(values::Tuple{Vararg{Int}}...)
        return length(values)
    end

    function skip_cells(::Int...)
    end

    function count_all(title::String, items::Vector{Int}, pair, row::Row, callback)
        skip_cells(items...)
        collect_cells(items...)
        callback(pair...)
        count = count_cells(title, items, pair..., 3, (1, 2)...; limit = items[1])
        total = count_cells(title, items, (items..., 2)[2]...; limit = 4)
        box = Box{Int}(pair...)
        made = [Row(items...), Row(row.cells..., count)]
        parts = [Tuple(pair), Tuple(value + 1 for value in items if value > 2)]
        join_cells((value for value in items)...; (name => 1 for name in names)...)
        texts = join_cells([1, 2]..., pair[1]...)
        arrays = [[count, items...], Int[items..., total], Vector{Int}[[items...], made...],
                  [row.cells..., (1, 2)...]]
        pick = value -> collect_cells(value, items...)
        row.cells(items...)
        callback(pair..., collect_cells(items...)...)
        return row(pair...) + count_cells(title, items, items..., (1, pair...)...) +
               collect_cells(x -> x, items...)
    end

    function draw_cells(title::String, cells...; limit::Int = 3, options...)
        return count_cells(title, Int[], cells...; limit, options...)
    end

    function draw_all(title::String, items::Vector{Int}, options::NamedTuple; others...)
        style = (; limit = 3, options..., (name = title,)...)
        draw_cells(title; options...)
        draw_cells(title, items...; name = title, style..., limit = 5)
        pick = value -> draw_cells(value; (; others...)...)
        return draw_cells(title; limit = items[1], (; options..., others...)...) +
               draw_cells(title, 1, 2; others..., limit = 4)
    end

    function pick_cells(items::Vector{Int}, callback)
        pick = (first::Int, rest::Int...; limit = 3) -> (first, rest, limit)
        count = (values...) -> length(values)
        join_rest(title, texts...) = (title, texts)
        callback() do title, ::Int...
            count(items...)
            return title
        end
        callback(===, !==, isa, <:)
        return (pick(items...), join_rest("a", items...))
    end
    """

# The server finds the library by its name, so a program names one that each machine has.
const C_PROGRAM = """
    const LIBC = "libc.so.6"
    const LIBC_abs_is_pure = true
    const LIBC_getppid_is_pure = false
    function get_absolute(x::Int32)
        return ccall((:abs, LIBC), Int32, (Int32,), x)
    end
    function get_parent()
        return ccall((:getppid, LIBC), Int32, ())
    end
    function test_absolute()
        return get_absolute(Int32(0 - 5)) == Int32(5)
    end
    function test_parent()
        declares(outside_effect)
        return get_parent() != Int32(0)
    end
    """

# Each piece comes into the place of the `|` in each text.
const PIECES = [
    " if x < 1", "else", " else", "if", "elseif x", "end", " end", "\n\n", " -1", "-1", " - 1", "- 1", "*1", "* 1", " *1", "<1", "< 1",
    "== 1", "(1)", " (1)", "((1))", "()", " ()", ",", " ,", ", x", "true", " true", "true.x", "x.y", " x.y", ".y.z", ". y", " . y", ".1",
    "1.", " 1.x", "_", "__", " f(x)", "f(x)", "f (x)", "\n + 1", " +\n 1", "=x", "==x", "= = x", "\n\n.y", "#=c=#", "#=c=#(1)",
    " #=c=# (1)", "#=c=#.y", "::", "::Bool", ":: Bool", "\n::Bool", "1_0", "0x1", "1e1", "1 2", "\r\n", "\t", ";", ";;", " ;", "\\", "é",
    "@", "@ m", "(y = 1)", " (y = 1)", "[y = 1]", " [1]", "{1}", ".x", " .x", "' ", " '", "\"a\"", " \"a\"", "::Int(y = 1)",
    "::Int (y = 1)", "::Int[1]", "::Int{1}", "::Int.x", "::Int'", "::Int\"a\"", "y = 1", " y = 1", "::Int y = 1", "+ 1", " + 1",
    "::Int + 1", "1", " 1; y = 1", ";y = 1", ", y = 1", " where y", ":y", "-> 1", " = 1", "::Int = 1", "::Int::Int", "...", "::Int...",
    "!", "[1]", "[]", "[1, 2]", "[1,]", "[\n1\n]", "[x -1]", "[x - 1]", "[x\n-1]", "[x - \n1]", "[x]x", "[x](1)", "[end]", "[x; x]", "[x x]", "[x for x in x]",
    " [x]", "[x].y", "[x][1]", "[(x -1)]", "[f(x -1)]", "[x ,\n x\n, x]", "\"a\"f(1)", "\"a\" f(1)", "{Int}", "{Int}[]", "{Int,}", "{Int, Int}", "{ Int }",
    "{Vector{Int}}", "for y in x\nend", "for y in 1:x end", "for y = 1:x end", "for (y) in x end", "for y in x, z in x end", "for y in 1:2:3 end",
    "for y in x (z) end", "for y in x f(y) end", "for\ny in\nx\nend", "for y\nin x end", "for y in (1:x) end", "for y in x if true end end",
    "while x\nend", "while x; end", "while\nx\nend", "while x f(x) end", "while x (f(x)) end", "while true break end", "while true x = 1 end", "while end",
    "break", "continue", " break", "&& x", "|| x", " && x || x", "&x", " &x", " & x", "| x", "! x", "!(x)", "!(x, x)", "!x == x", "&(x, x)", "&&(x, x)",
    " != x", " <= x", " < x < x", "<< x", ">>> x", ">> x", " % x", " ÷ x", " ÷= x", " ∘ x", " ∘= x", " |> x", "|>x", " |>= x", "\"\"", "\"a\\\"\\\\\"", "\"a\\x41\"", "\"a\nb\"", "\"a\rb\"", "\"a\\\n b\"", "\"\$x\"", "\"\"\"\"\"\"",
    "\"é…\"", "\"\xff\"", "\"\u202e\"", "\"\0\"", "const A = 1", "const A = -1", "const A = - 1", "const A = \"a\"", "const A = B", "const A::Int = 1", "const A, B = 1",
    "const A = B = 1", "const\nA = 1", "const (A) = 1", "mutable struct B x::Int end", "mutable\nstruct B end", "mutable", "struct B const x::Int end",
    "ccall((:f, L), Int, (Int,), x)", "ccall((:f, L), Int, (Int), x)", "ccall((:f, L), Cvoid, ())", "ccall((:f, L), Cvoid, (),)", "ccall((:f, \"L\"), Int, ())",
    "ccall(:f, Int, ())", "ccall((:f, L,), Int, (Ptr{UInt8}, Int,), x, x,)", "ccall((: f, L), Int, ())", "ccall((f, L), Int, ())", "ccall((:f, L), Int)",
    "ccall((:f, L), Int, (Int,), x...)", "ccall((:f, L), (Int,), (Int,), x)", "ccall((:f, L), Int, (Int,), x; y)", "ccall((:f, L), Int, (Int,), x) + 1",
    "ccall", " push!(x, 1)", "error(\"a\")", "String(copy(x))", "String(x)", "Int(x)", "Vector{Int}(x)", "xor(x, x)", "length(x)", "copy", "@m", "::Int@m", "#c\n", "y", "\$x", "::Int\$x", "::Int!", "!x", "\\x", "'x'", "`a`", "\n(y = 1)", "::Int\n(y = 1)", "::Int\n.x",
    "^2", " ^ 2", "^-2", " ^ -2", "^ -x", "^2^3", "^-2^2", " -2^2", "-2^2", "-x^2", "- x ^ 2", "-(x)^2", "(-2)^2", "!x^2", "^ 1.5", "-1.5^2", "+2^2",
    "^(-2)", "^-(2)", "^+2", " ^\n2", "^ x ^ y", "1.5", "-1.5e3", "1.5f0", ".5", "1e", "1.5e", "1e1_0", "0x1p3", "1e309",
    "'a'", " 'a'", "'\\n'", "'\\''", "'''", "''", "'ab'", "'é'", "'😀'", "'\\x41'", "'\\0'", "'\$'", "'\\\$'", "'\"'", "'\\\"'", "'\t'", "'\\\\'",
    "'a'x", "'a''", "'a'.x", "'a'[1]", "'a'(1)", " 'a' < 'b'", "== 'a'", "'a'end", "Char(x)", "x[1]", "for c in \"ab\" end", "'\xff'",
    ":a", " :a", ":push!", ":end", ":true", ":+", ":(a)", ":1", ":\"a\"", ": a", ":a.b", ":a[1]", ":a :b", ":a:b", "::a", ":a == :b", " ? :a : :b",
    "[:a, :b]", "Symbol(x)", "Symbol(\"a b\")", ":π", ":a'", ":a(1)", ":.", ":.+", ":...", ":&&", ":=", ":-", "[:]", "f(:)",
    ", y::Int = 2", ", y = 2", "; y::Int = 12", "; y = 1", "; y", ";", "; y::Int", " = 1", ", y = 2, z::Int", "; a, b = 1", "; y = x, z = y", " size = 2",
    "; size = 2", "; size", "size = 2,", "; size::Int = 2", "; a.b", "; size = 2; color = 3", "; size = 2, size = 3", " push!(x; a = 1)", "f(x; a = 1)",
    "x -> x", " -> x", "(x) -> x", "(x, y::Int) -> x", "() -> 1", "() -> begin end", "x -> begin f(x) end", "x -> begin\n y = x\n return y\nend", "::Int -> 1", "x::Int -> x", "(x)::Int -> x", "((x)) -> x", "((x, y)) -> x", "(x,) -> x",
    "(x; y) -> x", "(; y) -> x", "(x = 1) -> x", "(x...) -> x", "x -> y = 1", "x -> y::Int = 1", "x -> (y::Int = 1)", "x -> x.y += 1", "x -> y = z = 1", "x -> y -> x", "x -> x, y", "x -> (x; y)", "x ->\n x", "(x)\n-> x", "x -> return", "x -> return x", "x -> return print(x)", "x -> return x && show(x)", "x -> x || return 1", "x -> push!(x, 1)", "x -> x && push!(x, 1)",
    "x -> if x return 1 end", "x -> for y in x f(y) end", "x -> while x end", "x -> try f(x) catch end", "-x -> x", "!x -> x", "x.y -> x", "f(x) -> x", "x + y -> y", "x -> x + 1", "(x -> x)(1)", "(x -> x).y", "[x -> x]", "[x -> begin f(x) end]",
    "x[y -> begin f(y) end]", "x[y -> y]", "x -> x::Int", "x -> x where T", "x --> y", "x[begin]", "[begin f(x) end]", "x[f(end)]", "f(return, 1)", "f(x -> return, 1)",
    " do y\n f(y)\nend", " do\nend", " do; end", " do y f(y) end", " do y (f(y)) end", " do y, z::Int [f(y)] end", " do (y, z) (f(y))\nend", " do (f(y)) end", " do y; (f(y)) end", " do y, z::Int\n return y\nend", " do y,\n z\n return y\nend", " do (y, z)\n return y\nend", " do y...\n return y\nend", " do y = 1\nend", "\ndo y\nend", " do y\nend.z", " do y\nend(1)",
    " do y\nend + 1", " do y\nend[1]", " do y\nend do z\nend", " f(x) do y f(y) end", "f(x; a = 1) do y f(y) end", "(f(x)) do y\nend", "x.f(1) do y f(y) end", "f(1)(2) do y f(y) end", "x[1] do y\nend", "[f(x) do y f(y) end]", "f(f(x)\ndo y\nend)",
    "function (y)\n return y\nend", " function (y) f(y) end", "function(y) end", "function (y)::Int return y end", "function () end", "function g(y) f(y) end", "function g(y)::Int\n return y\nend", "function (g)(y) f(y) end", "function (y) (y) end", "function (y)\n (y).z = 1\nend",
    "function (g(y)) f(y) end", "function g end", "function (y) f(y) end(1)", "function (y) f(y) end.z", "function (y) f(y) end + 1", "function (y; z) f(y) end", "function (y) where T f(y) end", "function\n(y) f(y) end", "f(function (y)\n f(y)\nend, 2)",
    "g(y) = y", "g(y)::Int = y", "g(y) = begin f(y) end", "g(y) = begin\n f(y)\n return y\nend", "g(y) = h(z) = y", "g(y) = (z = y)", "g(y, z = 1) = y", "g(y...) = y", "g(y) = y; g(z, y) = y", "g(y) = g(y)", "g = y -> g(y)", "x(y) = y", "(g(y) = y)", "g(y) += 1", "x.g(y) = y",
    "x(1)", "x.f(1)", " x.f(1)", "f(1)(2)", "x[1](2)", "(x)(1)", "(5)(x)", "(true)(1)", "(\"a\")(1)", "(:a)(1)", "('a')(1)", "[1](2)", "Int[](1)", "(x + 1)(2)", "x.f(a = 1)", "x.f(; a = 1)", "x.f(x...)", "x(y; a = 1)",
    "::Int::Int", "(x)::Int", "f(x)::Int", " f(x)::Int", "-1::Int", "- 1::Int", "-x::Int", "!x::Bool", "1::Int", "1.5::Float64", "\"a\"::String", ":a::Symbol", "'a'::Char", "x::Int ^ 2", "2 ^ x::Int", "x::Int.y", "(x::Int).y", "x.y::Int", "x[1]::Int", "[x::Int]", "(x + 1)::Int",
    "(x, y)", " (x, y)", "(x,)", "(x, y,)", "(x,, y)", "(,)", "( )", "(x\n, y)", "(x,\ny)", "(x, (y, z))", "((x, y))", "(x, y...)", "(x; y)", "(; x)", "(x, y; z)", "(x, y = 1)", "(y = 1, x)",
    "(y = 1,)", "(y = 1, z = 2)", "(; y = 1)", "(; x, y = 1)", "(; x.y)", "(; x.y, z = 1,)", "(;)", "( ; )", "(;;)", "(y = 1; z = 2)", "(; x; y)", "(y = 1, y = 2)", "(; x, x = 1)", "(; x...)", "(; x => 1)", "(; x[1])", "(; 1)",
    "(x.y = 1,)", "(x[1] = 1,)", "(y = 1, ; z = 2)", "(y = z = 1,)", "(y = 1, z = y)", "(;\n x,\n y = 1\n)", "(y\n = 1,)", "(y =\n 1,)", "(y = 1,\n)", "(y::Int = 1,)", "(; y::Int)", "(Int = 1,)", "(; Int)", "(end = 1,)", "(_ = 1,)",
    "(y = 1).y", "(y = 1,).y", "(y = 1,)[1]", "(y = 1,)(1)", "(y = 1,)y", "(y = 1,) == (z = 1,)", "(y = 1,) -> y", "(; y) -> y", "((; y),) -> y", "f((y = 1,))", "f((; x))", "f(; y = (; x))", "[(y = 1,)]", "(y += 1,)", "(; y += 1)", "(y = x...,)",
    "(; y, z) = f(x)", "(; y) = f(x)", "y = (; x)", "x, y = (z = 1,), 2", "return (y = 1, z = 2)", "return y::Int = 1", "return (y::Int = 1)", "return y, z = x", "return x.y = 1", "return x[1] += 1", "return y = z = 1", "return x.y::Int = 1", "(length = 1,)", "(; length = 1)", "for (; y) in x f(y) end", "(requires = 1,)", "(ccall = 1,)", "(y = 1, z)", "(; y = 1, z = x)",
    "::NamedTuple", "::@NamedTuple{}", "::@NamedTuple{y::Int}", "::@NamedTuple{y::Int, z}", "::@NamedTuple{y::Int,}", "::@NamedTuple{\n y::Int,\n z::Int\n}", "::@NamedTuple{y::Int, y::Int}", "::@NamedTuple{::Int}", "::@NamedTuple{Int}", "::@NamedTuple{1}",
    "::@NamedTuple{y::1}", "::@NamedTuple{y = 1}", "::@NamedTuple{y::@NamedTuple{z::Cint}}", "::NamedTuple{y::Int}", "::NamedTuple{(:y,),Tuple{Int}}", "::NamedTuple{(:y,)}", "::Vector{NamedTuple}", "::Vector{@NamedTuple{y::Int}}", "::Tuple{NamedTuple}",
    "::Union{Nothing,NamedTuple}", "::Ptr{NamedTuple}", "::Ptr{@NamedTuple{y::Int}}", "::@NamedTuple{y::Int; z}", "::@NamedTuple{y::Int z}", "::@Other{y::Int}", "@NamedTuple{y::Int}[]", "@NamedTuple{y::Int}", "NamedTuple", "NamedTuple[]", "NamedTuple()",
    "NamedTuple(x)", "NamedTuple{(:y,)}((1,))", "NamedTuple{x}(x)", "NamedTuple{x}(x...)", "NamedTuple{x}()", "NamedTuple{x}(y = 1)", "@NamedTuple{y::Int}((1,))", "@NamedTuple{y::Int}[(y = 1,)]", "x isa NamedTuple", "x isa @NamedTuple{y::Int}", "NamedTuple = 1", "@NamedTuple{y::Int}.z", "@NamedTuple{y::Int} == x",
    "(x, y)[1]", "(x, y).x", "(x, y)(1)", "(x, y)x", "(x, y) == (y, x)", "(x, y) -> x", "((x, y),) -> x", "((x, y)) -> x", "((x, y), z) -> x", "f((x, y)) = x", "f((x, (y, _))::Tuple{Int,Any}, z = 2) = x", "((x, y) = (1, 2)) -> x", "f((x, y)::Tuple = (1, 2); z = 3) = x", "((x, y)::Tuple{Int,Int},) -> x", "((x, y)::Tuple{Int,Int}) -> x",
    "((x, (y, z)),) -> x", "((x,),) -> x", "((),) -> 1", "(()) -> 1", "((x::Int, y),) -> x", "((x, x),) -> x", "((x, _),) -> x", "x -> (x, x)", "x -> (x, y = 1, 2)", "x -> ((y, z) = (1, 2))", "x -> return x, x",
    "x, y = 1, 2", " x, y = 1, 2", "x, y = f(x)", "(x, y) = f(x)", "x,\ny = 1, 2", "x, y = 1,\n2", "x, y =\n1, 2", "x, = f(x)", "x, y", "x, y = y = 1", "y = x, x = 1", "x, y += 1, 2", "x, y... = f(x)", "x, (y, z) = f(x)",
    "x::Int, y = 1, 2", "f(x), y = 1, 2", "1, y = 1, 2", "() = f(x)", "x[1], x.y = 1, 2", "_, y = f(x)", "x, __ = f(x)", "_ = 1", "y, y = 1, 2", "Int, y = 1, 2", "Tuple, y = 1, 2", "x || (x, y = 1, 2)", "x || ((x, y) = (1, 2))", "x || x, y = 1, 2",
    " x, x", ", x = 1", "return x, x", "return (x, x), x", "return x,", "for (y, z) in x f(y) end", "for (y,) in x f(y) end", "for ((y, z)) in x f(y) end", "for y, z in x f(y) end", "for (y, z), w in x f(y) end", "for (y, _) in x f(y) end", "for () in x f(x) end",
    "for (y, z::Int) in x f(y) end", "for (y, (z, w)) in x f(y) end", "for y in (1, 2) f(y) end", "for (y, z) = x f(y) end", " do (y, z), w\n f(y)\nend", " do ((y, z))\n f(y)\nend", " do ((y, z),)\n f(y)\nend", " do (y, z)::Tuple{Int,Int}\n f(y)\nend",
    "function ((y, z),) f(y) end", "function ((y, z)) f(y) end", "g((y, z)) = y", "function g((y, z)) f(y) end", "::Tuple{}", "::Tuple{Int}", "::Tuple{Int,Vector{Int}}", "::Tuple", "::NTuple{3,Int}", "::NTuple{0,Int}", "::NTuple{Int,3}", "::NTuple{3}", "::NTuple{-1,Int}",
    "::Tuple{3}", "Tuple{Int,Int}[]", "Tuple{Int}", "Tuple", "Tuple{Int}(x)", "Tuple(x)", "Tuple{Int,Int}[(1, 2)]", "!(x, y)", "-(x, y)", "- (x, y)", "(x, y)'", "[(x, y), (1, 2)]", "x[(1, 2)]", "f((x, y))", "f((x, y),)", "x ? (1, 2) : (2, 3)",
    "x[]", "x[1, 2]", "x[1, 2] = 3", "x[] = 3", "f(x)[]", "x[1][]", "Int[] = 1", "x[1; 2]", "x[1, y = 2]", "x[1, 2,]", "getindex(x, 1)", "setindex!(x, 1, 2)", "isless(x, x)",
    " Base.length", " Base.:(==)", " Base.:+", " Base.:length", " Base.:(length)", " Base.:!", " Base.sin", " Base.Int", " Base.error", " Main.length", " Base.length.x", " Base . length", " Base.:(===)", " Base.:(", " Base.:",
    "x::Vector{Int}[1]", "x::f(x)", "f(x)::Int = 1", "x.y::Int = 1", "x::(Int) -> x", "x::Int < 2", "x::Int:3",
    "[end - 1]", "[x[end] + end]", "[end][end]", "[end].y", "[end](1)", "[end]end", "[y -> end]", "[end end]", "(end)", "[(end)]", "[f(end - 1, end)]", "[:end]", "[\nend\n]",
    "[1:2]", "Int[1, 2]", "Int[1]", "Int[1,]", "Int[1; 2]", "Int[a = 1]", "Int[end]", "Cint[x, x]", "Vector{Int}[[x], [x]]", "Vector{Int}[]", "Union{Int,Nothing}[x, x]", "Ptr{UInt8}[C_NULL]",
    "f(x)[1, 2]", "x.y[1, 2]", "[1][1, 2]", "Vector{Int}(undef, 3)", "Vector{Int}(undef, 3).x", "Vector{Int}(undef)", "Vector{Int}(3, undef)", "Vector{Int}(undef, 3, 4)",
    "Vector{Int}(undef, n = 3)", "Vector{Int}(undef; n = 3)", "Vector{Int}()", "Vector(undef, 3)", "Vector{Int} (undef, 3)", "undef", "f(undef)",
    "for y in 1:2:3:4 end", "for y in (1:2:3) end", "for y in x[end]:-1:1 end", "for y = x:x:x end", "for y in 1:(2:3) end", "for y in (1:2):3 end", "for y in 1:2:\n3 end",
    "\"\"\"a\"\"\"", "\"\"\"\n a\n  b\n \"\"\"", "\"\"\"\n a\n  b\"\"\"", "\"\"\"a \"b\" \\\"c\\\"\"\"\"", "\"\"\"\$x\"\"\"", "\"\"\"\n\"\"\"", "\"\"\"\"a\"\"\"", "\"\"\"a\\\nb\"\"\"", "\"\"\"a\"\"\"b",
    "\"\\x4\"", "\"\\x\"", "\"\\xg\"", "\"\\xff\"", "\"\\x414\"", "\"\\u00e9\"", "\"\\ue9 e\"", "\"\\U1F600\"", "\"\\U110000\"", "\"\\ud800\"", "\"\\x00\"", "\"\\u0\"", "\"\\x1b[0m\"", "\"\\e\"", "\"\\101\"",
    "'\\u41'", "'\\u00e9'", "'\\U1F600'", "'\\xff'", "'\\x00'", "'\\x4'", "'\\x414'", "'\\x41b'", "'\\ud800'", "'\\xc3\\xa9'", "'\\u'",
    "Tuple{Int,Int}[(1, 2)]", "Tuple{Int,Int}[(1, 2), x]", "(1, 2)[end]", "Vector{Tuple{Int,Int}}(undef, 3)", "for (y, z) in 1:2:3 end",
    "with(x, A => 1)", " with(x, A => 1, B => x + 1)", "with(A => 1) do\n f(A[])\nend", " with(A => x) do f(x) end", "with(f, A => 1) do\nend", "with(A => 1) do y\n f(y)\nend", "with()", "with(x)", "with(x, 1)", "with", " = with",
    "with(x; A => 1)", "disable_sigint(x)", "disable_sigint() do\n f(x)\nend", " disable_sigint() do f(x) end", "disable_sigint(() -> x)", "disable_sigint()", "disable_sigint(x, 1)", "disable_sigint(x; a = 1)", "disable_sigint(a = 1)", "disable_sigint", ":disable_sigint", "disable_sigint(x)[1]", "x.disable_sigint",
    "run_in_arena(x)", "run_in_arena() do\n f(x)\nend", " run_in_arena() do f(x) end", "run_in_arena(; search_after = 5) do\n f(x)\nend", "run_in_arena(search_after = x) do\n return x\nend",
    "run_in_arena(x; search_after = 1)", "run_in_arena(x, search_after = 1)", "run_in_arena()", "run_in_arena(x, 1)", "run_in_arena(x; a = 1)", "run_in_arena(search_after = 1)",
    "run_in_arena(x; search_after = 1, search_after = 2)", "run_in_arena", "x.run_in_arena", "run_in_arena(x)[1]", "make_beside(x) do\n f(x)\nend", " make_beside(x) do f(x) end",
    "make_beside(f, x)", "make_beside(() -> x, x.y)", "make_beside(x)", "make_beside()", "make_beside(f, x, 1)", "make_beside(f, x; a = 1)", "make_beside() do\nend", "make_beside",
    "place_beside(x, f(x))", " place_beside(x, [1])[1]", "place_beside(x)", "place_beside(x, 1, 2)", "place_beside(x, a = 1)", "place_beside", "search_arena()", " search_arena()",
    "search_arena(1)", "search_arena", "set_search_limit!(x)", "set_search_limit!()", "set_search_limit!(1, 2)", "set_search_limit!(a = 1)", "set_search_limit!", "run_in_arena(x...)", "place_beside(x...)", "run_in_arena(x; search_after)",
    "with(x, A => B => 1)", "with(x, A => 1, A => 2)", "with(x, A => y -> y)", "with(x, A => (1))", "with(x, (A => 1))", "with(x, A => 1, 2)", "with(x..., A => 1)", "with(x, y...)", "(+)(x...)", "hasmethod(x...)", "x && f(y...)", "x || (f(1, y...))", "with(x, A[] => 1)", "with(x, a = 1)", "with(x, A => x < 1 || x)",
    "if x => 2\n end", "if x\nelseif x => 2\nend", "while x => 2\nend", "if (x => 2)\nend", "for y in x => 2\nend", "for y in (x => 2)\nend", " x => 2 => 3", " (x => 2) => 3",
    " x =>\n2", " x\n=> 2", " x=>2", " :x=>:y", " x == 1 => y == 2", " x && y => 2", " x => y || 2", " !x => -y", " x in y => 2", " x |> f => 2", " x => y |> f", " x => (1, 2)",
    " (x => 2,)", " x, y => 2", " [x => 2, y => 3]", " x -> x => 2", " (x -> x) => 2", " x => y -> y", "f(a = x => 2)", "f(; a = x => 2)", " =>", " (=>)", " =>(x, 2)",
    " (=>)(x, 2)", " x .=> 2", " x ==> 2", " => x", " x =>", "x, y = 1 => 2", "for (x, y) in [1 => 2] end", "function Base.:(=>)(x::A, y::B) where {A, B}\nend",
    "function =>(x, y)\nend", " x[y => 2]", "x[y => 2] = 3", " \"\$(x => 2)\"", " Int => String", " :(=>)", " x::Int => 2", " x => 2::Int", " IOContext(io, :limit => true)",
    " IOContext(io, x => 2 => 3)",
    "with(x, A\n=> 1)", "with(x, A =>\n1)", "with(x, A => 1,)", "with(x, A = > 1)", "with(x, A=>1)", "with(() -> x, A => 1)[1]", "with(x, 1 => A)", "with(x, A => x ? 1 : 2)", "A[]", " A[]", "A[] + 1", "A => 1", " => 1", "[A => 1]", "f(A => 1)",
    "const A = ScopedValue(1)", "const A = ScopedValue(-1)", "const A = ScopedValue(nothing)", "const A = ScopedValue(\"a\")", "const A = ScopedValue(:a)", "const A = ScopedValue{Int}(1)", "const A = ScopedValue{Union{Int, Nothing}}(-1)",
    "const A = ScopedValue{Vector{Int}}(nothing)", "const A = ScopedValue(x)", "const A = ScopedValue()", "const A = ScopedValue(1, 2)", "const A = ScopedValue{Int}", "const A = ScopedValue{}(1)", "const A = ScopedValue{Int, Int}(1)", "const A = ScopedValue",
    "const A = ScopedValue{Int}(1; x = 2)", "const A = ScopedValue([1])", "const A = ScopedValue{Int}(1)(2)", "const A = ScopedValue{Int}(x = 1)", "const A = ScopedValue(1)::Int", "const A = ScopedValue{Int} (1)", "const A = ScopedValue {Int}(1)",
    "const A = B()", "const A = B(1, -2, 1.5)", "const A = B(\"a\", :b, 'c', true, nothing)", "const A = B(C(1), D())", "const A = B{Int}(1)", "const A = B{C{Int}, D}(C{Int}(1))", "const A = B{}(1)", "const A = B(x)", "const A = B(Int)", "const A = B(1 + 1)", "const A = B(1; c = 2)", "const A = B(c = 1)", "const A = B([1])", "const A = B((1, 2))", "const A = B(1)(2)", "const A = B(1).c", "const A = B(1)::B", "const A = -B(1)", "const A = (B(1))", "const A = B((1))", "const A = B (1)", "const A = B(1) + 1", "const A = B(ScopedValue(1))", "const A = length(1)", "const A = Int(1)", "const A = Vector{Int}()", "const A = B(C(x))", "const A = B(\"\$x\")", "const A = B(1,)", "const A = B(1,\n2)", "const A = B(1...)", "const A = B() do\nend",
    "ScopedValue(1)", "ScopedValue{Int}(1)", "x = ScopedValue(1)", "const A = ScopedValue(1) + 1", "const A = ScopedValue((1))", "const A = (ScopedValue(1))",
    "@async", "@async f(x)", " @async f(x)", "@async f(x), 3", "@async(f(x))", "@async (f(x))", "@async(f(x)).state", "@async (f(x)).state", "@async(f(x))[1]", "@async(f(x))::Task", "@async f(x)::Int", "@async begin f(x) end", "@async begin\n y = x\n return y\nend", "@async begin end",
    "@async begin 1 end.state", "(@async f(x)).state", "(@async f(x),)", "(@async f(x), 3)", "f(@async f(x), 3)", "f(3, @async f(x))", "f(@async(f(x)), 3)", "f((@async f(x)), 3)", "[@async f(x)]", "[@async f(x), 3]", "[@async(f(x)), 3]", "[(@async f(x)), 3]", "[@async(f(x)) 3]", "x[@async f(x)]", "@async\nf(x)", "(@async\nf(x))",
    "@async x -> x", "@async y -> x, 3", "x -> @async f(x)", "x -> @async f(x), 3", "@async @async f(x)", "@async -x", "@async x -1", "@async x - 1", "@async x - 1, 2", "@async x\n- 1", "@async x -\n1", "@async(x) + 1", "@async (x) + 1", "@async(x, 1)", "@async()", "@async ()", "@async(x; a = 1)", "@async(y = 1)", "@async y = 1", "@async (y = 1)",
    "@async x ? 1 : 2", "x ? (@async 1) : 2", "x ? @async(1) : 2", "x ? @async 1 : 2", "@async x || return 1", "@async return 1", "@async return", "@async (return 1)", "x || @async f(x)", "x && @async f(x)", " && @async f(x)", " && @async(f(x)) == x", "@async f(x) do y\n f(y)\nend", "@async for y in x f(y) end", "@async while x end", "@async if x 1 end",
    "@isdefined(x)", "@isdefined x", "@isdefined", "@isdefined()", "@isdefined (x)", "@isdefined(x, y)", "@isdefined x.y", "@isdefined(x) && y", "@isdefined x && y", "(@isdefined x) && y", "!@isdefined(x)", "!@isdefined x", "@isdefined(x) ? 1 : 2", "@isdefined x ? 1 : 2", "f(@isdefined(x), 3)", "f(@isdefined x)", "f((@isdefined x), 3)", "[@isdefined(x)]", "@isdefined(x)::Bool", "@isdefined x, y", "@isdefined(x) == y", "@isdefined x y", "@isdefined(x).y", "@isdefined(x)[1]", "@isdefined 1", "@isdefined(Int)", "x = @isdefined(y)", "return @isdefined x", "y -> @isdefined(y)",
    "@async function (y) f(y) end", "@ async f(x)", "@async\tf(x)", "@async#=c=#f(x)", "@async f(x) # c\n", "@async \$x", "@async f(\$x)", "@sync f(x)", "@lock x f(x)", "@async(f(x)) do y end", "@async f(x); y = 1", "@async f(x) 3", "@async x y", "@async [x -1]", "@async (x, 1)", "@async(x)(1)", "@async (x)(1)", "@async x'", "@async !x",
    "@async x.y", "@async x[1]", "@async :a", "@async \"a\"", "@async(\nf(x)\n)", "@async(\n# c\nf(x) # d\n)", "@async(begin f(x) end)", "@async(x -> x)", "@async(f(x),)", "@async f(x) + @async f(x)", "@async(1) + @async(2)", "@async(1) == @async 2", "!(@async x)", "!@async x", "-@async x", "@async{x}", "@async[x]", "@async.x",
    "@async[x] == 2", "@async[x][1]", "@async[x].state", "@async[x](1)", "@async[x] 2", "@async[x]'", "@async[x]::Task", "@async[x, 1]", "@async[\n1\n]", "@async[x] -1", "@async[x] ? 1 : 2", "x ? @async[1] :a", "[@async[x], 1]", "[@async[x] 1]", "[@async[x] -1]",
    "@async[y for y in x] == 2", "@async[] == 2", "@async[x] do y end", "@async [x] == 2", "@async#=c=#[x] == 2", "@async{x} == 2", "@async'a'", "@async'a' == 'b'", "@async 'a' == 'b'", "@async\"a\" == 2", "@async:a == x", "@async-1", "@async!x", "@async1", "@async.x y", "@async...", "@async@async x", "Threads.@spawn f(x)", "Base.@async f(x)", ".@async x",
    "Base.Condition()", "Base.Condition", " = Base.Condition()", "::Base.Condition", "::Vector{Base.Condition}", "Base.Condition[]", "::Union{Base.Condition,Nothing}", "Base.Condition(1)", "Base.Condition(a = 1)", "Base.Condition{Int}()", "Base . Condition()", "Base.\nCondition()", "Base.Condition.x", "Base.Condition().x", "x isa Base.Condition", "const A = Base.Condition", "Base.Condition = 1",
    "Base.Condition -> 1", "(Base.Condition) -> 1", "(Base.Condition, y) -> 1", "Base.Condition::Int", "Base.Condition::Int = 1", ", Base.Condition", "; Base.Condition", "; Base.Condition = 1", "Base.Condition, y = 1, 2", "(Base.Condition, y) = f(x)", "for Base.Condition in x f(x) end", "for (y, Base.Condition) in x f(x) end",
    "Base.Condition += 1", "Base.Condition{Int}", "with(x, Base.Condition => 1)", "with(x; Base.Condition => 1)", "invoke(Base.Condition, Tuple{})", "hasmethod(Base.Condition, Tuple{})", "hasmethod(f, Tuple{Base.Condition})", "function Base.Condition(y) end", " do Base.Condition\nend", "ccall((:f, Base.Condition), Int, ())", "const Base.Condition = 1", "struct Base.Condition end",
    "struct B <: Base.Condition end", " where {T<:Base.Condition}", " where {Base.Condition}", "const A = ScopedValue(Base.Condition)", "const A = ScopedValue{Union{Base.Condition,Nothing}}(nothing)", "x ? @async 1 :a", "x ? @async(1) :a", "@async x +1", "@async x + -1", "@async x ? -1 : 2", "@async x :2", "@async x &1", "@async x *1", "@async x <1", "@async x !y", "@async f(x -1)", "@async (x -1)", "(@async x\n -1)",
    "@async y -> y -1", "@async f(x) || -1", "f(@async while x f(y) end)", "f(@async if x f(y) end)", "f(@async function (y) f(y) end)", "f(@async try f(x) catch end)", "@async try f(x) catch end", "@async while x\n f(x)\nend", "@async f(x) where T", "@async x ::Int",
    "@atomic x.y", "@atomic x.y = 1", "@atomic x.y += 1", " @atomic x.y -= x", "@atomic x.y += f(x)", "@atomic(x.y)", "@atomic(x.y) + 1", "@atomic(x.y += 1)", "@atomic x.y + 1",
    "@atomic x", "@atomic x[1].y *= 0x1f", "@atomic x[1] = 1", "@atomic f(x).y = z = 1", "x.y && @atomic x.y = 1", "@atomic y::Int", "@atomic ", " @atomic", "@atomic x.y ? 1 : 2",
    "@atomic @inbounds x.y", "@inbounds @atomic x.y", "@atomic x.y, 1", "@atomic :monotonic x.y", "@atomic(:acquire, x.y) + 1", "@atomic x.y += 1; x", "@atomic y::Int = 1", "@atomicswap x.y = 1", "@atomic :release x.y = 1", "@atomicswap :acquire x.y = f(x)", "@atomic x.y = @atomic(x.y) + 1",
    "Threads.@spawn f(x)", "@spawn f(x)", "Threads.@spawn :default f(x)", "Threads.@spawn :default", "Threads.@spawn :default -x", "Threads.@spawn :default - x", "Threads.@spawn :default [x]",
    "Threads.@spawn :other f(x)", "Threads.@spawn(:default, f(x))", "Threads.@spawn(f(x)).y", "Threads.@spawn", "Threads.@spawn begin f(x) end", "Threads.@spawn :default begin\n f(x)\nend",
    "Threads .@spawn x", "Base.@spawn x", "Threads.@threads x",
    "GC.@preserve x f(x)", "GC.@preserve x y f(x), 3", "GC.@preserve(x, y, f(x))", "GC.@preserve(x, f(x)).y", "GC.@preserve x begin\n y = f(x)\n y\nend", "GC.@preserve x begin f(x) end",
    "(GC.@preserve x f(x)) + 1", "f(GC.@preserve(x, f(x)), 3)", "f(GC.@preserve x f(x))", "[GC.@preserve x f(x), 3]", "GC.@preserve x y = f(x)", "GC.@preserve x (y = f(x))", "GC.@preserve x x",
    "GC.@preserve x -y", "GC.@preserve x - y", "GC.@preserve x (y) + 1", "GC.@preserve x(y)", "GC.@preserve x (y; x)", "GC.@preserve x [y]", "GC.@preserve x[y]", "GC.@preserve x y -> x",
    "GC.@preserve x for y in x f(y) end", "GC.@preserve x while y f(y) end", "GC.@preserve x if y 1 else 2 end", "GC.@preserve x y ? 1 : 2", "y ? GC.@preserve(x, 1) : 2", "GC.@preserve x y && f(x)",
    "GC.@preserve x return f(x)", "GC.@preserve", "GC.@preserve x", "GC.@preserve()", "GC.@preserve f(x)", "GC.@preserve x.y f(x)", "GC.@preserve x, y f(x)", "GC.@preserve 1 f(x)", "@preserve x f(x)",
    "GC .@preserve x f(x)", "x.@preserve y f(y)", "GC.@preserve(x, y = 1)", "GC.@preserve(x; y)", "GC.@preserve x\nf(x)", "(GC.@preserve x f(y) for y in x)", "GC.@preserve x GC.@preserve y f(x, y)",
    "GC.@preserve x # c\n", "GC.@preserve x f(x) # c\n", "GC.@preserve x \"a\"", "GC.@preserve x :a", "GC.@preserve x @inbounds y[1]", "GC.@preserve x let y = x\n y\nend",
    "GC.@preserve(x, for y in x f(y) end)", "GC.@preserve x @inbounds for y in x f(y) end", "GC.@preserve(x, @inbounds(for y = x f(y) end))", "GC.@preserve x @inbounds return y[1]",
    "@inbounds(for y in x f(y) end)", "@inbounds(for y = x, z in y f(z) end)", "for a in x @inbounds(for y in a f(y) end) end",
    "rand()", "rand(1:6)", "rand(1:6, 3)", "rand(x, 3)", "rand(1:2:9)", "Random.seed!(1)", " Random.seed!", "Random.rand(1)", " Base.wait", " Base.fetch", " Base.notify", " Base.schedule", "wait(x)", "fetch(x)::Int", "notify(x, 1; all = false)", "schedule(x, 1, error = true)", "schedule(x; error = true)", "yield()", "yield(x)", "Base.isempty(x)", "Base.isempty()", "Base.isempty(x) = 1", " Base.isempty", "Base.isempty(x; y = 1)", "Base._wait2(x, y)", "Base._wait2(x)", "Base._wait2(f(x), y) do z\n z\n end", "errormonitor(x)", "errormonitor(@async x)", "errormonitor()", "sleep(1)", "sleep(x, 1)", "sleep()", "time()", "time() - x", "time = 1", " = time", "time", "x.time", ":time", "time_ns()", "sleep(x; a = 1)", "time -> time()", "current_task()", "Task(x)", "Task(() -> x)", "Task()", "Task", "::Task", "wait", " = wait", "wait()", "x.wait", ":wait", ":Task", "x -> wait(x)",
    "@noinline", "@noinline ", "@noinline\n", "@ noinline ", "@noinline(", "@noinline @noinline ", "@inline ", "@noinline function g(y) return y end", "@noinline function g end\n", "@noinline g(y) = y",
    "@noinline struct B end", "@noinline f(x)", "@noinline function (y) f(y) end", "@noinline #=c=# ", "@noinline;", "x = @noinline f(x)", "noinline", "noinline ",
    " where {T}", " where T", " where {T, S<:T}", " where {S<:T, T}", " where {T, T}", " where S<:T where T", " where {S<:T} where {T}", " where {}", " where {T,}", "\nwhere {T}", " where\n{T}", " where {T}::Int", "::Int where {T}", " where {T<:Any}",
    " where {T <:Int}", " where {T\n<:Int}", " where {T -b}", " where {T,\nS\n}", "::Box{<:\nInt}", "::Box{\nInt\n,\nInt\n,}", " where {T>:Int}", " where {A<:T<:B}", " where T == 1", " where {T; S}", " where {T S}", " where {Int}", " where {f}", " where {x}", " where {Vector}", " where {T<:Vector{T}}", " where {T::Int}", " where {T} (x)", " where {T}(x)", " where", " where {1}",
    "::Vector{T} where {T}", "x::Vector{T} where T = 3", "{T}", "{T, S<:Item}", "{T} <: Base{T}", " {T}", " <: Base{T}", " <: Base{<:Item}", " <: Base", "<:Any", " <: Any{Int}", " <: Vector{Int}", " <: T", "{<:Int}", "{<: Int}", "{ <:Int }", "{<:Any}", "{Int,<:Any}", "{<:Any, Int}",
    "{<:Vector{<:Int}}", "{>:Int}", "{:a}", "{1}", "{-1}", "{- 1}", "{true}", "{1.5}", "{\"a\"}", "{'a'}", "{x}", "{(Int)}", "{f(x)}", "{Int; A}", "{Int A}", "{Int}{Int}", "{Int\n, A}", "{Int}(1)", "{Int}()", "{Int}(1, a = 2)", "{Int} (1)", "{<:Int}(1)", "{Int}.x", "{Int}::Int",
    "Box{Int}", "Box{Int}(x)", "Box{Int}(x; a = 1)", "Box{Int}(a = 1)", "Box{<:Int}(x)", "Box{Int}(x) do y f(y) end", "Box{Int}(x).y", "Box{Int}[]", "Box{Int}[1]", "Box{Int, Bool}(x, x)", "Box{Box{Int}}", "Box{Int,<:Any}(x)", "Box{}", "Box{}(x)", "f(Box{Int})", "::Box{Int}", "::Box{<:Item,Int}",
    "::Box{Item,<:Any}", "::Vector", "::Type", "::Type{Int}", "::Type{<:Item}", "::Type{Int, Int}", "::Val", "::Val{:a}", "::Val{Symbol(\"a+b\")}", "::Val{1}", "::Val{-1}", "::Val{true}", "::Val{Int}", "::Val{1.5}", "::Val{:a, :b}", "::Val{x}", "::Val{<:Int}", "::Ptr{<:Int}", "::Ptr", "::Union", "::Union{Int,<:Item}", "::Union{}",
    "::Union{Box{Int},Box{Bool},Nothing}", "::Int{Int}", "::Any{Int}", "::Nothing{Int}", "::Tuple{Int}", "::length{Int}", "::Cint{Int}", "::Box{Cint}", "::Vector{Cint}", "::Box{Vector}", "::Type{Type{Int}}", "::Box{Val{:a}}", "::Box{:a}", "::Vector{:a}", "::Vector{<:Any}", "::x{Int}",
    "Val(:a)", "Val(1)", "Val(x)", "Val()", "Val(x, x)", "Val{:a}()", "Val{:a}(x)", "Val{:a}(; x)", "Val{1}()", "Val{x}()", "Val{:a}", "Vector{Int}()", "Union{Int,Bool}(x)", "Type{Int}(x)", "Type(x)", "Int{Int}(x)", "Type", "Val", "Vector", "Vector[]", "Type = 1", "Val = 1", "Val -> 1",
    "new{Int}(x)", "new{Int}(x; a = 1)", "new{<:Int}(x)", "new{Int}", "new{}(x)", "new{Int,Bool}(x, x)", "new{typeof(x)}(x)", "new{ typeof( x ) , Int }(x, x)", "new{Int,typeof(x)}(x)", "new{typeof(x)}()", "new{typeof(x)}", "new{typeof(1)}(x)", "new{typeof(f)}(x)", "new{typeof(x, x)}(x)", "new{typeof()}(x)", "new{f(x)}(x)", "new{typeof(x),<:Int}(x, x)", "new{typeof(x),1}(x)", "new{typeof(x)}(x; a = 1)", "new{Vector{typeof(x)}}(x)", "Box{typeof(x)}(x)", "Box{typeof(x)}", "::Box{typeof(x)}", "::typeof(x)", "::typeof(f)", "::typeof( + )", "::Vector{typeof(<)}", "::Union{typeof(f),Nothing}", "::typeof()", "::typeof(f, f)", "::typeof(Box{Int})", "::typeof(1)", "::Vector{<:typeof(÷)}", "Vector{typeof(x)}(undef, 1)", "x isa typeof(x)", "x isa Box{Int}", "x isa Box{<:Int}", "x isa Box{T} where T", "x isa Vector", "x isa Type{Int}", "x isa Val{:a}", "x <: Int", "Int <: x", "<:(x, x)", "<:(x)", "<:x", "x <: Int <: Any", "<:Box{Int}",
    "hasmethod(f, Tuple{Box{Int}})", "hasmethod(f, Tuple{<:Int})", "hasmethod(f, Tuple{Val{:a}, Type{Int}})", "hasmethod(f, Tuple{Int}) where T", "ccall((:f, L), Ptr{Box{Int}}, ())",
    "hasmethod(f, Tuple{Type{T}} where T)", "hasmethod(f, Tuple{Int,Vector{T}} where {T<:Item})", "hasmethod(f, Tuple{Int}, (:a, :b))",
    "hasmethod(f, Tuple{Int}, ())", "hasmethod(f, x)", "hasmethod(x)", "applicable(f, x)", "applicable(f)", "applicable()", "applicable(f, x...)",
    "applicable(f; a = 1)", "applicable(x, Int, Box{Int})", "applicable", "applicable = 1", "which(f, Tuple{Int})", "which(f, Tuple{})", "which(f, x)",
    "which(f)", "which(x, y, 1)", "which", "which(f, Tuple{Int}).sig", "Tuple{typeof(f),Type{T}} where {T}", "Vector{T} where {T<:Item}",
    "Box{T,S} where {T, S}", "Box{T,S} where S where T", "Vector{Box{T}} where T", "Pair{T,T} where {T}", "Union{T,Int} where T",
    "Tuple{T,Vararg{T}} where T", "Int where T", "x <: Vector{T} where T", "x === Vector{T} where T", "f(Vector{T} where T, 1)", "(Vector{T} where T)",
    "Vector{T} where T -> 1",
    "const A = Int", "const A = Cint", "const A = Box{Int}", "const A = Box{<:Int}", "const A = Union{Int,Bool}", "const A = Vector", "const A = Vector{T} where T", "const A = Vector{T} where {T}", "const A = nothing", "const A = length", "const A = Box{Int}(1)", "const A = Tuple{Int}", "const A{T} = Vector{T}",
    "abstract type A{T} end", "abstract type A{T} <: B{T} end", "abstract type A{T<:B} <: C end", "abstract type A{} end", "abstract type A{T, T} end", "abstract type A{T} x end", "struct B{T} x::T end", "struct B{T}x::T end", "struct B{T}<:A{T}x::T end", "struct B{T}<:A x::T end", "struct B{T}\n x::T\nend", "mutable struct B{K, V<:Item} <: C{K,V}\n x::Vector{V}\nend",
    "struct B{T}\n x::T\n function B{T}(x) where {T}\n  return new{T}(x)\n end\nend", "struct B{T}\n x::T\n function B(x::T) where {T}\n  return new{T}(x)\n end\nend", "struct B{T}\n x::T\n function B(x)\n  return new{Int}(x)\n end\nend",
    "function g(x::T) where {T} f(x) end", "function g{T}(x::T) f(x) end", "function (x::T) where {T} f(x) end", "g(x::T) where {T} = x", "g(x::T)::T where {T} = x", "g{T}(x::T) = x", "(x::T) where {T} -> x",
    # The forms that are another spelling of the same tree.
    "x += 1", " += 1", " -= x", "x ÷= 2", "x.y += 1", "x[1] += 1", "x[f(x)] *= 2", "(x += 1)", "x += 1, 2", "x += y += 1", "x < y < 1", " < x < 1",
    " == x == 1", "0 <= f(x) < 3", "x < y == 1 < 2", "!(x < y < 1)", "for y = x f(y) end", ", z = 1:2", "for y in x, z = 1:2 f(y, z) end", "0x1f",
    "0x001f", "0b101", "0o17", "0x", "0b2", "-0x1", "0xffffffffffffffff", "0x1ffffffffffffffff", "2x", "2(x + 1)", " 2x.y", "1.5x", "2f(x)", "x^2y",
    "-2x", "2x^2", "x ≤ y", " ≤ 1", "≥", " ≠ x", "≤(x, y)", "x ≤ y < 1", ":(<=)", ":≤", ":if", ":!", "f(:+, :end)", "\"a\"\n", "\"a\" ", "\"a\"\n\n",
    "\"\"\"\na\n\"\"\"\n", "\"a \$x\"\n", "\"a\"\n\"b\"\n", "@inline x", "@inline f(x)", "@inbounds x[1]", "@inbounds(x[1])", "@inbounds x[1] = 2", "1 < @inline(f(x)) < 3", "x[@inline f(x)] += 1",
    "@inbounds return x", "@inbounds begin x end", "@inline f(x) = x", "@inline @inbounds ", "@simd for y in x f(y) end",
    "@inbounds @simd ivdep for y in x end", "@simd ", "@nospecialize(x)", "@nospecialize x", "@nospecialize(y::Int)", ", @nospecialize(y::Int)",
    "Base.@propagate_inbounds ", "Base.@propagate_inbounds f(x) = x", "@propagate_inbounds ", "x == 1 && @inbounds x[1] = 2", "y -> @inbounds x[1]",
    "f(y) = x", "f(y)::Int = x", "f(y) where {T} = x",
    "global g", "global g\n", "global g, h\n", "global g,", "global ", "global g(x::Int) = new(x)\n", "global g(x::Int) = x\n", "global function g end\n",
    "global function g(x::Int) return new(x) end\n", "global @noinline g(x::Int) = new(x)\n", "@noinline global g(x::Int) = new(x)\n", "global x = 1\n", "global x::Int\n", "global length\n",
    "global A\n", "g(x::Int) = new(x)\n", "function A.g(x::Int) return new(x) end\n", "function A.g(x::Int) return x end\n", "A.g(x::Int) = new(x)\n", "A.g(x::Int)", "A.B.g(x::Int) = new(x)\n",
    "Base.g(x::Int) = new(x)\n", "struct B\n x::Int\n global g\n g(x::Int) = new(x)\nend\n",
    "struct B\n x::Int\n global g, h\n # c\n function h(x) return new(x) end # d\n B(x::Int) = new(x)\n g(x) = new(x)\nend\n"]
const PLACES = [
    "function f(x::Int)|\n return x\nend", "function f(x::Int)\n if x < 1|\n  return 1\n end\n return x\nend",
    "function f(x::Int)\n if x < 1\n  return 1\n else|\n  return 2\n end\n return x\nend", "function f(x::Int)\n y = x|\n return x\nend",
    "function f(x::Int)\n if true\n return x\n end|\n return x\nend", "function f(x::Int)\n y = f(x)|\n return x\nend",
    "function f(x::Int)\n y = (x)|\n return x\nend", "function f(x::Int|)\n return x\nend", "function f|(x::Int)\n return x\nend",
    "function f(x::Int)\n y = x +|\n return x\nend", "struct A|\n x::Int\nend", "struct A\n x::Int|\nend", "struct A\n x|::Int\nend",
    "function f(x::Int)\n return x|\nend", "function f(x::Int)\n return|\nend", "function f(x::Int)\n return x\nend|",
    "function f(x::Int)\n y = x.|\n return x\nend", "function f(x::Int)\n y| = x\n return x\nend",
    "function f(x::Int)\n y = -|\n return x\nend", "function f(x::Int)\n y = f(x,|)\n return x\nend",
    "function f(x::Int)\n y = f(| x)\n return x\nend", "function f(x::Vector{Int})\n x[|1] = 1\nend", "function f(x::Vector{Int})\n x[1|] = 1\nend",
    "function f(x::Vector{Int})\n y = [x|]\nend", "function f(x::Vector{Int})\n y = [|x]\nend", "function f(x::Vector{Int})\n y = [x,|]\nend", "function f(x::Vector{Int})\n y = [x, x|]\nend",
    "function f(x::Vector{Int})\n requires(|)\n return x\nend", "function f(x::Vector{Int})\n provides(y -> |)\n return x\nend",
    "function f(x::Vector{Int})\n |\nend", "function f(x::Vector{Int})\n for y in x|\n  f(y)\n end\nend", "function f(x::Int)\n while x|\n  f(x)\n end\nend",
    "function f(x::Vector|)\nend", "function f(x::Int)\n return |\nend", "|", "function f(x::Int)\n x = Vector|\nend", "function f(x::Int)\n x.y| = 1\nend",
    "function f(x::Int)\n x = g(x, |)\nend", "function|(x::State, y::State)\n return x\nend",
    "|function f(x::Int)\n return x\nend", "struct A\n x::Int\n |function A(x::Int)\n  return new(x)\n end\nend",
    "struct A\n x::Int\n |global g\n g(x::Int) = new(x)\nend", "struct A\n x::Int\n global g|\n function g(x::Int)\n  return new(x)\n end\nend", "struct A\n x::Int\n global |g(x::Int) = new(x)\nend",
    "struct A\n x::Int\n global g\n |function g(x::Int)\n  return new(x)\n end\nend"]

# The parts of a text in quotes: letters, spaces and new lines, the signs after `\` that the language knows, and some that it does not know.
const TEXT_PARTS = ["a", "word", "é", "😀", " ", "  ", "    ", "\t", "\n", "\n", "\n    ", "\n        ", "\n\t", "\n\n", "\\n", "\\t", "\\r", "\\\\", "\\\"", "\\\$",
                    "\"", "\"\"", "'", "\\x41", "\\x9", "\\xff", "\\xc3\\xa9", "\\x7f", "\\u00e9", "\\u20ac", "\\u202e", "\\U1F600", "#", "end"]
const REFUSED_TEXT_PARTS = ["\\e", "\\0", "\\101", "\\x", "\\u", "\\ud800", "\\U110000", "\\\n", "\\'", "\\x00"]

const TEXT_VALUES = ["\$a", "\$(a)", "\$(a + 1)", "\$(\"\\x41\$a\")", "\$(\"\"\"a\"\"\")"]

"A text in one or in three quotes, or a character, with random parts. The language refuses some of them, and Julia too. Only a text in one quote has values in it."
function make_random_literal(random)
    # A new line in a character is a form that only Julia takes.
    rand(random) < 0.15 && return "'$(rand(random, filter(!contains('\n'), TEXT_PARTS)))'"
    quotes = rand(random) < 0.7 ? "\"\"\"" : "\""
    make_part() = rand(random) < 0.02 ? rand(random, REFUSED_TEXT_PARTS) : rand(random) < (quotes == "\"" ? 0.1 : 0.01) ? rand(random, TEXT_VALUES) : rand(random, TEXT_PARTS)
    parts = [make_part() for _ in 1:rand(random, 0:12)]
    return quotes * join(parts) * quotes
end

# The parts of a command: words, spaces, quotes and values, and some that the language or stock Julia refuses.
const COMMAND_PARTS = ["a", "word", "-n", "--name=1", "/", ".", "é", "😀", " ", " ", " ", "  ", "\n", "\t", "'", "'", "\"", "\"", "'a b'", "\"a b\"", "''", "\"\"", "\\ ", "\\\\", "\\'", "\\\"",
                       "\\\$", "\\`", "\\a", "\\é", "'*'", "\"~\"", "a~", "\$a", "\$b", "\$(a)", "\$(a + 1)", "\$(b)c", "\"\$a\"", "'\$a'", "\$(\"x \$b\")", "\$(f(\")\"))", "=", ":", ",", "@", "%", "^", "!", "1", "end"]
const REFUSED_COMMAND_PARTS = ["|", "*", "?", ";", "&", "#", "{", "}", "(", ")", "[", "]", "<", ">", " ~", "\\\n", "\"\n\"", "\$", "\$ a", "\$1", "\u00a0", "\x01", "\\\\`", "\\\\\\`"]

"A command with random parts. The language refuses some of them, and Julia too."
function make_random_command(random)
    make_part() = rand(random, rand(random) < 0.02 ? REFUSED_COMMAND_PARTS : COMMAND_PARTS)
    return "`" * join(make_part() for _ in 1:rand(random, 0:12)) * "`"
end

# The parts of the text of a pattern, which has no `$` with a value and no sign after a `\\` but the `"`, and some that the language or stock Julia refuses.
const LITERAL_PARTS = ["a", "word", "[a-z]", "\\w", "\\d+", "(b|c)", "(?<n>x)", "\\1", "\\g<n>", ".", "*", "?", "^", "\$", "\$a", "\$(", "\$(a)", ")", "]", "{", " ", "\t", "é", "😀", "'", "`", "#", "\\\"", "\\\\", "\\\\\\\"", "\\"]
const REFUSED_LITERAL_PARTS = ["\"", "\n", "\r\n", "\\\n", "\"\"\"", "\\\\\""]
const LITERAL_FLAGS = ["", "", "", "", "i", "m", "ims", "x", "q", "in", "do", "end", "2", "I", "i2", "é", " i", "(a)", "[1]", ".pattern", "i.pattern", "\"a\""]
const LITERAL_PLACES = ["x = VALUE", "return VALUE", "return match(VALUE, a)", "return replace(a, VALUE => VALUE)", "return [VALUE, VALUE]", "return f(x -> VALUE; b = VALUE)", "return a == VALUE && b", "return \"\$(VALUE) \$a\"",
                        "return (VALUE).pattern", "return a isa Int ? VALUE : b", "for y in eachmatch(VALUE, a)\n  g(y)\n end", "return 2VALUE", "return -VALUE", "return (VALUE, a = VALUE)", "return :(VALUE)", "return VALUE # VALUE"]

"A function with random patterns in it. The language refuses some of them, and Julia too."
function make_literal_text(random)
    make_part() = rand(random, rand(random) < 0.02 ? REFUSED_LITERAL_PARTS : LITERAL_PARTS)
    make_literal(_) = string(rand(random) < 0.02 ? rand(random, ("raw", "b", "x", "r ", "Base.r", "R")) : rand(random, ("r", "r", "s")), "\"", (make_part() for _ in 1:rand(random, 0:6))..., "\"",
                             rand(random) < 0.5 ? "" : rand(random, LITERAL_FLAGS))
    return "function f(a, b)\n $(replace(rand(random, LITERAL_PLACES), "VALUE" => make_literal))\nend"
end

"The text of each definition of the compiler."
function read_compiler_definitions()
    texts = String[]
    for file in CompilerInJulia.FILES
        text = read(joinpath(CompilerInJulia.FOLDER, file * ".gl"), String)
        reading = Compiler.read_definitions(text, Compiler.make_names())
        append!(texts, (Compiler.get_read_definition_text(reading, index) for index in eachindex(reading.definitions)))
    end
    return texts
end

"A function that gives the memory that only the process of the run has, in kB: the line `Private_Dirty:` of a file of Linux."
const PRIVATE_MEMORY_FUNCTION = """
    const LIBC = "libc.so.6"
    function read_private_memory()
        file = ccall((:open, LIBC), Int32, (Ptr{UInt8}, Int32), "/proc/self/smaps_rollup", Int32(0))
        bytes = Vector{UInt8}(undef, 4096)
        count = ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, 4096)
        ccall((:close, LIBC), Int32, (Int32,), file)
        index = 7
        while !(bytes[index - 6] == UInt8('e') && bytes[index] == UInt8('y') && bytes[index + 1] == UInt8(':'))
            index = index + 1
        end
        number = 0
        for place in (index + 2):count
            if bytes[place] == UInt8('k')
                return number
            elseif bytes[place] != UInt8(' ')
                number = 10 * number + Int(bytes[place]) - 48
            end
        end
        return -1
    end
    """
