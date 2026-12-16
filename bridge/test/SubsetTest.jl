# Checks that the files of the compiler use only the part of Julia that the plan allows, and no name that they do not define.

const ALLOWED_TYPES = Set([:Int, :Bool, :String, :UInt8, :Int32, :UInt32, :UInt64])
const ALLOWED_CALLS = Set([:div, :rem, :xor, :+, :-, :*, :<, :<=, :>, :>=, :(==), :!=, :!, :&, :|, :<<, :>>>, :length, :push!, :pop!, :copy,
                           :codeunit, :ncodeunits, :String, :Int, :UInt8, :Int32, :UInt32, :UInt64, :error])

"The definitions of the compiler, by name: the structs, the functions and the constants."
struct DefinedNames
    structs::Set{Symbol}
    functions::Set{Symbol}
    constants::Set{Symbol}
end

get_call(expression) = expression.args[1].head === :(::) ? expression.args[1].args[1] : expression.args[1]
is_literal(value) = value isa Union{Int,Bool,String}

function collect_names(expressions)
    names = DefinedNames(Set(), Set(), Set())
    for expression in expressions
        expression isa Expr || continue
        expression.head === :struct && expression.args[2] isa Symbol && push!(names.structs, expression.args[2])
        expression.head === :function && push!(names.functions, get_call(expression).args[1])
        expression.head === :const && push!(names.constants, expression.args[1].args[1])
    end
    return names
end

"Whether each `return` in an expression has a value."
function collect_returns(expression)
    expression isa Expr || return Bool[]
    expression.head === :return && return [expression.args[1] !== nothing]
    return reduce(vcat, map(collect_returns, expression.args); init = Bool[])
end

"Whether a block ends the loop that holds it."
has_break(expression) = Meta.isexpr(expression, :break) ||
                        expression isa Expr && !(expression.head in (:while, :for)) && any(has_break, expression.args)

