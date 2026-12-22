# The test results go with a version

> **Status (2026-12-22):** approved by the owner on 2026-12-22, with its proposals 1 to 11 (section 2). No step started. It is the plan of stage 10 of [the roadmap](the-roadmap.md). Steps 1 to 3 need no other plan, and they help one store alone. Step 4 waits for
> step 4 of [the plan of stage 7](a-store-copies-the-versions-of-another-store.md), and step 5 for its step 5.

## 1. The goal

Alice changes the function `round_price` and runs its tests. Bob copies her version and writes `giulia test alice:main`. His store compiles the program and runs
all tests again, although the code is the same and the store of Alice knows the results. This plan answers one question:

**Can the store of Bob use the test results of a store that he trusts, so that he waits for no compile and for no test?**

| What stage 10 of the roadmap asks for | What this plan gives | Step |
|---|---|---|
| `giulia test` for a copied version answers without a compile and without a run of a test | The results come with the copy. | 4 |
| only from a store that the person names | `giulia stores alice results=yes` | 4 |
| the same between two computers with two kinds of processors | The key of a result has no processor in it. | 3 |
| an agent that does not believe a result | `giulia test main --again` | 2 |

**A first measure** on 2026-12-22, with the server in the language on `main` a9a978d. Two stores got one program with 960 functions and 180 small tests through git. A new
store then got the program, and the rows of the test results of another store. It ran on one core of a machine with a load of about 15:

| What the new store has | The first `giulia test` | Blocks compiled | Tests that ran |
|---|---|---|---|
| the program | 6.9 s | 966 | 180 |
| the program and the results | 0.05 s | 0 | 0 |

The rows had 20 kB. The two stores gave the code of all 966 slots the same text, but only 1 of the 966 blocks had the same bytes, because a block has the slot
numbers of its store in it.

## 2. What is decided

The owner and the assistant made the design on 2026-12-22, one question at a time.

| | Decision | Source |
|---|---|---|
| A | **Only the results of tests go with a version. Machine code stays out.** Its bytes do not fit another store or another processor. A compile takes about 10 ms for a function, and at most 893 functions of Giulia changed in one of the last five days. | the owner: "yes, only the results of tests, machine code stays out" |
| B | **A store gives only the results of tests that it ran itself.** So trust goes over one step. | the owner: "yes, a store gives only the results it ran itself" |
| C | **A result counts on each kind of processor,** when the versions of LLVM and of Giulia are equal. | the owner: "I agree" |
| D | **An agent can run a test again although a result is there.** | the owner: "Shouldn't we allow forcing a test if the agent decides?" |

This decision of [the roadmap](the-roadmap.md) also binds this plan: machine code and the results of tests need trust, so they are a layer of their own (14). A person
names each store whose results count.

All other choices are proposals of the assistant. The owner approved them with the plan on 2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| 1 | **The trust is a setting of the other store:** `results=yes`. No store has it before a person writes it. | A setting of a branch. The computer and the server of a store give a result, and not its branch. |
| 2 | **A result keeps the store that ran its test,** and each answer with test results counts them: `"from": {"alice": 175}`. | No word about it. A person then can not see which tests ran on their own computer. |
| 3 | **`results=no` deletes the results that came from this store.** The next `giulia test` runs these tests. | The results stay, and only new ones do not come. A person who lost the trust in a store then still sees its results. |
| 4 | **An own result always holds,** and no result of another store takes its place. When both stores have a result for the same code and the outcomes differ, `giulia copy` names the test under `differ`. | The newest result holds. Also rejected: no word about the difference. It shows a fault of a store, of LLVM or of a declaration, and nothing else finds it without work. |
| 5 | **The version of the run process is the hash of its source files.** `compile.sh` computes it. | The hash of the compiled file, as in a clone today. Two C compilers give two files, so two computers would often share no result. |
| 6 | **A test that reaches a C function with a float in its signature keeps the processor in the key of its result.** Section 3.2 has the reason. | No exception. A result would then not always equal a new one. Also rejected: the processor stays in the key of each test that calls C. Then most tests of an editor get no result from another computer. |
| 7 | **`--again` runs all tests, or those that the command names.** The new result takes the place of the old one, and the answer names each test whose outcome changed. | An option that deletes the results first. The answer could then not compare. Also rejected: an option for the tests of one store. `results=no` does this. |
| 8 | **A result goes to another store as the names of the slots that ran, one hash of their code, and the outcome.** | The texts of the code. The code of 7,878 functions has 42 MB of text. |
| 9 | **An own result keeps the form of today in the store.** A result of another store stays in a table of its own until its first use, and then it becomes a row as each other one. | The hash for all results. Each edit then makes a hash of the code of each function that its tests reached. |
| 10 | **A copy brings the results of the newest version of each branch that it brings,** and not those of old versions. | The results of all versions. Only `giulia explain` reads old ones, and it runs a test when it has no result. |
| 11 | **Only the server in the language gets this plan.** | Both servers. The server in Julia goes away. |

