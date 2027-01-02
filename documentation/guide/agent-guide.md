# The guide for an agent

> **Kind:** procedure · **For:** user · **Status:** current · **Stands on:** [setup-guide.md](setup-guide.md), [command-reference.md](command-reference.md), [language.md](../package/compiler/language.md)

You are an agent that writes a program in Giulia. This guide explains how to read, change, test and merge the program, and which parts of Julia the language does not have.

The program is in a store, not in files. You read and change it with the command `store/giulia`. The language is a subset of Julia. A group of definitions, such as `cart.gl`, is what a file is
in other projects. A branch of the store is a version of the program; it is not a git branch.

If you need more, run `store/giulia help <command>`, or search [command-reference.md](command-reference.md) and [language.md](../package/compiler/language.md) for a single point. Do not read them from start to
end.

## The cycle

1. Work in a branch of your own. The examples call it `agent-a`. If it does not exist, create it with `store/giulia branch agent-a main`.
2. Read what you need with `list`, `show` and `uses`.
3. Send whole definitions with `set`. The answer has the errors and the results of the tests that your edit affects, so you do not need a separate command to run the tests.
4. If a test fails, use `explain` to find out why.
5. When all tests pass, bring the newer work of others into your branch with `store/giulia merge main agent-a`, and look at the test results in the answer.
6. Bring your work into `main` with `store/giulia merge agent-a main --message "why you made this change"`. If the answer contains `refused`, a test or a definition is broken, and `main` did not
   change. Repeat step 5, fix the problem in your branch, and merge again.

Do not change the branches `server`, `tools`, `giulia-parser` and `giulia-compiler`. If a command says that no server has the store open, ask the user to start it.

## The commands

```
store/giulia branches
store/giulia branch <new branch> <branch>
store/giulia list <branch> [<text>] [--in <group>...] [--reached-by <definition>...] [--all]
store/giulia show <branch> [<thing>...]
store/giulia show <branch> <definition> --version <number>
store/giulia uses <branch> <thing>... [--in <group>...] [--reached-by <definition>...] [--all]
store/giulia compare <branch> <branch> [<thing>...] [--in <group>...] [--reached-by <definition>...] [--names|--counts] [--all]
store/giulia versions <branch> <definition> [--all]
store/giulia set <branch> --from <program> [<group>] [--whole] [--all]
store/giulia rename <branch> --from <program> <thing> <name> [--all]
store/giulia delete <branch> --from <program> <thing> [--all]
store/giulia merge <from> <into> [<thing>...] [-] [--all]
store/giulia merge <from> <into> [<thing>...] --only <definition>... [--with-used] [--replace] [-] [--all]
store/giulia test <branch> [--all]
store/giulia test <branch> --again [<test>...] [--all]
store/giulia test <branch> --again-outside [--all]
store/giulia explain <branch> <test>
store/giulia start <branch> <name>
store/giulia evaluate <name> <code> [--time <seconds>]
store/giulia update <name> [--branch <branch>]
store/giulia stop <name>
store/giulia help [<command>]
```

- `<thing>` is a name such as `get_total`, one method such as `'get_total(Vector{Item})'`, or a field such as `Item.price`. `show` also accepts a group such as `cart.gl`.
- `<program>` is the number of the program that you read. It is in the first line of `show agent-a`, and in the field `program` of `show agent-a get_total`. The numbers of a branch can skip, so
  never count. The number belongs to the text that came with it:
  - After an edit, use the number `program` of its answer instead, also for the definitions that you read before and did not change.
  - If the answer has the field `merged`, someone else changed the branch in the meantime. Your number is still `program`. `show` gives you the program with all changes, and its number.
  - An answer with `conflicts` shows the text that the branch has now, and its number.
  - Do not use a number from `list`, `uses`, `test`, `merge` or `evaluate` for text that you read before. Your edit would overwrite the changes that someone else made since then, without a conflict.
- `set` reads the definitions from standard input. For `merge` and for the code of `evaluate`, `-` means that the text comes from standard input.
- Answers are JSON. Long lists are cut off, and `left_out` says how many entries are missing. Use `--all` to get all of them.
- `--reached-by` limits an answer to the definitions that a run of the named ones can need.

## Read

