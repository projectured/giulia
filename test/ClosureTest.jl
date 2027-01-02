# Closures, functions as values, the call of a value, and the type of a value, compared with stock Julia, also where a run ends with an error.

load_helpers("KeptObjects", "LanguageRun", "LanguageText")

const CLOSURE_TEXT = TEXT_FUNCTIONS * """
    abstract type Shape end
    struct Box <: Shape
        size::Int
    end
    struct Label <: Shape
        text::String
    end
    struct Cell
        name::String
        compute::Function
    end
    mutable struct Watcher
        action::Union{Nothing, Function}
        count::Int
    end

    function width(box::Box)
        return box.size
    end
    function width(label::Label)
        return ncodeunits(label.text)
    end
    function width(box::Box, scale::Int)
        return box.size * scale
    end
    function double(value::Int)
        return 2 * value
    end
    function add(value::Int, other::Int)
        return value + other
    end
    function drop(value::Int)
    end
    function tell(value)
        if value isa Int
            return make_number_text(value)
        elseif value isa String
            return value
        elseif value isa Bool
            if value
                return "true"
            end
            return "false"
        elseif value === nothing
            return "nothing"
        elseif value isa Float64
            return "a float"
        end
        return "another value"
    end
    # Give the result of a function for each number.
    function map_numbers(f::Function, numbers::Vector{Int})
        texts = String[]
        for number in numbers
            push!(texts, tell(f(number)))
        end
        return join_texts(texts, " ")
    end
    function each_number(f, numbers::Vector{Int})
        for number in numbers
            f(number)
        end
    end
    function count_numbers(f::Function, numbers::Vector{Int})
        count = 0
        for number in numbers
            if f(number)::Bool
                count = count + 1
            end
        end
        return count
    end
    function find_shape(text::String)::Shape
        if ncodeunits(text) > 1
            return Label(text)
        end
        return Box(9)
    end
    function find_text(text::String)::Union{Nothing, String}
        if ncodeunits(text) > 1
            return nothing
        end
        return text
    end
    # The same value, for a caller that does not know which function it is.
    function hide(value)
        return value
    end
    function make_adder(limit::Int)
        return (value::Int) -> value + limit
    end
    function make_text_adder(text::String, others::Vector{String})
        return () -> begin
            push!(others, text)
            return length(others)
        end
    end

    # ------------------------------------------------------------------------------------------------------------- the forms and the variables

    function run_forms(text::String)
        limit = ncodeunits(text)
        numbers = [1, 2, 3]
        texts = [map_numbers((value::Int) -> value * limit, numbers)]
        push!(texts, map_numbers((value::Int) -> value + 1, numbers))
        push!(texts, map_numbers(function (value::Int) return value - limit end, numbers))
        push!(texts, map_numbers(numbers) do value
            half = div(value::Int, 2)
            if half == 0
                return "none"
            end
            return half
        end)
        push!(texts, map_numbers(double, numbers))
        push!(texts, tell(((a::Int, b::Int) -> a * b)(limit, 7)))
        push!(texts, tell((() -> limit)()))
        return join_texts(texts, ", ")
    end
    function run_effect(text::String)
        found = Int[]
        each_number((value::Int) -> push!(found, value), [4, 5])
        each_number([6, 7]) do value::Int
            value == 7 || return
            push!(found, value)
        end
        each_number(drop, [8])
        return map_numbers(value -> value, found)
    end
    # Each pass of the loop has its own `scale`, and a closure keeps the value that a variable has when the closure is made.
    function run_passes(text::String)
        functions = Function[]
        for index in 1:3
            scale = index * 10
            push!(functions, (value::Int) -> value + scale + index)
        end
        total = 0
        for f in functions
            total = 100 * total + (f(1)::Int)
        end
        return tell(total)
    end
    # The variables have each kind of value: a number, a byte, a float, a text, a struct, a value of an open type, and a value that can be nothing.
    function run_kinds(text::String)
        byte = UInt8(200)
        half = 0.5
        word = text
        box = Box(4)
        shape = find_shape(text)
        found = find_text(text)
        empty = nothing
        letter = 'x'
        f = (value::Int) -> begin
            if found === nothing && empty === nothing
                return Int(byte) + value + box.size + width(shape) + ncodeunits(word)
            end
            if half * 3.0 == 1.5 && letter == 'x'
                return 77
            end
            return 78
        end
        g = hide(f)
        return combine_texts([tell(f(1)), " ", tell(g(1))])
    end
    # The values of a text in a closure, and closures in the code of a text.
    function run_joined_texts(text::String)
        count = 1
        name = :size
        describe = (value::Int) -> "\$name \$value of \$count in '\$text'"
        step = () -> begin
            count = count + 1
            return "\$count, \$(describe(count + 10))"
        end
        inner = "\$(step()) \$(step()) \$(((value::Int) -> value * count)(5)) \$(string((() -> text)(), count))"
        long = "\$(map_numbers([1, 2]) do value
            next = count + (value::Int)
            return next
        end)"
        return "\$inner|\$long|\$count"
    end
    function run_nested(text::String)
        a = ncodeunits(text)
        make = (b::Int) -> (c::Int) -> (d::Int) -> a * 1000 + b * 100 + c * 10 + d
        first = make(1)
        add_all = first(2)
        outer = (x::Int) -> begin
            inner = (y::Int) -> x + y + a
            return inner(x) + inner(1)
        end
        return combine_texts([tell(add_all(3)), " ", tell(make(4)(5)(6)), " ", tell(outer(10))])
    end
    function run_returned(text::String)
        adder = make_adder(ncodeunits(text))
        others = String[]
        add_text = make_text_adder(text, others)
        add_text()
        add_text()
        return combine_texts([tell(adder(5)), " ", tell(add_text()), " ", tell(length(others)), " ", tell(make_adder(3)(4))])
    end
    # A closure and its variables are alive after the search for free memory.
    function run_kept(text::String)
        cells = Cell[]
        for index in 1:20
            name = combine_texts([text, make_number_text(index)])
            push!(cells, Cell(name, () -> name))
        end
        GC.gc()
        total = 0
        for cell in cells
            name = cell.compute()
            if (name::String) == cell.name
                total = total + 1
            end
        end
        return tell(total)
    end

    # A closure with a `try`, and closures in each block of a `try`.
    function run_try(text::String)
        half = (value::Int) -> begin
            try
                return div(100, value)
            catch exception
                if exception isa DivideError
                    return value - 1
                end
                rethrow()
            finally
                GC.gc()
            end
        end
        texts = [tell(half(0)), tell(half(5))]
        actions = Function[]
        try
            push!(actions, () -> text)
            error("stop")
        catch exception
            push!(actions, () -> exception isa ErrorException)
        finally
            push!(actions, () -> 7)
        end
        for action in actions
            push!(texts, tell(action()))
        end
        return join_texts(texts, " ")
    end
    # The type that a test gives a variable is its type in the closure.
    function run_narrow(text::String)
        found = find_text(text)
        shape = find_shape(text)
        actions = Function[]
        if found !== nothing
            push!(actions, () -> ncodeunits(found) + 1)
        end
        if shape isa Box
            push!(actions, () -> shape.size)
        end
        push!(actions, () -> width(shape))
        texts = String[]
        for action in actions
            push!(texts, tell(action()))
        end
        return join_texts(texts, " ")
    end
    struct Counter
        count::Function
        function Counter(limit::Int)
            count = (value::Int) -> value + limit
            return new(count)
        end
    end
    function call_later(value::Int, action::Function = (other::Int) -> other + value)
        return action(10)
    end
    function call_named(value::Int; action::Function = (other::Int) -> other * value, scale::Int = 2)
        return tell(action(scale))
    end
    function run_defaults(text::String)
        size = ncodeunits(text)
        texts = [tell(Counter(size).count(2)), tell(call_later(size)), tell(call_later(size, double)), call_named(size), call_named(size; scale = 5)]
        push!(texts, call_named(size; action = (value::Int) -> value - size))
        push!(texts, call_named(size; action = double, scale = 9))
        # A function as a value has the methods of its default values too.
        later = hide(call_later)
        push!(texts, tell(later(size)))
        push!(texts, tell(later(size, double)))
        named = hide(call_named)
        push!(texts, tell(named(size)))
        return join_texts(texts, " ")
    end

    # ----------------------------------------------------------------------------------------------------------------- functions as values

    function run_places(text::String)
        cell = Cell("a", double)
        functions = [double, value -> 3, (value::Int) -> value + ncodeunits(text)]
        watcher = Watcher(nothing, 0)
        texts = [tell(cell.compute(4)), tell(functions[1](5)), tell(functions[2](5)), tell(functions[3](5)), tell(watcher.action === nothing)]
        watcher.action = double
        action = watcher.action
        if action !== nothing
            push!(texts, tell(action(8)))
        end
        if action isa Function
            push!(texts, tell(action(9)))
        end
        push!(texts, tell(double isa Function))
        push!(texts, tell(cell isa Function))
        return join_texts(texts, " ")
    end
    function run_methods(text::String)
        measure = hide(width)
        shapes = Shape[]
        push!(shapes, Box(3))
        push!(shapes, Label("abcd"))
        texts = String[]
        for shape in shapes
            push!(texts, tell(measure(shape)))
        end
        push!(texts, tell(measure(Box(3), 5)))
        same = width
        push!(texts, tell(same(Label("ab"))))
        push!(texts, tell(same(Box(3), 6)))
        return join_texts(texts, " ")
    end
    function run_same(text::String)
        a = make_adder(1)
        b = make_adder(1)
        c = make_adder(2)
        f = hide(double)
        g = hide(add)
        if ncodeunits(text) == 0
            g = hide(double)
        end
        values = [a === b, a === c, f === g, f === double, f === a, a === a, objectid(a) == objectid(b), objectid(a) == objectid(c)]
        texts = String[]
        for value in values
            push!(texts, tell(value))
        end
        return join_texts(texts, " ")
    end
    function has_wide(value)
        return value isa Shape
    end
    function run_hasmethod(text::String)
        # The first question needs the type of the run. The compiler answers the other two.
        asks = [shape -> hasmethod(width, Tuple{typeof(shape)}), shape -> hasmethod(width, Tuple{Box}), shape -> hasmethod(width, Tuple{String}) || has_wide(shape)]
        texts = String[]
        for ask in asks
            push!(texts, tell(ask(find_shape(text))))
            push!(texts, tell(ask(ncodeunits(text))))
        end
        return join_texts(texts, " ")
    end
    # The result of a call of a value has the type `Any`, so a method for its type can get it.
    function run_result(text::String)
        make = hide(function (size::Int)
            if size > 2
                return Box(size)
            end
            return Label("abcdefg")
        end)
        return combine_texts([tell(width(make(3))), " ", tell(width(make(1))), " ", tell(count_numbers((value::Int) -> value > 1, [1, 2, 3]))])
    end
    function run_typed(text::String)
        values = Any[]
        push!(values, 4)
        push!(values, "abc")
        push!(values, nothing)
        push!(values, Box(6))
        shape = values[4]::Shape
        number = values[1]::Union{Nothing, Int}
        return combine_texts([tell((values[1]::Int) + 1), " ", values[2]::String, " ", tell(width(shape)), " ", tell(number === nothing), " ",
                              tell(3::Int), " ", tell(values[3]::Nothing)])
    end

    # ------------------------------------------------------------------------------------------------- the variables that closures share

    # A closure and the function around it change the same variables, of each kind of value.
    function run_shared(text::String)
        count = ncodeunits(text)
        total = 0.5
        byte = UInt8(3)
        word = text
        box = Box(1)
        shape = find_shape(text)
        found = find_text(text)
        is_first = true
        step = () -> begin
            count = count + 1
            total = total * 2.0
            byte = byte + UInt8(1)
            word = combine_texts([word, "."])
            box = Box(box.size + count)
            shape = Label(word)
            found = nothing
            is_first = false
            return count
        end
        texts = [tell(is_first), tell(found === nothing), tell(width(shape)), tell(step())]
        count = count + 100
        GC.gc()
        push!(texts, tell(step()))
        push!(texts, tell(count))
        push!(texts, tell(total == 2.0))
        push!(texts, tell(Int(byte)))
        push!(texts, word)
        push!(texts, tell(box.size))
        push!(texts, tell(width(shape)))
        push!(texts, tell(found === nothing))
        push!(texts, tell(is_first))
        return join_texts(texts, " ")
    end
    function make_counter(count::Int)
        names = String[]
        add = (name::String) -> begin
            count = count + ncodeunits(name)
            push!(names, name)
            return length(names)
        end
        clear = () -> begin
            names = String[]
            count = 0
        end
        read = () -> combine_texts([tell(count), ":", join_texts(names, ",")])
        functions = Function[]
        push!(functions, add)
        push!(functions, clear)
        push!(functions, read)
        return functions
    end
    # The variables live on after the end of their function, and each call has its own.
    function run_counters(text::String)
        a = make_counter(ncodeunits(text))
        b = make_counter(100)
        texts = [tell(a[1]("x")), tell(a[1]("yz")), tell(b[1]("long"))]
        GC.gc()
        push!(texts, a[3]()::String)
        push!(texts, b[3]()::String)
        a[2]()
        a[1]("new")
        GC.gc()
        push!(texts, a[3]()::String)
        push!(texts, b[3]()::String)
        return join_texts(texts, " ")
    end
    # A shared variable that is nothing at first, and gets its other type in a closure.
    function run_shared_nothing(text::String)
        value = nothing
        set = (other::Int) -> begin
            if other > 2
                value = other
            else
                value = nothing
            end
            return
        end
        texts = [tell(value)]
        set(5)
        push!(texts, tell(value))
        set(1)
        push!(texts, tell(value))
        value = nothing
        push!(texts, tell(value))
        read = () -> value
        value = 9
        push!(texts, tell(read()))
        return join_texts(texts, " ")
    end
    # The closures of one pass share the variables of this pass. The variables of the function are the same in all passes.
    function run_shared_passes(text::String)
        actions = Function[]
        total = 0
        for index in 1:3
            count = index
            if index == 2
                count = count + ncodeunits(text)
            end
            push!(actions, () -> begin
                count = count + 10
                total = total + count
                return count
            end)
            push!(actions, () -> count + index)
            index = index * 100
            index == 200 && continue
            count = count + 1000
        end
        texts = String[]
        for action in actions
            push!(texts, tell(action()))
        end
        for action in actions
            push!(texts, tell(action()))
        end
        push!(texts, tell(total))
        return join_texts(texts, " ")
    end
    function run_shared_while(text::String)
        actions = Function[]
        index = 0
        while index < 4
            index = index + 1
            size = index
            push!(actions, () -> index * 100 + size)
            index == 3 && break
            for word in [text, "ab"]
                push!(actions, () -> ncodeunits(word) + size)
                size = size + 1
                word = "abcdefgh"
            end
        end
        texts = String[]
        for action in actions
            push!(texts, tell(action()))
        end
        return join_texts(texts, " ")
    end
    function run_shared_nested(text::String)
        count = ncodeunits(text)
        make = (step::Int) -> begin
            own = 0
            return () -> begin
                own = own + step
                count = count + own
                return own * 1000 + count
            end
        end
        a = make(1)
        b = make(10)
        texts = [tell(a()), tell(a()), tell(b()), tell(a()), tell(count)]
        return join_texts(texts, " ")
    end
    # The blocks of a `try` have shared variables, and a shared variable has its new value after an exception.
    function run_shared_try(text::String)
        count = 0
        actions = Function[]
        step = (value::Int) -> begin
            count = count + 1
            half = div(100, value)
            count = count + half
            return half
        end
        for value in [5, 0, 50]
            try
                own = value
                push!(actions, () -> begin
                    own = own + 1
                    return own
                end)
                own = own * 2
                step(value)
            catch exception
                push!(actions, () -> exception isa DivideError)
                exception = nothing
                count = count + 1000
            finally
                last = count
                push!(actions, () -> last)
                last = last + 1
            end
        end
        texts = [tell(count)]
        for action in actions
            push!(texts, tell(action()))
        end
        for action in actions
            push!(texts, tell(action()))
        end
        return join_texts(texts, " ")
    end
    function run_shared_finally(text::String)
        depth = 0
        inside = (action::Function) -> begin
            depth = depth + 1
            try
                return action()
            finally
                depth = depth - 1
            end
        end
        texts = [tell(inside(() -> inside(() -> depth))), tell(depth)]
        try
            inside(() -> error("stop"))
        catch
            push!(texts, tell(depth))
        end
        return join_texts(texts, " ")
    end
    # Each way out of a `try` runs the `finally` block, which has shared variables of its own: a `return`, a `break`, a `continue`, the end and an exception.
    function leave_shared(way::Int, actions::Vector{Function})
        for pass in 1:2
            try
                if way == 1
                    return pass
                elseif way == 2
                    break
                elseif way == 3
                    continue
                elseif way == 4
                    error("stop")
                end
            finally
                own = 10 * way + pass
                push!(actions, () -> begin
                    own = own + 1
                    return own
                end)
                own = own + 100
            end
        end
        return 0
    end
    function run_shared_leave(text::String)
        actions = Function[]
        texts = String[]
        for way in 1:5
            try
                push!(texts, tell(leave_shared(way, actions)))
            catch
                push!(texts, "stopped")
            end
        end
        for action in actions
            action()
            push!(texts, tell(action()))
        end
        return join_texts(texts, " ")
    end
    # The search for free memory runs before the shared variables have a value, also in a new pass of a loop.
    function run_shared_early(text::String)
        GC.gc()
        texts = String[]
        for index in 1:3
            GC.gc()
            word = combine_texts([text, make_number_text(index)])
            box = find_shape(word)
            read = () -> combine_texts([word, tell(width(box))])
            GC.gc()
            word = combine_texts([word, "."])
            box = find_shape("a")
            push!(texts, read())
        end
        others = [text]
        add = () -> push!(others, "b")
        add()
        others = [join_texts(others, "-")]
        add()
        push!(texts, join_texts(others, "+"))
        return join_texts(texts, " ")
    end
    # Many shared variables are alive after the search for free memory.
    function run_shared_kept(text::String)
        actions = Function[]
        for index in 1:50
            name = make_number_text(index)
            push!(actions, () -> begin
                name = combine_texts([name, text])
                return ncodeunits(name)
            end)
            name = combine_texts([name, "-"])
        end
        total = 0
        for round in 1:3
            GC.gc()
            for action in actions
                total = total + (action()::Int)
            end
        end
        return tell(total)
    end

    # ----------------------------------------------------------------------------------------------------------------- local functions

    function run_local(text::String)
        size = ncodeunits(text)
        twice(value::Int) = 2 * value + size
        function find_name(value::Int)
            if value > 4
                return "large"
            end
            return "small"
        end
        function add_size(value::Int)
            size = size + value
        end
        texts = [tell(twice(3)), find_name(twice(1)), find_name(1), map_numbers(twice, [1, 2])]
        each_number(add_size, [10, 20])
        push!(texts, tell(size))
        push!(texts, tell(twice(0)))
        return join_texts(texts, " ")
    end
    function run_local_itself(text::String)
        calls = 0
        base = ncodeunits(text)
        function find_factorial(value::Int)::Int
            calls = calls + 1
            if value < 2
                return 1
            end
            return value * find_factorial(value - 1) + base
        end
        function count_down(value::Int, action::Function)::Int
            value == 0 && return action()::Int
            return count_down(value - 1, () -> (action()::Int) + value)
        end
        # The function gives itself, and it goes as a value to another function.
        function find_last(value::Int)::Any
            if value > 3
                return value
            end
            return map_numbers(find_last, [value + 1, value + 2])
        end
        texts = [tell(find_factorial(5)), tell(calls), tell(count_down(4, () -> base)), tell(find_last(1))]
        later = hide(find_factorial)
        push!(texts, tell(later(4)))
        push!(texts, tell(calls))
        return join_texts(texts, " ")
    end
    # A closure and a local function below it use each other. The local function also calls itself, and it goes as a value to another function.
    function run_local_circle(text::String)
        base = ncodeunits(text)
        start = value -> make_small(value) + base
        function make_small(value::Int)::Int
            if value > 100
                return make_small(value - 100)
            elseif value > 10
                return start(value - 10)
            end
            return value * 2
        end
        texts = [tell(start(123)::Int), tell(make_small(204)), map_numbers(make_small, [3, 114])]
        return join_texts(texts, " ")
    end
    # A local function in each pass of a loop, and one that changes a variable of the function around it.
    function run_local_passes(text::String)
        actions = Function[]
        for index in 1:3
            function find_sum(value::Int)::Int
                value == 0 && return index
                return value + find_sum(value - 1)
            end
            push!(actions, find_sum)
        end
        texts = String[]
        for action in actions
            push!(texts, tell(action(4)))
        end
        return join_texts(texts, " ")
    end
    # A walk over a tree, the usual form of a local function in a program.
    struct Branch
        name::String
        parts::Vector{Branch}
    end
    function run_walk(text::String)
        tree = Branch("a", [Branch(text, Branch[]), Branch("c", [Branch("d", Branch[])])])
        names = String[]
        depth = 0
        function walk(branch::Branch)::Nothing
            depth = depth + 1
            push!(names, combine_texts([branch.name, tell(depth)]))
            for part in branch.parts
                walk(part)
            end
            depth = depth - 1
            return nothing
        end
        walk(tree)
        return join_texts(names, " ")
    end
    # Local functions without a written result type. The first one calls itself two times, and the other ones give another type, no value, and a tuple that grows.
    function run_untyped_local(text::String)
        base = ncodeunits(text)
        function find_step_sum(value::Int)
            value < 2 && return value + base
            return find_step_sum(value - 1) + find_step_sum(value - 2)
        end
        function find_text_or_number(value::Int)
            if value > 5
                return find_text_or_number(value - 5)
            elseif value == 3
                return "three"
            end
            return value
        end
        function count_down(value::Int)
            if value == 0
                return
            end
            base = base + value
            return count_down(value - 1)
        end
        find_depth(value) = value isa Tuple ? 1 + find_depth(value[1]) : 0
        pack(value::Int) = value == 0 ? nothing : (pack(value - 1),)
        return join_texts([tell(find_step_sum(7)), tell(find_text_or_number(13)), tell(find_text_or_number(14)), tell(count_down(4)), tell(base), tell(find_depth(pack(5)))], " ")
    end
    # Two local functions without a written result type that call each other, and one that gives itself to another function.
    function run_untyped_circle(text::String)
        base = ncodeunits(text)
        is_even(value::Int) = value == 0 ? true : is_odd(value - 1)
        is_odd(value::Int) = value == 0 ? false : is_even(value - 1)
        function find_last(value::Int)
            if value > 3
                return value + base
            end
            return map_numbers(find_last, [value + 1, value + 2])
        end
        return join_texts([tell(is_even(6)), tell(is_even(7)), tell(is_odd(base)), tell(find_last(1))], " ")
    end
    # The walk over a tree without a written result type and with one.
    function run_untyped_walk(text::String)
        tree = Branch("a", [Branch(text, Branch[]), Branch("c", [Branch("d", Branch[])])])
        names = String[]
        function walk(branch::Branch)
            push!(names, branch.name)
            for part in branch.parts
                walk(part)
            end
        end
        function count_branches(branch::Branch)
            count = 1
            for part in branch.parts
                count = count + count_branches(part)
            end
            return count
        end
        walk(tree)
        return combine_texts([join_texts(names, " "), " ", tell(count_branches(tree))])
    end
    # A shared variable has its value when the run ends with an error.
    function fail_shared(text::String)
        count = ncodeunits(text)
        step = () -> begin
            count = count - 1
            return div(10, count)
        end
        total = 0
        while count > -3
            total = total + step()
        end
        return tell(total)
    end

    # ------------------------------------------------------------------------------------------------------------------------- the faults

    # The function for the first letter of a text.
    function find_function(text::String)
        functions = Any[]
        push!(functions, double)
        push!(functions, add)
        push!(functions, width)
        push!(functions, (value::Int) -> value)
        push!(functions, (value::String) -> value)
        push!(functions, () -> 1)
        push!(functions, 5)
        push!(functions, "text")
        push!(functions, nothing)
        push!(functions, Box(1))
        push!(functions, value -> error("stop"))
        return functions[ncodeunits(text) + 1]
    end
    function fail_no_argument(text::String)
        return tell(find_function(text)())
    end
    function fail_number(text::String)
        return tell(find_function(text)(1))
    end
    function fail_text(text::String)
        return tell(find_function(text)(text))
    end
    function fail_box(text::String)
        return tell(find_function(text)(Box(2)))
    end
    function fail_two(text::String)
        return tell(find_function(text)(2, 3))
    end
    function fail_type(text::String)
        return tell(find_function(text)::Int)
    end
    function fail_union_type(text::String)
        value = find_function(text)::Union{Nothing, String}
        return tell(value)
    end
    function fail_shape_type(text::String)
        value = find_function(text)::Shape
        return tell(width(value))
    end
    # The method reads its own closures from arrays.
    function run_arrays(text::String)
        limit = ncodeunits(text)
        tests = [value::Int -> value < limit]
        push!(tests, tests[1])
        pairs = [(() -> text, limit)]
        shown = tell(tests[2](2))
        for (give, count) in pairs
            shown = join_texts([shown, give(), tell(count)], " ")
        end
        last_test = pop!(tests)
        first_test = popfirst!(tests)
        return join_texts([shown, tell(last_test(0)), tell(first_test(3)), tell(length(tests))], " ")
    end
    function run_catch(text::String)
        try
            f = find_function(text)
            return tell(f(1)::Int)
        catch exception
            if exception isa MethodError
                return "method"
            elseif exception isa TypeError
                return "type"
            elseif exception isa ErrorException
                return exception.msg
            end
            return "other"
        end
    end
    # Each call leaves out a default value and gives a keyword a closure, or a value that holds one.
    struct Holder{T}
        value::T
    end
    struct Route
        start::Int
        change
        function Route(start::Int, step::Int = 1; change = 2)
            return new(start + step, change)
        end
    end
    function tell_change(count::Int, step::Int = 1; change = 2)
        return string(step, " ", change(count))
    end
    function tell_written(count::Int, step::Int = 1; change::Function)::String
        return string(step, " ", change(count))
    end
    function tell_each(value::T, step::Int = 1; other::T = value, change = 2) where {T}
        return string(step, " ", other, " ", change(value))
    end
    function tell_held(count::Int, step::Int = 1; held = 2)
        return string(step, " ", held.value(count))
    end
    function tell_first(count::Int, step::Int = 1; parts = 2)
        return string(step, " ", parts[1](count))
    end
    # The method with all arguments is another one. The method with the default value does not have its keyword, or has another type for it.
    function tell_other(count::Int, step = 1; size = 2)
        return "the first method"
    end
    function tell_other(count::Int, step::Int; change = 3)
        return string(step, " ", change(count))
    end
    function tell_wider(count::Int, step = 1; change::Int = 2)
        return "the first method"
    end
    function tell_wider(count::Int, step::Int; change = 3)
        return string(step, " ", change(count))
    end
    function run_left_out(text::String)
        count = ncodeunits(text)
        return tell_change(count; change = value -> value + 9)
    end
    function run_left_out_written(text::String)::String
        count = ncodeunits(text)
        change = value -> value + count
        return tell_written(4; change)
    end
    function run_left_out_forms(text::String)
        count = ncodeunits(text)
        texts = [tell_change(count, 1; change = value -> value + 9), tell_change(4; change = value -> (other -> other + value)(count))]
        push!(texts, tell_each(count; change = value -> value - 5))
        push!(texts, tell_each(count; other = 7, change = value -> value * count))
        push!(texts, tell_held(count; held = Holder(value -> value + 6)))
        push!(texts, tell_held(count; held = Holder(value -> value + count)))
        push!(texts, tell_first(count; parts = (value -> value + 2, 3)))
        push!(texts, tell_other(count; change = value -> value + 3))
        push!(texts, tell_wider(count; change = value -> value + 4))
        values = Any[count]
        push!(texts, tell_change(values[1]; change = value -> value + count))
        return join_texts(texts, ", ")
    end
    function run_left_out_struct(text::String)
        count = ncodeunits(text)
        route = Route(count; change = value -> value + count)
        return string(route.start, " ", route.change(5))
    end
    """

