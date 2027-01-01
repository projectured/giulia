# The value of a block, of `test ? value : other`, of an `if`, of a `try` and of an assignment. Stock Julia runs the same programs.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const BLOCK_PROGRAM = """
    struct Label
        text::String
    end
    mutable struct Counter
        count::Int
        name::Union{Nothing, String}
        value::Any
    end
    struct Reader
        lines::Vector{String}
        place::Vector{Int}
    end
    function count_up!(counter::Counter)::Int
        counter.count = counter.count + 1
        return counter.count
    end
    function note!(notes::Vector{String}, text::String)::String
        push!(notes, text)
        return text
    end
    function open_value(value)::Any
        return value
    end
    function read_line!(reader::Reader)
        if reader.place[1] > length(reader.lines)
            return nothing
        end
        reader.place[1] = reader.place[1] + 1
        return reader.lines[reader.place[1] - 1]
    end
    function read_error(call::F)::String where {F}
        try
            return string(call())
        catch exception
            io = IOBuffer()
            showerror(io, exception)
            return string(nameof(typeof(exception)), ": ", String(Base.take!(io)))
        end
    end

    # Each path has its value, and a path that leaves the function or the loop has none.
    function describe_size(count::Int)
        return count > 9 ? "many" : count > 3 ? "some" : count == 0 ? "none" : "few"
    end
    function find_price(count::Int)
        price = if count == 0
            return -1
        elseif count > 5
            base = count * 3
            base - 1
        else
            count == 4 && return 44
            count > 2 || (count = 2)
            for index in 1:count
                count = count + index
            end
            count
        end
        return price + count
    end
    function get_or_nothing(count::Int)
        return if count > 3
            count
        end
    end
    function run_paths(text::String)
        count = ncodeunits(text)
        parts = String[describe_size(count), string(find_price(count)), string(get_or_nothing(count)), string(count > 2 ? 1.5 : 2.5), string(count > 2 ? nothing : "a")]
        value = begin
            half = div(count, 2)
            half * 2
        end
        push!(parts, string(value, half, (first = count + 1; first * 2), first))
        empty = begin end
        loop = begin
            for index in 1:3
                count = count + index
            end
        end
        push!(parts, string(empty, loop, count))
        found = 0
        for index in 1:20
            step = index == 3 ? continue : index > count ? break : index
            found = found + step
        end
        push!(parts, string(found))
        while true
            found = found > 40 ? break : found + 7
        end
        push!(parts, string(found))
        guard = begin count > 6 || count == 5 end
        last = begin count > 6 && note!(parts, "noted") == "" end
        push!(parts, string(guard, last))
        named = begin
            twice(x) = x * 2
        end
        push!(parts, string(named(4), twice(5)))
        return join_texts(parts, "; ")
    end

    # A path knows what its test says.
    function add_one(value)::Any
        return value isa Int ? value + 1 : value isa String ? value * "+1" : 0
    end
    function measure(value::Union{Nothing, String})
        size = value === nothing ? 0 : ncodeunits(value)
        other = value !== nothing && (value = nothing; true)
        return (size, other, value)
    end
    function measure_all(value::T) where {T}
        return T === Int ? value * 2 : value isa Label ? ncodeunits(value.text) : string(T, value)
    end
    function run_types(text::String)
        parts = String[string(add_one(ncodeunits(text)), add_one(text), add_one(2.5)), string(measure(nothing), measure(text))]
        push!(parts, string(measure_all(3), measure_all(Label(text)), measure_all(text), measure_all(2.5), measure_all(nothing)))
        opened = text == "" ? open_value(1) : open_value(text)
        push!(parts, string(opened isa String ? ncodeunits(opened) : opened + 1))
        wide::Union{Nothing, Float64} = ncodeunits(text) > 2 ? nothing : 1
        push!(parts, string(wide))
        small::Int8 = text == "" ? 1 : 2
        push!(parts, string(typeof(small), small, typeof((small = 5;)), small))
        values = Any[text == "" ? 1 : 2, (count_up!(Counter(1, nothing, nothing)); 'a'), (text = text * "."; text)]
        push!(parts, string(values, text))
        return join_texts(parts, "; ")
    end

    # An assignment gives the value behind its `=`, and not the one that the place has then.
    function run_assignments(text::String)
        reader = Reader(String["ab", text, "c"], Int[1])
        parts = String[]
        while (line = read_line!(reader)) !== nothing
            push!(parts, string(ncodeunits(line), line))
        end
        push!(parts, string(line))
        x = y = z = ncodeunits(text)
        push!(parts, string(x, y, z))
        counter = Counter(0, nothing, nothing)
        first = counter.name = text
        push!(parts, string(first, counter.name))
        items = Float64[1.0, 2.0]
        whole = items[1] = 3
        push!(parts, string(whole, items))
        whole += (items[2] = 4)
        push!(parts, string(whole, items))
        a = (b, c) = (x + 1, text)
        push!(parts, string(a, b, c))
        place = 7
        items[(place = 2;)] = place + 1.0
        push!(parts, string(items, place))
        same = (counter.value = Label(text)) === counter.value
        push!(parts, string(same, (count_up!(counter); counter.count), counter.count))
        index = 0
        while (index += 1) < 4
            index == 2 && continue
            push!(parts, string(index))
        end
        push!(parts, string(index, (index = 10) + index, index + (index = 20)))
        f(value) = (last = value; last + index)
        push!(parts, string(f(1), (index = 5;), f(1)))
        return join_texts(parts, "; ")
    end

    # The values run from left to right, also when a block stands between them.
    function join_notes(notes::Vector{String}, a, b, c)
        return string(a, b, c, notes)
    end
    function run_order(text::String)
        notes = String[]
        parts = String[join_notes(notes, note!(notes, "a"), (note!(notes, "b"); note!(notes, "c")), note!(notes, "d"))]
        count = 1
        push!(parts, string(count, begin count = 2; count end, count, (count = 3;), count))
        push!(parts, string([count, (count = 4;), count], (count, (count = 5; count), count), count + (count = 6) + count))
        numbers = Int[7, 8, 9]
        numbers[(note!(notes, "index"); 2)] = begin note!(notes, "value"); 80 end
        push!(parts, string(numbers, notes))
        counter = Counter(1, "a", nothing)
        other = Counter(2, "b", nothing)
        counter.count = (counter = other; 5)
        push!(parts, string(counter.count, other.count))
        text = text * (text = "x"; text) * text
        push!(parts, text)
        push!(parts, string(count > 100 || (note!(notes, "right"); count == 6), count > 100 && (note!(notes, "never"); true), notes[end]))
        return join_texts(parts, "; ")
    end

    # A `try` as a value, with the values that run before and behind it.
    function parse_number(text::String)
        return try parse(Int, text) catch; -1 end
    end
    function run_try(text::String)
        notes = String[]
        parts = String[string(parse_number(text), parse_number("12"))]
        size = ncodeunits(text) * 1.5
        list = Int[1, 2]
        push!(parts, string(size + 1, list, note!(notes, "before"), try
            note!(notes, "in")
            string(list[ncodeunits(text)])
        catch exception
            note!(notes, "catch")
            string(exception isa BoundsError)
        finally
            note!(notes, "finally")
        end, note!(notes, "behind"), size, notes))
        for index in 1:4
            value = try
                index == 1 && continue
                index == 4 ? break : list[index]
            catch
                index == 3 ? 30 : 0
            finally
                push!(notes, string(index))
            end
            push!(parts, string(value))
        end
        push!(parts, string(notes))
        changed = 1
        value = try
            changed = 2
            error("no")
        catch
            changed = changed + 10
            changed
        end
        push!(parts, string(value, changed))
        push!(parts, read_error(() -> begin
            x = try
                list[7]
            finally
                push!(notes, "last")
            end
            return x
        end))
        push!(parts, read_error(() -> list[5] > 1 ? 1 : 2))
        push!(parts, read_error(() -> open_value(1) ? 1 : 2))
        push!(parts, read_error(() -> begin
            small::Int8 = text == "" ? 1000 : 1
            return small
        end))
        push!(parts, string(notes))
        return join_texts(parts, "; ")
    end
    function leave_try(count::Int)
        value = 1 + try
            count > 2 ? (return "left") : count
        catch
            0
        end
        return string(value)
    end

    # A closure keeps the variables of its path.
    function change_items(change::F, items::Vector{Int})::Vector{Int} where {F}
        return [change(item) for item in items]
    end
    function visit_items(visit::F, items::Vector{Int})::Int where {F}
        for item in items
            visit(item)
        end
        return length(items)
    end
    function run_closures(text::String)
        count = ncodeunits(text)
        add = count > 2 ? x -> x + count : x -> x - count
        parts = String[string(add(10))]
        pick = if count > 2
            step = count * 2
            () -> (step = step + 1; step)
        else
            step = 100
            () -> step
        end
        push!(parts, string(pick(), pick(), step))
        actions = Any[]
        for index in 1:3
            push!(actions, begin
                own = index * 10
                () -> (own += 1; own)
            end)
        end
        push!(parts, string(actions[1](), actions[1](), actions[2](), actions[3]()))
        push!(parts, string(change_items(x -> x > 1 ? x * 2 : (y = x + 5; y), Int[1, 2, 3]), Int[(y = x + 1; y * 2) for x in 1:4 if (x == 2 ? false : true)], [x > 2 ? "a" : "b" for x in 1:3]))
        total = 0
        visit_items(x -> (total += x), Int[1, 2, 3])
        push!(parts, string(total, leave_try(1), leave_try(3)))
        return join_texts(parts, "; ")
    end

    # The new variables of a `let` and of a `local` hide the older ones with their names.
    function find_in_let(items::Vector{Int}, wanted::Int)
        for index in 1:length(items)
            let item = items[index], twice = item * 2
                item == 0 && continue
                item < 0 && break
                if twice == wanted
                    return string("found ", index)
                end
            end
        end
        return let count = length(items)
            count > 3 ? "none of many" : (count = count + 1; string("none of ", count))
        end
    end
    # Directly behind a `=` or a `->`, a `let` is the block of the function, and a `begin` with a mark is too.
    find_area(width::Int, height::Int) = let size = width * height, width = size + 1
        size > 40 && return width
        return size
    end
    add_note!(notes::Vector{String}, note::String) = let text = string(note, "!")
        push!(notes, text)
    end
    add_ends(items::Vector{Int}) = @inbounds begin
        first_item = items[1]
        return first_item + items[end]
    end
    # A block that is a part of an expression keeps its last value.
    is_wide(width::Int) = width > 0 && (let half = div(width, 2); half > 1 end)
    get_half(width::Int) = return let half = div(width, 2); half end
    function run_let(text::String)
        count = ncodeunits(text)
        parts = String[]
        size = let count = count + 1, count = count * 2, half::Float64 = count
            count = count + 1
            string(count, half / 2)
        end
        push!(parts, string(size, count))
        let count
            count = "inner"
            push!(parts, count)
        end
        let size = 1.5, (first, other) = (count, text), _other = 3
            other = string(other, first, size)
            count = count + 1
            push!(parts, other)
        end
        let late = count
            behind = late + 1
            count = behind
        end
        behind = 7
        push!(parts, string(count, behind, size))
        let power(base, level)::Int = level == 0 ? 1 : base * power(base, level - 1), limit = power(2, 5)
            push!(parts, string(power(3, 2), limit))
        end
        actions = Any[]
        for index in 1:3
            let index = index
                push!(actions, () -> (index += 1; index))
            end
            let
                index = index * 10
                push!(actions, () -> index)
            end
        end
        push!(parts, string(actions[1](), actions[1](), actions[3](), actions[2](), actions[6]()))
        step = 0
        while step < 10
            let old = step
                step = old + 3
                old == 3 && break
            end
        end
        nothing_here = let
        end
        push!(parts, string(step, nothing_here === nothing, let; end === nothing, let deep = 1
            let deep = deep + 1, more = deep
                deep + more
            end + deep
        end))
        push!(parts, string(try
            let list = Int[1]
                string(list[count])
            end
        catch exception
            let exception = nameof(typeof(exception))
                string(exception)
            end
        end))
        push!(parts, string([let twice = index * 2; twice + 1 end for index in 1:3 if let odd = index % 2; odd == 1 end]))
        push!(parts, string(find_in_let(Int[1, 0, 4], 8), find_in_let(Int[1, -1, 4], 8), find_in_let(Int[1, 2, 3, count], 60)))
        widen = value -> let value = value + count, count = 3
            return value * count
        end
        subtract = item -> @inbounds let list = Int[item, 7]
            return list[2] - list[1]
        end
        choose = value -> value > 5 ? (let half = div(value, 2); half end) : -value
        total = 0
        visit_items(item -> let twice = item * 2
            total = total + twice
        end, Int[1, 2, count])
        add_note!(parts, string(find_area(count, 3), find_area(count, 40), widen(2), choose(count), choose(9), is_wide(count), get_half(count), total, add_ends(Int[count, 5]), change_items(subtract, Int[1, 2])))
        return join_texts(parts, "; ")
    end
    function run_local(text::String)
        count = ncodeunits(text)
        parts = String[]
        local late::Float64
        for index in 1:3
            local count = index * 2
            local half::Float64 = count
            count = count + 1
            push!(parts, string(count, half / 2))
        end
        late = count
        push!(parts, string(late, count))
        if count > 1
            local size, other = count, text
        else
            size, other = 0, "short"
        end
        push!(parts, string(size, other))
        local twice(value) = value * 2
        add = let count = 5
            value -> begin
                local sum = value + count
                count = count + 1
                return sum + twice(count)
            end
        end
        push!(parts, string(add(1), add(1), count))
        try
            local count = 1
            push!(parts, string(count))
            local missing_one = parts[100]
        catch
            local count = "caught"
            push!(parts, count)
        end
        steps = 0
        while (local next = steps + 1; next < 4)
            local steps_of_loop = next
            steps = steps_of_loop
        end
        push!(parts, string(steps, next, (local last_one = 3; last_one * 2), begin
            local name, value = "a", 2.5
            string(name, value)
        end))
        change() = (local count = 100; count = count + 1; count)
        push!(parts, string(change(), count))
        # The value of a `local` has an inner variable with its name.
        local grown = change_items(grown -> grown + 1, Int[1, 2])
        local total = (let total = count; total * 2 end)
        read = () -> string(grown, total)
        push!(parts, read())
        for index in 1:2
            local number = [number + index for number in 1:3][index]
            add_number = value -> value + number
            push!(parts, string(add_number(10)))
        end
        return join_texts(parts, "; ")
    end

    # A `local` hides a constant or a function with its name up to the end of its scope, also when the variable gets a second value.
    const own_limit = 7
    function own_size(count::Int)
        return count + 40
    end
    function run_hidden(text::String)
        count = ncodeunits(text)
        parts = String[string(own_limit)]
        for index in 1:3
            local own_limit = index * count
            if own_limit > 5
                own_limit = 5
            end
            own_limit += 1
            let own_limit = own_limit
                own_limit += 10
                push!(parts, string(own_limit))
            end
            for step in 1:index
                own_limit -= step
            end
            push!(parts, string(own_limit))
        end
        while count < 9
            local own_size
            own_size = count + own_limit
            own_size += 1
            count = own_size
        end
        try
            local own_limit = count
            own_limit += 1
            push!(parts, string(own_limit))
            push!(parts, parts[100])
        catch
            local own_size = own_limit
            own_size += 1
            push!(parts, string(own_size))
        finally
            local (own_limit, own_size) = (count, 2)
            own_limit += own_size
            push!(parts, string(own_limit))
        end
        for index in 1:2
            local own_size = index
            change = () -> (own_size += own_limit; own_size)
            push!(parts, string(change(), own_size))
        end
        add = value -> own_size(value) + own_limit
        push!(parts, string(add(count), own_limit, own_size(1)))
        return join_texts(parts, "; ")
    end
    # A variable that only a loop or a part of a `try` has hides a constant or a function with its name there. Before the block and behind it, the name means the constant or the function.
    struct own_pair
        first::Int
        second::Int
    end
    function run_outside(text::String)
        count = ncodeunits(text)
        parts = String[string(own_limit, own_size(1))]
        for own_limit in own_limit:own_limit + count
            push!(parts, string(own_limit))
        end
        for (own_limit, own_size) in [(count, 1), (own_limit, own_size(2))]
            push!(parts, string(own_limit, own_size))
        end
        while count > own_limit
            own_limit = 3
            own_limit += 1
            count -= own_limit
        end
        push!(parts, string(count, own_limit, own_size(count)))
        for index in 1:2
            for own_size in 1:index
                own_limit = own_size + index
                push!(parts, string(own_limit))
            end
            own_pair = index
            read = () -> own_pair + own_limit
            push!(parts, string(own_size(index), read()))
        end
        try
            own_size = own_limit
            push!(parts, parts[own_size * 1000])
        catch own_limit
            own_pair = own_limit isa BoundsError
            push!(parts, string(own_pair))
        finally
            own_size = count
            push!(parts, string(own_size, own_limit))
        end
        for index in 1:2
            own_size(value) = value * index
            push!(parts, string(own_size(5)))
        end
        add = () -> begin
            for own_limit in 1:2
                count += own_limit
            end
            return count + own_limit
        end
        push!(parts, string(add(), own_pair(own_limit, own_size(3)).second))
        return join_texts(parts, "; ")
    end

    # The search for free memory runs while the values of a call wait for a block.
    function make_row(count::Int)
        row = String[]
        for index in 1:count
            push!(row, string("row ", index))
        end
        return row
    end
    function run_memory(text::String)
        kept = 0
        for round in 1:300
            line = string(Label(string("a", round)).text, begin
                rows = make_row(40)
                rows[round % 40 + 1]
            end, (label = Label(string("b", round));).text, label.text, round % 2 == 0 ? make_row(20)[3] : try make_row(20)[30] catch; string("none ", round) end)
            kept = kept + ncodeunits(line)
        end
        return string(kept)
    end
    const LIMIT = begin
        base = 6
        base * 7
    end
    const SMALL_LIMIT = let base = LIMIT, half = div(base, 2)
        half - 1
    end
    const WORD = LIMIT > 40 ? "large" : "small"
    function add_default(count::Int, other::Int = count > 2 ? 10 : 20; name::String = other == 10 ? "ten" : "other")
        return string(count, other, name)
    end
    function run_definitions(text::String)
        count = ncodeunits(text)
        return string(LIMIT, SMALL_LIMIT, WORD, add_default(count), add_default(count, 3), add_default(count; name = count == 0 ? "zero" : "more"))
    end
    """

# A variable of a scope around a `try` gets its value in each part of the `try`, with a `local` and without one.
const TRY_PROGRAM = """
    struct Label
        text::String
    end
    function find_label(texts::Vector{String}, flag::Bool)
        if flag
            label = Label("first")
        end
        try
            label = Label(texts[2])
        catch
            label = Label("none")
        end
        return label.text
    end
    function find_or_leave(numbers::Vector{Int})::Int
        local size::Int
        try
            size = numbers[3]
        catch
            return -1
        end
        return size
    end
    function find_with_finally(numbers::Vector{Int}, notes::Vector{String})
        local size, note
        try
            size = numbers[2]
        catch exception
            size = exception isa BoundsError ? 0 : 1
        finally
            note = string("note ", length(numbers))
            push!(notes, note)
        end
        return string(size, note)
    end
    function find_without_catch(numbers::Vector{Int}, notes::Vector{String})
        local size
        try
            size = numbers[1]
        finally
            push!(notes, "end")
        end
        return size
    end
    function add_rows(rows::Vector{Vector{Int}})
        total = 0
        for row in rows
            local size
            try
                size = row[2]
            catch
                length(row) == 0 && continue
                size = 100
            end
            total += size
        end
        return total
    end
    function find_in_try(numbers::Vector{Int})
        local size
        try
            try
                size = numbers[4]
            catch
                size = numbers[2]
            end
        catch
            size = 5
        end
        return size
    end
    function find_before_assignment(numbers::Vector{Int})
        try
            size = numbers[1]
        catch
            size = 0
        end
        found = size
        size = 3
        return found + size
    end
    function change_again(numbers::Vector{Int})
        local size
        try
            size = 1
            size = numbers[1]
        catch
            size = 10
        end
        call = () -> size + 1
        size += 1
        return call()
    end
    function find_open(numbers::Vector{Any}, place::Int)
        local value::Any
        try
            value = numbers[place]
        catch
            value = "no value"
        end
        return string(value)
    end
    function run_try_values(text::String)
        numbers = [ncodeunits(text) + index for index in 1:ncodeunits(text)]
        notes = String[]
        texts = [string(number) for number in numbers]
        results = Any[find_label(texts, true), find_label(texts, false), find_or_leave(numbers), find_with_finally(numbers, notes), add_rows([numbers, Int[], [1], [2, 3]]), find_in_try(numbers),
                      find_before_assignment(numbers), change_again(numbers), find_open(Any[1, text, 2.5], ncodeunits(text))]
        first_number = try
            find_without_catch(numbers, notes)
        catch exception
            -1
        end
        return string(results, first_number, notes)
    end
    """

# A `catch` gives its exception to a variable that has a value already, in each place where the compiler must forget the type that the variable had before.
const CAUGHT_PROGRAM = """
    function measure(value::Int)
        return value
    end
    function measure(value::String)
        return ncodeunits(value)
    end
    function measure(value::ErrorException)
        return ncodeunits(value.msg)
    end
    function measure(value::Nothing)
        return 77
    end
    function call_one(call::Function, value::Int)
        return call(value)::Int
    end
    function join_two(first::Int, second::Int)
        return first * 100 + second
    end
    function join_open(first, second)
        return measure(first) * 100 + second
    end
    function open_number(value::Int)
        return Any[value, nothing][1]
    end
    function read_after_while(count::Int)
        b = 5
        place = 0
        while place < 2
            place = place + 1
            try
                count == 0 && error("a long text")
            catch b
            end
        end
        return measure(b)
    end
    function read_in_next_pass(count::Int)
        b = 5
        result = 0
        for index in 1:2
            result = result * 100 + measure(b)
            try
                count == 0 && error("a long text")
            catch b
            end
        end
        return result
    end
    function read_after_if_in_loop(count::Int)
        b = 5
        for index in 1:2
            if index == 2
                try
                    count == 0 && error("a long text")
                catch b
                end
            end
        end
        return measure(b)
    end
    function read_after_if(count::Int)
        b = 5
        if count < 2
            try
                count == 0 && error("a long text")
            catch b
            end
        end
        return measure(b)
    end
    function read_after_catch(count::Int)
        b = 5
        try
            error("one")
        catch
            try
                count == 0 && error("a long text")
            catch b
            end
        end
        return measure(b)
    end
    function read_after_finally(count::Int)
        b = 5
        try
            count = count + 0
        finally
            try
                count == 0 && error("a long text")
            catch b
            end
        end
        return measure(b)
    end
    function read_after_let_in_loop(count::Int)
        b = 5
        for index in 1:2
            let c = index
                try
                    count == 0 && error("a long text")
                catch b
                end
            end
        end
        return measure(b)
    end
    function change_argument(b::Int)
        for index in 1:2
            try
                b === 0 && error("a long text")
            catch b
            end
        end
        return measure(b)
    end
    function change_in_function(count::Int)
        b = 5
        call_one(1) do x
            try
                count == 0 && error("a long text")
            catch b
            end
            return x
        end
        return measure(b)
    end
    function change_in_loop_in_function(count::Int)
        b = 5
        for index in 1:2
            call_one(1) do x
                for other in 1:2
                    try
                        count == 0 && error("a long text")
                    catch b
                    end
                end
                return x
            end
        end
        return measure(b)
    end
    function assign_in_try_in_loop(count::Int)
        b::Any = 5
        for index in 1:2
            try
                b = 6
                count == 0 && error("a long text")
                b = 7
            catch
                b = "text"
            end
        end
        return measure(b)
    end
    function assign_pair_in_loop(count::Int)
        b::Any = 5
        for index in 1:2
            try
                count == 0 && error("a long text")
            catch
                a, b = (1, "text")
                count = a - 1
            end
        end
        return measure(b)
    end
    function assign_pair_in_try(count::Int)
        b::Any = 5
        try
            try
                a, b = (count, "text")
                a == 0 && error("one")
                b = 7
            catch
            end
        catch
        end
        return measure(b)
    end
    function assign_in_finally_in_loop(count::Int)
        b::Any = 5
        for index in 1:2
            try
                count = count + 0
            finally
                if count == 0
                    b = "text"
                end
            end
        end
        return measure(b)
    end
    function assign_in_finally_in_try(count::Int)
        b::Any = 5
        try
            try
                count == 0 && error("a long text")
            finally
                b = "text"
            end
        catch
        end
        return measure(b)
    end
    function assign_in_function(count::Int)
        b::Any = 5
        call_one(1) do x
            b = "text"
            return x
        end
        return measure(b)
    end
    function assign_pair_in_function(count::Int)
        b::Any = 5
        for index in 1:2
            call_one(1) do x
                a, b = (x, "text")
                return a
            end
        end
        return measure(b)
    end
    function assign_in_list(count::Int)
        b::Any = 5
        c = [(b = "text"; x) for x in 1:2]
        return measure(b) + length(c)
    end
    function assign_in_let(count::Int)
        b::Any = 5
        for index in 1:2
            let a = index
                b = "text"
            end
        end
        return measure(b)
    end
    function read_after_test(count::Int)
        b::Any = open_number(5)
        if b isa Int
            for index in 1:2
                try
                    count == 0 && error("a long text")
                catch b
                end
            end
            return measure(b)
        end
        return 0
    end
    function read_after_test_with_try(count::Int)
        b::Any = open_number(5)
        if b isa Int && (try
                count == 0 && error("a long text")
                true
            catch b
                true
            end)
            return measure(b)
        end
        return 0
    end
    function read_in_argument(count::Int)
        b = 5
        return join_two(measure(b), try
                count == 0 && error("a long text")
                1
            catch b
                measure(b)
            end)
    end
    function read_as_argument(count::Int)
        b = 5
        return join_open(b, try
                count == 0 && error("a long text")
                1
            catch b
                measure(b)
            end)
    end
    function read_in_tuple(count::Int)
        b = 5
        c = (b, try
                count == 0 && error("a long text")
                1
            catch b
                2
            end, b)
        return measure(c[1]) * 10000 + c[2] * 100 + measure(c[3])
    end
    function add_try_to_value(count::Int)
        b = 5
        return b + (try
                count == 0 && error("a long text")
                1
            catch b
                measure(b)
            end)
    end
    function read_variable_of_loop(count::Int)
        b = 5
        for b in 1:2
            try
                count == 0 && error("a long text")
            catch b
            end
            count == 5 && return measure(b)
        end
        return measure(b)
    end
    function read_nothing_or_number(count::Int)
        b = nothing
        for index in 1:2
            try
                count == 0 && error("a long text")
            catch b
            end
        end
        return measure(b)
    end
    function run_caught_names(text::String)
        count = ncodeunits(text)
        return string([read_after_while(count), read_in_next_pass(count), read_after_if_in_loop(count), read_after_if(count), read_after_catch(count),
                     read_after_finally(count), read_after_let_in_loop(count), change_argument(count), change_in_function(count), change_in_loop_in_function(count),
                     assign_in_try_in_loop(count), assign_pair_in_loop(count), assign_pair_in_try(count), assign_in_finally_in_loop(count), assign_in_finally_in_try(count),
                     assign_in_function(count), assign_pair_in_function(count), assign_in_list(count), assign_in_let(count), read_after_test(count),
                     read_after_test_with_try(count), read_in_argument(count), read_as_argument(count), read_in_tuple(count), add_try_to_value(count),
                     read_variable_of_loop(count), read_nothing_or_number(count)])
    end
    """

const BLOCK_TEXTS = ["", "a", "12", "1234", "hello world"]

@testset "a block, an `if`, a `try` and an assignment give the values of stock Julia" begin
    calls = [name => text for name in ("run_paths", "run_types", "run_assignments", "run_order", "run_try", "run_closures", "run_let", "run_local", "run_hidden", "run_outside", "run_definitions") for text in BLOCK_TEXTS]
    push!(calls, "run_memory" => "")
    for is_direct in (false, true)
        program = compile_program(string(CALL_LIBRARY, "\n", TEXT_FUNCTIONS, BLOCK_PROGRAM); is_direct, starts = RUN_FUNCTIONS)
        differences = find_differences(program, TEXT_FUNCTIONS * BLOCK_PROGRAM, calls)
        @test map(difference -> (difference[1], difference[2][2], difference[3].text), differences) == []
    end
end

@testset "a variable that gets its value in each part of a `try` has it behind the `try`, as in stock Julia" begin
    for is_direct in (false, true)
        program = compile_program(string(CALL_LIBRARY, "\n", TEXT_FUNCTIONS, TRY_PROGRAM); is_direct, starts = RUN_FUNCTIONS)
        differences = find_differences(program, TEXT_FUNCTIONS * TRY_PROGRAM, ["run_try_values" => text for text in BLOCK_TEXTS])
        @test map(difference -> (difference[1], difference[2][2], difference[3].text), differences) == []
    end
end

@testset "a variable that gets the exception of a `catch` loses its older type, as in stock Julia" begin
    for is_direct in (false, true)
        program = compile_program(string(CALL_LIBRARY, "\n", TEXT_FUNCTIONS, CAUGHT_PROGRAM); is_direct, starts = RUN_FUNCTIONS)
        differences = find_differences(program, TEXT_FUNCTIONS * CAUGHT_PROGRAM, ["run_caught_names" => text for text in ("", "a")])
        @test map(difference -> (difference[1], difference[2][2], difference[3].text), differences) == []
    end
end

# A `try` whose `catch` has the name of the variable `failure`, for the programs of `PLACES_OF_CATCH`.
const CAUGHT_TRY = "try\n stop_with(\"a\")\ncatch failure\nend"

# The places of a `try` whose `catch` has the name of the variable `failure`. `READ` reads the variable, and `HAS_FIRST` says whether it has its first value.
const PLACES_OF_CATCH = [
    "no block" => CAUGHT_TRY,
    "an `if`" => "if round > 0\n$CAUGHT_TRY\nend",
    "a `let`" => "let size = round\n$CAUGHT_TRY\nend",
    "a second `try` after it" => "$CAUGHT_TRY\n$CAUGHT_TRY",
    "a `try` that ends" => "try\n$CAUGHT_TRY\ncatch\nend",
    "a `try` that stops" => "try\n$CAUGHT_TRY\nstop_with(\"b\")\ncatch\nend",
    "a `try`, and its `catch` reads the variable" => "try\n$CAUGHT_TRY\nstop_with(\"b\")\ncatch\ntext = READ\nend",
    "a `try`, and its `finally` reads the variable" => "try\n$CAUGHT_TRY\nfinally\ntext = READ\nend",
    "the `catch` of a `try`" => "try\nstop_with(\"b\")\ncatch\n$CAUGHT_TRY\nend",
    "a `for`" => "for index in 1:2\n$CAUGHT_TRY\nend",
    "a `for` with a `break`" => "for index in 1:2\n$CAUGHT_TRY\nbreak\nend",
    "a `for` that reads the variable first" => "for index in 1:3\ntext = string(text, READ, \";\")\n$CAUGHT_TRY\nend",
    "a `for` in a `for`" => "for index in 1:2\ntext = string(text, READ, \";\")\nfor part in 1:2\n$CAUGHT_TRY\nend\nend",
    "a `while`" => "index = 0\nwhile index < 2\nindex = index + 1\n$CAUGHT_TRY\nend",
    "a `while` that tests the variable" => "index = 0\nwhile HAS_FIRST && index < 9\nindex = index + 1\n$CAUGHT_TRY\nend\ntext = string(index)",
    "the right side of `&&`" => "if HAS_FIRST && begin\n$CAUGHT_TRY\ntrue\nend\ntext = READ\nend",
    "the right side of `||`" => "if !(HAS_FIRST) || begin\n$CAUGHT_TRY\nfalse\nend\ntext = \"no\"\nelse\ntext = READ\nend",
    "a value with `&&`" => "is_same = HAS_FIRST && begin\n$CAUGHT_TRY\ntrue\nend\ntext = string(is_same)"]

# The type of the first value, the value, and the text that a read gives for a value of this type.
const VALUES_BEFORE_CATCH = [("Nothing", "nothing", "\"nothing\""), ("Int", "4", "string(failure + 5)"), ("String", "\"abc\"", "string(ncodeunits(failure))"), ("Vector{Int}", "[1, 2]", "string(length(failure))")]

@testset "a variable whose name a `catch` has holds the exception behind each block around the `try`, as in stock Julia" begin
    cases = [(place, block, type, value, read, written) for (place, block) in PLACES_OF_CATCH for (type, value, read) in VALUES_BEFORE_CATCH for written in ("", "::Any")]
    functions = map(enumerate(cases)) do (number, (_, block, type, value, read, written))
        fill(text) = replace(text, "READ" => "(failure isa $type ? $read : \"exception\")", "HAS_FIRST" => "failure isa $type")
        "function run_$number(text::String)::String\nround = 1\nfailure$written = $value\n$(fill(block))\nreturn string(text, \" \", $(fill("READ")))\nend\n"
    end
    program = string("function stop_with(text::String)\nerror(text)\nend\n", join(functions))
    differences = find_differences(compile_program(string(CALL_LIBRARY, "\n", program); starts = RUN_FUNCTIONS), program, ["run_$number" => "" for number in eachindex(cases)])
    @test [(cases[parse(Int, chopprefix(call, "run_"))], expected, result.text) for ((call, _), expected, result) in differences] == []
end