| To | Run |
| --- | --- |
| list the groups, or the definitions in a group | `store/giulia list agent-a`, `store/giulia list agent-a --in cart.gl` |
| search for a text | `store/giulia list agent-a "a text"` |
| read definitions, or a group | `store/giulia show agent-a get_total Item`, `store/giulia show agent-a cart.gl` |
| read a small program as a whole | `store/giulia show agent-a > all.txt`, and then read the file, because your shell may cut off long output |
| find out who uses a function, a type or a field | `store/giulia uses agent-a get_total`, `store/giulia uses agent-a Item.price` |
| see how two branches differ: the changed lines, or only the names or the counts when the lines do not fit | `store/giulia compare main agent-a` |
| see the changed lines of some definitions, or of a group | `store/giulia compare main agent-a get_total Item`, `store/giulia compare main agent-a --in cart.gl` |
| see which changes can affect the result of a function | `store/giulia compare main agent-a --reached-by get_total` |
| list the older versions of a definition, and read one | `store/giulia versions agent-a get_total`, `store/giulia show agent-a get_total --version 2` |

The field `callers` in the output of `show` and `set` leaves out a method with a type parameter that no function calls yet; `store/giulia uses agent-a get_total` gives the complete list.

## Change

```
store/giulia set agent-a --from 6 <<'END'
# group cart.gl

function count_items(items::Vector{Item})
    return length(items)
end

function test_count_items()
    return count_items(make_sample_cart()) == 2
end
END
```

- You can send any number of definitions in one command. A definition with the same name and argument types replaces the old one. Any other definition is new and goes to the end of the group
  named in the `# group` line. Definitions that you do not send stay as they are.
- `store/giulia rename agent-a --from 6 Item.count pieces` renames a thing everywhere. `store/giulia delete agent-a --from 6 'count_items(Vector{Item})'` deletes a thing.
- To edit many definitions, write the whole program to a file with `store/giulia show agent-a > all.txt`, change the file with any tool, and send it back with
  `store/giulia set agent-a --from 6 --whole < all.txt`. With `--whole`, definitions that are not in the text are deleted.
- If both branches changed the same definition, a merge changes nothing, and the answer shows both versions under `conflicts`. Repeat the merge with the definitions that should win:
  `store/giulia merge agent-a main - <<'END'`. To delete a definition instead, add it to the command as a `<thing>`.
  If the answer says that there is no conflict to decide, another agent decided it first. Read the definition again before you change it.

## Test and try

- A test is a function without arguments whose name starts with `test_`. It passes if it returns `true`.
- `store/giulia test agent-a` prints the results of all tests. `store/giulia explain agent-a test_get_total` explains why a test does not pass: it shows the first call that returns something
  different than in the last program in which the test passed.
- If an executable of `build` stops with an error, the last line on its standard error ends with numbers, such as `calls 512:1a 77:3f`. Save its standard error to a file, and
  `store/giulia explain-fault shop < error.txt` names the calls that were active.
- A line such as `shop: a missing form: …` on standard error says that the program needed something that Julia has and Giulia does not have yet. The executable throws a `MissingFormError` there, which a `catch` takes. A test ends at the same place.
- `store/giulia start agent-a work` starts an instance called `work`, which keeps variables like a REPL. `store/giulia evaluate work 'items = make_sample_cart()'` runs code in it and
  prints the value. For several lines of code, use `store/giulia evaluate work - <<'END'`. The code is stopped after 10 seconds, or after 60 seconds if you add `--time 60` at the end of
  the command. What the code prints is in the field `output`. Code can also change the program, for example with `set_text!`. It must read the definition with `get_text` in the same
  `evaluate`, because `set_text!` takes no program number: text from an earlier answer overwrites the changes that someone else made since then.
- After an edit, `store/giulia update work` gives the instance the new program and keeps its variables. This is refused if a variable holds a value of a struct that changed.
  `store/giulia stop work` ends the instance.

## The language

The language is a subset of Julia, so some Julia code does not work. The error message tells you which form to use instead.