const PLACES_OF_FUNCTIONS = ["a"^count for count in 0:10]

"The calls of the functions of the program that get a text."
function make_value_slots()
    names = [String(m.captures[1]) for m in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, CLOSURE_TEXT)]
    has_places(name) = startswith(name, "fail_") || name == "run_catch"
    return [name => argument for name in names for argument in (has_places(name) ? PLACES_OF_FUNCTIONS : ["", "abc"])]
end

@testset "closures and functions as values" begin
    calls = make_value_slots()
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(CLOSURE_TEXT, calls; copy_limit) == []
    end
end

# The own methods of an operation in closures and with functions as values.
const OPERATION_TEXT = TEXT_FUNCTIONS * """
    struct Color
        red::Int
    end
    mutable struct Actions
        items::Vector{Function}
        count::Int
    end
    function Base.:(==)(a::Color, b::Color)
        return rem(a.red, 10) == rem(b.red, 10)
    end
    function Base.isless(a::Color, b::Color)
        return a.red < b.red
    end
    function Base.:+(a::Color, b::Color)
        return Color(a.red + b.red)
    end
    function Base.getindex(actions::Actions, place::Int)
        return actions.items[place]
    end
    function Base.setindex!(actions::Actions, action::Function, place::Int)
        actions.items[place] = action
        actions.count = actions.count + 1
    end
    function Base.length(actions::Actions)
        return length(actions.items)
    end
    function Base.push!(actions::Actions, action::Function)
        push!(actions.items, action)
        return actions
    end
    function Base.pop!(actions::Actions)
        actions.count = actions.count + 100
        return
    end
    function join_numbers(numbers::Vector{Int})
        texts = String[]
        for number in numbers
            push!(texts, make_number_text(number))
        end
        return join_texts(texts, " ")
    end
    function make_actions()
        return Actions(Function[], 0)
    end
    function count_where(colors::Vector{Color}, test::Function)
        count = 0
        for color in colors
            if test(color)::Bool
                count = count + 1
            end
        end
        return count
    end
    function run_compare(text::String)
        colors = [Color(1), Color(11), Color(2), Color(ncodeunits(text))]
        wanted = Color(21)
        a = count_where(colors, color::Color -> color == wanted)
        b = count_where(colors, color::Color -> color != wanted)
        c = count_where(colors, color::Color -> color < wanted && wanted >= color)
        return join_numbers([a, b, c])
    end
    function run_sum(text::String)
        total = Color(0)
        add = color::Color -> begin
            total = total + color
            return total.red
        end
        first = add(Color(3))
        second = add(Color(ncodeunits(text)))
        return join_numbers([first, second, total.red, Int(total == Color(3))])
    end
    function run_actions(text::String)
        actions = make_actions()
        push!(actions, x::Int -> x + 1)
        add! = factor::Int -> push!(actions, x::Int -> x * factor)
        add!(10)
        actions[1] = x::Int -> x + ncodeunits(text)
        change = () -> begin
            actions[2] = x::Int -> x * 100
            return length(actions)
        end
        before = actions[2](5)::Int
        count = change()
        return join_numbers([before, count, actions[1](5)::Int, actions[2](5)::Int, actions.count])
    end
    function run_short(text::String)
        actions = make_actions()
        clear = () -> pop!(actions)
        clear()
        clear()
        return make_number_text(actions.count)
    end
    """