"Collect each expression that is not in the subset."
function find_faults(expressions)
    names, faults = collect_names(expressions), []
    reject(expression) = (push!(faults, expression); nothing)
    is_type(type) = type isa Symbol ? type in ALLOWED_TYPES || type in names.structs :
                    Meta.isexpr(type, :curly, 2) && type.args[1] === :Vector && is_type(type.args[2])
    is_typed_name(value) = Meta.isexpr(value, :(::), 2) && value.args[1] isa Symbol && is_type(value.args[2])

    "Check a value. `variables` holds the names that have a value."
    function check_value(value, variables)
        is_literal(value) && return
        value isa Symbol && return value in variables || value in names.constants || reject(value)
        value isa Expr || return reject(value)
        (; head, args) = value
        if head === :call
            name = args[1]
            name in ALLOWED_CALLS || name in names.functions || name in names.structs || reject(value)
            name === :- && length(args) == 2 && reject(value)
            name === :String && !Meta.isexpr(args[2], :call) && reject(value)
            foreach(argument -> check_value(argument, variables), args[2:end])
        elseif head in (:&&, :||)
            foreach(argument -> check_value(argument, variables), args)
        elseif head === :. && args[2] isa QuoteNode
            check_value(args[1], variables)
        elseif head === :ref && is_type(args[1]) && length(args) == 1
            return
        elseif head === :ref && length(args) == 2 || head === :vect && !isempty(args)
            foreach(argument -> check_value(argument, variables), args)
        else
            reject(value)
        end
    end

    function check_block(block, variables, is_in_loop)
        for statement in block.args
            statement isa LineNumberNode && continue
            statement isa Expr || (reject(statement); continue)
            (; head, args) = statement
            if head === :(=)
                check_value(args[2], variables)
                args[1] isa Symbol ? push!(variables, args[1]) : check_value(args[1], variables)
            elseif head in (:if, :elseif)
                check_branches(statement, variables, is_in_loop)
            elseif head === :while
                check_value(args[1], variables)
                check_block(args[2], copy(variables), true)
            elseif head === :for
                variable, range = args[1].args
                is_range = Meta.isexpr(range, :call, 3) && range.args[1] === :(:)
                foreach(value -> check_value(value, variables), is_range ? range.args[2:3] : (range,))
                check_block(args[2], union(variables, [variable]), true)
            elseif head in (:break, :continue)
                is_in_loop || reject(statement)
            elseif head === :return
                args[1] === nothing || check_value(args[1], variables)
            elseif head === :call
                check_value(statement, variables)
            else
                reject(statement)
            end
        end
    end

    "Check an `if`. After it, only the variables that have a value on each way through it can be read."
    function check_branches(statement, variables, is_in_loop)
        condition = statement.args[1]
        check_value(Meta.isexpr(condition, :block) ? last(condition.args) : condition, variables)
        branches = Set{Symbol}[]
        for branch in statement.args[2:end]
            branch_variables = copy(variables)
            Meta.isexpr(branch, :elseif) ? check_branches(branch, branch_variables, is_in_loop) : check_block(branch, branch_variables, is_in_loop)
            ends(branch) || push!(branches, branch_variables)
        end
        length(statement.args) == 2 && push!(branches, copy(variables))
        isempty(branches) || union!(variables, intersect(branches...))
    end
    function ends(block)
        statements = filter(statement -> !(statement isa LineNumberNode), block.args)
        isempty(statements) && return false
        Meta.isexpr(block, :elseif) && return length(block.args) == 3 && all(ends, block.args[2:end])
        statement = last(statements)
        Meta.isexpr(statement, (:return, :break, :continue)) && return true
        Meta.isexpr(statement, :call) && return statement.args[1] === :error
        Meta.isexpr(statement, :while) && return statement.args[1] === true && !has_break(statement.args[2])
        return Meta.isexpr(statement, :if) && length(statement.args) == 3 && all(ends, statement.args[2:end])
    end

    for expression in expressions
        expression isa LineNumberNode && continue
        expression isa Expr || (reject(expression); continue)
        if expression.head === :struct
            fields = filter(field -> !(field isa LineNumberNode), expression.args[3].args)
            expression.args[2] isa Symbol && all(is_typed_name, fields) || reject(expression)
        elseif expression.head === :const
            is_literal(expression.args[1].args[2]) || reject(expression)
        elseif expression.head === :function
            call, arguments = get_call(expression), get_call(expression).args[2:end]
            all(is_typed_name, arguments) || (reject(call); continue)
            expression.args[1].head === :(::) && !is_type(expression.args[1].args[2]) && reject(call)
            check_block(expression.args[2], Set(argument.args[1] for argument in arguments), false)
            # A function gives a value on each way through it, or on none.
            returns = collect_returns(expression.args[2])
            any(returns) && !(all(returns) && ends(expression.args[2])) && reject(call)
        else
            reject(expression)
        end
    end
    return faults
end

"The variables of the compiler with more than one type, and the functions that give values of more than one type."
function find_open_types(expressions)
    open_types = []
    is_procedure = Dict(get_call(expression).args[1] => !any(collect_returns(expression.args[2]))
                        for expression in expressions if Meta.isexpr(expression, :function))
    for name in unique(first(split(part, '(')) for part in NewCompiler.PART_NAMES)
        for (code, result_type) in code_typed(getglobal(NewCompiler, Symbol(name)); optimize = false)
            is_open(type) = type !== Union{} && !isconcretetype(Core.Compiler.widenconst(type))
            # Julia has a variable of its own for the state of each loop. Its name has an `@`, or it is empty.
            variables = [variable => type for (variable, type) in zip(code.slotnames, code.slottypes)
                         if Base.isidentifier(variable) && is_open(type)]
            isempty(variables) && (is_procedure[Symbol(name)] || !is_open(result_type)) || push!(open_types, (name, variables, result_type))
        end
    end
    return open_types
end