## 3. The design

### 3.1 The things and their new fields

The design starts from the store. The text of a command comes last (section 3.6).

| Thing | New field | Where it is in the store |
|---|---|---|
| another store | whether its results count here | a column of `stores` |
| another store | the number of its newest result that came | a column of `stores` |
| a branch of another store | the version whose results came | a column of its record |
| a result | the store that ran the test, or 0 for this store | a column of `results` |
| a result | a number in the order in which the store got it | a column of `results` |
| a result of another store that nobody used yet | the test, the names of the slots that ran, the hash of their code, the outcome, and the store | a new table `brought_results` |

**New mechanisms** that this plan adds:

1. A run of a test that has a kept result, and the comparison of the two outcomes.
2. A name of a result that is equal in each store.
3. A part of the stream of stage 7 that comes only for a store that asks for it.

### 3.2 When a result holds

A result says: this test ran, these slots ran for it, their code was this, and the test passed or failed. It holds in each program where these slots have
the same code. The store has one more part in the key today, which it calls the machine:

| Part of the machine | Today | With this plan |
|---|---|---|
| the version of LLVM | in the key | in the key. The project knows a fault of LLVM 23 that only 23.1.8 corrects. |
| the code that makes a block out of the output of LLVM | in the key | in the key |
| the run process | in the key; in a clone, as the hash of the compiled file | in the key, as the hash of its source files |
| the name and the features of the processor | in the key | **not in the key,** but for a test that reaches a C function with a float in its signature |

The key of machine code does not change: a block holds only for one kind of processor.

**Why a result holds on another processor.** The compiler never joins two operations with floats and never changes their order, and `sum` has one order on each
processor ([decision 58](../../documentation/design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia)). 1,000 random programs with 6,000 calls gave no
difference between the code for each x86-64 processor and the code for the processor of this machine
([the plan of the executables](a-program-becomes-an-executable.md), part 1 of its proof). Both ran on one processor, so step 1 runs a test on a second one.

**Why C functions with floats are an exception.** The C library selects the code of a function by the features of the processor. A test on 2026-12-22 called the
functions of one file of glibc 2.43 with 2,000,000 values each, one time with all features of the processor and one time without AVX and FMA:

| Function | Values with another last digit |
|---|---|
| `exp` | 1,417 |
| `pow` | 1,370 |
| `sin` | 1,346 |
| `atan` | 441 |
| `log` | 41 |
| `tan` | 13 |

So the declaration that such a function is pure is true on one processor, and not on two. A signature has a float when an argument or the result is a `Float64`, a
`Float32`, or an address of one of them.

