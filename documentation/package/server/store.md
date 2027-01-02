# The store

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [program.md](../compiler/program.md), [questions.md](../compiler/questions.md)

A store is a folder that holds the programs of a project: a SQLite database, the machine code, and the command `giulia` of this store. This
document says what the folder holds, what each table of the database is, and what `collect` deletes. The two servers write two forms of the
database. The server in the language keeps all that somebody made in a store of another version of it, and computes the rest again
([The two kinds of tables](#the-two-kinds-of-tables)).

## The folder of a store

| File | Server | What it is |
| --- | --- | --- |
| `store.sqlite` | both | the database |
| `store.sqlite-wal`, `store.sqlite-shm` | in the language | the log of SQLite and its index. The keeper brings the log into the database. |
| `code` | in Julia | the code file |
| `code-1`, `code-2`, … | in the language | the code file with its number |
| `giulia` | both | the command of this store, which is a copy of the program in C. `giulia.new` is the copy before it gets its name. A store with a folder `server/` runs its server with this file ([seed.md](seed.md#the-program-giulia-of-a-store)). |
| `socket` | both | the socket file of the server |
| `lock` | in the language | the lock file of the server. One server at a time can open a store. |
| `news` | in the language | a file that gets one byte after each commit that adds or moves a branch. A program that runs waits for it. |
| `saves` | in the language | a file whose lock lets one `save` at a time write into folders |
| `moves/` | in the language | a file for each branch that a git branch follows, with the number of the branch as its name. Its lock lets one request at a time move the branch. |
| `runs/` | in the language | a file for each branch with a program that runs, with the hash of the name of the branch as its name |
| `instances/` | in the language | the socket file of each instance |
| `server/` | in the language | the machine code of the server of this store: the files `code`, `table` and `source` of a seed ([seed.md](seed.md)), `llvm-version` with [the version of LLVM](seed.md#the-version-of-llvm) that made the code, and `runtime-version` with the version of `giulia` that it needs |
| `tools/` | in the language | the tools of an agent from the clone that made the store. The first instance makes the branch `tools` of them. |
| `parser/`, `compiler/` and the files `server/*.gl` | in the language | the files of the compiler for a program from the clone that made the store, which `parser/groups` and `parser/compiler-groups` name. A merge from the branch `giulia-parser` or `giulia-compiler` makes this branch of them. |

## What both forms share

- **A slot** has a number that is the same in each program of the store and never changes. Its name says what the caller knows, such as
  `~k3f9a2m7qd(Int)` ([decision 19](../../design/architecture-decisions.md#19-a-slot-is-named-by-what-the-caller-knows)).
- **A program** is a row with its parent. The store keeps only what a program changes against its parent: a thing, one of its parts, and the
  new version of the part ([program.md](../compiler/program.md)). So a program can come from each other one: the store reads only the parts that
  changed between the two.
- **A branch** is a name and the program that it points to.
- **A block of machine code** has a key, and a place, a size and a hash in the code file. Before its code lies the size of the code, and behind it the table of its
  calls ([machine-code.md](../compiler/machine-code.md#the-table-of-the-calls)). The size in the store counts the code and the table, and the hash all three. When the server in Julia opens the store, it removes each block
  whose bytes do not have their hash, and the compiler makes such a block again. The server in the language writes a block to the disk before its row, and checks no block at its
  start. So a copy of a store needs its code file ([operation-guide.md](../../guide/operation-guide.md#back-up-a-running-store)).
- **A result of a test** holds for one set of slots that ran, with the keys of the code in these slots. The set also has a name `selected f(M)` for
  each method that a call with values of open types selected, with the answer of `ASK_SELECTION` for `f(M)` as its key, and a name `type Box` for each type whose
  abstract types the run read, with the key of its description, and a name `below Item` or `arguments get_extensions(1)` for each list of types that `subtypes` or
  `list_argument_types` read, with the key of this list
  ([decision 107](../../design/architecture-decisions.md#107-the-record-of-a-test-names-each-method-that-a-call-with-values-of-open-types-selected)). A name `name Box` stands for each type or function
  of the program whose name the run wrote into a text or asked for with `nameof`, with the name of now as its key. The name of a method in a text, such as `[1] scale(::Box)`, gives one row for
  `scale` and one for `Box`.
  A test that gives two outcomes with one code can have two such sets. In the server in the language, `giulia test --again` leaves only the result of its own run.
- **The store keeps no history** of who edited what ([decision 33](../../design/architecture-decisions.md#33-the-store-keeps-no-history)). Git
  has the history ([git.md](git.md)).

## The store of the server in Julia

The form has the number 5, and 11 tables ([Store.jl](../../../src/Store.jl)). The server keeps the checks and the answers of the compiler in its
memory, and not in the store.

| Table | What a row is |
| --- | --- |
| `slots` | the number of a slot, and its name |
| `contents` | one content, under its hash |
| `programs` | a program, with its parent |
| `origins` | a program, and one program that it was made from: its parent, or the second program of a merge |
| `changes` | what a program changes against its parent: a thing, one of its parts, and the new version of it. This is a name, a place, the hash of a content, a short number, the text of the conditions of one kind, or nothing. |
| `branches` | a name, and the program that it points to |
| `saves` | the hash of the files that `giulia save` wrote or that `giulia load` read, and the program that they have |
| `commits` | a commit of git, a folder in its repository, and the program that it has there |
| `code` | a key, and the place, the size and the hash of its block in the code file |
| `test_runs` | the key of a test, and one set of slots that ran for it, with its selections |
| `results` | one such set, a hash of the keys in these slots and of the run process, the outcome, whether it can be old, and why the test stopped |

## The store of the server in the language

The database has 31 tables ([Store.gl](../../../server/Store.gl)). It keeps all answers of the compiler
([decision 69](../../design/architecture-decisions.md#69-the-store-keeps-all-answers-of-the-compiler)), because each request is a process of its
own and has no memory of the request before it.

Each text of this store has a number, and equal texts have the same one: names, contents, places and answers. A name in a row is the number of
its text. A thing is the number of its long number. The number of a question is the number of its name, times 64, plus its kind.

### The two kinds of tables

**Somebody made the data of 15 tables.** Their form only grows: a new version of Giulia can add a table or a part of a thing, and it never changes
or removes one.

| Table | What a row is |
| --- | --- |
| `texts` | each text, with its number |
| `programs` | a program; `parent` is the program that an edit or a merge changed to make it, or 0, and it has a smaller number. `line` is its line ([below](#the-lines-of-programs)). |
| `lines` | for each line of programs, the program from which it goes on, and the line of this program, or two times 0 |
| `origins` | each program that a program was made from: its parent, and for a merge also the other one. `definition` is the one thing for which the entry counts, or 0 for all of them ([The graph of each definition](#the-graph-of-each-definition)). An origin can have a larger number than its program, because a copy from another store can say later what a program was made from. |
| `branches` | the program of each branch. The number of a branch is never used for another one, also when it goes away. |
| `changes` | the version of a part of a thing from a program on: the number of a text, a short number, or the number of the version of a definition; 0 takes the part away. The first program of a line can also have the version of its parent. |
| `last_versions` | the largest version that a definition ever had, when `collect` deleted a program with it ([below](#the-versions-of-the-definitions)) |
| `saves` | the hash of the files of each program that `save` wrote or that `load` read |
| `saved_origins` | such a program that has a file `origins` in git: the text of this file, with the long numbers of the definitions ([git.md](git.md#where-a-definition-came-from)). It also has a row in `kept` with the reason `origins`. |
| `waiting_origins` | an entry of `origins` for one definition whose program the store does not have yet: the hash of the files of this program, the program that was made from it, and the long number of the definition. This program has a row in `saved_origins`. |
| `commits` | the program of each commit of git that `load` read, for one folder of its repository |
| `kept` | a program that `collect` must keep for another reason than a branch or git, and this reason as a text. A commit that waits gives its program a row, and so does a request whose tests run before the branch gets the program, with the reason `candidate <number of the branch>` ([server.md](server.md#a-branch-whose-tests-must-pass)). A request that gives a program to an instance gives it a row with the reason `instance` ([below](#a-collect-beside-a-request-about-an-instance)). A new table that names a program also gives it a row here, so an older server keeps the program too. |
| `branch_settings` | a setting of a branch: the number of the branch, a name and a value. The names of today are `git` and `tests`. |
| `git_branches` | the newest commit of the git branch that follows a branch, which the store made or from which it went on, and the reason why commits wait |
| `waiting_commits` | a commit that git does not have yet: its branch, its program, its author, its time, its text, and the commit from which the last try started ([git.md](git.md#a-move-and-its-commit)) |

- **The start of a server makes each of these tables that the store does not have.** So a store of an older version gets them.
- **The rows of `kept` with the reason `origins` go with those of `saved_origins`.** No server of today deletes one of them. A later version that does so deletes both in one transaction.
- **A new table never names a text by its number.** It holds the text, because most rows of `texts` are answers of the compiler, and those go with the
  computed tables.
- **A part has a number from 1 to 255.** `collect` keeps also a part that this server does not know.
- **Three values are computed and stay for ever:** the hash of a text, the line of a program, and the long number of a group, which comes from its name.
  [StoreFormTest.jl](../../../test/StoreFormTest.jl) has some of them, so their functions can not change.

**The system computed the data of the other 18 tables,** and it can compute them again. So a new version can change their form.

| Table | What a row is |
| --- | --- |
| `slots` | the number in the program table for a slot |
| `builds` | each file of `giulia build` whose program compiles new code: the number of the build, the path, the program, the compiler that made its answers ([executable.md](../runtime/executable.md#the-own-store-of-a-program)), and whether `build_readers` has the rows of all its answers |
| `contents` | what a content says, with a row for each set of side parts (`requires`, `provides`, `declares`, `keeps`) that it has: its kind, its slot, the function of a method, the things that it uses, the fields of a struct or what a call of a macro defines with its fields, the names that no thing had, and the names of the fields that it uses without a number |
| `users` | which thing used another one, or a name, in any program |
| `field_users` | which thing used a field by its name, without a number, in any program; the name `getfield` is the mark of a thing that gets a field by a name that is a value |
| `places` | the key that a thing had in a group in any program |
| `checks` | what a compiler knows about a program; `parent` is the check that it was made from |
| `states` | the record and the answer of a question from a check on |
| `records` | all known answers: what a question read, with the answers, and what it gives. An answer that only a build needs has a record and no state ([decision 292](../../design/architecture-decisions.md#292-a-build-keeps-its-answers-as-records)). An answer that the plan of the tests needs has the same until the next edit in the same server gives it a state (`keep_results!`). |
| `readers` | which question read another one, in any program: a stored question, or a setting ([decision 113](../../design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)) |
| `build_readers` | the same for the answers without a state that the file of a program with the compiler needs. An edit inside of such a program finds the code that it changes with it, and no edit in the server reads it ([decision 347](../../design/architecture-decisions.md#347-a-program-with-the-compiler-has-a-list-of-what-its-code-read)). |
| `lists` | what a request must find without a name, in any program: the groups, the questions with an error, the questions with a warning, the slots that can be tests, the files of libraries, and one item for each `collect` |
| `compilers` | the hash of all functions and settings of a compiler, and these settings. A program that compiles new code or [edits itself](../parser/program-edit.md) uses the settings of the server that built it, and not those of its own environment. |
| `code` | the answer `ASK_CODE` or `ASK_CALLER` of a block, the text of its machine, which has the processor, and its place, its size and its hash in the code file |
| `code_file` | the number of the code file |
| `runs` | a test, and one set of slots that ran for it, with its selections |
| `results` | one such set, the codes, the outcome, whether it [can be old](../runtime/runtime.md#the-run-of-a-test), and the end of a test that an error stopped: the fault, the calls that waited, the tasks and the reason. The first code is the text of the maker, which has no processor, or that of the machine when C got or gave a float ([decision 141](../../design/architecture-decisions.md#141-the-result-of-a-test-holds-on-each-kind-of-processor-but-not-when-c-gets-or-gives-a-float)). The others are the codes in the slots. |
| `stopped_tests` | for a program with an error: the numbers of the tests that can not run because of it, and the check and the server that found them ([below](#the-tests-that-an-error-stops)) |
| `kept_builds` | the parts of the last file of a start function on a branch, for one safety level and one server: the program, the functions with their codes, their reasons and the sizes of their texts, the types with their reasons, what decides which texts a function has, whether `build_readers` has the rows of this build, the names, and the texts of the conditions. All numbers are one value and all texts are another one, because each process that opens the store reads the text of each table, and a column more costs time in each request. The number of the server is a hash of its program, because the rules for these parts are code of the server. The store keeps the newest 8 rows, and `collect` deletes all ([executable.md](../runtime/executable.md#the-parts-of-the-last-build)). |
| `libraries` | the path of a C library, the size and the time of its file, and its version, which is the hash of the file. So a request reads the file of a library again only when its size or its time changed. |

### The tests that an error stops

A test that can reach a definition with an error does not run. To find these tests, the server searches the callers of each error, which takes up to a minute in a large program with errors. So the
store keeps the result in `stopped_tests` ([TestObstacle.gl](../../../server/TestObstacle.gl), [decision 402](../../design/architecture-decisions.md#402-the-store-keeps-the-tests-that-an-error-stops)).

- **Each edit and each merge writes the row of its new program,** in the same transaction. It made the search for its answer already. A program without an error has no row.
- **`branches` reads the row.** When a program with an error has none, such as after a `load`, it searches one time and writes the row.
- **A row is right for one check of its program and for one server.** A new version of a C library gives the program a new check, and another server can find other tests. Then `branches` searches again.
- **The start of a server makes this table in an old store too,** as the tables that are not computed, so an old store gets it and keeps all its answers. The start that makes the computed tables again deletes
  its rows, because the numbers of the checks then start again. So this table can name a test by its number.
- **`collect` deletes the row with its program.**

**The computed tables have a number,** which the store keeps in `user_version` of SQLite. It is 31 bits of the hash of their text in `Store.gl` and of
each constant whose value is in a row or in the code file, such as the kind of a question. When a server starts and finds another number, it does this in one transaction
([ComputedTables.gl](../../../server/ComputedTables.gl)):

1. It drops each computed table and each index, and makes its own.
2. It deletes each text that no row of `changes` and `origins` names. These were the answers of the other compiler.
3. It writes `contents`, `users`, `field_users` and the groups in `lists` from the text of each definition, and `places` from the table `changes`. A request needs these before
   the compiler answers something.
4. It takes a new code file, because a process of the server before can still use the old one.

Everything else comes with the requests: a program without a check gets one when a request opens it, and a function gets its machine code when a test reaches it.
So the first run of the tests after this is slow. A store without the table `kept` is from a version before this rule, and the server refuses it.

**A request and the store.** Each request opens the store for itself and reads its programs from one state of it. The database runs in
the WAL mode of SQLite, and only the keeper brings the log into the database. To open the store has a price for each request, because SQLite reads
the text of all tables and indexes, so a new table makes each request dearer. A connection gets the limit for the size of the log only before its first write (`prepare_to_write!` in
[Store.gl](../../../server/Store.gl)), because most requests only read. An edit writes its program, its check and the move of its branch in
one transaction ([StoreWrite.gl](../../../server/StoreWrite.gl)). A new answer is in the state of its question and in the records of its readers. So the write stores the text of the answer one time
and keeps its number until the write ends (`StateWrite`). It keeps the rows of `readers` too, up to a million at a time, and writes them in the order of
the table, because in the order of the check SQLite would write the same pages many times. Each record that a state names has a row for each of its reads, also a record that an earlier build made without them
([decision 292](../../design/architecture-decisions.md#292-a-build-keeps-its-answers-as-records)). A write that breaks or that the branch refuses leaves no number behind. A request writes machine code and results beside its state, and keeps it
([server.md](server.md#a-request)).

**The order of the states.** The numbers of the new names, texts and records come from the order in which a check writes its states. This order depends only on the program and on which questions the request asked itself, and not on the order in
which the answers came ([StateOrder.gl](../../../server/StateOrder.gl), [decision 290](../../design/architecture-decisions.md#290-the-store-does-not-depend-on-the-order-of-the-work)). The write starts at the questions that the request asked (`asked`), the inputs with a text, and the questions that have a
state in the store before the edit. They come in the order of the numbers of their names, each one with all that it reads. An answer that nobody asked and that no record names gets no state. The memory
of a holder keeps this answer, and the question keeps its mark (`Program.order_marks`): a record of a later write can name it, and the store must have a state for each question that a record reads.

Each connection of the server waits up to 10 minutes for a lock that another program holds. So a person can read the store with `sqlite3` at each time, also while a server starts.
[StoreFormTest.jl](../../../test/StoreFormTest.jl) has a first start beside a program that reads the new file.

**The proof of the store.** The random comparison `work-orders` sends the same commands to two servers. One of them mixes the order in which it finds its answers, and both stores must have the same rows. The random comparison `store` checks two rules after each command: the compiler makes no answer that its search
finds in the store, and a new store gives each answer of the kept one. The comparison `forms` also spoils the computed tables at each start of the server, and
compares the new ones with those before ([testing-guide.md](../../guide/testing-guide.md#the-random-comparisons)).

## The lines of programs

A program stands in a line: each one of a line was made from the one before. A row of `changes` with the number and the line of its program holds in another program of the same line, and the
newest of these rows holds. So a request finds the version of a part with one query, without a walk through the parents ([ProgramStore.gl](../../../server/ProgramStore.gl)).

A program goes on with the line of its parent when the parent is the last one there. Otherwise it starts a new line, and the row of this line in `lines` says where the line goes on. This happens
when two agents work at the same time:

```
line 1:   1 ─ 2 ─ 3 ─ 4      Alice edits first, so her programs 3 and 4 go on with the line 1
line 5:       └── 5 ─ 6      Bob also starts from 2, so his program 5 starts a line:   line | start | start_line
                                                                                       5    | 2     | 1
```

The program 6 reads the line 5 up to 6, and then the line 1 up to 2. These are its two **pieces**.

- **A new line takes the changes of the small pieces before it,** up to the last piece that has at most 2 times the changes of the pieces after it. Without this, a branch gets one more piece for each
  merge while others work. So each piece has more than 2 times the changes of the next one when that one starts, and a program has few pieces:

  ```
  the pieces before:           1,000 changes  ←  12 changes  ←  5 changes  ←  the new program with 3 changes
  the new line takes           5 changes, because 5 ≤ 2 × 3, and 12 changes, because 12 ≤ 2 × 8
  the pieces after:            1,000 changes  ←  20 changes
  ```

- **A row that a new line took is no edit.** It has the version that the parent has. A question about what a program changed must leave it out, as `find_former_place` does
  ([LoadAnswer.gl](../../../server/LoadAnswer.gl)).
- **The count of a piece stops above the limit,** so an edit does not count all changes of a large program.
- **A store of an older version has no table `lines`.** The start of the server makes it from the parents.
- **A check stands in a line of checks** in the same way. Its line goes on from the parent of its first check, and it takes no rows.

## The graph of each definition

A merge starts from the last programs that both sides were made from. A small merge brings single definitions, so for `wrap` this program can be another
one than for the rest ([decision 134](../../design/architecture-decisions.md#134-a-small-merge-notes-an-origin-for-each-definition)). Here the library took
only `wrap` from Alice:

```
origins:   program | origin | definition
           12      | 9      | 0                 the program 12 of the library was made from its program 9, for all definitions
           12      | 11     | wrap              and from the program 11 of Alice, only for `wrap`
```

- **The programs make a graph for each definition:** it has each entry for all definitions, and the entries for this one.
- **Each question about all edits of a program reads only the entries for all definitions:** whether a merge has nothing to bring, whether an edit
  names a program of its branch, and where `explain` looks for a test that passed.
- **One loop finds the start of a merge in each graph.** It goes over the programs behind both sides, each program before its origins, and has one bit
  for each of 64 graphs ([OriginGraph.gl](../../../server/OriginGraph.gl)). A definition that no entry names has the graph with the entries for all.
- **The number of a program says nothing about its origins.** A load can bring the program of an entry after the program that has this entry. So the loop finds its order
  from the entries.
- **An entry goes through git** in the file `origins` ([git.md](git.md#where-a-definition-came-from)).
- **`collect` changes no start of a merge.** It keeps each program from which the merge of a definition can start. When the program of an entry goes away, the
  entry names the nearest programs behind it that stay, in the graph of its definition.

## The versions of the definitions

**The version of a definition is one more part of its thing,** with the number 10 ([Version.gl](../../../server/Version.gl)). Its row in `changes` has the number itself. A definition without such a row has version 1. So
the `load` of a program into an empty store writes no row for it, and an edit of one method writes two: one for the method, and one for its function.

An edit numbers the definitions when it writes its program. Only one edit writes at a time, so two branches never take one number. For each definition that says something else than before, in this order:

1. **The same as in another program of a merge:** it gets the version that it has there. A merge commit that `load` reads takes the versions of all its parents.
2. **New in the store:** it has version 1.
3. **Each other one:** the largest version in all programs of the store and in `last_versions`, plus 1.

The methods come first, because the version of a function covers the versions of its methods.

**"Made from" is no data of its own.** It is the version of the definition in the origins of the first program with this version (`list_former_versions` in [VersionAnswer.gl](../../../server/VersionAnswer.gl)). `collect` gives a
program the origins of the programs that it deletes, so the list then names versions from farther back. A program that deleted the definition keeps the row of its version, so after a `collect` the first row can be there. The first program with the version is one that has the definition too. Before `collect` deletes the rows, it writes the largest number of each definition into `last_versions`. The entry goes
away with the last program that has the definition.

`show --version` merges the definition from the first program with the version into the program of the branch, in the memory of the request. So it has the names of now, and the store gets nothing.

Two descriptions of these rules check each other: the random comparison `program-merges` compares the numbers with [VersionModel.jl](../../../test/VersionModel.jl).

## What `collect` deletes

| What | What stays |
| --- | --- |
| programs | the program of each branch, the program of each instance, each program that git has, each program in the table `kept`, and each program from which a merge of two of these can start, in the graph of each definition. The changes of a program that goes are joined with those of the next one. |
| contents | those of these programs |
| machine code | the code of each function in the program of a branch or of an instance, and of each C function and the description of each type that it needs, for each machine; the code that calls a test or the start function of an executable; after a build, the direct code of each call with a value of an open type; and all code that a process can call |
| results | each result that holds for a test of a branch |
| answers of the compiler | those of the checks of these programs, and those that only a build needs for the last file of each path whose program has the compiler, with their rows in `build_readers` |

The number of a program is never used for another one. The number of a slot goes only with all computed tables, and then all machine code goes too.

### A `collect` beside a request about an instance

`collect` asks each instance for its program before its transaction. An instance that runs a request does not answer, so `collect` is refused until
the request ends. An instance can get a program, or another name, after `collect` looked for it. So the requests and `collect` share two things
([decision 202](../../design/architecture-decisions.md#202-a-request-that-gives-a-program-to-an-instance-gives-it-a-row-first)):

| What | A request that gives a program to an instance: `start`, `update`, `copy-instance`, `exchange-instances` | `collect` |
| --- | --- | --- |
| the rows of `kept` with the reason `instance` | adds a row for the program, in the transaction that finds or stores it, before the instance gets it | keeps the program of each row. When a row came after its search, it begins again. |
| the lock of the folder `instances/` | holds it shared from before the row until its end | tries one time to get the lock alone, and never waits for it. When it has the lock alone, each such request ended, so it deletes the rows. Then it holds the lock shared. |

A request that dies leaves its row. The next `collect` that has the lock alone deletes it. An instance has no such lock, because the file closes at the start of its process.

While an instance lives, `collect` deletes the rows of the old machine code, and its bytes stay in the code file. The answer then has the field
`"unused_code": {"bytes": 8192, "instances": ["work"]}`. The first `collect` after the end of these instances writes the small file.

Machine code goes only when no process can call it
([decision 32](../../design/architecture-decisions.md#32-machine-code-goes-only-when-no-process-can-call-it)). The two servers keep this rule in
different ways:

| | Server in Julia | Server in the language |
| --- | --- | --- |
| the code file | one file `code`, which keeps its size. New code goes into the first free place that is large enough. | a file with a number: `code-1`, `code-2`, and so on. When the file has bytes that no block of the store needs, and no instance lives, `collect` writes the blocks that stay into a new file ([decision 80](../../design/architecture-decisions.md#80-the-code-file-has-a-number-and-collect-writes-a-new-one)). New code goes to the end of the file. |
| who can call a block | The server keeps a list of the uses. A test run gives its code free at its end. A program that runs answers each message with one byte after it took the new entries of its table, and then the server gives the code of the old table free. | A request holds a shared lock of the file of its blocks until its end. `collect` deletes an older file only when nobody holds its lock. A program that runs takes a new file with the next program of its branch. An instance keeps its file until its end, so `collect` writes no new file while one lives ([decision 213](../../design/architecture-decisions.md#213-collect-keeps-the-code-file-while-an-instance-lives)). |
| a stop of the server | Its programs stop too, but each one ends its step first. Each process holds a shared lock of the code file (`flock`), and a new server waits up to 5 s until nobody has one. | The lock file `lock` of the folder lets one server at a time open the store. |

## The disk space

[run-measures.jl](../../../test/run-measures.jl) measures a store of the server in the language before each land: the pages of its database and
its code files, after an edit of 10,000 functions and 20 edits of `wrap`. On 2026-12-20, this store has 47,570,837 bytes. The table `texts`
holds 28.2 MB of them, and the answers of the compiler in `states`, `records`, `readers` and the index of `records` hold 9.2 MB. Right after
these edits, the log of SQLite beside the database has 49.9 MB more. The numbers change with each change of the store.

## The files

| File | What it does |
| --- | --- |
| [Store.jl](../../../src/Store.jl), [Database.jl](../../../src/Database.jl) | the store of the server in Julia: contents, programs and branches; a thin layer over the SQLite library |
| [TestResults.jl](../../../src/TestResults.jl), [Collect.jl](../../../src/Collect.jl) | the results of tests in the store; `collect` |
| [Store.gl](../../../server/Store.gl), [Database.gl](../../../server/Database.gl) | the tables of the store of the server in the language, and the texts in it; a thin layer over the SQLite library |
| [ProgramStore.gl](../../../server/ProgramStore.gl), [StoredThing.gl](../../../server/StoredThing.gl), [StoredQuestion.gl](../../../server/StoredQuestion.gl) | a program in the store as the compiler uses it; its things; its questions |
| [StoreWrite.gl](../../../server/StoreWrite.gl) | writes an edited program into the store, as one change, with the answers of the slots with keywords and of default values that its functions call |
| [ComputedTables.gl](../../../server/ComputedTables.gl) | makes the computed tables of a store, in a new store and after another version of Giulia |
| [OriginGraph.gl](../../../server/OriginGraph.gl) | the graph of the programs for each definition: where a merge starts, and which programs `collect` keeps |
| [SavedOrigins.gl](../../../server/SavedOrigins.gl) | the programs that git has, the entries of a program as the lines of its file `origins`, and the entries that wait |
| [Version.gl](../../../server/Version.gl) | the versions of the definitions: which ones an edit changes, and their numbers |
| [Collect.gl](../../../server/Collect.gl) | `collect` in the server in the language |

## Limits of today

- A store that a clone made keeps the server that it has. A newer version needs a new folder, and `giulia load` brings the programs from git.
  [A plan](../../../plan/pending/a-store-takes-a-new-version-of-giulia.md) gives it a word for a new server. The same plan says what an older server
  does with a table or a part that it does not know.
- Nobody calls `collect` but an agent. In the server in Julia, the code file does not become smaller.
- `collect` deletes programs, so a report of a fault can find only an older program where the test passed, or none.