const OPERATION_CALLS = [name => argument for name in ("run_compare", "run_sum", "run_actions", "run_short") for argument in ("", "abc")]

# Only a closure gives the variable a value that can run. The other assignments stand in a branch that a test of a type takes out, or there is none.
const FIRST_VALUE_TEXT = TEXT_FUNCTIONS * """
    mutable struct Stream
        size::Int
    end
    open_stream(action::Function, size::Int) = action(Stream(size))
    call_with(action::Function, value::Int) = action(value)::Int
    measure(value::Int) = value
    measure(value::String) = ncodeunits(value)
    function run_only_local(text::String)
        local found
        return string(call_with(ncodeunits(text)) do value
            found = value + 1
            return found * 2
        end)
    end
    function run_excluded_branch(text::String)
        if text isa Int
            found = 1
        end
        return string(call_with(ncodeunits(text)) do value
            found = value + 2
            return found * 2
        end)
    end
    function add_for_type(value::T) where {T}
        if T === Int
            found = value * 100
        end
        return call_with(3) do step
            found = step + 1
            return found * step
        end
    end
    run_type_parameter(text::String) = string(add_for_type(text), " ", add_for_type(ncodeunits(text)))
    function run_download(text::String)
        local file
        names = String[]
        total = open_stream(ncodeunits(text)) do stream
            stream.size == 0 && return 0
            file = combine_texts(["file ", text])
            report() = push!(names, file)
            report()
            for step in 1:stream.size::Int
                stream.size = stream.size::Int - 1
                report()
            end
            return length(names)
        end
        return combine_texts([string(total), " ", join_texts(names, ", ")])
    end
    function run_deep(text::String)
        local found
        return string(call_with(ncodeunits(text)) do value
            local inner
            total = call_with(value + 1) do other
                found = other * 2
                inner = combine_texts([text, "!"])
                return found + ncodeunits(inner)
            end
            return total + value
        end)
    end
    function run_two_closures(text::String)
        local found
        first = call_with(ncodeunits(text)) do value
            if text isa Int
                found = 1
            end
            return value
        end
        second = call_with(first) do value
            found = value + 1
            return found * 2
        end
        third = call_with(second) do value
            found = value * 3
            return found
        end
        return string(first, " ", second, " ", third)
    end
    function run_no_value(text::String)
        local found
        return string(call_with(ncodeunits(text)) do value
            local other
            if text isa Int
                found = 1
            end
            return value + call_with(value) do step
                if value isa String
                    other = "none"
                end
                return step
            end
        end)
    end
    function run_passes(text::String)
        actions = Function[]
        for index in 1:3
            local label, count::Int
            push!(actions, step -> (label = combine_texts([text, string(index)]); count = step + ncodeunits(label); count))
        end
        total = 0
        for action in actions
            total = total * 10 + action(length(actions))::Int
        end
        return string(total)
    end
    function run_open_type(text::String)
        local found::Any
        first = call_with(1) do value
            found = combine_texts([text, "ab"])
            return measure(found)
        end
        return string(first, " ", call_with(first) do value
            found = value + 5
            return measure(found)
        end)
    end
    function run_local_function(text::String)
        local kept
        function keep(value::Int)
            kept = [value, value + 1]
            push!(kept, 9)
            return kept[1] + length(kept)
        end
        return string(keep(ncodeunits(text)) + keep(4))
    end
"""