- Write `area(box) = box.width * box.height`, or `function` … `end` with an explicit `return`. A block of lines gives a value only with `return`. This also holds for `do`, and for `begin`, `if`, `try` and `let` directly after the `=` of a function or after `->`. A block inside an expression keeps its last value: `x > 0 && (let y = 2x; y > 9 end)`, `x > 0 ? (let y = 2x; y end) : 0`, `return let y = 2x; y end`.
- `x += 1`, `items[find(x)] += 1`, `low <= x < high`, `for i in 1:3, j in 1:2`, `2x` and `0x1f` work as in Julia.
- `a ? b : c`, `size = if …`, `x = begin … end`, `count = try …`, `(a; b)`, `let`, `local` and `a = b = 1` give the values that they have in Julia. The paths must give one type: `test ? 1 : "a"` is an error. In a call, an assignment as a value needs a `;`, as in `f((a = 1;))`.
- You can write a docstring above a function, a struct, a constant or a field, but it cannot contain `$name`. `@inline`, `@inbounds`, `@simd` and `@nospecialize` are allowed and have no effect: an index is always checked.
- `f.(items)`, `items .+ 1` and `(first .== second) .& flags` call a function for each element, as in Julia, and give a new list, tuple or matrix. `items .= values`, `items[1:3] .= 0` and `items .+= 1` write into the list. `@. items + 1`, `a .&& b` and `1 .< a .< 3` are not in the language.
- `[items; item]` and `T[items; item]` join lists and single values into a new list, as in Julia. `[1 2; 3 4]` and `[column other]` make a matrix.
- `x ÷ y` is `div(x, y)`, and `x % y` is `rem(x, y)`. The store shows the operator even if you wrote the name. `x % UInt8` gives the low 8 bits of a whole number, as in Julia.
- `!test`, `f ∘ g` and `x |> f` come from the library. Prefer `f(x)` to `x |> f` and `(f ∘ g)(x)`: it is faster, and the compiler knows its type.
- `item in items`, `isempty`, `any`, `foreach`, `findfirst`, `filter!`, `argmax`, `first`, `last`, `append!`, `pushfirst!`, `reverse`, `resize!`, `empty!` and `sort!` for arrays come from the library, and so do `something` and `==(x)`. `for place in eachindex(items)` loops over the indices of an array.
- These come from the library too: `sort`, `sortperm`, `filter`, `count`, `sum`, `maximum`, `minimum`, `foldl`, `foldr`, `reduce`, `unique`, `findall`, `findnext`, `findlast`, `insert!`, `deleteat!`, `vcat`, `fill`, `zeros`, `ones` and `ntuple`; for texts, `strip`, `chop`, `chopprefix`, `replace`, `findfirst` and `uppercasefirst`; for values of any type, `join`, `lpad`, `rpad` and `summary`. The compiler does not know the result type of `sum`, `foldl`, `foldr` and `reduce`, so write it: `sum(sizes)::Int`.
- `Dict{K,V}()`, `Set{T}()`, `IdDict{K,V}()` and `IdSet{T}()` come from the library, with the functions that they have in Julia. They keep keys in the order in which they were added. A loop may delete keys, but after adding one, the next step of the loop throws an exception. `Dict("a" => 1, "b" => :c)` is a `Dict{String,Any}`, as in Julia.
- `get(tiles, key, nothing)` returns a `Tile` or `nothing`. If the variable should also take values of other types, write the default as a function: `tile = get(() -> nothing, tiles, key)` has the type `Any`.
- Give every argument a type, even in closures: `(x::Int) -> x + 1`. An argument without a type has the type `Any`. `x + 1` then still works as in
  Julia, but the compiler cannot check it, so a wrong type is only found when a test runs.
- A function that calls itself needs an explicit result type: `function count(x::Int)::Int`.
- The top level can only contain structs, abstract types, primitive types, functions and constants. A constant may have a computed value, as in `const WHITE = make_color(255, 255, 255)`. The program computes it on first use. The value can never change, so `push!(NAMES, "a")` is an error if `NAMES` is a constant. Use `copy(NAMES)` to get an array you can change.
- The following work as in Julia: tuples and `a, b = pair`, named tuples, keyword arguments and default values, `items::Int...` in a method and `f(items...)` in a call, abstract types, methods, closures, `try` … `catch` … `finally`, `throw` and
  `error`, and `1.5 + 1`.
- `draw(text; options...)` takes the keyword arguments from a named tuple. In a method, `options...` as the last keyword collects all other keyword arguments, and the body can only pass them on, as in the same call.
- `Val(:dark)` selects a method with the argument `::Val{:dark}`. The value can be a symbol, an integer or a `Bool`.
- The function `double` as a value selects a method with the argument `::typeof(double)`. A command names this method as `change(typeof(double), Int)`.
- Types are values, including `Box` without its braces and `Union{Nothing,Int}`. A field or argument that can hold any of them has the type `Type`.
- A struct can be callable, as in Julia: after `function (limit::AtLeast)(value::Int)` … `end`, `limit(5)` calls this method. In a command, its name is `"(::AtLeast)(Int)"`.
- Structs and methods can have type parameters, as in Julia: `struct Box{T}` with a field `value::T`, and `function get_first(values::Vector{T}) where {T}` … `end`. A type parameter can also stand for a number, as the `N` of `struct Point{N,T}` with a field `parts::NTuple{N,T}`. If a value has the type `Any`,
  the method is selected when the program runs. The compiler refuses a few of these calls and says so.
