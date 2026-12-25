# A command tells the truth beside another one: four faults of the server

> **Status (2026-12-24):** complete. The owner approved the repair of four faults of `main` and its land on 2026-12-24. The design of
> each section is a proposal of the assistant.

## 1. The goal

An adversarial test found four faults. In each one, the answer of a command is wrong or hides something, although the program of the agent is good or has one
error of its own.

| | Fault | What the agent sees today | What it must see |
|---|---|---|---|
| 1 | `giulia collect` beside a `start` or an `update` of an instance | The instance loses its program, and each later `collect` fails until the instance ends. | The instance keeps its program and its variables, and `collect` works. |
| 2 | a method with an argument `::Type{Int}` that calls itself | `a fault in the server: the index 1 is outside …`, and the edit is lost | `the type Type{Int} is not in the language yet`, and the edit is in the store |
| 3 | one function whose machine code can not be made | No test of the branch has a result. | The answer names this function. Only the tests that reach it have no result, and the good machine code stays. |
| 4 | Windows line ends, or a wrong name in the line `# group` | `the first comment belongs to a group; …` | Windows line ends work. For a wrong name, the text says that the name is wrong. |

## 2. Fault 1: what `collect` knows about the instances

### 2.1 The cause

`collect` deletes each program that nobody needs. Only an instance itself knows its program, so `collect` asks each one. It must ask before its transaction,
because an instance can wait for the store. Between the question and the end of the transaction, an instance can get another program:

```
collect                                  start or update
asks each instance for its program
                                         stores the program M for the instance
                                         gives M to the instance
deletes each program that is not in
its list, also M
```

### 2.2 The design

A request that gives a program to an instance says so in the store, before the instance has the program.

1. **A row in `kept`** with the reason `instance`. The table `kept` already has each program that `collect` must keep for another reason than a branch. `start`
   and `update` write the row in the transaction that finds or stores the program. `copy-instance` and `exchange-instances` write it before the copy or the change of
   names, because `collect` can miss an instance that has another name than a moment before.
2. **A shared lock of the folder `instances`,** which such a request holds from before its row until its end. The system ends the lock with the process, so a
   request that dies leaves no lock.
3. **`collect` deletes the rows of the requests that ended.** It takes the lock of the folder alone and does not wait for it. When it gets the lock, no such request
   runs, so each instance has its program and can say it. Then `collect` holds the shared lock too, until its end, so no other `collect` deletes a newer row.
4. **`collect` asks the instances, and adds the programs of the rows.** In its transaction it reads the rows again. When a program came that its list does not have, or when
   another `collect` ended meanwhile, it cancels the transaction and begins again.

Why this is right: let an instance have the program M at the end of a `collect`. Either the request that gave M ended before `collect` had the shared lock. Then the instance had M
under its name before the question, and the answer has M. Or it ended later. Then nobody deleted its row, and the transaction sees it.

| Rejected | Why |
|---|---|
| The question to the instances goes into the transaction. | An instance that waits for the store and `collect` then wait for each other, and an instance that did not start yet can say nothing. |
| A row with the number of the process of the instance | The backup of an instance takes its place after a request that failed, and it is another process. |
| A row with the number of the process of the request | After a start of the machine, another process can have the number for a long time, and the program would stay. |

**What does not change:** the commands, their answers and their refusals. `collect` is still refused while an instance runs a request. A store with such rows works
with an older server too: it keeps the programs, and it never deletes the rows.

**What it costs:** one short transaction for each `start`, `copy-instance` and `exchange-instances`. `update` mostly has this transaction today.

### 2.3 The program can go away before the row

`start` and `update` read the program of the branch, and make the merge with the tools from it. This can take long. When the branch moves and a `collect` ends meanwhile, this
program is gone. So the request reads the program of the branch again when it begins again.

`update` also reads the descriptions of the changed types from the program. When a `collect` ends between two of its transactions, a description can look as if it were
not there. So `update` looks at the count of the collects before it sends something to the instance, and begins again when the count changed.

## 3. Fault 2: a call of a method with an argument `::Type{Int}`

### 3.1 The cause

The method itself has the right error. The fault comes from its call:

```julia
function count_down(type::Type{Int}, count::Int)::Int     # the error stands here
    return count == 0 ? 0 : count_down(type, count - 1)
end

function test_count()
    return count_down(Int, 1) == 0                        # the compiler stops here
end
```

