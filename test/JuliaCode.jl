# The code of a text with the parser of Julia, in the forms of `parse_code` and of `parse_written_code`. A `Code` is an `Expr` here.

load_helpers("JuliaReader")

using Base: JuliaSyntax

"""
The code of a text as `parse_code` gives it, or `nothing` for a text that Julia can not read or that has a short form outside of the language. A short form such as `x += 1` has the code of
its long form, without the update of a field with `@atomic`, and `x -> x` is a function with `return x`. More than one statement is a `:toplevel` with all of them, and those of one line stand
beside the others.
"""
function read_code_in_julia(text)
    statements = list_statements(Meta.parseall(add_returns(text)))
    any(statement -> Meta.isexpr(statement, (:error, :incomplete)), statements) && return nothing
    long_form = try
        JuliaReader.write_long_forms(length(statements) == 1 ? only(statements) : Expr(:toplevel, statements...))
    catch exception
        exception isa JuliaReader.NotInLanguageException ? (return nothing) : rethrow()
    end
    return Some(change_code(long_form))
end

"""
The text with a `return` before the one expression behind each `->` and behind the `=` of a function. A block of lines gets none, also with a mark before it or in parentheses: it is a `begin`, an `if`, a `try` or a `let`.
The tree of `Meta.parse` has one block for `x -> (a; b)` and `x -> begin a; b end`, so only the text shows the difference.
"""
function add_returns(text)
    parts = Tuple{Int,Int,String}[]
    add_returns!(parts, text, JuliaSyntax.parseall(JuliaSyntax.SyntaxNode, text; ignore_errors = true, keep_parens = true))
    bytes = collect(codeunits(text))
    foreach(((place, _, part),) -> splice!(bytes, place:(place - 1), codeunits(part)), sort!(parts; rev = true))
    return String(bytes)
end

function add_returns!(parts, text, node)
    JuliaSyntax.is_leaf(node) && return
    children = JuliaSyntax.children(node)
    kind = string(JuliaSyntax.kind(node))
    if kind == "->" || kind == "function" && JuliaSyntax.has_flags(JuliaSyntax.head(node), JuliaSyntax.SHORT_FORM_FUNCTION_FLAG)
        value = children[end]
        range = JuliaSyntax.byte_range(value)
        # At one place, the part of the outer value stands outside.
        gets_return(text, value) && push!(parts, (first(range), last(range), "(return ("), (last(range) + 1, -first(range), "))"))
    end
    foreach(child -> add_returns!(parts, text, child), children)
end

function gets_return(text, value)
    kind(node) = string(JuliaSyntax.kind(node))
    while kind(value) == "parens" || kind(value) == "macrocall" && any(mark -> startswith(String(codeunits(text)[JuliaSyntax.byte_range(value)]), mark), ("@inline", "@inbounds"))
        value = JuliaSyntax.children(value)[end]
    end
    is_block = kind(value) == "block" && !JuliaSyntax.has_flags(JuliaSyntax.head(value), JuliaSyntax.PARENS_FLAG)
    (is_block || kind(value) in ("if", "let", "try")) && return false
    tree = Meta.parse(String(codeunits(text)[JuliaSyntax.byte_range(value)]); raise = false)
    # An assignment gives its value, as in `x -> (z = x)`. A short method such as `f(x) = x` is a definition.
    return Meta.isexpr(tree, (:(=), keys(JuliaReader.UPDATES)...)) && !JuliaReader.is_short_method(tree) || !is_only_statement(tree)
end

is_only_statement(value) = Meta.isexpr(value, :if, 3) ? all(is_only_statement, value.args[2:3]) :
                           Meta.isexpr(value, (:for, :while, :local, :struct, keys(JuliaReader.UPDATES)...)) || JuliaReader.is_named_function(value) || JuliaReader.is_short_method(value) || JuliaReader.ends_with_statement(value)