@testset "the compiler is written in the language" begin
    expressions = reduce(vcat, [Meta.parseall(read(joinpath(NewCompiler.FOLDER, file * ".jl"), String)).args for file in NewCompiler.FILES])
    @test find_faults(expressions) == []
    @test find_open_types(expressions) == []
    @testset "the check finds each kind of fault" for text in [
            "f(x::Int) = 1", "function f(x)\nend", "function f(x::Any)\nend", "function f()\nreturn y\nend", "function f()\ng()\nend", "x = 1",
            "const X = [1]", "function f(x::Int)\nx += 1\nend", "function f(x::Int)\nreturn x > 1 ? 1 : 2\nend", "macro m()\nend",
            "function f(x::Int)\nreturn () -> x\nend", "struct A{T}\nx::T\nend", "struct A\nx\nend", "function f()\nbreak\nend",
            "function f()\ntry\nerror(\"\")\ncatch\nend\nend", "function f(x::Int)\nif x == 1\ny = 1\nend\nreturn y\nend",
            "function f(x::Int)\nwhile x < 1\ny = 1\nend\nreturn y\nend", "function f(x::Int)\nreturn -x\nend", "function f()\nreturn nothing\nend",
            "function f(x::Int)\nreturn \"\$x\"\nend", "function f(x::Vector{UInt8})\nreturn String(x)\nend", "function f()\nreturn 1.5\nend",
            "function f(x::Int; y::Int)\nend", "function f(x::Int)\nif x == 1\nreturn x\nend\nend",
            "function f(x::Int)\nwhile true\nif x == 1\nbreak\nend\nreturn x\nend\nend", "function f()\nreturn [x for x in 1:2]\nend", "function f()\nlocal x = 1\nend"]
        @test !isempty(find_faults(Meta.parseall(text).args))
    end
end

# The constants whose name is not the text itself.
const SIGN_TEXTS = Dict(
    "ASSIGN" => "=", "PAIR" => "=>", "QUESTION" => "?", "OR" => "||", "AND" => "&&", "LESS" => "<", "EQUAL" => "==", "SUBTYPE" => "<:",
    "SUPERTYPE" => ">:", "COLON" => ":", "PLUS" => "+", "MINUS" => "-", "TIMES" => "*", "AMPERSAND" => "&", "RATIONAL" => "//", "POWER" => "^",
    "DECLARE" => "::", "ARROW" => "->", "DOTS" => "...", "DOT" => ".", "NOT" => "!", "QUOTE_SIGN" => "'", "DOLLAR" => "\$", "AT" => "@",
    "LEFT_PARENTHESIS" => "(", "RIGHT_PARENTHESIS" => ")", "LEFT_BRACKET" => "[", "RIGHT_BRACKET" => "]", "LEFT_BRACE" => "{", "RIGHT_BRACE" => "}",
    "COMMA" => ",", "SEMICOLON" => ";", "TILDE" => "~")

@testset "the names of the compiler" begin
    table = NewCompiler.make_names()
    constants = [string(name)[6:end] => getglobal(NewCompiler, name) for name in names(NewCompiler; all = true) if startswith(string(name), "NAME_")]
    @test length(constants) > 60
    for (constant, number) in constants
        text = table.texts[number]
        @test text == get(SIGN_TEXTS, constant, lowercase(constant)) || text == titlecase(constant)
    end
    @test filter(!isempty, split(NewCompiler.JULIA_NAMES, ' ')) == sort!(collect(union(PrototypeReader.JULIA_NAMES, ["eval", "include"])))
    # Two operators have the same order as in Julia. `<|` is not in the language, so its rank only has to be close.
    signs = filter(sign -> sign != "<|" && Base.operator_precedence(Symbol(sign)) > 0 && NewCompiler.get_rank(NewCompiler.find_number(table, sign)) > 0, table.texts)
    @test length(signs) > 45
    @test all(sign(NewCompiler.get_rank(NewCompiler.find_number(table, one)) - NewCompiler.get_rank(NewCompiler.find_number(table, other))) ==
              sign(Base.operator_precedence(Symbol(one)) - Base.operator_precedence(Symbol(other))) for one in signs, other in signs)
end
