# The guide for an agent

> **Kind:** procedure · **For:** user · **Status:** current · **Stands on:** [setup-guide.md](setup-guide.md), [command-reference.md](command-reference.md), [language.md](../package/compiler/language.md)

You are an agent that writes a program with Giulia. This guide says how to read, change, test and merge the program, and what the language does not have.
[command-reference.md](command-reference.md) has each command, and [language.md](../package/compiler/language.md) has the whole language. Search them for one point, and do not read them as a whole.

The program is in a store, and not in files. The command `store/giulia` reads and changes it. The language is a part of Julia. A group of definitions, such as `cart.gl`,
is what a file is in other projects. A branch of the store is a version of the program, and it is no branch of git.

## The cycle

1. Work in a branch of your own. The examples call it `agent-a`. If it does not exist, `store/giulia branch agent-a main` makes it.
2. Read what you need with `list`, `show` and `uses`.
3. Send whole definitions with `set`. The answer has the errors, and the results of the tests that the edit reaches. So you need no other command to test.
4. If a test fails, ask `explain`.
5. When all tests pass, `store/giulia merge main agent-a` brings the newer work of others into your branch. Look at the tests in the answer.
6. `store/giulia merge agent-a main --message "why you made this change"` brings your work into `main`. When the answer has `refused`, a test or a definition is
   broken, and `main` did not change. Do step 5 again, repair it in your branch, and send the merge again.

Leave the branches `server` and `tools` as they are. When a command says that no server has the store open, ask the person to start it.

## The commands

```
store/giulia branches
store/giulia branch <new branch> <branch>
store/giulia list <branch> [<text>] [--in <group>...] [--all]
store/giulia show <branch> [<thing>...]
store/giulia uses <branch> <thing>... [--in <group>...] [--all]
store/giulia compare <branch> <branch> [--all]
store/giulia set <branch> --from <program> [<group>] [--whole] [--all]
store/giulia rename <branch> --from <program> <thing> <name> [--all]
store/giulia delete <branch> --from <program> <thing> [--all]
store/giulia merge <from> <into> [<thing>...] [-] [--all]
store/giulia merge <from> <into> [<thing>...] --only <definition>... [--with-used] [--replace] [-] [--all]
store/giulia test <branch> [--all]
store/giulia test <branch> --again [<test>...] [--all]
store/giulia explain <branch> <test>
store/giulia start <branch> <name>
store/giulia evaluate <name> <code> [--time <seconds>]
store/giulia update <name> [--branch <branch>]
store/giulia stop <name>
```

- `<thing>` is a name, such as `get_total`, `'get_total(Vector{Item})'` for one method, or `Item.price` for a field. `show` also takes a group, such as `cart.gl`.
- `<program>` is the number of the program in which you read the text. Each answer has it, and so has the first line of `show agent-a`. The numbers of a branch can skip, so
  take the number from the last answer and do not count.
- `set` reads the definitions from its input. A `-` in `merge`, or as the code of `evaluate`, says that the text is in the input.
- An answer is JSON. A long list in it is not complete, and `left_out` says how many entries are missing. With `--all`, you get each one.

## Read

| You want to | Command |
| --- | --- |
| see the groups, or the definitions of a group | `store/giulia list agent-a`, `store/giulia list agent-a --in cart.gl` |
| find a text | `store/giulia list agent-a "a text"` |
| read definitions, or a group | `store/giulia show agent-a get_total Item`, `store/giulia show agent-a cart.gl` |
| read a small program as a whole | `store/giulia show agent-a > all.txt`, and then read the file, because a shell can cut a long output |
| see who uses a function, a type or a field | `store/giulia uses agent-a get_total`, `store/giulia uses agent-a Item.price` |
| see what differs between two branches | `store/giulia compare main agent-a` |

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

- Send as many definitions as you like in one command. A definition with the same name and the same types of the arguments takes the place of the old one. Another one is new,
  and goes to the end of the group that the line `# group` names. A definition that you do not send stays.
- `store/giulia rename agent-a --from 6 Item.count pieces` gives a thing another name in all its uses. `store/giulia delete agent-a --from 6 'count_items(Vector{Item})'` removes
  a thing.
- For an edit of many definitions, `store/giulia show agent-a > all.txt` writes the whole program into a file. Change this file with any tool, and then send it with
  `store/giulia set agent-a --from 6 --whole < all.txt`. With `--whole`, a definition that is not in the text is deleted.
- When two branches changed the same definition, a merge changes nothing, and the answer has both texts under `conflicts`. Then send the definitions that must hold:
  `store/giulia merge agent-a main - <<'END'`. A definition that must go stands as a `<thing>` in the command.

## Test and try

- A function whose name starts with `test_`, and that has no argument, is a test. It passes when it gives `true`.
- `store/giulia test agent-a` gives the results of all tests. `store/giulia explain agent-a test_get_total` says why a test does not pass: the first call that gives another
  result than in the last program where the test passed.