@testset "a closure gives a variable its first value" begin
    names = ["only_local", "excluded_branch", "type_parameter", "download", "deep", "two_closures", "no_value", "passes", "open_type", "local_function"]
    for is_direct in (false, true)
        program = compile_program(FIRST_VALUE_TEXT; is_direct)
        @test find_differences(program, FIRST_VALUE_TEXT, ["run_$name" => text for name in names for text in ("", "abc")]) == []
    end
end

# The method of default values keeps the exact type of each value that holds no closure, so a wrong type is an error of the edit, and a number needs no memory.
@testset "a call that leaves out a default value hides only the types of closures" begin
    methods = """
        function f(a::Int, b = 1; c = 2)
            return 0
        end
        function f(a::Int, b::Int; c::Int = 3)
            return a + b + c
        end
        function g(a::Int, b::Int = 1; c::Int = 2)
            return a + b + c
        end
        """
    program = ask_about(methods * "function use(a::Int)\n    return f(a; c = a)\nend\n")
    @test find_errors(program) == [] && read_made_bytes(program, ["use(Int)"]) == [0]
    for (call, message) in ("f(a; c = \"b\")" => "the keyword c of f(Int, Int) needs Int, the call gives String", "g(a; c = \"b\")" => "the keyword c of g(Int) needs Int, the call gives String",
                            "g(a; c = x -> x + a)" => "the keyword c of g(Int) needs Int, the call gives Function")
        @test find_errors(ask_about(methods * "function use(a::Int)\n    return $call\nend\n")) == [("use(Int)", 2, message)]
    end
