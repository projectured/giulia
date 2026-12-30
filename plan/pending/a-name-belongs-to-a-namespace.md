# A name belongs to a namespace, and each definition has versions

> **Status (2026-12-30):** approved. Step 1 is done, and step 2 is built on the branch `definition-versions`, and step 3 is in work on the branch `namespaces`. The owner made the model of [section 2](#2-what-is-decided) on 2026-12-29 and 2026-12-30, one point at a time. The points of
> [section 3](#3-the-proposals) are proposals of the assistant, and the owner approved them with the plan on 2026-12-30: "Yes, I approve this". Each step starts only with the word of the owner.
>
> **The word for step 2 and step 3 (2026-12-30, 14:57).** The question was: "Can "Giulia team" start step 3 on a branch, and can step 2 land and be pushed when all its tests pass and its limits still hold?" The answer of the owner: "Yes".
> So step 2 lands without a new question only when all three limits of [step 2](#5-the-steps) hold on the final base. When one does not hold, or when the row of a `load` of one more commit is over 2 %, the owner decides again. A land of step 3 needs a new word.

[Names, groups and versions](../../documentation/design/names-and-versions.md) describes the model. This plan says how Giulia gets it.

## 1. The problem

**A name can mean the wrong function.** The library has about 1,100 words that a program sees. An agent that does not know one of them writes a function of its own:

```julia
function isspace(character::Char)::Bool       # only for its own work
    return character == ' '
end
```

When the library is in the program first, this text replaces the `isspace` of the library, with no message. Then `strip("\ta ")` of the library gives another result. When the program is first and the library comes
with a merge, both functions stay. So the order decides, and no agent sees it (fault 329). In Julia, the program gets a function of its own. 718 of the 1,100 words are no names of `Base` in Julia, so an agent that knows Julia can not know them.

**A number says the wrong thing.** When two functions have one name, a text shows `isspace₁₂` and `isspace₄₂`. A reader can not see if these are two independent functions or two versions of one. The number has no meaning
that helps a reader.

**A version of a function has no name.** The store has each version of each definition, but no command names one. And a version of a function covers only its comment line: a new method changes what the function does, and
its version stays.

**A program with modules loses them.** ProjecturEd has 266 modules. Two of them can each have a function `peek`, so the converter writes `peek_SqlModule`. In the converted editor with the chat, 286 definitions have such a name.

## 2. What is decided

The owner decided these points on 2026-12-29 and 2026-12-30:

| | Decision | Words of the owner |
|---|---|---|
| A | The library has no special rule. | "I think the library shouldn't be handled specially" |
| B | A function and a method have versions. A program version refers to function versions, and a function version to method versions. | "A program version refers to function versions which refers to method versions." |
| C | A method and a call refer to a function without a version. | "Yes, I agree" |
| D | A version of a function covers its methods, so its meaning never changes. | "In Giulia today the meaning of a specific version of a function can change, so it's no longer immutable" |
| E | Independent functions with one name differ in something else than a number. | "completely independent functions with the same name should be different in something else from their versions" |
| F | Groups define order, namespaces define the meaning of words, and a definition can stand in many of both. The save chooses one view. | "Groups define order. Namespaces define meaning for words." |
| G | The name belongs to the namespace. A definition has a default namespace, as it has a default group. | "It's like the default group,a default namespace, no?" |
| H | `using`, `import` and `export` are operations on the store. Namespaces and groups have versions. | "They are just operations on the store for a programs namespaces." |
| I | `using` is a link that stays, and it points to a version. Two namespaces can link to each other. | "It can be a link which stays but can point to a version so we spare the copy" |
| J | An own word wins over a word of a link. Two links with two meanings for one word need the long form. | "Yes" |
| K | The printer can choose any form, and so can an agent, as long as the text gives the same functions when it is read. | "the printer cab optimize however it wants as long as it's properly prefixed" |
| L | A definition with a plain word belongs to the own namespace. A method for another one needs the long form. | "Yes" |
| M | The number of a version says which version it is, and "made from" says how two versions are related. | "Yes" |
| N | No store needs a migration. | "there are no other stores then the ones you created" |
| O | An edit moves a link itself when each used word still means the same thing. The move makes a new version of the namespace ([proposal 10](#3-the-proposals)). | "I agree, I assume it creates a new version right?" |

These points change older decisions:

| Older decision | What changes |
|---|---|
| [44](../../documentation/design/architecture-decisions.md#44-a-name-has-its-number-only-where-the-name-is-not-enough): a name has a small number where the name is not enough | The namespace takes the place of the small number (point E). |
| "both made a thing with the same name: both stay" ([program.md](../../documentation/package/compiler/program.md#a-merge-and-an-edit-of-an-older-program)) | It is a conflict in one namespace, because there a word means one thing. |
| [46](../../documentation/design/architecture-decisions.md#46-a-place-is-a-group-and-a-key-between-two-others): a thing has one place | It stays for the default group. A definition can have more places in other groups (point F). |
| [70](../../documentation/design/architecture-decisions.md#70-git-has-the-program-as-text-with-the-numbers): git has the program as text with the numbers | The files have words in place of the small numbers. |
| Proposal 26 of [the roadmap](the-roadmap.md): a store has an identifier for its small numbers | No small number needs it. [Section 6](#6-the-work-that-this-plan-touches) says what this means for the branch `store-identifier`. |

These decisions stay as they are: a content holds long numbers in the place of names ([43](../../documentation/design/architecture-decisions.md#43-a-content-is-a-text-with-numbers-in-the-place-of-names)), and a text of a program has no `module`,
`using`, `import` or `export` (the owner, 2026-12-29).

## 3. The proposals

All points of this section are proposals of the assistant, approved with the plan.

| | Proposal | Rejected |
|---|---|---|
| 1 | **A namespace is a thing of the program,** as a group is one. Its long number comes from its name, so two branches that make `Tokens` make the same namespace. A name can have dots, such as `Base.Iterators`, and this is only a name. | A namespace inside another one. No rule needs it. |
| 2 | **A definition has its default namespace as a new part, beside its name.** The name is its word there. Each other word is an entry of its own: a namespace, a word and a function. | One list of words in each namespace. Two agents that each add a function then change one common part, and each merge has a conflict. |
| 3 | **The version of a thing is one more part of it,** with a number as its value. An edit writes it when it changes something that the version covers. A thing without this part has version 1. So a load of a whole program writes no row for it, and "made from" is the version in the programs that a program was made from. | A table with a list of all methods for each version. It repeats what the store knows already. |
| 4 | **A merge gives a new number only when both sides changed the thing.** When one side changed it, its version holds. | A new number at each merge. |
| 5 | **A version lives as long as its program.** `collect` deletes old programs as today, and git has the older texts ([decision 33](../../documentation/design/architecture-decisions.md#33-the-store-keeps-no-history)). The highest number of each thing stays, so no number is used two times. A program whose version a link names stays too. | All versions stay for ever. The store then only grows. |
| 6 | **The namespace of a text is a line `# namespace Tokens`,** in the same way as the line `# group tokens.gl`. The option `--in-namespace Tokens` does the same for a text without such a line. Without both, a text is in the namespace `Main`. | A form of the language. The owner wants no such word in the parser. |
| 7 | **`Base` is the namespace of the library and of the functions of the language.** Each new namespace has a link to it. So `Base.isspace`, `Base.size` and `Base.length` have one form, as in Julia. Dates, iterators and other parts that Julia has in modules get the names of Julia, such as `Base.Iterators`. | The name `Library`. A text would then not run in Julia. |
| 8 | **An own function can not have the name of a function that the compiler knows,** such as `length`. This is the rule of today, and the error says to write `Base.length` for a method. It is a limit of the compiler, and not of the library. | The rule goes away in this plan. The compiler finds these functions by fixed names, so this is a larger change of its own. |
| 9 | **Two different things with one word in one namespace are refused** in an edit. In a merge, they are a conflict, and the answer shows both definitions. The agent gives one of them another word or another namespace. | Both stay, and a use is an error. The fault then shows late and at another place. |
| 10 | **An edit moves a link itself,** when its text uses a word that the link does not have yet, and each word that the own namespace uses still means the same thing. The server compares the things and not the words. When a definition moved from one linked namespace to another one, the edit moves both links. The links are a part of the namespace, so the move makes a new version of the own namespace, and the old version keeps its links. One edit makes one new version, however many links it moves. A link can point to a version that the same edit makes. The answer names each link with its old and its new version. When a used word would mean another thing, the edit is refused, and the error names the way out: write `Cells.make_group`, or move the link with `giulia using main Tokens Cells`. | An edit is refused for each new word, and the agent moves the link with a command. This was the first form of this proposal, and [step 1](#5-the-steps) counted it: 18.5 % of the commits with code need such a move. Also rejected: a link moves without an edit in its own namespace. A word can then change its meaning, and nobody sees it. |
| 11 | **A use of a deleted thing, and a field that the object does not have any more,** keep their thing when the same definition comes back with the same word at this use. The text shows only the word, and the error says what it was. | A mark in the text. It would be a new form that Julia does not know. |
| 12 | **A variable that hides a word** makes the printer write the long form at each place that sees the variable. A use there that needs the long form is refused when a variable also hides the name of the namespace. | |
| 13 | **Git has words in place of small numbers.** The file `numbers` has the long number for each word, such as `Tokens.isspace(Token) p8w4c6t1xz`. A new file `namespaces` has the links, the imports and the exports. A link says how the linked version differs from the one in the same commit, because the number of a version counts in one store. | The number of the version in git. It means another version in another store. |
| 14 | **`x₁` becomes an ordinary name,** as in Julia, because no digit below the line has a meaning any more. | |

**The commands.** The names of the new ones belong to these proposals:

| Command | What it does |
|---|---|
| `giulia namespaces <branch>` | lists the namespaces with their version, their links and the number of their words |
| `giulia using <branch> --from <program> <namespace> <other>` | adds a link to the newest version of the other namespace, or moves the link to it |
| `giulia import <branch> --from <program> <namespace> <thing> [<word>]` | gives a thing a word in a namespace |
| `giulia export <branch> --from <program> <thing>...` | marks words for the links |
| `giulia move <branch> --from <program> <thing> --namespace <namespace>` | gives a definition another default namespace |
| `giulia versions <branch> <thing>` | lists the versions of a thing, with the versions that each one was made from |
| `giulia show <branch> <thing> --version <number>` | prints an older version |

An agent brings an older version back with `show --version` and `set`. This makes a new version with the same text.

## 4. An example from start to end

Alice makes a namespace with a function of her own, and adds a method to the function of the library:

```
$ giulia set main --from 14
# namespace Tokens
struct Token
    kind::Int
end
function isspace(token::Token)::Bool
    return token.kind == 3
end
function Base.isspace(token::Token)::Bool
    return isspace(token)
end

{"program": 15, "changes": [
  {"slot": "Tokens.Token", "change": "added", "version": 1},
  {"slot": "Tokens.isspace(Token)", "change": "added", "version": 1},
  {"slot": "Base.isspace(Token)", "change": "added", "version": 1, "function_version": {"old": 1, "new": 2}}], …}
```

Bob reads the older version of the function of the library:

```
$ giulia versions main Base.isspace
{"thing": "Base.isspace", "versions": [{"version": 2, "made_from": [1], "program": 15}, {"version": 1, "made_from": [], "program": 3}]}
```

## 5. The steps

Each step has a land of its own, and it updates the documents of its part and [names-and-versions.md](../../documentation/design/names-and-versions.md), where the built part loses its mark "planned".

- [x] **Step 1: the probe, no change of the system. Done on 2026-12-30.** It answers four questions with the modules of ProjecturEd and its last 400 commits. It has 266 modules, and 201 of them have 2,265 links with `using`:
  1. How often does an edit need a move of a link, because it uses a word that is new in another namespace? This is the largest risk of point I for an agent.
  2. How many rows and how much time do a word, a link and a version cost, for a load and for an edit?
  3. How often does a text of today show a small number, and for which of the reasons: two things with one name, a hidden name, a field, a deleted thing, a call of a macro?
  4. Which names of ProjecturEd meet each other in one namespace after the conversion?

  **It stops the plan** when more than one of ten commits needs a move of a link, or when a cost of [section 7](#7-the-measures) can not hold. The owner then decides again.

  **The answer to question 1** was over this limit. Only 18 of the last 400 commits change a definition in a module, so the count took the last 2,000:

  | Commits | Number | Of the commits with code |
  |---|---:|---:|
  | that change a definition in a module | 712 | 100 % |
  | that need a move of a link | 132 | 18.5 % |
  | the same, where one commit adds the word and uses it | 85 | 11.9 % |
  | with a move that gives a used word another thing | 0 | 0 % |

  The 132 commits move 381 links. The last row compares the things behind the words: in no commit does a used word go to another definition or to none. One commit must move a second link, because a definition went from one linked module to another one. A
  count that compares only the words finds seven commits for this row, so the server must compare the things. "The same definition" means here that only one of the two modules defines the word. The count does not know the words that a macro exports, and
  each link starts at the newest version. The owner decided again on 2026-12-30: an edit moves the link itself (point O).

  **The answers to all four questions.** The converted text is that of the editor with the chat: 98 modules of ProjecturEd in 20 packages, and code of `Base` and of other packages.

  | | Question | Answer |
  |---|---|---|
  | 1 | commits that need a move of a link | 132 of 712 commits with code, 18.5 %. No move gives a used word another thing. |
  | 2 | one more row in the store | about 14,000 instructions and 14 to 16 bytes, from a small table in SQLite |
  | 2 | a namespace for each of 10,000 functions | about 0.4 % of a `load` into an empty store. The limit is 2 %. |
  | 2 | the versions of a method and of its function | two rows, about 0.1 % of an edit. The limit is 2 %. |
  | 2 | a move of a link | one text with the links of the namespace, 11 on average, and two rows. The check of the used words is not measured, because it has no code. |
  | 3 | small numbers in the text of Giulia's own program | none in the code of 6,440 shown definitions, and 27 in comments |
  | 3 | things with one name in the converted text | none: the converter gives each one a name of its own. Hidden names, fields and calls of macros are not counted there. |
  | 4 | words of ProjecturEd that meet in one namespace for the whole program | 105 of 11,488. Each one starts with `_`. |
  | 4 | the same with one namespace for each package, and for each module | 41, and 0 |
  | 4 | words of ProjecturEd that the library has too | 2: `Event` and `peek` |

  **The recommendation of the assistant:** start step 2. It needs no namespace, and the rows of the versions cost much less than their limit. The limit for question 1 is no reason to stop any more, because an edit moves a
  link itself (point O). Three points for the later steps:
  - Each module of ProjecturEd gets a namespace of its own after step 4. One for each package leaves 41 words that meet.
  - Step 4 measures the check of a moved link with 266 namespaces and 2,265 links before its land. This is the only cost without a number.
  - Step 6 has no real example of a call of a macro that defines nothing, so its form needs a proposal of its own.
- [x] **Step 2: versions. Built on 2026-12-30, and not landed.** The part with the number, `versions`, `show --version`, and the versions in the answers of an edit, a merge and `compare`. It does not need the namespaces, and an agent can use it at once.
  [store.md](../../documentation/package/server/store.md#the-versions-of-the-definitions) has the rules, and [the command reference](../../documentation/guide/command-reference.md#the-versions-of-a-definition) the commands.
  Decisions of the assistant during the work, where the plan said nothing:
  - The part has the number 10, after the parts of a thing and the part 9 of a conflict. No branch with a part above 8 exists, so the number is free.
  - A table `last_versions` keeps the largest number that a definition ever had. Only `collect` writes it, before it deletes programs. The entry goes away with the last program that has the definition.
  - A renamed field shows the versions of its struct as `type_version`, because the version of a struct covers the names of its fields.
  - What the call of a macro defines gets a new version with the call.
  - The version of a merge with a decision is that of the source when the decision is the text of the source.
  - A group gets versions in step 7, when it has a list of its own. A function of the language gets them in step 3, with its place in `Base`. The own methods of such a function have versions now.
  - A definition that an agent deletes and writes again is a new thing for the store, as today. So it starts with version 1.
  - `show --version` finds the versions of all branches, and it is a merge in the memory of the request. It is refused when the version does not fit into the program any more.

  **The three limits hold.** Measured on 2026-12-30 on the final base, in instructions, with the versions (d4801b521) and without them (32b635df9). The two rows of `load` and the row of `show` are the medians of
  four runs of each side in turn:

  | Measure | Difference | Limit |
  |---|---|---|
  | `load` into an empty store, 10,000 functions | +0.13 % | +2 % |
  | an edit with its tests, 10,000 functions, no other function reaches the edited one | +0.50 % | +2 % |
  | the same, one function reaches all | +0.02 % | +2 % |
  | the same, all functions reach the edited one | +0.29 % | +2 % |
  | an edit with its tests, the small example | +0.49 % | +2 % |
  | the size of the store after 1,000 edits, 2,000 functions | 6.71 to 6.80 MB, +1.4 % | +5 % |

  - The history itself grows by 4.9 % more: 1.41 MB in place of 1.34 MB for 1,000 edits. So the difference of the whole store goes toward this number when a history gets long.
  - A `load` of one more commit has 1.95 % more. A `set` that gives a definition a new version has 2.0 % more, `show` of one function 1.1 %, and a rename of a function with 1,000 callers 0.8 %.
  - Each connection reads the text of the table `last_versions`, which is about 17,000 instructions for each request.

  **Three repairs that the exact run asked for:**

  - The query for the next version of a definition read the versions of all definitions, because SQLite took the index `changes_by_version`. With `MAX(+version)` it reads only the rows of the definition.
  - The statements of the versions used all 120 places of the pool of a connection for short allocations. Each run of a statement then called `malloc` and `free` with a lock. The pool has 200 places now.
  - An edit that can give no definition a new version, such as a rename, asks the store for nothing and makes no table in the memory.

  **A store of `main` opens in the new server.** A store with 10,000 functions, two branches, three edits and a merge kept each text byte for byte, and its test passed. The first edit of a function gave it version 2. A store that
  has its own server keeps this server, as before.

  **To do when `main` with the repair of the fault 387 comes into the branch.** That repair stores the program of the agent when it merges an edit of an older program. Git shows no conflict here, so `store_edit!` needs a change by hand, in this order:
  1. `store_program!` writes the program of the agent, with an empty list as `sources`.
  2. `keep_written_parts!` makes this program the stored one of `edited`.
  3. Only then `write_program!` writes the merged program, with `[edited]` as `sources`.

  `find_source_version!` reads the version of the source from the store. Without 2, it reads the versions of the program of `--from`, and a new text gets the number of an old one. With an empty list in 3, nothing is wrong, but the same text gets
  two numbers. `merge_edit!` compares `edited` with its stored parts, so it comes before 2. `start_change_answer` gets `edited` too, and it must need nothing from before 2. The checks are `MergedEditTest` and the comparisons `agent-texts` and
  `program-merges`; the last one needs edits with `--from` of an older program, which it does not have.

  **The numbers of the queries** in `server/Store.gl`: `build-copies-parts` is on `main` with 135 to 139, and this branch lands before `new-code-in-a-program`. So 135 to 139 of this branch become 140 to 144, and `QUERY_COUNT` becomes 144. Git shows no conflict for this either.

  **The order of the lands:** the repair of the fault 387 with `choose-by-tuple-parts`, then `ten-repairs`, `memory-joined`, and this branch.
- [ ] **Step 3: namespaces in the store and in the binder.** The part of a definition, the entries, the words of `Base`, the long form in the reader and the printer, the line `# namespace`, the rule for a definition with a plain
  word, and the refusal and the conflict of proposal 9. A program without a line `# namespace` stands in `Main`. This closes fault 329: the six programs of its test, and each of the 1,100 words of the library as an own function.
- [ ] **Step 4: the operations.** `using`, `import`, `export`, `move --namespace` and `namespaces`, the links with a version, the rule for two links, and the move of a link by an edit, with its refusal (proposal 10).
- [ ] **Step 5: git.** The files with words, the file `namespaces`, `save`, `load`, and the merge of two commits. The folder `library/` gets its new form in this step. The names of the orders, such as `By` and `lt`, move to `Base.Order` ([decision 329](../../documentation/design/architecture-decisions.md#329-an-order-is-a-value-with-a-plain-name)). The other stores are made again, so nothing is migrated.
- [ ] **Step 6: the small number goes away** from the reader, the printer, the store and the answers. Uses of deleted things and of fields follow proposal 11. A call of a macro that defines nothing gets the form that step 1 finds.
  `x₁` is an ordinary name from here on.
- [ ] **Step 7: more views.** A definition can stand in many groups, `list` and `show` take each of them, and the save uses the default group. A view that is no file goes into git as a list of words.
- [ ] **Step 8: the proof and the documents.** The random comparisons write their programs with some namespaces, and stock Julia runs the same text with modules. The measures of section 7 run. The guide for agents, the command
  reference, the help and the glossary say how an agent works with namespaces and versions, with one example for each operation.

The converter of ProjecturEd can keep the modules after step 4. This is a step in the plan of the converter, and not of this plan. It removes the 286 names such as `peek_SqlModule`.

## 6. The work that this plan touches

- **The branch `store-identifier`** gives the small number of a thing a second part, the identifier of the store. Its land had the word of the owner, and it waits because of this plan. After step 6, no thing has a small
  number, so the branch is not needed in this form. [The plan of two stores](a-store-copies-the-versions-of-another-store.md) still needs the identifier of the store itself, for its records and for the results of tests.
- **[The team](a-team-has-a-common-program.md)** gets a simpler text: two persons who each make a function see two namespaces, or a conflict, and no numbers.
- **[New code in a program](a-program-runs-new-code-in-its-own-process.md)** reads its text in a namespace. Without one it is `Main`.
- **[The macros](the-macros-are-a-program-of-their-own.md)** have a program of their own. A name in a `quote` means a thing of the program that gets the code, and it is read in the namespace of the call.
- **The two servers.** The server in Julia serves only tests. It gets no versions: the owner decided on 2026-12-30 that only the server in Giulia has them ("A: yes to all", row A18). The comparisons of the two servers leave the fields of the versions out, and
  [VersionModel.jl](../../test/VersionModel.jl), a second description of the rules, checks the numbers with random edits, merges and collects. The server in Julia gets each other step as long as [the bootstrap](the-system-needs-no-julia.md) keeps it.

## 7. The measures

With a program of 10,000 functions in one namespace, against the record on `main`:

| | Measure | Limit |
|---|---|---|
| 1 | an edit of one function, with its tests | at most 2 % more instructions |
| 2 | `load` into an empty store | at most 2 % more instructions |
| 3 | a new word, a move to another namespace, and a move of a link: functions that compile | 0, but for a test that reads the name |
| 4 | the same edit in a program with 266 namespaces and 2,265 links | at most 5 % more than in one namespace |
| 5 | the size of the store after 1,000 edits | at most 5 % more |
| 6 | random programs whose text, read again, gives another function | 0 |
| 7 | random merges in which a word has two meanings and no conflict says so | 0 |
| 8 | own functions with one of the 1,100 words of the library that change a function of the library | 0 |

A loss over 2 % against the record needs the word of the owner, as in each other land.

## 8. The risks

- **An edit moves a link, and the agent does not expect it.** The answer names each link that moved, and `versions` shows it later. No used word changes its meaning by such a move, and no code changes.
- **A text needs its namespace.** An agent can forget the line. Then its functions stand in `Main`, and a word of the other namespace is an error with the long form in its text. No function changes by accident.
- **The change is wide.** The small number has about 130 uses in 26 files of the compiler and the two servers, and 43 files of the tests have such a text. Steps 3 to 5 work beside it, and only step 6 removes it.

## 9. What stays open

- Which word a message shows for a function whose namespace went away. Step 4 decides it.
- If a namespace can hide a function. The model says no, and nobody asked for it.
- If an own function can have the name of a function that the compiler knows, such as `length` (proposal 8).
