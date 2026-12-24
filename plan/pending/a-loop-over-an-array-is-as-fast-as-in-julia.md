# A loop over an array is as fast as in Julia

> **Status (2026-12-25):** approved by the owner on 2026-12-25 ("I approve the plan"), with both parts, the check of the index and the kinds of memory, and with the order of
> [section 5](#5-the-steps). Nothing of it is built, and nothing new was measured for it. The proposals of section 2 are the assistant's, and the owner approved them with the plan.
> The start of each step and each land need a word of the owner.

## 1. The goal

A program often reads an array with an index:

```julia
function read_cells(cells::Vector{Cell{Counter}})::Int
    sum = 0
    for index in 1:length(cells)
        sum = sum + cells[index].value.total
    end
    return sum
end
```

**The problem.** Each pass of this loop does work that Julia does one time before the loop. The machine code of both systems for the first two lines of a pass shows it:

```text
Giulia, each pass                               Julia, each pass
    cmp  rdi, rax         is the index inside?
    jae  fault
    mov  r8, [r14]        where are the elements?
    mov  r8, [r8+rdi*8]   read the element           mov  rdi, [rdx+rsi*8]
```

These are three instructions more in each pass. The measure of 2026-12-24 is in
[the plan of the fields](a-field-is-found-by-its-name.md): one read of a field of an element needs 0.432 ns on `main` and 0.388 ns in stock Julia. So Giulia needs 11 % more time, and the requirement
[GR-FAST-CODE](../../documentation/requirement/accepted-requirements.md#gr-fast-code) does not hold for this loop.

**The loss can be much larger in a loop that only computes.** LLVM can add eight numbers with one vector instruction only when a pass has no second way out. The check of the index is such a way out. Two older measures
show the size of this effect in Giulia, for a sum of an array:

| Loop | Time for each element | Source |
|---|---|---|
| `for number in numbers`, no second way out | 0.023 ns | [the plan of the tasks, section 19](a-program-has-tasks-files-and-processes.md#19-the-checks-part-1-of-step-2) |
| the same loop with a call on a rare path in each pass | 0.336 ns | the same section |

Nobody measured the sum with an index, `numbers[index]`. Step 1 does it.

**A write in the loop costs more too.** LLVM does not know that a write of an element leaves the length of the array as it is. So a loop that writes reads the length and the place of the elements again in each pass, for each
array that it uses. A probe of 2026-12-22 gave LLVM this knowledge, and `Fannkuch` needed 14 % less time
([section 20.1 of the plan of the measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md#201-each-change-alone)).

**Where such loops are.** A count of the lines in the sources on 2026-12-25:

| Source | `for` loops | over the indexes of an array: `1:length(a)`, `eachindex(a)` | `while` loops |
|---|---|---|---|
| Giulia: `compiler/`, `server/`, `library/` | 2,469 | 505 | 534 |
| the projectured editor, `source/` | 2,764 | 154 | 449 |

So the compiler is the largest user of this loop, and an edit of a program gets faster with it too. The count says nothing about the time that these loops need. Step 1 measures that.

This plan answers one question:

**Can a loop over an array do the check of the index and the read of the array one time for many passes, so that it is as fast as in Julia, while each program gives the same results and the same errors as today?**

## 2. What is decided

| | Proposal | Rejected |
|---|---|---|
| P1 | **The results and the errors stay the same.** An index outside of the array throws the `BoundsError` at the same pass, with the same index, after the same effects. | A check before the loop that throws at once. The program would then lose the effects of the passes before the fault. |
| P2 | **The compiler tells LLVM four kinds of memory apart:** the numbers of an array (the place of the elements, the length, the room), the elements, the fields of objects, and the words of the run process. A write of one kind does not change another kind. The probe of 2026-12-22 used the same four. | More kinds, one for each type of an element. Two types can have the same memory after a `reinterpret` or in C, and the probe shows that four kinds give the gain. |
| P3 | **Memory that C can use has no kind.** `unsafe_load`, `unsafe_store!` and each call of C can read and write all kinds. | A kind of its own. A pointer of C can point into an array of the program. |
| P4 | **The numbers of an array can always be read.** An array that the program holds has its three numbers, so LLVM can read them before the check of the index. | |
| P5 | **The check of the index moves to the start of a block of 1,024 passes.** A loop already runs in such blocks ([decision 59](../../documentation/design/architecture-decisions.md#59-a-thread-stops-at-a-check)). At the start of a block, the code compares the first and the last index of the block with the length. When both are inside, the passes of the block have no check. Else they have it, as today. | **One check before the whole loop.** Between two blocks, a stop can let another task run, and this task can make the array shorter. A search for free memory can also run there. |
| P6 | **LLVM makes the two forms of the loop** (way B of [section 4.3](#43-the-check-of-the-index)), if step 1 shows the gain. Else the compiler writes both forms itself (way A). | A decision before the probe. The first trial of LLVM's pass had 26 % fewer instructions and needed 30 % more time. |
| P7 | **The program gets no new word.** `@inbounds` of Julia stays out of the language. | `@inbounds`. A wrong index then reads memory of another value, and Giulia promises an error in place of that. |
| P8 | **A loop that is as fast as in Julia is a row of the measures,** with the limit 1.0, so the guard keeps the gain. | A probe that runs one time. |

**Decided before by the owner:** the count of the passes stays in a `while` loop (2026-12-24,
[section 23.8 of the plan of the measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md#238-a-fault-in-the-design-of-the-read-and-other-forms)). This plan does not change that.

## 3. Why LLVM does not do it today

LLVM moves work out of a loop only when it can prove that this changes nothing. Three facts are missing in the text that it gets:

1. **The read of the place of the elements comes after the check of the index.** LLVM does not know that this read is always allowed, so it can not do it before the check.
2. **Each block reads the length again,** because the check between two blocks can run other code. So the length in the block is another value for LLVM than the last index of the loop. It can not see that each index
   is inside, and it keeps the comparison.
3. **All memory is one kind.** A write into an element can change the length as far as LLVM knows. A loop with a write therefore reads the numbers of the array in each pass.

Julia gives LLVM the facts 1 and 3 as notes in the text. It does not have the problem of fact 2, because a loop of Julia has no place to stop.

## 4. The design

### 4.1 The four kinds of memory

LLVM has a note for this, `!tbaa`. The compiler writes it after each read and each write whose kind it knows:

```text
%count = load i64, ptr %count_place, !tbaa !5        the numbers of an array
store double %value, ptr %place, !tbaa !6            an element
%total = load i64, ptr %field, !tbaa !7              a field of an object
%left = load i64, ptr %word, !tbaa !8                a word of the run process
```

- **A place without a known kind gets no note.** This is always right, and only slower.
- **The mark of a function** is a word of the run process. A copy of a small function writes its mark in each pass, so today it forces the loop to read the length again. In a probe in C, the sum with such a mark needed
  0.220 ns for each element, and 0.026 ns without it.
- **A value in new memory.** Memory changes its kind only after a search for free memory, and a search is a call. LLVM moves no read or write over such a call.
- **The start of a change:** [program-losses.patch](../../probe/program-losses.patch) has the notes for the compiler of 2026-12-22. New forms came after it: tuples, exceptions, tasks, fields without a value, and types that a
  run makes. Step 2 goes through each read and each write of today.

### 4.2 The numbers of an array can always be read

The compiler marks the address of an array as one with 24 bytes that can be read. For an argument, this is a word in the head of the function (`dereferenceable`). For an address that the code reads from memory, it is a note at
this read. A place that can be empty, such as `cells[index]` in an array without values, gets the note only after the check that it has a value.

LLVM can then read the place of the elements at the start of the block, also when the check of the index stays.

### 4.3 The check of the index

A block of the loop then has two forms:

```text
start of a block:   first and last index of the block, and the length now
    both inside?    yes: the passes without a check
                    no:  the passes with a check, as today
end of a block:     the check for a stop, and then the next block
```

- **An array that gets shorter in the middle.** Another task runs only at a check for a stop or at a wait. Then the next block reads the new length, takes the slow form, and throws the `BoundsError` at the right pass.
- **An array that gets longer or shorter in the body,** by `push!` or by a call. The length then changes in the loop, so LLVM can not take the comparison out, and the loop stays as it is today.
- **An index that is computed,** such as `left[(i - 1) * 40 + k]` in the inner loop over `k`. The first and the last index of the block come from the first and the last `k`. An index that does not move with the loop in
  equal steps, such as `numbers[order[k]]`, keeps its check.

There are two ways to get the two forms:

| | Way A: the compiler writes both | Way B: LLVM makes both |
|---|---|---|
| How | The compiler looks for an index that is the loop variable, with a fixed number added, and writes the body two times. | LLVM has a pass for this, `irce`. The Julia that we build here runs it before the pass that makes vector instructions. |
| Which loops | only the forms that the compiler knows | each loop that LLVM understands, also a `while` loop and a computed index |
| Cost | new code in the compiler, a longer text for LLVM | the time of the pass for each function, also for one without a loop |
| Known | nothing measured | After all other passes, `MatrixProduct` had 26 % fewer instructions and needed 30 % more time (section 20.3 of the plan of the measures). The vector instructions were already made at that point. |

The server gives LLVM the name of all its passes as one text, `verify,default<O2>`. So way B needs the new pass, with the few passes that prepare the loop for it, before `default<O2>`. The probe tries this place.
Julia's own order has two rules that the probe takes over: a small loop with a known count of passes is unrolled before `irce`, and `irce` comes before the pass that rewrites the counter of a loop
(`IndVarSimplify`), because it does not understand the form after it.

**The proposal** is way B, because it adds no rule to the compiler. Way A is the way out when the time of the compile grows too much, or when the small loops of `MatrixProduct` get slower again.

### 4.4 What each loop gets

| Loop | The check of the index | The read of the length and of the place |
|---|---|---|
| `for index in 1:length(a)` and `eachindex(a)`, with `a[index]` | one time for each block | one time for each block |
| the same with a write `b[index] = …` | one time for each block, for each array | one time for each block |
| `for item in a` | there is none today | one time for each block, also when the body writes a field or copies a small function |
| an inner loop with `a[(i - 1) * n + k]` | one time for each block | one time for each block |
| a `while` loop with `a[index]` | with way B, when LLVM understands the loop; with way A as today | one time for each block |
| a loop with a call that is no copy | as today | again after each call |
| a loop that makes values | as today | again after each value, because a search can run |

A block has at most 1,024 passes. So the work at its start costs less than 0.1 % of a pass.

## 5. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [ ] **Step 1: the probe.** Ten loops in Giulia and in stock Julia from the same text ([section 6](#6-the-loops-of-the-probe)), with today's compiler and with four changed ones: the kinds of memory; the numbers that can
  always be read; both; and both with way B. If way B does not reach the limits of [section 7](#7-the-proof-and-the-measures), a fifth compiler has way A. Each one also gives the time of the compile and the size of the code.
  *Done when* this plan has the table of the ten loops against Julia, the cost of each change, the choice between way A and way B, and the places where the notes of 2026-12-22 are no longer right.
  The owner sees the table before step 2.
- [ ] **Step 2: the kinds of memory and the numbers that can always be read.** The notes for each read and each write whose kind the compiler knows, and a test that finds a read or a write without a note and without a reason.
  *Done when* the proof of [section 7](#7-the-proof-and-the-measures) holds for it, and it is on `main`.
- [ ] **Step 3: the check of the index one time for each block,** in the way that step 1 chose. A test of the machine code shows that the inner loop of `read_cells` has no comparison with the length, and that a loop with a
  `push!` still has it.
  *Done when* the proof holds for it, and it is on `main`.
- [ ] **Step 4: the guard.** A program `measure/ArrayLoops.gl` with four of the ten loops, its rows in the table of the measures, and the limit 1.0 against stock Julia.
  *Done when* a quiet run shows that the limit holds, or the owner accepts the number that it shows. Then this plan moves to `plan/done/`.

**When it starts** (approved with the plan). This plan is not on the way to the tests of the cells, so its jobs give way to those steps. Step 1 can start when the general codes are on `main`, because they change the same files. Step 2 changes
nearly each function that writes text for LLVM, so it starts after the shared entry of the repairs, and it lands alone.

## 6. The loops of the probe

| | Loop | What it shows |
|---|---|---|
| 1 | `sum = sum + numbers[index]` for `Int` | vector instructions |
| 2 | the same for `Float64` | no vector instructions in Julia too, because the order of the additions stays |
| 3 | `cells[index].value.total`, the loop of section 1 | the loop that the cells of the editor use |
| 4 | `target[index] = source[index] * 2` | two arrays and a write |
| 5 | `target[index] = target[index] + source[index]` | two arrays that can be the same one |
| 6 | the inner loop of `MatrixProduct` | a computed index, and only 40 passes |
| 7 | `for item in items` with a write into a field of the item | the kinds of memory without a check of an index |
| 8 | `for index in 1:length(items)` with a call of a small function | the mark of a copy |
| 9 | a `while` loop that looks for a number | what way B does with it |
| 10 | a loop with a `push!` into the array that it reads | nothing changes, and nothing gets slower |

Each loop runs over 8, 40, 1,000 and 100,000 elements. The short ones show the cost of the work at the start of a block.

## 7. The proof and the measures

**The proof.** One difference stops the step until its cause is known.

1. **The results stay the same.** The comparisons `language`, `memory` and `queues` with 200 rounds each, and `executables` with 20. Before step 2, the random programs get loops with an index: over one array and over two, with
   a write, with an index outside of the array, and with an array that a task or the body makes shorter or longer.
2. **A planted fault is found.** Two wrong compilers must fail in the comparisons: one gives a write of the length the kind of an element, and one leaves the check out when only the first index of a block is inside.
3. **The error stays the same:** the index, the length, the line, and the effects of the passes before it, for a fault in the first pass, in the last pass of a block, in the first pass of the next block, and in the last pass of
   the loop.
4. **An array that another task makes shorter** during a stop, in a test and in an executable.

**The limits.**

| Measure | Today | Limit |
|---|---|---|
| each of the loops 1 to 8 of section 6 with 1,000 elements, against stock Julia | loop 3: 1.11; the others are not measured | 1.0, and the error of the measure |
| the same loops with 8 elements, against `main` | | not slower than today |
| the processor time of `Fannkuch` and of `MatrixProduct` against stock Julia, with code for the same processor | about 1.4 and 1.2 | less than today; 1.0 is the target of the plan of the measures |
| no program of the measure gets slower | | 1 % |
| the first build of the compiler, and the compile of its own source, in instructions | the records on `main` | 2 % more; above that, the owner decides |
| the size of `giulia`, of the seed, and of a small executable | the records on `main` | 2 % more; above that, the owner decides |

A count of the instructions is no measure for this plan, because a loop with vector instructions can have fewer instructions and need more time. So the loops are measured in time, on a quiet machine, in turns with Julia.

## 8. What changes in the system

| Part | Change | Step |
|---|---|---|
| [LlvmText.gl](../../compiler/LlvmText.gl), [LlvmOperation.gl](../../compiler/LlvmOperation.gl), [LlvmHelper.gl](../../compiler/LlvmHelper.gl), [LlvmTuple.gl](../../compiler/LlvmTuple.gl) | the note of a kind at each read and write; the word at the address of an array | 2 |
| [Llvm.gl](../../server/Llvm.gl) and `src/Llvm.jl` | the passes, with way B | 3 |
| [LlvmText.gl](../../compiler/LlvmText.gl) | the two forms of a block, with way A | 3 |
| `runtime/` | nothing | |
| [machine-code.md](../../documentation/package/compiler/machine-code.md) | the four kinds of memory, and the check of the index in a loop | 2, 3 |
| the machine code in a store | The text of nearly each function changes, so each store compiles its functions again one time, and each land needs a new seed. | 2, 3 |

## 9. Not in this plan

- **A cheaper check in a `while` loop.** The owner decided that the count stays. A form with one comparison for the length and for the end of the block needed 7 % more time than no check in a probe in C, against 17 % with the
  count. It stays an idea of the plan of the measures.
- **Copies of small functions that hold copies.** They are the other open gain of [section 20](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md#204-the-order-that-these-numbers-suggest): 10 to 15 % for three
  programs. They change other code, and they can come before or after this plan.
- **A loop over a text, a dictionary or a set.**
- **Sums of floats with vector instructions.** They change the order of the additions, and so the last bits of the result. A plain loop of Julia does not do it
  without a word either.

## 10. Risks

| Risk | What the plan does |
|---|---|
| A wrong kind gives a wrong value, in a program far from the fault. | The planted faults, a test that names each read and write without a note, and a place without a sure kind that gets no note. |
| LLVM's pass makes short loops slower. | The loops with 8 and 40 elements in the probe, and way A as the way out. |
| The compile gets slower for each function. | The limits of section 7. Way B can also run only for a function with a loop. |
| A step at the same time changes the same files. | Step 2 waits for the shared entry of the repairs and lands alone. |
| Tasks on real threads come later. Another thread can then change the length during a block. | A block reads the length one time. A search for free memory needs a stop of all threads, so the old elements stay in memory until the block ends. A program that does this has a data race, in Julia too. The step of the threads looks at this again. |

## 11. What the owner decided

**The owner, 2026-12-25:** "I approve the plan". The question before it named two points, and the approval holds for both:

1. **Both parts belong to this plan.** The kinds of memory are the larger work, and they help more programs: each loop with a write, and `Fannkuch` by 14 % in the old probe. Without them, only loops that write nothing get faster.
2. **The order:** the probe after the general codes are on `main`, and the build after the shared entry of the repairs.