end

@testset "closures with the own methods of an operation" begin
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(OPERATION_TEXT, OPERATION_CALLS; copy_limit) == []
    end
end

@testset "a method with closures makes and keeps only what its summary says" begin
    for (text, calls, least) in ((CLOSURE_TEXT, make_value_slots(), 15), (OPERATION_TEXT, OPERATION_CALLS, 8))
        program = ask_about(text)
        check = start_kept_check!(slot -> Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)), (slot, result) -> list_result_objects(program, slot, result))
        declared_text, declared, with_bytes = declare_made_bytes(program, text)
        @test find_differences(declared_text, calls; safety_level = 2, change = add_kept_check) == []
        @test unique(check.faults) == []
        @test find_memory_differences(program) == []
        @test declared >= least && with_bytes >= 1 && sum(values(check.calls)) >= 5 * least
    end
end

# Functions around a block. The block of the tests gives a value for the text "" and none for each other text.
const PASSED_TEXT = TEXT_FUNCTIONS * """
    mutable struct Door
        entries::Int
        lines::Vector{String}
    end
    struct Room
        door::Door
        action::Function
    end
    abstract type Way end
    struct Short <: Way
    end
    struct Long <: Way
        count::Int
    end
    const DEPTH = ScopedValue(0)

    function pass_through(action::Function, door::Door)
        door.entries = door.entries + 1
        try
            return action()
        finally
            door.entries = door.entries - 1
        end
    end
    function pass_twice(action::Function, door::Door)
        return pass_through(() -> pass_through(action, door), door)
    end
    function pass_deeper(action::Function, door::Door, depth::Int = 3; is_noted::Bool = true)::Any
        if is_noted
            push!(door.lines, "at")
        end
        if depth == 0
            return action()
        end
        return pass_deeper(action, door, depth - 1; is_noted)
    end
    function pass_scoped(action::Function, door::Door)
        return with(action, DEPTH => DEPTH[] + 1)
    end
    function pass_caught(action::Function, door::Door)
        try
            error("a problem")
        catch
            return pass_through(action, door)
        end
    end
    function pass_checked(action::Function, door::Door)
        provides(door.entries == 0)
        return action()
    end
    function pass_way(action::Function, door::Door, way::Short)
        return action()
    end
    function pass_way(action::Function, door::Door, way::Long)::Any
        if way.count > 0
            return pass_way(action, door, Long(way.count - 1))
        end
        return pass_through(action, door)
    end
    function pass_invoked(action::Function, door::Door)
        return invoke(pass_through, Tuple{Function, Door}, action, door)
    end
    function Base.getindex(room::Room, place::Int)
        return pass_through(room.action, room.door)
    end
    function Base.:+(room::Room, place::Int)
        return room[place]
    end

    function make_block(door::Door, text::String)
        if text == ""
            return () -> 5
        end
        return () -> push!(door.lines, text)
    end
    function find_way(text::String)::Way
        if ncodeunits(text) == 1
            return Short()
        end
        return Long(ncodeunits(text))
    end
    function describe_door(door::Door)
        return make_number_text(length(door.lines) * 100 + door.entries * 10 + DEPTH[])
    end
    # CALLS
    """
