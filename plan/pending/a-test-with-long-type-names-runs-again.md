# A test with long type names runs again

> **Status (2026-12-30):** the rule is built and tested, and the owner approved it and its land. One step is open: whether the report names the reason is a question to the owner.

## 1. The words of the owner

- **2026-12-30, 17:15, "I agree with way A":** the server does not keep the result of a test when its run made type names of more than 256 KB in total. The price is that such a test runs at each test command. This is
  [decision 344](../../documentation/design/architecture-decisions.md#344-a-test-that-makes-types-with-very-long-names-runs-again).
- **2026-12-30, 17:57, "Yes to all 4":** the land with push. The question named the example (0.13 s, not 52 s) and the cost: a test just under the limit of 256 KB can still need up to 1 s at each request.

## 2. The fault (396)

A test that puts a `Two{T,T}` into itself 19 times makes type names of 12 MB. The server describes each of these types again at each request. So the first edit needed 52 s, and each later `test` 43 to 60 s.

## 3. The steps

- [x] The run process gives no record of the test above the limit (`KEPT_NAME_LIMIT`). Both servers know a result without a record, so no file of the servers changes, and there is no new seed.
- [x] A test in both servers with names of 261,969 bytes, whose result stays, and of 278,338 bytes, whose test runs again.
- [x] The guides and decision 344.
- [x] The near test files: 7 files with 2,748 checks pass. `GeneralAnswerServerTest` uses 23 % of its limit, and 13 % without the new test, because each request describes the types of the kept result.
- [x] The complete exact run: no row is worse than its record by more than its step, and no record changes. Against the run of `ten-repairs`, the rows with instructions differ by at most 1.8 %, and four of 66 by more than 0.5 %.
- [ ] The report says why a result is not kept, also for a full stack: the field `runs_again`. It waits for the answer of the owner. Until then, only the guides say it.
- [x] The branch is merged with `main` 41a3651f1 for its land.

## 4. What stays

A kept result just under the limit still needs about 0.8 s at each request for the description of its types. The time grows with the bytes of the names: 0.17 s for 45 KB, 0.36 s for 90 KB. A lower limit makes this smaller, and more tests run again. The owner decided 256 KB.
