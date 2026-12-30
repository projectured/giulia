# A test with long type names runs again

> **Status (2026-12-31):** complete. The owner approved the rule and its land, and on 2026-12-30, 18:51, with "Yes", the land with push of the field `runs_again` and of the repair of fault 407 in the branch `joined-language-2`.

## 1. The words of the owner

- **2026-12-30, 17:15, "I agree with way A":** the server does not keep the result of a test when its run made type names of more than 256 KB in total. The price is that such a test runs at each test command. This is
  [decision 344](../../documentation/design/architecture-decisions.md#344-a-test-that-makes-types-with-very-long-names-runs-again).
- **2026-12-30, 18:08, "I agree, way 1":** the answer names a test that runs again, and the reason, in a new field `runs_again`. All other answers stay the same.
- **2026-12-30, 17:57, "Yes to all 4":** the land with push. The question named the example (0.13 s, not 52 s) and the cost: a test just under the limit of 256 KB can still need up to 1 s at each request.

## 2. The fault (396)

A test that puts a `Two{T,T}` into itself 19 times makes type names of 12 MB. The server describes each of these types again at each request. So the first edit needed 52 s, and each later `test` 43 to 60 s.

## 3. The steps

- [x] The run process gives no record of the test above the limit (`KEPT_NAME_LIMIT`). Both servers know a result without a record, so no file of the servers changes, and there is no new seed.
- [x] A test in both servers with names of 261,969 bytes, whose result stays, and of 278,338 bytes, whose test runs again.
- [x] The guides and decision 344.
- [x] The near test files: 7 files with 2,748 checks pass. `GeneralAnswerServerTest` uses 23 % of its limit, and 13 % without the new test, because each request describes the types of the kept result.
- [x] The complete exact run: no row is worse than its record by more than its step, and no record changes. Against the run of `ten-repairs`, the rows with instructions differ by at most 1.8 %, and four of 66 by more than 0.5 %.
- [x] The answers of `test` and of an edit name these tests in the field `runs_again` ([section 5](#5-the-field-runs_again)).
- [x] The branch is merged with `main` 41a3651f1 for its land.

## 4. What stays

A kept result just under the limit still needs about 0.8 s at each request for the description of its types. The time grows with the bytes of the names: 0.17 s for 45 KB, 0.36 s for 90 KB. A lower limit makes this smaller, and more tests run again. The owner decided 256 KB.

## 5. The field `runs_again`

```
{"passed": 31, "problems": [], "blocked": [], "runs_again": [{"test": "test_long()", "reason": "its types have names of more than 256 KB"}], "compiled": [], "ran": ["test_long()"]}
```

- [x] The run process gives the reason in the place of "only for this run": a full stack, long names, or something that the record can not name.
- [x] Both servers write the field after `blocked`, only when it has a test. It shares the 10,000 characters of an answer with the other lists, and `left_out` counts the rest.
- [x] The guides and decision 344.
- [x] The near test files, together with section 6: `GeneralAnswerServerTest`, `ServerTest`, `NewServerTest`, `ProfileTest`, `ExplanationTest`, `EndTest`, `TestFolderTest`, `LateCodeTest`, `LanguageServerTest`, `DocumentationTest` and
  five of the seven parts of the server tests pass.
- [x] The seed and the exact run, together with section 6 and the other repairs of the branch `joined-language-2`: no row is more than 2 % worse than its record. The exact run does not measure the cost of section 5 apart.

Decisions of the assistant:

- **A third reason, "its run used a type that a kept result can not name".** The question to the owner named two reasons. Without the third one, a passed test could run at each request and the answer gives no reason.
- **A test that ended at a limit or in a crash is not in the field,** because `problems` says how it ended. A test that failed or stopped by an error of the program is in both when its record has a cause of its own.
- **The full stack goes first** when a run has two causes, then the long names.

## 6. Fault 407: a C function ends the process of a test

**2026-12-30, 18:21, "Yes, I approve":** the repair on a branch, without a land. The question showed `exit(0)`, the stop of the whole run with `exit(5)`, and the outcome `stopped` with the reason
"a C function ended the process of the test with the status 0".

The run process read the status of the copy as the outcome of the test. So `exit(0)` of C counted as passed, `exit(1)` as failed, `exit(4)` as stopped without a reason, and with `exit(5)` no test of the request had a result.
Without this repair, the field `runs_again` has a hole: a passed test that runs at each request without a reason.

- [x] The copy writes into shared memory that it came to the end of its work. Without this, the outcome is `stopped` with the reason above, and `problems` names the test.
- [x] `fail` of the run process sets a mark of its own, because a C function can end the process with the same status 100.
- [x] `giulia profile` has the same rule. Its copies read the status the same way, so `exit(0)` gave a profile of a complete run, and `exit(5)` a fault in the server.
- [x] `giulia explain` runs such a test a second time, and this run ended too: the answer was "a fault in the server", also for a test that a signal such as `SIGKILL` ended. The process that waits for the run now writes
  a report without a call, and the note of the answer says that the process ended.
- [x] Tests: the statuses 0, 1, 4, 5, 100 and 255 in both servers with `test` and `explain`; an `exit` of C in a function of `atexit`; and two profiles.

The reason has the kind of fault that `exit` of the language has (`FAULT_FILE`), so the servers change only for the note of `explain`.