- `[size * 2 for size in sizes if size > 1]` makes an array as in Julia, also with a type before the brackets, as in `Any[…]`. `sum(size * 2 for size in sizes)` and `Dict(name => 1 for name in names)` work as in Julia. A `for` over such a rule needs the brackets, as in `for y in [x + 1 for x in items]`. `[r * c for r in 1:2, c in 1:3]` makes a matrix. There are no arrays with three dimensions and no modules, and no `using`.
  A program can define macros and hold calls of them, but no macro runs yet, so a function that depends on one is blocked.
- Arrays have `T[]`, `[a, b]`, `values[index]`, `values[end]`, `length`, `push!`, `pop!`, `popfirst!` and `copy`. With the library, `values[2:end]` makes a new array. The loops are `for value in values`,
  `for index in 1:length(values)`, `for (index, value) in enumerate(values)`, `for (value, other) in zip(values, others)` and `while`. With the library, `map(value -> value + 1, values)` makes a new array.
- With the library, matrices work as in Julia: `zeros(2, 3)`, `Matrix{Int}(undef, 2, 3)`, `matrix[row, column]`, `matrix[:, column]`, `matrix[1, :] = values`, `size(matrix)`, `axes(matrix, 1)`, `reduce(hcat, columns)` and `for place in CartesianIndices(matrix)`.
- Build texts with `"$name: $(count + 1)"` or `string(name, ": ", count + 1)`. `*` joins texts and characters, as in Julia. `ncodeunits(text)` is the number of bytes, and `length(text)` the number of characters.
  `String(name)` for a symbol comes from the library.
- To read a number from a text, use `parse(Int, text)`, which throws an exception if the text is wrong, or `tryparse(Int, text)`, which returns `nothing`. Both also accept the other number types, and a base, as in `parse(Int, text; base = 16)`. Define `function Base.parse(::Type{Level}, text::AbstractString)::Level` to read your own type.
- The library has `Date`, `DateTime` and eight periods with the names of the package `Dates`, without the module: `Date(2026, 1, 31) + Month(1)`. A kept test that calls `now()` must declare `outside_effect`.
- `print` and `println` write every value as Julia does, including arrays, tuples and structs. To change how your struct is printed, define `function Base.show(io::IO, item::Item)` … `end`. A call to them must be a statement of its own. `println(stderr, text)` writes to the error output.
  The answer of `set` does not show what a test prints. `explain` shows it for a test that does not pass, and `evaluate` for every call.
- The library has `isempty`, `startswith`, `endswith`, `occursin`, `join`, `repeat`, `lowercase`, `uppercase`, `lpad` and `rpad` for texts, and `max`, `min`, `clamp`, `abs`, `sign`,
  `mod`, `floor` and `ceil` for numbers. If `store/giulia list agent-a` does not show the group `library/text.gl`, add the library with two commands, where `<giulia>` is the clone of Giulia that contains this guide:
  `store/giulia load <giulia>/library library`, and then `store/giulia merge library agent-a`. The first command can take one to two minutes, and prints a long list of old commits under `skipped`;
  ignore the list.
- `split(text, ',')` splits at a character, `split(text, ", ")` at a text, and `split(text)` at spaces. The parts have the type `SubString{String}`. The functions for texts accept such a part too, as in `lowercase(part)` and `parse(Int, part)`.
  `strip`, `replace` and `findfirst` work as in Julia.
- `parse_code(text)` returns the code in a text as a value of the type `Code`, with the fields `head` and `args`. For more than one statement or definition, the head is `:toplevel`. Add it to a branch with `store/giulia merge giulia-parser agent-a --only parse_code --with-used`
- `parse_written_code(text)` returns the code as a person wrote it, for an editor: `total += 1` has the head `:+=`, and `parse_code` gives `total = total + 1`. The value always has the head `:toplevel`. It has the
  comments of the text, and a statement that is not in the language is a part `Code(:error, Any[text, line, message])`, so the function throws no error. Add it with `--only parse_written_code` ([the parser for a program](../package/parser/parser.md)).
