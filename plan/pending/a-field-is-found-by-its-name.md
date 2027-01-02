# A field is found by its name when the program runs

> **Status (2026-12-17):** approved by the owner, who decided its main points in a discussion on the same day. Step 1, the probe, is done: measures 1 to 3
> hold. Measure 4 needs 0.1 ns more than its limit, and the owner accepted this. It is the fourth of five language plans for the port of the projectured editor. The other steps start after the steps of other plans that section 10 names.
> Step 2, the open uses, is done since 2026-12-22. [Section 15](#15-the-design-of-step-2) has its design.
> Step 3, the names as values, is done since 2026-12-24. [Section 16](#16-the-design-of-step-3) has its design.
> Step 5, the lists, came before step 4. It is done, and on `main` since 2026-12-25 with the commit f9a81ffd. [Section 17](#17-the-design-of-step-5) has its design, whose five main points the owner approved on 2026-12-24.
> Step 4, the own `getproperty`, has its code on `main` since 2026-12-25, with the commit 83a85a973. [Section 19](#19-the-design-of-step-4) has its design, which the owner approved on the same day. Its large proof and its measures of times wait until the JSON editor runs. Step 6, the proof, comes last.
> A part of a tuple with names that only the run knows is read by its name since 2026-12-25, for nine tests of the JSON editor. [Section 20](#20-the-design-of-a-part-of-a-tuple-with-names) has the design. Its part 1 is on `main`, and two questions wait for the owner.
> The steps of this plan come after the tests of the cells: [the order of the language plans](a-call-selects-its-method-when-the-program-runs.md#16-the-order-of-the-language-plans).
> Fields without a value, as `new()` leaves them, have a design since 2026-12-24. [Section 18](#18-the-design-of-the-fields-without-a-value) has it. The owner approved it on the same day. Its code starts when step 3 is on `main`.

## 1. The goal

The database gives each field a number, and a use of the field holds this number. So a new name of a field changes one thing. For this, the
compiler must know the struct of the object. Today it always knows it. In the editor, this is true for only 56 % of the uses. And
much of its code gets the name of a field as a value: a path into a document is a list of such names.

This plan answers one question:

**Can code use a field whose struct or whose name it knows only when it runs, be as fast as in Julia, and not break silently when the field gets
another name?**

| Goal | What this plan gives |
|---|---|
| short cycle | A new name compiles only the functions that hold the name as a value, and repeats only the tests that looked for it. |
| the agent knows what to do | The answer to a new name lists each place that can still mean the old one. |
| speed | A read with a known struct is direct, also when the struct has its own `getproperty`. Another read looks into one table. |
| the port of the editor | With the plans A to D, the language has the features of about 93 % of the methods of the editor. |

**The five language plans for the port:** A. [values](the-language-gets-the-values-of-julia.md), such as tuples, symbols and keyword arguments;
B. [types and functions](a-call-selects-its-method-when-the-program-runs.md); C. [memory and faults](the-program-gets-its-memory-back.md);
D. this plan; E. [the outside](a-program-has-tasks-files-and-processes.md), such as files, tasks and threads.

## 2. What is decided

The owner agreed to each of these points on 2026-12-17. An **open use** is `item.size` where the compiler does not know the struct of `item`.

| | Decision |
|---|---|
| 1 | An open use keeps its name, and it finds its field when it runs. The first use for each struct puts the result into the table of selections of plan B. |
| 2 | This table is the record of a test. So after a new name, the tests that used this field by its name run again. |
| 3 | The answer to `rename` lists each open use that can mean the field. The agent changes these uses. |
| 4 | While the program runs, a field as a value is its name. `getfield(x, name)`, `hasfield` and `fieldnames` work as in Julia. |
| 5 | A name that is written with its struct holds the number in the database, and the compiler puts the name of now into the code. |
| 6 | The answer to `rename` also lists each text and each symbol in the program that is equal to the old name. |
| 7 | A struct can have its own `getproperty` and `setproperty!`, as in Julia. |
| 8 | If the struct has a field with this name, `x.title` and `getfield(x, :title)` hold the number of the field, also when the struct has its own `getproperty`. |
| 9 | If the struct has no such field, the use stays open. |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan.

## 3. What the measures showed

**How many uses are open?** [count-open-fields.jl](../../probe/count-open-fields.jl) ran the type analysis of Julia over the methods of the
editor, for their declared types:

| The struct of `x` in `x.name` | Uses | Share |
|---|---|---|
| known | 18,842 | 56 % |
| open, and more than one struct with this name can be meant | 11,905 | 35 % |
| open, and only one struct can be meant today | 2,352 | 7 % |
| open, and no struct of the editor has the name, so it is one of a library or a named tuple | 844 | 2 % |

The count has 50,687 methods with those that macros make, and 3,382 structs. All structs that one macro call makes count as one here. Of the 2,676 names of fields, 1,304 occur in one
such group only.

Giulia can know more types than Julia, for example those of the variables in a closure. But open uses stay normal in such a program.

**How does the editor write the name of a field as a value?** A text count in `source/` on 2026-12-17:

| Form | Places |
|---|---|
| a step of a path with a text, `FieldReferenceStep("children")` | 1,158 |
| a step of a path with the struct beside the field, `@reference ::SyntaxNode.children` | 493 |
| a step with a name from a variable or made from parts, such as `Symbol(role, "_surface_color")` | 173 |
| `getfield(x, :title)`, most often to get the cell in the field | 1,170 |
| `fieldnames(...)` | 87 |

**What does such a read cost?** [field-read-costs.c](../../probe/field-read-costs.c) has the form of this plan: the table of selections of plan B, with the struct and the name as the key.
[field-read-costs.jl](../../probe/field-read-costs.jl) does the same work in Julia. "With cells" means that the struct has its own `getproperty`, which gives what the cell in the field holds. The
first number has the structs and the names in a fixed order, which the processor learns. The second number has them in an order by chance. The unit is ns for each read.

| The compiler knows | Without cells, C | Julia | With cells, C | Julia |
|---|---|---|---|---|
| the struct and the name | 0.2 / 0.2 | 0.2 / 0.2 | 0.8 / 1.0 | 0.5 / 0.8 |
| the same, the two reads without the method | | | 0.7 / 0.9 | 0.6 / 0.8 |
| only the struct | 1.8 / 4.9 | 14 / 19 | 1.8 / 2.0 | 2.2 / 6.3 |
| only the name, and 4 structs occur | 1.7 / 2.6 | 21 / 29 | 2.9 / 7.2 | 8.1 / 16 |
| only the name, and 20 structs occur | 1.6 / 3.2 | 62 / 70 | 2.9 / 10 | 44 / 50 |
| nothing, and 20 structs occur | 1.7 / 2.2 | 66 / 77 | 3.0 / 11 | 44 / 56 |

- **A read by a name is 0.04 to 0.4 of the time of Julia,** but for one case: with cells, a fixed order and a known struct, it is 0.8.
- **A result in a box** costs about 1 ns more. It is needed when the caller does not know that the field holds an `Int`.
- **General code of `getproperty`,** which gets the name as a value, needs 1 to 2 ns more than the code for one name. So a program is not slow when the exact code does not exist yet.
  This does not hold in the real run process: [section 19](#an-open-use) has its times.
- **The first read** for a struct and a name needs 3 ns, because the structs of the probe have only three fields.
- **The own `getproperty` costs only its mark.** The machine code of `x.size` has the same two reads and one write of a byte, which says that the test used the method. This is the cost of each
  function that the compiler copies into its caller.

## 4. What the language gets

| Part | Syntax |
|---|---|
| an open use | `item.size`, `item.size = 3`, where `item` can be of more than one struct |
| the field of a name | `getfield(x, name)`, `setfield!(x, name, value)`, `isdefined(x, name)` |
| the property of a name | `getproperty(x, name)`, `setproperty!(x, name, value)`, `hasproperty`, `propertynames` |
| questions about a struct | `hasfield(T, name)`, `fieldnames(T)`, `fieldcount(T)`, `fieldtype(T, name)` |
| the meaning of `x.title` for a struct | `function Base.getproperty(x::Label, name::Symbol) ... end`, and the same for `setproperty!`, `hasproperty` and `propertynames` |

**The rule stays:** each accepted program gives the result of stock Julia. A use that finds no field throws the `FieldError` of Julia.

## 5. An open use

```julia
abstract type Item end
struct Label <: Item; size::Int; end
struct Icon <: Item; title::String; size::Int; end

function get_size(item::Item)
    return item.size
end
```

The first use for each struct looks for the name in the description of the type, and adds a row to the table of selections of its process. Each later use
finds the row:

| Name | Struct | Field | What the use does |
|---|---|---|---|
| `size` | `Label` | the field with the number `k3f9a2m7qd` | reads an `Int` at byte 0 |
| `size` | `Icon` | the field with the number `p8x2c5n1wb` | reads an `Int` at byte 8 |

- **The machine code of `get_size` holds only the name.** So a new struct, a new field or another layout compiles no open use.
- **A row with the answer "no field"** exists too. `hasfield` and a `FieldError` that a `catch` takes make such rows.
- **The store keeps the rows with the result of a test,** as it keeps the selected methods. After an edit, the test runs again only when a row would be different
  now, or when a function that ran has changed. The record holds the number of the field, its type and its place, because two fields of one type can change their
  places without a change of code.
- **A use is bound as soon as the compiler knows the struct,** also after a test of the type: behind `item isa Label`, `item.size` holds the number.
- **A use stays open when only one struct has the name today.** A struct that comes tomorrow can have it too.
- **The result of an open use** has the type that all fields with this name give, when there is only one. Otherwise it is `Any`. As for a call that
  selects its method, an agent can write the type: `item.size::Int`. The run ends with a `TypeError` when the field has a value of another type.

**Rejected:** each use must know its struct. About 15,000 places of the editor would need a change. **Rejected:** all fields with one name are one thing. A new name
for the field of `Label` then also changes `Icon`.

## 6. A name as a value

- **A name is a symbol,** as in Julia. `getfield(x, name)` uses the same rows as an open use.
- **`fieldnames(Label)` adds a row** with all names in their order. So a new field, another order or a new name repeats the tests that went through
  the fields.
- **A symbol beside its struct is a use of the field.** This holds for `getfield(label, :size)`, `hasfield(Label, :size)` and `fieldtype(Label, :size)`, when the
  struct is known. It also holds for a field in a macro call, such as `@reference ::SyntaxNode.children`. The database holds the number, and `show` writes the name.
- **The code gets the name of now.** A macro that needs the name asks for it, and this question stands in the record of the call. So after a new name, only these
  calls run again, and only the functions whose code holds the name compile again.
- **Each other text or symbol is only a value.** The system does not guess that it means a field. It lists it when an agent changes the name.

**Rejected:** the value is the number of the field. A new name then changes nothing in a running program. But the number belongs to one struct, and most steps of a path do not
say the struct. A step with a number and one with a name could also not be compared.

## 7. A struct that says what `x.title` means

```julia
mutable struct JsonObject
    entries::Cell
end
Base.getproperty(x::JsonObject, name::Symbol) = getfield(x, name)[]

get_entries(object::JsonObject) = object.entries                # what the cell holds
get_entries_cell(object::JsonObject) = getfield(object, :entries)  # the cell
```

- **The two last lines hold the number of the field `entries`.** `getfield` never calls the method.
- **The method gets one code for each name that the text of the program uses,** and the name is known in this code. This is the rule of plan B for type parameters, with a name in place of a type. The compiler
  puts a copy of a small code into the caller, as it does with each small function. So `object.entries` becomes one read of the field and one read of the cell.
  A name that only a test uses, as a value, runs the general code. Codes for such names can come with step 5 of plan B, after the JSON editor.
- **An open use** finds the method when it runs. Its row then names the method, and the code for this name.
- **A method that compares the name,** as in `name === :selection`, needs the name of now. After a new name, the compiler looks at the functions with such a use again. When their
  code stays equal, nothing compiles and no test runs.
- **A name that is no field of the struct** stays open. Four structs of the editor hand such a name on to another value. When the method finds nothing, it decides what
  occurs, as in Julia.

**Rejected:** no own `getproperty`. `object.entries` then gives the cell, and most uses of a document in the editor need a change.

## 8. A new name, a deleted field and a merge

The answer to `giulia rename main --from 811 Label.size width`:

```
{"program": 812, "changes": [{"slot": "Label.width", "change": "renamed", "old_name": "size"}], "errors": [], "blocked_count": 0,
 "open_uses": [{"field": "Label.size", "definitions": [
   {"slot": "get_size(Item)", "lines": ["return item.size"], "tests": 3},
   {"slot": "print_row(Row)", "lines": ["print(row.cell.size)"], "tests": 0}]}],
 "texts": [{"field": "Label.size", "definitions": [{"slot": "make_size_path()", "lines": ["return [\"size\"]"]}]}],
 "tests": {"passed": 41, "problems": [{"test": "test_label()", …}], …}}
```

- **An open use is in the list when the type of its object permits the struct.** Those that a test ran with this struct come first, with the number of these tests.
- **The lists have the limit of each answer,** and the answer says how many entries it left out. `--all` gives all of them, and so does `giulia uses <branch> Label.size`.
- **The agent decides for each place.** It changes the use, or it writes the type of the object. Then the use is bound.
- **A `set` after which a struct has no field with this name any more** gives the same lists. `delete` takes no field.
- **A merge** can bring both sides of the problem: one branch gives `Label.size` another name, and the other one has a new open use `item.size`. This is no
  conflict, because the two changed different things. The answer to the merge has the lists for each field whose name differs from the one in the other branch.

## 9. The cost of an edit

The table says what must occur. 100 functions use the field by its number, 100 by an open use, and 100 tests run the open ones with this struct.

| Edit | Functions that compile | Tests that run |
|---|---|---|
| the field gets another name | 0 | 100, those with the open uses |
| the same, and 10 functions go through the fields with `fieldnames` and `getfield(x, name)` | 0 | 100, and those of the 10 functions |
| a new field at the end of the struct | those that make a value of the struct | their tests, and those that asked for `fieldnames` |
| a new field before the others | those that use the struct by numbers | their tests |
| a new struct with a field of the same name and the same type | 0 | 0 |
| the same with another type, so that the result of the open uses becomes `Any` | those with such a use that has no written type | their tests |
| an open use becomes a bound one | 1 | the tests of this function |
| the own `getproperty` of a struct gets a new body | the functions that hold a copy of it | their tests |

**What the server does** *(2026-12-22, both servers)*. The program has these 200 functions, a test for each one, and one function that makes the value for all tests. The number of compiled
slots also counts the 200 tests, because each one holds a copy of the function that makes the value.

| Edit | Slots that compile | Tests that run | Until the answer of the tests |
|---|---|---|---|
| the field gets another name | 0 | 100, and each one ends with a `FieldError` | 0.06 s |
| the field gets its old name again | 0 | 0, their results are kept | 0.02 s |
| a new field at the end of the struct | 302: the type, the function that makes a value, the 100 that take a value of the struct, and the 200 tests | 200 | 0.6 s |
| a new field before the others | the same 302 | 200 | 1.6 s |
| a new struct with a field of the same name and the same type | 0 | 0 | 0.1 s |
| the same with another type | 200: the 100 functions with an open use and their tests | 100 | 1.3 s |
| an open use becomes a bound one | 2: the function and its test | 1 | 0.1 s |

No function with an open use compiled after a new name, a new field or a new struct with the same type. A function that takes a value of the struct also compiles for a new field at the end,
because the value lies in its arguments and has another size then.

**A name as a value** *(2026-12-23, both servers, [FieldNameServerTest.jl](../../test/FieldNameServerTest.jl))*. No code holds a name, so a new name of a field compiles nothing also in a function with `fieldnames(Label)`. The first
form of this table said 10 functions. The tests that went through the fields of the struct run again, and the tests that went through the fields of another struct do not.

## 10. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the probe.** Done on 2026-12-17. Section 3 has the numbers. A small C program beside the same program in Julia, and no compiler: the table with rows for names, a read by a name that is a value, and
  a struct with cells.
  *Done when* this plan has the numbers for measures 1 to 4 of section 11. **If one of them does not hold, the plan stops for a decision of the owner.**
- [x] **Step 2: the open uses.** Done on 2026-12-22. Section 5, with the record and the `FieldError`.
  *Done when* the rows of section 9 without names as values come from the real server, and each rule of section 5 has a test that compares with stock Julia.
  *Needs* step 2 of plan B, the symbols of plan A, and the exceptions of plan C.
- [x] **Step 3: the names as values.** Done on 2026-12-24. Sections 4, 6 and 16.
  *Done when* each function of section 4 has a test that compares with stock Julia, and a new name repeats each test that went through the fields of the struct, and no other one.
  A field in a macro call, such as `@reference ::SyntaxNode.children`, is not in this step. It comes with step 4 of
  [the plan of the macros](the-macros-are-a-program-of-their-own.md), which starts after the JSON editor runs.
- [ ] **Step 4: the own `getproperty`.** Section 7.
  *Done when* each rule of section 7 has a test that compares with stock Julia, and the machine code of `object.entries` has no call.
  *Needs* the exact and the general codes of step 4 of plan B, which are on `main`. [Section 19](#19-the-design-of-step-4) has the design and its five parts.
- [x] **Step 5: the lists.** Done on 2026-12-25. Sections 8 and 17, for `rename`, `set`, `merge` and `uses`.
  *Done when* for 1,000 random new names, each test that then fails with a `FieldError` ran a place that the lists have, but for names that the code makes from parts.
  It came before step 4, which waits for the general code of plan B. The step landed in one commit with the fields without a value, and the comparison `field-renames` was green there. Its new measure, a new name of a field with 1,000 open uses,
  has the record 72,866,087 instructions.
- [ ] **Step 6: the proof and the measures.** Section 11, with a report in this plan.
- [x] **Step 7: the fields without a value.** [Section 18](#18-the-design-of-the-fields-without-a-value) has the design, which the owner approved on 2026-12-24, and its five parts.

## 11. The proof and the measures

**The proof.** 10,000 random edits of random programs with all parts of section 4, with new names, deleted fields and merges. Five things must hold:

1. each kept result is equal to one of an empty store;
2. each test gives the result of stock Julia, also when it throws a `FieldError`;
3. a use that holds a number means the same field before and after each new name;
4. the text that `show` gives comes back with the same numbers;
5. each test gives the same result when each use of a field goes through the table.

One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. The last column has the numbers of the C program of step 1, with a fixed order / with an order by chance.

| | Measure | Limit | Step 1 |
|---|---|---|---|
| 1 | an open use, when 4 structs occur, without cells / with cells | the time of Julia: 20.7 / 8.4 ns | without cells 1.7 / 2.6 ns, with cells 2.9 / 7.2 ns |
| 2 | the same, when 20 structs occur | half the time of Julia: 32 / 22 ns | without cells 1.6 / 3.2 ns, with cells 2.9 / 10 ns |
| 3 | a read by a name that is a value, when the struct is known, without cells / with cells | the time of Julia: 13.5 / 2.4 ns | without cells 1.8 / 4.9 ns, with cells 1.8 / 2.0 ns |
| 4 | `object.entries` with a known struct that has its own `getproperty` | the time of the same two reads without the method | 0.1 ns more, for the mark of the method. The owner accepted it on 2026-12-17 |
| 5 | `rename` of a field in a program with 10,000 functions, 1,000 of them with an open use of this name, with its lists | 50 ms | measured in step 5: 43 ms |
| 6 | the compile of the compiler by itself, which uses no new part | 2 % slower than before this plan | |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 12. What changes in the system

- **The compiler** binds a field with the types that it finds, and keeps the name where it finds none. It gets questions for the fields with a name, the names of a struct, and the own
  `getproperty` of a struct.
- **The run process** gets the rows for names in its table of selections, and the names of now of the fields beside its program table.
- **The record of a test** holds the rows for names.
- **The database** keeps an open use as a name, and a symbol beside its struct as a number.
- **The commands** `rename`, `set` and `merge` give the lists, and `uses` of a field gives them too.
- **The documents** get the new parts in the anatomy. Decisions 53 to 55 become "built".

## 13. Not in this plan

- **A named tuple.** Its names are a part of its type. Plan A.
- **A name in a module,** such as `Base.length`. Giulia has no modules, and the converter binds these names.
- **The names in a running editor.** Its paths hold the names that the fields had. The agent makes them new at an update, as each other data that is old.
- **The names in a saved file.** A file that holds an old name needs a conversion, as in Julia.

## 14. Risks

- **A name that the code makes from parts** is in no list, such as `Symbol(role, "_surface_color")`. Only a test finds it, and only when the code does not take a
  default for a path that leads to no place. The port can write such code in another form.
- **Long lists.** For a name such as `value`, the list can have hundreds of places, and most of them do not mean this field. The uses that a test ran come first. If agents
  still do not read the list, the names of the fields must become more exact.
- **The types that Giulia does not find.** If it knows fewer structs than Julia, more uses are open, and the program is slower. The daily report of the converter counts them.
- **An own `getproperty` can do everything,** for example write a file. So a reader can not know from `x.title` alone that it only reads. This is the same in Julia.
- **A default hides a fault.** A path with an old name often gives a default and no exception. The test then fails later, or not at all. The record still knows that the test looked
  for this name, so the test runs again.

## 15. The design of step 2

The owner agreed to the four decisions and to the smaller points on 2026-12-22. The parts and the forms in the compiler are proposals of the assistant.

**The four decisions:**

1. **The names of the fields come beside the program table,** as the names of the types do. No description of a type and no code holds a name of a field that has a
   number. So a new name compiles nothing. A run gets these names only when its code has a use that needs them.
   *Rejected:* the names in the descriptions. A new name then changes the block of the type.
2. **A use with a number whose object gets an open type has an error** until an agent writes the use again. The system does not put the name back, because the
   use then means another thing. The other way stays automatic: an open use gets its number when the compiler knows the struct.
3. **`x.size` with `x::Union{Nothing,Label}` holds the number,** when the union has exactly one struct and each other member is a type without fields: `Nothing`, a number, `Bool`,
   `Char`, `String`, `Symbol` or an address. With `nothing`, the run throws `FieldError(Nothing, :size)`. A union of two structs stays open.
4. **The type of the result is the join of the types of the fields with this name,** from only the structs that the object can be. One type gives this type, and two types give the
   same join as the results of a call that selects its method.

**The smaller points:**

- When no struct that the object can be has the field, the use has an error, as a use of a field that a known struct does not have. An edit that deletes the last such field gives
  the use this error too. The store takes a method with an error, so the edit itself is not refused.
- A field that only Julia has, such as the `size` of an array, ends the run, and no `catch` takes this end.
- `item.size = 3` is in this step. The value must have the type of the field. Another type, and a struct that can not change, end the run without a `catch`, until numbers convert.
- For `declares(writes, ...)`, an open write changes the whole object. A `requires` and a `provides` can read an open field.
- `FieldError` is a type of the language, with the fields `type::DataType` and `field::Symbol`.
- Until step 5, the answer to `rename` does not list the open uses.

**The meetings with other work,** found by the merge with `main` on 2026-12-23. These are decisions of the assistant:

- **Closures.** In Julia, each variable from outside that a closure uses is a field of it. The language does not have these fields, so a use that finds one ends the run without a `catch`.
- **Tuples.** A field with a tuple type holds the parts in the struct. A read by a name gives the open tuple, and a write by a name compares the types of the parts and puts each part into its
  place. A tuple itself has no field with a name, and the run ended there without a `catch`. Since step 2 of [part 6.2b](the-language-gets-the-values-of-julia.md#how-step-2-of-part-62b-is-built), it throws the `FieldError` of Julia, when the
  program of the run can not change.
- **`WeakRef`.** Its field `value` is found by its name too. So the fact "the same result each time" is unknown for a method with a use such as `item.value`, and the method can declare it. The run then ends at the read of a `WeakRef`.
- **The calls that waited.** The list of a run that ended has the expression of the use, such as `item.size`, when the value does not have the field.
- **A write marks the slot of the type** *(decided and done 2026-12-23, with the merge of `supertype-results`)*. The servers put each marked type into the record of a test as `type Item`.
  So `write_field` and `can_hold_type` only set the mark, and the table of selections has no row without types.
- **A field that the run finds by its name breaks `exact_types`** *(done 2026-12-23, with the merge of `small-forms`)*, as the plan of
  [the restrictions](a-function-keeps-a-set-of-restrictions.md) says. A use of a union with one struct does not break it, because the compiler knows the field. The read of a field
  `value` that can be the one of a `WeakRef` has a step of its own, `STEP_OPEN_READ`, because the target of `STEP_RUN_READ` now means an object from outside.
- **A write changes a number when all fields of its name have one type of numbers** *(done 2026-12-23, with the merge of `two-kinds-of-numbers`)*, because the compiler knows the type then.
  The code asks for the field first, so a value without it gives a `FieldError` before a number that does not fit gives an `InexactError`, as in Julia. The run process itself converts
  no value: a write into fields with different types still ends the run there.
- **The land needs a new seed,** because `FieldError` changes the numbers of the types: a clone compiles itself one time more, and `CloneTest` then needs 13.6 % of the budget, over
  its limit of 13 %. The seed is the second one of a chain, after the last merge with `main`.

**The parts.** Each part ends with its test files green and one commit.

- [x] **Part 1: the compiler finds the field.** *(done 2026-12-22)* An input gives the structs that have a field with a name. The binder gives it only for the names of open uses, so a program without
  an open use pays nothing. A question gives what a use finds in a type: the type of the result, and for an exact struct also the number of the field. A new struct with a field that
  fits changes no answer of this question, so it checks no method again. The checker and the binder follow the four decisions.
  - The input is `ASK_FIELD_STRUCTS` and the question is `ASK_FIELD`, in [OpenField.gl](../../compiler/OpenField.gl).
  - The answer for a struct also has the place of the field. When two fields of one type change their places, no code changes, and a use by a name reads another part of the
    value. So the place must be in the key of a kept result.
  - An edit looks only at the methods that it gives and at those whose answer changed (`list_changed_field_users`), and not at each open use of the program.
- [x] **Part 2: the run.** *(done 2026-12-22)* A slot `field size` names the use in the code. The run process looks for the name in the names of the struct, and keeps the place in its table of
  selections. It gets the read, the write, the `FieldError` and the ends without a `catch`.
  - The machine has three entries: `find_field` gives an address when all fields with the name have one exact type, `read_field` gives a value of an open type, and `write_field` compares
    the type of the new value with the type of the field.
  - The compiler also takes `read_field` when the result is a tuple type with a part of an open type, and changes the value into this type. The type `Tuple{Any,Int}` is no open type,
    but it is the result for fields of the types `Tuple{Any,Int}` and `Tuple{Int,Int}`, and their values lie in memory in two ways. With a direct read, the number of the second field was an
    address, and the process ended with signal 11 *(found by the work on the facts and repaired 2026-12-23)*. The result does not become `Any`, because an index needs a tuple type.
    In 40 of 320 random programs, two structs now have a first field of such types, and the comparison `language` finds the fault in its first 4 rounds.
  - A request gives the names of the fields of a type with the negative number of its slot. A mark before a name says that only Julia has the field.
  - A new name empties the table of selections, because a row holds the place of a field for the old names.
  - A write reads the abstract types above the type of the new value from its description. So it marks the slot of this type, and the key of a kept result has the description.
  - Both servers send these names with a run of tests, `giulia run`, an executable and a seed, because one function makes the names for all of them. Part 4 tests the runs that take updates.
- [x] **Part 3: the record of a test.** *(done 2026-12-22)* A row holds the name and the struct. Its key is the answer of the question of part 1, with the number and the type of the field. Both servers keep and compare it.
  - The name of a row is `found size(Item)`. A write adds a row `type Item` for each description that it reads, because a new abstract type above a struct can change what the write does.
  - `rename` still runs no test, and its answer says nothing about them. The next `giulia test` repeats the tests that found the field by its name. Step 5 puts the open uses into the answer.
- [x] **Part 4: each other run.** *(done 2026-12-22)* The names reach a traced run, `giulia run`, an instance with its updates, an executable and a seed. In a traced run, the old and the new program have names of their own.
  - A variable of an instance can hold a value whose struct a later request does not name. So a request with an open use gets the description and the names of each struct that a run of
    the store had.
  - A new name of a field changes no code, also not the code of a function that holds a copy of the one with the use. So the report of a failed test asks two things: does the normal code
    of a function, with its copies, find another field, and does its own code. The first one gives the function its traced code, and the second one makes it a changed call. The same
    holds for a copy of a function that asks `hasmethod`, for which the report had no first difference before.
  - The structs with a field are an input of the compiler, which a compiler from before this step did not give. So a check of a stored program by another compiler gives them again.
- [x] **Part 5: the proof of the step.** *(done 2026-12-22)* The rows of section 9 without names as values come from the real server. Random edits compare the kept results with those of an empty store. The documents are up to date.
  - The random programs of the comparison `proof` find fields by their names, and more of its edits give a field a name that another struct has, or change the order of the fields. The programs
    of the whole language describe a struct with functions that find its fields by their names.
  - The proof had to show that it finds a fault. With a key of a kept result that does not say what a use found, the first form of the edits found nothing in 6 rounds, and the form of now
    found it in 1 of 8 rounds. The tests with fixed edits in `test/OpenValueProgram.jl` find it each time.
  - The stronger edits found a gap: after a new name or a merge, a struct can have two fields with one name, and the compiler and the run took the first one. The run now ends there, as the
    compiler gives an error when it knows the struct.
  - Julia converts a `Bool` to the type of a field `Int`, and the default constructor of the language does not. A value that a use finds by its name can be such a `Bool`, so the
    structs of the comparison `proof` have a constructor without the conversion in Julia. The merge of `two-kinds-of-numbers` took this rule away
    (2026-12-23), because the default constructor now changes a number into the type of its field.
- [x] **Part 6: the cost.** *(done 2026-12-23)* The exact measures of the merged branch compare with the records of `main`. 34 records are worse and two are better.
  - The owner accepted the 18 records that are more than 2 % worse on 2026-12-23. Fourteen of them are sizes: the three new functions of the run process need about 5 kB, and each executable
    has them. The compiler as a file needs 2.4 % more instructions for its own source, which is larger. An edit of an older program and the `set` before a build are 2.4 to 2.7 % worse,
    and 1.0 to 1.7 % of this was on `main` before.
  - The report of a failed test was 7 % worse, because it read the code of each function to find its data. It reads the code now only when a run asks `hasmethod` or finds a field by its
    name, and is 11 % better than its record.
  - An `evaluate` was 2 % worse, because it asked the store for the fields of each struct of the language that its code reaches. A request with an open use gives them now, as it does for
    the structs of the program. So an `evaluate` without an open use asks nothing more.
  - The report compares the data of the two programs first: the blocks `methods f(T)` and `has f(T)`, and what each field that is used by its name finds in each type. It reads code
    only when some data changed, and then only the code of one program *(repaired 2026-12-23, after the land)*. The server in Julia holds one program at a time, and its report went from
    one program to the other for each function that did not change. For the compiler with an edit of about 100 functions, this was about 5 ms and 11.5 MB for each function, and one
    round of the comparison `harmless` with the seed 71000 needed more than 8,000 MB. It needs 3,511 MB now, and 3,379 MB before step 2. In the server in Giulia, an open use in a
    program of 2,000 functions cost 2.4 % of the instructions of a report, and costs 0.2 % now. `Questions.change_count` counts the changes of the program for the test.

## 16. The design of step 3

Written on 2026-12-23 by the assistant, before the code. The points are decisions of the assistant inside sections 2, 4 and 6. The owner decided one point, [what `fieldnames` gives](#the-decision-of-the-owner) when only the run knows the type.
The rules follow stock Julia 1.14, from a run of 120 calls on this day.

**What the editor uses.** A count with the parser of Julia in its 934 source files:

| Function | Uses | The form |
|---|---|---|
| `getfield` | 1,354 | 1,170 with a symbol in the text, about 175 with a name that is a value, about 9 with a number |
| `fieldnames` | 85 | 56 with `typeof(x)`; 44 stand in a `for` and 14 in a comprehension |
| `hasfield` | 81 | 67 with `typeof(x)`; 47 with a symbol in the text |
| `isdefined` | 42 | 9 with a symbol in the text |
| `fieldtype`, `fieldcount`, `setfield!` | 12, 8, 2 | most with a type or a name that is a value |

### A symbol beside its struct

- **The second value of `getfield`, `setfield!`, `isdefined`, `hasfield` and `fieldtype` is a use of the field when it is a symbol in the text.** The tree has a node of its own for it, `NODE_FIELD_NAME`, so a symbol such as `:size` at another
  place stays a value. When the compiler knows the struct, the database holds the number, `show` writes `:size`, and `uses` finds it. A new name changes nothing in such a function.
- **Without a known struct, it keeps its name,** as `item.size` does, and `getfield(item, :size)` has the same rules and the same rows as `item.size`.
- **What the compiler knows, it computes:** `getfield(label, :size)` is a direct read, `hasfield(Label, :size)` and `isdefined(label, :size)` are `true`, `fieldtype(Label, :size)` is the type, and `fieldcount(Label)` is a number.
  The code holds no name of a field.
- **`hasfield(Label, :depth)` is `false` when no field has the name.** This is no error, because the program asks for it. When `Label` gets such a field later, the symbol gets its number, as each open use does.
- **A deleted field** leaves an error at each of these uses, also in `hasfield`, because the use holds the number of a field that is gone.

### A name that is a value

- **`getfield(x, name)`** looks for the field when the program runs. With a known struct, the result has the type that `item.size` would have for the types of all fields of the struct. Else it is `Any`.
- **`setfield!(x, name, value)` changes no number,** as in Julia: `setfield!(counter, :total, 1.0)` throws a `TypeError` for a field of the type `Int`, and `counter.total = 1.0` writes 1. It gives the value. When the compiler knows the
  field and the type of the value, and they do not fit, the use has an error.
- **`hasfield`, `fieldnames`, `fieldcount` and `fieldtype`** take each value of the type `DataType`: the name of a type, `typeof(x)`, or a variable. `fieldnames` and `fieldcount` of an abstract type throw the `ArgumentError` of Julia, and
  `fieldtype` of a missing field throws its `FieldError`.
- **The run ends without a `catch`** where the language has less than Julia, as for `item.size`: for a field that only Julia has, for a struct that can not change, for a tuple as `x`, and for a `Task` and a `Base.Condition`. A `Task` has other
  fields in Julia: `task.state` is no field there, so `getfield(task, :state)` throws in Julia.
- **`setfield!` of a value that can not change ends the run,** also for `nothing` with `x::Union{Nothing,Sheet}`. Julia throws an `ErrorException` there, and a `catch` of the program must not take another exception.
- **`Task` and `Base.Condition` are refused in the text** when the compiler knows the type.
- **The condition of a struct refuses `getfield(list, :count)`** in this step, because the check of a `maintains` finds what it reads by `list.count`.
- **`fieldtype` gives no union.** A union is no value in the language, so the use has an error, or the run ends. It also takes no exception of the language, because some of their fields have another type in Julia: `msg` is an
  `AbstractString` there.
- **A number in place of the name** is refused with a message, as in `getfield(x, 1)`.
- **A field without a value is not in this step.** `new(...)` takes a value for each field, so `isdefined(x, name)` is the same as `hasfield(typeof(x), name)`. The cells of the editor need more: `new{T}()` in
  `ReactiveCell.jl` leaves `value` without a value, and three places ask `isdefined(c, :value)`. The owner decided on 2026-12-24 that the language gets such fields.
  [Section 18](#18-the-design-of-the-fields-without-a-value) has the design, which waits for an approval.

### The run and the record

- **The names come beside the program table,** as [section 15](#15-the-design-of-step-2) says. A code that looks for a name that is a value has the slot `field ()`, which names no field. So both servers send the names for it without a new rule.
- **A row of the table of selections** has the symbol in its key. A process has one address for each symbol and keeps it until its end.
- **The record of a test** gets `found size(Label)` for a name that was looked for, also when the struct does not have it, and `found (Label)` for `fieldnames` and `fieldcount`. The key of the second one is the list of all names in their
  order. Both keys are answers of the question `ASK_FIELD`, so no new question comes. A `fieldcount` of a type that only the run knows also repeats its test after a new name, although the count is the same.
- **The run writes the bytes of the name into the record,** because a symbol is an address of one process. The row of a use with a name that is a value has the slot `field ()`, the type, the count of the bytes and the bytes.
- **A mark `:` before the names of a type of the language** says that Julia can have other types there, so `fieldtype` ends the run. The marks `.` and `-` are from step 2.
- **Two fields of one name end the run** in each of these functions but `fieldcount`, as for `item.size`. The random comparison `proof` needs the same rule for stock Julia, where each of the two names has its number.
- **A name that no field can have,** such as `Symbol("a b")`, leaves no row in the record, because no edit can make such a field.
- **`fieldnames(Label)` asks the run too,** as section 6 says. So a new name compiles nothing, and repeats the tests that went through the fields.
- **The report of a failed test** compares what `found (Label)` gives in the two programs for each type, as it does for each use by a name.

### The facts of a method

- `hasfield`, `fieldnames`, `fieldcount` and `fieldtype` only read a type. `getfield` reads the object, and `setfield!` changes the whole object when the compiler does not know the field.
- **A write of a field that only the run finds can make a value,** also a plain `item.pair = value`. The field can have the type `Tuple{Any,Int}`, and then each number of the tuple `(1, 2)` gets a box in the
  field. So such a write breaks `makes_nothing` when a field with this name has a tuple type with an open part, and the new value can be a tuple. When the compiler knows no field and no struct, each value that can be a
  tuple breaks it.
- A name that is a value breaks `exact_types`, as a field that the run finds by its name does. `getfield(x, name)` of a value that can be a `WeakRef` can give another result each time.

### The decision of the owner

**When only the run knows the type of `x`, `fieldnames(typeof(x))` gives the tuple of Julia with the type `Any`.** The owner decided this on 2026-12-23. A `for` over the call itself gets symbols. Julia gives a tuple with one symbol for each field. The language has no type for a tuple of unknown length yet. It comes with part 6.2 of
[the values](the-language-gets-the-values-of-julia.md#part-6-tuples-and-named-tuples), which waits for the type parameters. For a known type, such as `fieldnames(Label)`, there is no question: the result is `Tuple{Symbol,Symbol}`.

| | Way | What works in this step |
|---|---|---|
| chosen | the tuple of Julia with the type `Any` | `for name in fieldnames(typeof(x))`: 44 of the 85 uses are a `for`. The 14 comprehensions need a form that the language does not have. `names[1]` and `name in names` come with part 6.2. |
| rejected | this form is refused until part 6.2 | none of them |
| rejected | a `Vector{Symbol}` | more of them, but `fieldnames(T) == (:size,)` and `isa` give another result than Julia |

**The owner changed the loop on 2026-12-30:** a name in `for name in fieldnames(typeof(x))` has the type `Union{Int,Symbol}` ([decision 341](../../documentation/design/architecture-decisions.md#341-a-name-of-a-field-in-a-loop-is-a-symbol-or-a-number)).

The value is the same as after part 6.2, so no program changes then: only its type gets more exact. An array breaks the rule that each accepted program gives the result of Julia.

### The parts

Their number is fixed. Each part ends with its test files green and one commit. The node `NODE_FIELD_NAME` has the number 58, and the entries of the run process have the numbers 159 to
162. The four functions in the machine code that call them have the numbers 93 to 96 in [LlvmHelper.gl](../../compiler/LlvmHelper.gl), because this list can have no gap. The code starts after the branches `function-restrictions` and `struct-conditions` are on `main`, because they change the same files.

- [x] **Part 1: the text.** *(done 2026-12-23)* The six new names, the node for a symbol beside its struct, its number in the database, `show`, `uses` and `rename`.
- [x] **Part 2: what the compiler knows.** *(done 2026-12-23)* The check, the facts and the code for each function with a known struct and a symbol in the text. `FieldName.gl` has the check and the code.
- [x] **Part 3: the run.** *(done 2026-12-23)* The four entries of the run process, and the record of a test in both servers.
- [x] **Part 4: each other run.** *(done 2026-12-23)* The report of a failed test, an instance with its updates, `giulia run` and an executable. A seed gets the names as an executable does; the seed of the merged branch shows it in part 6.
- [x] **Part 5: the proof of the step.** *(done 2026-12-23)* Each function has a test that compares with stock Julia. The random programs use all functions, and the random edits of the comparison `proof` give fields new names. The documents are up to date.
  The random programs found that two checks did not know the new entries: the one of the memory, and the one of `exact_types`. They found no wrong result. `fieldnames(Label)` keeps `exact_types`, because the compiler knows the type.
  The large rounds of the night then found one wrong fact: the compiler said that `setfield!(x, name, value)` makes no value, and the run made a box for a part of a tuple. The plain write
  `x.pair = value` had the same fault since step 2. They also found two gaps in the comparisons themselves: the check of a fresh result did not know that a part of a tuple can lie in a box, and the
  comparison `proof` did not know that stock Julia stops at a condition without a `Bool`.
- [x] **Part 6: the cost.** *(done 2026-12-24)* The seed and the exact measures were made one time for three branches together: this one, `four-signs` and `own-show`. Their table, with the worse rows, is in
  [the plan of the values](the-language-gets-the-values-of-julia.md). The owner accepted these rows and approved the land on 2026-12-24.

### Methods with type parameters

`main` got the own check of a method with type parameters, and exact codes that stop because of their types, while this step was in work. The merge of 2026-12-24 brought both together:

- `getfield`, `setfield!`, `isdefined`, `hasfield` and `fieldtype` know the fields of `Slot{T}` in the own check of a method, as `slot.value` does. So a new name of the field changes
  these uses too, and a field that the struct does not have for any `T` is an error of the method.
- For a value of the type `T` alone, the own check says nothing. Each exact code finds the field. When its type has no such field, `getfield(x, :size)` throws a `FieldError`, as in Julia.
- The four helpers of this step have the numbers 93 to 96, and those of the random numbers have 97 to 99. The entries of the machine stay: 143 to 145 and 159 to 162.

## 17. The design of step 5

Written on 2026-12-24 by the assistant, before the code. [Section 8](#8-a-new-name-a-deleted-field-and-a-merge) says what the lists are. Decision 184 is for this step.

### The decisions of the owner

The owner agreed to these five points on 2026-12-24:

| | Decision | Why |
|---|---|---|
| 1 | `rename` of a field also runs the tests, but only when the program finds fields by their names. | The tests that the new name breaks are in the same answer, and each one has the expression that failed. Before, only the next `giulia test` showed them. |
| 2 | The answer lists texts and symbols only when the program has code that gets a field by a name that is a value, such as `getfield(x, name)`. | Without such code, no text of the program can mean a field. |
| 3 | A merge that brings a new name of a field into the branch lists all uses of the old name. When the branch had the new name already, the merge lists only the definitions that it brought. The same holds for an edit with `--from` an older program. | The agent of the branch saw the other uses when the branch got the name. |
| 4 | `uses` gets no option `--by-name`. `uses main Label.size` gives only the open uses that can mean `Label`, and the texts. | It gives the open uses today, but also those that can not mean `Label`. |
| 5 | This step comes before step 4. | Step 4 waits, and it changes nothing in the lists. |

The points below are decisions of the assistant.

### When a field loses a name

- **A struct loses a name** when a program from before the command has a field with this name in the struct, and the new program has the struct without one. This one rule holds for `rename`, `set`, `set --whole` and `merge`.
- **One command can take more than one name.** The entries of `open_uses` and `texts` come in the order of the texts, such as `Icon.size` before `Label.size`. They do not follow the order of the fields in the store,
  because an edit and a new start of the store can give two orders there.
- **In a `set`, a field with another name is another field.** The text of a struct without `size` and with `width` deletes the field `size` and adds the field `width`. A use with the number of `size` then has an
  error, and the open uses are in the list.
- **`delete` and `bind` give no lists.** `delete` refuses a field: "write its struct without it". After the `delete` of a struct, no value has it, so no open use can find its fields.
- **`load` gives no lists,** because its answer says nothing about the changes in the program.
- **The new name is in no list.** An open use `item.width` can find the field from now on. The tests of the answer show what changes there.

### How the server finds the open uses

- **The store keeps the names of the open uses.** The table `field_users` has a row for each name of a field that a content uses without a number, and `contents` has these names for each content. The names come from the text of the
  definition, so no answer of the compiler is necessary, and code that never runs is there too.
- **A check gives the type of each object.** The query checks each definition with the name again, and reads the type of the object of each use after the check. The use can mean `Label.size` when a value of this type can be a `Label`.
  A method with type parameters has one check for each exact code that a call reaches. When there is none, the limit of the type parameter counts.
- **`hasfield(T, :size)`, `fieldtype(T, :size)`, `getfield`, `setfield!` and `isdefined` with a symbol** are found in the same way. When only the run knows the type in `hasfield(T, :size)`, the use can mean each struct.
- **A use without a type of its object** has an error, or its code never runs. `uses` gives it under `unbound`, as it gives a name without a thing.
- **A use that has an error after the command is only in `errors`,** and not in the lists of `rename`, `set` and `merge`. This occurs when no struct that the object can be has a field with the name any more. In a method with type
  parameters, a type without the field is no error: it is in `warnings`, because the run of this exact code stops there.
- **The first design is not built:** the readers of the questions `size(Item)`. Part 1 showed three gaps. An exact code whose type has the field asks no such question. `hasfield` with a type that only the run knows asks none. Code that
  never runs asks none. More questions in the check would make each edit slower. The table `users` is no place for the names either: an edit of a function with `.size` would then read all other definitions with `.size`.
- **The cost** is one check for each definition with the name, only in the request that asks. Part 6 measures it.
- **Possible later: the rows of `field_users` in `users`,** with the negative number of the name in the place of the number of the used thing. Both tables have the same two columns, and an edit of a function asks only for the numbers of
  things, so it reads no row of a name. `show` reads neither of the two, but SQLite reads the text of each table at the start of a request. The gain is small: in a trial on 2026-12-24, all branches of this land together gave
  1.1 % more instructions for `show main wrap` and 0.5 % more for `show main wrap State work_1`, against the run of the group before them. Nobody measured the share of the table.
- **A store of an older version** gets the new tables at the first start of the new server, without a command. The server throws the computed tables away and makes them again, as after each change of these tables. Measured on 2026-12-24 with
  2 cores, for a store with the program of the compiler (6,900 contents) and 200 edits: the start takes 0.4 to 0.6 s in place of 0.03 s, and the first `list` of a group 2.6 s in place of 0.3 s. The first `build` compiles all 2,467 functions
  again, in 14 s in place of 0.2 s. The programs, the branches and the history stay. The results of the tests go, so the first `test` runs each one again.

### The texts

- **A definition gets a mark in the store** when its code finds a field by a name that is a value, or goes through `fieldnames`. The first such definition is enough for the list of the texts. The mark is a row of `field_users` with the
  name `getfield`, so the store needs no new column. A field with the name `getfield` shares the mark. This can only run the tests one time too often.
- **An entry is a definition with a text or a symbol that is equal to the old name:** `"size"` and `:size`. A symbol that holds the number of the field is none, because it has the new name already. A symbol beside a type
  that only the run knows is an open use.
- **An entry has the number of its tests too,** as an open use has: the tests that used the definition with the text, and that looked for the old name in the struct.
- **The search reads the stored contents with one query,** and then the trees of those that contain the name. A name that the code makes from parts is in no list, as [section 14](#14-risks) says.

### The tests of an answer

- **`rename` of a field answers with `tests`, as `set` does,** when the program has a definition with an open use of the old or the new name, or with the mark of the texts. Each other `rename` stays as it is and runs nothing.
  The new name counts too: a test that found no `width` in the struct before can find it now.
- **The entries of each `rename` have half of the room,** also when it runs no test. The room is shared before the program is in the store, and only the stored program says whether the tests run.
- **`tests` of an entry** is the number of the tests that this command ran, that used the function, and that looked for the old name in the struct. Entries with such tests come first. A test ends at the first
  `FieldError`, so a use behind this place counts no test. The process that runs the tests counts them, because it has the record of each test in memory. It sends one number for each entry.
- **The lists stand before `tests` in the answer.** The server finds their entries before it ends the transaction, so a fault there changes nothing. It writes them after the tests, with the counts.

### A merge

- **The programs from before the command** are the one of the branch, and the source of the merge. For an edit with `--from`, the source is the older program with the edit.
- **When the program of the branch had the name,** the merge brings the loss, and the lists have all uses.
- **When only the source had the name,** the lists have the definitions whose content the merge changed. The server looks for such names only when one of these definitions has an open use or a text to list.
- **A merge of single definitions** follows the same rule.
- **When the branch takes the whole program of the source,** because the source was made from it, the branch had the name or nobody lost it. So there is no second program to look at.
- **Two repairs of the merge of names** came with `exact-types`: a deleted struct stays when the other side put a method into it, and an edit of an older program brings a struct back with the names of its
  fields. The third case, the seed 1069 of the comparison `servers`, was an entry too many in the report of a merge: one side deleted a function, and the other side changed only its name. 27d2fa24 corrected it.
  The tests of part 3 have the first two cases with an open use, and the third one with a field, so that the lists do not bring the faults back.

### The parts

Their number is fixed. Each part ends with its test files green in both servers, and one commit. The owner agreed on 2026-12-24 that the code starts on the prepared entry with `names-as-values`, before this entry is on `main`.
So all parts have what they need.

- [x] **Part 1: the uses.** Done on 2026-12-24. The compiler finds the open uses that can mean a field of a struct, and `uses` gives them as `open_uses`. The comparison `queries` finds them a second time in the questions that the
  compiler asked about the field. `Label.size` also finds its places when the field has another name now, and `Item.size` with an abstract type asks for each struct below it.
- [x] **Part 2: `rename` and `set`.** Done on 2026-12-24. The names that a struct loses, the list `open_uses` in the answer, the tests of a `rename`, and the counts. A `merge` has the list too, for the names that its branch had.
  Both servers find the uses with one function of the compiler, and the comparison `servers` compares the lists and counts them.
- [x] **Part 3: `merge` and `--from`.** Done on 2026-12-24. The names that only the source of a merge had. The two repairs of the merge of names have a test with an open use, and so has a struct that one side deleted while the other
  side gave its field a new name.
- [x] **Part 4: the names as values.** Done on 2026-12-24. The mark of a definition, and the list `texts`. Part 1 has the symbols beside a type that only the run knows. A `rename` of a field in a program with the mark runs the tests,
  so the next `giulia test` runs only those that stopped with a `FieldError`: the store keeps no result of a test that stopped.
- [x] **Part 5: the proof of the step.** Done on 2026-12-24. 1,000 random new names in random programs: each test that then fails with a `FieldError` ran a place that the lists have, but for names that the code makes from parts. The proof must find a fault that
  is put in on purpose, such as a list without `hasfield`. The documents are up to date.
  - The random edits of `servers`, `store` and `forms` are no proof: 13 rounds with 3,900 commands had only 18 entries in `open_uses`, because few random programs have an open use and lose the name of a field. So a comparison of its
    own does it, `field-renames`: each field of a random program gets a new name in both servers, and then the old one again. A round has 8 to 10 new names.
  - Each test that does not pass after a new name used a definition of the lists whose entry counts a test. When the run stopped at the missing field, the place where it stopped is in such an entry.
  - **It found two wrong counts, both repaired.** A test that goes through `fieldnames` compares a text with each name, and its entry had `tests` 0. And in an exact code of a method with type parameters the compiler answers
    `hasfield(T, :size)` itself, so the record of the test has no name, and the entry had `tests` 0 too.
  - **It found a use that no part of an answer named, repaired.** After the first call of a function with an error, the check asks for no more types. The answer counts such a function only in `blocked_count`, and the list left out each
    use without a type. The list has these uses now. The comparison asks `uses` before each new name, and each definition of this answer must be in `open_uses`, `errors` or `warnings` after it. So it proves part 1 too: the comparison
    `queries` can not see a use that `uses` leaves out when the compiler asks no question about it, as for `hasfield` with a type that only the run knows.
  - **The result:** 135 rounds with 1,319 new names and 3,249 broken tests have no difference. Five faults put in on purpose are each found in the first 12 rounds: no `hasfield` in the lists, a type that only the run knows as no
    struct, no mark for names as values, no count for the exact codes, and no use whose object an error hides. The second one was not found at first, so the programs got `hasfield(type, :x2)` with a type from the caller.
  - A second new name of the same field finds the kept results of the first one, so the entries have `tests` 0 although `problems` has the tests. This follows the rule that only the tests of this command count. The command reference says so.
- [x] **Part 6: the cost.** Done on 2026-12-24 with the commit e38a8c0c; the merge before the land needs the exact run again. A new row in the group `renames`: a new name of a field in a program with 10,000 functions, 1,000 of them with
  an open use of the name. Measure 5 of section 11 gives its limit of 50 ms, without the tests. An edit that takes no name from a struct must need the same instructions as before.
  - **The new name needs 43 ms,** at a load of 15 on the machine, and 71 million instructions, so 71,000 for each use. That is the check of one definition.
  - **An edit needs 0.0 to 0.2 % more instructions** than `own-show` 83ff6dfb, and the `set` of one function of the compiler 0.4 %. This is not the same count, as the plan asked. No count of instructions is more than 1 % worse.
- [x] **Part 7: the repair of three faults.** Done on 2026-12-24. The session "Giulia adversarial" searched for faults in e38a8c0c, and found these three in the lists. Both servers had each of them, so no comparison of the two servers could show them.
  - **A lost field with a use that the compiler knows (fault 32).** The answer to `set` and `merge` had no list at all. The lists took the lost fields from the parts of the fields that changed. But a field that its struct does not have
    any more keeps its name while a use has its number, so no part of it changes. Now the text of each changed struct before and after the command gives the lost fields too. The lists do not depend on the number of the known uses:
    a test has no such use, one and two, each with `set` without the field, `set` with another name, `rename`, `set --whole` and `merge`. `delete` of a field is refused, and `delete` of a struct loses no field.
    When one merge takes a field away and gives it another name, the lost name is the one that the struct of the branch had. The comparison `servers` found this case, because only the server in the language had it wrong at first.
  - **A merge that brings only a text (fault 33).** The names that a merge looks for came only from the open uses of the definitions that it brings. Now they come from their texts and symbols too, when the program gets a field by a
    name that is a value.
  - **A use in a default value (fault 34)** had `tests` 0. The small code that computes the default value had no definition in the count. The same held for a constant such as `const NAME = :size`, whose value is in the code of its users.
  - **The comparison `field-renames` could find none of them,** because it gave each new name with `rename`, its merges brought only an open use, and its programs had no default value. It has all of this now.

**Open point: fault 36.** `main` has it too, and the coordinator of the lands decided on 2026-12-24 that this entry does not repair it. A closure of a request to an instance, such as `read = y -> y.size`, can not be called in a later
request, when the program itself has no open use of the name: "the request calls closure 1 of a request, which can not run". The cause: `bind_request_code!` gives the compiler the structs with a field for each name in the code of the
request, but not for the names in the closures of older requests, whose texts are in the types of the variables. The test is `test/adversarial/ClosureOfRequestWithField.jl` in the commit 447588c0 of the branch `adversarial-faults-tuples`.

## 18. The design of the fields without a value

Written on 2026-12-24 by the assistant, before any code. **The owner chose the way on this day:** the language allows a field without a value, as Julia does. The other way was a mark in the cell of the editor.
The words of the owner to it: "Cells are read a lot. Also, this would break many Julia code, no?" Then the owner ordered this design. **The owner approved it on 2026-12-24,** with its differences from Julia: a number is 0, an empty field of `Union{Int,Float64}` throws, and a `struct` that can not change
must fill each field that holds an address. The points below are proposals of the assistant, approved with the design. **The owner approved the land and the push of the code on 2026-12-24,** when all checks pass after the last merge, the read is not slower than in Julia,
and the coordinator of the lands gives the sign.
The rules of Julia come from a run of stock Julia 1.12.7 on the same day.

### The problem

```julia
mutable struct Cell
    value::String
    is_valid::Bool
    Cell() = (cell = new(); cell.is_valid = false; cell)
end

cell = Cell()
isdefined(cell, :value)     # Julia: false. Now: an error at `new()`, because it needs two values
cell.value                  # Julia: throws an `UndefRefError`
cell.value = "a"            # from now on, the field has a value
```

The cell of the editor has this form, because no placeholder fits into `value::T`. `ImitatedProcess` has it too: `new(command, -1, 0)` leaves `task` empty. These are 2 of the 23 calls of `new` in the editor.

Other code of Julia uses it more. A count with the parser of Julia found these structs with a `new` that gives fewer values than the struct has fields. Some packages count two or more times, because the folder has more versions of them.

| Code | Structs with `new` | `mutable struct` with an empty field | `struct` with an empty field | uses of `isdefined(x, :name)` |
|---|---|---|---|---|
| 366 packages | 1,640 | 107 | 35 | 2,033 |
| `base` | 118 | 8 | 4 | 90 |
| `stdlib` | 152 | 26 | 2 | 150 |

### What a program sees

`new` can give fewer values than the struct has fields. The values go to the first fields, as in Julia, and the others are empty. More values than fields stay an error. A call of the default constructor needs all values, as before.

| The type of the empty field | A read before the first write | `isdefined` | Julia |
|---|---|---|---|
| a number, `Bool`, `Char`, an address of C, and a tuple or a struct with only these | 0, `false`, `'\0'` | `true` | any bits, and `true` |
| a union of such types with `Nothing`, such as `Union{Nothing,Int}` | `nothing` | `true` | the same |
| a union of such types without `Nothing`, such as `Union{Int,Float64}`, and a struct with a field of a union of such types | throws an `UndefRefError` | `false` | a value with any bits, and `true` |
| each type that is or holds an address in Julia: `String`, `Symbol`, `Any`, `Union{Nothing,String}`, an array, a `mutable struct`, a function, a tuple or a struct that holds one of these | throws an `UndefRefError` | `false` | the same |

- **A number is 0,** where Julia gives any bits. So a program has the same result in each run, and it is one that Julia can give too. The elements of `Vector{Int}(undef, 3)` have this rule already
  ([decision 153](../../documentation/design/architecture-decisions.md#153-an-element-without-a-value-is-the-address-0-and-each-read-of-an-address-checks-it)), and the owner approved it there.
- **A union of numbers throws,** where Julia gives a number that nobody wrote. An element of an array has this rule today. The difference is loud, and no use in the editor has it.
- **`isdefined` reads the object.** For a field of the last two rows, it compares the address in the field with 0. For another field, the compiler computes `true`, as now.
- **The `UndefRefError` can be caught,** as in Julia. The reason of a run that ends says ``the program reads the field `value` of Cell before its first write``.
- **A write needs no check,** and nothing makes a field empty again.

### How the machine code does it

- **An empty field is the address 0.** No value has this address, and the search for free memory skips it. So an object gets no larger, and it needs no list of its empty fields. `new` writes the 0,
  because the memory of a new object can hold old bits.
- **Only a field that some `new` leaves empty has a check at its read.** The compiler takes the least number of values in the calls of `new` of the struct, as Julia does. The fields up to this number always have a value,
  and their reads stay as they are. So a struct whose `new` fills all fields has the same machine code as today.
- **The layout of the struct holds this number,** beside the flag that the struct has a condition. An edit of an inner method asks for the layout again. When the number is the same, nothing else compiles. When an edit adds the first
  `new()` to a struct, each function that uses the struct compiles again.
- **A struct with type parameters** has one number for all its types, because its `new` stands in the text one time. The type of the field then says whether the read has the check: `Cell{String}` has one, and `Cell{Int}` has none.
- **A use that only the run resolves** always has the check, in the C code of the run process: `item.value` with `item::Any`, and `getfield(x, name)`. It is one comparison after the search in the table.
- **`isdefined(x, name)`** with a value of an open type or a name that is a value looks for the field as now, and then compares the address. The record of a test does not change: it says which name the test looked for, and
  the run itself computes whether the field has a value.

### A struct that can not change

A `struct` that can not change lies directly in an array, in a field and in a tuple, and has no address of its own. When its first address is 0, the element has no value. So `[P()][1]` with an empty first field would throw,
where Julia gives `P(#undef, #undef)`.

**The rule: `new` can not leave such a field empty in a `struct` that can not change.** The call gets an error that names the field and says to write `mutable struct`. A field that is plain data can stay empty there, and is 0. The editor
has no `struct` with an empty field. In the packages, at most the 35 of the table have one.

**When code needs it later,** another field can be the sign: the first address that each `new` of the struct fills. `Node` of Documenter has one, and `Result` of Parsers has none. This needs the number of filled fields in the
description of the type, for the print, the report and the elements of an array. It is not in this step.

### The condition of a struct

- **`new` with an empty field counts as a change and not as a finished value.** The code after it fills the object, so the run checks the `maintains` at the end of the method, as after `list.count = 5`. A `new` with all values
  checks at once, as now.
- **A condition can ask `isdefined(list, :items) && …`.** It counts as a read of `list.items`, so a write of the field checks the condition. A condition that reads an empty field throws the `UndefRefError` out of the method, as each
  exception of a condition does.

### What else changes

- **The facts.** A read of a field that can be empty can throw an `UndefRefError`, so the method does not keep `throws_nothing`, also after a test with `isdefined`. The same is true for an element of an array today. An open use can throw it
  when a struct of the program has an empty field of this name. `isdefined` of such a field reads the object, so it can give another result after a change.
- **`print` writes `#undef`** for an empty field, as Julia: `Cell(#undef, false)`. The report of a failed test does the same, also for a tuple or a struct in the field.
- **`===`, `==`, `hash` and `objectid`** do not change. Only a `mutable struct` can have an empty address, and these functions use its own address.
- **An update of an instance.** A variable can hold a `Cell` with an empty field. When an edit then lets each `new` fill the field, the new code reads it without a check. So the update counts a number that got larger as a changed struct, and
  names the old values as it does today. A number that got smaller changes nothing for the old values.
- **An executable, `giulia run` and the kept results of tests** need no rule of their own.
- **The documents:** the row for `new`, the rule of `isdefined` and the table of the exceptions in [language.md](../../documentation/package/compiler/language.md), the machine code, the instance, and a new decision that decision 153 names.

### The cost

**The read.** A small C program reads the values of 1,000 cells, with the test of the state before each read, as the cell does. Three runs on 2026-12-24, beside other work on the machine:

| | Without the check | With the check |
|---|---|---|
| instructions for each read | 8 | 10 |
| time for each read | 0.406 to 0.412 ns | 0.415 to 0.432 ns |

The two instructions are the comparison with 0 and a jump that the program never takes. **Julia has the same check in the read of `cell.value` today,** because its `new{T}()` leaves the field empty. So the cell loses nothing against Julia.
The `new{T}()` leaves all fields empty, so the reads of `computation`, `dependencies` and `dependents` get the check too, as in Julia. A mark in the cell, as `value::Union{Nothing,Some{T}}`, needs a test and one more object for each value.

| | Measure | Limit | Result |
|---|---|---|---|
| 1 | the machine code of each function of the compiler that this step does not change | the same bytes | the same: 2,884 methods |
| 2 | a read of a field that can be empty | 2 instructions more than the read of a full field | 2.000 more: 15.057 against 13.057 |
| 3 | the same read in Julia, in a quiet time | not slower than Julia | **does not hold:** 0.452 ns against 0.422 ns, 7 % slower. The loop is the reason, and it is on `main` too |
| 4 | the compile of the compiler by itself | at most 2 % more instructions | 0.22 % more: 3,898,393,446 against 3,889,650,209 |

### Rejected

- **A mark in the cell of the editor.** The owner chose the other way. The mark adds a test and one more object to each read, and it helps one struct, while the other code of Julia stays outside.
- **The converter writes the mark.** The program then has other types than its text in Julia, and `isdefined` needs a rule for each use.
- **A check at each read of an address field.** It needs no number in the layout, but each program pays for a form that few structs use.
- **A bit for each field that says whether it has a value.** It makes each object larger and each write slower, and the address 0 says the same.
- **An error for a number that the program reads before its first write.** Julia gives a value there, and the check needs such a bit.
- **A union with `Nothing` as the type of the field.** `isdefined`, `fieldtype` and the calls that get the value then give other results than in Julia.

### The places in the code

Written on 2026-12-24 from the text of the branch `own-show`, the newest commit of the shared land. No code of this step exists, and no run checked this list.

| Part | Place | What it needs |
|---|---|---|
| 1 | `find_struct_type!` in `Checker.gl` | a call of `new` can have fewer values; the default constructor and a call from outside can not |
| 1 | `Layout` and the layout of a struct in `Layout.gl`, with its write and its read | the least number of values of each `new` |
| 1 | `write_struct!` in `LlvmText.gl` | the 0 in each empty field of a `mutable struct`; a `struct` that can not change starts with `zeroinitializer` already |
| 1 | `GeneralCheck.gl` | the same error in the own check of a method with type parameters |
| 2 | `write_field!` in `LlvmText.gl` | the check after the read, with `write_address_check!`, which an element of an array uses |
| 2 | `write_field_question!` in `FieldName.gl` | `isdefined` with a known struct reads the field; today the compiler writes `true` |
| 2 | `read_field` and the answer to `isdefined` in `Machine.c` | `find_undefined`, which a read of an element uses, before the value gets its box |
| 2 | `write_fault` in `Machine.c` | a text with the field and the struct; today it always speaks of an element of an array |
| 2 | `add_field_steps!` in `Summary.gl` | the `UndefRefError` in the facts |
| 3 | `add_struct_steps!` in `StructStep.gl` | a `new` with an empty field is a change and not a finished value |
| 3 | the print of a struct in `LanguagePrint.gl` | the question that the print of an array asks before `#undef` |
| 3 | `is_undefined` in `Comparison.c` | the address 0 in a struct or a tuple that lies in the field, so the report of a failed test writes `#undef` for the whole field |
| 3 | `has_same_fields` in `Instance.gl` | a number that got larger counts as a changed struct |
| 4 | `RandomProgram.jl` and the comparison `proof` | a `new` with fewer values |

The rule for a `struct` that can not change keeps `find_undefined_field` correct: it tests only the first field of such a struct that can be empty.

### The parts

Their number is fixed. They are step 7 of this plan, and they start on a branch of their own after step 3 is on `main`. Each part ends with its test files green and one commit.
Parts 1 to 3 are one commit, because their tests ran together.

- [x] **Part 1: `new` with fewer values.** The check, the number in the layout, the 0 in the empty fields, and the error for a `struct` that can not change.
- [x] **Part 2: the read and `isdefined`.** The check at a known field, in an open use and in `getfield`, the reason of the run, and the facts. The tests have each row of the table of types, and also a field of the type `Task`, `WeakRef`
  and `Function`.
- [x] **Part 3: the other places.** The condition of a struct, the print, the report of a failed test, and the update of an instance.
- [x] **Part 4: the proof.** Each rule has a test that compares with stock Julia, also with a search for free memory at each new value. The random programs of `language` and `proof` get a `new` with fewer values. They write a number before they
  read it, because Julia gives any bits there.
- [x] **Part 5: the cost.** Measures 1 to 4, and the documents with decision 206. Measure 3 does not hold: the read is 7 % slower than in Julia. The owner accepted this on 2026-12-24.

### What the code showed

Written on 2026-12-24, with parts 1 to 3.

- **The fault carries the name of the field.** A check in the machine code gives the run the number of the type and the slot `field value`, so the reason names the field and the struct. A read of an element has no name there, and its reason
  stays as it was. A program that throws an `UndefRefError` itself gets a third reason, which names no place.
- **An open use always has the comparison,** as the design says. The answer of `ASK_FIELD` for an open type has one more part: whether a struct of the program can have an empty field of this name. Only the facts of the method use it, so a
  program without such a struct keeps its facts.
- **The type `DataType` was absent in `find_undefined`.** An open read of an element of `Vector{DataType}(undef, 1)` gave a broken value and no `UndefRefError`. This fault is older than this step, and it is repaired here with a test.
- **`isdefined` with an object of a condition** counts as a read of the field, only with a name that stands in the text as a symbol. Each other form is an error of the condition.
- **A `new` with an empty field makes the condition of the struct open,** as a write to a field does. The run checks it at the end of the inner method, or before the method gives the object to another one.
- **The `result` of a task is no empty field.** A task whose code gives no value holds the address 0 there, and a program can pass this result on. So an open read tests only the fields of a struct of the program.
- **The report of a failed test needed a change.** `is_undefined` in `Comparison.c` saw an address 0 only in the field itself, so an empty field that holds a struct gave `point.x: 0`. It now looks into a struct and a tuple, as the print does.
- **The random programs** give a `mutable struct` two methods: one fills each field, and the short one gives values to the first fields and then writes each field that would have any bits in Julia. The programs read the empty fields,
  ask `isdefined` in three forms and describe an empty field as `#undef`. In 8 rounds of `language` with such a struct in most programs (119 of 160), 4 rounds of `memory` and 5 of `proof`, no result differs from Julia. A struct with type
  parameters has no short `new` in the random programs; `EmptyFieldTest` has it.
- **A test of the proof has no symbol of a field alone.** `isdefined(holder, :x2)` is an error when an edit deletes the field, because the symbol keeps its number, and a store that reads only the text gives `false`. This rule is older than
  this step.
- **Not run in part 4:** `instances` and `executables` need more than 4 GB and more than 2 cores, with this step and without it. They run together with `questions` and `builds` after the merge.
- **A `mutable struct` that holds itself stays an error.** `mutable struct Node; next::Node; Node() = (node = new(); node.next = node); end` is possible in Julia, because `new()` leaves `next` empty. The language still gives the error
  `Node holds itself`. The design did not speak of it. The owner approved on 2026-12-24 that it stays an error in this step: `Union{Nothing,Node}` works, and the editor has no such struct with an empty field that this step must accept.

- **A closure without code was an older fault.** Before each call, a method with a change that needs a condition asks whether an argument can hold the changed object. For a closure of its own, this question asked the program for the
  variables of the closure, and the answer about them comes from the check of the same method, which runs at that moment. The engine saw a circle, so the closure got no code. The edit gave no error, and each test of the program stopped with
  `the machine code has no function …`. The fault is also on `main` in the commit `cd7c4db4`, for each method that changes a value with a condition and calls a closure of its own. This step only made it more frequent, because a `new` with an
  empty field is such a change. `can_hold_touched` now asks the checker, which knows the variables. `StructCheckTest` has 31 forms of such a method, and `EmptyFieldTest` has the forms with `new`.
- **A struct that holds a closure of the method had the same fault,** also without a condition: `held = Any[Holder(read)]`, `holder === holder`, `isbits(holder)` and `fieldnames(typeof(holder))` asked the program for the whole layout of
  `Holder{…}`, whose machine type needs the variables of the closure. "Giulia adversarial" found it on `main` in the commit `73fa2588`. These questions need only the names and the types of the fields and whether the struct can change. `is_pointer_type`
  reads the stored layout now, `isbits` asks the checker, and the questions about the names of fields call `ask_fields`. Before the repair, 102 of 286 forms with a struct, a tuple or an array around a closure gave a wrong error or no code. After it, each form that
  the language allows gives the result of stock Julia, 450 of 533 in a larger set. `ClosureTest` has 44 of them.
  The same repair covers fault 66: a method without a type for its argument, such as `read_value(held) = held.value`, reads a closure of its caller from a struct. There the description of the struct had no field, and the run ended with
  "a type has more names of fields than fields". `ClosureTest` has 13 forms of it, also with a cell such as `MutableCell(read)`.
- **Measure 1:** both compilers got one source, that of the compiler in the commit `b22aff8c`, from which the branch starts. The hash of the LLVM text of each method and of each description of a type is the same, 3,017 of 3,017. A control
  program shows that the hash changes when a struct gets a `new()`.
- **Measure 2** reads `cell.value.total` and `cell.state` of 1,000 cells in a loop, with `Cell{Counter}`. Stock Julia needs 12.034 instructions against 10.034 for the same text, so both systems pay 2 instructions.
- **Measure 3** ran on 2026-12-24 at 19:22, with no other job on the machine: 24 turns on one processor, and each turn ran each program with 3 and with 6 million passes over the 1,000 cells. The rule, written before the run: Giulia is
  not slower when its median is not over that of Julia by more than the error, which is the difference of two measures of the same Julia program. The error was 1.0 %.

  | One read of `cell.value` | This branch | `main` 6cfc33d2 | Stock Julia | This branch against Julia |
  |---|---|---|---|---|
  | a field that can be empty | 0.452 ns | not in the language | 0.422 ns | 7.2 % slower |
  | a field that always has a value | 0.430 ns | 0.432 ns | 0.388 ns | 10.9 % slower |

  So the condition does not hold. The check of an empty field costs 0.022 ns in Giulia and 0.034 ns in Julia. The loss is in the loop, and `main` has the same loop, instruction by instruction.
- **The loop has three instructions more in Giulia than in Julia,** for each field, and not from this step. In each pass, Giulia compares the index with the length of the array (two instructions) and reads the address of the
  elements again (one). Julia does both one time before the loop, because the code between two reads writes nothing.
- **Measure 4** compares the exact runs of `b22aff8c` and of this branch, in one job. The compiler as a file needs 0.22 % more instructions for the source of the commit `2bb1785`, and 0.69 % more for its own source, which this step made longer.
  The rename of a function with 1,000 callers needs 0.90 % more. Four small executables, such as `Quicksort`, have 4,096 bytes more, which is 1.7 %: the run process is longer and needs one more page there. No other exact number is worse by
  more than 0.6 %, and the programs of the measure have the same instructions as before.
- **The exact run after the last merge,** 2026-12-24, on the commit `c7b76ad9c`, two times with the same result, against the exact run of `9ba410bdb`, the group that lands before. Three rows are more than 2 % worse:

  | Row | Before | After | Change | Cause |
  |---|---|---|---|---|
  | CompilerRounds: memory of the work | 470,656 kB | 486,680 kB | 3.4 % | not measured; `main` has 486,708 kB |
  | the compiler as a file compiles its source, largest memory | 440,824 kB | 466,804 kB | 5.9 % | the place of the last search for free memory. One compiler needs 444,020 to 465,864 kB for six sources whose sizes differ by 5 %, and the smallest source needs the most. `main` has 461,028 kB |
  | `load` into an empty store, 10000 functions, instructions | 42.63 G | 43.58 G | 2.2 % | a step. `load` needs about 4 million instructions for each function, and 0.7 G more at two places between 9,000 and 10,300 functions. One is now between 9,900 and 10,000. It is probably one more search for free memory |

  The seed has 80 more functions and is 1.6 % larger. `CloneTest` needs 13.1 % of the budget.
- **The times,** measured in turns against `9ba410bdb` on 2026-12-24, five turns with four processors, and each side ran only the group `executables`: the first build of the compiler needs 1.5 % more time, and the whole run 1.5 % more cycles and 1.0 % more
  instructions. A build after an edit needs 2.6 % more time. The seed is 1.6 % larger. A run of three groups at the same time showed 16 to 23 % for the first build, because this branch has one more part, the renames of a field, on the same four processors.
- **The records,** 2026-12-24, from an exact run of the merge with `equal-and-hash` and `main`: 13 rows have a worse record and the rename of a field has its first one. Four rows are more than 2 % worse than on `main`: `load` 2.6 %, the seed
  2.1 %, the memory of CompilerRounds 3.5 %, and the largest memory of the compile 6.7 %. The owner accepted them on 2026-12-24, and also the slower read in measure 3.
- **Fault 68,** 2026-12-25: the first entry for the land was red in `queries` and `loads`. The search for an address in a type (`has_no_address`) had no end for a struct that comes back in itself through a union, such as `Union{Nothing,Node}` in `Node`.
  `main` had the fault too, for an array of such values. The search now has the types around it, and such a struct has an address, as in Julia. A type that gets longer in each step still has no end in the compile of a whole program; that is fault 71,
  and a tuple with a union as a part is fault 72. With the repair, CompilerRounds has 55 searches for free memory in place of 54, so a round needs 1.9 % more instructions than in the group before and 2.2 % more than its record on `main`.
  The same source as before (2bb1785) needs no more. The owner accepted this on 2026-12-25, and 6.8 % more for the largest memory of the compile against the group before.
- **Each test file ran after the last change of the source.** Two failed, and both faults were in the tests. The helper that gives a program to stock Julia could define a constructor before its struct, and Julia then drops the methods of the function, so the
  random edits of `LanguageServerTest` found a difference that is not in the language. The seed of `ProofTest` did not reach a start of the server again, so it has another one.
- **The cell of "Done when" is a test** in `EmptyFieldTest`, compared with stock Julia: cells of the types `String`, `Int`, `Vector{Int}` and `Union{Nothing,String}`, with readers, a write that makes them invalid, and a computation that throws.
  It has the type parameter `T` and `new{T}()`, as the editor writes them. The closure of a computation names the type of its argument, because the selection of a method with type parameters for a value of the type `Any` is not in the
  language yet.

*Done when* a cell with the form of `ReactiveCell` runs in Giulia and gives the results of Julia: it starts without a value, gets one at its first computation, and answers `isdefined` before and after. It has a fixed type in place of `T`
when the type parameters are not on `main` yet.

## 19. The design of step 4

Written on 2026-12-25 by the assistant, before the code. The owner approved the design on this day, with the four points of [the decisions of the owner](#the-decisions-of-the-owner-about-step-4), and gave the word to start part 1.
The other points are proposals of the assistant inside decisions 7 to 9 of [section 2](#2-what-is-decided), which the owner approved with the design.

### The problem

A document of the editor keeps each field in a cell, and `document.title` must give what the cell holds. In Julia, the struct says this with its own `getproperty`. Giulia refuses such a method today, and the converter gives
the field another name. About 1,300 types of the loaded editor have such a method. A count in the text of its 934 source files:

| What | Count |
|---|---|
| structs that `@document` makes, with 2,716 fields | 613, and 2 of them have type parameters in the source; in the converted text, each one has a type parameter for each cell (632 structs on 2026-12-29) |
| structs of `@cell_struct`, `@content_view` and `@theme` | 12, 20 and 42, with 28 fields of cells and 689 fields of themes |
| uses `x.name`, for each kind of struct | 38,712, with 1,493 different names |
| writes `x.name = value`, and forms such as `x.name += value` | 1,002 and 95 |
| `getproperty(x, name)` with a name that is a value / with a symbol | 247 / 11 |
| `setproperty!`, in the same way | 37 / 1 |
| `hasproperty`, in the same way | 5 / 66 |
| `propertynames` | 8 |

The own methods have four forms. All of them read `getfield(x, name)`, and none has a closure or gives `name` another value:

- one cell for each field: `getfield(object, name)[]`;
- the same with an exception for one name: `name === :selection ? unwrap_selection(getfield(object, name)[]) : getfield(object, name)[]`;
- a struct that hands on each name that it does not have: `hasfield(T, name) && return getfield(x, name)`, and then `getproperty(inner, name)`;
- a view that makes a new value from the name, such as a path.

### The rules of Julia

From a run of stock Julia 1.14.0-beta2 on 2026-12-25. Each rule gets a test.

- `x.title` and `getproperty(x, :title)` call the own method. So does `x.size += 1`, which calls both methods.
- The value of `(x.size = 5)` is 5, and not the result of the own `setproperty!`. The call `setproperty!(x, :size, 5)` gives this result.
- The most special method wins, so a struct can get its method from an abstract type above it. `where {T}` works.
- The name argument must have the type `Symbol`. An own `getproperty(x::Label, name)` is ambiguous with the method of Julia, and each use throws a `MethodError`. The same holds for `setproperty!` and `hasproperty`.
- Without an own `propertynames`, `propertynames` and `hasproperty` give the fields only, also when the struct has an own `getproperty`. With one, `hasproperty(x, name)` is `name in propertynames(x)`.
- `getfield`, `isdefined`, `fieldnames` and `show` never use the own method.
- Without an own method, `setproperty!(x, :size, 2.0)` changes the number to the type of the field and gives 2. `setfield!` does not.
- `propertynames` of a number, `nothing`, a `String` and an array is `()`.

### One code for each name

**The compiler makes a code of the own method for each name that a use has.** It is a made slot, as an exact code for a type is, and it has a start of its own:

| Use | Slot |
|---|---|
| `object.entries`, and `entries` is a field of `JsonObject` with the number `k3f9a2m7qd` | `named ~k3f9a2m7qd getproperty(JsonObject, Symbol)` |
| `iomap.grid`, and `grid` is no field of the struct | `named grid getproperty(FaultCatchingIoMap, Symbol)` |

- **Its tree is the tree of the method with the name put in.** Beside the object, `name` becomes the field with its number: `getfield(object, name)` is then a direct read. The same holds for `setfield!`, `isdefined`, `hasfield` and `fieldtype`.
  At each other place, `name` becomes a symbol with the name of now.
- **The code that never runs goes away.** `name === :selection` compares two known symbols, and `hasfield(T, name)` has a known answer. So the check decides them, as it decides `T === Int` in an exact code. For `document.title`, only
  `getfield(object, :title)[]` stays, and the type of the result is that of the cell of `title`.
- **The first argument gets the exact struct,** also when the method is for an abstract type or has type parameters.
- **A method that gives `name` another value, or uses it in a closure,** keeps only its ordinary code.
- **Only a name of the text makes such a code.** For `getproperty(x, name)` with a name that is a value, the ordinary code of the method runs.

**Rejected:** only the copy of [decision 18](../../documentation/design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers), as section 7 said at first. This copy is one of the machine code. The check of the
method does not know the name, so the result has the type `Any`, and the read looks for the field when the program runs.

**Rejected:** the name as a type parameter, `Val{:title}`. The number of the field has no place in a type, so a new name would give another type and compile each user.

### A copy in a copy

`object.entries` has two small functions inside each other: the code of `getproperty` for this name, and `getindex` of the cell. By decision 18, a call in a copy goes through the table. So the machine code
of `object.entries` would have one call, and "Done when" of this step does not hold.

**The proposal: a caller also copies the small functions that a code for one name calls.** This is the only exception from decision 18. The reason against copies in copies was an edit that compiled nearly all
of 10,000 small functions again. Here the exception covers only the functions that a property method calls.

- **What it costs:** an edit of a small `getindex(Cell)` compiles each reader of such a property again. The `getindex` of the `ReactiveCell` in the editor is too large for a copy, so it stays a call, and its edit compiles
  one function.
- An edit of the own `getproperty` compiles its readers, as section 9 says.

### A use with a known struct

- **An own method counts for a struct when the call `getproperty(Label, Symbol)` selects one.** The answer of the layout has a flag for it, beside the one for a condition. Each use of a field reads this answer already, so a
  program without own methods asks nothing more. The first own method of a struct checks the users of this struct again.
- **`label.size` with an own method** calls the code for this name, or holds a copy of it. The database holds the number of the field, as decision 8 says.
- **`x::Union{Nothing,Label}`** first compares the type, and then runs the code for this name. `nothing` gives the `FieldError`, as now.
- **`label.size = value`** calls the code of `setproperty!` for this name. The own method gets the value without a change of its type, and the expression has this value.
- **A name that the struct does not have** stays open in the database (decision 9). The code for this name says what occurs. When this code can never give a value, the use has an error at the edit: "Label has no field
  depth, and its `getproperty` gives no value for this name". A plain struct gives an error there too.
- **A use whose field is deleted** has an error until an agent writes it again, also when the own method would take the name. This is the rule of [section 15](#15-the-design-of-step-2): the use would mean another thing.

### An open use

**The times,** on 2026-12-25 at 09:40, alone on the machine. Each number is the time of one read, from 20 million reads of 16 objects. In an open form, the objects have 4 structs. The first look at 08:23, with other jobs on the machine, gave numbers up to 7 % larger.

| Form | Giulia | Julia, own `getproperty` |
|---|---|---|
| known struct, the two reads written out | 0.54 ns | 1.32 ns |
| known struct, a copy in a copy | 0.53 ns | |
| known struct, a copy with a call of `getindex` | 1.65 ns | |
| known struct, the ordinary code, which gets the name as a value | 16.1 ns | |
| open, the ordinary code | 25.3 ns | 9.4 ns |
| open, the ordinary code with a test of the name | 31.0 ns | |
| open, a call that selects the code for this name, which calls `getindex` | 8.3 ns | |
| the same with a copy of `getindex` | 7.7 ns | |
| open, a plain field without a cell, as on `main` | 12.1 ns | 9.8 ns |

So the ordinary code needs about three times the time of Julia. [Section 3](#3-what-the-measures-showed) said 1 to 2 ns more for this code, from a C program. This does not hold in the real run process.

**The proposal: an open use calls the code for its name too.**

- **An open use stays as it is when no own method can take a value of its type.** Its code is then equal to the one of now.
- **Else it selects its code when it runs,** as a call with open values does. The run looks into three lists, in this order, and keeps the result as a row of the table of selections:
  1. the codes for this name, one for each struct that has an own method and a field with this name;
  2. the ordinary codes of all own methods, one list for the whole program. A struct that hands on a name comes to this list;
  3. the fields of a plain struct, as now.
- **The number of codes has a limit.** Each field has at most one code to read it and one to write it, and known and open uses share them. For the editor this is at most 3,433 small codes to read. A list for each name with all
  1,300 own methods would have about 1.9 million entries, so the second list is a list of its own.
- **A struct with type parameters** has a code for a name only for its exact types that the program makes. Its other values run the ordinary general code. *(Not built: each such struct takes the general code
  in an open use. The count of 2 documents, which spoke for this, was one of the source. [Part 5](#the-open-uses-of-documents-in-the-editor) has the count of the converted text and the cost.)*
- **The type of the result** is the join of the types that all these codes and fields give, as for a call that selects its method. The search stops at the first `Any`. In the editor it is `Any` for most names.
- **A new struct** changes only the lists. The functions with an open use compile again only when the type of the result changes. The first own method that an open use can meet gives this use its new form, so these functions compile one time.
- **An open write** has the same three lists, with `setproperty!`.

**Rejected:** the ordinary code for each open use in this step, and the codes for a name later, with step 5 of plan B. It needs less work. But 44 % of the uses in the editor are open, and each one would be about three times
slower than in Julia. Section 7 waits with the codes for names that only a test uses. This stays: a name that is a value runs the ordinary code.

### The four functions with a name

- **`getproperty(x, name)`, `setproperty!(x, name, value)`, `hasproperty(x, name)` and `propertynames(x)`** become names of the language. Without an own method, they mean `getfield`, a write with a change of the number,
  `hasfield` and `fieldnames`, with the rules of [section 16](#16-the-design-of-step-3).
- **A symbol in the text of these calls is a use of the field,** as `getfield(label, :size)` is.
- **An own method needs a type of the program as its first argument,** and `::Symbol` for the name. Each other form is refused, and the message gives the reason of Julia.
- **With an own `propertynames`,** `hasproperty` compares the name with each part of its result.

### `rename`, `uses` and the record of a test

- **A use that holds a number needs nothing.** A new name of the field changes no text. The code for this name is made again only when its method uses `name` as a value, as `name === :selection` does. When it stays equal, nothing compiles.
- **A name that a struct hands on** is an open use in the lists. `iomap.grid` is in `open_uses` of each field `grid` that a value behind it can have. When the compiler can not know the inner struct, it is in the list of each field `grid`.
- **A symbol in an own method,** such as `:selection`, is in `texts`. Each own property method sets the mark for the texts, so a new name of `selection` always lists it. This matters, because the comparison is silently `false` after the new name.
- **The record of a test** has a row `found entries(JsonObject)` for an open use, as now. Its key also says which own method the use found. So a first own method, or a deleted one, repeats these tests.
- **The report of a failed test, an instance, an executable and a traced run** show the own method with its name and its line, and not the made slot.

### What a read costs, with limits

The limits are proposals. The run is alone on the machine, with the rule of measure 3 in [section 18](#18-the-design-of-the-fields-without-a-value).

| | Measure | Limit |
|---|---|---|
| 1 | `object.entries` with a known struct, against the two reads written out | the same, and at most 0.1 ns for the mark of the method, as the owner accepted for measure 4 |
| 2 | an open use with cells, 4 and 20 structs | the time of Julia |
| 3 | an open use of a plain struct, in a program where other structs have own methods | 1 ns more than without them |
| 4 | the compile of the compiler by itself, which has no own property | 1 % more instructions |
| 5 | the first build of a program with 1,000 structs of cells, against the same program with `getfield(x, :title)[]` in each use | 10 % more instructions |
| 6 | an edit of one own `getproperty`, and one of a small `getindex(Cell)`, with 1,000 readers | no limit, the report has the numbers |

### The parts

Their number is fixed; the parts 2b and 2c came later, with the word of the owner. Each part ends with its test files green in both servers, and one commit.

- [x] **Part 1: the four functions.** Done on 2026-12-25. The new names, and their meaning without own methods. Until part 2, an own method is still refused.
  - `getproperty(x, :size)` with a symbol is the use `x.size` in each part of the compiler, so it also reads the field of a task. `setproperty!(x, :size, v)` is the assignment, and gives the value that the field then has.
  - For a name that is a value, `setproperty!` changes the value in the run process, as an assignment to an open field does. The entry `write_called_field` gets the list of types for this change, so no new entry is necessary.
  - The check of a definition moved to part 2, because no test can reach it before.
  - `hasproperty` and `propertynames` find no property of an array, as Julia. For a tuple in the place of an open type, for a task and for a field that only Julia has, the run ends with a message, and no `catch` takes it.
  - `getproperty(x, 1)` is refused. A number is the place of a part, and Julia finds it only in a tuple.
  - A write to a field that the struct does not have computes the object and the value first, and then throws the `FieldError`, as in Julia. This holds in an exact code and in a general code.
  - A symbol beside its struct follows a `rename`. The lists `open_uses` and `texts` have the uses of the four functions, and the tests that looked for the name run again.
- [x] **Part 2: a known struct.** Done on 2026-12-25. The rules for a definition, the flag of the struct, the code for one name, the branches that go away, the copy in a copy, reads and writes, unions, and the error for a missing name.
  *Done when* the machine code of `object.entries` has no call, and `document.title` with a test of `:selection` has the code of a method without this test.
  - **The slot of a code for one name is that of an exact code,** with the name as its last entry: `getproperty(Document, Symbol) where {.~k3f9a2m7qd of JsonObject}`. So it needs no start `named` of its own, as the design said first. The entry starts with a `.`, because
    a value of a type parameter can start with a `:`, as in `f(Val) where {:dark}` of `types-that-select`. The
    places in the compiler and in both servers that know the exact codes know this code too, and a place in it that always throws is a stop, as in each exact code.
  - **The argument `name` has the type `Nothing` there,** because each use of it in the method is a constant. So each node keeps its number, and the call passes nothing.
  - **A written result type `Any` counts as none in this code.** A method whose results have different types for different names needs `::Any`, and `document.title` then still has the type of its own result. In Julia, `::Any` changes nothing either.
  - **The methods of the language read the fields themselves:** `show` of a struct with an own `getproperty` prints the fields, as in Julia.
  - **An assignment is a statement in the language,** so the rule about the value of `(x.size = 5)` has no use here.
  - **The count for a copy leaves out the code for other names.** A method with a test of `:selection` has more than 20 nodes, and its code for `:title` has the size of `getfield(document, name)[]`. A test of two known symbols has no code.
  - **A new name of a field compiles nothing** and repeats no test, when all its uses have a known struct and the method does not use the name as a value.
  - **A code for one name can stop because of its types,** as `getfield(label, name) + 1` for a field with a text. The use of this name then has a warning with the method, its line and the name.
  - **A second variable with the name of the object** has a value of another struct, as in `for sheet in getfield(sheet, :parts)`. When a method has such a variable, its code for one name uses the name of the field at each place, and not its
    number. This was fault 112: the code read the field of the wrong struct.
  - **A known limit, fault 111:** a property with the written result type `Any` that needs its own type, such as `depth` with `return next.depth + 1`, is refused with "calls itself and has no written result type". Its code for one name leaves
    out the written `Any`. With `::Int` or `::Union{Int,Nothing}` the program is right. No property of the editor needs this. The repair comes with part 3.
  - **Two cases wait for part 3,** because only the run knows the method: a new value of an open type when each own `setproperty!` takes only some types, and a use in the general code of a method with type parameters.
- [x] **Part 2b: a field by its number.** Done on 2026-12-25. `getfield(x, 1)`, `getfield(x, i)`, `isdefined(x, 1)` and `isdefined(x, i)`, as [a field by its number](#a-field-by-its-number) says.
  *Done when* each form gives what stock Julia gives, also for a wrong number, and the first test of the editor that waits lacks only what plan B has.
  - **A number in the text gets the symbol of its field** from the checker, so each part of the compiler sees the use `x.size`. Its code, its facts and its stops need no form of their own.
  - **For a tuple, `getfield(pair, i)` is `pair[i]`,** also with a number in the text. The language had this read already.
  - **`isdefined(x, i)` compares `i` with the count of the fields** when each field of the struct has a value, and then it asks the run process nothing.
  - **A new kind of fault, `FAULT_FIELD_BOUNDS`,** because Julia puts the number itself into the `BoundsError` of a field, and a tuple with the index into that of an array. Its reason is "a value of Label has no field 3".
  - **The record of a test has the row `found (Label)`,** which `fieldnames` also uses. So a new name of a field repeats a test that reads a field by a number that is a value. A row with only the order would not, but such a test
    mostly asks for `fieldcount` too, which has this row.
  - **`getfield(x, 1.0)` and `getfield(x, true)` are refused,** and Julia throws a `TypeError`.
- [x] **Part 2c: an error for an open use.** Done on 2026-12-25. The owner agreed on 2026-12-25 at 11:03, in the window of the session that coordinates the lands, that the known structs land first, as one land of the parts 1, 2, 2b and 2c. Part 3 is
  the next land, and it replaces this error. The parts 4 and 5 come after it.
  *Done when* each open use of a struct with an own method ends the run with a message that names the struct, and no such use reads the field silently.
  - **The names of the fields that the run process has get a line for each own method,** `+getproperty` and `+setproperty!`. The mark `+` stands already for a part that no name finds, so each other user of these names stays as it is.
  - **One bit of the row of a field says that the struct has an own method.** So a plain struct pays one test of a bit, in a row that the use reads in each case.
  - **The record of a test needs no new row.** The answer behind the row `found size(Label)` names the own methods too, so the first own method of a struct and the loss of the last one repeat the test.
  - **The own methods come from the question `ask_fields`,** and not from `ask_layout`. A struct can hold a closure of the method that is in the check now, and its complete layout needs the variables of this closure.
  - **A type that only the run makes, such as `Box{Bare}`,** has the lines of the type `Box`. So an own method for `Box{Int}` alone also ends an open use of a `Box{Bare}` that no code names. Part 3 removes this.
  - **A struct with an own `getproperty` only** still takes an open write, and one with an own `setproperty!` only still gives an open read, because these uses mean the field.
  - **The two cases of part 2 that waited for part 3** have an end too. The type of a new value selects the own `setproperty!` in the run, and a value that no method takes ends the run. An error at the edit would refuse a
    write that is right in Julia, such as `sheet.size = value` with a `value::Any` that holds an `Int`. A use in the general code of a method, whose name no struct has, ends the run.
- [x] **Part 3: an open use.** Done on 2026-12-25. The three lists, the ordinary code for a name that is a value, the record of a test, the report, an instance, an executable and a traced run. Measures 2 and 3 are done here.
  Its technical decisions, by the assistant, before the code:
  - **An open use with a possible own method is a call that selects,** with the slot `select getproperty(Item, Symbol) where {.size}`. So its result type, its block of methods, its record and its traced run come from the
    code that each open call has. The block holds the first list: the codes for this name.
  - **The second list is the block `methods getproperty(Item, Symbol)`,** which each call `getproperty(item, name)` with these types has.
  - **One search in the run process looks into all three lists and keeps one row,** also for a plain field. So a plain field needs no second search, which measure 3 does not allow.
  - **A struct with type parameters comes to the second list,** also for its fields. The reason was that only 2 of the 613 documents have type parameters. This does not hold for the converted
    text, see [part 5](#the-open-uses-of-documents-in-the-editor).
  - **The first list has a slot start of its own, `properties`.** The block `properties getproperty(Item, Symbol) where {.size}` names the field, the second list and the codes for this name. Both lists have the type of the
    object, so a test and an executable load only the methods that a value of this type can reach.
  - **The result of such a use has the type `Any`,** and not the join of the types of its codes. The second list gives `Any` for nearly each program, Julia gives `Any` too, and a method that uses a property of another object could not have its type else.
  - **The new entry `take_property` of the run process** gives the value of a plain field in a box, or no address. Then the code reads the entry of the method, and the symbol for a method of the second list, from the record of the machine, as it reads the selected types.
  - **A write looks into the first list only when one method takes each new value of its type,** as for a known struct. When no method takes the value, the entry writes the field, as Julia does. This also ends the limit of part 2c for a known struct.
  - **The values that an own method gets need a true condition,** as at each call. So the caller checks them when a struct with an own method comes to the use. A plain struct has no check there,
    because a method can use the fields of a struct while its condition is broken.
  - **The first own method of a program changes the type of its open uses to `Any`,** such as that of `exception.msg` with an exception of an open type. A program that needs the type writes it: `(exception::ErrorException).msg`.
    Julia knows no other type there either.
  - **A test is blocked when an open use in it can reach an own method with an error,** as for each other call that selects its method. The entry of such a method names it, also without code of its own, so both servers find the way.
  - **A report shows the name of the property,** as in `getproperty(Label(3), :size)`. The code for one name gets no value for the name, so the server puts the name into the text of the call.
  - **A write to a struct that can not change, and a part of a named tuple,** still end the run in an open use. A plain field has the same limits.
  - **A plain struct has a key of 2 words in the table of selections,** as in a program without own methods, and a struct with own methods has one of 3 or 4 words. The last line of the names of its fields says which one it is. With one long key for
    all, a plain field cost 2.8 ns more.
  - **Measure 2** (2026-12-25, a machine with other jobs): an open read of a cell needs 9.45 ns for 4 structs and 10.7 ns for 20 structs. Stock Julia needs 9.46 ns and 44.1 ns.
  - **Measure 3** (the same structs, with and without own methods, two rounds): a plain read of an `Int` needs 13.6 to 13.7 ns against 12.7 ns for 4 structs, and 14.8 to 15.1 ns against 13.9 to 14.0 ns for 20 structs. A field of the type `Any` needs
    10.9 to 11.0 ns against 10.2 to 10.6 ns, and a write is equal. So the difference is 0.4 to 1.2 ns, at the limit of 1 ns. Part 5 repeats it on a machine without other jobs.
  - **Fault 111: a property can need its own type.** The code of a property for one name leaves out the written result type `Any` only when its type does not wait for itself. The new question `ASK_PROPERTY_BODY` (number 48) is the check
    of the code without this type. When it waits for itself, its answer has no text (`answer_property_circle!` in `Question.gl`), and the code keeps `Any`. This also holds for a circle through other functions. A test makes 80 random edits that open
    and close such circles, and compares the answers with those of a new program, whose definitions are in another order.
  - **The record of a test keeps the row `found size(JsonObject)`.** The answer of `ASK_FIELD` for an exact type, which is its key, also names the own methods that the type selects.
- [x] **Part 4: the lists.** Done on 2026-12-25. `rename`, `set`, `merge` and `uses` with a name that a struct hands on, and own methods of `hasproperty` and `propertynames`.
  Its technical decisions, by the assistant:
  - **A name that a struct hands on comes from the own methods, one time for each question.** `list_name_types` in `Query.gl` starts with the struct of the field. Then it adds each struct whose own method asks the same name of a value that can
    have one of these types, until no struct is new. So the way can have more than one method, and the search for the uses compares the type of each object with a list in place of one type.
  - **The types of the values that a method asks come from the check of its code for this name,** where each test of the name is decided. A method that throws for the name, or gives a value itself, hands nothing on. For a method that takes more
    than one struct, they come from the check of the method. A method that uses the name only beside its own object needs no check.
  - **The name can go through functions of the program** that get it as an argument, as in `get_theme_value(getfield(values, :theme), name)`. A name in another variable, a keyword or a struct is not followed.
  - **`x.size` and `hasproperty(x, :size)` have a list each,** because a struct can have an own `getproperty` and no own `propertynames`. `getfield`, `isdefined` and `hasfield` never use an own method, so their list has only the struct of the field.
  - **A value of an open type can be each struct,** so a struct that hands a name on to a field with the type `Any` is in the list of each field with this name.
  - **The language has methods of `propertynames` and `hasproperty`** in `LanguageText.gl`, as it has of `write`. A call has them only when an own method can take its value, so a program without own methods has the same code as before. `hasproperty` of a
    value without an own method looks into what `propertynames` gives, as in Julia.
  - **`propertynames(value, true)`** is in the language now. The editor writes `propertynames(x, private::Bool = false)` and hands `private` on.
  - **A `propertynames` that the run selects has the type `Any`,** as the open use of a property has. So an own method can ask a value inside it for its names, as the two of the editor do, and needs no written result type.
  - **A tuple with names in the place of an open type** still ends the run in `propertynames(value)`, as in step 3.
  - `uses getproperty(Label, Symbol)` lists no caller that selects the method in the run. This is the rule for each function of the language, such as `length(Label)`, so it has no change.
- [ ] **Part 5: the proof and the cost.** Random programs with own methods of the four forms, against stock Julia. Random edits that add, change and delete them, against an empty store. Faults put in on purpose must be found. Then
  the measures, and the documents.
  Done on 2026-12-25: `test/PropertyComparison.jl` and the kind `properties` of `test/run-comparisons.jl`. `OwnPropertyTest.jl` runs 12 programs, and 12 edits of each of 3 programs. Open: the large run, and the measures 1 to 3 and the times of measure 6 on a machine without other jobs.
  **It is on `main` since 2026-12-25,** in the commit 83a85a973, with `dictionaries`, `union-as-a-value`, `closure-text-once`, `fault-126` and `first-check`. All 32 jobs of GitHub were green at the first try. The programs of the measures 2 and 3 are on the
  local branch `open-property-scripts`, until the measures are done.
  **The land came before the large proof.** On 2026-12-25, the owner asked to work only on the path to the JSON editor. The assistant proposes from this: the land needs the near files, 20 rounds of `properties`, the seed and the exact measures. The faults put in on purpose and the
  measures of times come after it.
  Facts from the work, by the assistant:
  - **The known structs made the compiler 1.55 % slower,** because `has_own_property` read the text of the layout again at each use of a field. The commit 38f36e1c2 of the fourth shared entry looks into the layouts that the checker already has. The
    fixed source of 2bb1785 then needs 0.04 % more instructions than before own properties. `selects_property` has the same quick way.
  - **The first form of this quick way had a fault:** the list of the layouts also has a struct whose text has no type parameters, such as `Box` of `struct Box{T}`. The compiler stopped at `x.value` with `x::Box` and an own method. The test of
    `is_abstract` repairs it, and `OwnPropertyTest.jl` has the program.
  - **The random programs have no struct with type parameters,** so they did not find this fault. `test/DocumentComparison.jl` has them since 2026-12-29.
  - **The checks before the land, on 2026-12-25:** 46 near files with 8,368 checks, 300 random programs and 400 random edits without a difference, and a seed that stays equal in the second clone.
  - **An executable needs a rule for the own properties.** The branch `dictionaries` lets `giulia build` leave out each method that no value of the program can reach. After the merge, a file with an open use of an own property ended with
    signal 11, because the block `properties …` was not in it. `read_property_call!` in [ExecutableSlots.gl](../../server/ExecutableSlots.gl) keeps this block, and the code of an own method when the program can make a value of its struct.
  - **The entry first had four parts,** because one seed and one test run then serve all of them: the open properties, `dictionaries`, `union-as-a-value` and `closure-text-once`. Two of the merges needed a repair without a conflict in the text:
    - `Type` stands for `DataType`, `UnionAll` and `Union` in an executable, and `get_new_type` of [Machine.c](../../runtime/Machine.c) knows the three. No program reaches the second place today, because an own `setproperty!` can not have an argument
      such as `kind::Type{Int}`. A method for `Union` is in the tests.
    - The reader of Julia code in [JuliaReader.jl](../../test/JuliaReader.jl) takes `Union` alone as a type.
  - **The exact measures against the fourth shared entry,** which has the known structs: for the fixed source of 2bb1785, the compiler needs less than 0.1 % more instructions. The seed is 1.0 % larger, and the first build of the compiler needs
    1.4 % more. Two rows of instructions are more than 2 % worse:
    - **A new name of a field with 1,000 open uses: 3.6 % more.** The search for the uses now looks for the structs whose own method hands the name on.
    - **The compiler as a file compiles its own source: 5.4 % more.** Its source is 1.6 % longer, and the run then has 10 searches of the collector in place of 9. The compiler of the fourth entry needs the same 16.46 G instructions for the new source.
  - **The entry also has the repair of fault 126 and `first-check`,** the quick search for the callers of a function with an error. This search listed only the methods that an open call can select, and not the codes of an own method for one name.
    The merge has no conflict there, and `list_selected_slots` in [ShowAnswer.gl](../../server/ShowAnswer.gl) now lists these codes too.
  - **Fault 130: an error that only a code for one name has was lost at the edit.** Such an error comes from the type of one field, as in `hold(getfield(sheet, name))` when `hold` promises to change nothing and breaks that only for a `Vector{Int}`. The answer
    had no error, and a test then ended with "a fault in the server: … the machine code has no function". There were two reasons:
    - A code with the written type `::Any` has its calls in an answer of its own kind (`ASK_PROPERTY_BODY`), and the search for callers did not read this kind. `main` has this part of the fault, also for a known struct.
    - An open use has the type `Any` without a question about the codes behind it, so nobody asked for their check. The server now asks for it at the edit, only in a program with an own `getproperty` or `setproperty!`.
  - **Fault 128: `uses` lost each name that an own method with a type parameter hands on,** as `getproperty(barrier::T, name::Symbol) where {T<:Wrap}`. The check of such a method knows no types. Its general code does, and the search reads that now.
  - **The exact measures of the joined entry against the records of `main`,** at the seeded commit 2a9354ba5. Six rows are more than 2 % worse, and the owner accepted them on 2026-12-25: five with the word for the land, in the window of the session
    that coordinates the lands, and the size of the seed after it.
    - The memory of `CompilerRounds` 8.0 %, the compiler as a file with its own source 5.7 %, a build without an edit 3.6 %, a build after an edit 3.3 %, a round of `CompilerRounds` 3.2 %, and the seed in git 2.05 %.
    - **The longer source is the cause.** It grew by 2.1 %. With the new source, also the compiler of `main` needs 521,064 kB in place of 482,872 kB and 2.3 % more instructions for a round, because one more search for free memory comes. For one
      source, the new compiler needs 0.01 % more memory and 0.5 % more instructions.
    - **Of the two rows of the build, about half comes with `dictionaries`:** `giulia build` finds the methods that a file can leave out.
    - **Better are** `set --whole` after a change of one function (18.7 %), `uses` (8.4 %), `compare` (6.2 %) and `load` (1.5 to 5.8 %). A new method of a function with 300 methods that have an error needs 3.0 G instructions in place of 52.6 G.
  - **The checks before the land, on 2026-12-25:** 68 near files with 17,201 checks, 88 random rounds of `properties`, `queries` and `field-renames` without a difference, and a seed of 5,038 functions that stays equal in the second clone. An early run
    of all tests at GitHub had one red job, the reader with the seed 7010, and the last merge of `dictionaries` has its repair.
  - **A known limit of the lists:** when a merge gives the names of two fields of a struct to each other, no name is lost, so the answer has no `open_uses`. An open use `x.size` then reads the other field, and its tests run again.
  - **After the repair of fault 130,** the session that searches for faults made 184 random edits with merges near it, and found nothing.
  - **A limit that this session reported, not checked yet:** for `struct L{T} v::Vector{T} end`, the use `x.v` holds the field when the argument is `x::L{T} where {T}`, but it is an open use when the argument is `x::L`. After a new name of `v`, the
    method with `x::L` has an error, and the answer has no `open_uses`. Each value of `L` has this field, so the use can hold it.
  - **The proof with the property methods of the editor, on 2026-12-29.** `test/DocumentComparison.jl` makes random programs with documents (a type parameter for each cell, a rule for the name `selection`, a check of the new value), maps that
    hand a name on, by an own method or by one with `where {T<:Wrap}`, references that wrap a document that comes from a read, and unions. It is a part of the kind `properties`. A round has 19 programs and 50 edits, and needs 22 s.
    - 13 programs by hand and 120 random programs give each value as in stock Julia, and after 72 random edits the answers are those of a new program.
    - Two limits that the language names itself end some of the runs. An array without a written type can not hold two instances of one struct with type parameters, as `[f(x) for x in xs]` gives them. The converter writes the type of
      almost each such list. And a write into a struct that can not change ends the run ([step 2](#15-the-design-of-step-2)). A search in the editor found no test and no `catch` that depends on the exception of Julia.
  - **The faults put in on purpose, on 2026-12-29:** each of 17 faults changes one rule in [OwnProperty.gl](../../compiler/OwnProperty.gl) or [OpenProperty.gl](../../compiler/OpenProperty.gl), and the tests find each one now. Random programs find 14
    of them in the first 6 rounds, and fixed tests of `OwnPropertyTest.jl` find 3. At the first run, the random programs found 10. No check found a wrong result in the compiler itself.
    - **Four faults showed gaps in the random programs,** and `test/PropertyComparison.jl` has these forms now: an own `setproperty!` that takes only an `Int` or a `String`, alone or beside one for all values; a new value whose type only the run knows, in
      a write to a name of the text; and a `getproperty` that gives its argument `name` another value.
    - **Three faults change no result of a program.** The code of a method for one name can have the type of its own results in place of the written `Any`, and two fixed tests find a fault in this rule. The two others put the code of a struct that
      no use selects into the list of an open use. A new fixed test compares this list.
  - **The measures 5 and 6, on 2026-12-30,** as instructions of the server, which do not depend on other jobs. Each program has 1,000 structs with two cells, and each struct has one function that reads both. The times are rough.

    | The first build of 1,000 structs | `getfield(x, :title)[]` | `x.title` | More |
    |---|---|---|---|
    | the cells have the type `Cell` | 72.4 G, 4.9 s | 104.1 G, 8.2 s | 43.7 % |
    | each cell has a type parameter, as the converter writes it | 929.7 G, 62 s | 992.7 G, 68 s | 6.8 % |

    | An edit with 1,000 functions that read `page.title` | Instructions | Compiled functions | Time |
    |---|---|---|---|
    | the own `getproperty`, with a new rule for a name that no function reads | 0.01 G | 0 | 9 ms |
    | the own `getproperty`, with another value for each name | 17.8 G | 1,001 | 1.6 s |
    | a small `getindex(Cell)` | 18.7 G | 1,002 | 1.7 s |
    | one of the readers, for comparison | 1.4 G | 2 | 0.1 s |

    - **Measure 5 misses its limit of 10 %,** which was a proposal of the assistant. Each name of a struct that a use reads gets a code of its own, about 16 million instructions. In this program each code has one use, so this is the worst case.
    - **The second row has another cause, which the next section describes.** It does not come from the own properties.

### The field of a struct with type parameters

Written on 2026-12-30 by the assistant. These are facts, and one proposal that waits for a decision. Nothing is wrong in a result. It is about the time of a build.

**The problem.** The check of a program with many structs with type parameters grows with the square of their number:

```julia
struct Page1{A, B} <: Document          # and Page2, Page3, …, each one with a field `title`
    title::A
    size::B
end
function read_1(page::Page1)
    return getfield(page, :title)[]     # which type has the field `title` here?
end
```

`Page1` has type parameters, so it is an open type for the compiler. For the type of `page.title`, `list_field_structs` in [OpenField.gl](../../compiler/OpenField.gl) gives all structs with a field `title`, and the compiler compares each one with `Page1`.
But a value of `Page1` can be no other struct.

| Structs with a field `title` | 100 | 200 | 400 |
|---|---|---|---|
| the check now | 0.4 s | 1.4 s | 6.1 s |
| the check with the proposed rule | 0.1 s | 0.2 s | 0.4 s |

These are times of the compiler as Julia code, the least of two runs. The own properties and the type above the structs do not matter: without them the times are the same.

**What it means for the editor: about 3 s of its first build.** The store of the converted editor of 2026-12-29 has the answers of all its questions. 2,273 of them are about a field of a struct with type parameters, and they need 110,825 comparisons. In the
measure above, a comparison needs 0.44 million instructions and 29 µs, so all of them need about 49 G instructions. Most of these structs have a use of only a few of their fields: with a use of each field, it would be 1.33 million comparisons. The number
grows with the square of the program.

**The proposal:** for a type that is one struct, `list_field_structs` gives this struct when it has the field, and else no struct. A trial of this rule in one process gave the same 5,536 answers for three programs, with structs with type parameters, unions,
abstract types and `Any`. It is a change of one function, and it needs a new seed.

### The open uses of documents in the editor

Written on 2026-12-29 by the assistant. These are facts, and one proposal that waits.

**The problem.** The converter gives each document a type parameter for each cell, such as `struct JsonString{C1<:AbstractCell, C2<:AbstractCell, C3<:AbstractCell}`. The converted text of 2026-12-29 has 632 such structs. `list_property_structs` in
[OpenProperty.gl](../../compiler/OpenProperty.gl) leaves out each struct with type parameters. So an open use `element.value` of a document has no code for its name: the ordinary code of `getproperty` runs, gets the name as a value, and looks for the field.

**One read in a small program,** as rough times on a machine with other jobs, with 4 structs behind an open type:

| The struct | Giulia | Stock Julia |
|---|---|---|
| without type parameters, so with a code for the name | 6 to 13 ns | 11 to 14 ns |
| with a type parameter for each cell | 24 to 38 ns | 14 to 19 ns |

With 20 structs, Giulia needs 31 to 36 ns for the second row, and stock Julia 64 to 76 ns. About a fifth of the 24 ns makes the object of the name (`make_symbol_value` and `find_symbol`). The rest is the search of the field by its name, the selection of
`getindex` for the cell, and the objects for the values.

**The share in a key press.** The case "keys of the chat" of the converted editor, with Giulia 2a7dae62a, for one of its last 100 keys with 7 frames and 24 ms of processor time:

- `take_property` runs 23,300 times. In 18,800 cases the text has the name, but the ordinary code of the method runs. These two numbers are exact counts, of reads and writes together. Some of the 18,800 can be names that a struct hands on, such as
  `iomap.grid`; they are not counted apart.
- **The share of the 18,800 uses is between 1.1 % and about 6 %.** This is an estimate, because the executable has no names for its machine code. 1.1 % of the samples are in functions of the run process that only own properties use, and 3.6 % with the functions
  that other code uses too. The upper number takes the parts of the time from the small program.
- With a code for the name, as a struct without type parameters has, a key press would need up to 4 % less time.

**What the exact codes of methods change,** by the session that builds them: a use whose object has a known exact type calls the code for the name, with no `take_property`. An object that comes from a cell has the type `Any`, so its uses stay open.

**What waits.** After the land of the exact codes, count these uses again. When a clear part stays, the proposal comes, together with the object of the name. Two ways are known, and neither is tried:

1. A code for each exact type that the program makes, as [the design](#an-open-use) said. The compiler has no list of these types for an edit; only the builder of an executable has one. And an edit that makes a new type would change the block of each open use of the name.
2. One code for each struct and name, with the type parameters left open. It needs no list. It must find the place of the field when only the type parameters are open, for example because each `C1<:AbstractCell` is an address. Whether a code for a name can have
   open type parameters is not checked.

### What this step needs, and what needs it

- **It can start now.** It needs only the exact and the general codes of step 4 of plan B, and they are on `main` since 351dcde57. It does not need the types and symbols that select a method.
- **It changes the same files as the branch `types-that-select`:** the checker, the layout and the code of a method. So the two do not run at the same time without a merge after each part.
- **The land needs a new seed,** because the four names change the numbers of the names.
- **The first test of the editor that waits,** "a struct of untracked cells" in `UntrackedCellTest.jl`, needs four things: this step; a type without its parameters as a value, and a method for `Type{<:UntrackedCell}`, which plan B has; and
  `getfield(x, 1)` with the number of a field, which is part 2b of this step. No one of them needs another one, so they can come in each order. The test passes only with all four.
- **The converter** can then keep the names of the fields. Today it gives such a field another name.
- **The documents of the editor** also need `new{typeof(a)}(...)`, which plan B has.

### Not in this step

- `(; title, size) = x`. The editor has 2 such places in 934 files.
- `getproperty` with three arguments, and `getproperty` of a type, as in `Label.name`.
- A `maintains` for a struct with an own `getproperty` or `setproperty!`. It is refused with a message. The editor has none.

### A field by its number

The owner approved this small extra part on 2026-12-25 at 09:15, in the window of the session that coordinates the lands: "add `getfield(x, 1)`", after part 2. The rules below are a proposal of the assistant.

In Julia, `getfield(x, 1)` reads the first field, and `isdefined(x, 1)` asks about it. The editor needs two forms:

- **A number in the text:** one place, `getfield(x, 1)` in `CellStruct.jl`. The first test of the editor that waits needs it.
- **A number that is a value:** `getfield(a, i)` for each `i` in `1:fieldcount(T)`, in six files. `ReferenceRules.jl` compares two steps of a reference this way, and the JSON editor needs the references. `DocumentDefaults.jl` and
  `DocumentReflection.jl` also ask `isdefined(value, i)`.

The rules:

- `getfield(x, 1)` of a known struct holds the number of the field that stands at this place, so it costs the same as `x.size`. An edit that changes the order of the fields compiles this function again.
- For a number that is a value, the run process reads the field at this place. A wrong number throws the `BoundsError` of Julia, and a `catch` can take it.
- `rename` changes nothing in such a use, because it has no name. The record of a test holds the names of all fields in their order.
- `setfield!(x, 1, value)` and `fieldtype(T, i)` are not in this part. `SdlBackend.jl` has the only use of the second one, and the JSON editor does not need it.

### The decisions of the owner about step 4

The owner agreed to these four recommendations of the assistant on 2026-12-25:

| | Question | Decision |
|---|---|---|
| 1 | Can the code for one name hold a copy in a copy, against decision 18? | Yes. Without it, each read of a small cell needs 1.1 ns more. |
| 2 | Does an open use get the code for its name in this step, or later? | In this step. It is 8.5 ns in place of 26.4 ns, and Julia needs 9.6 ns (first look; the exact times are 8.3, 25.3 and 9.4 ns). |
| 3 | Is a name that the struct does not have, and for which its method never gives a value, an error at the edit? | Yes, as for a plain struct. |
| 4 | When does the code start: before or after `types-that-select`? | Do not wait. The session that coordinates the lands proposed this order on 2026-12-25: each branch merges only `main`, a trial merge after each part shows the files that conflict, and the branch that is ready first lands first. The other one then merges `main` and makes its seed. |

## 20. The design of a part of a tuple with names

**State: part 1 is approved and built.** The owner approved it with `keys(value)` on 2026-12-25. The rest is a proposal of the assistant from the same day. The owner answered both questions on 2026-12-30: way A for each one. [Decision 252](../../documentation/design/architecture-decisions.md#252-a-use-of-the-type-any-takes-a-part-of-a-tuple-with-names) replaces the fourth point of
[decision 164](../../documentation/design/architecture-decisions.md#164-a-tuple-with-names-has-the-type-of-julia).

### The problem

A function of the editor gets a struct in one call and a tuple with names in another one, and reads the same name of both. Two tests of the key press in a JSON document need it:

```julia
struct Gather
    by_key::Dict{Any,Any}
end
find_entry(layout, key) = get(layout.by_key, key, nothing)
get_children(iomap) = iomap.child_iomaps

find_entry(Gather(entries), key)                 # Giulia and Julia: the entry
find_entry((spans = [], by_key = entries), key)  # Julia: the entry. Giulia: the run ends
get_children((child_iomaps = ["a", "b"],))       # Julia: ["a", "b"]. Giulia: the edit is refused, because no struct has a field `child_iomaps`
```

Giulia asks for the test `layout isa NamedTuple`. The converter can not write it: the text of the editor has one read for both values.

**Why the rule of today is so.** The type of `item.width` with `item::Any` comes from the fields `width` of the structs of the program. A part of a tuple can have each type, so the result can be a value of a type that the code does
not expect. Decision 164 rejected the type `Any` for these uses, "because a tuple is rare there and a field of a struct is not".

**What changed since then.** Part 3 of step 4 gives a use the type `Any` when a struct with an own `getproperty` can be the value. For a value of the type `Any`, one such struct in the whole program is enough. So today, the first own
`getproperty` of a program changes the type of each such use.

### The design

1. **The run gives the part.** When the value is a tuple with names, `value.name` gives the part with this name, with the type that it has. The search exists already: `take_named_part` of `runtime/Machine.c`.
2. **The other functions with a name do the same:** `getproperty(value, name)` and `getfield(value, name)` give the part, `hasproperty(value, name)` and `isdefined(value, name)` say whether there is one, and `propertynames(value)` gives the names.
   Today, each of them ends the run for such a value. So four texts of errors go away: "test it with `isa NamedTuple` before the use of its part", and "takes no tuple in the place of an open type" for a tuple with names in three functions. For a
   tuple without names, they stay.
3. **A name that the tuple does not have ends the run without a `catch`,** with the names that it has, as for a value of the type `NamedTuple` today. Julia throws a `FieldError` that holds the type of the tuple, and the run can not make this type yet.
4. **A write `value.name = x` ends the run,** as today. In Julia, it throws too, because a tuple does not change.
5. **A value whose type leaves no place for a tuple keeps its rules.** With `item::Item`, for an abstract type `Item` of the program, the type of `item.width` comes from the structs below `Item`, and a name that none of them has is an error at the edit.
6. **The lists stay the same.** `uses` and `rename` of the field `Gather.by_key` list `layout.by_key` as an open use, as they do today. A part of a tuple has no number, so it has no list.

### The questions

**Question 1: which type has the use when a struct of the program also has the field?** For example `layout.by_key` above, in a program without an own `getproperty`.

| | A: always `Any` (proposed) | B: the type of the field, as today |
|---|---|---|
| A part of the type of the field | gives the part | gives the part |
| A part of another type | gives the part, as in Julia | **the run ends with an error, and Julia gives a value** |
| `layout.size + 1`, where each field `size` is an `Int` | the run selects the operation, so it is slower | direct, as today |
| The first own `getproperty` in the program | changes no type | changes the type of each such use to `Any`, as today |

A is the rule of Julia, and it needs no reason that a user must learn. A program that needs the speed writes the type: `layout.size::Int`, or an abstract type for the argument.

**The answer of the owner, 2026-12-30: way A,** "Yes to both" to the question "do you agree with way A for the type of a field when the type of the value is not known, always `Any` as in Julia?". It is
[decision 336](../../documentation/design/architecture-decisions.md#336-a-read-of-a-field-gives-any-when-a-tuple-can-be-the-value).

**Question 2: what does the edit say about a name that no struct has?** For example `iomap.child_iomaps` above, or a wrong name such as `label.widht` with `label::Any`. Today, it is an error, which also finds the wrong name.

| | A: a warning | B: an error, unless the text of the program has a tuple with a part of this name |
|---|---|---|
| `iomap.child_iomaps` | runs | runs, because the text has `(child_iomaps = …,)` |
| The wrong name `label.widht` | a warning at the edit, and the end of the run | an error at the edit |
| A tuple whose text is in no function of the program, as in a test that comes later | runs | an error until this text comes |
| The work of the compiler | none | a new list of the names in all tuples of the program, which each edit keeps up to date |

In a program with an own `getproperty`, the edit says nothing about such a name today, because the method can take each name. Both answers keep this. So the editor gets no warning here, and the question is about other programs.

**Answer of the owner on 2026-12-30: way A.** The question was "Do you agree with way A, a warning in place of an error?", and the answer "Yes". It is [decision 340](../../documentation/design/architecture-decisions.md#340-a-field-that-no-struct-has-gets-a-warning-when-a-tuple-can-have-it).

### What it reaches, and what it costs

- **The editor: question 1 changes no use there.** The program of the key press has 38 own methods of `getproperty` (counted in the converted text of 2026-12-25, 16:00). So each use on a value of the type `Any`
  has the type `Any` already, and A costs nothing.
- **A program without an own `getproperty`** pays for A. Not measured yet. The measures, after the land of step 4: how many uses of the compiler, of the server, of the library and of the test programs get another type, the exact instructions of the
  compiler before and after, and the time of `item.size + 1` in a loop with `item::Any`.

### The programs that way A refuses

**The rule.** `item.size` has the type `Any` when the type of `item` is not known. A place where the compiler must know a type refuses such a value. The rule explains each row below. All facts here are from the assistant, 2026-12-30.

`main` takes these programs only as long as two things are true: no struct of the program or of the library has a field `size` of another type, and no struct that can be the value has an own `getproperty`. When a second struct gets the field
`size::String`, `main` refuses the same functions with the same messages. For a struct, `main` gives the result of stock Julia. For a tuple with names, its run stops with a `MissingFormError`, where stock Julia gives the result.

| Group | A program that only the branch refuses | The shortest way out |
|---|---|---|
| 1. The place takes only a type that the compiler knows | `Vector{Int}(undef, item.size)`, `parse(Int, item.name)` and `tryparse`, `for (a, b) in zip(items, item.items)` (only the first list can be open), `eachindex(item.items, items)`, `reinterpret(UInt64, item.rate)`, `unsafe_load(item.address)`, `unsafe_store!`, `unsafe_string`, `Ptr{T}(item.address)`, `getproperty(item, item.word)` and `setproperty!`, `rand(item.items)`, `rand(1:item.size)`, `fetch(item.task)`, `wait`, `schedule`, `errormonitor`, `notify(item.condition)`, `sleep(item.rate)`, the keywords in `string(x; base = item.size)`, `pad`, `round(x; digits = item.size)` and `notify(condition; all = item.flag)`, `IOContext(io, item.word => 1)`, a call of C with `item.name` for a `Ptr{UInt8}`; without the library also `for i in 1:item.size` and `[i for i in 1:item.size]` | `item.size::Int` |
| 2. A default value with a written type | `f(item, count::Int = item.size)`, `f(item; count::Int = item.size)` | `item.size::Int` |
| 3. A function whose result has a fixed type | the start function of an executable, `make_state()` and `advance(state)` of `giulia run`, and a test that gives the field itself (`return item.flag`; `return item.size == 3` is good) | `function give_code()::Int`, `function test_flag()::Bool` |
| 4. A method that can now call itself | `Base.length(a::Own)` with `return length(a.part.items)` and `part::Any`, because the run can select this method for the open value; also `==`, `isless`, `+`, `getindex`, `push!`, `copy`, `in` and own functions | `function Base.length(a::Own)::Int`, or `::Any` |
| 5. A declared fact | `requires(item.size > 0)`, `provides(…)` and `keeps(…)` with a calculation (the owner accepted these), `declares(makes_nothing)` and `keeps(makes_nothing)` with a read (the owner accepted the first), `keeps(keeps_nothing)` with a read, `declares(ends, measure = item.size)`, `declares(makes, bytes = item.size)` | `item.size::Int`; for `makes_nothing` only `item::Item` or `item isa Item &&` |

- **Each way out ran.** 24 programs of the groups 1 and 2 with `item::Item`, with `item.size::Int` and with a variable `size::Int = item.size`, 7 methods of the group 4 with the written type and with `::Any`, and the programs of the group 3. On the branch, each result
  is the one of stock Julia, for a struct and for a tuple with names. `main` takes the ways out too. `item::Item` is a way out in each group.
- **The owner accepted the refusals of the five groups for this land** on 2026-12-30 ("Yes").
- **Each error names a way out that works.** *(done 2026-12-30, before the land)* The old end "test it with `isa` first" was wrong for a field: after `if item.size isa Int`, `Vector{Int}(undef, item.size)` is still refused, because the second read can give another value. A variable
  keeps this end. Another value gets "write its type, as in `item.size::Int`", or "write its type behind it with `::`" when more than one type fits. A test, a start function, `advance(state)` and `Base.isequal` get "write `::Bool` behind its arguments" with their type. A number for C gets
  "change it into this type, as in `Int32(item.size)`", because `Int32(…)` takes each number. A calculation gets "write the type of `item.size` behind it with `::`": the new test showed that `(item.size - count)::Int` is not enough in a measure, because the operation of an open value can change something. Only the type of the object helps `makes_nothing`, so its error asks for this type, and it names the field in place of `getfield`. The rules and the results of programs did not change.
  "the error of a value of an open type names a way out that works" in [OpenPartTypeTest.jl](../../test/OpenPartTypeTest.jl) takes the way out of 29 errors, and compares the results with stock Julia for a struct and for a tuple.
- **How many programs.** The converted editor (42,367 definitions with its library) has 0 errors on the branch, as on `main`. The compiler, the server and the library have none. Of the 6,811 texts of programs in the tests and in the documents, the branch refuses none that `main` takes, and `main` refuses 20 that the branch takes. One test needs a written type: the start function of
  `test_build_beside_collect` in [CollectBesideRunTest.gl](../../test/CollectBesideRunTest.gl).
- **The 13 files of `test/adversarial` show no other refused program,** on a trial merge with `main` 76b1b8bf3. One check of `FactsAfterEdits.jl` must change at the merge: its error `take_one(1).no_such_field` is only a warning now
  ([decision 340](../../documentation/design/architecture-decisions.md#340-a-field-that-no-struct-has-gets-a-warning-when-a-tuple-can-have-it)). With `"a".no_such_field`, which is an error, the file passes.
- **What only `main` refuses.** `f(item)::Int` with `return item.name`, where no field `name` is an `Int`. The branch takes it, and the run stops when the value does not fit, as in Julia.
- **Another way for the groups 1 to 3, not built:** the compiler writes the test itself. Where a place takes one type, such as `Int` for the count of an array, an open value gets the test of `item.size::Int`, and the run stops with an error when the value has another type.
  This is no guess, and a right program gives its result. It does not work where the place takes more than one type: `zip`, `eachindex` with two lists, `rand` of a list, `reinterpret`, `unsafe_load` and a call of C. It holds for each open value, not only for a field. So the
  edit no longer finds a wrong `parse(Int, x)` with an open `x`, and about 17 tests that expect the error change. The group 4 needs another rule: a method that only an open value can lead back to itself has the result `Any`.

### The parts

**Only part 1 belongs to the way to the JSON editor.** It depends on neither question. On 2026-12-25, the owner asked to work only on this way, so the other parts and the two questions waited until the JSON editor ran.

1. *(done 2026-12-25, and on `main` with the commit add2cfc36)* The run gives the part and answers the questions of point 2, for a use that has the type `Any` already. The two programs of the editor are tests, with the same results as in stock Julia. As small programs, they have no own `getproperty`, so
   each test gets one struct with such a method, as the editor has.
   `isdefined(value, name)` is not in this part. It is on `main` with the merge 5141ae639, also for a value of the type `Any`.
   **`keys(value)` of a tuple with names is in this part too,** a proposal after a request of 2026-12-25 from the session that converts the editor. 6 of the 127 tests of the key press need it, as in `for name in keys(changes)` with
   `changes = (; replacements...)`. It is one method, `keys(items::NamedTuple) = propertynames(items)`, and gives the names as in Julia. The tests are a known tuple, a tuple from the keywords of a call, one without parts, and one from a
   list of `Any`.
   Facts from the work, by the assistant:
   - **The use says whether it takes a part.** `read_field` has a new argument, and `take_called_field` a new form. Without this, a use of the type `Union{Nothing,Int}` would get a value of another type.
   - **The facts had to change.** A part always gets a box, so a use of the type `Any` can make a value also when no field of this name needs a box. The check of the memory facts found this.
   - **Fault 153: an instance ended with a crash.** The server did not send the names of `NamedTuple` and of `Tuple` for a value that an earlier request made. So `value.size` and `getfield(value, name)` ended with "crashed" and
     no reason, in place of a message such as "a value of Tuple{Int64, Int64} has no field size". `main` has this fault too, at b547c0922. The instance keeps its variables after it. `can_have_layout` of [Code.gl](../../server/Code.gl) has the repair, and `FieldNameServerTest.jl` the test.
   - **The converted text of the editor, counted by the session that converts it, on dc6c8c0b0, 2026-12-25:** 117 of the 127 tests of the key press and 237 of 254 checks pass, and no test gives another value than Julia. The two uses
     `value.name` of the editor work, so they have the type `Any` there. The 6 tests with `keys(changes)` still wait, for a list `CellList{Int}` as a value, which another branch builds. Giulia accepts their function with
     `keys(changes)` now, but no test runs it yet.
   - **Question 1 shows itself soon.** When a new name leaves only one struct with the field `size`, the use gets the type of this field. A test that reads the same name from a tuple then ends its run. In the editor this can not
     happen, because of its own `getproperty` methods.
2. The types of question 1, and the measures. *Built on 2026-12-30 on the branch `open-field-is-any`, not landed.* Facts from the work, by the assistant:
   - **Only a read gives `Any`. A write keeps the type of the fields.** The first form gave both the type `Any`. Then `shelf.kept = (value = number,)` with `kept::@NamedTuple{value}` ended the run, because the run process does not change a value of
     `@NamedTuple{value::Int}` into this type, and the code did it before. No tuple can change, so the reason for `Any` does not hold for a write.
   - **The run process became simpler.** Each read whose object can be a tuple with names has the type `Any`, so `read_field` needs no argument that says whether the use takes a part, and `take_called_field` no form for it.
   - **The count, on `main` 3bbc29b29: no use of the compiler, of the server or of the library gets another type** (11,426 checks for the first two; 5,727 checks for the library, where 409 uses are open and 4 can meet a tuple with names, which have the type
     `Any` already). In the test programs, 6 reads of `test/FullStackProgram.gl` change. So the exact instructions of the compiler can not change by these types.
   - **In the editor, no read changes either.** Its converted text of 2026-12-30, 13:04, has 1,578 own methods of `getproperty`, and its store has 19,350 questions about a field: 1,563 names on a value of the type `Any`, and none on a union with a tuple
     with names. A read of a value of the type `Any` selects one of these methods in the run, so it has the type `Any` already.
   - **The time of one round of a loop,** 5 million rounds, the best of 5, two runs of the measure, on a computer with other work. The objects are in a list of 32; `item` has the type `Any`, and with `item::Item` the list has this type.

     | The round | `main` | the branch | stock Julia | instructions, `main` and the branch |
     |---|---|---|---|---|
     | `total = total + item.size + 1`, objects of one struct | 2.2 ns | 13.1 ns | 35 ns | 57 and 258 |
     | the same, objects of four structs | 2.2 ns | 12.9 ns | 36 ns | 57 and 258 |
     | `total + (item.size::Int) + 1` | 2.2 ns | 9.3 ns | 14 ns | 57 and 195 |
     | the first one with `item::Item` | 2.2 ns | 2.2 ns | 30 ns | 57 and 57 |
     | `item.size = i` | 9.9 ns | 10.2 ns | 45 ns | 240 and 240 |

   - **A program that `main` takes can be refused:** `declares(makes_nothing)` with `return item.size` and `item::Any`. The part of a tuple needs a box, so the read can take memory. With `item::Item` the method is correct.
   - **A second kind of program is refused,** found by `CompareTest` on 2026-12-30: a condition such as `requires(is_small(label))`, where `is_small(label)` computes `label.size * 2 < 10`, and the same calculation in a method with `keeps(…)`. The run selects the
     method of `*`, so the compiler can not say what the call changes, as for each other open value. `label::Label`, `label.size::Int` or `label isa Label &&` make the program correct. The owner accepted this refusal on 2026-12-30.
   - **A function that only reads a field keeps its place in the list of the calls that wait.** The read gives the result of the run process as it is, so LLVM made a jump of the call in `read_size(item) = item.size`, and the list after a
     `FieldError` had no line of this function. The call in the text of `@read_field` has the word `notail`. Fault 398 is the same gap in the other calls of the run process, and it stays open.
   - **An edit of a struct compiles less.** A new struct with a field `size` of another type compiled each function with `item.size` again, because the type of the use changed. The use has the type `Any` now, so
     the edit compiles and runs nothing (`test_edit_of_field_runs_only_its_uses`: 0 functions and 0 tests, before 10 and 5).
3. The message of question 2. *Built on 2026-12-30 on the branch `open-field-is-any`, not landed.* Facts from the work, by the assistant:
   - **The warning needs no new question.** The answer about the field, `ASK_FIELD`, says already that no struct has the name, and a new struct with the field changes this answer. So the check of the function runs again, and the warning goes away.
   - **A union keeps its error,** when no struct and no tuple that it names has the field. When one of its tuples has it, or it holds `NamedTuple`, the use has no error and no warning.
   - **A proposal for later: a near name for each missing name,** a function, a struct or a field, such as `width` for `widht`. No message has one today, and the store has no list of all names. It needs a word of the owner.
4. The random programs of `test/PropertyComparison.jl` get tuples with names, and structs with type parameters. The documents say what the two answers change.