- `store/giulia start agent-a work` starts an instance with the name `work`, which keeps variables as a REPL does. `store/giulia evaluate work 'items = make_sample_cart()'` runs
  code in it, and the answer has the value. For code with many lines, write `store/giulia evaluate work - <<'END'`. The code stops after 10 s, or after 60 s with `--time 60`
  at the end of the command. The answer has the text that the code prints in the field `output`.
- After an edit, `store/giulia update work` gives the instance the new program. The variables stay. The update is refused when a variable holds a value of a struct that changed.
  `store/giulia stop work` ends the instance.

## The language

The language is a part of Julia, so not all of Julia works. An error names the form that the language wants.

- Write `function` … `end` with `return`. There is no `f(x) = …`, and the last value is no result without `return`. An `if` gives no value, and there is no `a ? b : c`.
- Write `x = x + 1` and not `x += 1`. Compare two values at a time.
- `x ÷ y` is `div(x, y)`, and `x % y` is `rem(x, y)`. The store shows the sign, also when you wrote the name. Write `UInt8(x & 255)` and not `x % UInt8`.
- `!test`, `f ∘ g` and `x |> f` come from the library. Write `f(x)` and not `x |> f` or `(f ∘ g)(x)`: it is faster, and the compiler knows its type.
- `item in items`, `isempty`, `any`, `foreach`, `findfirst`, `filter!`, `argmax`, `first`, `last`, `append!`, `pushfirst!`, `reverse`, `resize!`, `empty!` and `sort!` of an array come from the library, and so do `something` and `==(x)`. `for place in eachindex(items)` goes through the places of an array.
- These also come from the library: `sort`, `sortperm`, `filter`, `count`, `sum`, `maximum`, `minimum`, `foldl`, `foldr`, `reduce`, `unique`, `findall`, `findnext`, `findlast`, `insert!`, `deleteat!`, `vcat`, `fill`, `zeros`, `ones` and `ntuple`. For texts: `strip`, `chop`, `chopprefix`, `replace`, `findfirst` and `uppercasefirst`. The result of `sum`, `foldl`, `foldr` and `reduce` is open, so write its type: `sum(sizes)::Int`. A type is no function in such a call: write `foldr((step, rest) -> Path(step, rest), steps)`.
- `Dict{K,V}()`, `Set{T}()`, `IdDict{K,V}()` and `IdSet{T}()` come from the library, with the functions of Julia. They keep the order of the new keys. A loop can remove keys, and after a new key its next step throws. `Dict("a" => 1)` takes one entry. For more entries, write `Dict(["a" => 1, "b" => 2])`, or fill it in a loop, because there is no `Dict(k => v for …)` yet.
- `get(tiles, key, nothing)` gives a `Tile` or `nothing`. For a variable that takes values of other types too, write the default as a function: `tile = get(() -> nothing, tiles, key)` has the type `Any`.
- Give each argument its type, also in a closure: `(x::Int) -> x + 1`. An argument without a type has the type `Any`. `x + 1` then works as in
  Julia, but the compiler can not find a wrong type, so the error comes only when a test runs.
- A function that calls itself needs a written result type: `function count(x::Int)::Int`.
- The top level holds only structs, abstract types, functions and constants. A constant is a number, a `Bool`, a character, a symbol or a text, and no computed value.
- These work as in Julia: tuples and `a, b = pair`, tuples with names, keywords and default values, `items::Int...` in a method and `f(items...)` in a call, abstract types, methods, closures, `try` … `catch` … `finally`, `throw` and
  `error`, and `1.5 + 1`.
- `draw(text; options...)` takes the keywords from a tuple with names. In a method, `options...` as the last keyword takes each other keyword, and the body can only hand it on, as in the same call.
- `Val(:dark)` selects a method with the argument `::Val{:dark}`. The value is a symbol, a whole number or a `Bool`.
- A type is a value, also `Box` without its braces and `Union{Nothing,Int}`. A field or an argument that holds each of them has the type `Type`.
- A struct can be a function, as in Julia: with `function (limit::AtLeast)(value::Int)` … `end`, `limit(5)` calls this method. A command names it `"(::AtLeast)(Int)"`.
- A struct and a method can have type parameters, as in Julia: `struct Box{T}` with a field `value::T`, and `function get_first(values::Vector{T}) where {T}` … `end`. With a value of the type `Any`,
  the call selects the method when the program runs. The compiler refuses a few of these calls, and its error says so.
- There are no comprehensions, broadcasts, macros, modules and `using`.
- Arrays have `T[]`, `[a, b]`, `values[index]`, `values[end]`, `length`, `push!`, `pop!`, `popfirst!` and `copy`. `values[2:end]` makes a new array with the library. A loop is `for value in values`,
  `for index in 1:length(values)`, `for (index, value) in enumerate(values)`, `for (value, other) in zip(values, others)` or `while`. There is no `map` of an array.
