# The value of a keyword has an exact type

> **Status (2027-01-01):** the cause and the numbers are known, and nothing is built. No part of this plan is approved. It waits for the answer of the owner about the type of an empty list (fault 568), because that answer also decides
> if a closure gets an exact code. The proposals are the assistant's.

## 1. A sort with a keyword

```julia
struct Item
    cell::Any
    place::Int
end

sort(items; by = (item::Item) -> item.place)
sort(items; by = item -> item.place)
```

**The problem.** With 100,000 items, the first sort needs 7 times the instructions of Julia, and the second one 15 times. In the converted ProjecturEd, the test `test_chart_scale` needs about 23 s, and 59 % of it is in
`lt(KeywordOrder, Any, Any) where {_Dependency, _Dependency}`. The call there is `sort!(repeats; by = (d::_Dependency) -> d.place, rev = true)`.

Million instructions in user mode for one sort, measured on 2027-01-01 with an executable of the commit b5fd2f035. One run each:

| The sort | Giulia, 1,000 items | Giulia, 100,000 items | Julia, 1,000 items | Julia, 100,000 items |
|---|---:|---:|---:|---:|
| `by = (item::Item) -> item.place`, also with `rev = true`, and `by = get_place` with a written type | 2.89 | 476 | 0.38 | 65 to 69 |
| `by = item -> item.place` | 6.22 | 1,003 | 0.38 | 68 |
| `lt = (a::Item, b::Item) -> a.place < b.place` | 3.65 | 591 | 0.38 | 68 |
| no keyword, with a method of `isless` for `Item` | 0.76 | 129 | 0.38 | 68 |
| the sort of the library with the exact order `By(by, Forward)`, closure with a written type | 0.86 | 146 | 0.47 (*) | 86 (*) |
| the same, closure without a written type | 6.18 | 994 | 0.47 (*) | 85 (*) |

(*) A copy of our sort in Julia, because the library of Julia uses another algorithm. The sort compares 1,647,648 times for 100,000 items: 289 instructions for each comparison today, and 89 with the exact order.

## 2. The two causes

- **The value of a keyword gives a type parameter no type.** A method with keywords has one body for all calls, and each keyword has its written type there. `by` and `lt` have none. So the order of a sort with keywords, `KeywordOrder`,
  keeps them in fields without a type ([decision 329](../../documentation/design/architecture-decisions.md#329-an-order-is-a-value-with-a-plain-name)). Each comparison then makes three calls that select their method in the run: two of `by` and one of `lt`.
  Julia is slow with such fields too: 1,631 million instructions for 100,000 items. It is fast because its keywords have exact types.
- **A closure without a written type gets no exact code.** So its result has an open type, also when the order is exact.

The chart has only the first cause. A search in the text of `source/` of ProjecturEd found 61 lines with a sort or a search that gives `by` or `lt`. They have 34 closures without a written type, and one with a written type.

The exact codes of section 23 of the plan of the calls, on the branch `exact-codes-for-each-method`, do not help here. `find_own_slot` leaves out each method with keywords and each closure. This comes from the source of the branch, and not from a run.

## 3. The ways

- **A: the value of a keyword gives a type parameter its type,** as in Julia. The sort then uses `By` and `Lt`, which the library has.
  - 476 becomes 146 for a closure with a written type, and for a function such as `get_place(item::Item)::Int`. A closure without a written type gains nothing.
  - Each sort with a closure of its own adds 5 functions and 2.8 kB to an executable. Today it adds 3 functions and 0.5 kB.
  - It is a change of the compiler. The price for the first check and the first build is not known.
- **B: A, and a closure gets exact codes too.** Only this can help the sorts without a written type. The price is not known.

**The trap of way A:** an order that only the run knows must keep `KeywordOrder`. A form that gave the combined order on as an open value needed 5,623 million instructions in place of 455 for 100,000 items. Both numbers are from a copy of the sort in a program.

**Proposal:** way A is a step behind the land of the exact codes, and way B is a step behind a plan for the exact codes of closures. Way A alone repairs the chart and the sorts with a function that names its types, but not most sorts of ProjecturEd.

**The size of a small executable,** not examined: a program with one sort by a closure has 2,187 kB and 4,536 functions today. With the exact order it has 403 kB and 24 functions.

## 4. Rejected

- **A test for `Int`, `Float64` and `String` keys in `lt`.** It costs more than today: 522 in place of 455 million instructions, in a copy of the sort in a program. The two calls of `by` stay open.
- **One call of `by` for each item, and then a sort of the keys.** It needs 173 million instructions when the program knows that the keys are `Int`. Julia calls `by` for each comparison, so a `by` with an effect gives another result.
  It does not help `lt`.

## 5. The steps

- [ ] **1. The price of way A:** a trial on the whole ProjecturEd, with the first check, the first build, a small edit and the size of the executable. *Needs* the word of the owner and the exact codes on `main`.
- [ ] **2. Way A,** when the owner chose it. *Done when* the first row of the table is near the fifth one, and `test_chart_scale` has its new time here.
- [ ] **3. Way B,** with the plan for the closures.
