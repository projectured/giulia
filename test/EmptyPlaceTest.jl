# A place of an array without an item: `_unsetindex!` takes the item out of a place, `resize!` makes an array longer with such places, and a shorter array keeps no item that it gave up.
# Each call is compared with stock Julia. `ArrayLibraryTest.jl` has the other functions of the library for arrays.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

"A program that takes items out of places and makes arrays longer and shorter. A place without an item has the word `none`, and its read gives the name of the exception."
const EMPTY_PLACE_PROGRAM = """
    struct Named
        name::String
        number::Int
    end
    mutable struct Held
        value::Any
    end
    function describe_place(items::Vector{T}, place::Int)::String where {T}
        try
            item = items[place]
            return isassigned(items, place) ? "item" : "wrong"
        catch exception
            return exception isa UndefRefError && !isassigned(items, place) ? "none" : "wrong"
        end
    end
    function describe_places(items::Vector{T})::String where {T}
        return join_texts([describe_place(items, place) for place in 1:length(items)], " ")
    end
    function change_places(items::Vector{T}, item::T)::String where {T}
        same = _unsetindex!(items, 2) === items
        parts = String[string(same), describe_places(items)]
        same = resize!(items, length(items) + 3) === items
        push!(parts, string(same))
        push!(parts, describe_places(items))
        items[2] = item
        push!(items, item)
        push!(parts, describe_places(items))
        push!(parts, string(items[2] === item, items[length(items)] === item))
        push!(parts, describe_places(copy(items)))
        # Places without an item at the end go too, and the places that come again have none.
        resize!(items, 4)
        push!(parts, describe_places(items))
        resize!(items, 9)
        push!(parts, describe_places(items))
        empty!(items)
        resize!(items, 2)
        push!(parts, describe_places(items))
        empty!(items)
        push!(items, item)
        push!(parts, string(length(items), items[1] === item))
        return join_texts(parts, ", ")
    end
    function run_known_types(text::String)
        held = Held(text)
        return join_texts([change_places([text, "b", "c"], text), change_places([Named(text, 1), Named("b", 2), Named("c", 3)], Named(text, 4)), change_places([Held(1), Held(2), held], held),
                           change_places(Any[1, text, held], text), change_places([Int[1], Int[], Int[2, 3]], [4]), change_places([:a, :b, :c], Symbol(text)),
                           change_places([(text, 1), ("b", 2), ("c", 3)], (text, 4)), change_places(Union{Nothing,String}[nothing, text, "c"], text), change_places(Type[Int, String, Held], Named)], "\\n")
    end
    # Julia gives the new place of a number any bits, and that of a union with `nothing` or `missing` this value.
    function run_types_without_address(text::String)
        count = ncodeunits(text)
        return join_texts([change_places([1, 2, 3], count), change_places([1.5, 2.5, 3.5], 4.5), change_places([true, false, true], true), change_places(['a', 'b', 'c'], 'd'), change_places([(1, 2), (3, 4), (5, 6)], (7, count)),
                           change_places(Union{Nothing,Int}[1, nothing, 3], count), change_places(Union{Missing,Float64}[1.5, 2.5, Missing()], 3.5)], "\\n")
    end
    # Only the run knows the type of the items.
    function run_open_types(text::String)
        held = Held(text)
        lists = Any[String[text, "b", "c"], [Named(text, 1), Named("b", 2), Named("c", 3)], [Held(1), Held(2), held], [1, 2, 3], Union{Nothing,Int}[1, 2, 3], Any[1, 2, 3]]
        items = Any[text, Named(text, 4), held, 4, 5, text]
        return join_texts([change_places(lists[place], items[place])::String for place in 1:length(lists)], "\\n")
    end
    function run_kept_bits(text::String)
        numbers = [7, 8, ncodeunits(text)]
        _unsetindex!(numbers, 3)
        maybe = Union{Nothing,Int}[7, 8, ncodeunits(text)]
        _unsetindex!(maybe, 3)
        return string(numbers[3], " ", maybe[3])
    end
    function describe_fault(action)::String
        try
            action()
            return "nothing"
        catch exception
            return sprint(showerror, exception)
        end
    end
    function run_wrong_places(text::String)
        items = [text, "b"]
        faults = [describe_fault(() -> _unsetindex!(items, place)) for place in (0, 3, -1, 2)]
        append!(faults, [describe_fault(() -> _unsetindex!([1, 2], 3)), describe_fault(() -> resize!(items, -1)), describe_fault(() -> items[2])])
        return join_texts(faults, ", ")
    end
    function run_sizes(text::String)
        return string(sizeof(ncodeunits(text)), sizeof(0x01), sizeof(Int8(1)), sizeof(Int16(1)), sizeof(0x0001), sizeof(Int32(1)), sizeof(0x00000001), sizeof(UInt64(1)), sizeof(1.5), sizeof(1.5f0), sizeof('a'), sizeof(true),
                      sizeof(Any[Int32(2)][1]), sizeof(text))
    end
    function run_no_items(text::String)
        items = Vector{String}(undef, 5)
        parts = [describe_places(items), describe_places(resize!(items, 2))]
        push!(parts, string(length(empty!(items)), length(empty!(Vector{Held}(undef, 3)))))
        push!(parts, describe_places(resize!(String[], ncodeunits(text))))
        return join_texts(parts, ", ")
    end
    # A collection comes between the steps, so each place must hold an item or nothing at each time.
    function run_collected(text::String)
        items = String[]
        helds = Held[]
        for step in 1:30
            count = length(items)
            resize!(items, count + 7)
            resize!(helds, count + 7)
            GC.gc()
            for place in count+1:2:count+7
                items[place] = string(text, " ", step, " ", place)
                helds[place] = Held(items[place])
            end
            _unsetindex!(items, count + 1)
            _unsetindex!(helds, count + 3)
            GC.gc()
            if step % 5 == 0
                resize!(items, length(items) - 4)
                resize!(helds, length(helds) - 4)
            end
        end
        total = 0
        for place in 1:length(items)
            if isassigned(items, place)
                total = total + ncodeunits(items[place])
            end
            if isassigned(helds, place)
                total = total + ncodeunits(helds[place].value::String)
            end
        end
        return string(length(items), " ", length(helds), " ", total, " ", describe_places(items))
    end
    """

