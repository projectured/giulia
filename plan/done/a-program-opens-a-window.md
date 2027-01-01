# A program opens a window

> **Status (2026-12-24):** done. A program opens an SDL2 window, draws into it, and gives C a `Ref` for each struct and each result. The owner approved the plan on 2026-12-22 with its
> proposals 1 to 7 (section 2), and the land of step 4 on 2026-12-24. That land is one entry with the limits of a call and with the tuples of each length, and its last merge makes the new
> seed and the records. Section 8 has the measures: the limit of `WindowTest` does not hold.

## 1. The goal

The projectured editor draws its window with the C library SDL2. The owner asked on 2026-12-22 to go ahead of
[the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md), and to make sure that Giulia has all
parts for a program that opens an SDL2 window and draws.

A probe showed that such a program works today (section 3). But it must write each address of C as an `Int`, each struct as an array of numbers, and
each read of the memory of C as a call of `memcpy`. The code of the editor uses the forms of Julia for this, and Giulia does not accept them. No other
plan has them.

This plan answers one question:

**Can a program use a C library such as SDL2 with the forms of Julia, so that a kept test result still equals a new one?**

| Goal | What this plan gives | Step |
|---|---|---|
| a window that continues to work | a test that opens a window without a screen, draws, and compares each pixel with stock Julia | 1 |
| addresses | `Ptr{T}`, `C_NULL`, `==`, `address + n`, and the names of the types of C, such as `Cint` | 2 |
| the memory of C | `unsafe_load`, `unsafe_store!`, `unsafe_string`, and structs with the layout of C | 3 |
| a place for a result of C | `Ref{Cint}(0)` and `Ref(Rect(0, 0, 40, 30))` as arguments of C | 4 |

## 2. What is decided

The owner decided the goal, and agreed on 2026-12-22 to a plan with two parts: the forms of Julia for addresses and for the types of C, and the program of
the probe as a test. All other choices are proposals of the assistant. The owner approved them with the plan on 2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| 1 | **An address comes only from C.** It is `C_NULL`, a result of a C function, a value in the memory of C, or another address with a number added. A program can not make one from a number or from its own array (section 5.2). | `pointer(values)` and `Ptr{T}(n)`, as in Julia. The address of an own array changes from run to run. So a test without a C function could have another result each time, and the store would keep it. |
| 2 | **`Ptr{T}` is a type of the language, as `Vector{T}` is.** `T` is a number, `Cvoid`, another address, or a plain struct (proposal 4). | Wait for the type parameters. The test of a null address and the read of an event then wait for a step that they do not need. |
| 3 | **The names of C mean the type itself.** The reader gives `Int32` for `Cint`, so `show` prints `Int32`. | Keep the short name in the program. Each part that compares two types must then know both names. |
| 4 | **A plain struct has the layout of C.** It can not change, and it holds only numbers, addresses and other plain structs. | A mark at the struct, such as a macro. The layout is that of C already, so a mark adds nothing. |
| 5 | **`unsafe_store!` counts as a C function without the pure declaration,** and a read has no effect outside (section 5.4). | No effect for both. A method could then change the pixels of a window and still say that it only reads. |
| 6 | **`Ref` is an ordinary struct of the library** with a type parameter. A C function takes it as it takes an array. | A type of the compiler, before the type parameters. The editor also uses `Ref` for values that never go to C, such as `Ref{Any}(nothing)`. The compiler would lose this type again soon. |
| 7 | **A struct does not go to C by value.** The message names the way around it. | The rules of the processor for such structs. The editor has one such call, and its struct has 4 bytes: a `UInt32` is the same for C. |

## 3. What the measures showed

**The probe.** A program of about 350 lines on `main` 5503420, with a store of its own, on 2026-12-22. It used SDL 2.32.10 and SDL2_ttf 2.24.0:

