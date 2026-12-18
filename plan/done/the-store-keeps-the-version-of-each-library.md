# The store keeps the version of each library

> **Status (2026-12-18):** complete, and each limit of section 5 holds. Written on the owner's request, after step 4 of
> [the executables](../pending/a-program-becomes-an-executable.md) found the cause of its measure 2. Approved by the owner for implementation on the same day. Each decision in section 3 is proposed by the assistant and approved with the
> plan.

## 1. The goal

A request that needs the version of a C library must read it from the table `libraries` when the file of the library did not change. It must not read
and hash the whole file again. Then measure 2 of the executables plan, a build after an edit of one function, must hold its limit of 50 ms.

## 2. What step 4 of the executables found

**The cost.** Each `build` and each `test` of a program that calls `libc.so.6` reads the whole file, 2,190,608 bytes, and then computes for 37.5 ms. A
trace of the server shows this. The result is the SHA-256 of the file, which is the version of the library.

| A request without an edit, on one server | Time |
|---|---|
| `build` of `give_zero`, which calls no C function | 4 ms |
| `build` of a program that calls a library of 15 kB | 6 ms |
| `build` of the hello world, which calls `write` of `libc.so.6` | 45 to 55 ms |
| `test` of the hello world | 50 to 52 ms |
| `build` of the compiler with `compile_file`, measure 2 of the executables | 57.6 ms; after an edit of one function 72.1 ms |

**The cause.** [server/Library.gl](../../server/Library.gl) says that the table `libraries` keeps the hash with the size and the time of the file, so
that a request reads a file again only when it changed. But the table stays empty:

- Only `update_libraries!` writes the table, when a program opens. It looks only at the libraries in the list `LIST_LIBRARIES`.
- A library gets into this list only when a check stores the question about it. After `set`, `test` and `build` of the hello world, the list and the
  table were both empty.
- The code of a C function asks for the version in each build and each run of tests. `find_input` gets it from `find_library_version`, and drops the
  fact that the table did not have it.

So the code of each request that uses a C function computes the hash again. `build` and `test` get their code through `try_to_use_code!`, which asks for
the code inside a transaction that writes.

The server in Julia keeps the versions in a dictionary in its memory. The comparison `servers` does not compare the table.

## 3. The design

All decisions are proposed by the assistant, and approved with the plan on 2026-12-18.

1. **The store notes each new version.** When `find_library_version` computes a hash that the table does not have, it adds the version to a new list of
   the `Store`, `new_libraries`, once for each path.
2. **`end_writing!` writes the noted versions,** into the table `libraries` before its `COMMIT`, and then empties the list. This follows `has_news`,
   which `end_writing!` already handles. `cancel_writing!` keeps the list, because the hashes are still true. A request that does not write after it
   found a version loses it, and a later request computes it again.
3. **`update_libraries!` uses the same way.** It no longer writes the rows itself.
4. **The check of the size and the time of the file stays,** so a library that changed gets a new hash.

**Rejected:**

- **Write the row at once in `find_input`.** A question can come in a transaction that only reads. `start_writing!` begins with `COMMIT`, so a write in
  the middle of a question would end the transaction of the request.
- **The version from the size and the time, without a hash.** The hash keeps the version when a library is built again with the same bytes, so no test
  runs again for it.
- **The versions in the memory of a holder.** A copy of a request loses what it learns, each branch has a holder of its own, and the table serves all.

## 4. The steps

- [x] **Step 1: the change and its tests** (done 2026-12-18, section 8). Section 3 in `server/Store.gl` and `server/Library.gl`. The tests in `NewServerTest.jl`:
  - After a build of a program that calls a library of the test, the table has one row with the path, the size and the time of the file.
  - The version comes from the table while the size and the time stay. A file with other bytes but the same size and time gives the old version, so a
    second build compiles nothing.
  - The test "a new version of a library of C runs the tests that call it again" still passes.

  The anatomy loses the limit about the hash of a library, and says when the table gets a row.
- [x] **Step 2: the measures** (done 2026-12-18, section 9). Measure 2 with [executable-measures.jl](../../probe/executable-measures.jl), and the build and the test of the hello
  world with [hello-world.sh](../../probe/hello-world.sh). The result goes into this plan and into section 20 of the executables plan.

## 5. The proof and the limits

The narrow tests are `NewServerTest`, `LanguageServerTest` and `BuildTest`. Then the whole suite runs, and the comparisons `servers` and `store` run 10
rounds each, because the change writes into the store.

| Measure | Limit |
|---|---|
| measure 2 of the executables, a build of the compiler after an edit of one function | 50 ms |
| `build` of the hello world without an edit | 10 ms |
| `test` of the hello world without an edit | 20 ms |

## 6. Not in this plan

Measure 3 of the executables, the size of the run process. The server in Julia.

## 7. Risks

- **A copy of a holder starts with the list of its parent.** If the list is not empty then, each copy writes the same rows again. The values are the
  same, so this costs only time. The holder ends two transactions with a plain `COMMIT`, in `hold_program` and in `make_next_holder!`, so these do
  not write the list. A holder makes no code, so its list is empty there.
- **A library that changes and keeps its size and its time** to the nanosecond keeps its old version. This is the rule of the table today.

## 8. What step 1 gave

Step 1 ran on 2026-12-18. The design of section 3 holds, with one more change: `LibraryVersion` lost the field `is_known`, because no function reads it
now. `find_library_version` is now `find_library_version!`, because it changes the list of the store. It also looks in this list before it hashes, so
one request hashes a library only once.

- **The new test** in `NewServerTest.jl` builds a program whose C function is not pure, so no check stores the question about its library. After the first
  build, the table has one row with the path and the size of the file. A file with other bytes but the same size and time gives a build that compiles
  nothing. A new time gives a build that compiles one function, the C function.
- **The tests:** `NewServerTest`, `LanguageServerTest` and `BuildTest` pass 268 checks. The whole suite passes with 4 processes: 34 files, 68,583 checks,
  71.7 s. The comparisons `servers` and `store` give no difference in 10 rounds each.
- The session of the holder found the same cause on the same day, and proposed this form as its proposal (b). It knows that this plan does it.

## 9. What step 2 gave

Step 2 ran on 2026-12-18, on the branch of step 1, which has `main` with the search for free memory and the holder.

| Measure | Before | After | Limit |
|---|---|---|---|
| measure 2 of the executables, a build of the compiler after an edit of one function | 72.1 ms | 25.3 ms | 50 ms, holds |
| a build of the compiler without an edit | 57.6 ms | 12.2 ms | |
| `build` of the hello world without an edit | 45 to 55 ms | 3 to 4 ms | 10 ms, holds |
| `test` of the hello world without an edit | 50 to 52 ms | 4 ms | 20 ms, holds |

The times are those of the client `giulia`, from its start to its end. The compiler numbers are from
[executable-measures.jl](../../probe/executable-measures.jl) in a job with 8 cores, the hello world numbers from
[hello-world.sh](../../probe/hello-world.sh) in a job with 4 cores. The other measures of the executables did not change.
