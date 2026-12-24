# The test results go with a version

> **Status (2026-12-22):** approved by the owner on 2026-12-22, with its proposals 1 to 11 (section 2). Step 1, the probe, is done on 2026-12-22. Section 9 has its
> results. The owner approved six corrections on the same day ([section 9.4](#94-what-the-results-mean-for-the-next-steps)), and sections 2 to 7 have them. Steps 2 and 3 are done on the same day too ([section 10](#10-what-step-2-gave), [section 11](#11-what-step-3-gave)). It is the plan of stage 10 of [the roadmap](the-roadmap.md). Steps 1 to 3 need no other plan, and they help one store alone. Step 4 waits for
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

All other choices are proposals of the assistant. The owner approved them with the plan on 2026-12-22. After the probe, the owner approved the corrections of section 9.4 on the same day. They are in the
proposals 6 and 8, and the proposals 12 to 15 are new.

| | Proposal | Rejected |
|---|---|---|
| 1 | **The trust is a setting of the other store:** `results=yes`. No store has it before a person writes it. | A setting of a branch. The computer and the server of a store give a result, and not its branch. |
| 2 | **A result keeps the store that ran its test,** and each answer with test results counts them: `"from": {"alice": 175}`. | No word about it. A person then can not see which tests ran on their own computer. |
| 3 | **`results=no` deletes the results that came from this store.** The next `giulia test` runs these tests. | The results stay, and only new ones do not come. A person who lost the trust in a store then still sees its results. |
| 4 | **An own result always holds,** and no result of another store takes its place. When both stores have a result for the same code and the outcomes differ, `giulia copy` names the test under `differ`. | The newest result holds. Also rejected: no word about the difference. It shows a fault of a store, of LLVM or of a declaration, and nothing else finds it without work. |
| 5 | **The version of the run process is the hash of its source files.** `compile.sh` computes it. | The hash of the compiled file, as in a clone today. Two C compilers give two files, so two computers would often share no result. |
| 6 | **A test that reaches a C function with a float in its signature keeps the processor in the key of its result.** The address of a struct that has a float counts too. Section 3.2 has the reason. | No exception. A result would then not always equal a new one. Also rejected: the processor stays in the key of each test that calls C. Then most tests of an editor get no result from another computer. |
| 7 | **`--again` runs all tests, or those that the command names.** The new result takes the place of the old one, and the answer names each test whose outcome changed. | An option that deletes the results first. The answer could then not compare. Also rejected: an option for the tests of one store. `results=no` does this. |
| 8 | **A result goes to another store as the names of the slots that ran, one hash of their code, and the outcome.** The stream has one table of names, and a result has places in it. | The texts of the code. The code of 7,878 functions has 42 MB of text. Also rejected: the names as text in each result. A result then has 205 bytes in the median, and not 51. |
| 9 | **An own result keeps the form of today in the store.** A result of another store stays in a table of its own until its first use, and then it becomes a row as each other one. | The hash for all results. Each edit then makes a hash of the code of each function that its tests reached. |
| 10 | **A copy brings the results of the newest version of each branch that it brings,** and not those of old versions. | The results of all versions. Only `giulia explain` reads old ones, and it runs a test when it has no result. |
| 11 | **Only the server in the language gets this plan.** | Both servers. The server in Julia goes away. |
| 12 | **The bits of a `NaN` are not a part of the promise of decision C.** The plan adds no mechanism for them. Section 3.2 has the reason. | A class "with AVX" in the key. It costs a field for a case that no known test has. Also rejected: `reinterpret` gives one value for each `NaN`. It changes the language, and a program could no longer read the bits that it got. |
| 13 | **The hash of a result is BLAKE2b.** Step 3 of the plan of stage 7 brings it into the server. | SHA-256. For 2,000 tests, the first `giulia test` needs 1.1 s for it, and BLAKE2b needs 0.33 s. |
| 14 | **The store keeps the hash of a code text.** It makes the hash when a copy or a brought result needs it for the first time. | A new hash for each copy. After one edit, the tests that ran reached 1,005 code texts, and their hashes need 30 ms. Also rejected: a hash at each edit. A store without another store never needs it. |
| 15 | **`giulia copy` names the two versions of LLVM when they differ,** and the setup guide says that two computers need the same version to share results. | No word. A person then sees only that all tests run again. |

## 3. The design

### 3.1 The things and their new fields

The design starts from the store. The text of a command comes last (section 3.6).

| Thing | New field | Where it is in the store |
|---|---|---|
| another store | whether its results count here | a row of a new table with the settings of the other stores |
| another store | the number of its newest result that came | a new computed table, which goes with the results ([the four rules](a-store-takes-a-new-version-of-giulia.md#2-what-is-decided)) |
| a branch of another store | the version whose results came | the same table |
| a result | the store that ran the test, or 0 for this store | a column of `results` |
| a result | a number in the order in which the store got it | a column of `results` |
| a result of another store that nobody used yet | the test, the names of the slots that ran, the hash of their code, the outcome, and the store | a new computed table `brought_results` |
| the text of a code | its hash, from its first need on | a new table |

**New mechanisms** that this plan adds:

1. A run of a test that has a kept result, and the comparison of the two outcomes.
2. A name of a result that is equal in each store.
3. A part of the stream of stage 7 that comes only for a store that asks for it.
4. A kept hash of the text of a code.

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
([the plan of the executables](a-program-becomes-an-executable.md), part 1 of its proof). Both ran on one processor. Step 1 ran the same number of calls on
three other kinds of processors, one of them of Intel, and found no difference (section 9.1).

**The bits of a `NaN` are the one exception.** `x`, `y` and `z` are `NaN`s with different bits here, and they are arguments of a function:

```julia
reinterpret(UInt32, x * y - z * x)     # with AVX: the bits of x. Without AVX: the bits of y.
```

Code without AVX writes a product over one operand, so LLVM can swap the two. Only a test that looks at the bits can see it, and only when one of the two processors has no AVX. Decision 58 allows other bits in
a `NaN`, so this is not a part of the promise.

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
`Float32`, an address of one of them, or an address of a struct that has one of them in a field. A field can be a struct too.

**A C library is a part of the code.** The key of a C function has the hash of the file of its library
([decision 9](../../documentation/design/architecture-decisions.md#9-a-library-is-a-definition)), and this stays. When two computers have two versions of the C library, a test
that reaches one of its functions runs again. Step 1 counts these tests.

### 3.3 What a copy brings

```
bob     giulia stores alice results=yes
bob     giulia copy alice

        the request also has:   for each branch of alice, the version whose results bob has, and the number of the newest result that came
        the answer also has:    each result that holds in the newest version of a branch, and that did not come before,
                                one table with the names of the slots, and the version of LLVM of alice
```

- **A result did not come before** when its number is larger than that of the request, or when it does not hold in the version that the request names. The second
  case is a result that Alice got in a branch that she does not share, before she merged this branch.
- **Only own results** are in the answer (decision B), and only results that hold in a version that the answer or an earlier one brought. So a result says nothing
  about a branch that is not shared.
- **The name of a result** is a BLAKE2b hash of the machine, and then of each slot that ran: its name and the hash of its code. The names stand in the order of their
  text. The rows of today have the order of the numbers of the store, which differs between two stores.
- **The store that gets a result can not check its outcome.** It can check that the result belongs to its program: the hash fits only when Bob's compiler gives the
  same code. A result that does not fit is never used, and `collect` deletes it.
- **The names of the slots are in the answer once.** A result has the places of its slots in this table.
- **When the two stores have two versions of LLVM,** `giulia copy` names both. No result of Alice then holds in the store of Bob.
- **A store without `results=yes`** does not ask, so nothing comes. A stream with results that nobody asked for is refused.

### 3.4 The first use

`giulia test` looks for an own result first, as today. When there is none, it reads the rows of `brought_results` for this test, makes the hash from the kept hashes
of the code of the named slots, and compares. A row that fits becomes a row of `results` with its store. When no row fits, the test runs, and its result is an own one.

- **The compiler still checks the program,** and writes the text of each function. For 7,878 functions this took 5.8 s on one core. LLVM does not run.
- **An edit of Bob** uses these results as his own: the tests that his edit does not reach keep them. A test that his edit reaches runs here.
- **The first run of the program** compiles all that it reaches, because machine code stays out (decision A).
- **`collect`** deletes the kept hash of a code text together with the text. It keeps a result that holds for a test of a branch, as today, and also one that holds for a test of the newest version of a branch of another store.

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
| `giulia copy <store>` | also says how many results came, names under `differ` each test with another outcome in the two stores, and names the two versions of LLVM when they differ |

### 3.7 The common program of a team

- **The store of the team** runs the tests of each move ([the plan of stage 8](a-team-has-a-common-program.md)). So it can give a member all results of the common
  program, and the member trusts one store.
- **When the store of the team has `results=yes` for a member,** a move is faster, and `no-worse` and `all-pass` accept these results. Each other member then does not get
  them, and runs these tests. The setup guide says this, and it recommends that the store of a team accepts no results.

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the design stops the plan
and asks the owner.

- [x] **Step 1: the probe.** Done on 2026-12-22 ([section 9](#9-the-results-of-the-probe)). It changes no server. It has three parts, in the folder `probe/`.
  1. *Another processor.* 1,000 random programs with 6,000 calls run on this computer and on a runner of GitHub, which has a processor of Intel. Each call
     writes its outcome and the bits of its result, and the two lists are compared.
  2. *The size and the time.* Two stores with a program of 10,000 functions and 2,000 tests, where some tests reach 1,000 functions. Measure the bytes of the results in
     a stream, the hash of the code texts in the language, and the first `giulia test`.
  3. *The C functions.* In the compiler, the server and the library of Giulia, and in the converted parts of the editor that exist by then, count the functions that reach a C
     function, and those that reach one with a float.

  *Done when* this plan has the numbers of the measures 1 to 5 of section 5, and the owner saw what the probe found. The probe stops the plan when a program without a
  C function gives two results on two processors.
- [x] **Step 2: a test runs again.** Done on 2026-12-22 ([section 10](#10-what-step-2-gave)). Section 3.5: `--again`, and `changed` in the answer.
  *Done when* a store in which a test writes a wrong outcome into the table `results` finds it with `--again`, names it, and has the right one after it. Without a wrong row, 10,000
  random edits with `--again` after each one give no `changed`.
- [x] **Step 3: the key of a result.** Done on 2026-12-22 ([section 11](#11-what-step-3-gave)). Section 3.2: the processor, the C functions with a float, and the version of the run process in `compile.sh`.
  *Done when* a store that moves to a computer with another processor compiles for this processor, and runs only the tests that reach a C function with a float. One
  test reaches a float in the signature, and one a float in a struct. Both functions have the pure declaration, because no program of today has such a function. Two run processes of
  two C compilers have one version, and a change of one source file gives another version.
- [ ] **Step 4: the results in a copy.** Sections 3.1, 3.3, 3.4 and 3.6: the setting, the stream, the table `brought_results`, `from`, `differ`, and `collect`.
  *Done when* the sentence of stage 10 of the roadmap holds between two folders: `giulia test` answers for a copied version without a compile and without a run of a test, when the setting is
  `yes`. With `no`, no result comes. With three stores, no result goes over two steps. A second copy with nothing new brings no result. A result of a merged branch
  that was hidden before comes. A stream with one changed byte is refused. A copy between two versions of LLVM names both.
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
  [agent-tools.md](../../documentation/design/agent-tools.md), and the setup guide, which also says that two computers need the same version of LLVM to share results.

## 7. Risks

- **A wrong result of another store.** Bob sees "passed", and the test fails on his computer. `from` shows which results came from where, `--again` finds it, and `results=no` removes
  all of them.
- **A fault of LLVM for one kind of processor.** The test passes on the computer of Alice, and the code of Bob is wrong. No result shows this, and today each store would find it by itself.
- **A C function without a float can depend on the processor too.** The rule of section 3.2 does not find it. The declaration says that the result depends only on the arguments, and a person
  answers for it.
- **Many tests of a server or of an editor have no result to give,** because they run a C function without the pure declaration. Each store runs them. 519 of the 733 functions of the server can reach a C function (section 9.3).
- **A test that looks at the bits of a `NaN`** can have a wrong result from a computer with another processor, when one of the two has no AVX. `--again` finds it.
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

## 9. The results of the probe

Step 1 ran on 2026-12-22 with `main` b1cddcc, on a machine with an AMD Ryzen AI MAX+ 395 (`znver5`), Ubuntu 26.04, glibc 2.43 and LLVM 22.1.2. All times are from a machine with a load of about 20, and not below
2 as section 5 says. The load makes a time longer.

| | Measure | Limit | Result |
|---|---|---|---|
| 1 | calls that give another result on the second processor | 0 | **0 of 5,994** on each of three other kinds of processors, one of them of Intel |
| 2 | the bytes of the results of one test in a stream, median | 200 | **51, and 171 with a share of the table of names.** With the names as text in each result, it is 205. |
| 3 | the time that the results add to a copy after one edit | 10 ms | **97 ms with SHA-256, 30 ms with BLAKE2b,** when the copy makes the hash of each code text. About 1 ms when the store keeps these hashes, computed from the times of section 9.2. |
| 4 | the time that the results add to the first `giulia test` | 1 s | **1.1 s with SHA-256,** 0.33 s with BLAKE2b |
| 5 | the tests of the compiler and of the server that reach a C function | no limit | 0 of the 3 tests in the language |

### 9.1 Another processor

[probe/calls-on-two-processors.jl](../../probe/calls-on-two-processors.jl) has two kinds of programs: 1,000 random programs with 6 calls each, and 52 programs that do one operation with floats
on 1,000,000 values in each of 2 calls.

**On other processors.** GitHub ran the calls on six machines with four kinds of processors. The table compares each kind with this machine:

| Processor | Machines | Random programs with other machine code | Calls with another result | Operations with another result | With other bits in a `NaN` |
|---|---|---|---|---|---|
| Intel Xeon Platinum 8573C, `emeraldrapids` | 1 | 999 of 1,000 | 0 of 5,994 | 0 of 52 | 0 |
| AMD EPYC 7763, `znver3` | 3 | 999 | 0 | 0 | 0 |
| AMD EPYC 9V74, `znver4` | 1 | 0 | 0 | 0 | 0 |
| AMD EPYC 9V45, `znver5` | 1 | 0 | 0 | 0 | 0 |

The machines had the same LLVM 22.1.2 and the same C library, but Julia 1.14.0-rc1 in place of 1.14.0-beta2.37. The Intel machine and a `znver3` machine also gave no difference between them.

**Code for other processors, on this machine.** It adds three kinds that GitHub did not give. The table compares each one with the code for `znver5`:

| Code for | Random programs with other machine code | Calls with another result | Operations with another result | Operations with other bits only in a `NaN` |
|---|---|---|---|---|
| `haswell`, Intel with AVX2 | 999 of 1,000 | 0 of 5,994 | 0 of 52 | 0 |
| `icelake-server`, Intel with AVX-512 | 999 | 0 | 0 | 0 |
| `znver3`, AMD with AVX2 | 999 | 0 | 0 | 0 |
| `x86-64`, a processor without AVX | 999 | 0 | 0 | **2 of 52** |

- **The bits of a `NaN` can differ on a processor without AVX.** The probe had no such processor, only code for it. The two operations are `a * b - c * a` and `sqrt(a * a + b * b)` with `Float32`. Code without AVX writes the product over one operand, so LLVM
  swaps `a` and `b` to save a move. When both are a `NaN`, the processor takes the bits of the first operand. Decision 58 allows other bits in a `NaN`, and it names this swap.
- **A test sees this only when it looks at the bits,** for example with `reinterpret(UInt32, x)`. Its result then can differ between two processors, although the program has no C function.
- **LLVM refuses the text of one of the 1,000 programs** (seed 1251), for each processor. The text of a function calls `combine_texts(Vector{String})` and does not declare it. This is a fault of the compiler
  on `main`, and not of this plan.
- **Two computers often have two versions of LLVM.** Giulia takes LLVM 23.0.0 on this machine, and 22.1.2 on an Ubuntu 26.04 with the package `libllvm22` that the README names. The key has the version, so these two would
  share no result. The probe names one version for both.

### 9.2 The size and the time

[probe/results-of-another-store.jl](../../probe/results-of-another-store.jl) makes a program with 10,000 functions and 2,000 tests in one store, brings it to a second one, and writes the rows of the results there.

| What the new store has | The first `giulia test` | Processor time | Functions compiled | Tests that ran |
|---|---|---|---|---|
| the program | 70 s with 2 cores | 125 s | 11,973 | 2,000 |
| the program and the results | 0.78 s | 0.08 s | 0 | 0 |

The first row is one run, and the second one is the median of 3 runs. They do not have the time of the hash, which has a table of its own below.

**The size.** A test ran 8 slots in the median, and at most 1,001.

| The names of the slots | One result, median | One result, largest | All 2,000 results |
|---|---|---|---|
| as places in one table of names | 51 bytes | 1,043 bytes | 342 kB, and 198 kB of them are the table |
| as text in each result | 205 bytes | 17,086 bytes | 1,150 kB |

**The hash,** with functions in the language. SHA-256 is that of the server. BLAKE2b is that of [probe/VersionName.gl](../../probe/VersionName.gl), and step 3 of the plan of stage 7 brings it into the server.

| What gets a hash | Bytes | SHA-256 | BLAKE2b |
|---|---|---|---|
| the code texts of all results: 11,971 texts | 65.7 MB | 1,025 ms | 312 ms |
| the code texts of the test with 1,001 functions | 6.3 MB | 97 ms | 30 ms |
| the names of all 2,000 results | 4.9 MB | 83 ms | 22 ms |
| the name of the test with 1,001 functions | 82 kB | 1.6 ms | 0.4 ms |

**After one edit of a function,** the median of 20 edits is 5 new results with 19 kB in the stream. Their names need the hashes of 1,005 code texts with 6.3 MB, but the edit changed only one function.

**Not measured:** the search for the results that a copy must bring, and the stream itself. They need the server of step 4.

### 9.3 The C functions

[probe/count-c-functions.jl](../../probe/count-c-functions.jl) counts what the code of each function can reach:

| Program | Its functions | They reach a C function | C functions | with a float | with the pure declaration |
|---|---|---|---|---|---|
| the compiler alone | 1,316 | 0 | 0 | 0 | 0 |
| the server, `compiler/` | 1,288 | 466, through the store | 119 in both | 0 | 0 |
| the server, `server/` | 733 | 519 | | 0 | 0 |
| the tools of an agent | 36 | 17 | 2 | 0 | 0 |
| the program with a window, with SDL2 | 22 | 16 | 22 | 0 | 0 |
| the language program of the tests, with the library | 186 | 11 | 12 | 0 | 0 |

- **The exception for a C function with a float changes no result today.** A test that ran a C function without the pure declaration has no kept result, and no program has such a declaration.
- **The key of a C library also changes no result today,** for the same reason. These tests have no result that a copy could bring.
- **The tests of the server will have few kept results.** They are in Julia today. When they are in the language, each test that opens a store runs again each time, in each store. The tests of the compiler
  reach no C function, so all of them keep their results.
- **The editor** has no converted part yet. Its sources in Julia name 100 functions of SDL and its two libraries. 92 of them have a signature in the package, and 6 of these have a float. In 3 of the 6, the float is in a struct: the signature
  has only the address of a rectangle or of a vertex, so the rule of section 3.2 does not find it. The adapter for the layout of graphs calls 5 functions of a library of its own, and 3 of them have a float. 19 of the 934 files call `sin`, `exp` or a function of this kind, and in Giulia these are functions of the
  language and not of C.

### 9.4 What the results mean for the next steps

These were proposals of the assistant. **The owner approved the six corrections on 2026-12-22:** "yes, I approve all six corrections, land and push". Sections 2 to 7 have them.

| | Correction | Step | Reason |
|---|---|---|---|
| 1 | **The bits of a `NaN` are not a part of the promise.** Section 3.2 says that a result holds on each processor, except for a test that looks at the bits of a `NaN` and a processor without AVX. The plan adds no mechanism for it. | 3 | 9.1. Rejected: the class "with AVX" in the key. It costs a field for a case that no known test has. Also rejected: `reinterpret` gives one value for each `NaN`. It changes the language, and a program could no longer read the bits that it got. |
| 2 | **The rule for a float also finds the address of a struct that has a float.** | 3 | 9.3. It is the same check on the fields of the struct. |
| 3 | **The hash of a result is BLAKE2b,** and not SHA-256. | 4 | 9.2, measure 4. The server gets the function with stage 7. |
| 4 | **The store keeps the hash of a code text.** It makes the hash when a copy or a brought result needs it for the first time. An edit makes no hash, so measure 6 does not change. | 4 | 9.2, measure 3. This is a new field of a text of code, in a table of its own. |
| 5 | **The part of the stream with the results has one table of names,** and a result has places in it. | 4 | 9.2, measure 2 |
| 6 | **The setup guide says that two computers need the same version of LLVM** to share results, and `giulia copy` says when the versions differ. | 4 | 9.1. Without a word, a person sees only that all tests run again. |

- **Step 2** does not change. It needs nothing from the probe.
- **Step 3** keeps its size, and gets corrections 1 and 2. Its exception for floats has no test in a real program, so its "Done when" has a program that declares a C function with a float as pure.
- **Step 4** gets corrections 3 to 6.
- **Step 5** measures 3 and 4 again on the real server, with a load below 2.

## 10. What step 2 gave

`giulia test main --again` runs each test of a branch, also with a kept result, and `giulia test main --again test_wrap` runs only the named tests. The server in the
language has it. The server in Julia refuses it, because of proposal 11 of section 2.

**The proof.** The random comparison `again` made 10,000 random edits in two branches, in 100 rounds of 100 edits, each at a random safety level. After each edit it ran the tests again, then gave
about half of the rows of `results` a wrong outcome, and ran the tests again, sometimes only some of them by name.

| | Number |
|---|---|
| outcomes of tests, without a wrong row | 210,178 |
| of these, outcomes that the store kept | 153,675 |
| names under `changed` without a wrong row | 0 |
| wrong outcomes that `giulia test` gave after rows became wrong | 76,846 |
| of these, outcomes of a test that ran again, all named under `changed` with both outcomes | 57,562 |
| times that `collect` deleted the old code, so the tests needed a compile | 998 |

The comparisons `conditions`, `servers`, `collect` and `store`, which use the same code for the kept results, found no difference in 5, 5, 5 and 3 rounds.

A test in `test/NewServerTest.jl` has the first sentence of "Done when": the pure declaration of a C function is wrong, so the store keeps an outcome that is not right any more.

**Choices of the assistant in this step.** The plan did not say them:

| | Choice | Reason |
|---|---|---|
| 1 | `changed` is in each answer of `--again`, also when it is empty, and in no other answer. | An agent sees that the comparison took place. |
| 2 | The exit code is 1 when `changed` has a name, also when each test passes now. | Section 3.5: it is a fault. An agent that reads only the exit code must see it. |
| 3 | The answer has only the tests that ran again. | With names, the other tests are not a part of the request. |
| 4 | All kept results of the test that hold in this program go away, and not only the one that `giulia test` gave. | A test with two outcomes can take two ways through the program, and then it has two rows with other names that ran. The second row could answer the next `giulia test`. |
| 5 | The field `from` is not in the answer yet. | It names the store of the old result. The column with the store comes with step 4. |

## 11. What step 3 gave

A store that moves to a computer with another kind of processor compiles for this processor, and keeps the results of its tests. Only a test that gave a float to a C function, or took one from it,
runs again. [Decision 141](../../documentation/design/architecture-decisions.md#141-the-result-of-a-test-holds-on-each-kind-of-processor-but-not-when-c-gets-or-gives-a-float) has the design.

**The tests.** Each part of "Done when" has a test:

| Part | Test | What it shows |
|---|---|---|
| another processor | [NewServerTest.jl](../../test/NewServerTest.jl), "on another processor, only the tests that give C a float or take one run again" | A program has four tests: one without C, one with `strlen`, one with `fabs`, and one that gives `memcmp` the address of a struct whose field is a struct with two floats. All three C functions have the pure declaration. After the move, the last two tests run again and compile. The others keep their results and compile nothing. |
| a float in the signature, and one in a struct | [CodeTextTest.gl](../../test/CodeTextTest.gl), `test_code_text_says_that_c_gets_a_float` and the two tests beside it | The rule gives the right answer for 11 types of an argument and for 3 types of a result, and for a function that holds a copy of the one with the call. |
| two C compilers | [TestRunTest.jl](../../test/TestRunTest.jl), "two C compilers give one version, and a change of a source gives another one" | The second compiler is a script that calls `cc` with another optimization. The two files `giulia` differ, and their versions are equal. |

The first test does not run on a second processor. It changes the text of the machine in the store, so the server finds no code and no result of its own processor. Section 9.1 has the runs on
four kinds of processors.

**Facts that the step found:**

- **The slot of a C function has no signature.** Each `ccall` has its own one, so two calls of one C function can differ. The key can not come from the slot. So the compiler writes the line
  `; C gets or gives a float` before such a call into the text for LLVM, and the server reads it there.
- **`cc` got the version from the server in Julia before.** A person who compiled a clone gave none, and the version was then the hash of the file. Now `compile.sh` computes it in both cases.

**Choices of the assistant in this step.** The plan did not say them:

| | Choice | Reason |
|---|---|---|
| 1 | The line stands in the text for LLVM. | The store has this text for each function, and a copy of a small function in its caller has the line too. Rejected: a new answer of the compiler for each function, which costs a row for each of them. |
| 2 | A test that ran a function with such a call has the processor in its key, also when this run did not reach the call. | The store knows the functions that ran, and not the calls. The test only runs one time too often. |
| 3 | The options that a person gives to `compile.sh` are a part of the version. | `-DTEST_POINTS` changes what the run process does. |
| 4 | An array that a call gives for an address counts too. | C can read the floats of a `Vector{Float64}` that goes to a `Ptr{Nothing}`. |

**What it does not find:** a float that C reaches through a number or through an address with another type. The declaration that the function is pure is then the word of the person or agent who wrote it.

**The cost.** The first request after this change runs each test one time, because no old result has the new key. `giulia collect` deletes the old rows.