list_statements(tree) = Meta.isexpr(tree, :toplevel) ? reduce(vcat, map(list_statements, filter(!is_line, tree.args)); init = Any[]) : Any[tree]

"""
A part of a tree of Julia in the forms of `parse_code`. The tree has no numbers of lines, and one form where Julia has two for one meaning: a closure and a `do` block, the keywords of a closure, a function with
a `=`, an `elseif`, `a + b + c`, `(<:)(a, b)`, `f(; size)`, a tuple with names, `where {S} where {T}`, `T<:Any`, a symbol, and a condition with its default level.
"""
change_code(value) = value
# A number such as `0x1f` is a call. One that no `Int` holds has the bits of a negative number.
change_code(value::Unsigned) = value <= typemax(Int) ? Expr(:call, Symbol(typeof(value)), Int(value)) : Expr(:call, :reinterpret, Symbol(typeof(value)), reinterpret(Int, value))
change_code(value::QuoteNode) = value.value isa Union{Symbol,Expr} ? Expr(:quote, change_code(value.value)) : change_code(value.value)

is_line(value) = value isa LineNumberNode
change_codes(values) = map(change_code, filter(!is_line, values))
is_signature(value) = Meta.isexpr(value, :call) || Meta.isexpr(value, :(::), 2) && Meta.isexpr(value.args[1], :call)

function change_code(value::Expr)
    (; head, args) = value
    if head === :call
        return change_call(args)
    elseif head === :do
        call, closure = args
        place = Meta.isexpr(get(call.args, 2, nothing), :parameters) ? 3 : 2
        return change_code(Expr(:call, call.args[1:(place - 1)]..., closure, call.args[place:end]...))
    elseif head === :-> || head === :function && Meta.isexpr(args[1], :tuple)
        return Expr(:->, Expr(:tuple, map(change_argument, list_closure_arguments(args[1]))...), change_code(args[2]))
    elseif head in (:function, :macro) && length(args) == 2 || head === :(=) && is_signature(args[1])
        return Expr(head === :macro ? :macro : :function, change_signature(JuliaReader.remove_argument_marks(args[1])), change_code(args[2]))
    elseif head === :enclosed
        return change_code(only(args))
    elseif head in (:vcat, :typed_vcat) && !any(part -> Meta.isexpr(part, :row), args)
        # `[a; b]` is the short form of `vcat(a, b)`.
        return change_code(Expr(:call, head, args...))
    elseif head === :dotted && Meta.isexpr(only(args), :call, 3) && only(args).args[1] === :(=)
        return Expr(:.=, map(change_code, only(args).args[2:3])...)
    elseif head === :dotted
        # An operator with a dot is a call, and a function with a dot is a `.` with a tuple.
        called, values... = change_code(only(args)).args
        return called isa Symbol && Base.isoperator(called) ? Expr(:call, Symbol(:., called), values...) : Expr(:., called, Expr(:tuple, values...))
    elseif head in (:if, :elseif) && Meta.isexpr(args[2], :block)
        condition = head === :elseif && Meta.isexpr(args[1], :block) ? last(args[1].args) : args[1]
        others = length(args) == 2 ? Expr(:block) : Meta.isexpr(args[3], :elseif) ? Expr(:block, change_code(args[3])) : change_code(args[3])
        return Expr(:if, change_code(condition), change_code(args[2]), (others == Expr(:block) ? () : (others,))...)
    elseif head === :let && Meta.isexpr(args[1], :block) && count(!is_line, args[1].args) == 1
        # Julia keeps one long `function` in a block, and each other variable that stands alone without one.
        return Expr(:let, change_code(only(filter(!is_line, args[1].args))), change_code(args[2]))
    elseif head === :string
        return Expr(:string, filter(!=(""), map(part -> Meta.isexpr(part, :string, 1) && part.args[1] isa String ? part.args[1] : change_code(part), args))...)
    elseif head === :quote && !(only(args) isa Union{Expr,Symbol,QuoteNode})
        return change_code(only(args))
    elseif head === :tuple && any(part -> Meta.isexpr(part, (:parameters, :(=), :kw)), args)
        parts = Meta.isexpr(args[1], :parameters) ? args[1].args : args
        return Expr(:tuple, Expr(:parameters, map(change_keyword, parts)...))
    elseif head === :kept
        # Its number is the end of its name.
        return Expr(:kept, parse(Int, last(split(args[1]))), change_codes(args[2:end])...)
    elseif head === :curly
        return Expr(:curly, change_codes(args)...)
    elseif head in (:struct, :abstract, :primitive)
        place = head === :struct ? 2 : 1
        return Expr(head, [index == place ? change_head(part) : change_code(part) for (index, part) in enumerate(args)]...)
    elseif head === :macrocall && args[1] == GlobalRef(Core, Symbol("@cmd"))
        return Expr(:macrocall, args[1].name, last(args))
    elseif head === :macrocall && JuliaReader.is_spawn(args[1])
        return Expr(:macrocall, Expr(:., :Threads, Expr(:quote, Symbol("@spawn"))), change_codes(args[2:end])...)
    elseif head in (:atomic, :atomic_field)
        return Expr(:macrocall, Symbol("@atomic"), map(change_code ∘ QuoteNode, args[2:end])..., change_code(first(args)))
    elseif head === :(=) && Meta.isexpr(args[1], (:atomic, :swapped))
        place = change_code(first(args[1].args))
        use = Expr(:(=), place, args[2])
        if Meta.isexpr(args[2], :call, 3) && Meta.isexpr(args[2].args[2], :updated)
            # The object of the place is one value that runs one time.
            Meta.isexpr(place.args[1], :kept) && (place = Expr(:., last(place.args[1].args), place.args[2]))
            use = Expr(Symbol(args[2].args[1], "="), place, args[2].args[3])
        end
        name = Meta.isexpr(args[1], :swapped) ? Symbol("@atomicswap") : Symbol("@atomic")
        return Expr(:macrocall, name, map(change_code ∘ QuoteNode, args[1].args[2:end])..., Expr(use.head, use.args[1], change_code(use.args[2])))
    end
    return Expr(head, change_codes(args)...)