const PASSED_CALLS = ["pass_through(block, door)", "pass_twice(block, door)", "pass_deeper(block, door)", "pass_deeper(block, door, 1; is_noted = false)",
                      "pass_scoped(block, door)", "pass_caught(block, door)", "pass_checked(block, door)", "pass_way(block, door, find_way(text))",
                      "pass_invoked(block, door)", "Room(door, block)[1]", "Room(door, block) + 1", "with(() -> pass_through(block, door), DEPTH => 2)",
                      "(() -> pass_through(block, door))()", "function_of(block)(door)"]

"The functions of the tests: `run_1` does not use the value of the first call, and `use_1` uses it."
function make_passed_text()
    text = replace(PASSED_TEXT, "# CALLS" => """
        function function_of(action::Function)
            return door::Door -> pass_through(action, door)
        end
        # CALLS""")
    return join([text; [startswith(call, "Room") ? "" : """
        function run_$index(text::String)
            door = Door(0, String[])
            block = make_block(door, text)
            $call
            return describe_door(door)
        end
        """ for (index, call) in enumerate(PASSED_CALLS)]; ["""
        function use_$index(text::String)
            door = Door(0, String[])
            block = make_block(door, text)
            value = $call
            if value isa Int
                return make_number_text(value)
            end
            return "another value"
        end
        """ for (index, call) in enumerate(PASSED_CALLS)]])
end

@testset "a function passes on that a block gave no value" begin
    text = make_passed_text()
    runs = [name for name in ("run_$index" for index in eachindex(PASSED_CALLS)) if occursin("function $name(", text)]
    uses = ["use_$index" for index in eachindex(PASSED_CALLS)]
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        # Nobody uses the value, or the block gives one.
        @test find_differences(text, [[name => argument for name in runs for argument in ("", "a", "abc")]; [name => "" for name in uses]]; settings...) == []
        program = compile_program(text; settings...)
        results = run_calls(program, [name => argument for name in uses for argument in ("a", "abc")])
        @test unique(result.text for result in results) == ["the called function gives no value, and the place of its call needs one"]
    end

    @testset "a condition that names the result uses the value" begin
        program = compile_program(TEXT_FUNCTIONS * """
            function pass_checked(action::Function)
                provides(result -> result isa Int)
                return action()
            end
            function run_checked(text::String)
                lines = String[]
                if text == ""
                    pass_checked(() -> 5)
                else
                    pass_checked(() -> push!(lines, text))
                end
                return "done"
            end
            """)
        @test [result.text for result in run_calls(program, ["run_checked" => "", "run_checked" => "a"])] ==
              ["done", "the called function gives no value, and the place of its call needs one"]
    end
