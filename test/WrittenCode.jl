# The tree that `parse_written_code` must give for a text, from the parser of Julia. Each comment becomes a call in the text before Julia reads it, and each part that Giulia refuses
# becomes a name.

const JS = Base.JuliaSyntax

"The code of a text as `parse_written_code` gives it, or `nothing` for a text that Julia can not read: the tree of `Meta.parseall` with the comments."
function read_written_code_in_julia(text)
    tree = drop_lines(Meta.parseall(add_comment_calls(text)))
    return has_syntax_error(tree) ? nothing : Some(put_comments(tree))
end

"""
The text with a call for each comment: behind it, or before the statement that has the comment between its parts. A comment in a line with a `;` stands before the line.
A text before a comment describes nothing, so an empty line stands before the call.
"""
function add_comment_calls(text)
    tokens = JS.tokenize(text)
    any(token -> JS.kind(token) == JS.K"Comment", tokens) || return text
    tree = JS.parseall(JS.SyntaxNode, text; ignore_errors = true, keep_parens = true)
    calls = Tuple{Int,Int,String}[]
    for (index, token) in enumerate(tokens)
        JS.kind(token) == JS.K"Comment" || continue
        range = Int(first(token.range)):Int(last(token.range))
        before = findprev(!is_space_token, tokens, index - 1)
        gap = before === nothing ? "\n" : SubString(text, nextind(text, thisind(text, last(tokens[before].range))), prevind(text, first(range)))
        chain = find_node_chain(tree, range)
        add_block!(chain, tokens, index, before)
        list = findlast(place -> is_statement_list(chain, place), eachindex(chain))
        is_line = list > 1 && JS.kind(chain[list]) == JS.K"toplevel"
        if is_line || list < lastindex(chain)
            push!(calls, (first(JS.byte_range(chain[is_line ? list : list + 1])), index, "\n" * make_comment_call(text, range, false) * "\n"))
        else
            push!(calls, (last(range) + 1, index, "\n\n" * make_comment_call(text, range, !contains(gap, '\n')) * "\n"))
        end
    end
    bytes = collect(codeunits(text))
    foreach(((place, _, call),) -> splice!(bytes, place:(place - 1), codeunits(call)), sort!(calls; rev = true))
    return String(bytes)
end

"The nodes from the root to the innermost one with a range of bytes."
function find_node_chain(tree, range)
    chain = Any[tree]
    while !JS.is_leaf(chain[end])
        index = findfirst(child -> !JS.is_leaf(child) && first(JS.byte_range(child)) <= first(range) && last(range) <= last(JS.byte_range(child)), JS.children(chain[end]))
        index === nothing && break
        push!(chain, JS.children(chain[end])[index])
    end
    return chain
end

"Add the block whose last line or whose head has a comment. For Julia, a comment is outside of the block when it stands before the `end` in the same line, or behind a `do` without arguments."
function add_block!(chain, tokens, index, before)
    JS.kind(chain[end]) in (JS.K"block", JS.K"toplevel") && return
    next = findnext(!is_space_token, tokens, index + 1)
    if before !== nothing && JS.kind(tokens[before]) == JS.K"do" && any(token -> JS.kind(token) == JS.K"NewlineWs", tokens[before:something(next, end)])
        JS.kind(chain[end]) == JS.K"tuple" && pop!(chain)
        JS.kind(JS.children(chain[end])[end]) == JS.K"do" && push!(chain, JS.children(chain[end])[end])
        push!(chain, JS.children(chain[end])[end])
    end
    if JS.kind(chain[end]) == JS.K"let" && last(JS.byte_range(JS.children(chain[end])[1])) < first(tokens[index].range)
        # Behind the variables of a `let`, a comment is in its block, as behind the condition of an `if`.
        push!(chain, JS.children(chain[end])[end])
        return
    end
    next !== nothing && JS.kind(tokens[next]) in (JS.K"end", JS.K"else", JS.K"elseif", JS.K"catch", JS.K"finally") || return
    # The `else` belongs to the last `elseif`.
    while !JS.is_leaf(chain[end]) && JS.kind(chain[end]) != JS.K"block"
        children = JS.children(chain[end])
        place = findlast(child -> JS.kind(child) in (JS.K"block", JS.K"elseif") && last(JS.byte_range(child)) < first(tokens[index].range), children)
        (place === nothing || last(tokens[before].range) > last(JS.byte_range(children[place]))) && return
        push!(chain, children[place])
    end
end

is_space_token(token) = JS.kind(token) in (JS.K"Comment", JS.K"Whitespace", JS.K"NewlineWs")

"Whether a node is a list of statements. The variables of a `let`, the arguments `(x; size = 2)` before an `->` and the parts of `(a; b)` have the same kind, and they are none."
is_statement_list(chain, place) = JS.kind(chain[place]) == JS.K"toplevel" ||
                                  JS.kind(chain[place]) == JS.K"block" && !JS.has_flags(JS.head(chain[place]), JS.PARENS_FLAG) && !(JS.kind(chain[place - 1]) in (JS.K"let", JS.K"->") && first(JS.children(chain[place - 1])) === chain[place])

function make_comment_call(text, range, is_behind)
    comment = String(codeunits(text)[range])
    head = startswith(comment, "#=") && ncodeunits(comment) > 3 ? "long_comment" : "comment"
    if head == "long_comment"
        line = String(codeunits(text)[(something(findprev(==(0x0a), codeunits(text), first(range)), 0) + 1):(first(range) - 1)])
        spaces = all(in(" \t\r"), line) ? length(line) : 0
        lines = split(chop(comment; head = 2, tail = 2), '\n')
        comment = join([lines[1]; [replace(line, Regex("^[ \\t]{0,$spaces}") => "") for line in lines[2:end]]], '\n')
    else
        comment = chop(comment; head = 1, tail = 0)
    end
    return "var\"#comment\"(var\"$head\", $(repr(comment)), var\"$(is_behind ? "behind" : "line")\")"