end

function change_call(args)
    if args[1] in (:+, :*) && length(args) > 3 && !any(part -> Meta.isexpr(part, :...), args)
        return foldl((left, right) -> Expr(:call, args[1], left, right), change_codes(args[2:end]))
    elseif args[1] === :(<:) && length(args) == 3 && !any(part -> Meta.isexpr(part, :...), args)
        return Expr(:(<:), change_codes(args[2:end])...)
    elseif args[1] in (:requires, :provides) && length(args) == 3 && args[3] == (args[1] === :requires ? 1 : 2)
        args = args[1:2]
    end
    return Expr(:call, [Meta.isexpr(part, :parameters) ? Expr(:parameters, map(change_keyword, part.args)...) : change_code(part) for part in args]...)
end

"A keyword behind the `;` of a call or of a tuple. A name or a field alone is the value too."
function change_keyword(keyword)
    keyword isa Symbol && return Expr(:kw, keyword, keyword)
    Meta.isexpr(keyword, :.) && return Expr(:kw, keyword.args[2].value, change_code(keyword))
    Meta.isexpr(keyword, (:kw, :(=))) && return Expr(:kw, change_codes(keyword.args)...)
    return change_code(keyword)
end

"The arguments of a closure. The parser of Julia gives `(x; size = 2)` as a block with two statements, and `(x, y; size = 2)` as a tuple with keywords."
function list_closure_arguments(arguments)
    Meta.isexpr(arguments, :tuple) && return arguments.args
    Meta.isexpr(arguments, :block) || return [arguments]
    argument, keywords... = filter(!is_line, arguments.args)
    return [Expr(:parameters, [Meta.isexpr(keyword, :(=)) ? Expr(:kw, keyword.args...) : keyword for keyword in keywords]...), argument]
