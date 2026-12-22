# The way of work: the tools of Giulia

The program is in a store of Giulia, and not in files. Giulia is a system for programs that agents change, and its language is a part of Julia. The command
`store/giulia` reads, changes, tests and runs the program. A group of definitions, such as `order.gl`, is what a file is in other projects. The branch
`main` of the store is your result, as it is at the end. Each edit is stored at once.

## Read

| You want to | Command |
| --- | --- |
| see the groups, or the definitions of a group | `store/giulia list main`, `store/giulia list main --in order.gl` |
| find a text | `store/giulia list main "a text"` |
| read definitions, or a group | `store/giulia show main add_line! Order`, `store/giulia show main order.gl` |
{shop}| read the whole program, 38 KB | `store/giulia show main > all.txt`, and then read the file `all.txt`, because the shell shows only the start of an output of more than 30 KB |
| see who uses a function, a type or a field | `store/giulia uses main add_line!`, `store/giulia uses main Order.lines` |
| see what differs between two branches | `store/giulia compare <branch> main` |
{large}
{large}A long list in an answer is not complete, and `left_out` says how many entries are missing. With `--all` at the end of the command, you get each one.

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

- `--from` is the number of the program that you read. Each answer has it, and so has the first line of `show main`.
- Send whole definitions, as many as you like in one command. A definition with the same name and the same types of the arguments takes the place of the old one. Another one is new, and goes
  to the end of the group that the line `# group` names. A definition that you do not send stays.
- The answer has the errors, and the results of the tests that the edit reaches. So you need no other command after it.
- `store/giulia rename main --from 5 Order.day date` gives a thing another name in all its uses. `store/giulia delete main --from 5 'count_lines(Order)'` removes a thing.
{shop}- For many changes: put the whole program into `all.txt` as above, change this file with any tool, and then `store/giulia set main --from 5 --whole < all.txt`. With `--whole`, a
{shop}  definition that is not in the text is deleted.
{large}- For an edit of many definitions: `store/giulia show main > all.txt` writes the whole program into a file. Change this file with any tool, and then send it with
{large}  `store/giulia set main --from 5 --whole < all.txt`. With `--whole`, a definition that is not in the text is deleted.
- `store/giulia merge <branch> main` brings a branch into `main`. When both changed the same definition, nothing changes, and the answer has both texts under
  `conflicts`. Then send the definitions that must hold: `store/giulia merge <branch> main - <<'END'`.

## Test and try

- `store/giulia test main` gives the results of all tests. `store/giulia explain main test_name` says why a test does not pass: the first call that gives another
  result than in the last program where the test passed.
- `store/giulia start main work` starts an instance with the name `work`, which keeps variables as a REPL does. `store/giulia evaluate work 'shop = make_sample_shop()'` runs code in
  it, and the answer has the value. For code with many lines, write `store/giulia evaluate work - <<'END'`. The code stops after 10 s, or
  after 60 s with `--time 60` at the end of the command.
- After an edit, `store/giulia update work` gives the instance the new program. The variables stay.

## The language

The language is a part of Julia, so not all of Julia works. Write the code as the program does:

- Write `function` … `end` with `return`. An `if` gives no value. Write `x = x + 1` and not `x += 1`, and `rem(x, y)` and not `x % y`.
- There are no tuples, dictionaries, closures, comprehensions, broadcasts, exceptions, macros and no `…$x…` in a text. A constant is a number, a `Bool`, a character, a symbol or a text.
- Arrays have `T[]`, `[a, b]`, `values[index]`, `length`, `push!`, `pop!` and `copy`. There is no `isempty`, `sum`, `any`, `max`, `abs`, `string` and `println`.
- The program has its own functions for texts in `text.gl`, such as `join_texts` and `make_number_text`.
- A function that calls itself needs a written result type: `function count(x::Int)::Int`.
- A comment above a definition is its documentation.

`store/giulia` without a command prints its help. The files `commands.md` and `language.md` in this folder have all details.