| What | Result |
|---|---|
| a window, rectangles, a triangle, a text, and the read of a pixel | right with the drivers `offscreen` and `x11` of SDL. The X11 window was hidden, and it drew with the software renderer and with OpenGL. |
| the same program in Julia 1.14 | the picture of 640 × 480 pixels is equal, pixel by pixel |
| an executable | 180 KB. It opens the window also with the driver `dummy`, which loads no graphics driver. |
| `giulia run` | it took two edits while the window was open, and the next frames had the new color |
| a test with `declares(outside_effect)` | passed |
| one frame with 200 rectangles, a triangle and a text, one run each | 0.18 ms in 60,000 frames with the software renderer; 0.05 ms in 200,000 frames with OpenGL |
| the memory after these frames | 359 MB and 365 MB. The first search starts after 256 MB of new values. |
| an instance with `--no-backup` | draws, also after a request that failed |
| an instance with a backup | After a request that failed, the next draw in the X11 window did not end in 8 s. After `stop`, the process stayed, also with the driver `offscreen`. The probable cause: a thread of the graphics driver does not exist in the copy. |
| `SIGTERM` to a program that reads no event | The program ran on, because SDL makes an event from the signal. The hint `SDL_NO_SIGNAL_HANDLERS` stops this. |

**What the editor uses.** The lines of `source/` of projectured-julia 44e17ce04 with each form, without the lines that are only a comment. A search of the
text counted them:

