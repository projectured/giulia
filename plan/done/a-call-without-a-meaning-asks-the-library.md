# A call without a meaning in the language asks the library

> **Status (2026-12-27):** all steps are done and on `main` (10a525f4c). **The owner** asked for this short design on 2026-12-26 ("Yes"), and answered "I agree" to the report about it, which recommends one rule
> (B). It is decision 264. The points 2 and 3 of [section 7](#7-the-decisions) are proposals of the assistant in this design, and so are all other points. The owner approved the build of the steps 1 and 2 on 2026-12-26 ("Yes, start to build steps 1 and 2"), and step 3 on 2026-12-27 ("Yes"), on the local branch, without a land and without a push. The owner approved the land on 2026-12-27 ("Yes"). The facts come from the code of `main`
> 615b5a0a2 and from the source of Julia, and no program ran for them. A number with the word *estimate* is not measured.

## 1. The problem

Four forms of plain Julia fail, and a method in the library does not help:

| Form | Julia | Giulia now |
|---|---|---|
| `values[[1, 3, 3]]` | the items at these places | "an index needs Int" |
| `eachindex((1, "a"))` | `Base.OneTo(2)` | "there is no method", and the reader refuses to take one |
| `isless((1, "a"), (1, "b"))` | `true` | "`isless` needs two numbers or two characters" |
| `(1, "a") < (1, "b")` | `true` | "`<` needs two numbers" |

**The one cause:** a call whose values have only types of the language asks for no method. The rule is there for a good reason: no edit can change what `1 + 2` means. But it also holds for a call that means nothing in the language, where
no method can change anything. The library already pays for it: `sort` calls a function `comes_before`, because the library can not write `isless` for two texts, symbols, tuples or lists.

| The place | What it does now |
|---|---|
| `check_language_method!`, [Reader.gl](../../compiler/Reader.gl) | refuses the method of `eachindex`, `isless` or `<` for tuples; the one of `getindex` for an `AbstractVector` passes |
| `needs_method_for`, [Reader.gl](../../compiler/Reader.gl) | says which calls ask for a method. `find_method_type!` in [Checker.gl](../../compiler/Checker.gl) reads it for exact types, and `can_select_method` in [OpenOperation.gl](../../compiler/OpenOperation.gl) for open types |
| `find_language_method`, [LanguageMethod.gl](../../compiler/LanguageMethod.gl) | gives `a < b` the body `isless(a, b)` only when one value has a type of the program |
| `is_ambiguous_for_array`, [OpenOperation.gl](../../compiler/OpenOperation.gl) | takes an `AbstractVector{Int}` for an index that can be a whole number. So the new method would make each `items[place]` with an open `place` ambiguous. |
| `compute_operation` and `test_operation`, [OpenOperation.h](../../runtime/OpenOperation.h) | end the run for two such values of open types, before the code asks for a method |

## 2. The ways

**A. A list of cases.** `needs_method_for` and the check of the header get one line for each form, as `x ^ y` with a float has now. It is the smaller change. The next form, such as `isless` of two symbols or `[1] + [2]`, needs the compiler
again.

**B. One rule (chosen):** *a call asks for a method when the language computes nothing for the types of its values.* The compiler has this knowledge already: `find_open_result` gives 0 when the language computes a call for none of the
types. The same question decides the header: a method may take values of the language when the language computes nothing for any of them. So `isless(a::Tuple, b::Tuple)` is allowed, and `isless(a, b)` stays refused, because it also takes two
numbers.

**C. A body in the compiler for each form,** as `==` of two tuples has. It gives the fastest code for tuples. But each function then needs code in the compiler, and
[decision 234](../../documentation/design/architecture-decisions.md#234-a-method-can-take-an-abstract-type-of-the-arrays-and-the-language-keeps-its-own-arrays) rejected this for the lists.

| | A | B |
|---|---|---|
| combines with other functions and types | only the forms of the list | each function of the language and each type |
| a new form later | a change of the compiler | a method in the library |
| the special cases of today, such as `x ^ y` with a float | one more beside them | most of them become this rule |
| the risk | small | the knowledge of the compiler must be right for each function and each pair of types. It has gaps now: `String(bytes)`, and the functions without a number of an operation, such as `write` and `wait`. Step 1 closes them and tests all. |

**A program that writes such a method itself** (Julia calls it type piracy):
- With A, only the forms of the list pass. With B, each method passes whose calls mean nothing in the language, as in Julia. Both refuse `+(a::Int, b::Int)`, as now.
- A method for fewer types than that of the library wins, also inside `sort`, as in Julia. A method for the same types is an error that names both. Julia replaces its own method there.
- When the language gets a body for such a call later, it must refuse the methods of the programs for it. So a new meaning belongs into the library and not into the compiler.

## 3. The order of two tuples

`<` and `isless` are two functions in Julia, also for tuples (`tuple.jl:617` to `666`):

| | compares two parts with | `(1.0,)`, `(NaN,)` | `(-0.0,)`, `(0.0,)` |
|---|---|---|---|
| `isless(a, b)` | `isequal`, then `isless` | `true` | `true` |
| `a < b` | `==`, then `<` | `false` | `false` |

- So the library gets one method of `isless` and one of `<` for tuples. `sort` uses `isless`.
- `a > b` is `b < a`, and `a <= b` is `(a < b) | (a == b)`, as in Julia. The language has these bodies, and B gives them to all values.
- Two texts, two symbols, two lists, and two tuples with the same names have only `isless`, and `<` calls it.

## 4. The cost

The ranges made 27 of 32 records more than 2 % worse. None of the 32 rows measures an open `items[place]`: 19 are sizes of files, and 13 are work of the compiler and the server. The longer compiler and the larger run process made most of
it. For half of the growth of `save`, nobody knows the cause.

- **An open `items[place]` with a whole number:** no instruction more, as the code reads. The run process answers it first, and the code asks for a method only when it gives no answer. This question stands in the code already, because an
  open value can be a struct. The new way starts where the run ends today.
- **A call with exact types:** two numbers, and an array with a whole number, get their answer from two cheap tests before the rule looks into its table. The table makes two arrays for each question now, so it must not stand in the usual way.
- **The rows that can grow:** the size of the compiler, of `giulia` and of the seed; `save` and `load`; the compile of the compiler. The change has about 100 lines beside 65,707 (*estimate*), so I expect less than 0.5 % for each (*estimate*).
- **A program as a file** with an open index also holds the new method: 1 to 3 KB (*estimate*).
- **`<` of two tuples in the library is slower than in Julia:** the loop reads `a[place]` as an open value, so each comparison selects its method in the run. `sort` does the same today, so it gets no slower. If it is too slow later, way C can
  replace the two methods with the same results.

**A trial would measure** the exact rows above; the instructions of 10,000,000 reads `items[place]` with open values, which must stay equal; and the sort of 10,000 tuples against `comes_before`.

## 5. What falls away

- In the converter: the support function `get_items_at` for `values[slots]`, `cmp(a, b) < 0` for `isless`, the support function `is_before` for `<` of tuples, and the form for `eachindex` of a tuple.
- In the library: `comes_before`. `sort`, `cmp` and the others call `isless`, and `sort!(texts; lt = isless)` works.
- In the kernel of the editor, `values[slots]` stops 12 tests, 4 of them alone (count of 2026-12-26). The other three forms have no count.

## 6. The steps

The branches `line-codes`, `commands` and `computed-names` change `Checker.gl`, `Reader.gl` and `OpenOperation.gl` too. The build starts from a `main` with `computed-names` if it is there, and else it needs one more merge.

- [x] **Step 1: the knowledge.** One function says whether the language computes a call for a list of types. A test compares it with the checker and with the run process, for each function and each pair of types. *Stop:* a difference that is no
  clear fault goes to the owner.
  - The function is `has_language_meaning` in [OpenOperation.gl](../../compiler/OpenOperation.gl), and the test is [LanguageMeaningTest.jl](../../test/LanguageMeaningTest.jl): 23 types, each function with an operation, more than 20,000
    calls for the checker and more than 10,000 for the run process, in 5 seconds.
  - The checker takes no call that has no meaning, and the run process computes none. So no difference goes to the owner. The other direction has 10 known forms for the checker, such as `Bool(x)` of a number, whose message says what to write, and three
    for the run process: a weak reference, an element that does not fit, and the state of `iterate` for a character. The test names each one.
  - The comparison found three faults in the types of the results, which are repaired: `codeunit(1, 1)` and `round(1, 1)` had the type `Int`, and a tuple without names took a symbol as an index. They made the result type of an open call wider than
    needed. A wrong result came from none of them.
  - The run process walks over a number and a character, as Julia does, and the checker refuses this walk. The function says that `iterate(5)` has a meaning, so a program writes no `iterate` for `Int`.
- [x] **Step 2: the rule** in the five places of section 1, with methods in a test program, for exact and for open types. An error keeps its text when no method exists. *Stop:* the numbers of the trial go to the owner before step 3. If the
  open read is slower, or a row is more than 1 % worse, the build waits for the word of the owner.
  - **The checker:** `find_method_type!` asks for a method when `has_language_meaning` says no. `a < b` of two texts, two symbols, two lists or two tuples with names calls the `isless` of the program by the tree of the language, and
    a `for` calls the `iterate` of the program.
  - **The reader:** a method can take values of the language when the language computes no call that the method takes. `takes_language_call` tests each type that the text of the method names, with its type parameters, its unions and its
    default values. `makes_text`, `takes_float_exponent` and `needs_method_for`, the older rules for `String(symbol)` and `x ^ 2.5`, are gone: the one rule covers them.
  - **The run process:** each operation says "no meaning" where it ended the run before, and the code then looks for a method. The code of a call for which the program has no such method carries the number 256 (no method) or 512 (no method
    and no tree), and the run then ends with the same text as before.
  - **A write takes such a method too,** such as `values[places] = other`. Nothing in the first build uses it.
  - **The tests:** [LanguageMeaningTest.jl](../../test/LanguageMeaningTest.jl) compares three groups with stock Julia: the order of each two of 30 values, the places and the tuple of section 1, and 28 methods of other functions, such as
    `length(::Symbol)` and `iterate(::Symbol)`, with exact, open and union types. [OperationServerTest.jl](../../test/OperationServerTest.jl) adds, changes and deletes such methods in a store: each edit compiles and runs only what it reaches.
  - **Known limits, as for a struct:** `push!` of an open value gives no value; the run selects no method by the types in a tuple, such as `Tuple{Int,Int}`; a call with a keyword needs a value of a type of the program.
  - **The trial, the instructions of one open operation** before and after: `items[place]` 405 and 406, `row[place]` 434 and 424, `text[place]` 417 and 411, `a < b` 145 and 139, `isless` 214 and 208, `length` 330 and 332,
    `items[place] = 5` 300 and 302, `a ^ b` 501 and 504, `a + b` 352 and 354. The library, and a method for a list of places, change none of them. The first form needed 15 more for `items[place]`, because it read the table of the
    kinds before the usual index. A `&` in the place of the remainder of a signed number pays for the new test.
  - **The trial, a sort of 10,000 tuples with two numbers:** 5,911 million instructions with `comes_before` of the library, and 3,109 million with an own `isless` of tuples.
  - **The trial, the exact rows** against `main` 2f92472a, measured on the same day: each row of instructions, sizes and memory is less than 0.5 % worse, but three. "Memory that one of 16 programs has alone" moves from run to run: 244 kB on `main`, and 264 and 248 kB here, with a record of 300. "The compiler as a file compiles its source" has 3.75 % more
    instructions (15,380 and 15,958 million), and "CompilerRounds: memory of the work" has 1.77 % more memory.
  - **The cause of the 3.75 % is a tenth search for free memory,** and not the rule. The compiler of `main` compiles the source of this branch with 10 searches and 15,953 million instructions, and the compiler of this branch compiles
    the source of `main` with 9 searches and 15,384 million. So 8 kB more source reach the next search. The branch `commands` has the same jump of both rows. Both compilers give the same machine code for both sources.
  - **The first build of the compiler** has 0.35 to 0.45 % more instructions, the compiler as a file has 0.28 % more bytes. `giulia` has the same size as on `main`, 843,608 bytes.
- [x] **Step 3: the methods in the library.** 10,000 random calls of each form give the value or the error of stock Julia, with `NaN`, `-0.0`, an empty tuple, tuples of different lengths, and places outside of the list.
  - **The methods:** `isless` for two tuples and for two lists and `<` for two tuples stand in [order.gl](../../library/library/order.gl), `isless` for two texts and two symbols in [text.gl](../../library/library/text.gl),
    `items[places]` and `eachindex` of a tuple in [range.gl](../../library/library/range.gl). `comes_before` is gone, and so are the three `isless` of a part of a text: the one for two `AbstractString` takes them.
  - **The random calls** are in [OrderFunctionTest.jl](../../test/OrderFunctionTest.jl): 28 pairs of values in each call, sorts and searches with `lt = isless`, and the items at a list of places, with known and with open types. A run with 10,000 calls of each
    of the seven functions of the program had no difference. [LanguageMeaningTest.jl](../../test/LanguageMeaningTest.jl) now uses the methods of the library, and compares each two of 30 values, also those without an order, and the text of each `BoundsError`.
  - **For lists with items of known types that have no order,** such as `["a"] < [1]`, the run ends with the message of the compiler, and stock Julia throws a `MethodError`. This is the form of each such call in a method with type parameters.
  - **`checkbounds` had two texts that differ from Julia,** which are repaired: a list of places is `[[1, 0]]` and not `[1, 0]`, and `eachindex(items)` is `[1:9]` and not `[Base.OneTo(9)]`.
  - **The sort of 10,000 tuples** needs 2,891 million instructions, and 5,911 million with `comes_before`.
  - **The exact rows** of 36cedecda against 514225f41, whose code `main` 80c05cd08 has: "the compiler as a file compiles its source" has 3.76 % more instructions, "CompilerRounds: memory of the work" 1.76 % more memory, the compiler as a file
    0.29 % more bytes, and its first build 0.35 % more instructions. `giulia` has the same size. The methods of the library change none of them: the numbers are those of step 2. "From an edit of an older program to its results, 1 edits by others" shows 3.42 % more,
    but it moves between 172 and 178 million with the same code.
  - **Fault 191 is repaired in a commit of its own:** `(4:7)[9]` said "attempt to access 0-element UnitRange{Int64}". The print function `count_items` had an empty body when each own list type of the program has an own `show`. The text of a `BoundsError`
    counts the items of these lists too.
  - **The branch needs a new seed.** The seed in git starts a clone of 36cedecda, but the clone then compiles the changed compiler again, and `CloneTest` needs 529 G instructions, with a limit of 490 G. The seed comes after the last merge with `main`.
  - **Not in this step:** `max`, `min`, `maximum` and `minimum` of texts and tuples end with a `MethodError`, as before. `isless` makes one general method possible. `isless` of two tuples with the same names is missing too.
- [x] **Step 4: the documents,** the records and the land. After it, the session of the converter removes its forms.
  - The documents are done: [language.md](../../documentation/package/compiler/language.md#the-own-methods-of-an-operation), [library.md](../../documentation/package/library/library.md#the-order-of-values) and
    [decision 264](../../documentation/design/architecture-decisions.md#264-a-call-without-a-meaning-in-the-language-asks-for-a-method).
  - `main` 99f4183c4 is merged. The new seed (95b739f0d) has 5,392 functions in 5,218,997 bytes, and a second clone writes the same bytes. `CloneTest` passes with 90 % of its limit, and `SeedTest` passes. The exact rows with this seed are those of step 3.
  - **A fault of step 2, which another session found in a trial merge:** `test = >=(k)` stopped the compiler with a `BoundsError`. `has_language_order` asks `has_order_method` also about a call with one value, and
    `has_order_method` read a second value. Now it takes only two values. `TestProgramTest` has a test for `>=(k)`, but it runs here only by its name, and the branch did not run it. `LanguageMeaningTest` now has each comparison
    with one value and with three values, so a file of each local run finds this. The files that the testing guide names for this branch pass: `TestProgramTest`, `ReaderProgramTest`, `LanguageProgramTest`,
    `ReaderComparisonTest` and `KeptAnswerTest`.
  - **The land has the word of the owner** (2026-12-27, "yes to all questions, including the lands and the push"), with 3.76 % more instructions for the compile of the compiler and 1.70 % more memory for it. The seed of the repair
    (5159c99bf) has 5,392 functions in 5,218,933 bytes. Its exact rows: 3.77 % more instructions (15,959 million) and 1.81 % more memory (502,572 kB). The memory moves between 502,060 and 502,572 kB with the same code,
    which is 1.70 to 1.81 % more than `main`.
  - Five records have their new values. The one of "the compiler as a file compiles its source, instructions" has the word of the owner.
  - **The land:** the first run at GitHub was red in one test only, line 212 of `TestRunTest.jl`: 20 tests with a limit of 0.15 s each all ended as too late. The limit now comes from the speed of the machine (8895d8df2). The second run was green, with
    the repair of `HolderTest` (5f14ec62e) in the same land, and `main` moved to 10a525f4c on 2026-12-27.

## 7. The decisions

1. **One rule (B), and no list of cases.** The owner agreed on 2026-12-26. The library then gets each later form without a change of the compiler.
2. **Each program can write such a method too,** as in Julia, and not only the library. The compiler has no other difference between the library and a program.
3. **The first build has the four forms, and `isless` of two texts, two symbols and two lists,** because the code for their order is there. Later: a tuple or a text with a list of places, `items[[true, false]]` and `[1] + [2]`. They need
   only the library then.
