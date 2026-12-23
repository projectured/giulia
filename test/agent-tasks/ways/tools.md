# The way of work: the tools of Giulia

The program is in a store of Giulia, and not in files. Giulia is a system for programs that agents change, and its language is a part of Julia. The command
`store/giulia` reads, changes, tests and runs the program. A group of definitions, such as `order.gl`, is what a file is in other projects. The branch
`main` of the store is your result, as it is at the end. Each edit is stored at once.

## The forms of the commands

```
store/giulia list <branch> [<text>] [--in <group>...] [--all]
store/giulia show <branch> [<thing>...] [--numbers]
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
```

- `<thing>` is a name, such as `add_line!`, `'count_lines(Order)'` for one method, or `Order.lines` for a field. `show` also takes a group, such as `order.gl`.
- `<program>` is the number of the program that you read. Each answer has it, and so has the first line of `show main`.
- `set` reads the definitions from its input. A `-` in `merge`, or as the code of `evaluate`, says that the text is in the input.
- A long list in an answer is not complete, and `left_out` says how many entries are missing. With `--all`, you get each one.

## Read

| You want to | Command |
| --- | --- |
| see the groups, or the definitions of a group | `store/giulia list main`, `store/giulia list main --in order.gl` |
| find a text | `store/giulia list main "a text"` |
| read definitions, or a group | `store/giulia show main add_line! Order`, `store/giulia show main order.gl` |
{shop}| read the whole program, 38 KB | `store/giulia show main > all.txt`, and then read the file `all.txt`, because the shell shows only the start of an output of more than 30 KB |
| see who uses a function, a type or a field | `store/giulia uses main add_line!`, `store/giulia uses main Order.lines` |
| see what differs between two branches | `store/giulia compare <branch> main` |

## Change

```
store/giulia set main --from 5 <<'END'
# group order.gl

function count_lines(order::Order)
    return length(order.lines)
end

function test_count_lines()
    return count_lines(make_order(1, "K1", Date(2026, 1, 1))) == 0
end
END
```

- Send whole definitions, as many as you like in one command. A definition with the same name and the same types of the arguments takes the place of the old one. Another one is new, and goes
  to the end of the group that the line `# group` names. A definition that you do not send stays.
- The answer has the errors, and the results of the tests that the edit reaches. So you need no other command after it.
- `store/giulia rename main --from 5 Order.day date` gives a thing another name in all its uses. `store/giulia delete main --from 5 'count_lines(Order)'` removes a thing.
{shop}- For many changes: put the whole program into `all.txt` as above, change this file with any tool, and then `store/giulia set main --from 5 --whole < all.txt`. With `--whole`, a
{shop}  definition that is not in the text is deleted.
{large}- For an edit of many definitions: `store/giulia show main > all.txt` writes the whole program into a file. Change this file with any tool, and then send it with
{large}  `store/giulia set main --from 5 --whole < all.txt`. With `--whole`, a definition that is not in the text is deleted.
- `store/giulia merge <branch> main` brings a branch into `main`. When both changed the same definition, nothing changes, and the answer has both texts under
  `conflicts`. Then send the definitions that must hold: `store/giulia merge <branch> main - <<'END'`. A definition that must go stands as a `<thing>` in the command.

## Test and try

- `store/giulia test main` gives the results of all tests. `store/giulia explain main test_name` says why a test does not pass: the first call that gives another
  result than in the last program where the test passed.
- `store/giulia start main work` starts an instance with the name `work`, which keeps variables as a REPL does. `store/giulia evaluate work 'shop = make_sample_shop()'` runs code in
  it, and the answer has the value, and under `output` what the code printed. For code with many lines, write `store/giulia evaluate work - <<'END'`. The code stops after 10 s, or
  after 60 s with `--time 60` at the end of the command.
- After an edit, `store/giulia update work` gives the instance the new program. The variables stay. It is refused when a variable holds a value of a struct that changed.

## The language

The language is a part of Julia, so not all of Julia works. Write the code as the program does:

- Write `function` … `end` with `return`. An `if` gives no value, and there is no `a ? b : c`. Write `x = x + 1` and not `x += 1`, and `rem(x, y)` and not `x % y`.
- These work as in Julia: tuples and `a, b = pair`, keywords and default values, closures, `try` … `catch` … `finally`, `throw` and `error`, and values in a text, as `"$name: $(count + 1)"` or
  `string(name, ": ", count + 1)`. Give an argument of a closure its type: `(x::Int) -> x + 1`.
- `print(a, b)` and `println(a, b)` write numbers, texts, characters, symbols, `true`, `false` and `nothing`, and no struct or array. The field `output` of `evaluate` and of `explain` has the text. A
  test can print, but the answers of `set` and `test` do not show the text. A `requires` or a `provides` can not print.
- There are no dictionaries, tuples with names, comprehensions, broadcasts, macros and type parameters. A constant is a number, a `Bool`, a character, a symbol or a text.
- Arrays have `T[]`, `[a, b]`, `values[index]`, `values[end]`, `length`, `push!`, `pop!`, `popfirst!` and `copy`, and no `values[2:end]`. There is no `isempty`, `append!`, `sum`, `any`, `map`, `in`,
  `max`, `abs`, `join` and `parse`. A loop is `for value in values` or `for index in 1:length(values)`.
- The program has its own functions for texts in `text.gl`, such as `join_texts` and `make_number_text`.
- A function that calls itself needs a written result type: `function count(x::Int)::Int`.
- A comment above a definition is its documentation.

`store/giulia` without a command prints its help. The files `commands.md` and `language.md` in this folder have all details, and `commands.md` also has the
other commands, such as `branch`, `move`, `bind`, `forget` and `stop`, and the options that you do not need here, such as `--safety`.