- `run_code(code, (; rate = 0.06))` runs the code of `parse_code` in the program, with some values of the program. Add both with
  `store/giulia merge giulia-compiler agent-a --only run_code parse_code --with-used` ([new code in a program](../package/parser/run-code.md)).
- `r"[a-z]+"i` is a regular expression, and `s"\1"` the text of a change for `replace`, both in one line ([a pattern](../package/compiler/language.md#a-pattern)). `Regex(text, "i")` is for a text that only the run knows. `match(pattern, text)`, `eachmatch(pattern, text)`, `occursin(pattern, text)`, and `replace`, `split`, `findall`, `startswith` and the others with a pattern work as in Julia. A group such as `found[1]` can be `nothing`, so write `String(found[1])` where a
  function needs a text, as in `push!(names, String(found[1]))` ([regular expressions](../package/library/library.md#regular-expressions)).
- Files work as in Julia, with the library: `read(path, String)`, `readlines(path)`, `write(path, text)`, `readdir(path)`, `isfile(path)`, `isdir(path)`, `mkpath(path)`, `cp`, `mv` and `rm`, and
  `joinpath`, `dirname`, `basename` and `splitext` for paths. `open(path, "w") do file` … `end` keeps a file open for `println(file, text)`, and `open(path)` for `readline(file)` and `eof(file)`. There is no `cd`.
- Programs and the environment work as in Julia, with the library: ``run(`make $target`)``, ``read(`git log`, String)``, `open`, `pipeline`, `success` and `ENV["HOME"]`. No shell reads a command, so a value in it needs no quotes. A test that uses them needs
  `declares(outside_effect)`.
- Every test has an empty folder of its own, and `mktempdir()` creates a new folder in it. A test that changes a file anywhere else is stopped. A test can read any file on the machine, and runs again when
  that file changes ([the files of a test](../package/library/library.md#the-files-of-a-test)).
- Tasks work as in Julia, but on a single thread: `task = @async load(path)`, `wait(task)`, `fetch(task)::Shop`, `yield()` and `sleep(0.5)`. A test has a clock of its own, so `sleep` takes no time in it. The library has `ReentrantLock`, `Event`, `Timer` and
  `Channel(8)`. `fetch` and `take!` return the type `Any`, so write the type that you need. `Threads.@spawn` is the same as `@async` here. There is no `Channel{Int}(8)`, `@lock` or `@sync`: use `lock(owned) do` … `end`, and
  call `wait` for every task.
- Random numbers are the same as in Julia for the same seed: `rand()`, `rand(3)`, `rand(1:6)`, `rand(names)`, `rand(UInt32)`, `rand(1:6, 3)` and `Random.seed!(1234)`, without `using Random`. A test always starts with the same numbers.
- A method can start with conditions that are checked as it runs: `requires(count >= 0)` for what it needs, and `provides(result -> result > 0)` for what it guarantees. `declares(!writes, throws(NotFound))` states facts about the method
  that are checked by the compiler or at run time ([the list of the facts](../package/compiler/language.md)). A `!` before a fact means "can not happen". All of them are optional.
- A struct can have a condition that all its values keep: `maintains(List, list -> list.count <= length(list.items))`, a definition of its own next to the struct. A method may break it temporarily. The run
  stops if the condition is false when the method ends, or when the method passes the value to another method. After a `catch` has caught this error, the value is not checked again until a method
  changes it.
- `precompile(peek, (Cell{Any},))`, a definition of its own, names the types for which a method gets code of its own. Calls whose types are only known when the program runs are then faster. It never changes a result, and no program needs it.
- `keeps(!writes, ends)` at the start of a method forbids any code for which the compiler cannot prove these facts. `keeps(area, !writes)` outside a function does the same for every method of
  `area`, including later ones. If your edit breaks such a rule, you get an error: change your code, not the rule. `keeps(condition)` means that conditions may call the method.
- To call a C library, write `ccall((:strlen, LIBC), Csize_t, (Ptr{UInt8},), text)`, where `const LIBC = "libc.so.6"` names the library. `unsafe_load`, `unsafe_store!` and
  `unsafe_string` read and write C memory, and a wrong address stops the run. A test that writes there needs `declares(outside_effect)`.
  `Ref` comes from the library: pass `count = Ref{Cint}(0)` where C expects a `Ptr{Cint}` to write to, and read the value with `count[]`.
  For an address inside an array, use `pointer(items, index)` from the library, and keep the array alive while the address is in use: `GC.@preserve items f(pointer(items, index))`.
- A comment above a definition belongs to it, and the store keeps it.