@testset "a place without an item, a longer array and a shorter one are as in stock Julia" begin
    names = ["run_known_types", "run_types_without_address", "run_open_types", "run_kept_bits", "run_no_items", "run_wrong_places", "run_sizes", "run_collected"]
    for is_direct in (false, true)
        @test find_differences(compile_program(CONVERT_LIBRARY * EMPTY_PLACE_PROGRAM; is_direct), TEXT_FUNCTIONS * "using Base: _unsetindex!\n" * EMPTY_PLACE_PROGRAM, [name => text for name in names for text in ("abc", "é")]) == []
    end
    # The check of the memory looks at each value after each call.
    for settings in (("GIULIA_CHECK_MEMORY" => "1", "GIULIA_SEARCH_EACH" => "1"), ("GIULIA_CHECK_MEMORY" => "1", "GIULIA_SEARCH_EACH" => "100", "GIULIA_MOVE_ALL" => "1"))
        withenv(settings...) do
            @test find_differences(compile_program(CONVERT_LIBRARY * EMPTY_PLACE_PROGRAM), TEXT_FUNCTIONS * "using Base: _unsetindex!\n" * EMPTY_PLACE_PROGRAM, [name => "abc" for name in names]) == []
        end
    end
end

@testset "an array keeps no item alive that it gave up" begin
    program = compile_program(CONVERT_LIBRARY * EMPTY_PLACE_PROGRAM * """
        @noinline function make_items(weak::Vector{WeakRef}, text::String)
            items = [Held(string(text, place)) for place in 1:9]
            foreach(item -> push!(weak, WeakRef(item)), items)
            return items
        end
        count_alive(weak::Vector{WeakRef}) = count(reference -> reference.value !== nothing, weak)
        function run_free(text::String)
            weak = WeakRef[]
            items = make_items(weak, text)
            GC.gc()
            counts = [count_alive(weak)]
            _unsetindex!(items, 2)
            _unsetindex!(items, 5)
            GC.gc()
            push!(counts, count_alive(weak))
            resize!(items, 6)
            GC.gc()
            push!(counts, count_alive(weak))
            resize!(items, 20)
            empty!(items)
            GC.gc()
            append!(counts, [count_alive(weak), length(items)])
            return join_texts(map(string, counts), " ")
        end
        """)
    @test only(run_calls(program, ["run_free" => "a"])).text == "9 7 4 0 0"
end

@testset "a program can not call the function below `resize!`" begin
    write_call(values) = "function take_out(items::Vector{String})\n    Base._empty_items!(items, $values)\n    return items\nend"
    @test last(only(find_errors(ask_about(write_call("1, 1, 1"))))) |> endswith("only the library can call `Base._empty_items!`, in its methods of `_unsetindex!` and `resize!`")
    @test_throws "`Base._empty_items!` needs 4 values" ask_about(write_call("1, 1"))
end