end

@testset "a run at level 2 ends when a function that a method calls breaks the declaration of the method" begin
    text = TEXT_FUNCTIONS * """
        const LIBC = "libc.so.6"
        struct NotFound <: Exception
            place::Int
        end
        struct Cell
            compute::Function
        end
        # Each number gives a function with another way out: a number, a fault of the language, a value of the program, a text, and no method for the call.
        function make_action(way::Int)
            actions = [value -> 7, value -> div(1, way - 1), value -> throw(NotFound(way)), value -> "text", () -> 7]
            return actions[way + 1]
        end
        function call_quietly(action::Function, way::Int)
            declares(!throws)
            return action(way)
        end
        function call_known(cell::Cell, way::Int)
            declares(throws(NotFound, TypeError))
            return cell.compute(way)::Int
        end
        function run_quietly(text::String)
            way = ncodeunits(text)
            try
                if call_quietly(make_action(way), way) isa Int
                    return "a number"
                end
                return "another value"
            catch
                return "caught"
            end
        end
        function run_known(text::String)
            way = ncodeunits(text)
            try
                return make_number_text(call_known(Cell(make_action(way)), way))
            catch
                return "caught"
            end
        end
        # `rethrow()` and the end of a `finally` throw an exception again. It leaves the method that declares as at its first throw.
        function pass_on(action::Function, way::Int, is_caught::Bool)
            if is_caught
                try
                    return action(way)
                catch
                    rethrow()
                end
            end
            try
                return action(way)
            finally
                div(way, 1)
            end
        end
        function call_through(way::Int, is_caught::Bool)
            declares(throws(NotFound))
            return pass_on(make_action(way), way, is_caught)
        end
        function run_through(text::String, is_caught::Bool)
            try
                if call_through(ncodeunits(text), is_caught) isa Int
                    return "a number"
                end
                return "another value"
            catch
                return "caught"
            end
        end
        function run_rethrow(text::String)
            return run_through(text, true)
        end
        function run_finally(text::String)
            return run_through(text, false)
        end
        # A closure throws through a method that declares, and a closure around a call of a method that declares.
        function run_around(text::String)
            way = ncodeunits(text)
            around = value -> begin
                try
                    return call_known(Cell(make_action(way)), way)
                catch exception
                    return exception isa NotFound
                end
            end
            if call_quietly(around, way) === true
                return "taken"
            end
            return "another value"
        end
        # The number of a value that can change, that of a closure which holds one, and a C function.
        function ask_same(cell::Cell)
            declares(same_result)
            return cell.compute()
        end
        function ask_inside(cell::Cell)
            declares(!outside_effect)
            return cell.compute()
        end
        function make_question(way::Int)
            values = [way]
            read = () -> values
            give = () -> way
            actions = [() -> objectid(way), () -> objectid(give), () -> objectid(values), () -> objectid(read), () -> ccall((:getppid, LIBC), Int32, ())]
            return Cell(actions[way + 1])
        end
        function run_same(text::String)
            ask_same(make_question(ncodeunits(text)))
            return "the same"
        end
        function run_inside(text::String)
            ask_inside(make_question(ncodeunits(text)))
            return "inside"
        end
        # The array that a closure holds is a part of the closure, and so is the box of a shared variable.
        function call_reader(action::Function)
            declares(!writes)
            return action()
        end
        function run_reader(text::String)
            way = ncodeunits(text)
            values = [way]
            count = 0
            add = () -> begin
                push!(values, 1)
                return length(values)
            end
            step = () -> begin
                count = count + 1
                return count
            end
            make = () -> begin
                made = [way]
                push!(made, 1)
                return length(made)
            end
            actions = [() -> length(values), make, add, step]
            call_reader(actions[way + 1])
            return make_number_text(count + length(values))
        end
        # A cycle of calls through a function has the measure of the method in it.
        function walk(depth::Int, next::Function)::Int
            declares(ends(measure = depth))
            if depth == 0
                return 0
            end
            return 1 + next(depth)::Int
        end
        function run_walk(text::String)
            function next(depth::Int)::Int
                return walk(depth - ncodeunits(text), next)
            end
            return make_number_text(walk(3, next))
        end
        # The loops with a measure of a closure are not those of its method. The first number breaks the measure of the second loop of the inner closure.
        function run_loops(text::String)
            size = ncodeunits(text)
            rest = 2
            while rest > 0
                declares(ends(measure = rest))
                rest = rest - 1
            end
            count = 3
            outer = (step::Int) -> begin
                passes = 0
                inner = (other::Int) -> begin
                    while other > 0
                        declares(ends(measure = other))
                        other = other - 1
                    end
                    while count > 0
                        declares(ends(measure = count))
                        count = count - step
                        passes = passes + 1
                    end
                    return passes
                end
                found = inner(2)
                while passes > 0
                    declares(ends(measure = passes - step))
                    passes = passes - 1
                end
                return found
            end
            try
                return make_number_text(outer(size))
            catch
                return "caught"
            end
        end
        function count_named(start::Int; step::Int = 1)
            down = () -> begin
                while start > 0
                    declares(ends(measure = start))
                    start = start - step
                end
                return start
            end
            return down()
        end
        function run_named(text::String)
            return make_number_text(count_named(3; step = ncodeunits(text)))
        end
        """
    calls = ["run_$name" => "a"^count for name in ("quietly", "known", "rethrow", "finally", "around", "same", "inside", "reader", "walk", "loops", "named") for count in 0:(name == "reader" ? 3 : 4)]
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(text, calls; copy_limit, safety_level = 2) == []
    end
    results = Dict(call => result.text for (call, result) in zip(calls, run_calls(compile_program(text; safety_level = 2), calls)))
    list_results(name) = [results["run_$name" => "a"^count] for count in 0:4 if haskey(results, "run_$name" => "a"^count)]
    threw(method, words, name) = "`$method` declares `$words`, and its run threw `$name`"
    quietly(name) = threw("call_quietly(Function, Int)", "!throws", name)
    known(name) = threw("call_known(Cell, Int)", "throws(NotFound, TypeError)", name)
    @test list_results("quietly") == ["a number", quietly("DivideError"), quietly("NotFound"), "another value", quietly("MethodError")]
    @test list_results("known") == ["7", known("DivideError"), "caught", "caught", known("MethodError")]
    through(name) = threw("call_through(Int, Bool)", "throws(NotFound)", name)
    @test list_results("rethrow") == list_results("finally") == ["a number", through("DivideError"), "caught", "another value", through("MethodError")]
end