A call takes the type that it gives from the result type of the method. For a method with a written result type, this answer comes from the text alone. So the call looks good, and the
compiler writes its code. The code needs the layout of `Type{Int}`, and there is none. The call of itself has nothing to do with it: such a method needs a written result type, and this alone
gives the fault. A method without a result, whose calls give `nothing`, has the same fault.

### 3.2 The design

A method with an argument that has no layout gives no result type. Then each call of it is blocked by the method, as it is by a method with another error.

## 4. Fault 3: one function without machine code

### 4.1 The cause

A request compiles the functions in some copies of itself, one for each processor. A copy writes all its blocks at its end. When one function ends the copy, all its blocks are lost, the request
does not know which function it was, and it gives up all others too.

### 4.2 The design

The owner approved the answer: it names the function, only the tests that reach it have no result, and the good machine code stays.

1. **A copy writes each block when it is ready.** So the first function without a block is the one with the fault. A new copy compiles the functions after it.
2. **The good blocks go into the store** before the request looks at the fault.
3. **A test that reaches a function without machine code goes to `blocked`,** with the function in `error_in`. The other tests run. The answer starts with the field `error`.
4. **The setting `tests` of a branch does not hold** when such a test exists, because nobody knows its outcome.
5. **The server in Julia** gives the same answer. It compiles each function apart and knows the function with the fault already.

The other requests that need machine code, such as `start` and `build`, still end with the fault, because they need all functions. The good blocks stay for them too.

## 5. Fault 4: the line `# group`

The language reads the sign of a Windows line end (the byte 13) as a space, but the line `# group motion.gl` does not. So this line becomes a comment of the
program. The line must read it as a space too, and the kept comments must have no such sign at their ends.

A first line `# group motion` with a wrong name is a comment for the server. The refusal of this comment must say that `motion` is no name of a group. Directly above a definition, the
line stays a comment of this definition, because `# group theory needs this order` is a usual comment.

A right line with a space in front of it, such as in a text that an agent copies from a list, is refused too, and the error names the space. `read_text!` has the condition that a text without edits has an
error, so no agent gets a good answer for a text that the server did not take.

## 6. The steps

Each step has a test that fails before the repair, and the documents in the same commit.

1. [x] Fault 1. The tests also show that a request that dies leaves a row that the next `collect` deletes, and that `collect` never waits for the lock.
2. [x] Fault 2. The test has seven forms of such a method, in both servers.
3. [x] Fault 3, in both servers.
4. [x] Fault 4.
5. [x] The seed and the exact measures. GitHub runs all test files and the 41 random comparisons before the land.

Step 5 is one run for the whole entry, which has parts of other branches:

- `union-check`: each type of a union is checked, so the errors do not depend on the random numbers of the types. It is merged.
- `print-repair-on-tuples`: a call of `print` as a value that only Julia takes ends the run, and a stronger comparison `collect`. It is merged.
- `plain-print`: a print and a text go through their parts one time. It is merged, and the row of the towers of Hanoi in the exact measures gets a new record.
- `red-commits-stay-out`: a branch with the commits of a red entry does not enter the land queue again by itself. It is merged.
- `missing-errors`: the answer of an edit has the errors and the warnings of an exact code also when another definition with an error blocks its caller. It is merged.
- The message for the symbol of a sign, such as `:(=)`: the reader named a value that is missing. It is repaired, and the comparison `reader` has no exception for it.

## 7. What stays open

- **The edit says nothing about a function without machine code.** The first word comes at `test`. An example is a method that writes a field of a struct with `maintains` and then calls a closure of its own. The
  check gives this closure no error, and the engine gives it no code. The rule "a function that a method calls and that has no code is an error at the edit" would show it. The owner wants this rule, and it has [a plan of its own](../pending/an-edit-names-a-function-without-code.md).
- **An update of a program of `giulia run` beside a `collect`** can get a refusal with a fault, and nobody tries it again until the branch moves.
- **A wrong `# group` line in the middle of a text** becomes the comment of the definition below it, without an error.
- **A right `# group` line with a space in front of it, directly above a definition,** becomes its comment too. `show` then prints this comment as the line of a group, so a later `set` of this text moves the
  definition into that group. The same happens without a space: with two such lines directly after each other, or with a comment line directly before one, the second line is a comment. `save` and `load` keep
  the program.