end

put_comments(value) = value
put_comments(value::Expr) = Meta.isexpr(value, :call, 4) && value.args[1] === Symbol("#comment") ? Expr(value.args[2], value.args[3], value.args[4]) :
                            Expr(value.head, map(put_comments, value.args)...)

"The range and the code of each statement of a text, as `parse_written_code` reads it."
function find_written_parts(text)
    compiler = CompilerInJulia
    reading = compiler.make_code_reading(text)
    lexer = compiler.read_tokens(text, reading.names)
    maker = compiler.WrittenMaker(reading.names, compiler.Node[], compiler.NoteReader(text, reading.names, lexer.comments, 1, compiler.Note[], false, false), fill(false, length(lexer.comments)))
    places = Int[]
    trees = compiler.read_written_statements!(reading, lexer.tokens, places)
    parser = compiler.make_parser(text, reading.names, lexer.tokens)
    ranges = [lexer.tokens[places[2 * index - 1]].first:compiler.get_last_byte(parser, places[2 * index]) for index in eachindex(trees)]
    return collect(zip(ranges, map(make_expression, compiler.make_statement_codes(maker, reading, lexer.tokens, places, trees))))
end

"Whether each letter of a text is in its code: in a comment, in a refused part, or in a statement that has the tree of Julia. Only spaces, new lines and `;` stand between them."
function has_each_letter(text, code, parts)
    bytes = collect(codeunits(text))
    compiler = CompilerInJulia
    ranges = [comment.first:comment.last for comment in compiler.read_tokens(text, compiler.make_names()).comments]
    is_outside(range) = !any(((other, part),) -> Meta.isexpr(part, :error) && first(range) in other, parts)
    comments = [strip_comment(String(bytes[range])) for range in ranges if is_outside(range)]
    found = String[]
    collect_comments!(found, code)
    sort!(found) == sort!(comments) || return false
    for (range, part) in parts
        letters = String(codeunits(text)[range])
        if Meta.isexpr(part, :error)
            part.args[1] == letters || return false
        else
            trees = drop_lines(Meta.parseall(letters)).args
            length(trees) == 1 && is_same_code(only(trees), drop_comments(part)) || return false
        end
        bytes[range] .= UInt8(' ')
    end
    foreach(range -> bytes[range] .= UInt8(' '), ranges)
    return all(in(b" \t\r\n;"), bytes)
end

"The text of a comment without its signs and without spaces, because a `#= … =#` loses some."
strip_comment(comment) = filter(!isspace, startswith(comment, "#=") && ncodeunits(comment) > 3 ? chop(comment; head = 2, tail = 2) : chop(comment; head = 1, tail = 0))
collect_comments!(found, value) = value isa Expr && (value.head in (:comment, :long_comment) ? push!(found, filter(!isspace, value.args[1])) : foreach(part -> collect_comments!(found, part), value.args))
drop_comments(value) = value isa Expr ? Expr(value.head, map(drop_comments, filter(part -> !Meta.isexpr(part, (:comment, :long_comment)), value.args))...) : value

"The text with a name in the place of each refused part."
function replace_refused_parts(text, parts)
    bytes = collect(codeunits(text))
    foreach(index -> splice!(bytes, parts[index][1], codeunits("var\"refused $index\"")), reverse(eachindex(parts)))
    return String(bytes)
end

put_refused_parts(value, parts) = value isa Symbol && startswith(String(value), "refused ") ? parts[parse(Int, String(value)[9:end])][2] :
                                  value isa Expr ? Expr(value.head, map(part -> put_refused_parts(part, parts), value.args)...) : value

"""
Compare `parse_written_code` with the parser of Julia for some texts, and print each difference. `same` counts the texts without a refused part, and `rejected` those with a part that only Julia
reads: the parts that Giulia reads must have the tree of Julia. `wrong` counts those that Julia refuses. Each text must keep its letters.
"""
function compare_written_codes(texts; shown = 20)
    same = rejected = wrong = different = 0
    for text in texts
        code = try
            make_expression(invokelatest(CompilerInJulia.parse_written_code, text))
        catch exception
            different += 1
            println("parse_written_code stops:\n", text, "\n", sprint(showerror, exception))
            continue
        end
        parts = invokelatest(find_written_parts, text)
        refused = filter(part -> Meta.isexpr(part[2], :error), parts)
        is_wrong = has_syntax_error(Meta.parseall(text))
        expected = is_wrong ? nothing : read_written_code_in_julia(replace_refused_parts(text, refused))
        is_same = expected !== nothing && is_same_code(code, put_refused_parts(something(expected), refused))
        if !invokelatest(has_each_letter, text, code, parts) || is_wrong && isempty(refused) || !is_wrong && !is_same
            different += 1
            different <= shown && println("The written codes differ", is_wrong || is_same ? ", or a letter is missing" : "", ":\n", text, "\nJulia:  ",
                                          expected === nothing ? "an error" : repr(put_refused_parts(something(expected), refused)), "\nGiulia: ", repr(code))
        else
            is_wrong ? (wrong += 1) : isempty(refused) ? (same += 1) : (rejected += 1)
        end
    end
    return (; same, rejected, wrong, different)
end
