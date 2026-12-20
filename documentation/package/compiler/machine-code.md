# The machine code

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [questions.md](questions.md), [architecture-decisions.md](../../design/architecture-decisions.md)

The compiler writes the code of each function as a text for LLVM. A server gives the text to LLVM and puts the result into the code file as a
*block*. This document says what the code of a function expects from the process that runs it, so that the same block runs in each process:
in a test, in a program that runs, in the server in the language and in an executable.

## The program table

Each function gets the address of the **program table** as a hidden first argument:

- The entry of slot `n` is the address of its function, at `table + 8n`.
- The mark of slot `n` is the byte at `table - n`. A function writes 1 there when it starts.
- A call loads the address from the entry of the slot.

A block starts at a multiple of 64 bytes in the code file. Other programs reach a function through a small
piece of code for its signature, which reads the arguments from memory and writes the result there.

The code holds no address. Each address that it needs comes from the table: of another function, of a description, of a C function, and of the
machine. So a block has the same bytes in each process, and its key can be the hash of its text
([decision 3](../../design/architecture-decisions.md#3-a-call-goes-through-a-table),
[decision 29](../../design/architecture-decisions.md#29-the-text-for-llvm-is-the-key-of-the-machine-code)).

## What belongs to the code

- **Copies.** A function holds a copy of each small function that it calls. The copy marks the slot of the small function.
- **The machine.** The entry of slot 0 holds the address of the machine of the process: the room, which is the free part of a page or of the
  region of memory, and some functions, such as the one that gives more memory and the one that ends the run with a reason.
- **Objects.** A struct that can change, an array and a text is the address of its data. The 8 bytes before the data start with the number of the
  type, in 4 bytes. The highest bit of the other 4 bytes says that C saw the address of the value, and the other 31 bits hold the number of
  `objectid`, or 0 ([decision 98](../../design/architecture-decisions.md#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask)). The number of the type is the number of a slot with a name such as `type Vector{Int}`, so it is the same in each program of a store. The elements of an array lie in a
  block of their own. The 8 bytes before the block hold the number of the type of the array as a negative number, and the next 8 bytes how many elements have room.
- **Descriptions.** The entry of the slot of a type is its description: the kind, the size of a value or of one element, the place of each pointer in it, and
  the abstract types above it. A struct that can not change lies inside another value, so it adds its places to those of the value. Its own description is that
  of its box. An abstract type and `Any` have the kind 4, and no value has it. The compiler writes a description as a constant in a text for
  LLVM, so its block is made in the same way as the block of a C function. The search for free memory reads the descriptions, and `isa` reads the
  abstract types ([decision 90](../../design/architecture-decisions.md#90-the-slot-of-a-type-holds-the-description-of-the-type)).
- **Boxes.** A value in a place of an open type is an address with the number of its type before it
  ([decision 100](../../design/architecture-decisions.md#100-a-value-of-an-open-type-is-an-address-and-a-number-gets-a-box)). A number, a `Bool`, an address for C, a type and a struct that can not change get a box there: a value of its own in
  a page, as a struct that can change. `nothing` is a constant outside the pages, and the search does not follow it. A value of `DataType` is the
  address of the description.
- **C functions.** A C function has a slot, such as `ccall((:strlen, LIBC))`. Its block gives the address of the function.
  The text of this block has the version of the library, so a new library gives it another key.
- **Fixed values.** A `ccall` that gives C the address of a text or of the elements of an array sets the bit of C in the value, so the value does not
  move any more, as in Julia ([decision 96](../../design/architecture-decisions.md#96-a-value-whose-address-c-saw-does-not-move)). A constant text lies in the block of the code, so it gets no bit, and it never
  moves. When C gets an address in another way, for example in a struct, the program calls `fix_address!(x)` before. `free_address!(x)` ends a fix or
  the bit, so the value can move again. Both are functions of the language. The machine keeps a list of the fixed values with a count for each, so two
  fixes need two frees, and `free_address!` of a value without a fix and without the bit ends the run. A search keeps each fixed value alive and at its
  place, and each value with the bit at its place. In stock Julia, both functions only keep the value alive
  ([decision 93](../../design/architecture-decisions.md#93-fix_address-and-free_address-are-functions-that-the-compiler-knows)).

Texts and other constants lie in the block, after the code.

## The machine

The machine of a process holds 19 entries. The first two are the room, and the 18th is the number of the checks. The others are functions of
[Machine.c](../../../runtime/Machine.c) that the code calls through the machine:

| Entry | What it does |
| --- | --- |
| `stop` | ends the run with a reason; it never returns |
| `allocate` | gives memory when the room is too small, or ends the run |
| `grow`, `copy` | gives an array room for more elements; gives a new array with the same elements |
| `make_text` | gives a text with the bytes of an array |
| `compare` | says whether two rows of bytes are equal |
| `find_c_function` | gives the address of a C function, or ends the run |
| `start_call`, `end_call`, `note_write` | only in the code for a traced run ([fault-report.md](../runtime/fault-report.md)) |
| `fix_address`, `free_address`, `search` | for `fix_address!`, `free_address!` and `GC.gc()` |
| `note_c_address` | for a `ccall` with the address of a text or of the elements of an array |
| `compute_object_number` | for `objectid` of a value that can change |
| `arrive_at_check` | after a check that took the number of the checks below 0 |

The head of [LlvmHelper.gl](../../../compiler/LlvmHelper.gl) has the list with the arguments. The reasons of the end of a run have the same
numbers in `LlvmHelper.gl` and in `Machine.c`.

A function with a large frame touches each page of the frame. So a full stack always reaches the pages without access at its end, and the run
ends as `stack_full`. The code calls no function of the C library by itself, because it can hold no address.

## The checks

The code checks at the start of each function that calls a function, and after each block of 1,024 passes of a loop. A check counts down the number
`checks_left` of the machine, and calls `arrive_at_check` when the number goes below 0. So the run process gets control at a known place, also in
a loop without calls. The plan [a program has tasks, files and processes](../../../plan/pending/a-program-has-tasks-files-and-processes.md#6-the-stop-of-a-thread)
uses these places to stop a thread ([decision 59](../../design/architecture-decisions.md#59-a-thread-stops-at-a-check)).

```julia
function add_numbers(count::Int)     # a check at the start, because the function calls `add_small`
    total = 0
    for number in 1:count            # a check after each block of 1,024 passes, when more passes follow
        total = add_small(total, number)
    end
    return total
end

function add_small(first::Int, second::Int)    # no check: the function calls no function
    return first + second
end
```

- **The start.** A function that calls a function of the program checks at its start. A function that calls none does a bounded number of
  steps between the checks of its loops, so it needs no check at its start. A call of the run process, of a C function or of the constructor of a
  struct does not count. A function in a cycle of calls calls a function, so each pass of a recursion checks. The rule reads only the text of the
  function, so a copy of a small function and the code for a traced run have the checks of the function. So the number of the checks depends
  only on the program and its inputs, and not on the copy limit or on the kind of the run. The code of a request follows the same rule.
- **The loops.** A loop runs in blocks of 1,024 passes, and it checks after each block. A `for` loop knows its last pass, so it checks only when
  more passes follow. The passes of a block hold no call, so LLVM keeps what the loop reads in registers, and it can use vector instructions in a
  loop over an array. A `while` loop counts the passes that its block has left in a value at its head.
- **The number.** It is read and written with atomic forms, so LLVM does not keep it in a register, and a 0 that the run process writes reaches
  the next check. The run process gives it 2^62, so the code does not reach 0 by itself. With the setting `GIULIA_SEARCH_EACH_CHECKS` of the tests,
  `arrive_at_check` starts a search ([memory.md](../runtime/memory.md#the-settings-of-the-tests)).

The helper `@count_down` of [LlvmHelper.gl](../../../compiler/LlvmHelper.gl) is the check. A small call costs 0.07 ns more with it, and a loop over
an array or over numbers costs the same. Two loops cost more:

- A `while` loop that LLVM unrolled before costs twice as much, because LLVM does not unroll a loop with two ways out.
- A loop over an array that calls a small function costs 0.19 ns more for each pass. The copy of the function writes its mark in each pass, so
  LLVM reads the length of the array in each pass, and each pass also takes the least of the length and the end of its block.

[The measures](../../../plan/pending/a-program-has-tasks-files-and-processes.md#19-the-checks-part-1-of-step-2) have the numbers.

## The code for two machines

The store keeps the code for two machines. The tests and the programs that run use the code of the processor of this machine. The server in the
language, a seed and an executable use the code of each x86-64 processor
([decision 83](../../design/architecture-decisions.md#83-the-server-and-a-seed-have-the-code-of-each-x86-64-processor)). LLVM makes both from the same text, and the key of a
block holds the machine.

## Copies of small functions

A function holds a copy of each small function that it calls
([decision 18](../../design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)). The setting `copy limit` of the
compiler says how small: the default is 20 ([questions.md](questions.md#the-settings-of-the-compiler)). A copy marks the slot of the small
function, so the marks of a test name each function whose code ran, also as a copy. The text of the copy is a part of the text of the caller,
so an edit of the small function gives the caller another key.

A test that needs the exact calls of a program sets the limit to 0. [testing-guide.md](../../guide/testing-guide.md) names these tests.

## The files

| File | What it does |
| --- | --- |
| [LlvmHelper.gl](../../../compiler/LlvmHelper.gl) | the functions in LLVM that the code of a function can call: the stop, the checks of a condition and the checks of the run process, the memory of a new value |
| [LlvmText.gl](../../../compiler/LlvmText.gl) | the code of statements and calls, and the code for a traced run |
| [LlvmOperation.gl](../../../compiler/LlvmOperation.gl) | the code of the operators and of the functions of the language |
| [CFunction.gl](../../../compiler/CFunction.gl) | the slot and the block of a C function, and the code of a `ccall` |
| [Description.gl](../../../compiler/Description.gl) | the description of a type as a constant for LLVM |
| [CodeText.gl](../../../compiler/CodeText.gl) | the whole text of a function with its copies, and the text of the slot of a C function or of a type |
| [Runtime.h](../../../runtime/Runtime.h), [Machine.c](../../../runtime/Machine.c) | the same layout of a value and the same machine, as the run process sees them |