| Form | Lines | Of these in the SDL backend | In this plan |
|---|---|---|---|
| `Ref(...)`, `Ref{T}(...)` | 135 | 81 | step 4 |
| `Ptr{T}` | 115 | 101 | step 2 |
| `C_NULL` | 93 | 90 | step 2 |
| `unsafe_load` | 27 | 27 | step 3 |
| `pointer(values)` | 18 | 18 | no: 11 give an array to C, which takes the array itself. 7 use an own array as raw memory (section 5.2). |
| `unsafe_string` | 17 | 16 | step 3 |
| `Cstring`, `Cwstring` | 6 | 6 | no: only the code for macOS and Windows |
| `unsafe_store!` | 3 | 3 | step 3 |
| `@cfunction` | 2 | 2 | no: step 4 of [the plan of the tasks](../pending/a-program-has-tasks-files-and-processes.md#8-c-code-that-calls-giulia) |
| a struct by value in a call of C | 1 | 1 | no (proposal 7) |

**What Julia 1.14 does,** from a run of each form:

| Form | Result |
|---|---|
| `address + 1` of a `Ptr{Int32}` | adds 1 byte, and not 4 |
| `unsafe_load(address, 2)` of a `Ptr{Int32}` | the second number: here the place counts the elements |
| `address == C_NULL` with two types of addresses | compares the addresses |
| `address === C_NULL` with a `Ptr{UInt8}` | always `false`, because the types differ |
| `unsafe_string(C_NULL)` | throws an `ArgumentError` |
| an address or an array for a `Ptr` of another type | C takes it |
| a text for a `Ptr{Cvoid}`, or an `Int` for a `Ptr` | a `MethodError` |

## 4. What the language gets

```julia
struct Rect                                   # the layout of SDL_Rect
    x::Cint
    y::Cint
    w::Cint
    h::Cint
end

function open_renderer(window::Ptr{Cvoid})
    renderer = ccall((:SDL_CreateRenderer, SDL), Ptr{Cvoid}, (Ptr{Cvoid}, Cint, UInt32), window, Cint(-1), UInt32(1))
    if renderer == C_NULL
        error(unsafe_string(ccall((:SDL_GetError, SDL), Ptr{UInt8}, ())))
    end
    return renderer
end

function fill_rectangle(renderer::Ptr{Cvoid}, rectangle::Rect)
    ccall((:SDL_RenderFillRect, SDL), Cint, (Ptr{Cvoid}, Ptr{Rect}), renderer, Ref(rectangle))
    return nothing
end
```

Today the first function gets the address as an `Int` and copies the text of the error with `strlen` and `memcpy`. The second one makes the array
`[Int32(x), Int32(y), Int32(width), Int32(height)]`.

| Form | Meaning | Step |
|---|---|---|
| `Ptr{T}` | the type of an address: of an argument, a field, an element of an array, a variable, or a value of an open type | 2 |
| `C_NULL` | the null address, a `Ptr{Cvoid}` | 2 |
| `a == b`, `a != b` | compares two addresses, also of two types | 2 |
| `address + n`, `address - n` | another address, `n` bytes away | 2 |
| `Ptr{T}(address)` | the same address with another type | 2 |
| `Cint`, `Cuint`, `Cshort`, `Cushort`, `Clong`, `Culong`, `Clonglong`, `Culonglong`, `Cchar`, `Cuchar`, `Csize_t`, `Cssize_t`, `Cfloat`, `Cdouble` | the type that Julia gives the name on Linux | 2 |
| `unsafe_load(address)`, `unsafe_load(address, place)` | the number, the address or the plain struct at an address | 3 |
| `unsafe_store!(address, value)`, `unsafe_store!(address, value, place)` | writes such a value | 3 |
| `unsafe_string(address)`, `unsafe_string(address, count)` | a copy of the bytes, up to the byte 0 or with a count | 3 |
| `Ref(value)`, `Ref{T}(value)`, `reference[]`, `reference[] = value` | a place for one value. C gets its address. | 4 |
| `Ref{T}()` | a place that waits for the value of C, such as `Ref{Version}()` | 4 |

**Messages for forms that Julia accepts, or where the result surprises:**

| Form | Message |
|---|---|
| `address === C_NULL` with two types of addresses | this is always `false`; write `==` |
| `unsafe_load` of a `Ptr{Cvoid}` | the address has no type of a value; write `Ptr{Int32}(address)` first |
| `Ptr{T}(n)` of a number, `pointer(values)` | an address comes only from C; a call of C takes the array itself |
| a struct as an argument of C | C gets a struct by its address; a struct of at most 8 bytes can also go as a `UInt32` or a `UInt64` |
| `Ptr{T}` of a text, an array, a `Bool` or a struct that is not plain | the types that `T` can be |

A `Bool` stays out of the memory of C, because a byte of C can hold another value than 0 and 1. As an argument and as a result of a C function it works, as today.

## 5. The design

### 5.1 The types

`Ptr{T}` gets the treatment of `Vector{T}`: its name is a text with the name of `T`, and a rename of `T` changes no use. Today `Ptr{UInt8}` is one fixed name at
12 places of the compiler. It becomes one case of the new rule.

- **An argument of C** with the type `Ptr{T}` takes an address of each type, and an array of numbers, addresses or plain structs. A text goes only
  to a `Ptr{UInt8}` or a `Ptr{Int8}`. A `Ref{S}` goes only to a `Ptr{S}` or a `Ptr{Cvoid}` (section 5.5). This is the rule of Julia.
- **An `Int` stays possible** as the type of an address in a call of C, so the server needs no change.
- **The print** gives `Ptr{Int32}(0x00007f12a4c81010)`, as in Julia. The state of `giulia run` can hold an address, with this text in its JSON.
- **An address of a struct that changed** does not stop the update of an instance, because it holds no value of the struct.

### 5.2 A kept result

The store keeps the result of a test only when the result can not change without an edit. A test that reached a C function without the pure
declaration runs each time.

Proposal 1 is not enough for a read of the memory of C, which step 3 found. `C_NULL + 8` is an address that no C function gave, and a C function with the pure
declaration can give one too. A test that reads memory with such an address reached no C function that counts, so the store would keep its result. So each
of `unsafe_load`, `unsafe_store!` and `unsafe_string` has a slot with its name, and this slot counts as that of a C function without the pure declaration. A test that reached one of
them runs each time. The record of a test needs no new part for it.

**A read of numbers from own bytes** needs no address. SDL writes an event into an array of 56 bytes, and `read_int32(event, 20)` makes a number from
four of them. The 7 lines of the editor that use `pointer` for this get such a function in Julia first. This is the first way of section 3 of the port.

### 5.3 The memory

- **A read or a write is one instruction,** without a check. The address can be at each byte, as in Julia.
- **A wrong address** ends the run with the outcome `crashed`, as a fault in a C function does today. In an instance, the backup takes over.
- **`unsafe_string(C_NULL)`** throws the `ArgumentError` of Julia.
- **An address keeps no value alive.** An array that C keeps after the call needs `fix_address!`, as today
  ([memory.md](../../documentation/package/runtime/memory.md)).
- **The layout of a plain struct** is the one that LLVM gives its fields, with the alignment of each field. On x86-64 this is the layout of C. A test compares
  it with `fieldoffset` and `sizeof` of Julia.

### 5.4 The facts

| | `unsafe_load`, `unsafe_string` | `unsafe_store!` |
|---|---|---|
| no effect outside | yes | no, as with a C function without the pure declaration |
| `reads_only` | yes | no: it can change a value whose address C has |
| the same result each time, step 5 of [the facts](../pending/the-summary-of-a-method-holds-its-facts.md) | no | no |

At the safety level 2, the code of `unsafe_store!` reads the word of the active declaration, as the code of a C function does
([decision 122](../../documentation/design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)).

### 5.5 `Ref`

The design of 2026-12-23, checked on 2026-12-24 against the code of `exact-types` 53ad2688. The owner decided on 2026-12-24 that the compiler knows a `Ref` by its name and its
form. All other points are proposals of the assistant. The two probes behind them ran on `exact-types` 3375a3d5, which has part 2 of the type parameters, and in stock Julia 1.14.

**What works on that branch without a change of the compiler.** A program wrote `Ref` as a struct with two methods, and 16 tests of it passed. They cover numbers, plain structs,
addresses, `Ref{Any}(nothing)`, a field and an argument with a default value of the type `Ref{...}`, a closure that changes a `Ref`, `isa`, `===`, and the `InexactError` of
`Ref{Cint}(3)[] = 2.5`. Only the call of C refused it. So this step needs one file of the library and one new rule of the compiler.

**1. The library** gets the file `library/library/reference.gl`:

```julia
mutable struct Ref{T}
    x::T
end

function Ref{T}() where {T}
    return Ref{T}(Vector{T}(undef, 1)[1])
end

function Base.getindex(reference::Ref{T}) where {T}
    return reference.x
end

function Base.setindex!(reference::Ref{T}, value::S) where {T, S}
    reference.x = value
    return reference
end
```

- **`Ref{T}()` starts with zeros** when `T` is a number, an address or a plain struct. In Julia its bytes can be of any value. The editor uses this form at 8 places, each with a plain struct that C fills.
- **For another `T`,** such as `String`, `Ref{T}()` throws the `UndefRefError` at once. Julia throws it at the first read. No wrong result is possible, and the editor has no such place.
- **The field has the name `x`,** as in Julia.

**2. The call of C** takes a `Ref{S}` where it needs a `Ptr{S}` or a `Ptr{Cvoid}`, when `S` is a number, an address or a plain struct. C gets the address of the field. This is less than
for an array, which goes to a `Ptr` of each type, and it is what Julia does:

| A call of C in stock Julia | Result |
|---|---|
| a `Ref{Int32}` for a `Ptr{Int32}` or a `Ptr{Cvoid}` | C writes into it |
| a `Ref{Int32}` for a `Ptr{UInt8}` or a `Ptr{Int64}` | a `MethodError` |
| a `Vector{Int32}` for a `Ptr{Int64}` | C writes into it |
| another struct that can change, for a `Ptr{Cvoid}` | a `MethodError` |

- **The compiler knows a `Ref` by its name and its form** (the owner, 2026-12-24): a struct that can change, with the name `Ref`, one type parameter, and one field of the
  type of this parameter. The name is the one that a person sees, as for `LIBC_strlen_is_pure`. So a rename of `Ref` gives an error at each call of C that takes one, and no wrong code.
  **Rejected:** each struct that can change goes to C. Stock Julia refuses such a call, so the same program would run only in Giulia.
  **Rejected:** `Ref` as a type of the compiler, as proposal 6 says.
- **The value does not move** while C can have its address. The run process already has the sign for this in each struct that can change, so it does not change.
- **The facts:** C can change the `Ref` and keep its address, so the call changes the object that the variable holds. A pure C function does neither. The step of the write names
  the field, as `Ref{Int32}.x`, which is the text of an assignment `reference.x = value`. So `writes(reference.x)` covers a call of C. A step without a field is a write
  of an array, and then this declaration would not cover it.
- **A condition of a struct** needs no rule here. It can not read what a `Ref` holds, because a `Ref` is another object, and a struct with type parameters has no condition yet.
- **A traced run** notes the write of field 1, so `explain` shows what C changed. For an array it notes each element.
- **`fix_address!` and `free_address!`** take a `Ref` already, because they take each struct that can change.
- **A `Ref{Float64}`,** and one of a struct with a float, counts as a float that C gets or gives.

**Messages:**

| Form | Message |
|---|---|
| a `Ref{Cint}` for a `Ptr{UInt8}` | C needs `Ptr{UInt8}`, and a `Ref{Int32}` goes only to a `Ptr{Int32}` or a `Ptr{Cvoid}` |
| a `Ref{Any}`, a `Ref{Bool}` or a `Ref{String}` for a `Ptr{Cvoid}` | the types that C can have. Julia accepts these, and C then sees the memory of Julia. |
| a `Ref` whose type parameter only the run knows, as in `f(item::Ref)` | C needs `Ptr{Nothing}`, item gives `Ref`. A method with `item::Ref{T}` and `where {T}` is right: its exact code knows the type, and an error names the `T`. |
| a call of C that changes what the `writes` of its method does not have | "this call of C changes ...". The text says "this assignment" now, for an array too. |

**Where the rule goes.** One new function says whether a type is a `Ref` that C can have, and gives the type of its value. It looks for the braces first, which most types do not have.

| Place | Change |
|---|---|
| `gives_address` in `CFunction.gl` | a `Ref{S}` goes to a `Ptr{S}` and to a `Ptr{Cvoid}`, when `is_memory_type` accepts `S` |
| `check_c_argument!` | the messages of the table above |
| `write_c_call!` | after the call, the note of the write of field 1. The sign that the value does not move is there for each argument that is no address. |
| `write_c_address!` | the address of the object is that of the field, so there is no load, as there is for an array |
| the steps of a call of C in `Summary.gl` | the write with its field |
| `describe_write` in `Summary.gl` | the words for a call of C |

`reaches_float` needs no change, because it already goes through the fields of a struct that can change. `describe_break` in `Cause.gl` needs none, because only an array can belong to a condition
of a struct. The step needs no new entry of the machine, helper, kind of node, or fault.

## 6. The test of the window

The program of the probe comes into the repository as `test/WindowProgram.gl`, without its text, because SDL2_ttf is one library more. `test/WindowTest.jl` runs it.

- **No screen.** The program sets the driver `dummy` of SDL and uses the software renderer. So the test needs no display and no graphics driver.
- **What it does:** it opens a window, draws rectangles and a triangle, reads all pixels, puts an event into the queue and takes it out, and closes the window.
- **Three runs:** as a test of the program in the server, as an executable, and in stock Julia. The pixels of the three runs must be equal.
- **A machine without `libSDL2-2.0.so.0`** skips the test, and the output names the library. The run on GitHub
  ([the short tests](the-tests-stay-short-and-github-does-the-heavy-work.md), step 4) installs its package, `libsdl2-2.0-0` on Ubuntu.

Steps 2 to 4 change this program to the new forms. So each step shows its forms in a program that a person can also start with a real window.

## 7. The steps

The number of steps is fixed. Each step ends with all tests green, a new seed when the compiler changed, and the documents up to date.

- [x] **Step 1: the window as a test.** Section 6, with the forms of today. The compiler does not change.
  *Done when* the pixels of the three runs are equal, and a run without the library skips the test with its name.
  **Done on 2026-12-22.** The 76,800 pixels of the three runs are equal. A copy of the test in which one color differed by 1 failed in the server and in the
  executable. What the work found and decided:
  - The server gets the pixels of stock Julia as one number, a hash of all their bytes. The executable writes the bytes to its output, and the test compares each one.
  - The test also checks the colors at 8 places, so three equal pictures that are empty can not pass. It ends the window with the close event and with the
    key Escape.
  - `show_window` of the program opens the window on the screen, for a person.
  - The test command printed nothing for a file that passed, so nobody saw a skipped test. It now prints a line with the reason of each one, for example
    `skipped: …: libSDL2-2.0.so.0 is not on this machine`. The two older skips, for `bwrap` and `objdump`, get this line too.
  - `giulia set` needs the name of a group for this program, because its first comment belongs to the whole file.
  - The test takes 3.4 to 4.0 s with 2 cores, beside other work. The start of the server takes 1.9 s of it, as in each other test with a server. So measure 4
    does not hold on such a machine. Step 3 measures it alone, with 8 cores.
  - The test uses 0.7 % of the budget of all test files. One file can use 13 %.
- [x] **Step 2: addresses and the names of C.** Section 5.1, the forms of step 2 in section 4, and their messages.
  *Done when* each form gives the result of stock Julia in `LanguageProgram.gl`, each message has a test, both servers give the same answers, and an instance, the
  state of `giulia run` and an executable hold an address.
  **Done on 2026-12-22** ([decision 128](../../documentation/design/architecture-decisions.md#128-ptrt-is-a-type-as-vectort-is-and-a-program-makes-no-address-from-a-number)).
  What the work found and decided, as proposals of the assistant:
  - `Ptr{Cvoid}` is `Ptr{Nothing}`, as in Julia, so `show` prints `Ptr{Nothing}`.
  - A plain struct is a target of an address in this step already, and an array of plain structs goes to C. So the program of the window has its structs with
    the names of their fields, such as `Rectangle`, and gives C `[rectangle]`. Step 3 adds the reads and the writes.
  - A struct can hold an address of its own type. The checker finds from the trees of the structs that a struct is plain, because its layout needs this answer.
  - `n + address` and `address - address` get the message of `address + n`. Julia has both, and the editor uses neither.
  - `address === other` with two types is an error with the way around it. Julia gives `false`.
  - The names of C are those of Linux on an x86-64 processor: `Cchar` is `Int8`, and `Clong` is `Int`.
  - The names of C are no names of definitions and of variables, because the reader puts the type into their place.
  - `Int(address)` and `UInt64(address)` are the bits of the address without a check, as in Julia. The random programs of the language have addresses now, and
    they found that `Int` of an address over the largest `Int` ended the run. This fault was older than this step.
  - The server in Julia made the start code of a run without the struct behind an address of the state. An edit of this struct refuses no program that runs.
  - The state of `giulia run` found a fault that was older than this step: the server in the language read past the end of a list of sizes for a state with a
    `Symbol`. The list has a size for each type now, and a test runs such a state in both servers.
- [x] **Step 3: the memory of C.** Sections 5.3 and 5.4, plain structs, and the forms of step 3.
  *Done when* a small C library and a program exchange 1,000 random plain structs with the values and the layout of stock Julia, `explain --facts` gives the
  table of section 5.4, a test shows that a read of a wrong address gives `crashed`, and measures 1 to 4 hold.
  **Done on 2026-12-22** ([decision 147](../../documentation/design/architecture-decisions.md#147-a-read-of-the-memory-of-c-is-one-instruction-and-its-function-counts-as-a-c-function)).
  Section 8 has the results of the measures. What the work found and decided, as proposals of the assistant:
  - An address does not always come from C, as section 5.2 now says. So each of the three functions has a slot with its name, which counts as that of a C
    function without the pure declaration.
  - The 1,000 structs are 25 random types with 40 values each. C, the program and stock Julia agree about each value and about the layout.
  - The code marks the slot at the start of the function that uses the memory, and not at each read. A mark in a loop stops the vector instructions of LLVM.
  - `unsafe_store!` gives no value. Julia gives the address, and the editor does not use it.
  - A read can give another value each time, so it is a no of the fact `same_result`, and a run at the safety level 2 ends when a method that declares
    `same_result` reaches one. A read is no effect outside of the program.
  - A count of `unsafe_string` that is negative, or that no memory can hold, ends the run as full memory does.
  - The program of the window reads its events as a struct, `KeyEvent`, from the memory of C, and the text of an error of SDL with `unsafe_string`.
  - LLVM takes a read or a write of the null address for code that never runs, and can remove the test before it. So each function that uses the memory of C has the attribute
    `null_pointer_is_valid`.
  - `unsafe_string` makes a new text. So it is a no of the fact `makes_nothing`, and its result is fresh.
  - `explain` of a test that failed compares the calls of two runs. When a method gets an address of C as an argument, the two runs have different addresses. So the
    report finds no first call that differs, and names the C functions that can give something else each time. This limit is older than this step, and this
    plan does not remove it.
- [x] **Step 4: `Ref`.** Section 5.5. *Needs* parts 1 and 2 of step 4 of [the plan of the calls](../pending/a-call-selects-its-method-when-the-program-runs.md):
  the type parameters in the text, and their exact types and codes.
  *Done when* the program of the window uses `Ref` for each rectangle and for each result of C, its pixels did not change, and measure 2 holds again.
  The work, in this order. The design and its probes are done since 2026-12-23. The code started on 2026-12-24 on `condition-and-test-sets` 3eac233d, which holds part 2. The owner approved
  the land on 2026-12-24.
  - [x] the file `reference.gl` of the library, with its calls in the comparison of the library. The comparison draws texts and numbers and has no form for a `Ref`. So a program in `LibraryFunctionTest`
    has each use of a `Ref`, and stock Julia runs it with its own one. The groups of the tasks have a test of their own too.
  - [x] the rule for a call of C at the places of the table in section 5.5: the check, the code, the facts with the field, the trace, and the messages, each with a test that
    fails without it; and a test that a `Ref{Float64}` counts as a float
  - [x] a run in which C keeps the address of a `Ref` while a search for free memory moves the other values. The first form of this test also passed without the rule, because a page with a value whose
    address is on the stack does not move. So another object holds the `Ref` now, and it lies in another page. Without the rule, the program then reads the old value after C wrote.
  - [x] the program of the window with `Ref`, and measures 1, 2 and 4 again (section 8). It gives C a `Ref` for each rectangle, for the size of the picture, and for each event. So no event lies in the
    memory of C any more.
  - [x] the documents and the decision 179. The new seed and the records come from the last merge of the entry in which this step lands.
  - [x] the repair of the check before each read of the memory of C, which section 8 describes

**The order with the branches.** The branches `closures` and `fault-exceptions` change the reader, the checker and the facts now. Step 1 touches none of these files.
Step 2 starts after part 1 of the closures is on `main`, which it is since 2026-12-22.

## 8. The measures

The limits are proposals. "Julia" means the same program in Julia on the same machine, after its first run.

| | Measure | Limit |
|---|---|---|
| 1 | the sum of 1,000,000 numbers of 32 bits in the memory of C with `unsafe_load`, median of 100 | 1.2 times the time of Julia |
| 2 | one frame of the program of section 6 with 200 rectangles, median of 1,000 | 1.2 times the time of Julia |
| 3 | the machine code of `LanguageProgram.gl` without its new lines, before and after steps 2 and 3 | equal bytes |
| 4 | the time of `WindowTest` | 2 s |

If a limit does not hold, the report names the cause, and the owner decides how to continue.

The results after step 3, on 2026-12-22, beside other work on the machine. "Julia" is `julia -O2`:

| | Result | Holds |
|---|---|---|
| 1 | 34 µs against 33 to 35 µs in Julia, median of 200. In an executable 159 µs, which is more than 4 times the time of Julia. | yes, but not in an executable |
| 2 | 39 µs against 36 µs in Julia, which is 1.1 times. In an executable 45 µs against 40 µs, which is also 1.1 times. | yes |
| 3 | Step 3 changed no byte of the 398 functions. Step 2 changed one of 382: `run_c_functions` has 88 bytes less, because step 2 removed the wrong check of `Int(address)`. | yes, with this exception |
| 4 | 2.7 to 2.9 s alone with 8 cores, and 3.2 to 3.9 s in a run of all test files. The start of the server takes 1.9 s of it, as in each other test with a server. | no |

The executable is slow in measure 1 because its code is for each x86-64 processor
([decision 83](../../documentation/design/architecture-decisions.md#83-the-server-and-a-seed-have-the-code-of-each-x86-64-processor)). So its vector
instructions work on 128 bits. A test and `giulia run` use the code for the processor of the machine, whose vector instructions work on more bits. Each loop
over numbers has this difference, and not only a loop over the memory of C.

The exact measures of the whole system, on 2026-12-23, against the branch before this one: the compiler as a file is 1.3 % larger, a build needs 1.1 % more instructions, and the
compiler needs 0.55 % fewer for its own source. A round of `CompilerRounds` needs 4.3 % more, because one more search for free memory falls into the three rounds that the
measure counts. Over 12 rounds it is 1.5 %, and on the same source the compiler needs 0.01 % more. The owner accepted the records on 2026-12-22 and 2026-12-23.

The results of step 4, on 2026-12-24, in jobs with 2 cores beside other work on the machine. "Julia" is `julia -O2`, and the executable has the code for the processor of the machine:

| | Result | Holds |
|---|---|---|
| 1 | 34 to 35 µs at the default safety level 2, and 33 to 35 µs at the level 1, against 34 µs in Julia. | yes |
| 2 | 36.3 µs against 34.4 µs in Julia, which is 1.06 times, at the level 2. Each of the 201 rectangles of a frame has a `Ref`. | yes |
| 4 | 2.3 s, with the start of the server | no, as before |

**The check before each read** made measure 1 slow at the level 2 before a repair in this step: 249 to 251 µs. Since the fact `same_result`, each `unsafe_load` at this level first asks whether a
method that declares `same_result` is active. LLVM did not know that the code behind this check ends the run, so it read the word of the machine in each pass and made no vector instructions. Now
the call in `write_read_helper` of `CMemory.gl` is `noreturn`, with `unreachable` behind it. This is true, because the function of the slot tests the same word with the same condition and then calls
`stop`. An executable for each x86-64 processor needs 106 to 107 µs, where it needed 247 to 252 µs. The owner approved the repair on 2026-12-24. The test is "at level 2, a loop that reads the memory
of C has vector instructions" of [LanguageTest.jl](../../test/LanguageTest.jl), which fails without the repair.

## 9. Not in this plan

- **C code that calls Giulia,** `@cfunction`. It is in step 4 of [the plan of the tasks](../pending/a-program-has-tasks-files-and-processes.md). The two uses of the editor are a
  filter for the recording of its calls and code for macOS.
- **A window that answers while an instance waits for a request.** This needs a task, step 2 of the same plan.
- **A window in an instance with a backup.** Section 3 has the fault. [The plan of the update](../pending/a-live-program-takes-a-changed-struct.md) has the way since its
  step 1: the program closes its window before the copy, and the process that continues opens it again, with the options `--close` and `--open`. Until then, `--no-backup` is the way.
- **Numbers such as `0x20` and constants such as `32 | 4`.** They are no part of C. The converter of the port can write the number with its type.
- **The change of a number to the type of an argument of C,** as in `ccall(..., (Cint,), 4)`. Julia does it, and Giulia asks for `Cint(4)`. The converter
  can write it.
- **A tuple in the memory of C,** as the field `data::NTuple{56,UInt8}` of `SDL_Event` in the Julia package of SDL. Its layout is that of an array in C, but a plain struct can not have such a field
  yet. A program writes the fields that it needs, as `KeyEvent` of the test does. The binding of the port can do the same.
- **The address of a `Ref` in a variable,** as in `Base.unsafe_convert(Ptr{SDL_Event}, event)`. The editor has two such lines. Both write one kind of event and give it
  to SDL. Proposal 1 refuses them, and a `Ref` of a struct with the fields of this kind does the same work.
- **`Ref{Cint}` as the type of an argument** in the list of types of a `ccall`, and `Ref(values, place)`. The editor uses none of the two.
- **Fonts, pictures and the backend of the editor.** They belong to the port.

## 10. Risks

- **A struct that does not fit its C header.** Nothing compares the two, as in Julia. A wrong field gives wrong numbers or `crashed`. The program of the window shows
  this only for the structs that it uses.
- **More forms than this plan counts.** The count reads the text of the editor. The converter of the port gives the true list, and each new form needs its own decision.
- **The step for `Ref` comes late,** because the type parameters stand behind the closures. Until then, a program uses an array with one element, which works
  today.
