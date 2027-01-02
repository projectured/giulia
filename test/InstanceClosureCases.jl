# The closures of an instance after an update: each case has a program, the requests that make closures, and one edit or more with an update after each one. After the last update, each call
# gives its value in `answers`. An old closure never runs the code of another one: it runs its old code after a refused update, and otherwise the new code of the same closure.

load_helpers("InstanceUse")

const CLOSURE_CASES = [
    (; title = "type parameters change their places", requests = ["f = make(1, \"a\")"],
     calls = ["f(1)"], answers = ["Int641"], is_refused = true,
     program = """
         function make(x::T, z::S) where {T,S}
             return y -> string(T, y)
         end
         """,
     edits = ["""
         function make(x::S, z::T) where {T,S}
             return y -> string(T, y)
         end
         """]),
    (; title = "type parameters change their places, no value", requests = ["f = make(1, \"a\")"],
     calls = ["string(f())"], answers = ["Int64"], is_refused = true,
     program = """
         function make(x::T, z::S) where {T,S}
             return () -> T
         end
         """,
     edits = ["""
         function make(x::S, z::T) where {T,S}
             return () -> T
         end
         """]),
    (; title = "a captured function is another one", requests = ["f = make()"],
     calls = ["f()"], answers = ["save"], is_refused = true,
     program = """
         function save()
             return "save"
         end
         function remove()
             return "remove"
         end
         function make()
             act = save
             return () -> act()
         end
         """,
     edits = ["""
         function make()
             act = remove
             return () -> act()
         end
         """]),
    (; title = "two closures with one text change places", requests = ["p = make()", "f = p[1]", "g = p[2]"],
     calls = ["f()", "g()"], answers = ["save", "remove"], is_refused = true,
     program = """
         function save()
             return "save"
         end
         function remove()
             return "remove"
         end
         function make()
             first = let act = save
                 () -> act()
             end
             second = let act = remove
                 () -> act()
             end
             return (first, second)
         end
         """,
     edits = ["""
         function make()
             first = let act = remove
                 () -> act()
             end
             second = let act = save
                 () -> act()
             end
             return (first, second)
         end
         """]),
    (; title = "a captured variable becomes shared", requests = ["f = make(1)"],
     calls = ["f(1)"], answers = ["6"], is_refused = true,
     program = """
         function make(n::Int)
             a = n + 4
             f = x -> x + a
             return f
         end
         """,
     edits = ["""
         function make(n::Int)
             a = n + 4
             f = x -> x + a
             a = a + 100
             return f
         end
         """]),
    (; title = "a shared variable becomes a plain one", requests = ["f = make(1)"],
     calls = ["f(1)"], answers = ["106"], is_refused = true,
     program = """
         function make(n::Int)
             a = n + 4
             f = x -> x + a
             a = a + 100
             return f
         end
         """,
     edits = ["""
         function make(n::Int)
             a = n + 4
             f = x -> x + a
             return f
         end
         """]),
    (; title = "a captured variable gets another type", requests = ["f = make(7)"],
     calls = ["f(1)"], answers = ["17"], is_refused = true,
     program = """
         function make(n::Int)
             a = n
             return x -> string(x, a)
         end
         """,
     edits = ["""
         function make(n::Int)
             a = string("text ", n)
             return x -> string(x, a)
         end
         """]),
    (; title = "a captured variable gets another type of the same size", requests = ["f = make(4607182418800017408)"],
     calls = ["f(1)"], answers = ["1 4607182418800017408"], is_refused = true,
     program = """
         function make(n::Int)
             a = n
             return x -> string(x, " ", a)
         end
         """,
     edits = ["""
         function make(n::Int)
             a = 1.0 * n
             return x -> string(x, " ", a)
         end
         """]),
    (; title = "a local function goes away, and a global one has its name", requests = ["f = make()"],
     calls = ["f(1)"], answers = ["local 1"], is_refused = true,
     program = """
         function make()
             helper(x) = string("local ", x)
             return x -> helper(x)
         end
         function other(x)
             return string("other ", x)
         end
         """,
     edits = ["""
         function helper(x)
             return string("global ", x)
         end
         function make()
             unused(x) = string("unused ", x)
             return x -> helper(x)
         end
         """]),
    (; title = "the captured closure is another one", requests = ["p = make()", "f = p[1]"],
     calls = ["f()"], answers = ["save"], is_refused = true,
     program = """
         function make()
             act = () -> "save"
             other = () -> "remove"
             run = () -> act()
             return (run, other)
         end
         """,
     edits = ["""
         function make()
             other = () -> "save"
             act = () -> "remove"
             run = () -> act()
             return (run, other)
         end
         """]),
    (; title = "a new method for one type", requests = ["f = make(1)"],
     calls = ["f()"], answers = ["general 1"], is_refused = false,
     program = """
         function make(x::T) where {T}
             return () -> string("general ", x)
         end
         """,
     edits = ["""
         function make(x::Int)
             return () -> string("whole ", x)
         end
         """]),
    (; title = "a new method for one type, with other closures", requests = ["p = make(1)", "f = p[1]"],
     calls = ["f()"], answers = ["save 1"], is_refused = false,
     program = """
         function make(x::T) where {T}
             a = () -> string("save ", x)
             b = () -> string("remove ", x)
             return (a, b)
         end
         """,
     edits = ["""
         function make(x::Int)
             a = () -> string("remove ", x)
             b = () -> string("save ", x)
             return (b, a)
         end
         """]),
    (; title = "save and remove become remove and print", requests = ["p = make()", "f = p[1]", "g = p[2]"],
     calls = ["f()", "g()"], answers = ["save", "remove"], is_refused = true,
     program = """
         function make()
             return (() -> "save", () -> "remove")
         end
         """,
     edits = ["""
         function make()
             return (() -> "remove", () -> "print")
         end
         """]),
    (; title = "the outer and the inner closure change places", requests = ["f = make()", "g = f(1)[2]"],
     calls = ["f(1)[1]", "g(1)"], answers = ["outer 1", "inner 1"], is_refused = true,
     program = """
         function make()
             return x -> (string("outer ", x), y -> string("inner ", y))
         end
         """,
     edits = ["""
         function make()
             return y -> (string("inner ", y), x -> string("outer ", x))
         end
         """]),
    (; title = "an inner closure goes out, and another one goes in", requests = ["p = make()", "g = p[1](1)[2]", "h = p[2]"],
     calls = ["g(1)", "h(1)"], answers = ["save 1", "print 1"], is_refused = true,
     program = """
         function make()
             a = x -> (string("a ", x), y -> string("save ", y))
             b = y -> string("print ", y)
             return (a, b)
         end
         """,
     edits = ["""
         function make()
             a = x -> (string("a ", x), y -> string("print ", y))
             b = y -> string("save ", y)
             return (a, b)
         end
         """]),
    (; title = "the outer closure is new, and its inner one has the old text", requests = ["p = make()", "f = p[1]", "g = p[1](1)[2]"],
     calls = ["f(1)[1]", "g(1)"], answers = ["a 1", "save 1"], is_refused = true,
     program = """
         function make()
             a = x -> (string("a ", x), y -> string("save ", y))
             b = x -> (string("b ", x), y -> string("save ", y))
             return (a, b)
         end
         """,
     edits = ["""
         function make()
             b = x -> (string("b ", x), y -> string("save ", y))
             a = x -> (string("a ", x), y -> string("save ", y))
             return (a, b)
         end
         """]),
    (; title = "an inner closure captures the other variable of one name", requests = ["p = make(3)", "f = p[1]", "g = p[2]"],
     calls = ["f(1)", "g(1)"], answers = ["first 31", "first 31"], is_refused = false,
     program = """
         function make(n::Int)
             a = x -> (y -> string("first ", x, y))
             b = x -> (y -> string("first ", x, y))
             return (a(n), b(string(n)))
         end
         """,
     edits = ["""
         function make(n::Int)
             a = x -> (y -> string("first ", x, y))
             b = x -> (y -> string("first ", x, y))
             return (a(string(n)), b(n))
         end
         """]),
    (; title = "a do block beside a closure", requests = ["p = make()", "f = p[1]", "g = p[2]"],
     calls = ["f(1)", "g(1)"], answers = ["save 1", "remove 1"], is_refused = true,
     program = """
         function call(work)
             return work
         end
         function make()
             a = call() do x
                 return string("save ", x)
             end
             b = x -> string("remove ", x)
             return (a, b)
         end
         """,
     edits = ["""
         function make()
             b = x -> string("remove ", x)
             a = call() do x
                 return string("save ", x)
             end
             return (a, b)
         end
         """]),
    (; title = "a comprehension takes the place of a closure", requests = ["p = make(2)", "f = p[1]"],
     calls = ["f(1)"], answers = ["save 1"], is_refused = false,
     program = """
         function make(n::Int)
             a = x -> string("save ", x)
             b = [string(i) for i in 1:n]
             return (a, b)
         end
         """,
     edits = ["""
         function make(n::Int)
             b = [string(i) for i in 1:n]
             a = x -> string("save ", x)
             return (a, b)
         end
         """]),
    (; title = "a closure in a default value", requests = ["p = make()", "f = p[1]", "g = p[2]"],
     calls = ["f()", "g()"], answers = ["save", "remove"], is_refused = true,
     program = """
         function make(act = () -> "save")
             other = () -> "remove"
             return (act, other)
         end
         """,
     edits = ["""
         function make(act = () -> "remove")
             other = () -> "save"
             return (act, other)
         end
         """]),
    (; title = "the arguments of the method change places", requests = ["f = make(1, 2)"],
     calls = ["f()"], answers = ["a 1 b 2"], is_refused = false,
     program = """
         function make(a::Int, b::Int)
             return () -> string("a ", a, " b ", b)
         end
         """,
     edits = ["""
         function make(b::Int, a::Int)
             return () -> string("a ", a, " b ", b)
         end
         """]),
    (; title = "the first use of the captured variables changes its place", requests = ["f = make(1, 2)"],
     calls = ["f()"], answers = ["a 1 b 2"], is_refused = true,
     program = """
         function make(a::Int, b::Int)
             return () -> string("a ", a, " b ", b)
         end
         """,
     edits = ["""
         function make(a::Int, b::Int)
             return () -> string("b ", b, " a ", a)
         end
         """]),
    (; title = "one captured variable more", requests = ["f = make(1, 2)"],
     calls = ["f()"], answers = ["a 1"], is_refused = true,
     program = """
         function make(a::Int, b::Int)
             return () -> string("a ", a)
         end
         """,
     edits = ["""
         function make(a::Int, b::Int)
             return () -> string("a ", a, " b ", b)
         end
         """]),
    (; title = "another captured variable of the same type", requests = ["f = make(1, 2)"],
     calls = ["f()"], answers = ["value 1"], is_refused = true,
     program = """
         function make(a::Int, b::Int)
             return () -> string("value ", a)
         end
         """,
     edits = ["""
         function make(a::Int, b::Int)
             return () -> string("value ", b)
         end
         """]),
    (; title = "closures in a list", requests = ["l = make()"],
     calls = ["l[1]()", "l[2]()", "l[3]()"], answers = ["save", "remove", "print"], is_refused = true,
     program = """
         function make()
             return Function[() -> "save", () -> "remove", () -> "print"]
         end
         """,
     edits = ["""
         function make()
             return Function[() -> "remove", () -> "save", () -> "print"]
         end
         """]),
    (; title = "a struct holds the closure", requests = ["l = make()"],
     calls = ["l[1].act()", "l[2].act()"], answers = ["save", "remove"], is_refused = true,
     program = """
         struct Button
             act::Function
         end
         function make()
             return [Button(() -> "save"), Button(() -> "remove")]
         end
         """,
     edits = ["""
         function make()
             return [Button(() -> "remove"), Button(() -> "save")]
         end
         """]),
    (; title = "a captured type", requests = ["f = make()"],
     calls = ["f()"], answers = ["Int64"], is_refused = false,
     program = """
         function make()
             kind = Int
             return () -> string(kind)
         end
         """,
     edits = ["""
         function make()
             kind = String
             return () -> string(kind)
         end
         """]),
    (; title = "a captured value of a type with one value", requests = ["f = make()"],
     calls = ["f()"], answers = ["left"], is_refused = true,
     program = """
         struct Left end
         struct Right end
         function name(x::Left)
             return "left"
         end
         function name(x::Right)
             return "right"
         end
         function make()
             side = Left()
             return () -> name(side)
         end
         """,
     edits = ["""
         function make()
             side = Right()
             return () -> name(side)
         end
         """]),
    (; title = "a type parameter in the limit", requests = ["f = make([1, 2])"],
     calls = ["f()"], answers = ["Int642"], is_refused = false,
     program = """
         function make(x::Vector{T}) where {T}
             return () -> string(T, length(x))
         end
         """,
     edits = ["""
         function make(x::T) where {T}
             return () -> string(T, length(x))
         end
         """]),
    (; title = "a constant in the closure gets another value", requests = ["f = make()"],
     calls = ["f()"], answers = ["remove"], is_refused = false,
     program = """
         const NAME = "save"
         function make()
             return () -> NAME
         end
         """,
     edits = ["""
         const NAME = "remove"
         """]),
    (; title = "two edits in two updates", requests = ["p = make()", "f = p[1]", "g = p[2]"],
     calls = ["f()", "g()"], answers = ["save", "remove"], is_refused = true,
     program = """
         function make()
             return (() -> "save", () -> "remove")
         end
         """,
     edits = ["""
         function make()
             return (() -> "remove", () -> "remove")
         end
         """, """
         function make()
             return (() -> "remove", () -> "save")
         end
         """]),
    (; title = "the list of the type parameters changes its order", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["Int64"], is_refused = true,
     program = """
         function make(x::T, z::S) where {T,S}
             return () -> string(T)
         end
         """,
     edits = ["""
         function make(x::T, z::S) where {S,T}
             return () -> string(T)
         end
         """]),
    (; title = "the list of the type parameters changes its order, with a value", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["Int641Stringa"], is_refused = true,
     program = """
         function make(x::T, z::S) where {T,S}
             return () -> string(T, x, S, z)
         end
         """,
     edits = ["""
         function make(x::T, z::S) where {S,T}
             return () -> string(T, x, S, z)
         end
         """]),
    (; title = "two type parameters change their names", requests = ["f = make([1], [\"a\"])"],
     calls = ["string(typeof(f()))"], answers = ["Vector{Int64}"], is_refused = true,
     program = """
         function make(x::Vector{T}, z::Vector{S}) where {T,S}
             return () -> T[]
         end
         """,
     edits = ["""
         function make(x::Vector{S}, z::Vector{T}) where {S,T}
             return () -> T[]
         end
         """]),
    (; title = "a limit of a type parameter", requests = ["f = make(1)", "g = make(\"a\")"],
     calls = ["f()", "g()"], answers = ["any 1", "any a"], is_refused = false,
     program = """
         function make(x::T) where {T}
             return () -> string("any ", x)
         end
         """,
     edits = ["""
         function make(x::T) where {T<:Integer}
             return () -> string("integer ", x)
         end
         """]),
    (; title = "an open call makes the closure", requests = ["f = make(hide(1), hide(\"a\"))"],
     calls = ["f()"], answers = ["Int64String"], is_refused = true,
     program = """
         function hide(x)::Any
             return x
         end
         function make(x::T, z::S) where {T,S}
             return () -> string(T, S)
         end
         """,
     edits = ["""
         function make(x::T, z::S) where {S,T}
             return () -> string(T, S)
         end
         """]),
    (; title = "a closure of a method of a struct type with parameters", requests = ["f = make(Couple(1, \"a\"))"],
     calls = ["f()"], answers = ["Int64 String"], is_refused = true,
     program = """
         struct Couple{K,V}
             key::K
             value::V
         end
         function make(p::Couple{K,V}) where {K,V}
             return () -> string(K, " ", V)
         end
         """,
     edits = ["""
         function make(p::Couple{K,V}) where {V,K}
             return () -> string(K, " ", V)
         end
         """]),
    (; title = "an inner closure takes the type parameter of a local function", requests = ["f = make(\"a\", 2)"],
     calls = ["f()"], answers = ["String2"], is_refused = true,
     program = """
         function make(x::T, n::S) where {T,S}
             outer = () -> (() -> string(T, n))
             return outer()
         end
         """,
     edits = ["""
         function make(x::T, n::S) where {S,T}
             outer = () -> (() -> string(T, n))
             return outer()
         end
         """]),
    (; title = "the list of the type parameters changes, and the closure too", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["Int64"], is_refused = true,
     program = """
         function make(x::T, z::S) where {T,S}
             return () -> string(T)
         end
         """,
     edits = ["""
         function make(x::T, z::S) where {S,T}
             return () -> string("the type ", T)
         end
         """]),
    (; title = "one type parameter more at the front", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["String"], is_refused = false,
     program = """
         function make(x::Int, z::S) where {S}
             return () -> string(S)
         end
         """,
     edits = ["""
         function make(x::T, z::S) where {T,S}
             return () -> string(S)
         end
         """]),
    (; title = "the inner closure of three changes places", requests = ["f = make()()", "g = f(1)[2]"],
     calls = ["f(1)[1]", "g(1)"], answers = ["outer 1", "inner 1"], is_refused = true,
     program = """
         function make()
             return () -> (x -> (string("outer ", x), y -> string("inner ", y)))
         end
         """,
     edits = ["""
         function make()
             return () -> (y -> (string("inner ", y), x -> string("outer ", x)))
         end
         """]),
    (; title = "an inner closure is an action that changes with the outer one", requests = ["f = make()", "b = f()"],
     calls = ["string(b.title, \" \", b.act())"], answers = ["save saves"], is_refused = true,
     program = """
         struct Button
             title::String
             act::Function
         end
         function make()
             return () -> Button("save", () -> "saves")
         end
         """,
     edits = ["""
         struct Button
             title::String
             act::Function
         end
         function make()
             return () -> Button("delete", () -> "deletes")
         end
         """]),
    (; title = "a wrong type in an open place", requests = ["f = make(1, 2.5)", "v = f()", "v[1] = 7"],
     calls = ["string(typeof(v), typeof(f()))"], answers = ["Vector{Int64}Vector{Int64}"], is_refused = true,
     program = """
         function make(x::T, z::S) where {T,S}
             return () -> Vector{T}(undef, 2)
         end
         """,
     edits = ["""
         function make(x::T, z::S) where {S,T}
             return () -> Vector{T}(undef, 2)
         end
         """]),
    (; title = "two closures that differ only in the closures inside of them change places", requests = ["p = make()", "f = p[1]", "g = p[2]"],
     calls = ["f()", "g()"], answers = ["ran saves", "ran deletes"], is_refused = true,
     program = """
         function run(act::Function)::String
             return string("ran ", act())
         end
         function make()
             first = () -> run(() -> "saves")
             second = () -> run(() -> "deletes")
             return (first, second)
         end
         """,
     edits = ["""
         function make()
             first = () -> run(() -> "deletes")
             second = () -> run(() -> "saves")
             return (first, second)
         end
         """]),
    (; title = "only the inner closure of two closures with one text changes", requests = ["p = make()", "f = p[1]", "g = p[2]"],
     calls = ["f()", "g()"], answers = ["ran saves all", "ran deletes"], is_refused = false,
     program = """
         function run(act::Function)::String
             return string("ran ", act())
         end
         function make()
             first = () -> run(() -> "saves")
             second = () -> run(() -> "deletes")
             return (first, second)
         end
         """,
     edits = ["""
         function make()
             first = () -> run(() -> "saves all")
             second = () -> run(() -> "deletes")
             return (first, second)
         end
         """]),
    (; title = "only the outer closure changes", requests = ["f = make()", "g = f(1)[2]"],
     calls = ["f(1)[1]", "g(1)"], answers = ["new outer 1", "inner 1"], is_refused = false,
     program = """
         function run(act::Function)::String
             return string("ran ", act())
         end
         function make()
             return x -> (string("outer ", x), y -> string("inner ", y))
         end
         """,
     edits = ["""
         function make()
             return x -> (string("new outer ", x), y -> string("inner ", y))
         end
         """]),
    (; title = "an inner closure goes out of its outer one", requests = ["p = make()", "f = p[1]", "g = p[2]"],
     calls = ["f(1)[1]", "g(1)"], answers = ["a 1", "b 1"], is_refused = true,
     program = """
         function make()
             a = x -> (string("a ", x), y -> string("b ", y))
             return (a, a(0)[2])
         end
         """,
     edits = ["""
         function make()
             a = x -> (string("a ", x), x)
             b = y -> string("b ", y)
             return (a, b)
         end
         """]),
    (; title = "a type parameter gets another name", requests = ["p = make(1)", "f = p[1]", "g = p[2]"],
     calls = ["f()", "g(1)"], answers = ["Int64", "value 1"], is_refused = true,
     program = """
         function make(x::T) where {T}
             return (() -> string(T), y -> string("value ", x))
         end
         """,
     edits = ["""
         function make(x::S) where {S}
             return (() -> string(S), y -> string("value ", x))
         end
         """]),
    (; title = "a closure of a method with type parameters changes", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["the types Int64 and String"], is_refused = false,
     program = """
         function make(x::T, z::S) where {T,S}
             return () -> string(T)
         end
         """,
     edits = ["""
         function make(x::T, z::S) where {T,S}
             return () -> string("the types ", T, " and ", S)
         end
         """]),
    (; title = "the type parameters change their order, and the closure is in a default value", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["Int64"], is_refused = true,
     program = """
         function make(x::T, z::S, act = () -> string(T)) where {T,S}
             return act
         end
         """,
     edits = ["""
         function make(x::T, z::S, act = () -> string(T)) where {S,T}
             return act
         end
         """]),
    (; title = "the type parameters change their order, and the closure is in a keyword", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["Int64"], is_refused = true,
     program = """
         function make(x::T, z::S; act = () -> string(T)) where {T,S}
             return act
         end
         """,
     edits = ["""
         function make(x::T, z::S; act = () -> string(T)) where {S,T}
             return act
         end
         """]),
    (; title = "the type parameters of a method with open arguments change their order", requests = ["f = make(1, \"a\", 2, 3)"],
     calls = ["f()"], answers = ["Int642"], is_refused = true,
     program = """
         function make(x::T, z::S, rest...) where {T,S}
             return () -> string(T, length(rest))
         end
         """,
     edits = ["""
         function make(x::T, z::S, rest...) where {S,T}
             return () -> string(T, length(rest))
         end
         """]),
    (; title = "two type parameters change places in the arguments and in the closure", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["Int64"], is_refused = true,
     program = """
         function make(x::T, z::S) where {T,S}
             return () -> string(T)
         end
         """,
     edits = ["""
         function make(x::S, z::T) where {T,S}
             return () -> string(S)
         end
         """]),
    (; title = "two type parameters change places in the arguments, and then the closure changes", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["Int64"], is_refused = true,
     program = """
         function make(x::T, z::S) where {T,S}
             return () -> string(T)
         end
         """,
     edits = ["""
         function make(x::S, z::T) where {T,S}
             return () -> string(T)
         end
         """, """
         function make(x::S, z::T) where {T,S}
             return () -> string("the type ", T)
         end
         """]),
    (; title = "two type parameters change places, and the closure makes an empty array", requests = ["f = make(1, \"a\")"],
     calls = ["string(typeof(f()))"], answers = ["Vector{Int64}"], is_refused = true,
     program = """
         function make(x::T, z::S) where {T,S}
             return () -> T[]
         end
         """,
     edits = ["""
         function make(x::S, z::T) where {T,S}
             return () -> S[]
         end
         """]),
    (; title = "a type parameter moves to the other argument", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["Int64"], is_refused = true,
     program = """
         function make(x::T, z) where {T}
             return () -> string(T)
         end
         """,
     edits = ["""
         function make(x, z::T) where {T}
             return () -> string("the type ", T)
         end
         """]),
    (; title = "an argument and a local variable get other names", requests = ["f = make(1, \"a\")"],
     calls = ["f()"], answers = ["the type Int64"], is_refused = false,
     program = """
         function make(x::T, z::S) where {T,S}
             size = length(z)
             return () -> string(T)
         end
         """,
     edits = ["""
         function make(value::T, text::S) where {T,S}
             count = length(text)
             return () -> string("the type ", T)
         end
         """]),
]

"Run a case on a branch and an instance of its own: whether the last update is refused, and what each call gives after it."
function run_closure_case(send, name, case)
    function check(arguments...; input = "")
        answer = ask_json(send, arguments...; input)
        isempty(get(answer, "errors", [])) && get(answer, "error", "") == "" || error("the case `$(case.title)` has an error: ", answer)
        return answer
    end
    check("branch", name, "main")
    check("set", name; input = case.program)
    check("start", name, name)
    foreach(code -> check("evaluate", name, code), case.requests)
    is_refused = false
    for edit in case.edits
        check("set", name; input = edit)
        is_refused = haskey(check("update", name), "old_values")
    end
    return is_refused, [strip(check("evaluate", name, call)["value"], '"') for call in case.calls]
end
