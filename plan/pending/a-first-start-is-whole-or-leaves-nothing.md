# A first start is whole, or it leaves nothing

> **Status (2026-12-24):** in work on the branch `first-start-is-whole`. The owner agreed on 2026-12-24 to the form of section 3, on a local branch. The land and the push need the word of the
> owner.

## 1. The fault

A server gets the branch `server` in the first start of a clone, and the branch `tools` in the first `start` of an instance. A person who presses Ctrl-C in the first seconds has a store that
never starts again:

```
./giulia start store        # Ctrl-C after one second
./giulia start store
    today:    the program has no make_state()
              the server can not run: the server of the clone can not be made
    expected: The server is ready.
```

The same fault in the branch `tools` makes each later instance fail:

```
giulia start main a         # the process of the request ends with a signal
giulia start main c
    today:    the branch tools has not exactly one get_program      (and the instance c runs, without the variable `program`)
    expected: {"instance": "c", ...}
```

Two agents that start the first two instances of a store at the same moment get this error too, and nobody stopped anything.

## 2. The cause

`set_branch_from_files!` makes the branch with an empty program in one write, and an edit fills it in a later write. The edit takes from 0.1 to some seconds. A process that ends between the two
leaves the empty branch. Each later start finds a branch with this name, and takes it as a complete one.

## 3. The form

1. **A new store:** the branches `server` and `tools` become visible only together with their complete program. The program is made in memory, from the empty program, and one write stores the
   program and the branch. When another request made the branch in the meantime, this request takes that one.
2. **A store that has the empty branch `tools`:** the error of `start` names the way out, `giulia delete-branch tools`.
3. **A store that has the empty branch `server`:** no command reaches it, because the server does not start. So the next start fills the branch, and it writes a line that says so.
4. **A `start` that fails leaves no instance.** The request looks for the tools before it starts the process of the instance. When the first request of the instance fails, the instance ends.

| Rejected | Why |
|---|---|
| Each start fills an empty branch `tools`. | An agent can change this branch, also to an empty one, and a command can delete it. The error with the command is enough. |
| A lock beside the write. | The write of the store already has one. Two first starts make the same program two times, one time in the life of a store. |

**Found during the work:**

- When two first starts write at the same moment, the second one ended with `a fault in the server: the store: UNIQUE constraint failed: branches.name`. Now it takes the branch of the first one.
- A wrong syntax in a file of the clone is refused, and it left the empty branch too. So the start failed also after the repair of the file.
- An error in a function, such as an unknown name, does not refuse the edit. The store then has the complete program with the error, and each later start names this error, also after the
  repair of the file, because a store with the branch `server` reads nothing from the clone (decision 82). This plan does not change it. The debugging guide says to start with a new store.
- An agent that leaves after the process of the instance started, and before its first request ended, leaves an instance without the variable `program`. `giulia stop` ends it. The test "an
  agent that leaves during a start or a copy leaves a whole instance or none" allows this.

## 4. The steps

1. [x] Tests that fail now: a first start of a clone that is stopped, and one that is refused; a first `start` that is stopped; two first starts at the same moment; both old empty branches; a
   `start` that fails. They are in [CloneErrorTest.jl](../../test/CloneErrorTest.jl), [CollectTest.jl](../../test/CollectTest.jl) and [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl).
2. [x] The change in [Seed.gl](../../server/Seed.gl), [Tools.gl](../../server/Tools.gl) and [Instance.gl](../../server/Instance.gl).
3. [x] The documents: [seed.md](../../documentation/package/server/seed.md), [the debugging guide](../../documentation/guide/debugging-guide.md),
   [agent-tools.md](../../documentation/design/agent-tools.md), and decisions 82 and 87.
4. [ ] The test files that the change reaches, then all of them. A changed server needs a new seed, which comes with the land.
   - All test files pass, except `KeptAnswerTest`, which did not run, and `CloneTest`: its 10 checks pass, but it needs 111 % of its limit with the old seed.
   - The comparisons `collect` (6 rounds) and `servers` (2 rounds) have no difference. The comparison `instances` needs a job of 6 GB, and did not run.
   - The whole server of a clone starts again after an end of its first start at 1, 2 and 6 seconds.
