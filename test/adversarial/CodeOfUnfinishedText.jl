# A look at the branch `macro-forms`: `parse_code` for a text that a person did not finish. An editor gives such a text to `parse_code` at each key. Each text must give the tree of Julia or a
# `CodeException`. Another exception, such as a `BoundsError`, ends the editor, and a tree where Julia has an error shows code that the person did not write.
#
#   julia --project test/runtests.jl test/adversarial/CodeOfUnfinishedText.jl

load_helpers("LanguageText", "JuliaCode")

Base.include(CompilerInJulia, joinpath(dirname(dirname(@__DIR__)), "parser", "Code.gl"))
parse_unfinished(text) = invokelatest(CompilerInJulia.parse_code, text)

const TYPED_TEXTS = ["""
    macro settings(name, target)
        fields = Any[]
        for part in target.args
            push!(fields, :(\$part = nothing))
        end
        return quote
            struct \$name
                \$(fields...)
            end
            function make_\$name(; size::Int = 3)
                return \$name(size)
            end
        end
    end
    """, """
    @settings EditorSettings begin
        "The count of the steps"
        undo_capacity::Int = 100
        title::String = "a \$(1 + 2) b"
    end
    """, """
    @gestures document begin
        KeyPress('n') => "Replace with null" => value
        KeyPress('"') => "Text" => () -> insert_text(document, "\\"")
    end
    """, """
    function find_item(items::Vector{Item}, name::String; is_exact::Bool = true)::Union{Nothing,Item}
        for (index, item) in enumerate(items)
            if item.name == name || !is_exact && startswith(item.name, "\$(name)_")
                return items[index]
            elseif item isa Group && length(item.items) > 0
                found = find_item(item.items, name; is_exact)
                found === nothing || return found
            end
        end
        return nothing
    end
    """, """
    function read_all(path)
        values = Dict{String,Any}("a" => 1, "b" => [1, 2, 3][end])
        try
            text = read(`cat \$path`, String)
            values["text"] = text[1:end-1]
        catch exception
            exception isa SystemError || rethrow()
        finally
            close(path)
        end
        point = (; x = 1.5f0, y = -2, name = :left)
        map(values) do (key, value)
            println(key, " = ", value, '\\n')
        end
        return point.x <= 3 ? point : nothing
    end
    """, """
    mutable struct Box{T<:Number} <: Shape
        value::T
        next::Union{Nothing,Box{T}}
        function Box{T}(value) where {T<:Number}
            return new{T}(value, nothing)
        end
    end
    """, "const TABLE = Dict(:a => (1, 2), :b => (3, 0x1f)) # the table\n", ":(f(\$a, \$(b...); size = \$c) + list[\$index].name)", "a.b[c + 1].d(e, f...; g, h = 1)", "x -> (x, y::Int) -> x + y"]

"A text and the end that an editor puts behind it for the brackets, the quotes and the blocks that are open."
function close_text(text)
    closed = text
    for (open, close) in ("(" => ")", "[" => "]", "{" => "}")
        closed *= close^max(count(open, text) - count(close, text), 0)
    end
    return closed * (isodd(count("\"", text)) ? "\"" : "")
end

"The texts that a person has on the way to a text: each start of it, each start with its brackets closed, and the text without one character."
function make_unfinished_texts(text)
    places = collect(eachindex(text))
    starts = [text[1:place] for place in places]
    without = [text[1:prevind(text, place)] * text[nextind(text, place):end] for place in places]
    return unique!([starts; close_text.(starts); without])
end

"What Julia gives for a text, or `nothing` for an error."
function read_in_julia(text)
    tree = try
        Meta.parse(text)
    catch exception
        exception isa Meta.ParseError || rethrow()
        return nothing
    end
    return Meta.isexpr(tree, (:incomplete, :error)) || tree === nothing ? nothing : Some(tree)
end

@testset "an unfinished text gives the tree of Julia or a CodeException" begin
    counts = Dict{String,Int}()
    found = Dict{String,Vector{String}}()
    note(kind, text) = (counts[kind] = get(counts, kind, 0) + 1; push!(get!(found, kind, String[]), text))
    for text in TYPED_TEXTS, unfinished in make_unfinished_texts(text)
        expected = read_in_julia(unfinished)
        code = try
            Some(make_expression(parse_unfinished(unfinished)))
        catch exception
            name = string(nameof(typeof(exception)))
            if name == "CodeException"
                lines = count("\n", unfinished) + 1
                1 <= exception.line <= lines || note("the line $(exception.line) of $lines: $(exception.message)", unfinished)
                isempty(exception.message) && note("no message", unfinished)
            else
                note("the exception $name: $(first(sprint(showerror, exception), 200))", unfinished)
            end
            nothing
        end
        if code === nothing
            note(expected === nothing ? "both refuse" : "only Julia reads", unfinished)
        elseif expected === nothing
            note("only Giulia reads", unfinished)
        else
            note(is_same_code(something(code), change_code(something(expected))) ? "same" : "different", unfinished)
        end
    end
    println(sort!(collect(counts); by = last, rev = true))
    wrong = filter(kind -> !(kind in ("same", "both refuse", "only Julia reads")), sort!(collect(keys(found))))
    for kind in wrong
        texts = sort!(found[kind]; by = length)
        println("== $kind: $(length(texts)) texts, the shortest:")
        foreach(text -> println("   ", repr(text)), first(texts, 6))
    end
    @test wrong == []
end

# Texts of a size that a person has in a file: a long table, a long sum, a long block, a text with many lines, and brackets in brackets as in a tree of data.
const LONG_TEXTS = [
    "a table" => "[$(join(1:50_000, ", "))]", "a sum" => join(("value_$index" for index in 1:3_000), " + "), "a block" => "begin\n$(join(("    call_$index($index)" for index in 1:5_000), "\n"))\nend",
    "a text" => "\"\"\"\n$(join(("line $index" for index in 1:20_000), "\n"))\n\"\"\"", "brackets" => "[" ^ 300 * "1" * "]" ^ 300, "an if with many parts" => "if a == 0\n    0\n" * join("elseif a == $index\n    $index\n" for index in 1:500) * "end",
    "a call in a call" => "f("^300 * "1" * ")"^300, "comments" => "begin\n$(join(("    # the comment $index\n\n    call($index) # behind" for index in 1:2_000), "\n"))\nend"]

@testset "a long text: $name" for (name, text) in LONG_TEXTS
    seconds = @elapsed code = make_expression(parse_unfinished(text))
    @test is_same_code(code, change_code(Meta.parse(text)))
    println("$name: $(round(seconds; digits = 2)) s")
end

# Comments and new lines in a `quote`, which have no meaning.
@testset "the comments and the lines of a quote" begin
    plain = "quote\n    a = \$b\n    if a\n        c(a)\n    end\nend"
    for text in ("quote # start\n    a = \$b\n    if a\n        c(a)\n    end\nend", "quote\n    # one\n    a = \$b # two\n\n    # three\n    if a # four\n        # five\n        c(a)\n        # six\n    end\n    # seven\nend",
                 "quote\n\n\n    a = \$b\n\n    if a\n\n        c(a)\n\n    end\n\nend", "quote\n    a =\n        \$b\n    if a\n        c(\n            a)\n    end\nend # eight", "# nine\n$plain")
        @test is_same_code(make_expression(parse_unfinished(text)), make_expression(parse_unfinished(plain)))
        @test is_same_code(make_expression(parse_unfinished(text)), change_code(Meta.parse(text)))
    end
end