# A struct or a tuple that holds a closure of the method. While the body of the method is checked, only the checker knows the variables of the closure, so no question
# about the struct can wait for them.
const HOLDING_STRUCTS = TEXT_FUNCTIONS * """
    struct Holder{F}
        action::F
    end
    mutable struct Slot{F}
        action::F
        count::Int
    end
    struct Chain{F}
        action::F
        next::Union{Nothing,Chain{F}}
    end
    """

const HELD_CLOSURE_HEAD = HOLDING_STRUCTS * """
    @noinline function get_open(value)
        return value
    end
    function make_holder(count::Int)
        if count > 5
            return nothing
        end
        return Holder(() -> count)
    end
    function run_result(text::String)
        return string(make_holder(ncodeunits(text)) === nothing, make_holder(7) === nothing)
    end
    """

const HELD_CLOSURES = [
    "holder" => "Holder(read)", "slot" => "Slot(read, 2)", "chain" => "Chain(read, Chain(read, nothing))", "tuple" => "(Holder(read), 1)", "named" => "(action = Holder(read), size = 2)",
    "vector" => "[Slot(read, 1)]", "nested" => "Holder((Holder(read), [read]))"]

const USES_OF_HELD = [
    "open" => "held = Any[made]\nresult = length(held)",
    "same" => "if get_open(made) === made\n    result = 3\nend",
    "maybe" => "held = nothing\nif count > 0\n    held = made\nend\nif held !== nothing\n    result = 4\nend",
    "type" => "if ismutable(made)\n    result = 5\nend\nif isbits(made)\n    result = result + 1\nend",
    "names" => "result = length(fieldnames(typeof(made)))",
    "field" => "name = Symbol(\"action\")\nheld = getfield(made, name)\nif hasfield(typeof(made), name)\n    result = 6\nend",
    "task" => "task = @async made\nheld = fetch(task)\nresult = 7"]

@testset "a struct that holds a closure of the method goes to each place, beside a call of the closure" begin
    # A tuple and an array have no names of fields.
    is_refused(held, use) = held in ("tuple", "vector") && use in ("names", "field")
    cases = [(held, use) for held in HELD_CLOSURES for use in USES_OF_HELD if !is_refused(first(held), first(use))]
    text = HELD_CLOSURE_HEAD * join("""
        function use_$(held)_$(use)(count::Int)::Int
            read = () -> count
            made = $made
            result = 0
            $statements
            return result + read()
        end
        function run_$(held)_$(use)(text::String)
            return string(use_$(held)_$(use)(ncodeunits(text)))
        end
        """ for ((held, made), (use, statements)) in cases)
    calls = ["run_result" => "a"; ["run_$(held)_$(use)" => "ab" for ((held, _), (use, _)) in cases]]
    @test find_differences(compile_program(text), text, calls) == []
end

# Fault 76: the type of the object of an open use can name a closure in its braces, as `Keeping{T}` in an exact code. This name has parentheses.
const CLOSURE_IN_OPEN_TYPE = TEXT_FUNCTIONS * """
    abstract type Keeping{T} end
    struct Keeper{T} <: Keeping{T}
        action::T
    end
    mutable struct Counter{T} <: Keeping{T}
        action::T
        count::Int
    end
    struct Place{T}
        item::Keeping{T}
    end
    function make_adder(count::Int)
        return x -> x + count
    end
    function add_three(x::Int)
        return x + 3
    end
    @noinline function pick(action::T, is_counter::Bool)::Keeping{T} where {T}
        if is_counter
            return Counter{T}(action, 4)
        end
        return Keeper{T}(action)
    end
    function use_array(action::T)::Int where {T}
        items = Keeping{T}[Keeper{T}(action), Counter{T}(action, 2)]
        return items[1].action(5) + items[2].action(6) + items[2].count
    end
    function use_field(action::T)::Int where {T}
        return Place{T}(Keeper{T}(action)).item.action(5)
    end
    function use_result(action::T)::Int where {T}
        return pick(action, true).action(5) + pick(action, false).action(6)
    end
    function use_write(action::T)::Int where {T}
        item = pick(action, true)
        item.count = 9
        item.action = action
        return item.count + item.action(1)
    end
    function use_names(action::T)::Int where {T}
        item = pick(action, false)
        name = Symbol("action")
        if isdefined(item, :action) && isdefined(item, name) && !isdefined(item, :count)
            return length(fieldnames(typeof(item)))
        end
        return 0
    end
    """

@testset "an open use of a field whose object has a type with a closure in its braces" begin
    uses, actions = ["array", "field", "result", "write", "names"], ["closure" => "make_adder(ncodeunits(text))", "function" => "add_three", "text" => "x -> x + ncodeunits(text)"]
    text = CLOSURE_IN_OPEN_TYPE * join("function run_$(use)_$(name)(text::String)\n    return string(use_$use($action))\nend\n" for use in uses for (name, action) in actions)
    program = compile_program(text)
    calls = ["run_$(use)_$(name)" => "ab" for use in uses for (name, _) in actions]
    @test find_differences(program, text, calls) == []
    @test only(run_calls(program, ["run_array_closure" => "ab"])).text == "17"
end

# A method without a type for its argument reads the field that holds a closure of its caller, so the run finds the field by its name in the description of the struct.
const OPEN_READ_HEAD = HOLDING_STRUCTS * """
    mutable struct MutableCell{T}
        value::T
    end
    function get_action(held)
        return held.action
    end
    function call_action(held)
        return held.action()
    end
    function get_next(held)
        return held.next
    end
    function set_action(held, action)
        held.action = action
        return held
    end
    function get_value(cell)
        return cell.value
    end
    function call_keyword(step::Int; held = 2)
        return step + held.action()
    end
    """

const OPEN_READS = [
    "read" => "get_action(Holder(() -> count))()", "text" => "call_action(Holder(() -> string(text, count)))", "slot" => "call_action(set_action(Slot(add, 2), add))",
    "chain" => "call_action(get_next(Chain(add, Chain(add, nothing))))", "tuple" => "get_action(Holder((() -> count, 2)))[1]()", "nested" => "call_action(get_action(Holder(Holder(add))))",
    "any" => "call_action(Any[Holder(add)][1])", "two" => "(call_action(Holder(() -> count)), call_action(Holder(add)))", "inner" => "call_action(Holder(() -> call_action(Holder(() -> count))))",
    "shared" => "call_action(Holder(raise)) + total", "same" => "get_action(Holder(add)) === add", "keyword" => "call_keyword(1; held = Holder(() -> count))",
    "cell" => "get_value(MutableCell(add))()"]

@testset "a method without a type for its argument reads a closure of its caller from a struct" begin
    text = OPEN_READ_HEAD * join("""
        function run_$name(text::String)
            count = ncodeunits(text) + 9
            total = 0
            add = () -> count + 2
            raise = () -> begin
                total = total + count
                return total
            end
            return string($call)
        end
        """ for (name, call) in OPEN_READS)
    @test find_differences(compile_program(text), text, ["run_$name" => "ab" for (name, _) in OPEN_READS]) == []
end