**A C library is a part of the code.** The key of a C function has the hash of the file of its library
([decision 9](../../documentation/design/architecture-decisions.md#9-a-library-is-a-definition)), and this stays. When two computers have two versions of the C library, a test
that reaches one of its functions runs again. Step 1 counts these tests.

### 3.3 What a copy brings

```
bob     giulia stores alice results=yes
bob     giulia copy alice

        the request also has:   for each branch of alice, the version whose results bob has, and the number of the newest result that came
        the answer also has:    each result that holds in the newest version of a branch, and that did not come before
```

- **A result did not come before** when its number is larger than that of the request, or when it does not hold in the version that the request names. The second
  case is a result that Alice got in a branch that she does not share, before she merged this branch.
- **Only own results** are in the answer (decision B), and only results that hold in a version that the answer or an earlier one brought. So a result says nothing
  about a branch that is not shared.
- **The name of a result** is a hash of the machine, and then of each slot that ran: its name and the hash of its code. The names stand in the order of their
  text. The rows of today have the order of the numbers of the store, which differs between two stores.
- **The store that gets a result can not check its outcome.** It can check that the result belongs to its program: the hash fits only when Bob's compiler gives the
  same code. A result that does not fit is never used, and `collect` deletes it.
- **A store without `results=yes`** does not ask, so nothing comes. A stream with results that nobody asked for is refused.

### 3.4 The first use

`giulia test` looks for an own result first, as today. When there is none, it reads the rows of `brought_results` for this test, makes the hash of the code of the
named slots, and compares. A row that fits becomes a row of `results` with its store. When no row fits, the test runs, and its result is an own one.

- **The compiler still checks the program,** and writes the text of each function. For 7,878 functions this took 5.8 s on one core. LLVM does not run.
- **An edit of Bob** uses these results as his own: the tests that his edit does not reach keep them. A test that his edit reaches runs here.
- **The first run of the program** compiles all that it reaches, because machine code stays out (decision A).
- **`collect`** keeps a result that holds for a test of a branch, as today, and also one that holds for a test of the newest version of a branch of another store.

### 3.5 A test runs again

```
$ giulia test main --again 'test_round_price()'
{"passed": 0, "changed": [{"test": "test_round_price()", "before": "passed", "from": "alice", "now": "failed"}], "problems": [...], ...}
```

- **When an agent uses it.** It does not believe a result, a declaration of a C function can be wrong, or a test gives two outcomes.
- **The new result holds,** and it is an own one. An outcome that is not `passed` or `failed`, such as a time limit, is not kept today. Then the old result goes away
  too, and the answer names the change.
- **`changed` is a fault, and not a normal answer.** The same code gave two outcomes on one kind of machine. The answer names the store of the old result, so
  the agent knows where to look.
- **It compiles only what is missing.** The machine code of a store is always its own.

### 3.6 The commands

| Command | What it does |
|---|---|
| `giulia test <branch> --again [<test>...]` | runs all tests, or the named ones, also when there is a result |
| `giulia stores <store> results=yes` | the next copy brings the results of this store |
| `giulia stores <store> results=no` | deletes the results of this store, and brings no more |
| `giulia stores` | also shows this setting, and how many results of each store are here |
| `giulia copy <store>` | also says how many results came, and names under `differ` each test with another outcome in the two stores |

### 3.7 The common program of a team

- **The store of the team** runs the tests of each move ([the plan of stage 8](a-team-has-a-common-program.md)). So it can give a member all results of the common
  program, and the member trusts one store.
- **When the store of the team has `results=yes` for a member,** a move is faster, and `no-worse` and `all-pass` accept these results. Each other member then does not get
  them, and runs these tests. The setup guide says this, and it recommends that the store of a team accepts no results.

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the design stops the plan
and asks the owner.

- [ ] **Step 1: the probe.** It changes no server. It has three parts, in the folder `probe/`.
  1. *Another processor.* 1,000 random programs with 6,000 calls run on this computer and on a runner of GitHub, which has a processor of Intel. Each call
     writes its outcome and the bits of its result, and the two lists are compared.
  2. *The size and the time.* Two stores with a program of 10,000 functions and 2,000 tests, where some tests reach 1,000 functions. Measure the bytes of the results in
     a stream, the hash of the code texts in the language, and the first `giulia test`.
  3. *The C functions.* In the compiler, the server and the library of Giulia, and in the converted parts of the editor that exist by then, count the functions that reach a C
     function, and those that reach one with a float.

  *Done when* this plan has the numbers of the measures 1 to 5 of section 5, and the owner saw what the probe found. The probe stops the plan when a program without a
  C function gives two results on two processors.
- [ ] **Step 2: a test runs again.** Section 3.5: `--again`, and `changed` in the answer.
  *Done when* a store in which a test writes a wrong outcome into the table `results` finds it with `--again`, names it, and has the right one after it. Without a wrong row, 10,000
  random edits with `--again` after each one give no `changed`.
- [ ] **Step 3: the key of a result.** Section 3.2: the processor, the C functions with a float, and the version of the run process in `compile.sh`.
  *Done when* a store that moves to a computer with another processor compiles for this processor, and runs only the tests that reach a C function with a float. Two run processes of
  two C compilers have one version, and a change of one source file gives another version.
- [ ] **Step 4: the results in a copy.** Sections 3.1, 3.3, 3.4 and 3.6: the setting, the stream, the table `brought_results`, `from`, `differ`, and `collect`.
  *Done when* the sentence of stage 10 of the roadmap holds between two folders: `giulia test` answers for a copied version without a compile and without a run of a test, when the setting is
  `yes`. With `no`, no result comes. With three stores, no result goes over two steps. A second copy with nothing new brings no result. A result of a merged branch
  that was hidden before comes. A stream with one changed byte is refused.
  *Needs* step 4 of [the plan of stage 7](a-store-copies-the-versions-of-another-store.md).
- [ ] **Step 5: the proof and the measures.** Section 5, and the documents.
  *Done when* the comparison `copies` with results has no difference in 10,000 random steps, the sentence of step 4 holds between two containers with two run processes of two C compilers,
  and the measures hold.
  *Needs* step 5 of the plan of stage 7.

## 5. The proof and the measures

**The proof.** The random comparison `copies` of the plan of stage 7 gets the settings of this plan. Some stores make random edits, merge, copy, change `results`, and run `collect`. After
each step, four things must hold:

1. each kept result of each store equals a new run of the test (`--again` gives no `changed`);
2. each result names the store that ran it, and this store has the setting `yes`;
3. after a copy with `yes`, `giulia test` of the copied branch runs only tests without a kept result in the other store, tests that the other store did not run itself, and
   tests that section 3.2 excludes;
4. a store without the setting has the rows that it had before the copy.

**The measures.** The limits are proposals of the assistant. Each time is the median of 20 runs on a machine with a load below 2, with a program of 10,000 functions and 2,000
tests.

| | Measure | Limit |
|---|---|---|
| 1 | calls of random programs without a C function that give another result on the second processor | 0 of 6,000 |
| 2 | the bytes of the results of one test in a stream, median | 200 |
| 3 | the time that the results add to a copy after one edit | 10 ms |
| 4 | the time that the results add to the check of the compiler in the first `giulia test` | 1 s |
| 5 | the tests of the compiler and of the server that reach a C function | no limit; the plan gets the number |
| 6 | the time that this plan adds to an edit of one function | 1 ms |
| 7 | differences in 10,000 random steps of `copies` | 0 |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 6. What changes in other plans and documents

- **[The roadmap](the-roadmap.md):** section 5.10 says that two stores give one program the same bytes. This holds only for a seed, so the section changes. Stage 10 brings no machine
  code, and its "Done when" loses the sentence about a block. Section 7 says that steps 1 to 3 need no other plan.
- **[The plan of stage 7](a-store-copies-the-versions-of-another-store.md):** its stream gets one more kind of a row, and its request two more fields for each branch and store.
- **[The plan of stage 8](a-team-has-a-common-program.md):** nothing changes. A move accepts each kept result, as each command does.
- **Decision [14](../../documentation/design/architecture-decisions.md#14-a-test-result-depends-only-on-the-code)** gets the parts of section 3.2.
- **The documents:** [store.md](../../documentation/package/server/store.md), [server.md](../../documentation/package/server/server.md),
  [runtime.md](../../documentation/package/runtime/runtime.md), [command-reference.md](../../documentation/guide/command-reference.md),
  [agent-tools.md](../../documentation/design/agent-tools.md), and the setup guide.

## 7. Risks

- **A wrong result of another store.** Bob sees "passed", and the test fails on his computer. `from` shows which results came from where, `--again` finds it, and `results=no` removes
  all of them.
- **A fault of LLVM for one kind of processor.** The test passes on the computer of Alice, and the code of Bob is wrong. No result shows this, and today each store would find it by itself.
- **A C function without a float can depend on the processor too.** The rule of section 3.2 does not find it. The declaration says that the result depends only on the arguments, and a person
  answers for it.
- **Two computers with two versions of the C library share few results of an editor,** because many of its tests reach a C function. Part 3 of the probe gives the number.
- **One test without a result can compile much.** It compiles all that it reaches. A test that calls a C function without the pure declaration has no kept result, so it runs in
  each store.
- **The time limit and the stack.** A test passes on a fast processor and reaches its limit on a slow one. The result of Alice then says "passed" for Bob. This is the meaning of a result: it
  speaks of the code, and not of the computer.
- **A test that reads a file.** Today it runs each time, so it has no result to give. With step 3 of [plan E](a-program-has-tasks-files-and-processes.md), its files are inputs of its result
  ([decision 62](../../documentation/design/architecture-decisions.md#62-a-file-that-a-test-reads-is-an-input-of-its-result)). A copy then brings the paths and the hashes with the result, and
  the store of Bob compares them with his files before it uses the result.

## 8. Not in this plan

- **Machine code between two stores** (decision A). A first run of a program of 10,000 functions needs about 100 s on one core. If this becomes a problem, it is a stage of its own.
- **The answers of the compiler between two stores.** The check of a copied version stays the work of each store.
- **Results over more than one step** (decision B). The store of each result is a field, so a later plan can add them without a change of old rows.
- **A random check of results that came.** `differ` finds a difference where both stores ran a test. An agent uses `--again` for the others.
- **The public** (decision 17 of the roadmap).