- Make a text with `"$name: $(count + 1)"` or `string(name, ": ", count + 1)`, and not with `*`. `ncodeunits(text)` is the count of its bytes, and `length(text)` is the count of its characters.
  `String(name)` of a symbol comes from the library.
- Read a number with `parse(Int, text)`, which throws for a wrong text, or with `tryparse(Int, text)`, which gives `nothing` then. Both also take the other types of numbers, and no `base`.
- `print` and `println` write each value as Julia does, also an array, a tuple and a struct. `function Base.show(io::IO, item::Item)` … `end` changes the print of your struct. A call of them is a statement of its own, and there is no `println(stderr, …)`.
  In a test, the answer of `set` does not show the text. `explain` shows it for a test that does not pass, and `evaluate` for each call.
- The library has `isempty`, `startswith`, `endswith`, `occursin`, `join`, `repeat`, `lowercase`, `uppercase`, `lpad` and `rpad` for texts, and `max`, `min`, `clamp`, `abs`, `sign`,
  `mod`, `floor` and `ceil` for numbers. When `store/giulia list agent-a` shows no group `library/text.gl`, two commands bring it. Here `<giulia>` is the clone of Giulia, which has this guide:
  `store/giulia load <giulia>/library library`, and then `store/giulia merge library agent-a`.
- `split(text, ',')` takes one character, and no text. It gives parts of the type `SubString{String}`. The functions for texts take a part too, as in `lowercase(part)`; only `parse`, `tryparse` and `*` need `String(part)`. `strip`, `replace` and
  `findfirst` work as in Julia, without regular expressions.
- Files work as in Julia, with the library: `read(path, String)`, `readlines(path)`, `write(path, text)`, `readdir(path)`, `isfile(path)`, `isdir(path)`, `mkpath(path)`, `cp`, `mv` and `rm`, and
  `joinpath`, `dirname`, `basename` and `splitext` for the names. `open(path, "w") do file` … `end` keeps a file open for `println(file, text)`, and `open(path)` for `readline(file)` and `eof(file)`. There is no `cd`.
- A test has an empty folder of its own, and `mktempdir()` gives a new folder in it. A change of a file in another place ends the test. A test can read each file of the machine, and it runs again when
  this file changes ([the files of a test](../package/library/library.md#the-files-of-a-test)).
- Tasks work as in Julia, on one thread: `task = @async load(path)`, `wait(task)`, `fetch(task)::Shop`, `yield()` and `sleep(0.5)`. A test has a clock of its own, so a `sleep` in it takes no time. The library has `ReentrantLock`, `Event`, `Timer` and
  `Channel(8)`. A `fetch` and a `take!` give the type `Any`, so write the type that you need. There is no `Channel{Int}(8)`, `@lock`, `@sync` and `@spawn`: write `lock(owned) do` … `end`, and
  a `wait` for each task.
- Random numbers are those of Julia for the same seed: `rand()`, `rand(3)`, `rand(1:6)`, `rand(names)`, `rand(1:6, 3)` and `Random.seed!(1234)`, without `using Random`. A test always starts with the same numbers.
- A method can start with what it needs and gives, which a run checks: `requires(count >= 0)` and `provides(result -> result > 0)`. `declares(makes_nothing)` says a fact about the method
  that the compiler or a run checks ([the list of the facts](../package/compiler/language.md)). No method needs one of them.
- A struct can have a condition that each value of it keeps: `maintains(List, list -> list.count <= length(list.items))`, as a definition of its own beside the struct. A method can break it between two of its
  steps. A run ends when it is false at the end of the method, or when the method gives the value to another method before. After a `catch` took this error, the run says nothing more about the value until a method
  changes it again.
- `precompile(peek, (Cell{Any},))`, as a definition of its own, names the types for which a method has a code of its own. Calls whose types only the run knows are then faster. It changes no result, and no program needs it.
- `keeps(reads_only, ends)` at the start of a method forbids each code for which the compiler can not show these facts. `keeps(area, reads_only)` outside of a function says it for each method of
  `area`, also for a later one. Then an edit that breaks the set is an error: change the code, and not the set. `keeps(condition)` says that each condition can call the method.
- A program calls a C library with `ccall((:strlen, LIBC), Csize_t, (Ptr{UInt8},), text)`, where `const LIBC = "libc.so.6"` names the library. `unsafe_load`, `unsafe_store!` and
  `unsafe_string` read and write the memory of C, and a wrong address ends the run. A test that writes there needs `declares(outside_effect)`.
  `Ref` belongs to the library: C writes into `count = Ref{Cint}(0)` where it needs a `Ptr{Cint}`, and `count[]` reads it.
- A comment above a definition is its documentation, and a text above it is an error.
