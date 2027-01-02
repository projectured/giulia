# The machine code

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [questions.md](questions.md), [architecture-decisions.md](../../design/architecture-decisions.md)

The compiler writes the code of each function as a text for LLVM. A server gives the text to LLVM and puts the result into the code file as a
*block*. This document says what the code of a function expects from the process that runs it, so that the same block runs in each process:
in a test, in a program that runs, in the server in the language and in an executable.

## The program table

Each function gets the address of the **program table** as a hidden first argument:

- The entry of slot `n` is the address of its function, at `table + 8n`.
- The mark of slot `n` is the byte at `table - n`. A function writes 1 there when it starts. What reads the abstract types above the type of a value, such as
  `value isa Shape`, writes 1 into the mark of the slot of this type.
- A call loads the address from the entry of the slot.

A block starts at a multiple of 64 bytes in the code file. The 8 bytes before it hold the size of its code and the size of the next part.
This part follows the code: the sizes of its frames, which an executable gets ([FrameSizes.gl](../../../server/FrameSizes.gl)). Then
[the table of its calls](#the-table-of-the-calls) follows. Other programs reach a function through a small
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
  block of their own. The 8 bytes before the block hold the number of the type of the array as a negative number, and the next 8 bytes how many elements have room. A value that the run
  process makes outside of the pages, such as a text of the command line or the argument of `giulia run-functions`, has the same bytes before it.
- **Descriptions.** The entry of the slot of a type is its description: the kind, the size of a value or of one element, the place of each pointer in it,
  the abstract types above it, how `===` compares two values of the type, the place and the size of each part of a value that is no pointer, and for the type of a function the list of its calls
  ([decision 108](../../design/architecture-decisions.md#108--with-two-values-of-open-types-compares-them-by-the-descriptions-of-their-types)). A struct that can not change lies inside another value, so it adds its places and its parts to those of the value. Its own description is that
  of its box. An abstract type has the kind 4. A union and `Any` have the kind 7, and the types of a union stand in the place of the abstract types. No value has one of these
  two kinds. `WeakRef` has the kind 6, because the search for free
  memory does not follow its pointer ([memory.md](../runtime/memory.md#weak-references)). Its description ends with the type number of `Nothing`, which the search writes for an empty reference. The compiler writes a description as a constant in a text for
  LLVM, so its block is made in the same way as the block of a C function. The search for free memory reads the descriptions up to the places. `isa` and a
  call with values of open types read the abstract types, and `===` with two values of open types reads the parts ([decision 90](../../design/architecture-decisions.md#90-the-slot-of-a-type-holds-the-description-of-the-type)).
  The part for Julia follows: the kind of the value, the type number of the type itself, the number with which `objectid` starts, and the
  fields of a struct or the type of the elements of an array, with the slots of their types. It holds no name, so the code is the same in each
  store. `Base.Condition` and `IOContext` can change only in this language, so they have 1 in the place of the number for `objectid`, and `ismutable` reads it. The print of a value, `ismutable`, `isbits` and `objectid` of a value of an open type read this part ([decision 114](../../design/architecture-decisions.md#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table)).
  A type of the program with type parameters, such as `Box{Int}` or `Box`, and a type of an array that leaves its elements open, such as `Vector{<:Item}`, also have the types in their braces:
  the type number of the name, and for each place in the braces a type number and whether it is a limit. `Box` has the limit of each of its type parameters there. The run process compares these
  types to say whether a value is of such a type ([runtime.md](../runtime/runtime.md#a-test-with-a-type-that-leaves-a-part-open)).
- **The place of a closure.** Each machine code of a method gives its closures a type of its own, and in Julia they are one type. When a method can have more than one code, the description of the type of its closure ends with a `ClosurePlace`: the text of the
  place, such as `Closure {1, make(Any)}`, and the types of the type parameters that the closure uses, or their places in the list that a closure of a general code holds. A mark in the description says that a type is one of these, or that it has one in its braces, as its
  elements or as a part. `===` of two values with two different type numbers looks at this mark. When both have it, the run process compares the places, the type parameters, and each pair of variables with its own types, because one code can hold an `Int` and the other
  one the address of a value of an open type. Two values with one type number can use two types too: in a general code, and when the type of a type parameter leaves out the type of a value (`compares_used_types`). The run process then compares the
  type parameters also for one number, and it ends the run when it can not know the answer. `objectid` starts from the hash of the place ([decision 314](../../design/architecture-decisions.md#314-two-closures-of-one-place-in-the-text-are-the-same)).
- **Boxes.** A value in a place of an open type is an address with the number of its type before it
  ([decision 100](../../design/architecture-decisions.md#100-a-value-of-an-open-type-is-an-address-and-a-number-gets-a-box)). A number, a `Bool`, an address for C, a type and a struct that can not change get a box there: a value of its own in
  a page, as a struct that can change. `nothing` is a constant outside the pages, and the search does not follow it. A value of `DataType` is the
  address of the description.
- **Tuples.** A tuple is the values of its parts, as a struct that can not change, so it has no memory of its own. In a place of an open type, it is the address of an open tuple, which has one form for
  all tuples ([decision 151](../../design/architecture-decisions.md#151-a-tuple-in-the-place-of-an-open-type-carries-the-types-of-its-parts)):

  ```
  type Tuple | count | the number of the type of each part, in 4 bytes | the value of each part, at the place that a struct of LLVM gives it
  ```

  A part that is a text, an array, a struct that can change or a tuple is an address. No part has an open type, because the form holds the type that the value has. The slot `type Tuple` has a
  description of its own kind, which says only this form, so a new list of types makes nothing that stays in the process. The code makes an open tuple when it knows the type of each part, and
  else `make_tuple` of the machine does. `isa` compares the count and then the types of the parts. `find_part` and `take_part` read a part whose place depends on a type that only the run knows.
- **Tuples of each length.** A value of `Tuple` or of `Tuple{Int,Vararg{String}}` is always the address of an open tuple
  ([decision 194](../../design/architecture-decisions.md#194-a-tuple-of-each-length-has-an-open-type-and-the-form-of-a-tuple-in-an-open-place)). The code reads the count for `length`, for a loop and for the check of an
  index, and `take_part` gives each part. `(steps..., step)` is one call of `collect_tuple`. The description of `Tuple{Int,Vararg{String}}` has a kind of its own, with the types of its first parts and then the type of the parts
  that repeat. `holds_value` reads it for `isa` and for the test of a place.
- **Tuples with names.** The code of a tuple with names is that of its parts. The names are only in its type. In a place of an open type, the first word is the number of the slot `type NamedTuple`, and the
  first part is a symbol with all names ([decision 164](../../design/architecture-decisions.md#164-a-tuple-with-names-has-the-type-of-julia)):

  ```
  type NamedTuple | 3 | Symbol, Int, String | :width,height | 3 | "a"
  ```

  So the search, `===`, `objectid` and `isa` read the names as they read a part. `(;)` has the count 0. A part of a written type such as `@NamedTuple{a::Any}` has the number of this open type, because
  `typeof` gives it, and its value is an address with the number of its own type before it. The slot is also the abstract type `NamedTuple`, so `isa NamedTuple` and a method with this type
  only read the number. In a field or in an array, a tuple with names has no word with its type: the description of its type has the names as a text, for the print and for `objectid`. It also says
  whether only the run knows the type of a part, because the print of `(a = item,)` shows no type, and the print of a value of `@NamedTuple{a}` does.
- **Calls with values of open types.** `width(item)` with `item::Item` calls the slot `select width(Item)`. Its code gives the run process the type
  at each place, and calls the entry `open width(M)` or `boxed width(M)` that the run process gives, with each argument as one pointer. The block
  `methods width(Item)` lists the methods that can fit, the types that each accepts, and which one accepts fewer types than which other one
  ([decision 106](../../design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)).
  The code of an executable and of the server compares the type of the value itself, and calls the method without the run process
  ([decision 161](../../design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)).
  `hasmethod(width, Tuple{typeof(item)})` gives the run process the type at each place in memory at the start of the function, and the block
  `has width(Item)`. This block has the form of `methods width(Item)`, with the place of each method in place of its entry ([decision 111](../../design/architecture-decisions.md#111-hasmethod-asks-the-selection-of-the-compiler-or-the-run-process-with-the-block-has-ft)).
- **Questions about a function value.** `applicable(f, value)` is the call `%applicable(Any[f, value])`, and `hasmethod(f, Tuple{T}, names)` is `%has_method(Any[f, names, T])`. The array has the function first. The run process
  answers from the block of this function: `asks typeof(width)` for a function, a closure and a struct with a call, and `asks type Label` for the constructors of a type. The description of a function and the block `calls Label` have
  the number of this block. For each count of values, the block names a slot `has width(Any)` and says which values the language takes without a method of the program. A code that does not know its function names the slot
  `calls of questions`, and only then a run process or an executable gets the blocks of all functions
  ([decision 361](../../design/architecture-decisions.md#361-a-question-about-the-methods-of-a-function-takes-each-function-that-is-a-value)).
- **`which(width, Tuple{T})`** is `Base.which(%signature(Any[T]), nothing)`, a method of the library that makes the `Method`. The run process selects the method with the block `signature width(Any)`, which has the slot `has width(Any)`
  and for each method the type of its signature.
- **Operations with open types.** `a + b` with `a::Any` and `b::Int` calls the slot `select +(Any, Int)`. Its code goes through these ways in order:
  1. Two values of the type `Int` have their instructions in the slot.
  2. The run process computes the operation with `compute_operation` or `test_operation`, when no value has a type of the program. It gives a value of an open type, or a `Bool`.
  3. The table of selections gives the entry of the own method that wins. When no method wins, it gives a null address, because a bit in the number of the methods of the block
     `methods +(Any, Int)` says that the language has the operation too.
  4. The run process gets the values again with the mark that no method takes them. It computes the operation, or it ends the run with the exception of Julia.
  5. For a comparison of two arrays, two tuples or two values without an own method, the slot calls a tree of the language, such as `language ==(Any, Any)`. This tree reads the parts with
     the slots `select length(::Any)` and `select getindex(::Any, Int)`. No method of the program for one of its types takes a written `Any`, and Julia calls none here either.

  A slot has only the ways that its types can reach. An operation with a written exponent has the slot `select ^(Any, ::Int)`, because Julia computes `x ^ 2` in another way than `x ^ n`
  ([decision 172](../../design/architecture-decisions.md#172-the-run-process-computes-an-operation-with-open-types)).
- **A place that changes a number.** A value of an open type that goes to a field, an element, a variable or a result of the type `Float64` gets a test of its type. A value of another type
  goes to `convert_value` of the run process, which gives the changed value or the exception of `convert` in Julia.
- **A place that calls a method of `convert`.** When the compiler knows the type of the place and a method can take the value, the check puts the call `%placed(Radius, 2)` around the value
  ([PlacedValue.gl](../../../compiler/PlacedValue.gl)). It calls the slot `language %placed(Type{Radius}, Int)`, whose tree tests the type and calls `convert`. The code writes the value first and the call at the place, because Julia
  computes all values of an array before it changes the first one.
- **A place whose type only the run knows,** such as the field of `object.name = x` for an open `object`. The run process writes nothing for a value that needs a method. It names the type and the value, and the code calls the slot `language %placed(Type, Any)` and asks the run process again with the result. This is a loop, because
  a struct can name a type for each of its fields. The run process calls no code itself: the walk of the calls that wait goes only from code to code.
- **`invoke`.** `invoke(width, Tuple{Item}, label)` calls the slot `width(Item)`, as a direct call. The code computes all values, and then it tests each value of an
  open type that can have another type than the written one. `invoke(width, Tuple{typeof(item), Any}, item, 1)` calls `select width(Item, ::Any)`. The code of this
  slot gives the run process the type of the first value and the type `Any` ([decision 145](../../design/architecture-decisions.md#145-invoke-calls-the-method-that-the-written-types-select)).
- **Closures and functions as values.** The type of a closure is `Closure {1, f(Int)}`: its number in the text of its method, and the slot of the method. The space
  before the brace says that only the compiler makes this type, so no struct of a program has the same text. An answer shows the type as `closure 1 of f(Int)`. It is a struct that can not change, whose fields are the variables that the closure uses. The code of the closure has the slot
  `Closure {1, f(Int)}(Any)`, and its first argument is the value of the closure. A call of a closure that the compiler knows calls this slot, or holds a copy of its
  code. A closure whose arguments have default values has one more slot for each shorter call, such as `Closure {1, f(Int)}()`. Its code gives each argument that the call leaves out its
  default value, and then it has the same statements. A closure with keywords also has one slot for each set of keywords that a known call gives, such as `Closure {1, f(Int)}(Any; size::Int)`, and `Closure {1, f(Int)}(Any; ...::NamedTuple)` for keywords
  whose names only the run knows. The type of the function `width` as a value is `Typeof {width}`, a struct without fields, and a call of such a value is a call of `width` by name.
- **A variable that a closure and its method share** lies in a box, a value of the type `Shared {Int}` with one field, `value`. The method makes the box at the
  start of the block that the variable belongs to, and each closure holds the address of the box. Each use of the variable reads or writes the box.
  When a closure can read the variable before its first value, the type of the box is `Shared late {Int}`, and its second field, `has_value`, says whether the variable has a value. Each assignment sets this field, and only the reads that the reader marked
  (`is_late_read`) test it ([decision 365](../../design/architecture-decisions.md#365-a-closure-can-stand-before-the-first-value-of-its-variable)).
- **A variable that a path can read before it has a value** has a flag beside its value, `%set3` for the variable `%v3`. The flag is false at the start of the block that the variable belongs to, and each assignment sets it. A marked read and `@isdefined` test it. LLVM keeps
  the flag in a register, and a test whose answer it knows goes away ([decision 371](../../design/architecture-decisions.md#371-a-read-of-a-variable-without-a-value-is-an-undefvarerror-of-the-run)).
- **The call of a value whose type only the run knows.** The code reads the number of the type of the value, and its description. The description has a list of
  calls at its end: for each number of arguments that a call can give, this number and the slot of an entry. A type that is no function has no list.
  The entry gets the called value and each argument as a pointer to a value of an open type. It gives the result in the same form, and the address 0 when the function gives no value. A method with
  the result type `Any` gives the address 0 too, when it passes on such a call in a `return`. So the code compares the address with 0 at each use of the value of a call with this result type, and stops the run there.
  The entry of a closure is `called Closure {1, f(Int)}(Any)`, which tests the types that the closure writes, and calls its code. The entry of a function is
  `called width(Any)`. With one method for this number of arguments it tests the types and calls the method, and else it selects as `select width(Any)` does. The entry
  `called length(Any)` of a function of the language calls `select length(Any)`. A function with `...` has the entry `called f(Vararg{Any})` for each other number of arguments. It gets the address of the values and
  their count, makes a tuple of them and calls `spread f(Tuple)` ([decision 233](../../design/architecture-decisions.md#233-a-call-with-a-list-is-the-call-with-its-values)).
  A function without `...` that has a method for more than 12 values has this entry too, only for the calls with a list that is longer than the branches of the call
  ([decision 335](../../design/architecture-decisions.md#335-a-type-that-only-the-run-knows-is-a-function)). A function
  or a closure with keywords has one entry for all calls with keywords, `called f(Vararg{Any}; ...::NamedTuple)`. It also gets the tuple with the names and the values of the keywords
  ([decision 287](../../design/architecture-decisions.md#287-the-call-of-a-value-with-keywords-gives-them-as-one-tuple-with-names)). A new
  closure adds a description, and no list of all closures changes. A struct with a method of its call has such a list too, and its entry is `called ::(AtLeast, Any)` ([decision 142](../../design/architecture-decisions.md#142-the-call-of-a-value-finds-its-code-in-the-description-of-the-type-of-the-value)).
- **A type as a function.** The constructors of the type `Label` stand in a block of their own, `calls Label`, with the form of the list of the calls in a description. Its entry `called Label(Any)` calls the made method `language Label(Any)`, whose text is
  `return Label(value)`, so the choice of the constructor and each exception are those of the call by the name. The first word of the description of `Label` has the number of this block. The code of `type(value)` looks only at the list in the description of the
  called value, which a type does not have. The run process then finds the block, and the program goes on with its entry.
  When each constructor for a count of values needs a keyword, as in `Label(; text)`, the checker refuses the call by the name without this keyword. Then `called Label()` calls `select Label()`, which throws the exception of stock Julia, an `UndefKeywordError`.
  A type in braces such as `Box{Int}` has a block of its own, and so has an abstract type such as `Cover{Int}`. The types with the name `Box` that only the run makes share the block `calls Box{#T {Any}}`, which `forms Box` names. Its entries give the type to the selection.
  One entry of this block takes each call with keywords, also that of `Box{T}(value; size = 1)` in a general code. The count of the values says which selection gets them, and the keywords go to it as one tuple with names.
  All array types with a type in braces, such as `Vector{Int}`, share the block `calls Vector{#T {Any}}` in the same way. Most programs have a description for each of many array types, and with a block for each one, the count of the codes is
  the count of the types times the count of the lists that a call can get.
  The description alone brings no block into a program. A code with `Label` as a value names the block, and the block comes in when a code of the program calls a value that can be a type: this code names the slot `calls of types`. A code that takes the type of a
  value which only the run knows, such as `typeof(value)`, names the slot `calls of each type`, and then each type that a value can have has its block.
  So does each other code that gets a type from the run process, such as `fieldtype(kind, :small)`, `promote_type(kind, other)` and `uniontypes(kind)` with types in variables (`note_each_type!`). A function of the language that only shows or
  compares types, such as `print`, names no such slot (`shows_types`).
- **A type whose parts only the run knows.** The check makes the call `%braces(kind, Any[V])` of `kind{V}`. The run process finds the type `Box{Int}` for the type `Box` and the values, or it makes the type with the block `forms Box`. The last word of the block
  `calls Box` is the number of the slot `forms Box`, which comes into a program only when a code names the slot `calls of types in braces`.
- **A struct that is a function.** `function (limit::AtLeast)(value::Int)` is a method of the function `::` of the language, in the slot `::(AtLeast, Int)`, and the struct is its first argument. An answer shows the slot
  as `(::AtLeast)(Int)`. The call `limit(5)` calls this slot, or holds a copy of its code, and the call of a `shape::Shape` calls `select ::(Shape, Int)`
  ([decision 168](../../design/architecture-decisions.md#168-the-call-of-a-struct-is-a-call-of-a-function-of-the-language-with-the-struct-as-its-first-value)).
- **The default constructor.** The slot `new Row(String, Int)` has the code of `function Row(text::String, count::Int) return new(text, count) end`,
  which the compiler makes from the fields of `Row`. When the compiler selects it for a call, the code of the caller makes the value in place
  ([decision 109](../../design/architecture-decisions.md#109-a-method-of-a-type-is-a-method-of-its-struct-and-the-default-constructor-is-one-of-them)).
- **The methods of default values.** `function f(a::Int, b::Int = 2)` has the slot `f(Int, Int)`, and the made slot `default f(Int)` has the
  code of `function f(a::Int) b = 2; return f(a, b) end`, which the compiler makes from the definition. The call in it selects its method as
  each other call does, so the method with the fewest types wins, as in Julia. No caller holds a copy of it, so a new default value changes
  only this code.
  With keywords, the slot also has the types of the values that the call gives, as in `default f(Int; size::Int)`. A closure has the type `Function` there, and a value that holds a closure
  has the type `Any`, because the layout of a closure is a part of the check of its method, which waits for the result type of this slot.
- **The methods of the language.** `a + b` of two numbers is one or more instructions in the code of the caller, with the change of each number into the type of the result before them
  ([decision 165](../../design/architecture-decisions.md#165-the-compiler-changes-a-number-where-julia-does-and-a-comparison-compares-exact-values)). `a != b` of two structs has the made slot
  `language !=(Color, Color)`, whose tree is `return !(a == b)`. So have the other fallbacks of Julia, `==` of two arrays or of two tuples, `isless` of two numbers, `isequal` and `hash`, and `iterate` of an array, a text or a tuple
  ([LanguageMethod.gl](../../../compiler/LanguageMethod.gl),
  [decision 143](../../design/architecture-decisions.md#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs)).
  A caller can hold a copy of such a code, as of each small function.
- **The keywords.** A call with keywords goes to a slot such as `draw(String; size::Int)`, with the type of each value and the keywords in the
  order of the call. The definition `function draw(text::String; color::Int = 0, size::Int)` stays in the slot `draw(String)`, whose code is
  the small code for a call without keywords. The body has the slot `draw(String; color::Int, size::Int)`, with all keywords in the order
  of the definition, and the code takes them after the other arguments. Each other slot of the method with some keywords has a small
  code, such as `function draw(text::String, size::Int) color = 0; return draw(text; color = color, size = size) end`, which the compiler
  makes from the definition. When a value has another type than its keyword and always fits it, the caller selects the slot with the declared type,
  and its code makes a box as for each other call. No caller holds a copy of a small code or of a body, so a new default value or a new
  keyword changes only these codes ([decision 57](../../design/architecture-decisions.md#57-a-small-code-fills-in-the-keywords-that-a-caller-does-not-give)).
- **The small code does what the call of Julia does.** It goes over the keywords in the order of the definition. A keyword without a value gets its default
  value or throws an `UndefKeywordError`. A value of an open type stays in a slot such as `draw(String; size::Any)`, whose small code tests it and
  throws a `TypeError`. A keyword that the method does not have throws a `MethodError` after them, with the names of the call in the block
  `methods refused draw(String; size::Int)`, which has no methods. The last statement calls the slot of the body by
  its name, so it selects nothing.
- **A call with keywords that selects its method when the program runs** goes to `select area(Shape; scale::Int)`. The run process gets only the types
  of the values before the `;`. Its block `methods area(Shape; scale::Int)` has the small code of each method that can fit, for exactly these
  keywords ([decision 144](../../design/architecture-decisions.md#144-a-call-with-keywords-selects-its-method-when-the-program-runs)).
- **C functions.** A C function has a slot, such as `ccall((:strlen, LIBC))`. Its block gives the address of the function.
  The text of this block has the version of the library, so a new library gives it another key. In the text of a function, the line `; C gets or gives a float` stands before each
  call that gives C a float or takes one from it. The server reads it for the key of a test result
  ([decision 141](../../design/architecture-decisions.md#141-the-result-of-a-test-holds-on-each-kind-of-processor-but-not-when-c-gets-or-gives-a-float)).
- **A test that declares `outside_effect`.** Its text has the line `; a test with the clocks of the system`, because its machine code can be equal to that of the test without the declaration. So a result
  that the store keeps for one of them does not hold for the other one ([decision 180](../../design/architecture-decisions.md#180-a-test-has-a-clock-of-its-own)).
- **Fixed values.** A `ccall` that gives C the address of a text, of the elements of an array or of a `Ref` sets the bit of C in the value, so the value does not
  move any more, as in Julia ([decision 96](../../design/architecture-decisions.md#96-a-value-whose-address-c-saw-does-not-move)). A constant text lies in the block of the code, so it gets no bit, and it never
  moves. When C gets an address in another way, for example in a struct, the program calls `fix_address!(x)` before. `free_address!(x)` ends a fix or
  the bit, so the value can move again. Both are functions of the language. The machine keeps a list of the fixed values with a count for each, so two
  fixes need two frees, and `free_address!` of a value without a fix and without the bit ends the run. A search keeps each fixed value alive and at its
  place, and each value with the bit at its place. In stock Julia, both functions only keep the value alive
  ([decision 93](../../design/architecture-decisions.md#93-fix_address-and-free_address-are-functions-that-the-compiler-knows)).
- **`GC.@preserve items value`.** The code writes the value of each variable into a place of its own in the frame of the function, where a search finds it, and empties the place behind the last part. So it costs two writes, and no call of
  the machine. An empty piece of assembler gets the address of the place. So LLVM removes no write, and the call at the end of a function does not take the place of the frame
  ([decision 382](../../design/architecture-decisions.md#382-a-program-can-take-the-address-of-its-own-array-with-pointer-and-gcpreserve)).

Texts and other constants lie in the block, after the code.

## The exact codes and the general code of a method

A method with type parameters has more than one code. The slot of each code is that of the method with a list behind it:

- **An exact code** holds for one list of types: `describe(Vector) where {Int}` for `describe([1, 2])`. The compiler checks and writes it as a method without type parameters.
- **The code of an own `getproperty` for one name** is such a code too: `getproperty(Document, Symbol) where {.~k3f9a2m7qd of JsonObject}` for `object.entries`. The last entry has the number of the field and the struct. A name that the struct does
  not have stands there itself. The name is a constant in this code, so the call passes no value for it. A caller also copies the small functions that such a code calls.
  The own check of a method `f(box::Box{T}) where {T}` asks such a slot for the type of `box.size` when `T` is not known: `.size of Box{#T {Any}}`. This slot gets the check with unknown types, and it has no machine code
  (`has_unknown_struct`).
- **The general code** has the slot `describe(Vector) where {*}`, with one `*` for each type parameter. A call that selects its method when the program runs reaches this code, for each list of types. Each place of the method has its
  open type there: `Vector` for `Vector{T}`, `Vector{<:Item}` for `Vector{T}` with `T<:Item`, and the limit of `T` for `T`. So each of these values is one pointer, and the operations with it are those of
  each value of an open type.

**A call whose braces give each type parameter runs the exact code too,** also when only the run knows the types of its values. So `Wide{String}(items)` with `items::AbstractVector` and the constructor `Wide{T}(items) where {T}`
gives a `Wide{String}`, as in Julia. The selection still compares the values of the call with the types of the methods (`find_named_code`).

**A call whose types only the run knows can also take an exact code,** when a [line `precompile`](language.md#the-line-precompile) names the types. The block of the methods of the call then has these
exact codes behind its rows: the place of the method, the entry of the code, and the type of each type parameter. When the selection finds the method, it compares the types that it found with those
of the block, and keeps the entry of the exact code in the row for the types of the call. So a later call with these types finds the exact code with one look into the table, as it finds the general code.

- **The types are those that the selection sees.** A tuple in a place of an open type has only the type `Tuple` there, or `NamedTuple`. So the lines `precompile(show_all, (Tuple{Int,Int},))` and
  `precompile(show_all, (Tuple{String},))` give one code for `show_all(value::T) where {T}`, with `T` as `Tuple`.
- **A result in a box.** All entries of a block have one form. When an exact code gives a more exact type than the general code, such as `Int` in place of `Any`, all entries of the block give their results in boxes.
- **No code** comes from a line whose type parameter is the value in the braces of a `Val`, and from a line whose exact code has an error for the types that the selection sees.

The body of a general code can use a type parameter as a type. The code holds the form of the type, and the run process gives the number of the type for the types that the selection found
([MadeType.gl](../../../compiler/MadeType.gl), [the types that only the run makes](../runtime/runtime.md#the-types-that-only-the-run-makes)):

| In the body | What the run process does |
| --- | --- |
| `T[]`, `T[a, b]`, `Vector{T}(undef, count)` | makes the array, and changes each value to the type of an element |
| `Box{T}(value)`, `new{T}(value)`, `new(value)` | makes the struct, and changes each value to the type of its field; `new` can leave the last fields of a struct that can change [without a value](language.md#a-field-without-a-value) |
| `Base._new_struct(value, fields)`, only in the library | makes a struct of the type of a value, with the same function of the run process. It gets the elements of the array `fields` as the values, and the last element is `nothing` for the fields without a value |
| `Base._empty_items!(items, first, last, count)`, only in the library | takes the values out of the elements `first` to `last`, and the array has `count` elements then. The code for an exact type makes the same call, because the run process knows the type of each array |
| `value isa Box{T}`, `value::T` | tests the type of the value; the variable has the open type of `Box{T}` after the test |
| `T === Int`, `type = T`, `return T`, `is_int(T)` | gives the address of the description of the type |
| `@isdefined(T)` | nothing: the code compares the word of `T` in the list of the selection with 0, which stands for a type parameter that the call leaves without a type |
| `nameof(T)`, `T <: Item`, `subtypes(T)`, `uniontypes(T)` | gives the address too, and then answers the [question about the type](#a-question-about-a-type) |
| `Box(value)` with a value of an open type | selects the default constructor, whose general code makes the struct |
| `Held{T}(value)` with an own method of the type in braces | selects the method, with the type `Held{T}` beside those of the values. The last one of these methods is `new Held{#1}(Any)`, the default constructor for each type in the braces. Its general code runs `return new{T}(value)` |
| `hasmethod(f, Tuple{T})` | asks whether a method fits the type |
| `applicable(f, value)`, `which(f, Tuple{T})` | asks the run process, with the type at the place of `T` |
| a written type of the result, as in `f(value::T)::T` | changes the value of each `return` |

For the checker, each such value has its open type: a `T[]` with `T<:Item` is a `Vector{<:Item}`.

The general code reads the list of its types from a word of the machine in its first instructions, because the next selection writes this word again.

A type parameter can stand for a tuple in the place of an open type. The selection knows only that the value is a tuple, and not its exact type. So it sets the lowest bit of the address of the list. The code tests this bit in the function
`y$0_types`, which LLVM copies into the start of the code. With the bit, this function gives the values of the call to the run process, and gets
[the list with the exact types](../runtime/runtime.md#the-exact-type-of-a-tuple). So the rest of the code uses the list as in each other call. A general code that uses no type parameter as a type has no such test, and nobody computes the type
of the tuple ([decision 283](../../design/architecture-decisions.md#283-the-run-process-gives-the-exact-type-of-a-tuple-when-the-code-asks-for-it)).

Two other codes get the list too:

- **The body of a method with keywords.** The code that computes the default values and tests the keywords writes the list into the word again, directly before it calls the body.
- **A closure that names a type parameter in its body.** Its value has one more field behind its variables, with the address of the list, because the closure can run after the method.

A general code runs its conditions, its measures and its declarations as an exact code does. The rule that a condition only reads and ends has a check in each exact code. A general code has no error at a
step whose method only the run finds, such as `length(values) > 0` with `values::Vector`, and nothing is known about what this step changes. A step that breaks the rule for each type is an error there too. A
`maintains(Box, …)` has a general code of its own, `maintains(Box) where {*}`. A general code calls it for each value that it makes or changes, and for `Pile{T}(items)` it asks the type of the
new value when the program has a `maintains(Pile{Int}, …)`.

A general code stops where it needs what it does not have yet: at each other place that names a type parameter, such as `string(T)`, at a closure that names one in its arguments or in its result, at
`invoke`, at a `new` that leaves a field of a struct that can not change without a value, and at a form that needs a value of an exact type. The run ends there with "not in the language yet" ([Stop.gl](../../../compiler/Stop.gl)). A program can hold such a code without an error, and a run that does not come to the place gives its
result.

## The machine

The machine of a process holds 194 entries. The first two are the room, the 25th is the number of the checks, the 28th and the 29th are the
declarations that are active in the run ([The declaration that is active](#the-declaration-that-is-active)), the 31st is the handler of the last
`try` that waits, and the 33rd is the exception of the last throw ([Exceptions](#exceptions)). The next 64 are the records of the newest
measures ([The measure of a method](#the-measure-of-a-method)), the 99th is the record of the newest declaration of exceptions
([The exceptions that leave a method](#the-exceptions-that-leave-a-method)), the 103rd is the list of the calls that waited at the last throw,
the 106th is the list of the scoped values ([Scoped values](#scoped-values)), the 122nd is the line of the tasks,
the 123rd is the number of the blocks that delay a stop ([Exceptions](#exceptions)), and the 192nd is the list of the values of the constants
([Computed constants](#computed-constants)). The others are functions of
[Machine.c](../../../runtime/Machine.c) and [Task.c](../../../runtime/Task.c) that the code calls through the machine:

| Entry | What it does |
| --- | --- |
| `stop` | ends the run with a reason; it never returns |
| `allocate` | gives memory when the room is too small, or ends the run |
| `grow`, `copy` | gives an array room for more elements; gives a new array with the same elements |
| `move_bytes` | for `popfirst!` of an array whose elements have a size that is no multiple of 8 bytes: each element goes to the place of the one before it. It is `memmove` of the C library |
| `make_text` | gives a text with the bytes of an array |
| `join_parts` | gives one text with the texts of some values ([A text from values](#a-text-from-values)) |
| `print_parts` | gives the text of some values to the output of the process ([A text from values](#a-text-from-values)) |
| `append_text` | adds the bytes of a text to an array of bytes, for `write` into an `IOBuffer` ([A text from values](#a-text-from-values)) |
| `parse_number` | writes the number in a text to the frame of the caller. Without such a number it throws the exception of `parse`, or says so to a `tryparse` ([A number from a text](#a-number-from-a-text)) |
| `make_undefined_array` | gives an array with a count of elements without a value ([below](#elements-without-a-value)) |
| `compare` | says whether two rows of bytes are equal |
| `find_c_function` | gives the address of a C function, or ends the run |
| `start_call`, `end_call`, `note_write` | only in the code for a traced run ([fault-report.md](../runtime/fault-report.md)) |
| `fix_address`, `free_address`, `search` | for `fix_address!`, `free_address!` and `GC.gc()` |
| `note_c_address` | for a `ccall` with the address of a text or of the elements of an array |
| `compute_object_number` | for `objectid` of a value that can change |
| `select_method`, `is_same_value`, `has_method` | for a call with values of open types, for `===` of two values or of two fields of open types, and for `hasmethod` with `typeof` of such a value |
| `select_by_parts`, `has_method_by_parts` | the same as `select_method` and `has_method` for a call where [the types in a tuple](../runtime/runtime.md#the-table-of-selections) can select the method. The addresses of the values stand behind the types |
| `refuse_call` | gives the function that throws the `MethodError` of a call and gets its values: for the call of a value that is no function, for a keyword that a method does not have, and for a call that no method takes. The code gives the slot of the name of the function, and the text of `showerror` gets the types from the values |
| `find_field`, `read_field`, `write_field` | for a field of a value of an open type ([A field that the run finds](#a-field-that-the-run-finds)) |
| `take_called_field`, `write_called_field`, `ask_fields`, `list_field_names` | for `getfield` and `getproperty`, for `setfield!` and `setproperty!`, for `hasfield`, `isdefined`, `hasproperty`, `fieldtype` and `fieldcount`, and for `fieldnames` and `propertynames` ([A name that is a value](#a-name-that-is-a-value)) |
| `take_property` | for `item.size` and `item.size = value` when only the run knows the own method of the struct ([the properties that a run finds](../runtime/runtime.md#the-properties-that-a-run-finds)) |
| `take_field_at` | for `getfield` and `isdefined` with a number, and for the name of the field in a `setfield!` with a number ([A name that is a value](#a-name-that-is-a-value)) |
| `ask_type`, `list_types` | for a question about a type that only the run knows and for each `nameof`; for `subtypes`, `uniontypes` and `list_argument_types` ([A question about a type](#a-question-about-a-type)) |
| `compute_float_power`, `compute_single_power`, `compute_whole_power` | for `^` of a `Float64`, of a `Float32` and of a whole number, but for the exponents 0, 1, 2, 3, -1 and -2 written as numbers |
| `compute_float_rest` | for `rem` of two floats, also when one of them was a whole number |
| `find_symbol` | gives the symbol of a text: the address of its record in the table of symbols of the process ([Symbols](#symbols)) |
| `arrive_at_check` | after a check that took the number of the checks below 0 |
| `compute_open_object_id` | for `objectid` of a value of an open type, and of a type |
| `compute_open_hash` | for `hash` of a value of an open type that is no array and no tuple. For these two it gives the seed with the count and the names, and the tree `language hash(Any, UInt64)` adds the elements |
| `compute_content` | gives a number of the content of an argument, for a method that declares what it changes ([The content of an argument](#the-content-of-an-argument)) |
| `make_tuple`, `find_part`, `take_part` | make an open tuple from values of open types; give the place of a part in it; give a part as a value of an open type |
| `collect_names` | makes a tuple with names from values with a symbol for each one and from the parts of other tuples with names, as in `(; width = 3, options...)`. A name keeps its first place, and the last value with it wins |
| `name_values` | makes the tuple of `NamedTuple{names}(values)`: it checks the names, joins them into one symbol, and gives this symbol and the elements of the list to the code of `collect_tuple` |
| `collect_tuple`, `collect_list` | make an open tuple and an array from values and from the elements of lists, as in `(steps..., step)` and `Cell[cell, row...]`. A list is a tuple, an array, a text, a character or a number, and a tuple can leave out its first parts. `collect_list` changes each element into the type of the array, or finds this type from the elements |
| `holds_value` | says whether a value of an open type is one of a type such as `Tuple{Int,Vararg{String}}` |
| `count_memory` | gives the bytes that the run took for its values until now, for a method that declares `!makes` or `makes` ([The memory that a method takes](#the-memory-that-a-method-takes)) |
| `touch_value` | puts a value into the list of the values whose conditions wait for a check, and gives the number of its entry ([The condition of a struct](#the-condition-of-a-struct)) |
| `is_given` | says whether the arguments of a call are or hold a value of this list |
| `throw` | continues the run at the handler of the last `try` that waits, or ends the run; it never returns |
| `rethrow`, `make_backtrace` | throws an exception again with the calls that waited at its first throw; gives the value of `catch_backtrace()` |
| `set_scoped_value`, `leave_scoped_values` | gives a scoped value a new value at the start of a `with`; takes the last changes back at its end |
| `start_constant`, `keep_constant` | starts the computation of a constant; puts its value into read-only memory and into the list of the values |
| `take_named_part` | gives the part of an open tuple with a name as a value of an open type, or ends the run: for `options.width` with `options::NamedTuple`, and for `getfield` with a name that is a value |
| `copy_c_text` | for `unsafe_string`: gives a text with the bytes at an address of C, or ends the run for the null address |
| `make_task`, `get_current_task` | makes a task for a function; gives the task that runs |
| `schedule_task`, `yield_task` | puts a task at the end of the line; does it with the task that runs |
| `wait_for_task`, `wait_for_notice`, `notify_tasks` | returns when a task ended; gives the value of the `notify` that ends the wait for a condition; wakes the tasks that wait for a condition |
| `sleep_task`, `read_time`, `read_clock` | for `sleep(seconds)` and `Base._wait2(seconds, waiter)`, `time()` and `time_ns()` |
| `add_waiter`, `monitor_task` | for `Base._wait2(task, waiter)`, also with `nothing` in the place of the task, and `errormonitor(task)` |
| `draw_number`, `fill_array`, `seed_numbers` | gives a random number of a range, from which the code makes the float of `rand()`; writes random elements into a new array; for `Random.seed!(number)` |
| `call_system` | calls a function of Linux for files, and gives its number or that of its error below 0 |

The head of [LlvmHelper.gl](../../../compiler/LlvmHelper.gl) has the list with the arguments. The reasons of the end of a run have the same
numbers in `LlvmHelper.gl` and in `Machine.c`.

A function with a large frame touches each page of the frame. So a full stack always reaches the page without access at its end, and the signal handler
throws a `StackOverflowError` ([runtime.md](../runtime/runtime.md#a-full-stack)). No function keeps a frame pointer, because it costs up to 14 % more instructions in
a program with many small calls. [The table of the calls](#the-table-of-the-calls) says where the frame of a function ends. The code calls no function of the C library by itself, because it can hold no address.

## A field that the run finds

The code of `item.size` for a value of an open type gives the machine the number of the slot `field size` and the value
([decision 53](../../design/architecture-decisions.md#53-an-open-use-of-a-field-keeps-its-name)). The block of this slot is one empty number: only the number of the slot has a
meaning. The run process keeps the name of the field for it ([runtime.md](../runtime/runtime.md#the-fields-that-a-run-finds)).

| Entry | When the code calls it |
| --- | --- |
| `find_field` | All fields with this name have one exact type. The entry gives the address of the field in the value, and the code reads it as for a known struct. |
| `read_field` | The fields have more than one type. The entry gives a value of an open type, and makes a box for a number or a struct that lies inside the value, and an open tuple for a tuple. |
| `write_field` | For `item.size = value`. The code gives the new value as one of an open type, and the machine compares its type with the type of the field. For a tuple, it compares the types of the parts, and puts each part into its place. |

For a use that holds the number of a field, with an object of `Union{Nothing,Label}`, the code tests the type of the value itself. It calls `find_field` only for a value of
another type, with the slot `field ~k3f9a2m7qd`, and the machine then throws the `FieldError`.

### A field with a fixed place

A struct that can change and that has type parameters is one struct for each list of types: `Cell{Int8}` and `Cell{Any}` have a `value::T` of another size. A code for `cell::Cell` does not know which one it gets. So the fields
whose size does not depend on a type parameter stand first in memory, in the order of the text, and the others stand behind them ([decision 259](../../design/architecture-decisions.md#259-the-fields-with-a-fixed-size-stand-first-in-a-struct-that-can-change)):

```julia
mutable struct Cell{T}
    value::T                          # last in memory
    size::Int8                        # at byte 0
    values::Vector{T}                 # at byte 8: an array is an address for each `T`
    pair::Tuple{T,Int}                # behind `value`
end
```

- **The size is fixed** when the type of the field names no type parameter, and when each value of the type is an address: an array, a struct that can change, and an open type such as `AbstractVector{T}` or
  `Union{Nothing,Cell{T}}`. `Union{Nothing,T}` can be `Nothing`, so its size is not fixed. The rule takes a tuple and a struct that can not change as not fixed when they name a type parameter.
- **The code of `cell.size` for `cell::Cell`** is one read at a constant place, with the check for an empty field when a `new` leaves the field empty. It calls no entry. An assignment with a type that names no type parameter is
  one write. The run process does the assignment to `cell.values`, because only the run knows which arrays fit.
- **The code of a traced run** reads and writes at the same place, and tells the run process about the write. So `explain` needs the name of a field only where the normal code needs it.
- **A field of an object with an abstract type** such as `AbstractCell` has no fixed place, also when each struct below the type has the field.
- **The layout holds `last_fields`,** the numbers of the fields behind the others. `Cell{Int8}` takes the list from `Cell`. The block `forms Cell` has the order for the run process, so only the compiler has the rule.
- **The order of the text stays everywhere else:** in `fieldnames`, in `getfield(cell, 1)`, in the print, and in the description of the type, which has a place beside each field.
- **A struct that can not change has the order of the text.** C can get the address of such a struct, and its fields must lie as in Julia.
- **An update of an instance compares the places too.** After an edit from `value::T` to `value::Int`, a `Cell{Int}` has the same names and types of the fields, and another place for each of them. So no old value of it can stay.

### A name that is a value

The functions of [FieldName.gl](../../../compiler/FieldName.gl) find a field by a name. With a known struct and a symbol in the text, the code needs no entry: `getfield(label, :size)` is the read of a field, and `hasfield(Label, :size)` is a
constant. Else the code calls an entry with the number of a slot and with the symbol:

| Entry | What it gives |
| --- | --- |
| `take_called_field` | the address of the field when all fields that the run can find have one exact type, and else the field as a value of an open type |
| `write_called_field` | nothing after a write, or the type of the field when the new value does not fit. The code then throws the `TypeError`. |
| `ask_fields` | the answer to the question that a number names: whether a type or a value has the field, the description of the type of the field, or the count of the fields |
| `list_field_names` | the open tuple with a symbol for each field, or for a tuple the one with the number of each part |
| `take_field_at` | the field with a number, as `take_called_field` gives one with a name. For `isdefined`, it is null when the value has no such field, or a field without a value. |

A symbol in the text without a known struct has the slot `field size`, as `item.size` has it, and the entry gets no symbol. A name that is a value has the slot `field ()`, which names no field. It says that the run needs the names of the fields.
A number in the text beside its struct needs no entry either: [FieldNumber.gl](../../../compiler/FieldNumber.gl) gives it the symbol of the field at this place, so `getfield(label, 1)` has the code of `label.size`. `isdefined(label, i)`
compares `i` with the count of the fields when each field of the struct has a value. Another number has the slot `field ()` too. The text of the names has the order of the fields, so the row of all names in the record of a test is right for it.
A `for` over `fieldnames(typeof(value))` is a loop over an open tuple, and a name in it has the type `Union{Int,Symbol}`. In `getfield(value, name)`, `isdefined(value, name)` and `setfield!(value, name, other)` with a name of an open type, the code
tests whether the name is a symbol or an `Int`, and calls the entry for a name or the entry `take_field_at`. `hasfield(T, name)` and `fieldtype(T, name)` with such a name call the methods of the language in
[LanguageText.gl](../../../compiler/LanguageText.gl). `getproperty` and `setproperty!` give the name to `take_property`, which selects the method.

### A question about a type

[TypeQuestion.gl](../../../compiler/TypeQuestion.gl) has the check and the code of the [questions about a type](language.md#the-questions-about-a-type), and [TypeQuestion.h](../../../runtime/TypeQuestion.h) has the
part of the run process. The answer about a type that the compiler knows is a constant, but no code holds a name. So a new name of a type compiles nothing.

| Entry | What it gives |
| --- | --- |
| `ask_type` | the answer to the question that a number names, about one type or about two types for `<:`. It reads the description of the type, which has the types above it. For a name, it reads the names of now beside the program table, and puts the row `name Label` into the record of the test. |
| `list_types` | a new array with the types of a list, in the order of their names of now. It marks the slot of the list and the name of each type for the record of the test. |

A list of types is the entry of a slot that only the run process reads, as the block `methods width(Item)` is:

| Slot | The list |
| --- | --- |
| `below Item` | the types whose definition names `Item` as the type above, for `subtypes(Item)` |
| `below Any` | only the abstract types of the program without another type above them. No program can ask for this list. It is the start of the way to a type that only the run knows. |
| `arguments get_extensions(1)` | the types that the methods of `get_extensions` have at the place 1 |

The list starts with the count of its types. Each type has two numbers:

- the slot of the type; below 0 for a type that an array of the type `Vector{DataType}` can not hold, such as `Box` or `NamedTuple`; and 0 for a type with a type parameter of a method. The run ends when it reaches one of the last two.
- the slot of the list below it, when it is an abstract type without braces or a family of abstract types such as `Holder`, and else 0.

A caller holds only the number of the slot. So a new struct below `Item` compiles the list `below Item` again, and no caller. For a type that only the run knows, the code names the slot `below Any`. The process then goes from list
to list, along the types above the asked one in its description. The record of the test gets each list on this way.

## The entries of the machine

The machine holds for each of its functions an entry in assembler, which `MAKE_ENTRY` of [Machine.c](../../../runtime/Machine.c) makes:

```text
enter_grow_array:
    movq %rsp, entry_stack(%rip)      the place of the return address, where a list of the calls that waited starts
    cmpq stack_limit(%rip), %rsp      the first address of the stack that is not in the reserve
    jae grow_array                    the function starts with the reserve of 128 KB, or more
    jmp read_limit_page               reads the page without access, so the signal handler throws a StackOverflowError
```

So a function of the machine never stops in the middle of its work, and a call of it costs three instructions more: one write, one comparison and one jump. The functions of the machine call
each other without the entry. `compare` and `move_bytes` need no entry, because `memcmp` and `memmove` of the C library use no stack. Only a process that takes samples gives them one, and
one to each C function ([profile.md](../runtime/profile.md#a-sample-outside-of-the-code)). The process of a traced run sets no limit.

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
  loop over an array. A `while` loop, a loop over a text and a loop that calls `iterate` count the passes that their block has left in a value at their head.
  A `@goto` to a label before it checks at each jump.
- **The number.** It is read and written with atomic forms, so LLVM does not keep it in a register, and a 0 that the run process writes reaches
  the next check. The run process gives it 2^62, so the code does not reach 0 by itself. With the setting `GIULIA_SEARCH_EACH_CHECKS` of the tests,
  `arrive_at_check` starts a search ([memory.md](../runtime/memory.md#the-settings-of-the-tests)).

The helper `@count_down` of [LlvmHelper.gl](../../../compiler/LlvmHelper.gl) is the check. A small call costs 0.07 ns more with it, and a loop over
an array or over numbers costs the same. Two loops cost more:

- A `while` loop that LLVM unrolled before costs twice as much, because LLVM does not unroll a loop with two ways out.
- A loop over an array that calls a small function costs 0.19 ns more for each pass. The copy of the function writes its mark in each pass, so
  LLVM reads the length of the array in each pass, and each pass also takes the least of the length and the end of its block.

[The measures](../../../plan/pending/a-program-has-tasks-files-and-processes.md#19-the-checks-part-1-of-step-2) have the numbers.

## The declaration that is active

At the safety level 2, the run checks the declarations `!outside_effect` and `same_result` of a method
([decision 122](../../design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement),
[decision 140](../../design/architecture-decisions.md#140-a-method-declares-that-it-gives-the-same-result-each-time-and-the-run-ends-at-the-first-step-that-can-give-another-one)).
The word `active_declaration` of the machine holds the slot of the method whose declaration is active, with the number of the fact times
`CONDITION_PLACE_UNIT`, or 0. For a test without a `declares`, it is this number below 0, because such a test can print
([decision 173](../../design/architecture-decisions.md#173-a-print-is-an-effect-of-a-method-and-not-of-a-test)). A test never takes the place of the declaration of a method that is active.

| Code | What it does with the word |
| --- | --- |
| a method that declares `!outside_effect` or `same_result`, and a test that does not declare `outside_effect` | `write_declaration_start!` keeps the old value at the start and writes the slot of the method with the number of its fact. The word of an active `same_result` stays when the method declares only `!outside_effect`, because `same_result` is the stronger one. `write_end!` writes the old value back at each end, after the checks of the `provides`. |
| a C function without the pure declaration | `write_declaration_check` reads the word before the code asks for the address of the function. When the word is not 0, the run ends with the fault `FAULT_DECLARES`: the word, and the address of the name of the C function. |
| `print` and `println` | `print_parts` of the machine reads the word after the code computed the values. When it is above 0, the run ends with the same fault, and nothing goes to the output. |
| `call_system` | reads the word in the run process. When it is above 0, a call that changes files ends the run with the same fault. A call that reaches the outside, such as `:peekinput`, ends it also when the word is below 0, as in a test without `declares(outside_effect)`. A call that only reads files ends it when the word has the number of `same_result`, or when a `!writes` or `writes` is active. |
| `unsafe_store!` | `@check_effect` reads this word and the word `active_writes_declaration` ([The memory of C](#the-memory-of-c)) |
| `unsafe_load` | `@check_read` looks in this word for the number of `same_result` |
| `objectid` of a value that can change, `unsafe_string` | `check_same_result` of the machine ends the run with the same fault when the word has the number of `same_result` |
| a `try` | keeps the word at its start, and writes it back at the start of its `catch` and of its `finally` ([Exceptions](#exceptions)) |
| each other code, and all code at the levels 1 and 0 | nothing |

`find_active_declaration` decides from the text of the method and from the role of its name, so the code does not wait for the facts of the method.
A copy of a small method brings this code, with the slot of the small method. `start_run` gives each run the word 0. A traced run has two machines
for each side, so `start_call` of [TracedRun.c](../../../runtime/TracedRun.c) gives the inner machine the word of the outer one when a call goes
to traced code.

### The content of an argument

At the safety level 2, the run also checks the declarations `!writes` and `writes` of a method
([decision 123](../../design/architecture-decisions.md#123-a-method-declares-what-it-changes-and-the-declaration-counts-where-the-compiler-can-not-say)).
The word `active_writes_declaration` of the machine holds the slot of the method that declares, as `active_declaration` does for the other fact.
So a method that declares the two facts has the two words.

| Code | What it does |
| --- | --- |
| a method that declares `!writes` or `writes` | `write_writes_start!` writes the word, and asks `compute_content` for a number of the content of each argument that the declaration keeps and that can hold a value which can change. `write_writes_end!` asks again at each end, after the checks of the `provides`. Two different numbers end the run with the fault `FAULT_DECLARES`: the word with the place of the argument, and 0. Then the word gets its old value. |
| `GC.gc`, `fix_address!`, `free_address!`, and `objectid` of a value that can change | The function of the machine reads the word. When the word is not 0, the run ends with `FAULT_DECLARES`: the word, and the address of the name of the function. |
| each other code, and all code at the levels 1 and 0 | nothing |

`compute_content` of [Machine.c](../../../runtime/Machine.c) walks from the argument through each value that it reaches:

| Value | What the number reads |
| --- | --- |
| an array, and a struct that can change | An object. It gives its place in the order in which the walk finds the objects, so the number depends on no address, and a cycle of objects ends. Its content comes when its turn comes: the count and the elements of an array, and the fields of a struct. |
| the value of a `WeakRef` | Nothing, because a search between the two numbers can make the `WeakRef` empty. |
| a field that the declaration names | Nothing. The code gives the machine pairs of the type of a struct and the place of a field. |
| a text, and a symbol | Its bytes. |
| a struct that can not change | Its fields. In a place of an open type, the type of the value and then its fields, so the same content in a new box gives the same number. |
| each other value | Its bits. |

The bits of a number, of a character and of a pointer are their whole content. So the walk reads an array of such elements as one row of
bytes, 8 bytes in each step, and a large array of numbers costs about 1 ns for each element.

The declaration lets a method change each object that a declared argument reaches at the start of the call, also through a `WeakRef`. So the code also gives the
machine the declared arguments. A kept argument that reaches an object of a declared argument gets the number 0, and the code asks for no
number of it at the end. A throw that leaves the method skips the check, because the method has no end then.
The memory of a kept argument is on the stack, so a search of the memory does not move the object of the argument,
and it can move each object behind it.

### The measure of a method

At the safety level 2, the run checks the measure of a method that declares `ends`, as in `declares(ends(measure = depth))`
([decision 138](../../design/architecture-decisions.md#138-a-method-declares-that-it-ends-with-a-measure-and-a-condition-calls-only-methods-that-end)). A method with a
measure has a record in its frame: the slot of the method, the measure, and the address of the record of its group before it. The methods are in
64 groups (`MEASURE_GROUP_COUNT`), by their slots modulo 64, and the machine has a word for each group, `active_measures`, with the address of the
newest record of the group, or 0.

| Code | What it does |
| --- | --- |
| a method that declares `ends` | `write_measure_start!` computes the measure before the conditions of the method. It walks from the newest record of its group to the nearest record of the same method. The run ends with the fault `FAULT_DECLARES` when the measure is not smaller than the measure there, and when it is less than 0: the slot of the method with the number of the fact and `MEASURE_NOT_SMALLER` or `MEASURE_NEGATIVE`, and 0. Then the code fills its record and writes its address into the word of its group. `write_end!` writes the old address back at each end, after the checks of the `provides`. |
| an exception, of a `throw` or of a fault | The machine takes the records of the calls that the exception leaves out of each group before it continues at the handler (`leave_measures`). A record lies in the frame of its call, and each frame that the exception leaves is below the stack pointer of the handler. |
| each other code, and all code at the levels 1 and 0 | nothing |

So the calls of one method inside each other have measures that get smaller and are at least 0, which gives them a limit. The check compares
with the same method, and not with the method that calls. So the code of a method comes from its text alone (`has_active_measure`), and the check
holds for a call that selects its method when the program runs. The walk takes one step when a method calls itself, and one step for each call of
another method of its group between two calls of the same method. With one word for all methods, a walk passed each call with a measure: a method
that runs inside of 1 to 1,000 calls of another one made its program 120 times slower at the level 2, and with the groups 1.4 times. `start_run`
gives each run words of 0, and `start_call` of a traced run gives the inner machine the words of the outer one.

A method that declares a depth, as in `declares(ends(depth = 50))`, has the same record in the same groups. Its measure is how many calls of the method
can still wait, with this one: the depth when the walk finds no record of the method, and else 1 less than in this record. The run ends with
`MEASURE_NOT_SMALLER` when no call can wait any more, and the reason has the text of the depth. A new task starts with words of 0, so its first call has
the whole depth.

### The measure of a loop

At the safety level 2, the run also checks the measure of each `while` whose body starts with a `declares`
([decision 139](../../design/architecture-decisions.md#139-a-while-has-a-measure-of-its-own-at-the-start-of-its-body)). The check needs no word of the
machine: the frame has one number for each such loop, the largest value that its next measure can have.

| Code | What it does |
| --- | --- |
| the start of the loop | The limit gets the largest `Int`, so the loop of each call and each new start of an inner loop has a limit of its own. |
| the start of a pass, after the condition | `write_loop_measure!` computes the measure. The run ends with the fault `FAULT_DECLARES` when the measure is above the limit, and when it is less than 0. Then the limit is the measure minus 1. |

The place of the fault is that of `get_measure_place`: the number of the fact, and 2 times the place of the loop among the loops with a measure in the
text of the method plus the kind, `MEASURE_NEGATIVE` or `MEASURE_NOT_SMALLER`, times `DECLARATION_ARGUMENT_UNIT`. The place 0 is the measure or the depth of the method. The reason
reads the text of the measure at this place. A closure has code of its own, so its loops have places of their own, and the slot of the fault is that of the closure.

### The exceptions that leave a method

At the safety level 2, the run also checks the declarations `!throws` and `throws` of a method
([decision 152](../../design/architecture-decisions.md#152-a-method-declares-which-exceptions-can-leave-it-and-the-run-ends-where-another-one-is-thrown)). Such a
method has a record in its frame: the address of a constant with its declaration, and the address of the record before it. The word `active_throws` of
the machine has the address of the newest record, or 0. The constant (`ThrowsDeclaration`) has the slot of the method, a bit for each kind of fault
whose exception the declaration has, and the numbers of the declared types. A fault has no value at its throw, so its kind is enough.

| Code | What it does |
| --- | --- |
| a method that declares `!throws` or `throws` | `write_throws_start!` fills the record and writes its address into the word, after the measure and each `requires`, whose exceptions are a fault of the caller. `write_end!` writes the old address back at each end, after the checks of the `provides`. |
| an exception, of a `throw` or of a fault | `leave_throws` reads the record of each call that the exception leaves, as for the measures, or each record when no `try` waits. The run ends with the fault `FAULT_DECLARES` at the first declaration without the type of the exception: the slot of the method with the number of the fact, and the address of the name of the type. The run ends at the place of the throw, so the report still has the calls that wait. |
| a full stack | takes the records away, and checks nothing, because the declaration says nothing about it |
| a method that declares `throws(Any)`, each other code, and all code at the levels 1 and 0 | nothing |

A `try` in a method with a declaration that takes the exception is no fault, because the exception does not leave the method. `start_run` gives each run
the word 0, and `start_call` of a traced run gives the inner machine the word of the outer one.

### The memory that a method takes

At the safety level 2, the run also checks the declarations `!makes` and `makes` of a method
([decision 160](../../design/architecture-decisions.md#160-a-summary-says-whether-a-call-makes-a-value-and-what-keeps-an-object-of-an-argument),
[decision 191](../../design/architecture-decisions.md#191-a-method-declares-how-deep-its-calls-go-and-how-many-bytes-a-call-makes)).
`write_memory_start!` asks `count_memory` for the bytes that the run took for its values, before the boxes of the shared variables and the conditions of the
method. For `makes`, `write_memory_limit!` then computes the declared bytes, whose expression reads the arguments. `write_memory_end!` asks again at each end, after
the checks of the `provides`. The run ends with the fault `FAULT_DECLARES` when the two numbers are different, or when their difference is larger than the declared
bytes: the slot of the method with the number of the fact. An exception that leaves the method skips the check, because the fact speaks about a call that comes back.

The number only grows, also when a search for free memory gives pages back or moves a value. In a run of `call_function` it has the bytes of each page that
the run closed, those of each large value, and those of the room from its start to `next`. In a traced run it has the bytes of both regions of the side.
A method without such a declaration, and all code at the levels 1 and 0, does not ask for the number.

The number must not depend on the kind of the run, or on the place of an array. So `count_memory` corrects two steps with `uncounted`:

- An array at the end of the used memory can grow in its place, and it takes only the new bytes there. It counts as an array that moved to a larger room.
- An array that dropped as many elements as it has uses their places again. A traced run moves this array, because it writes no old value over. These bytes do not count.

A report has one limit here. When a changed function leaves an array with another room or with another number of dropped elements, the traced run gives the arrays of both programs the smaller number
([memory.md](../runtime/memory.md#an-array-that-drops-its-first-elements)). Such an array can grow earlier there, and its method then makes more bytes than in a run of the test.

### The condition of a struct

At the safety level 2, the run also checks each `maintains`
([decision 175](../../design/architecture-decisions.md#175-a-run-at-level-2-checks-the-condition-of-a-struct-where-a-method-ends-or-calls)). [StructCheck.gl](../../../compiler/StructCheck.gl) writes the
code. A call that makes a value calls the condition at once, also a call in a `requires`, a `provides` or a measure. Each other step puts the value into a list of the machine first, and the end of the method checks it:

```text
function drop!(list::List)                    mark = the number of the newest value in the list, in the frame
    items = list.items                        touch_value(table, &mark, condition, list)
    pop!(items)
    return length(items)                      check_touched(table, each address, mark), then the checks of the `provides`
end
```

- **A call checks the values too** (`check_given`), when a type of its arguments can hold one. `mark` has a second number: the values up to it need no check before the next call. So the code at a call compares
  two numbers when no step ran after the last check. The next touch of a value sets the number back before the entry of the value. An array can change without a touch, so the frame has the number of the entry
  for each read of an array, and each check starts at these entries again.
- **The check of a call first computes the condition with a handler of its own,** because the method can break a value that it does not give. When the condition is false or throws, `is_given` walks through the
  arguments, as `compute_content` does. It looks for the object, or for a struct that can not change with the same parts. Only then the condition runs again without the handler, and the run ends with its
  exception or with the fault. The walk needs time only while a condition is broken. `count_memory` leaves out the bytes of an exception that the handler took.
- **The code of the language makes no such check,** because a method such as `language show(IO, List)` changes no struct of the program, and an own method that it calls checks its own values. So a program can print a
  value whose condition is broken, also as the reason of the end of an executable. The code of a check names the type of its value for this text, as a `throw` does
  ([executable.md](../runtime/executable.md#the-text-of-a-value-that-ends-the-run)).
- **The end of a method checks each value that is newer than its start,** and takes it out of the list. The numbers of the entries say which ones are newer. So the values that an exception left stay as they are while a
  `finally` runs, also when the `finally` calls a method that touches values.
- **A value has the address of `mark`,** which lies in the frame of the method. So a `catch` knows the values of the calls that the exception left: they are newer than its `try`, and their addresses lie
  below the stack pointer of its handler. The first word of the handler has the number at the start of the `try`.
- **`condition` is a constant** (`TouchedCondition` of [Runtime.h](../../../runtime/Runtime.h)): the slots of the method and of the condition for the fault, the slot `open maintains(List)`, whose code takes the
  address of a value, and the size of a struct that can not change. The bytes of such a value lie in the list, so the check makes no value in the memory of the program.
- **An assignment to a field puts the value into the list at the assignment, and a change of an array at the read of the array from the value.** So nothing follows the array through the variables.
- **An array that only goes to methods has a flag.** The code reads it from the constant `@g$0`, whose bytes are the answer of `ASK_CHANGED_READS`, and puts the value into the list only when one of the
  methods can change the array.
- **A loop can touch one value many times.** `touch_value` looks at the last 8 entries first. When the list reaches 1 MB, the machine takes out each entry that is equal to a newer one or that needs no check any
  more, and it makes the list longer only when more than half of it is still there. A list of 256 MB ends the run as full memory does.
- **An exception skips the end of a method,** so its values stay in the list. The code of a `catch` checks them after it took the exception. A `finally` checks none, because it throws the exception again.
- **Each task has a list of its own** ([tasks.md](../runtime/tasks.md#the-switch)), and an exception that leaves the function of a task checks the list as a `catch` does.
- **The run names a broken value one time.** When an exception ends the check of a value, the machine takes note that no other entry of this value needs a check, also none of a method that still runs
  (`leave_touched_values` of [Machine.c](../../../runtime/Machine.c)). While a check runs, the entry has a mark in the frame of the check. So the machine knows whether the exception left this check, or only a call
  of the condition with a `catch` of its own. A `catch` takes the entries that need no check out of the end of the list, so a loop with a `catch` does not make the list longer.
- **The fault `FAULT_MAINTAINS` has two numbers:** the slot of the method with the slot of the condition, and the address of the value. The search for free memory keeps each value of the list alive.

## Floats

Each operation with floats is an instruction of LLVM without a flag that lets LLVM join or reorder two of them. So a
float gets the bits that Julia gives it ([decision 58](../../design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia)).
`sqrt` is the function `llvm.sqrt` of LLVM, which is one instruction of the processor. `round` uses the bits of the float, and needs no call.
`^` with an exponent in a variable calls the machine, and [FloatArithmetic.c](../../../runtime/FloatArithmetic.c) computes the power as Julia
does. The C compiler of the run process joins no two operations on floats either. That file has its own `fma` and remainder, which are exact,
because the executable of `giulia build` loads only `libc`.

## Characters

A character is an `i32` with the 32 bits of `Char` in Julia: the bytes of its UTF-8 from the highest byte on. Functions in LLVM of
[LlvmHelper.gl](../../../compiler/LlvmHelper.gl) do the work of characters, with the rules of `Base/char.jl` and `Base/strings/string.jl`
of Julia 1.14. They do not call the machine:

| Function | What it does |
| --- | --- |
| `make_character` | `Char(n)`: the bits of a code point, or the end of the run for a code point from 2,097,152 on |
| `read_code_point` | `UInt32(c)`: the code point, or the end of the run for a character whose bytes are no UTF-8. An overlong form has a code point, as in Julia 1.14 |
| `read_character` | `text[index]`: the check of the index, the end of the run for an index in the middle of a character, and the character at the index |
| `next_character` | one step of `for character in text`: the character at a byte and its count of bytes |
| `read_continued` | the bytes that continue a character, as `iterate_continued` of Julia reads them |
| `find_character_start` | the first byte of the character that holds a byte, as `thisind` of Julia says |
| `find_last_character` | `text[end]`: the first byte of the last character, or 0 for an empty text, as `lastindex` of Julia says |

`llvm.ctlz.i32` and `llvm.cttz.i32` count the bits, as `leading_ones` and `trailing_zeros` do in Julia. A character in the code of a
function is an `i32` constant. The type of LLVM of a whole number and of a character comes from its count of bits. A chain of tests that
gives a text for each type becomes a table of the addresses of the texts in LLVM, and a block has no section for such a table.

## Elements without a value

`Vector{T}(undef, count)` is an array whose bytes are 0. For a number, this is the value 0. A text, a symbol, a type, an array, a struct that can change and a value of an open type are an
address, and the address 0 means that the element has no value. For a struct that can not change, the first field that is such an address tells it. An array of a union with
`Nothing` and types that hold only numbers gets the address of `nothing` in each element instead.

A read of an element whose type has such an address checks it: `values[index]`, `pop!`, `popfirst!` and each pass of a `for` over the array. An element of another type has no check. The check is
one comparison and one jump that the processor predicts. It costs 2.1 % more bytes of machine code for the compiler itself, and 6.6 % more instructions for a program
that does little else than to read structs from an array ([decision 153](../../design/architecture-decisions.md#153-an-element-without-a-value-is-the-address-0-and-each-read-of-an-address-checks-it)). A search for free memory, the print, the comparison of two runs and the
content of an argument know the address 0 too.

## The kinds of the memory

A read or a write in the text for LLVM can name the kind of the memory that it touches, as `!tbaa` metadata at the end of its line. Memory of one kind never lies in memory of another kind. So LLVM keeps the length of an
array and the address of its elements in registers while a loop writes elements:

```julia
while low < high
    swapped = work[low]
    work[low] = work[high]          # these two writes can not change the length of `work`
    work[high] = swapped
    low = low + 1
    high = high - 1
end
```

| Kind | What has it |
|---|---|
| header | the three numbers of an array: the address of its elements, their count, and the room |
| element | an element of an array |
| field | a field of an object, also one with a fixed place in a struct with type parameters, and one that the run finds by its name or by its number |
| mark | the byte that says that a function ran |

- **A place without a kind can touch each kind.** The variables of a function, the boxes, the parts of a tuple, the words of the machine, the number of the type before a value and the memory of C have none. So a place that the
  compiler forgets costs speed, and a wrong kind gives wrong results.
- **A piece of memory changes its kind only behind a call that LLVM does not know.** A function takes new memory with its own code, but only a search gives memory back, and the run process does the search. A way to give memory
  back in the code of a function needs an instruction that LLVM sees as a write of all of the memory.
- **`LLVM_TEXT_END`** in `server/CodeBlock.gl` has the names of the kinds and the attributes of the functions. It is the end of each text for LLVM. The server adds it when it gives a text to LLVM, so no answer
  and no store has it. The constants `HEADER_KIND`, `ELEMENT_KIND`, `FIELD_KIND` and `MARK_KIND` in `compiler/LlvmHelper.gl` are the ends of the lines
  ([decision 207](../../design/architecture-decisions.md#207-a-read-and-a-write-say-their-kind-of-memory)).

## Fields without a value

`new` can give fewer values than a `mutable struct` has fields. It writes 0 into each other field, because the memory of a new object can hold old bits. A field of a union of `Nothing` with types that hold only
numbers gets the address of `nothing`.

A read has the check only for a field that some `new` of the struct leaves empty. The layout of the struct holds the number `filled_count`: the least number of values that a `new` in one of its methods gives. A field up to this number
always has a value. So a struct whose `new` fills all fields has no check, and an edit that changes the number compiles each function that uses the struct again. The check is the one of an element. `return cell.value` is:

```llvm
%x4 = load ptr, ptr %x3
%x5 = icmp ne ptr %x4, null
call void @check(ptr %table, i1 %x5, i64 29, i64 $1, i64 $2)   ; the numbers of `Cell` and of the slot `field value`, for the text of the fault
ret ptr %x4
```

LLVM puts the function `check` into its caller, so the check is one comparison and one jump that the processor predicts. A field of a type that holds only numbers has no check.

`isdefined(cell, :value)` does the same comparison, and is `true` in the code when the field always has a value. A read whose object has an open type goes to the run process, which compares the address before it makes the value
of an open type ([decision 206](../../design/architecture-decisions.md#206-an-empty-field-is-the-address-0-and-only-a-field-that-a-new-leaves-empty-has-a-check)).

## A loop with a step

`for i in first:step:last` counts its passes from 0 to the count of the last pass, which is `(last - first) ÷ step` as a number without a sign. The value of a pass is `first + pass * step`. So no
addition goes over the largest `Int`, and the loop has the same head as one with the step 1.

## A loop that calls `iterate`

`for item in items` over a value of the program has the code of the `while` that its meaning is
([decision 205](../../design/architecture-decisions.md#205-a-loop-over-a-value-of-the-program-calls-iterate-and-each-other-loop-stays-as-it-is)). The value, the result of the last call and the state lie in three variables without a name in the text. The
call `iterate(items)` stands before the loop. The head tests `next !== nothing`, the body reads `next[1]` and then `next[2]`, and `iterate(items, state)` stands at the end of a pass, where a `continue` goes too. The calls are those of each other
place: a caller can hold a copy of a small `iterate`, and a value of an open type calls `select iterate(Shape)`. When `iterate(items)` always gives `nothing`, the loop is only this call.

## The memory of C

`unsafe_load` is one `load` and `unsafe_store!` one `store` of LLVM, with the type of the address and with the alignment of one byte. A place moves the address with
`getelementptr` first. A plain struct is a struct of LLVM, so its fields have the places that C gives them on x86-64. A value without data needs no instruction.

LLVM takes a read or a write of the null address for code that never runs, and can then remove the test before it. So a function that uses the memory of C has the
attribute `null_pointer_is_valid`, and a caller gets it with a copy of the function. The run then ends at the read or the write, with the outcome `crashed`.

Each of `unsafe_load`, `unsafe_store!` and `unsafe_string` has a slot with its own name, such as `unsafe_load`, which counts as the slot of a C function without the pure
declaration ([decision 147](../../design/architecture-decisions.md#147-a-read-of-the-memory-of-c-is-one-instruction-and-its-function-counts-as-a-c-function)).
The code of a function that uses one of them marks its slot at the start of the function, before the first loop. So a loop of reads holds no
mark, and LLVM makes vector instructions from it:

```text
define i64 @f$0(ptr %table, ptr %numbers, i64 %count) {
  call void @f$3(ptr %table)                 the mark of the slot `unsafe_load`, as an inline function
  …
  %5 = getelementptr i32, ptr %4, i64 %3     unsafe_load(numbers, index)
  %6 = load i32, ptr %5, align 1
```

At the safety level 2, the helper `@check_effect` reads the two words of [the active declaration](#the-declaration-that-is-active) before each write. When one
of them is not 0, it calls the code of the slot `unsafe_store!`, which ends the run with the reason. The helper `@check_read` does this before each `unsafe_load`
when the declaration `same_result` is active, and `copy_c_text` has this check for `unsafe_string`. A run calls the code of a slot of the memory only there.
The call in `@check_read` is `noreturn`, because this code tests the same word again and then always ends the run. So LLVM takes the check out of a loop that
only reads and computes, and the loop has vector instructions at the level 2 too.

## Symbols

A symbol is an `i64`: the address of its record in the table of symbols of the process. The record holds the text of the symbol, and it is
never freed. So two symbols are equal when their numbers are equal, and `==`, `!=`, `===` and `!==` compare two `i64`. A process that starts
as a copy keeps the table, and a traced run holds both programs in one process, so they share it.

`:size` in the code is a constant text in the block, and the function `make_symbol` of [LlvmHelper.gl](../../../compiler/LlvmHelper.gl)
gives it to the entry `find_symbol` of the machine at each evaluation. The code keeps no symbol for a later evaluation, because a block has
no section that the code can write. `Symbol(text)` calls the same function. A text with the byte 0 ends the run. `objectid` of a symbol
is the hash of its text, so it is the same in each process.

**A comparison with a symbol in the text asks for no symbol** ([LlvmOperation.gl](../../../compiler/LlvmOperation.gl), `write_name_comparison!`). For `name === :size`, the code reads the first 8 bytes of the text of `name`, and it
compares them with a number that has the bytes of `size` and 4 bytes of 0. A symbol has 8 bytes of 0 behind its text, so the read is always inside of the record, and the bytes decide a name with up to 7 bytes. For a name with 8 bytes, the code also
compares the size. For a longer name, it calls `make_symbol` only when the size and the first 8 bytes agree. So a method with many such tests, such as an own `getproperty`, costs some instructions for each test.

## A text from values

The code of `"$name: $count"` and of `string(name, ": ", count)` is the same. It puts a row of parts into the frame of the function. A part has two words: the kind of the value, and
its 8 bytes. A text and a symbol have the kind `PART_TEXT` and their address. Then the code calls the entry `join_parts`
of the machine, which computes the size, takes the memory and writes the bytes.

- **The function reserves the row one time,** at its start, with room for the longest text of the method. A value is computed before its part is written, so a text in the code of another
  text can use the same row.
- **A search for free memory in the call** sees the texts of the row, because it reads each word of the stack
  ([memory.md](../runtime/memory.md)). A symbol has its text at the start of its record, which never moves.
- **An empty text between two values** gets no part. `string(text)` and `"$text"` of one text are that text itself, because no program can see the
  difference.
- **A text with values among the values of another text** gives its own parts to the row (`list_joined_parts`), because the values run in the same order. So `string("a", "$x b")` makes one text.
- **`join_parts` and `print_parts` go through the row one time** and write the text of each part that is no text (`write_parts`). A text needs one comparison there. A part that is a name or a value of an open type becomes a plain part in the same step.
- **The text of a number goes** into the frame of the entry, and with more than 16 parts into memory of the C library. To open a part can end the run, so in such a long row all parts are open before this memory is there. It uses `write_float_text` of
  [FloatText.c](../../../runtime/FloatText.c) for a float, as the print of an answer does.
- **A `print` or a `println` writes the same row** and calls `print_parts`, with a word that says if a new line follows. The entry makes the text in memory of the C library, so a print
  makes no value and starts no search. This holds for `println("line $index")` too: the row has the parts of the text, and no `String` is made. All values run before the call, so an exception in one
  of them leaves nothing of the line. It gives the whole text in one call to the function that `set_output` of the process named. A process without this function drops the text.
- **A `print` with an `IO` as its first value** has no code of its own. The checker makes it a call of `write(io, text)`, where `text` is the text of the other values. The method of the language for an `IOBuffer` calls the entry
  `append_text`, which adds all bytes in one step.
- **A value of another type** becomes a call of `%text(value)`, a function that prints the value into an `IOBuffer` and gives its text.

### The print of a value

The print of a struct, an array, a tuple or a value of an open type is code of the language in [LanguagePrint.gl](../../../compiler/LanguagePrint.gl). A name with a `%` at its start is one that no program can write.

- **A call of `show` or `print` selects its method** as each other call does. Without an own method, it is `language show(IO, Label)` for an exact type, and `language show(IO, Any)` for an open one. An own method of `show` is also the `print` of the value.
- **The compiler makes the tree of `language show(IO, Label)`** from the type (`make_print_tree`). It is one `write` with the name and the plain fields, and a call of `show` for each other field. So a program holds only the print of the types that it prints.
- **`language show(IO, Any)` asks the run process about the value:** `%ask(question, value, index)` gives its form, the count of its parts and three more facts, `%part(value, index)` a field, and `%part_type(type, index)` the type that an array gives its elements. They are the
  entries `describe_value`, `read_part` and `get_part_type`, in [ShownValue.h](../../../runtime/ShownValue.h). `ismutable` and `isbits` of a value of an open type are two more questions of `describe_value`.
- **A part of a text can be a name,** with a kind of its own: the name of a type, that of the type of a value, that of a function, and that of a part of a tuple. `open_part` puts the name of now in its place. In a test it also writes a row for the name
  into the record ([store.md](../server/store.md#what-both-forms-share)).
- **An `IOContext`** holds what a print must know of the values around it: the values that are not finished yet, for a value that holds itself, and the known type of the elements of an array. A print makes one only where the print of a part can depend on it.
  Each key of a program is one `IOContext` more, with the output, the context before it, the key and the value, so `Base.get` goes from one to the next. `IOContext(io, other)` is `%take_keys(io, other)`, which keeps the chain of `other`.
  When only the run knows whether a value is an `IO`, the call goes to `%make_open_output`, `%take_open_keys` or `%add_open_keys`, which test the value and throw the `MethodError` of `IOContext`. `%add_open_keys` has a method for each count of the keys, and it
  takes each key and its value as two values. So the call computes all of them before the test and makes no pair. Only the text of the exception has pairs, and the run process writes them.
- **`showerror` selects its method as `show` does.** Its methods for the exceptions of the language stand in the same file. With a third value, `language showerror(IO, Label, Any)` calls the one with two and then `%show_backtrace`.
- **A list of calls holds the slots of its methods,** and `%call_name(number)` is a part of a text with the name of the method with this slot. A text of a `MethodError` comes from the run process and not from the code: it is the first line of Julia, with a mark in the
  place of each name, and `%call_name(text)` puts the names of now in. So a program that takes a `MethodError` and writes no text of it has no name in its record. The run process also gives an `InexactError` the end of its text, such as `UInt8, 300`: the
  second number of the fault has the kind of the change and both types. For a float the code writes the end itself, from the value.
- **The names of all methods are many,** so a run gets them only when its code can write one. The code with a `%call_name` marks its function with the slot `names of calls`, and the server sends the names when a run reaches this function. An instance gets them
  also when it reaches the type of the value of `catch_backtrace()` or a `MethodError`, because a later request can write what an earlier one kept.
- **`%end_text(value)` is the text of a value that ends an executable.** It calls `showerror` with a buffer in a `try`. No code calls it: a function whose value can end the run has the slot `ended Label` in its list, whose code is always empty, and the build adds the
  function from it ([executable.md](../runtime/executable.md#the-text-of-a-value-that-ends-the-run)). It gets its value as one of an open type, so the run process calls each one in the same way.
- **The classes of the characters are one text** of 3,331 bytes, in [CharacterClass.gl](../../../compiler/CharacterClass.gl). Most borders between two classes have one byte, the distance from the border before. A second text has a start for each 64 borders, so the
  search for a character reads about 32 of them.

## A number from a text

`parse(T, text)` and `tryparse(T, text)` call the entry `parse_number` of the machine with the kind of the number, as in a part of a text, and the count of its bits. The
entry writes the bytes of the number to the start of the row for the parts of a text, so each method with such a call has a row for at least one part.

- **`parse`** loads the number from there. When the text has no such number, the entry does not come back: it throws the exception, with the fault `FAULT_NO_NUMBER` or `FAULT_OVERFLOW`.
- **`tryparse`** puts the number into a box, or takes the box of `nothing`.
- **[NumberText.c](../../../runtime/NumberText.c) reads the text.** A decimal number with at most 19 digits and without a space goes a short way, with eight digits in one step. A float then needs
  one operation with two exact numbers, or one product with the first 64 bits of a power of five, from the table of [FloatText.c](../../../runtime/FloatText.c). When this product can not decide
  the last bit, `strtod_l` of the C library reads the text.

## Arguments

A caller gives each argument in the type of the signature. The variable of the argument can also get values of other types, such as `nothing` or
the exception of a `catch`, and then its type is wider. So the start of the function converts the argument and stores it into the variable.

## Exceptions

A `try` keeps a handler of 9 words in the frame of its function. The code fills it as `llvm.eh.sjlj.setjmp` needs it: the second word is the
place where the code continues, and the third one is the stack pointer. The first word has the number of the newest touched value
([The condition of a struct](#the-condition-of-a-struct)), and LLVM does not read it. The sixth word holds the handler that waited before, and the entry `handler` of the
machine then points to the new one. In the handler of a `finally` and in that of a task, the sixth word has the address plus 1. So the run process of an executable sees at a throw whether a `catch` waits
([executable.md](../runtime/executable.md#the-calls-that-waited-at-a-fault)). Each way out of the `try` puts the handler before it back into the machine. The entry `throw` takes the
last handler from the machine and continues at its place with its stack pointer, as `llvm.eh.sjlj.longjmp` does.

A stop by a person waits while `stop_delays` of the machine is not 0. Each copy of a `finally` block writes the number of its `try` plus 1 at its start, and the number of its `try` at its end. A
`disable_sigint` adds 1 before its call and takes it away after it. A throw jumps over these ends, so the seventh word of a handler keeps the number at the start of the `try`, and the code of the `catch`
writes it back.

A throw also jumps over the ends of the methods that it leaves, and each of them would write the old value of its active declaration back. So at
the safety level 2, the last two words of a handler keep `active_declaration` and `active_writes_declaration` at the start of the `try`, and the
code of the `catch` and of the `finally` writes them back before each other thing. The code of the levels 1 and 0 does not use these two words.
The words of the measures and of the declared exceptions need no place in the handler: the machine takes the records of the calls that an exception leaves away
([The measure of a method](#the-measure-of-a-method), [The exceptions that leave a method](#the-exceptions-that-leave-a-method)).

The code after the `setjmp` runs two times: before the body, and after a throw. So the call has the attribute `returns_twice`. Without it, LLVM gives one
place of the frame to two values that are never needed at the same time in one pass. The body then changes a place that the code after the throw reads.
The test `test_language_values_are_the_same_after_each_throw` of [LanguageTest.gl](../../../test/LanguageTest.gl) shows it.

LLVM keeps no value in a register across the `setjmp`. A variable that gets a value inside a `try`, or inside the `catch` of a `try` with a
`finally`, lives in the frame, and each read and write of it is volatile. So the `catch` and the code after the `try` see its last value.

The code of a `finally` stands at each way out: at the end of the `try` and of the `catch`, before each `return`, `break` and `continue` that
leaves them, and in a handler of its own, which keeps the exception, runs the code, and throws the exception again. Each of these copies makes the boxes of
the variables that a closure shares with the block. `rethrow()` throws the
exception that its `catch` took, which the code keeps in the frame.

**The calls that waited belong to a throw,** and not to the value that it throws. The machine has the list of the last throw at `thrown_calls`, up to the function with the
handler. The block of a `catch` or of a `finally` can throw and catch something else. So the code copies the list into the frame of the function before the block starts: for each
`finally`, and for a `catch` with `rethrow()` or `catch_backtrace()` in its text. The list has a fixed size of 168 bytes, because nobody reads more than 20 calls of it. The entry `rethrow`
throws the exception with the kept list, and `make_backtrace` makes the value of `catch_backtrace()` from it. Both add the calls that wait for the function. The function itself is in the
list already, with the call in its `try`.

`error(text)` makes an `ErrorException` with the text, and calls `throw`, as `throw(value)` does with its value in a box. Without a handler,
`throw` ends the run, and the type of the exception and its fields give the reason: the text of an `ErrorException`, the reason of the fault for
an exception of a fault, and the print of another value. The search for free memory keeps the exception of the machine alive.

A fault of the language is an exception too ([decision 50](../../design/architecture-decisions.md#50-a-fault-is-an-exception)). A check makes no value.
It gives the kind of the fault and two numbers to the entry `stop`, whether a `try` waits or not:

```text
the check of numbers[6]       stop(FAULT_INDEX, 6, the address of numbers)
no `try` waits                the run ends, and the numbers give the reason
a `try` waits                 the machine keeps the kind and the numbers, and continues at the handler
the code of the `catch`       take_exception(table, types) makes BoundsError(numbers, 6), or gives the value of a `throw` as it is
```

`types` is a constant of the function with the `try`: the numbers of the exception types and of the types of their fields. So only such a function
needs these types, and a program without a `try` holds none of them. The limits of the language and a broken declaration end the
run also when a `try` waits: `is_exception` of [Machine.c](../../../runtime/Machine.c) and `get_exception_type` of
[Condition.gl](../../../compiler/Condition.gl) have the list.

A full stack uses no function of the machine, because there can be no stack for one. The signal handler puts the exception, which is one value for the
process, into the machine, and the entry of `take_exception` gives an exception that is there without the use of stack.

A broken `provides` gives `stop` the address of the result as a value of an open type, so the code makes a box for a number and for a struct that can
not change. The box is in the memory of the run, so it lives on after the jump out of the method. A `ConditionError` has a third field with the first number of the
fault: the slot of the method and the place of the condition. The run needs it for the reason of a `rethrow()`. The compiler refuses to read it,
and no print, `objectid` or report shows it, because two stores give one method different slots (`count_shown_fields` of
[Type.gl](../../../compiler/Type.gl)).

## Scoped values

The machine has a list with one address for each slot of the program, and the scoped value `DEPTH` has the place of its slot `first DEPTH()` in it. The address names a value in the form of a value of an
open type, and 0 says that no `with` waits. The list has room for the 2^24 slots that a program can have (`SLOT_LIMIT` of [Runtime.h](../../../runtime/Runtime.h)), so it never
moves. The first `with` maps it without memory behind it, so only the pages of the few slots of scoped values use memory.

```text
DEPTH[]                       the address at its place: 0 calls the function `first DEPTH()`, and another one gives the value behind it
with(f, DEPTH => 1)           set_scoped_value(table, slot, a box with 1), the call of f, leave_scoped_values(table, 1)
```

The function `first DEPTH()` gives the first value. The compiler makes it from the definition of the constant (`make_first_tree` of [ScopedValue.gl](../../../compiler/ScopedValue.gl)). So a read of the first
value marks this slot, and an edit of the first value gives a program that runs a new function. A read in a `with` takes less than 1 ns, and a read of the first value about 1 ns.
For a first value that is no literal, as in `ScopedValue{Shape}(make_shape())`, this function reads the computed constant with the slot `value DEPTH()`.

`set_scoped_value` writes the slot, the address from before and the place of its frame in the stack into the list of the changes. The end of a `with` takes the last changes back. **An exception** jumps over
this end. So before the run continues at a handler, the machine takes back each change whose place is below the stack pointer of the handler (`leave_scopes` of
[Machine.c](../../../runtime/Machine.c)), as it does with the records of the measures. A `with` needs no handler, so it costs no more than its changes and its call. The end of a run takes all changes back.

## Computed constants

The machine has a second list with one address for each slot of the program, for the values of the [computed constants](language.md#constants). The constant `WHITE` has the place of its slot `value WHITE()`. The
address names a value in the form of a value of an open type, and 0 says that the constant has no value yet:

```text
WHITE                         the address at its place: 0 calls the function `value WHITE()`, and another one gives the value behind it
value WHITE()                 start_constant(table, record), the computation, keep_constant(table, slot, a box with the result)
```

The compiler makes the function `value WHITE()` from the definition (`make_value_tree` of [ComputedConstant.gl](../../../compiler/ComputedConstant.gl)). It declares `!outside_effect` and `same_result`, so
the word of the [active declaration](#the-declaration-that-is-active) checks it at the safety level 2. `keep_constant` copies the value into the
[memory of the constants](../runtime/memory.md#the-values-of-the-constants), and gives the copy to the first use too. So each use has the same object.

- **A read marks the slot of the constant,** also when the value is there. So the tests that need a constant are known, and an edit of its computation starts them again.
- **The record** of `start_constant` lies in the frame of the function and names the slot. A second start of the same constant in one task finds its record, and the run ends because the constant needs itself.
  An exception takes the records back as it does with a `with`, and the constant has no value.
- **A small function `value WHITE()`** has no copy in its callers, because each use would then hold the code of the computation.
- **A literal** without a written type is no computed constant: its value stands in the code of each use.

## Tasks

The code of a task is the code of a closure, so a task needs no code of its own. The compiler reads `@async value` as `schedule(Task(() -> value))`:

```text
@async f(x)                   a closure with x, make_task(table, closure, types), schedule_task(table, task, nothing, false, types)
fetch(task)                   wait_for_task(table, task, types), and a load of the field `result` of the task
wait(condition)               wait_for_notice(table, condition)
Base._wait2(task, waiter)     add_waiter(table, task, waiter, types)
Base._wait2(nothing, waiter)  add_waiter(table, null, waiter, types)
sleep(seconds)                sleep_task(table, null, seconds, value, types)
Base._wait2(seconds, waiter)  sleep_task(table, waiter, seconds, value, types)
Base.isempty(condition)       a load of the first task that waits, and a comparison with 0
errormonitor(task)            monitor_task(table, task)
Base.Condition()              an object with two empty addresses: the first and the last task that waits
```

`types` is a constant of the function with the numbers of the types that the run process makes: the task, the exceptions of the faults, and the value of `catch_backtrace()`. The run process knows no type of a
program by itself, so each call that can make a task brings the constant.

A switch between two tasks occurs only inside a function of the machine. So the code of a program keeps no value in a register over a switch but in the six registers that each call keeps, and it needs no
instruction for the tasks where no task is used. [tasks.md](../runtime/tasks.md) has the switch and the stacks.

## Open arenas

A block is a call of its function between two calls of the run process ([Arena.gl](../../../compiler/Arena.gl)):

```text
run_in_arena(f; search_after = n)     start_arena_block(table, n), the call of f, end_block(table, address of the result, its type)
make_beside(f, owner)                 start_beside_block(table, owner), the call of f, end_block(table, null, 0)
place_beside(owner, value)            the same, with the code of the value in the place of the call
```

While no block is open, `make_beside` opens none: all new values lie in the common memory. So the code calls `start_beside_block` and `end_block` only when the entry `page_memories` is not null
(`write_block_helper`).

The end of a block copies the result out, so the code writes the result into its frame, gives the address there, and reads the result again. `type` is the number of the type of a struct with references, -1 for one reference, and 0 for a result without any.

**Each write of a reference into a value that exists has a check.** It gives the value that the write puts there: the value itself, or its copy.

| The write | The function of the compiler |
| --- | --- |
| an element, `push!` | `write_place!`, `write_push!` |
| a field, also with `setfield!` | `write_field_store!`, `write_setfield!` |
| a variable that functions share | `write_store_variable!` |
| a value of an open type, a value for another task | `write_kept_value` and the functions of [Task.c](../../../runtime/Task.c), in the run process |

`write_kept!` writes the check for each reference in the value, so a struct with two references has two. The first test of the check is a part of the code of the function (`@keep_reference`): it reads the entry `page_memories` of the machine, which is null while no
block is open. The rest exists only one time, in the run process: the entry `keep_reference` compares the numbers of the memories of the two values first, and does more only when they differ and that of the value is not the common memory.

**The first values of a new value have no check,** because no other value is younger. In a `make_beside`, the new value lies in an older memory. So the end of this block looks at each of its new values
([memory.md](../runtime/memory.md#the-open-arenas)), and the code stays without a check there too.

**Only a program with the word `run_in_arena` has the blocks and the checks** (`has_arenas!`), but then in each function. The functions that a block can reach change with most edits, and each change would give many functions another code. Whether a program has the word changes almost never. In each
other program, a block is the plain call, and `place_beside(owner, value)` is the code of its two values. A request of an instance whose program does not have the word runs its own blocks as plain calls.

## The table of the calls

The last part of a block in the code file is a table. With it, the run process can walk from a call over the calls that wait for it, and name the expression that each one is.
The code itself does nothing for this. The table answers two questions about a place in the code ([CallTable.gl](../../../server/CallTable.gl) has its form):

- **How many words lie between the stack pointer and the return address of the function.** LLVM writes it into the section `.eh_frame` of the object file.
- **Which call is this?** The answer is a chain, because a small function can lie in the block as a copy. The chain has the slot of each copy with the call in it, the inner
  one first, and then the call of the function itself.

```text
function check_twice(x::Int)               the return address behind the second `throw` in the block:
    return check(x) + check(x * 2)           check(Int), call 2            throw(Oops(x))
end                                          check_twice(Int), call 3      check(x * 2)
```

A call has the number of its place among the calls in the text for LLVM of its function, from 1. The text itself does not have these numbers. The server gives them to LLVM as
the lines of a debugger, before LLVM copies a function into another, and LLVM keeps the chain of each instruction that it copies
([Llvm.gl](../../../server/Llvm.gl)). Two things keep the numbers right: the attribute `nomerge` of each call keeps LLVM from making one call from two, and the
attribute `expressions` in the text says which functions have numbers. The callers, the helpers and the code of a made slot have the number 0.
The code for a traced run has the attribute `traced` and an empty table, because the list in the report of a test comes from the normal run.

A block can have code behind its function. LLVM keeps a helper such as `@throw` as a function of its own there, and also a copy of a small function that calls itself. The table has a row at the start of
each of them. A call in such a copy has its own chain, and a call in a helper has an empty one.

`ASK_CALL_NODES` gives the expression of each number: the compiler writes the text of the function again and notes the innermost expression at each call
(`list_call_nodes`). So the names and the expressions stay out of the code file, and an edit of a comment changes no block.

Two calls are not in a list. A call at the end of a function can be a jump, and then the function has no frame any more. When the function is a copy, it has no frame of its own, and the list
has this call. The first call of a function, which looks whether its test must stop, belongs to no expression. The table has about 96 bytes for each 1,000 bytes of code.

A function with a frame of more than 32 KB touches the pages of its frame one after the other at its start. The distance changes there with each page, so the table says that nobody knows it. No call
and no fault that has a list lies there, but a full stack does. Then the outcome has no list.

[WaitingCalls.c](../../../runtime/WaitingCalls.c) does the walk ([runtime.md](../runtime/runtime.md#the-calls-that-waited)). An executable has the first answer of each table in a shorter form, and not the second one
([executable.md](../runtime/executable.md#the-calls-that-waited-at-a-fault)).

A function must not have a frame of a size that the program computes. Then LLVM needs a frame pointer. The table then does not know the frame, or the server refuses the block. So each `alloca` of the text
stands at the start of the function, before the first call. LLVM also needs a frame pointer for a frame with an alignment of its own, which it takes when it keeps a register of 32 or 64 bytes
over a call. The attribute `"no-realign-stack"` of each function forbids this. LLVM then reads and writes such a register at an address without this alignment.

## The code for two machines

The store keeps the code for two machines. The tests, the programs that run and an executable use the code of the processor of this machine. The server in the
language, a seed and an executable of a build with `--processor x86-64` use the code of each x86-64 processor
([decision 83](../../design/architecture-decisions.md#83-the-server-and-a-seed-have-the-code-of-each-x86-64-processor),
[decision 183](../../design/architecture-decisions.md#183-a-build-makes-code-for-the-processor-of-the-machine)). LLVM makes both from the same text, and the key of a
block holds the machine.

## Tables of constants

LLVM makes a table from a chain of comparisons whose branches give constants. A table of numbers or of distances lies behind the code of the block. A table of addresses can not, because a block runs at each address.
LLVM makes one when a number inside the chain has no constant text of its own. Then the object file has a section that is not only read, and the server compiles the text a second time with the attribute
`no-jump-tables` ([decision 272](../../design/architecture-decisions.md#272-a-function-whose-table-would-hold-addresses-is-compiled-a-second-time-without-tables)). The chain of this function then runs as comparisons.

## Copies of small functions

A function holds a copy of each small function that it calls
([decision 18](../../design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)). The setting `copy limit` of the
compiler says how small: the default is 20 ([questions.md](questions.md#the-settings-of-the-compiler)), and 64 for the read and the write of one item of an array
([decision 343](../../design/architecture-decisions.md#343-a-loop-over-an-array-holds-a-copy-of-the-read-and-of-the-write-of-an-item)). A copy marks the slot of the small
function, so the marks of a test name each function whose code ran, also as a copy. The text of the copy is a part of the text of the caller,
so an edit of the small function gives the caller another key. A method of default values, such as `default f(Int)`, the first value of a scoped value, such as
`first DEPTH()`, a slot with keywords and the definition of a method with keywords are never copied, so an edit of a default value, of a first value or of a keyword gives no caller another key. A function
with a `try` is never copied either, because its handler belongs to its own frame. At the safety level 2, a method that declares `ends`,
`!throws` or `throws` is never copied: its record is in its frame, and the run finds the calls that an exception leaves by the places of their frames. The same holds for a method that can
break the condition of a struct.
The word `@noinline` before a method says that no caller holds a copy of it, so an edit of the method gives no caller another key.

The nodes of a side statement without code do not count for the limit: a condition whose check does not run at the safety level, and a
`declares` that the run does not check. So such a statement does not change which callers hold a copy of the method.

A test that needs the exact calls of a program sets the limit to 0. [testing-guide.md](../../guide/testing-guide.md) names these tests.

## The files

| File | What it does |
| --- | --- |
| [LlvmHelper.gl](../../../compiler/LlvmHelper.gl) | the functions in LLVM that the code of a function can call: the stop, the throw, the checks of a condition and the checks of the run process, the memory of a new value, the powers, `llvm.sqrt` and the characters |
| [LlvmText.gl](../../../compiler/LlvmText.gl) | the code of statements and calls, and the code for a traced run |
| [LlvmOperation.gl](../../../compiler/LlvmOperation.gl) | the code of the operators and of the functions of the language |
| [OpenOperation.gl](../../../compiler/OpenOperation.gl) | the operations with open types: the types that a value can have, the type of the result, and the ways of the slot |
| [LlvmTuple.gl](../../../compiler/LlvmTuple.gl) | the code of tuples: their parts, the open tuple, `isa` and `===`, a loop over the parts, and a value that is taken apart |
| [Arena.gl](../../../compiler/Arena.gl) | the code of the blocks with an arena, and the check of a write of a reference |
| [CFunction.gl](../../../compiler/CFunction.gl) | the slot and the block of a C function, and the code of a `ccall` |
| [CMemory.gl](../../../compiler/CMemory.gl) | the check and the code of `unsafe_load`, `unsafe_store!` and `unsafe_string`, and their slots |
| [Description.gl](../../../compiler/Description.gl) | the description of a type as a constant for LLVM |
| [SelectionCode.gl](../../../compiler/SelectionCode.gl) | the code of the slots behind a call with values of open types, and the block of their methods |
| [TypeCall.gl](../../../compiler/TypeCall.gl) | the call of a type that only the run knows: the block `calls Label`, its entries, and the type `kind{V}` |
| [MethodQuestion.gl](../../../compiler/MethodQuestion.gl), [Signature.gl](../../../compiler/Signature.gl) | the questions about the methods of a function that only the run knows: the blocks `asks typeof(f)` and `signature f(Any)` |
| [MadeType.gl](../../../compiler/MadeType.gl) | the types that a general code asks the run process for: the block `forms Box`, the form of a type, and the code that makes and tests a value of such a type |
| [CodeText.gl](../../../compiler/CodeText.gl) | the whole text of a function with its copies, and the text of each slot without a definition |
| [Runtime.h](../../../runtime/Runtime.h), [Machine.c](../../../runtime/Machine.c), [OpenOperation.h](../../../runtime/OpenOperation.h) | the same layout of a value and the same machine, as the run process sees them |