end

change_argument(argument) = Meta.isexpr(argument, :(=)) ? Expr(:kw, change_codes(argument.args)...) : change_code(argument)

"The head of a definition of a function: its name, its arguments, its result type and its type parameters."
function change_signature(signature)
    parameters = Any[]
    while Meta.isexpr(signature, :where)
        append!(parameters, map(change_parameter, signature.args[2:end]))
        signature = signature.args[1]
    end
    isempty(parameters) || return Expr(:where, change_signature(signature), parameters...)
    Meta.isexpr(signature, :(::)) && return Expr(:(::), change_signature(signature.args[1]), change_code(signature.args[2]))
    name = signature.args[1]
    signs = Dict(:÷ => :div, :% => :rem)
    name = Meta.isexpr(name, :.) ? Expr(:., name.args[1], QuoteNode(get(signs, name.args[2].value, name.args[2].value))) : name
    return Expr(:call, change_code(name), change_codes(signature.args[2:end])...)
end

change_parameter(parameter) = Meta.isexpr(parameter, :(<:), 2) && parameter.args[2] === :Any ? parameter.args[1] : change_code(parameter)

"The name of a type with its parameters and its supertype."
function change_head(head)
    Meta.isexpr(head, :(<:)) && return Expr(:(<:), change_head(head.args[1]), change_code(head.args[2]))
    return Meta.isexpr(head, :curly) ? Expr(:curly, map(change_parameter, head.args)...) : change_code(head)
end

"A tree without the numbers of the lines, with a `:quote` for each symbol, and with a symbol as the name of a macro."
drop_lines(value) = value
drop_lines(value::QuoteNode) = Expr(:quote, drop_lines(value.value))
drop_lines(value::GlobalRef) = value.name
drop_lines(value::Expr) = Expr(value.head, map(drop_lines, filter(!is_line, value.args))...)

has_syntax_error(value) = Meta.isexpr(value, (:error, :incomplete)) || value isa Expr && any(has_syntax_error, value.args)

"Whether two trees are equal, also in the type of each number."
is_same_code(code, other) = typeof(code) == typeof(other) && isequal(code, other)
is_same_code(code::Expr, other::Expr) = code.head === other.head && length(code.args) == length(other.args) && all(splat(is_same_code), zip(code.args, other.args))

"The value of `parse_code` as an `Expr`. The program that made it has its own type `Code`."
make_expression(value) = nameof(typeof(value)) === :Code ? Expr(value.head, map(make_expression, value.args)...) : value

"""
Compare `parse_code` with the parser of Julia for some texts, and print each difference. A text without a code of `read_code` must be an error of `parse_code` too. `rejected` counts the texts
that only Julia reads.
"""
function compare_codes(parse_code, texts, read_code = read_code_in_julia)
    same = rejected = wrong = different = 0
    for text in texts
        expected = read_code(text)
        code = try
            Some(make_expression(parse_code(text)))
        catch exception
            nameof(typeof(exception)) === :CodeException ? nothing : rethrow()
        end
        if code === nothing
            expected === nothing ? (wrong += 1) : (rejected += 1)
        elseif expected !== nothing && is_same_code(something(code), something(expected))
            same += 1
        else
            different += 1
            println("The codes differ:\n", text, "\nJulia:  ", expected === nothing ? "an error" : repr(something(expected)), "\nGiulia: ", repr(something(code)))
        end
    end
    return (; same, rejected, wrong, different)
end

"The code of a text as the parser of Giulia gives it, in stock Julia."
parse_code_in_julia(text) = invokelatest(CompilerInJulia.parse_code, text)

"The text of each definition of a program, with the comment above it."
function split_expressions(program)
    texts, place = String[], 1
    while true
        expression, next = Meta.parse(program, place)
        expression === nothing && return texts
        push!(texts, program[place:prevind(program, next)])
        place = next
    end
end
