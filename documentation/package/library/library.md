# The library

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [language.md](../compiler/language.md), [git.md](../server/git.md), [architecture-decisions.md](../../design/architecture-decisions.md)

The language itself has only a few functions, such as `length`, `push!` and `codeunit`. The library has the functions of Julia that a program needs beside them,
such as `startswith` and `clamp`. It is a program of Giulia in the folder [library/](../../../library/). This document says what the library has, how a program takes
it, how a person or an agent adds a function, and what shows that a function gives the result of Julia.

## What it has

| Group | Function | For |
| --- | --- | --- |
| [library/text.gl](../../../library/library/text.gl) | `isempty`, `nextind`, `prevind`, `thisind`, `isascii` | [a text or a part of a text](#a-part-of-a-text). The place is a whole number of each type. |
| | `startswith`, `endswith`, `occursin` | a text or a part of a text, with one of them or with a `Char` |
| | `first * second` | two of a text, a part of a text and a `Char`: a new text, as `string(first, second)`. `*(value)` with one of them gives a text too. |
| | `cmp` | two texts or parts of texts; the bytes decide the order |
| | `join` | [each value with a loop](#texts-from-other-values), with no separator, with a text, a part or a `Char`, or with two texts, of which the second one stands before the last item |
| | `repeat`, and `text ^ count` for the same | a text, a part of a text or a `Char` with a whole number, as in `' '^4` |
| | `lowercase`, `uppercase`, `textwidth`, `uppercasefirst` | a text or a part of a text |
| | `first`, `last` | a text or a part of a text, with no count for one character, or with the count of the characters |
| | `lpad`, `rpad` | [a value that `print` writes](#texts-from-other-values) and the number of columns, with no pad, with a text or with a `Char` |
| | `isvalid(text)`, `isvalid(text, place)`, `sizeof(text)` | a text or a part of a text: whether its bytes are UTF-8, whether a character starts at a place, and the count of its bytes |
| [library/substring.gl](../../../library/library/substring.gl) | `split` | a text or a part of a text, alone or with a `Char` or a function for a character, with the keywords `limit` and `keepempty`. It gives a `Vector{SubString{String}}`. |
| | `SubString(text, first, last)`, `SubString(text, first)`, `SubString(text)`, `String(part)`, `length`, `ncodeunits`, `codeunit`, `part[place]`, `==`, `isequal`, `isless`, `hash`, `*` with a text, a part or a `Char`, the loop, `print`, `show`, `write` and `Symbol(part)` | [a part of a text](#a-part-of-a-text) |
| [library/trim.gl](../../../library/library/trim.gl) | `strip`, `lstrip`, `rstrip` | [a text or a part of a text](#the-ends-of-a-text-the-search-and-replace), alone, with a `Char`, with an array, a tuple or a set of characters, or with a function before it |
| | `chop`, `chopprefix`, `chopsuffix` | a text or a part of a text; `chop` has the keywords `head` and `tail` |
| | `chomp` | a text or a part of a text; it gives the text without one end of a line |
| [library/codeunits.gl](../../../library/library/codeunits.gl) | `codeunits` | a text or a part of a text, as [a list of its bytes](#the-bytes-of-a-text) |
| | `sizeof(units)`, `String(units)` | the value of `codeunits`, and the text that it came from |
| | `unsafe_wrap(Vector{UInt8}, text)` | a `String`: an array with [a copy of its bytes](#the-bytes-of-a-text). With an address of C, each call stops. |
| [library/eachsplit.gl](../../../library/library/eachsplit.gl) | `eachsplit` | the same values and keywords as `split`. The loop finds each part when it needs it. The value also goes into `first`, `collect` and [each fold](#one-list-from-many-values). |
| | `pairs(text)` | the places and the characters of a text, for a loop. `pairs` of a list and of a tuple stands [below](#the-items-of-a-list-as-entries). |
| [library/encoding.gl](../../../library/library/encoding.gl) | `bytes2hex`, `base64encode` | a list of bytes, for `base64encode` also a text. Julia has `base64encode` in the package `Base64`. |
| | `escape_raw_string`, `shell_split` | a text, for `escape_raw_string` also the mark at its end. Julia does not export the two names. |
| | `escape_string` | a text, or an output and a text, alone or with the characters that get a `\` before them, such as `('"', '$')`, and with the keywords `keep`, `ascii` and `fullhex`. `keep` is a `Char`, or a text, a tuple, a list or a set. |
| | `need_full_hex`, `escape_nul` | the character after an escaped one, or `nothing`. Julia has them in `Base` and does not export them. |
| | `rsplit` | a text and a `Char`, with the keywords of `split` |
| [library/search.gl](../../../library/library/search.gl) | `findfirst`, `findnext`, `findlast`, `findprev`, `findall` | a function, a `Char` or a text, and [the text](#the-ends-of-a-text-the-search-and-replace) where it looks. `findall` takes no `Char`, and with a text it has the keyword `overlap`. |
| | `replace` | a text and one pair or more, with the keyword `count` |
| | `split` | a text and another text that stands between the parts, with the same keywords |
| | `filter`, `count` | a function for a character, and a text |
| | `count` | a character or a text, and the text in which it stands, with the keyword `overlap` |
| | `contains` | the text, and what `occursin` looks for in it |
| | `contains(part)`, `startswith(start)`, `endswith(stop)` | a value, with which the function that it gives looks into each text, as in `filter(contains("a"), names)` |
| [library/pattern.gl](../../../library/library/pattern.gl) | `Regex` | [the text of a regular expression](#regular-expressions), alone or with a text of flags, such as `"im"` |
| [library/match.gl](../../../library/library/match.gl) | `match`, `eachmatch`, `occursin` | a `Regex` and a text or a part of a text, `match` also with a first place |
| | `findfirst`, `findnext`, `findall`, `count`, `startswith`, `endswith`, `chopprefix`, `chopsuffix`, `split`, `eachsplit` | a `Regex` and [a text or a part of a text](#the-functions-for-texts-with-a-pattern), with the keywords that they have for a text |
| | `found[1]`, `found["name"]`, `found[:name]`, `haskey`, `keys`, `length`, the loop with `iterate` | a `RegexMatch`, with the fields `match`, `captures`, `offset`, `offsets` and `regex` |
| [library/replacement.gl](../../../library/library/replacement.gl) | `replace` | a text and one pair or more, of which some begin with a `Regex` |
| | `SubstitutionString` | [a text that names the groups of a match](#the-functions-for-texts-with-a-pattern), such as `s"\2, \1"` |
| | `unescape_string` | a text, alone or with the characters that keep their backslash |
| [library/character.gl](../../../library/library/character.gl) | `isdigit`, `isnumeric`, `isxdigit`, `isletter`, `isspace`, `isuppercase`, `islowercase`, `isascii`, `titlecase`, `lowercase`, `uppercase`, `textwidth`, `codepoint`, `isprint` | a `Char`; `isascii` also a text |
| | `category_code` | a `Char` or a code point: [the category of Unicode](#the-tables-of-characters) as an `Int32` with the number of Julia, such as 1 for a large letter |
| | `is_id_start_char`, `is_id_char` | a `Char`: whether a name in a program can start with it, and whether it can stand behind the start. Both are `false` for a character that `isvalid` refuses. |
| | `ismalformed`, `isoverlong` | a `Char`: whether its bytes are no form of UTF-8, and whether they are more than its code point needs |
| | `isidentifier` | a text, a part of a text or a `Symbol`. Julia does not export it, so write `Base.isidentifier` there. |
| [library/grapheme.gl](../../../library/library/grapheme.gl) | `isgraphemebreak!` | a state and two characters that stand behind each other: [whether a new letter starts](#where-a-new-letter-starts) between them. Julia has it in `Base.Unicode` and does not export it. |
| [library/normalform.gl](../../../library/library/normalform.gl) | `normalize` | a text and `:NFC` or `:NFD`, or a text with the keywords `compose`, `decompose`, `stable` and `stripmark`: [the normal form of a text](#the-normal-form-of-a-text). Julia has it as `Unicode.normalize`. |
| [library/operator.gl](../../../library/library/operator.gl) | `isoperator` | a `Symbol` or a text: whether it is an operator of the parser of Julia. Julia does not export this name and the next one. |
| | `operator_precedence` | a `Symbol`: 1 to 17 for an operator between two values, from `=` to `.`, and 0 for each other name |
| [library/version.gl](../../../library/library/version.gl) | `VersionNumber` | [the version of a program or of a package](#the-versions) from one, two or three numbers, from three numbers and the parts of a pre-release and of a build, from a tuple with these values, or from a text |
| | `==`, `isless`, `<`, `cmp`, `hash`, `print`, `show`, `typemin`, `typemax` | a version, with the fields `major`, `minor`, `patch`, `prerelease` and `build` |
| [library/method.gl](../../../library/library/method.gl) | `which` | a function and the types of the arguments of a call, as `which(f, Tuple{Int})`: [the method that the call selects](../compiler/language.md#the-questions-about-the-methods-of-a-function), as a `Method` |
| [library/number.gl](../../../library/library/number.gl) | `max`, `min` | two values of any types, in the order of `isless`, or three values of the type `Int` or of the type `Float64` |
| | `abs`, `abs2`, `sign`, `signbit`, `copysign`, `flipsign` | each number. The last two take a second number, whose sign decides. |
| | `clamp`, `mod` | `Int`, or `Float64`; `clamp` also a `Float64` between two numbers of the type `Int`, and `mod` also one of each type |
| | `floor`, `ceil` | `Float64` |
| | `fld`, `cld`, `mod1`, `fld1`, `prevpow`, `divrem`, `ndigits` | `Int` |
| | `+x`, `*(x)`, `\|(x)`, `(&)(x)`, `xor(x)` | a number or `missing`, which each one gives back; the last three take only a whole number. `+` of a `Bool` gives an `Int`. |
| | `~x` | a whole number, whose bits all change, a `Bool` or `missing` |
| | `nand`, `nor` | two whole numbers, a `Bool` or `missing`: `~(a & b)` and `~(a \| b)`, whose signs are [`⊼` and `⊽`](../compiler/language.md#the-short-forms) |
| | `isodd`, `iseven` | each type of a whole number, also `Bool`. Julia also takes a float. |
| | `bswap` | each whole number and a `Bool` |
| | `isnan`, `isinf`, `isfinite`, `isinteger`, `iszero`, `isone` | each number |
| | `isapprox` | two values of the type `Float64`, `Int` or `Float32`, of which at least one is a `Float64` or both have one type, also as `a ≈ b`, with the keyword `atol`, and with a float also `rtol` and `nans` |
| | `eps` | a `Float64` |
| | `mul_with_overflow` | two values of the type `Int`: their product, and whether it is too large for an `Int` |
| | `digits` | a whole number, alone or [with a type before it](#the-digits-and-the-next-float), with the keywords `base` and `pad` |
| | `nextfloat`, `prevfloat` | a `Float64` or a `Float32`, alone or [with a count of steps](#the-digits-and-the-next-float) |
| [library/parse.gl](../../../library/library/parse.gl) | `parse`, `tryparse` | [a type or a value that only the run knows](../compiler/language.md#a-number-from-a-text-of-an-open-type), the keyword `base`, and `parse` also a type of whole numbers and a character |
| [library/largenumber.gl](../../../library/library/largenumber.gl) | `Int128`, `UInt128`, `BigInt`, without a value | [the types of the large numbers](#the-types-of-the-large-numbers), for a question such as `value isa BigInt` |
| [library/power.gl](../../../library/library/power.gl) | `x ^ y` with a float as the exponent | [two values of the type `Float64`](#the-power-of-two-floats), or one of them and an `Int` or a `Float32` |
| | `log`, `log2`, `log10`, `exp10`, `cbrt` | [a `Float64` or an `Int`](#the-logarithms-and-the-power-of-10) |
| | `fma` | three values of the type `Float64` |
| [library/trigonometry.gl](../../../library/library/trigonometry.gl) | `sin`, `cos`, `sincos`, `atan`, `sind`, `cosd`, `tand`, `rad2deg`, `deg2rad` | [a `Float64` or an `Int`](#the-angles) |
| | `atan(y, x)`, `hypot(x, y)` | two values of the type `Float64` or `Int` |
| [library/type.gl](../../../library/library/type.gl) | `typemax`, `typemin` | the type of a number, `Bool` or `Char`. `typemax(Char)` has each bit set, as in Julia, so it is no character. |
| | `sizeof(type)` | also the type of an address, and a struct or a tuple that can not change and has only numbers, addresses and such values in it: the bytes that C has for it |
| | `bitcast` | a type and a value of an exact type with the same size: the bits of the value in this type, as `reinterpret`. Julia does not export it, so write `Base.bitcast` there. |
| | `zero` | a number, or the type of one |
| | `one` | a number, a text, or the type of one. A text gives the empty text. |
| | `float` | a number, or the type of one. A float stays as it is, and a whole number becomes a `Float64`. |
| | `floor(Int, x)`, `ceil(Int, x)` | `Int`, or `Float64` |
| | `eltype` | a type, or a value. A tuple is an error. A `take`, a `drop`, a `flatten` and a rule with an `if` give the type of the items that they take from another collection. |
| | `eps`, `floatmin`, `floatmax` | the type `Float64`, for `eps` also nothing |
| | `isvalid(Char, number)`, `isvalid(character)` | an `Int`, an `Int32`, a `UInt32` or a `UInt8`; a `Char`, which can have bytes that are none of UTF-8 |
| | `isprimitivetype` | a type: whether Julia defines it as a number of bits, such as `Int`, `Char`, `Ptr{Int}` and a `primitive type` of the program. A value that is no type gives `false`. |
| | `issingletontype`, `nonnothingtype` | a type: whether it has only one value, such as `Nothing` and a struct without fields; and the type without `Nothing`, such as `Int` for `Union{Nothing,Int}` |
| | `keytype`, `valtype` | a dictionary or a list, or the type of one. The keys of a list are its places, so `keytype` gives `Int`. |
| | `ndims` | a list, a matrix, a number or a `Char`, or the type of one |
| | `sizeof(type)`, `sizeof(value)`, `sizeof(items)` | `Bool`, `Char`, and each type of a number: the count of its bytes; also for a value of such a type, and for a `Vector` of such values |
| [library/output.gl](../../../library/library/output.gl) | `take!` | an `IOBuffer` |
| | `get` | an output, a key and the value for an output without the key |
| | `haskey` | an output and a key |
| | `printstyled` | an output and values, or only values for `stdout`, with the keywords `color`, `bold`, `italic`, `underline`, `blink`, `reverse` and `hidden`. Only [an output with the key `:color`](#texts-with-a-color) gets the codes of a terminal. |
| | `sprint` | a function that takes an output and no value more, or one, two or three, with the keywords `context` and `sizehint`. `context` is an output with keys, a pair such as `:limit => true`, a tuple of such pairs, or `nothing`. |
| | `repr` | the keyword `context` with each value that `sprint` takes there, as in `repr(value; context = :limit => true)`. The language itself computes `repr(value)` and a `context` that is an output. |
| | `summary` | [a value](#texts-from-other-values), alone or with an output before it. The groups of the sets and of the dictionaries have the methods for them. |
| | `Text(content)` | a value whose print is its content, with `==` and `hash`. `string`, `print` and `show` give `string(content)`. A function as the content gets the output and writes to it. In Julia, it is also `Base.Text`. |
| [library/list.gl](../../../library/library/list.gl) | `size`, `length`, `firstindex`, `lastindex`, the loop with `iterate`, `collect`, `copy`, `==`, `isequal`, `hash` | [each list](#the-functions-for-each-list): a `Vector`, and an own type below `AbstractVector` |
| | `copymutable` | each list, for which it gives an array with the same items |
| | `firstindex`, `lastindex`, `collect` | a text or a part of a text |
| | `nextind`, `prevind` | each list or a matrix, and a place, which the list does not need to have |
| | `lastindex` | a tuple |
| [library/range.gl](../../../library/library/range.gl) | `first:last`, `first:step:last`, `UnitRange`, `StepRange`, `OneTo`, `step` | [the ranges](#the-ranges), with items of the type `Int` or `Char`, and `first:last` and `UnitRange` also of each other type of whole numbers |
| | `UnitRange(range)`, `UnitRange{T}(range)`, `convert(UnitRange{T}, range)` | a range with the step 1 and items of a type of whole numbers, also one of an own type. The first form keeps the type of the items. |
| [library/floatrange.gl](../../../library/library/floatrange.gl) | `first:last`, `first:step:last`, `StepRangeLen` | [a first value or a step of the type `Float64`](#the-ranges-of-float64), and the other values a `Float64` or an `Int` |
| | `range` | the start, the stop, the step and the length, each an `Int` or a `Float64`. The start and the stop can be other small whole numbers |
| [library/range.gl](../../../library/library/range.gl) | `eachindex(items)` | each list and each tuple, and a text or a part of a text |
| | `items[range]` | each list, a text, and a part of a text |
| | `items[places]` | each list, with a list of places of a type of whole numbers, such as `Int` or `UInt32` |
| | `splice!` | a `Vector`, and a place or a range, alone or with the items that come there |
| | `checkbounds` | each list or a text, and a place or a list of places; with `Bool` before them it gives an answer and throws nothing |
| [library/generator.gl](../../../library/library/generator.gl) | `iterate`, `collect`, `first`, `last`, `only`, `in`, `isempty`, `any`, `all`, `count`, `unique`, `Set`, `Dict` | [a rule without brackets](#the-rules-without-brackets), such as `(f(x) for x in items if test(x))`, and each other collection of `library/iterator.gl`, such as `take(items, 3)` |
| | `sum`, `minimum`, `maximum`, `foldl`, `reduce` | the same, with the keyword `init`; the first three also with a function before the collection |
| | `length` | a rule with one `for` and no `if` |
| [library/array.gl](../../../library/library/array.gl) | `isempty` | each list |
| | `item in items` | a value, and each list or a tuple, also one with names; also a `Char`, and a text or another `Char` |
| | `resize!`, `empty!`, `pushfirst!`, `insert!`, `popat!`, `reverse!`, `fill!`, `isassigned` | a `Vector`; `popat!` also with the value for a place that is not there |
| | `_unsetindex!(items, place)` | a `Vector` and a place: takes the item out of the place. Julia does not export it, so write `Base._unsetindex!` there. |
| | `circshift` | each list, with a count of places. It gives a new `Vector`. |
| | `sizehint!` | each list, with a count of items. It gives the list back and changes nothing, because a list grows by itself. For a `Vector` it has the keywords `first` and `shrink` |
| | `deleteat!` | a `Vector`, with a place, a range, a list of places, or a list of the type `Bool` |
| | `vcat`, `typed_vcat` | [lists and other values, as in `[a; b]`](#one-list-from-many-values) |
| | `only` | a list or a tuple with one item, or a text with one character |
| | `append!`, `prepend!` | a `Vector`, with the items of one or more collections. A collection is each value that a `for` loop takes, also one of the program with an own `iterate`. A number and a character are a collection with one item |
| | `empty`, `copyto!(to, from)` | a `Vector`; `empty` also takes a `Dict` |
| | `first(items, count)`, `last(items, count)`, `invperm` | each list |
| | `get(items, place, default)`, `get(make, items, place)` | [the part at a place, or a default](#a-default-for-a-part-that-is-not-there) of a list, a matrix and a tuple, also of a tuple with names; [library/text.gl](../../../library/library/text.gl) has the first one for a text |
| | `+items` | a list of numbers, which it gives back; [library/matrix.gl](../../../library/library/matrix.gl) has it for a matrix, also as `*(matrix)` |
| [library/view.gl](../../../library/library/view.gl) | `view` | [a list and a list of places](#a-part-of-a-list-without-a-copy) of the type `Int` |
| | `String(view)` | a view of bytes. The text is a copy, and the list keeps its bytes |
| [library/matrix.gl](../../../library/library/matrix.gl) | `Matrix{T}(undef, height, width)`, `fill`, `zeros`, `ones`, `hcat`, `reduce(hcat, lists)`, `falses`, `trues` | [a new matrix](#the-matrices), with two numbers or with a tuple of them |
| [library/dotted.gl](../../../library/library/dotted.gl) | `Base.broadcastable`, `Base.dotview`, and the functions that the compiler calls for a call with a dot | the elements and the shape of the values of `f.(items)` and `a .+ b`, and [the list, tuple or matrix](../compiler/language.md#a-call-with-a-dot) of the results, and the writes of `items .= value` |
| | `size`, `length`, `isempty`, `axes`, `eachindex`, `lastindex`, the loop with `iterate`, `collect`, `copy`, `==`, `isequal`, `hash`, `in`, `fill!`, `isassigned`, `summary` | each matrix: a `Matrix`, a `BitMatrix` and an own type below `AbstractMatrix`; `axes` also takes a list |
| | `matrix[row, column]`, `matrix[place]`, `matrix[:, column]`, `matrix[rows, columns]`, `matrix[places]`, and a write to each one | a place, a range, a list of places or `:` |
| | `items[:]`, `items[places] = others`, `items[:] = others` | each list |
| | `view(matrix, :, column)`, `view(matrix, row, :)`, `view(matrix, rows, columns)`, `view(matrix, places)` | a matrix, with a range or a list of places for each `:` |
| | `Matrix{T}(matrix)`, `convert(Matrix{T}, matrix)` | a matrix. A field, an array and a dictionary with the type `Matrix{T}` convert a matrix with another type too. |
| | `permute!` | each list, with a list of places. It changes the list. It stands here, because its `DimensionMismatch` does. |
| [library/similar.gl](../../../library/library/similar.gl) | `similar` | [an array without items](#an-array-of-the-kind-of-another-one) from a list, a range, a view, a matrix or flags, with its item type and its size or with others; also `similar(Vector{T}, count)` |
| [library/copying.gl](../../../library/library/copying.gl) | `copyto!(to, place, from, start, count)` | [some items of one array over those of another one](#writes-of-many-items), or over other ones of the same array |
| | `map!(f, to, from)`, `map!(f, to, from, other)` | [the results of a function](#writes-of-many-items) for the items of one or two arrays |
| [library/cartesian.gl](../../../library/library/cartesian.gl) | `CartesianIndex`, `CartesianIndices`, `checkbounds`, `map(f, matrix)`, `first(matrix)`, `last(matrix)`, `keys(matrix)` | [the places of a matrix](#the-places-of-a-matrix) |
| [library/flags.gl](../../../library/library/flags.gl) | `falses`, `trues` | a count. They give a [`BitVector`](#a-list-of-true-and-false), which `push!`, `fill!`, `copy` and `flags[place] = flag` take too. |
| | `items[flags]`, `items[flags] = others`, `view(items, flags)` | a list or a matrix of `Bool` with one flag for each element, such as `items[items .> 2]`. Another count throws a `BoundsError`. |
| | `matrix[flags, columns] .= value`, `matrix[rows, flags] .= value` | one flag for each row or column, in an assignment with a dot. A read such as `matrix[flags, 1]` is not in the library yet. |
| [library/iterator.gl](../../../library/library/iterator.gl) | `take`, `drop`, `flatten`, `countfrom`, `partition`, `product` | [a collection with a loop](#loops-over-another-collection), for `partition` a list, and for `product` any count of collections. Julia has them in the module `Base.Iterators`. |
| | `enumerate`, `zip` | [a collection with a loop](#loops-over-another-collection), and two or three for `zip`. The loops `for (place, item) in enumerate(items)` and `for (item, other) in zip(items, others)` need no library. |
| | `pairs(items)`, `Set(items)` | [the entries](#the-items-of-a-list-as-entries) of a list, a tuple and a tuple with names; [a set](#the-sets) from each other collection |
| | `IteratorSize`, `IteratorEltype`, `collect`, `length` | [a collection of the program](#what-a-collection-says-about-its-items), `length` also a `take` and a `drop`. Julia has the first two in `Base`. |
| | `reverse_iterator`, `ReverseIterator` | [a list, a text, a tuple, a range, an `enumerate`, a `zip` or a rule](#a-loop-from-the-last-item), and a value of a program with an own `iterate`. Julia has them as `Iterators.reverse` and `Iterators.Reverse`. |
| | `map` | [a function and two or three collections](#a-function-for-each-item) |
| | `union`, `intersect` | [two lists](#the-sets), or a list and a set; `union` also one list, and three or more lists |
| | `isempty` | a tuple, a number and a character |
| | `intersect` | two of [a set, a list and a tuple](#the-sets) |
| [library/iteratorsize.gl](../../../library/library/iteratorsize.gl) | `IteratorSize`, `eltype` | the collections of the other groups that do not know their length: `eachsplit`, `eachmatch`, `skipmissing`, `eachline` and a `Channel`, and also a `Ref` and the `pairs` of a list |
| [library/deepcopy.gl](../../../library/library/deepcopy.gl) | `deepcopy` | [a value with all that it holds](#a-copy-with-all-that-a-value-holds) |
| | `fill` | a value and the number of the items |
| | `zeros` | the number of the items, for `Float64`, or a type before it, which is each type with a method of `zero` ([library/type.gl](../../../library/library/type.gl)) |
| | `ones` | the same, with the type `Float64` or `Int` |
| | `first`, `last`, `reverse` | each list, or a tuple |
| [library/function.gl](../../../library/library/function.gl) | `x \|> f` | a value and a function that takes it |
| | `any`, `all`, `count` | a function, and [each value that a loop takes](#one-list-from-many-values). Items of the type `Bool` need no function. |
| | `foreach` | a function and one or two collections with a loop |
| | `promote_typeof` | one or more values: the type that `promote_type` finds for their types. Julia has it as `Base.promote_typeof` |
| | `findfirst`, `findlast` | a function and a list; `findfirst` also a list of the type `Bool` alone |
| | `findnext`, `findprev` | a function, a list and the place where the search starts |
| | `findall` | a function and a list, or a list of the type `Bool` |
| | `filter`, `filter!` | a function and a list, for `filter!` a `Vector` |
| | `argmax` | a function and a list or a tuple |
| | `argmin` | a list or a tuple, which gives the place of the smallest item, or a function before it, which gives the item |
| | `minimum`, `maximum` | [each value that a loop takes](#one-list-from-many-values), with a function before it or alone, and with the keyword `init`. `min` and `max` compare two items. |
| | `extrema` | the smallest and the largest item of such a value, also with a function before it. `init` has the first value of both, such as `(0, 0)`. |
| | `ifelse` | a `Bool` and two values of any types. A call computes both values. |
| | `invokelatest` | a function or another value with a call, then its values and its keywords: `invokelatest(f, values...; options...)` is `f(values...; options...)`. Each call takes the newest methods, so the name is there only for programs from Julia. |
| | `ntuple` | a function and the count of the parts, which can also be the number in a `Val` |
| | `NTuple{4,UInt8}(values)` | a collection, whose first 4 values it takes and converts, or a tuple with 4 parts |

| | `map` | a function or a type, such as `Label`, and [a collection](#a-function-for-each-item), also with a second and a third one |
| | `==(x)`, `!=(x)`, `<(x)`, `<=(x)`, `>(x)`, `>=(x)`, `isequal(x)` | a value, with which the function that it gives compares each other value |
| | `!test`, `f ∘ g` | [functions](#a-function-from-functions) |
| | `identity` | each value |
| [library/fold.gl](../../../library/library/fold.gl) | `foldl`, `foldr`, `reduce` | a function of two values and [each value that a loop takes](#one-list-from-many-values), for `foldr` a list or a tuple, with the keyword `init` |
| | `mapreduce` | a function for each item, and then the same values and keyword |
| [library/sum.gl](../../../library/library/sum.gl) | `sum` | [each value that a loop takes](#one-list-from-many-values), with a function before it or alone, and with the keyword `init` |
| | `prod` | each such value, with a function before it or alone, and with the keyword `init`. Small whole numbers get more bits, as in Julia. A list of floats has the order of Julia on a processor with rows of 8 floats, as `sum` has it. |
| [library/conversion.gl](../../../library/library/conversion.gl) | `String` | a symbol, or a `Vector{Char}`. The `String` of a text and of `copy(bytes)` is a part of the language. |
| | `oftype` | two values: the second one in the type of the first one |
| | `unsigned` | a whole number, or a type of whole numbers: the same bits in the type without a sign |
| | `signed` | the same, in the type with a sign. A `Bool` gives an `Int`. |
| [library/some.gl](../../../library/library/some.gl) | `something`, `Some` with `==`, `isequal` and `hash` | one to four values, of which `something` gives the first one that is not `nothing` |
| | `Some(value)` | a value that is there also when it is `nothing` |
| [library/core.gl](../../../library/library/core.gl) | `GlobalRef` with `mod`, `name`, `==` and `hash` | [a name of a module](#a-name-of-a-module), as in `GlobalRef(Core, :x)` of Julia |
| | `svec`, `SimpleVector` with `length`, `isempty`, an index, a loop, `keys`, `eltype` and `==` | [a list that does not change](#a-list-that-is-no-tuple), as `Core.svec` of Julia makes it |
| | `isnothing` | a value of each type |
| [library/missing.gl](../../../library/library/missing.gl) | `missing`, `ismissing`, `nonmissingtype`, `coalesce`, `skipmissing`, `MissingException` | [a value that is not known](#missing), a type, one to four values, and a list |
| [library/pair.gl](../../../library/library/pair.gl) | `a => b`, `pair.first`, `pair.second`, `pair[1]`, `pair[2]`, `first(pair)`, `last(pair)`, `length`, `firstindex`, `lastindex`, `reverse`, the loop with `iterate`, `collect`, `==`, `isequal`, `hash`, `isless` | two values in a [`Pair{A,B}`](#pairs) |
| [library/order.gl](../../../library/library/order.gl) | `sort!`, `sort`, `sortperm`, `issorted` | [a list](#the-order-of-values), for `sort!` a list whose items can change, with the keywords `lt`, `by`, `rev` and `order` |
| | `searchsortedfirst`, `searchsortedlast` | a list in this order and a value, with the same keywords |
| | `Forward`, `Reverse`, `By`, `Lt`, `Perm`, `Ordering`, `ForwardOrdering`, `ReverseOrdering`, `DirectOrdering`, `lt`, `ord`, `ordtype`, `reverse` | [the values that describe an order](#the-values-that-describe-an-order) |
| | `cmp` | two values |
| [library/set.gl](../../../library/library/set.gl) | `Set{T}()`, `Set(items)`, `IdSet{T}()`, `push!`, `delete!`, `pop!`, `empty!`, `length`, `isempty`, `key in set`, `==`, `copy`, `collect` | [a set](#the-sets) |
| | `unique`, `unique!` | a list, for `unique!` a `Vector`; `unique` also with a function before the list |
| | `allunique`, `issubset` | one value with a loop, for `issubset` two of them |
| | `isdisjoint` | [two collections](#the-sets) with a `length`: whether they have no common item |
| | `union!`, `setdiff`, `setdiff!` | a set and a second value with a loop, such as another set, an array, a range or a tuple |
| | `intersect!`, `symdiff!` | two sets |
| | `filter`, `filter!` | a function and a set |
| | `in!`, `sizehint!` | a key and a set, and a set with a count of keys |
| [library/joinedset.gl](../../../library/library/joinedset.gl) | `union`, `intersect`, `intersect!`, `symdiff`, `symdiff!` | a set and a second value with a loop, as for `union!`; it needs `library/type.gl`, and `library/set.gl` does not |
| [library/dictionary.gl](../../../library/library/dictionary.gl) | `Dict{K,V}()`, `Dict(pairs)`, `Dict(a => b, c => d)`, `IdDict{K,V}()`, `IdDict(a => b, c => d)`, `dictionary[key]`, `dictionary[key] = value`, `haskey` and `keys` also of a tuple with names, `get`, `getkey` of a `Dict`, `get!`, `push!`, `delete!`, `pop!`, `empty!`, `length`, `isempty`, `==`, `copy`, `collect` | [a dictionary](#the-dictionaries) |
| | `keys`, `values`, `merge`, `merge!`, `filter`, `filter!` | a dictionary, or two of them; `merge` also takes one or more tuples with names, and a tuple with names and a list of pairs, such as a generator |
| | `get!(Type, dictionary, key)` | the type of the value that comes into the dictionary when the key has none |
| | `delete(tuple, name)` | a tuple with names: a new one without this name, or an equal one when it does not have the name. Julia has it as `Base.delete` |
| [library/pointer.gl](../../../library/library/pointer.gl) | `pointer(items)`, `pointer(items, index)`, `pointer(matrix)` | [the address of an array](../compiler/language.md#the-address-of-an-array) or of one of its elements, whose type C has too; `pointer(items, index)` needs `library/type.gl` |
| [library/reference.gl](../../../library/library/reference.gl) | `Ref(value)`, `Ref{T}(value)`, `Ref{T}()`, `reference[]`, `reference[] = value`, `isassigned(reference)` | an object that holds one value, also [for a call of C](#ref) |
| | `number[]` | each number, which is [a value with one place](#a-value-without-a-place) |
| [library/log.gl](../../../library/library/log.gl) | `log_message`, `with_logger`, `global_logger`, `current_logger`, `make_log_place` | [a line of the log](#the-log), and the logger that takes it. Julia has `@info` and `@warn` in the place of `log_message`. |
| | `ConsoleLogger`, `SimpleLogger`, `NullLogger`, `AbstractLogger`, `LogLevel` with `Debug`, `Info`, `Warn`, `Error`, `BelowMinLevel` and `AboveMaxLevel` | the loggers and the levels of `Base.CoreLogging` |
| | `min_enabled_level`, `shouldlog`, `handle_message`, `catch_exceptions` | the functions that a logger of a program extends |
| [library/exception.gl](../../../library/library/exception.gl) | `CapturedException(exception, calls)` | an exception and the value of `catch_backtrace()`, to throw it later |
| [library/clock.gl](../../../library/library/clock.gl) | `strftime`, `TmStruct` | [the time of the machine as a text](#the-time-as-a-text), from the seconds of `time()` or from a `TmStruct`. Julia has them in the module `Base.Libc`. |
| [library/date.gl](../../../library/library/date.gl) | `Date`, `DateTime` | [a day and a moment](#days-and-moments), from numbers, from a text, or from one of each other. Julia has the names of this group in the package `Dates`. |
| | `Year`, `Month`, `Week`, `Day`, `Hour`, `Minute`, `Second`, `Millisecond` | a period, such as `Month(3)`. `time + period`, `period + time` and `time - period` move a day or a moment, and `time - time` is a period. |
| | `DateFormat(text)` | [the form of a text](#days-and-moments) with a day or a moment, such as `DateFormat("yyyy-mm-dd")`, for many texts |
| | `format(time, form)` | a day or a moment as a text. The form is a text or a `DateFormat`, with the codes `y`, `Y`, `m`, `u`, `d`, `H`, `M`, `S` and `s` |
| | `year`, `month`, `day`, `yearmonthday`, `dayofweek`, `firstdayofweek`, `hour`, `minute`, `second`, `millisecond` | a part of a day or a moment; the last four only for a `DateTime` |
| | `value`, `days`, `UTD`, `UTM`, `totaldays`, `isleapyear`, `daysinmonth` | the number of a day or a moment, and the time of such a number; the last three take numbers |
| | `now()`, `now(UTC)`, `unix2datetime`, `datetime2unix` | the time of the machine, and the seconds since the start of the year 1970 |
| [library/task.gl](../../../library/library/task.gl) | `istaskdone`, `istaskfailed` | a `Task` |
| | `ReentrantLock()`, `lock`, `unlock`, `trylock`, `islocked` | a lock; `lock(action, owned)` calls a function while the task has the lock |
| | `Lockable(value)`, `Lockable(value, owned)` | the `Base.Lockable` of Julia: [a value with its lock](#a-value-with-its-lock), with `lock`, `unlock`, `trylock` and `lockable[]` |
| | `LockedCondition()`, `LockedCondition(owned)` | the `Threads.Condition` of Julia, with the functions of a lock, `wait` and `notify` |
| | `Event()`, `Event(autoreset)`, `reset` | the `Base.Event` of Julia, with `wait` and `notify` |
| | `Semaphore(limit)`, `acquire`, `release` | the `Base.Semaphore` of Julia; `acquire(action, semaphore)` calls a function while the task has [a permit](#permits) |
| | `Timer(delay; interval)`, `Timer(callback, delay; interval)`, `isopen`, `close` | a timer, with `wait` |
| | `timedwait(test, timeout; pollint)` | a wait for a function that gives `true` |
| [library/storage.gl](../../../library/library/storage.gl) | `task_local_storage()`, `task_local_storage(key)`, `task_local_storage(key, value)`, `task_local_storage(body, key, value)` | [values that belong to one task](#the-storage-of-a-task) |
| [library/thread.gl](../../../library/library/thread.gl) | `threadid()`, `maxthreadid()`, `nthreads()`, `nthreads(pool)`, `threadpool()`, `threadpooltids(pool)` | [the threads of the program](#the-threads) |
| | `_spawn_set_thrpool(task, pool)` | the pool of a task that did not start |
| | `Atomic{T}(value)`, `atomic_add!`, `atomic_sub!`, `atomic_xchg!`, `atomic_cas!`, `atomic_max!`, `atomic_min!`, `atomic_and!`, `atomic_or!`, `atomic_xor!`, `atomic_fence()` | the `Threads.Atomic` of Julia, with `atomic[]` |
| [library/channel.gl](../../../library/library/channel.gl) | `Channel(size)`, `Channel()` | a line of values from task to task, the `Channel{Any}` of Julia, with `wait` and `fetch` |
| | `put!`, `take!`, `isready`, `isempty`, `isopen`, `close`, `bind` | a `Channel` |
| [library/asyncmap.gl](../../../library/library/asyncmap.gl) | `asyncmap(f, items; ntasks)` | [a function and a list](#a-list-in-many-tasks) |

| [library/path.gl](../../../library/library/path.gl) | `joinpath` | two to six names, or a `Vector{String}` |
| | `dirname`, `basename`, `splitdir`, `splitext`, `splitpath`, `normpath`, `isabspath`, `isdirpath` | the name of a file or a folder |
| | `path_separator` | the text `"/"`, which Julia has as `Base.Filesystem.path_separator` |
| [library/file.gl](../../../library/library/file.gl) | `isfile`, `isdir`, `islink`, `ispath`, `filesize`, `filemode`, `mtime`, `ctime`, `stat`, `lstat`, `samefile` | a path, or a `StatStruct` that `stat` gives |
| | `readdir`, `walkdir`, `realpath`, `readlink`, `pwd`, `abspath`, `relpath` | a path |
| | `read(path)`, `read(path, String)`, `readlines`, `eachline`, `write(path, text)`, `write(path, bytes)` | a whole file |
| | `mkdir`, `mkpath`, `rm`, `cp`, `mv`, `rename`, `touch`, `chmod`, `symlink` | the changes of files and folders, with the keywords of Julia |
| | `tempdir`, `tempname`, `mktempdir` | a file or a folder that nobody needs later |
| | `strerror` | the number of an error of the system, which gives its text. Julia has it as `Libc.strerror`. |
| [library/stream.gl](../../../library/library/stream.gl) | `open(path, mode)`, `open(path; read, write, create, truncate, append)`, also with a function first, `close`, `isopen`, `isreadable`, `iswritable`, `flush` | a file that stays open, an `IOStream` |
| | `eof`, `peek`, `read(file)`, `read(file, count)`, `read(file, String)`, `read(file, UInt8)`, `read(file, Int32)`, `readline`, `readlines`, `eachline`, `readuntil` | its bytes from the position on |
| | `write` of a text, a byte or bytes, `print(file, …)`, `println(file, …)` | what goes into it |
| | `flush` | each `IO`, also an own type of the program, but no `IOContext` ([below](#the-writes-of-other-values)) |
| | `position`, `seek`, `seekstart`, `seekend`, `skip`, `mark`, `reset`, `unmark`, `ismarked`, `filesize`, `truncate` | its position and its size |
| | `unsafe_read(stream, place, count)` | each `IO`, and a `Ptr{UInt8}` with room for `count` bytes. With fewer bytes in the stream, it writes these ones and then throws an `EOFError` |
| | `mktemp` | nothing or a folder: the name of [a new file](#a-new-file-that-nobody-needs-later) and its stream; also with a function first |
| | `eof`, `peek`, each `read`, `readline`, `readlines`, `eachline`, `readuntil`, `position`, `seek`, `seekstart`, `seekend`, `skip`, `truncate`, `isreadable`, `iswritable`, `bytesavailable` | an `IOBuffer` ([below](#the-reads-of-a-buffer)) |
| [library/write.gl](../../../library/library/write.gl) | `write(stream, 'c')`, `write(stream, first, second, others...)` | a character, and several values in one call, for each `IO`: a file, a process, `stdout`, `stderr`, `devnull`, an `IOBuffer`, an `IOContext` and an own type |
| | `write(stream, codeunits(text))`, `write(stream, view(bytes, 1:count))`, `write(stream, 1:3)` | the bytes of a text, a part of a list, and the numbers of a range: the groups `codeunits.gl`, `view.gl` and `write.gl` have them, for each `IO` too |
| | `write(stream, number)`, `write(stream, :name)`, `write(stream, numbers)`, `write(stream, input)` | a number, a `Bool`, a symbol, a `Vector` of numbers, and another stream ([below](#the-writes-of-other-values)) |
| [library/standard.gl](../../../library/library/standard.gl) | `stdout`, `stderr`, `devnull` with `write`, `print`, `println`, `show`, `flush` | the output of the process |
| | `displaysize` | nothing, or an output: [the lines and the columns](#the-standard-streams) for a text |
| | `atexit`, `exit` | [the end of a program](#the-end-of-a-program) |
| | `stdin` with `eof`, `peek`, `read`, `readline`, `readlines`, `eachline`, `readuntil`, `readavailable`, `bytesavailable`; `readline()`, `readlines()`, `eachline()` | the input of the process |
| [library/command.gl](../../../library/library/command.gl) | `Cmd` with the keywords `dir`, `env`, `ignorestatus` and `detach`, `ignorestatus`, `detach`, `setenv`, `addenv`, `==`, `isequal`, `hash` | a command, and an environment: a `Vector{String}` with texts such as `A=1`, a `Dict`, or pairs such as `"A" => 1` |
| | `shell_escape(words...; special)` | [no word, one or more](#commands-and-programs), each a text or a part of a text |
| [library/process.gl](../../../library/library/process.gl) | `pipeline` with the keywords `stdin`, `stdout`, `stderr` and `append`, `run`, `open`, `success`, `read`, `readchomp`, `readlines`, `eachline` | a command, or commands that are connected |
| | `wait`, `kill`, `getpid`, `process_running`, `process_exited`, `process_signaled`, and each read and write of a stream | a `Process` or a `ProcessChain` |
| | `RawFD` | the number of an open file |
| | `which`, `isexecutable` | the name of a program, and a path |
| [library/pipe.gl](../../../library/library/pipe.gl) | `Pipe()`, `closewrite`, `readavailable`, `bytesavailable`, and each read and write of a stream | a stream between two programs, and one end of it or of a connection |
| | `link_pipe!` | a `Pipe`, which gets its two ends before a program uses it. The keywords `reader_supports_async` and `writer_supports_async` change nothing. Julia has it as `Base.link_pipe!` |
| [library/address.gl](../../../library/library/address.gl) | `IPv4`, `IPv6`, `InetAddr`, `localhost`, `string`, `isless` | an address of a computer |
| [library/socket.gl](../../../library/library/socket.gl) | `listen`, `listenany`, `accept`, `connect`, `getsockname`, `getpeername`, `getaddrinfo`, `getalladdrinfo`, `nagle`, `quickack` | a server and a connection, at an address with a port or at a path |
| [library/monitor.gl](../../../library/library/monitor.gl) | `FolderMonitor` with `wait`, `take!`, `isopen` and `close`; `FileEvent` with `\|`; `make_watch_place` | the changes of a folder or of a file |
| [library/environment.gl](../../../library/library/environment.gl) | `ENV` with `ENV[name]`, `ENV[name] = value`, `get`, `haskey`, `delete!`, `keys`, `length` and a loop; `withenv`, `homedir`, `expanduser`, `username`, `getpid`, `count_processors` | the environment of the process |
| | `get_world_counter`, `tls_world_age` | no value: the number of the newest method, which is always 1, because no code of a program adds a method. Julia does not export the two names. |

The other functions of the files, such as `append_bytes!` and `throw_bounds_error`, are parts of these. Julia has no function with their names.

A function throws the exception of Julia in each case where the one of Julia throws. The text of a message can be another one.

## A part of a text

`split(text, '\n')` gives values of the type `SubString{String}`, as in Julia. A part holds the text, the count of the bytes before it and the count of its bytes, so it copies nothing. `String(part)` makes a text with a copy of the
bytes. A part is equal to a text with the same characters, and both have one hash, so they are one key.

- **A function for a text takes a part too,** with the same name and the same result as in Julia. This is also so for the names of files, as in `joinpath(part, "a")` and `isfile(part)`.
- **`first(part, n)`, `last(part, n)`, `part[a:b]`, `strip` and `chop` give a part.** The same call with a `String` gives a `String` for the first three. Each other function gives a `String`, as in Julia.
- **Which functions copy:** `startswith`, `endswith`, `==`, `cmp`, `nextind`, `isempty`, `isascii`, `split` and `part[a:b]` read the bytes in their place. `occursin`, `lowercase`, `uppercase`, `lpad`, `rpad` and the functions for files
  make a `String` first.
- **`parse(Int, part)` and `tryparse(Int, part)` take a part,** and the compiler puts it into `String(part)`.
- **What takes no part:** the functions that change files, such as `mkpath`, `cp` and `rm`, and `walkdir`, `relpath`, `samefile`, `filemode` and `ctime`.
- **An own function takes both** with `text::AbstractString`, because `SubString{String}` is below `AbstractString`.

## The ends of a text, the search and `replace`

```julia
function read_setting(line::String)::Union{Nothing,Pair{String,String}}
    place = findfirst('=', line)
    place === nothing && return nothing
    name = strip(line[1:prevind(line, place)])                       # a part of the text
    value = chopsuffix(strip(SubString(line, place + 1)), ";")
    return replace(String(name), "_" => " ", "-" => " ") => String(value)
end
```

- **Each of these functions takes a `String` and a part of a text,** also when only the run knows the type. `strip`, `chop` and the others of their group give a part and copy nothing. A result without a character has the place 0, as in Julia.
- **A search gives places in its own text:** the byte where the character starts, or a range from the first character to the last one. `findfirst`, `findnext` and `findall` copy a part of a text first.
- **`findprev(wanted, text, place)` looks from a place to the start,** and what it finds stands at `place` or before it. The place 0 and the place behind the last byte give `nothing`. A function as `wanted` throws a `StringIndexError` at a place
  inside of a character, and `findnext` does this for each `wanted` with one character or more. For a `Char` or a text, `findprev` counts the character that has the byte at `place`, as in Julia: `findprev('é', "é", 2)` is 1.
- **A pattern with one character is found as a character.** A longer pattern is found by its bytes, also in the middle of a character, as in Julia.
- **`replace(text, a => b, c => d)`** goes through the text one time. At each place the first pair that fits counts. A pattern is a text, a `Char`, a function for a character, or an array, a tuple or a set of characters. What stands behind the
  `=>` is a value that `print` writes, or a function that gets the part, or the character when the pattern is for a character.
- **`strip(text, "ab")` is an error of the edit,** because Julia throws an `ArgumentError` there. Write `strip(text, ('a', 'b'))`.
- **A `Regex` can stand in the place of the text that these functions look for** ([regular expressions](#the-functions-for-texts-with-a-pattern)).
- **What is missing:** `replace` for a list; `replace(output, text, pairs...)`; `chopprefix` and `chopsuffix` with a `Char`.

## Regular expressions

```julia
function read_setting(line::String)::Union{Nothing,Pair{String,String}}
    found = match(r"^\s*(?<name>\w+)\s*=\s*(.*)$", line)
    if found === nothing
        return nothing
    end
    name = found["name"]::SubString{String}                          # a group without a part of the text is `nothing`
    value = found[2]::SubString{String}
    return String(name) => String(value)
end
```

- **`Regex(text, flags)` reads a pattern with the rules of Julia,** which has them from the C library PCRE2. The flags are `i`, `m`, `s` and `x`. A wrong pattern throws an `ErrorException` with the text and the offset of Julia.
- **A word at the start of a pattern says what ends a line** for `.`, `^`, `$`, `\Z` and a comment of the flag `x`, as in PCRE2. In `r"(*CRLF)^Cookie: .+$"m`, a line ends only with `\r\n`, so the match stops before the `\r`, and a `\n` alone is a character of the
  line. The words are `(*LF)`, `(*CR)`, `(*CRLF)`, `(*ANYCRLF)` for each of these three, `(*ANY)` for each text that `\R` finds, and `(*NUL)` for the character 0. Without a word, a line ends with `\n`. With `(*BSR_ANYCRLF)`, `\R` finds only the three.
  `(*UTF)`, `(*UTF8)`, `(*UCP)`, `(*NO_JIT)`, `(*NO_START_OPT)`, `(*NO_AUTO_POSSESS)` and `(*NO_DOTSTAR_ANCHOR)` change no result.
- **[The literal](../compiler/language.md#a-pattern) `r"[a-z]+"i` is computed one time in each process,** and `s"\1"` is the text of a change. `Regex(text)` is for a text that only the run knows. It reads the text again at each call, so keep its value in a
  field or a variable.
- **A group can be `nothing`,** and it is a part of a text, so an array of texts needs `String(found[2])`. `parse(Int, found[2])` throws a `MethodError` for a group without a match, as in Julia. `"$(found[1])"` and `string(found[1])` have the text `nothing` for such a group, as in Julia. `isempty(found[1])`, `length`, `strip`, `split`, `==` and `something(found[1], "")` need no test.
- **The library has an engine of its own** ([decision 270](../../design/architecture-decisions.md#270-regular-expressions-have-an-own-engine-and-a-literal-has-machine-code-of-its-own)). `library/pattern.gl` reads a pattern into a tree and writes steps from it. `library/match.gl` goes through the steps. It keeps the
  ways that are left in an array, so a long text needs no deep stack.
- **A search first looks for its first character.** The pattern knows which bytes a match can start with, and a text that each match has. So a long text without a match needs few steps.

### The functions for texts with a pattern

```julia
replace("Ada Lovelace", r"(\w+) (\w+)" => s"\2, \1")     # "Lovelace, Ada"
replace("a  b", r"\s+" => " ", 'a' => "A")               # "A b"
split("a, b;c", r"[,;]\s*")                             # ["a", "b", "c"]
findall(r"[0-9]+", "a1b22")                             # [2:2, 4:5]
startswith("name = 1", r"\w+ =")                        # true
chopsuffix("photo.jpg", r"\.\w+")                       # "photo"
```

- **`s"…"` names the groups of the match:** `\1` by its number, `\g<name>` by its name, and `\0` for the whole match. `\\` is a backslash, and `\n` and the other escape sequences work too. `SubstitutionString(text)` takes a text that only
  the run knows. A wrong text throws the error of Julia, `Bad replacement string: …`.
- **A function after `=>` gets the text of the match,** and not the groups.
- **`replace`, `findall` and `split` make no `RegexMatch`.** One search goes through the whole text, so a match costs only its own steps. `eachsplit` starts a search for each part.
- **`startswith` and `chopprefix` look only at the start,** so the pattern needs no `^`. `endswith` and `chopsuffix` take the first match that ends at the end of the text.

### Forms and results that differ from Julia

**A form that the library does not have is an error,** for example ``Giulia has no `\K` in a pattern``, and never a wrong result:

| Form | Examples |
| --- | --- |
| a class of Unicode by its name | `\p{L}`, `\X` |
| a call of a group or of the whole pattern, a condition | `(?R)`, `(?1)`, `(?(1)a)` |
| a group that counts its numbers again, a look that keeps its ways | `(?\|a\|b)`, `(?*a)` |
| another word for the engine of PCRE2, or a word behind the start | `(*SKIP)`, `(*NOTEMPTY)a`, `a(*CRLF)` |
| other escapes | `\K`, `\G`, `\N`, `\h`, `\cA`, `(?P=name)`, `\Q` in a set |
| the sets `ascii`, `blank`, `cntrl`, `graph`, `print`, `punct` and `xdigit` by their names | `[[:punct:]]` |
| a text before a place, when its length has a limit but is not fixed | `(?<=a{1,2})` |
| the flag `a` | `r"a"a` |

**The result is another one than in Julia in these cases:**

| Case | Julia | Giulia |
| --- | --- | --- |
| a pattern with very many ways, such as `(\w*?)*-b` in a long word | a result or the error `PCRE.exec error: match limit exceeded`, as PCRE2 counts its steps | a result or the same error, after 10,000,000 own steps, so only one of the two can have the error |
| `(a\|b)+c` in a text with some 100,000 characters | the error `JIT stack limit reached` | the match |
| `(ab\|b)\w{2}` in `xbcd` | `nothing`, a fault in the machine code of PCRE2 10.49 | the match `bcd` |
| `.+\R` in `"ab\r"` | `nothing`, because PCRE2 thinks that `.` and `\R` have no character in common | the match |
| `(abc\|b\1*)` in `b`, a group with a repeat of itself that can have no character | `nothing`, because PCRE2 computes that a match has 3 characters or more | the match |
| `eachmatch` in a text with bytes that belong to no character, after an empty match | goes on behind the next wrong byte | gives also the matches before it |
| `startswith`, `endswith`, `chopprefix` and `chopsuffix` with a pattern, in a text with bytes that belong to no character | the text also starts behind such a byte, and also ends before it | the text has one start and one end |
| `findnext` or `match` from a place inside of a character | can lose the next matches | gives the first match after this character |
| `findnext` with a pattern from a place before the text | an `InexactError` | the error `PCRE.exec error: bad offset value` |
| a pattern with two faults, such as `[\w-\y]` | the error names one of them | the error can name the other one |

## Texts from other values

```julia
join([1, 2.5, :a], ", ", " and ")                    # "1, 2.5 and a"
string(lpad(12, 5, '0'), rpad(:name, 8), "|")        # "00012name    |"
split("a = b", " = ")                                # ["a", "b"]
split(" two  words ")                                # ["two", "words"]
summary([1, 2])                                      # "2-element Vector{Int64}"
```

- **`join`, `lpad` and `rpad` write each value as `print` does,** so an own `show` of the program counts. A list of texts needs no text for each item.
- **`split(text)` splits at each space of `isspace`** and leaves out the empty parts. `split(text, "")` gives the characters. A text as the separator is found by its bytes, from the start to the end.
- **`summary(value)` is the type for most values,** and for a list, a set, a dictionary and a text also their size. A program writes its own `summary(io::IO, value::Step)`, and `summary(value)` calls it.
- **`summary` of a function throws an `ArgumentError`,** because Julia writes how many methods the function has, and a program can not ask for that. `summary` of a tuple needs a type that the compiler knows.

## Texts with a color

`printstyled(io, values...; color = :red, bold = true)` prints the values with the codes that a terminal knows:

```julia
function show_problem(io::IO, count::Int)
    printstyled(io, count, " problems\n"; color = :red, bold = true)
end

function describe_problem()::String
    return sprint(show_problem, 3; context = :color => true)        # "\x1b[31m\x1b[1m3 problems\x1b[22m\x1b[39m\n"
end
```

- **Only an output whose key `:color` is `true` gets the codes,** as in Julia. Each other output gets the same text as from `print`. `stdout` has no keys, so `printstyled("text"; color = :red)` prints a plain text.
- **`color`** is a name such as `:red`, `:light_blue`, `:normal` or `:default`, the name of a style, or a number from 0 to 255. `:nothing` has no code, and each other value is the default color.
- **Each line has its own codes,** and an empty line has none. So no color goes on behind the end of a line.
- **The values see the keys of the output,** such as `:compact`. When the print of a value throws, the output gets the text before it.

## The tables of characters

Which character is a letter, which other case it has and how many columns it takes comes from Unicode. Julia has this in its own copy of the C library utf8proc. The library has it in ten
constants of `library/character.gl`, which are texts of 52 KB together. Two of them say which characters a name can have, and one with 25 KB has the category of each character. [make-character-tables.jl](../../../test/make-character-tables.jl) writes them from the functions of Julia.

`library/pattern.gl` has two tables of its own with 14 KB, for `\w`, `\d`, `\s`, `[[:upper:]]` and the flag `i`. PCRE2 in Julia has an older Unicode than Julia itself. So `\w` does not know 12,500 letters that `isletter` knows, and with the flag `i` the letter `Σ` is
equal to `σ` and `ς`. The same script writes these tables from the answers of the regular expressions of Julia.

`library/operator.gl` has a table of 1.6 KB with the class of each operator of one character that is not ASCII, which the script takes from `Base.operator_precedence`. Whether a name is an operator needs no table: the text of a symbol, such as `:+`, comes from
[the operators that the run process and the compiler know](../../../THIRD-PARTY.md). `isprint` needs none either, because `repr` of a character writes with a `\` what `isprint` of Julia refuses.

- **Why no C library:** each machine and each executable would need utf8proc, and another version of it knows other characters. So a result would depend on the machine
  ([decision 56](../../design/architecture-decisions.md#56-the-library-is-our-own-code-and-only-its-hard-parts-are-copies)).
- **The form:** a table is a list of ranges in their order, and each number has five digits. So `find_table_entry` halves the table until one entry is left, and it reads the text in its place. ASCII needs no table.
- **The test** compares each number up to 2,097,151 with Julia. The last code point of Unicode is 1,114,111, and Julia answers for the numbers above it too. When a new version of Julia knows more characters, the
  test fails, and the script writes the tables again.

## Where a new letter starts

What a person sees as one letter can have more than one character: an `e` with an accent behind it, the two characters of a flag, or a family of three people. `isgraphemebreak!(state, one, other)` says
whether a new letter starts between two characters that stand behind each other:

```julia
state = Ref(Int32(0))
isgraphemebreak!(state, 'e', '\u0301')       # false: the accent belongs to the `e`
isgraphemebreak!(state, '\u0301', 'a')       # true
```

- **The state** keeps what the characters before the two say, so a loop over a text needs one state for the whole text. It starts with `Ref(Int32(0))`, and its numbers are those of Julia. A start with
  `Ref(Int32(1))` is right too when the first character is a letter or a digit of ASCII.
- **A character that is not valid** is a letter of its own, and the state starts again behind it.
- **The rules** are those of Unicode (UAX 29) in the version of Julia. A table of 8.2 KB has the class of each character, from [the script of the other tables](#the-tables-of-characters). An executable that
  calls the function gets 11.3 KB larger.
- **The comparison:** the results and the states are those of stock Julia for each code point behind a letter, and for 3,000,000 random series of seven characters.
- **What is missing:** `graphemes(text)` and `isgraphemebreak(one, other)`.

## The normal form of a text

Unicode can write one letter in two ways: `é` is one character, or an `e` with an accent behind it. Both look the same, but `==` says that they are two texts. `normalize` gives both the same characters, as
`Unicode.normalize` of Julia does:

```julia
normalize("e\u0301", :NFC) == "é"             # true: the short way
normalize("é", :NFD) == "e\u0301"             # true: the long way
normalize("é"; stripmark = true)              # e
```

- **The keywords are those of Julia.** `compose = true` is the default and gives `:NFC`, `decompose = true` gives `:NFD`, and `stripmark = true` takes the accents and the other marks away. `stable` changes nothing, as in Julia.
- **A text with only ASCII** comes back at once. Bytes that are no UTF-8 throw the `ErrorException` of Julia.
- **The tables** have 42.3 KB: the parts of 2,081 characters, the 961 characters that two parts give, and the classes of the marks. They come from [the script of the other tables](#the-tables-of-characters). An
  executable has them only when it calls the function. The parts of a Korean syllable come from its number.
- **The comparison:** the results are those of stock Julia for each character of Unicode with a mark behind it, for each pair of parts, and for 10,000 random texts with marks in a wrong order.
- **What is missing:** `:NFKC`, `:NFKD`, `compat = true` and `casefold = true` throw an `ArgumentError` that names the form, because they need more tables. The other keywords of Julia, such as `stripcc` and
  `newline2lf`, are not there.

## The versions

`VersionNumber` is the type of Julia for a version such as `1.7.0`:

```julia
function is_new(version::VersionNumber)::Bool
    return version >= VersionNumber(1, 7)
end
function get_first_version()::VersionNumber
    return min(VersionNumber("1.7.0-rc1"), VersionNumber("1.7.0+win64"))
end
```

- **The three numbers have the type `UInt32`.** `prerelease` and `build` are tuples: a part with only digits is a `UInt64`, and each other part is a `String`. `VersionNumber("1.7.0-rc.1").prerelease` is `("rc", 0x0000000000000001)`.
- **A version with a pre-release comes before the version itself,** and a version with a build comes behind it. `1.7.0-` comes before each other version 1.7.0, and `1.7.0+` comes behind each one.
- **Not in the language yet:** the text `v"1.7"`, so write `VersionNumber(1, 7)`, and `parse(VersionNumber, text)`, so write `VersionNumber(text)`.
- **A text is read as in Julia 1.14.0-rc2.** An older Julia also takes `ſ` and the sign of Kelvin as letters. One text has another exception than in Julia: with a character of more than one byte before a `+`, such as `1.0é+a`, Julia throws a `StringIndexError`, and Giulia throws the `ArgumentError` of each other wrong text.

## The angles

`sin`, `cos`, `atan`, `sind`, `cosd`, `hypot` and `cbrt` give the bits of Julia, because they follow its functions line by line. [AngleFunctionTest.jl](../../../test/AngleFunctionTest.jl) compares random values of each size.

- **A large angle** first loses its whole quarter turns. Up to about a million quarter turns, a quarter turn is the sum of up to four floats. Above, the method of Payne and Hanek takes the bits of `1 / 2π` from the text
  `TURN_TABLE`. Julia uses numbers of 128 bits there. The language has none, so two integers hold such a number.
- **A `muladd` of Julia is an `fma` here,** as in [the power of two floats](#the-power-of-two-floats). Julia does this too on a processor that has the operation. But when Julia compiles one of these functions into its caller, it can round two times.
  Then the last bit differs for about 30 cosines of a million, and Julia has two results for the same call. The library has only the first one.
- **`pi` is missing.** In Julia it is a value of the type `Irrational{:π}`. The language has no constant with the value of a struct, and only `Val` takes a symbol in its braces. In an operation with an `Int` or a `Float64`,
  the number `3.141592653589793` gives the same bits.
- **Also missing:** `tan`, `asin`, `acos`, the functions for a `Float32`, and `hypot` with three values.

## The bytes of a text

`codeunits(text)` gives a `CodeUnits{UInt8,String}`, a list below `AbstractVector{UInt8}` without a copy. So each function for a list takes it, its `eltype` is `UInt8`, and it prints as the array of its bytes. A text can not change, so a write
into the list is an error. Two such lists are `===` when their texts are. Julia writes the name of its type with the module, as `Base.CodeUnits{UInt8, String}`.

`unsafe_wrap(Vector{UInt8}, text)` gives an array with the bytes, for a function that takes only a `Vector{UInt8}`. *A write into this array does not change the text.* In Julia, the array has the memory of the text, and the manual
of Julia says that nobody can write into it. `unsafe_wrap(Array, address, count)` with a `Ptr{UInt8}` stops the run, because Giulia has no array over the memory of C. `unsafe_load(address, place)` reads a value there, and
`unsafe_string(address, size)` makes a text.

## A part of a list without a copy

`view(items, places)` gives a `SubArray`, a list that reads and writes the items of another list at the places of a range or of a list. `checkbounds` looks at the places once, when the program makes the view. A view of a range at the places of a range is a range, as in Julia.

- **A view keeps the places and not the memory.** When the list becomes shorter after that, a read behind its new end throws a `BoundsError`. Julia reads the old memory there. So a program that Julia calls wrong has a fixed result here.
- **The type** has three parameters, `SubArray{T,P,I}`: the type of an item, of the list and of the places. In Julia it has five, so the text of `typeof(view(…))` differs. A `BoundsError` of a view names this type, and Julia writes
  `3-element view(::Vector{Int64}, 2:4) with eltype Int64` there.
- **What is missing:** a view of a text, and a view with one place.

## A default for a part that is not there

`get(items, place, default)` gives the part at a place, or `default` when there is no such place, as in Julia. It takes a list, a matrix, a tuple, a text and a tuple with names:

```julia
get(["a", "b"], 3, "c")                 # "c"
get((width = 3,), :height, 0)           # 0
get("abc", 2, 'x')                      # 'b'
get(() -> read_name(), names, 3)        # calls the function only when the list has no third item
```

- **The place** is a whole number of each type. A tuple with names takes a name, or a place of the type `Int`.
- **A text has a place for each byte.** A place inside a character throws a `StringIndexError`, as `text[place]` does. As in Julia, a text has no method with a function before it.
- **The place `true` of a list** throws an `ArgumentError`, as in Julia, and `false` gives the default.

## The matrices

A matrix has its elements column after column, as in Julia. So a loop over the rows inside of a loop over the columns reads them in the order of the memory:

```julia
matrix = zeros(2, 3)                  # a `Matrix{Float64}` with 2 rows and 3 columns
matrix[1, :] = [1, 2, 3]
for column in axes(matrix, 2), row in axes(matrix, 1)
    matrix[row, column] += 1
end
matrix[:, 1]                          # the first column, a new `Vector{Float64}`
matrix[1:2, 2:3]                      # a new matrix
reduce(hcat, [[1, 2], [3, 4]])        # each list is a column
```

- **A place outside throws a `BoundsError`** with the text of Julia: `attempt to access 2×3 Matrix{Float64} at index [3, 1]`. For a `:`, it has the range that it stands for.
- **A write of a list or of a matrix needs the right count.** Another count throws a `DimensionMismatch` with the text of Julia, and one value for many places an `ArgumentError`.
- **`falses(2, 3)` and `trues(2, 3)` give a `BitMatrix`.** It has a byte for each element, as the [`BitVector`](#a-list-of-true-and-false). A part of it is a `BitVector` or a `BitMatrix`.
- **`collect(x + 1 for x in matrix)` gives a matrix** with the size of the first one, as in Julia. The same holds for `collect` and `map` of an `enumerate`, a `zip` and a rule over matrices, and for `map` with a function and two or three matrices:
  `collect(enumerate(matrix))` has the rows and the columns of `matrix`. Two matrices with different sizes throw a `DimensionMismatch` with the text of Julia. A `zip` of a matrix and a list gives a list, as in Julia.
  When a rule or a `map` over such a value has no element, the type of the elements is `Any`, and Julia takes the type that its compiler finds.
  `map` with results of the type `Bool` gives a `Matrix{Bool}`, also for the matrix of `falses(2, 3)`, where Julia gives a `BitMatrix`.
- **A view of a column or of a row** is a `SubArray` with the places of its elements in the matrix. A view of rows and columns is a `SubMatrix`. Julia has the name `SubArray` for both, so the text of `typeof(view(…))` differs.
- **`axes(matrix)`** gives two ranges of the type `OneTo{Int64}`, which Julia prints as `Base.OneTo{Int64}`. So the text of `typeof(axes(matrix))` differs too.
- **`sum`, `reduce` and `mapreduce` join the elements of a matrix as those of a list with them,** column after column. So the last bits of a sum of floats are those of [the sum of this list](#the-sum-the-smallest-item-and-the-places). A view of rows and
  columns adds one element after the other. A matrix without elements gives the sum 0 of the type of its elements.
- **The `BoundsError` of a `BitMatrix` and of a view** has no size in its text.
- **What is missing:** a list of the type `Bool` as an index of a matrix, `matrix[1, 2, 1]`, `reshape`, `matrix'`, `sum(matrix; dims = 1)`, `hcat` of matrices, `vcat` of more than three matrices, and an array with three dimensions. `[first second]` puts two matrices beside each other.

[A matrix in brackets](../compiler/language.md#a-matrix-in-brackets) and [a list with two loops](../compiler/language.md#a-list-from-a-rule) call functions of this group. These functions have names such as `Base._join_rows`, and no program calls them by their names.

### The places of a matrix

`CartesianIndex(row, column)` is one place of a matrix, and `CartesianIndices(matrix)` is the matrix of all its places, column after column:

```julia
for place in CartesianIndices(matrix)
    matrix[place] += place[1]                      # `place[1]` is the row, and `place[2]` the column
end
[place for place in CartesianIndices(matrix) if matrix[place] > 5]
place + CartesianIndex(0, 1)                       # the next column
view(matrix, CartesianIndex(1, 1):CartesianIndex(2, 3))
```

- **`+`, `-`, `min`, `max`, `==`, `isless` and `first:last`** work part by part, as in Julia. In the order of the places, the column decides first.
- **`checkbounds(Bool, matrix, place)`** says whether a place is in a matrix, and `checkbounds(matrix, place)` throws a `BoundsError`. Both also take a row and a column.
- **`first`, `last`, `keys` and `map`** take a matrix too. `map` gives a matrix.
- **A place has one, two or three parts,** and `CartesianIndices` takes a list, a matrix, one or two counts, or one or two ranges.
- **One difference from Julia:** a loop over a place gives its parts. Julia throws an exception there.

## A list of `true` and `false`

`falses(count)` and `trues(count)` give a `BitVector`. In Julia it needs one bit for each item. Here it holds a `Vector{Bool}` with a byte for each one. The prints, the results and `eltype` are those of Julia.

## A function for each item

`map(change, items)` calls a function for each item of a collection, and gives an array with the results in their order. With two or three collections, it calls the function with the items at one place, and the shortest collection ends the
array:

```julia
sizes = map(length, ["a", "bc"])                       # [1, 2]
sums = map((first, second) -> first + second, [1, 2], [3, 4, 5])      # [4, 6]
```

- **The type of the array** is the nearest one above the results, as for [a list from a rule](../compiler/language.md#a-list-from-a-rule). For a list without items, the compiler gives the type only when it knows what the function returns. So
  `map(x -> x + 1, Int[])` is `Any[]` here and `Int64[]` in Julia.
- **A tuple gives a tuple,** and so do two or three tuples. A tuple with names keeps its names, which is [a form of the language](../compiler/language.md#tuples-with-names). A text gives a text, so the function must return a character. A number gives
  the result of the function, and so do two or three numbers.
- **Two or three tuples with the same names give a tuple with these names.** With other names, or in another order, the call throws the error of Julia, `Named tuple names do not match.`
- **A set and a dictionary throw** the error of Julia, `map is not defined on sets`.
- **What is missing:** more than three collections, and each call that gives an array with another shape than a list in Julia: a character, two characters, a character and a number, and two or three matrices. With such a call,
  [the run ends](../compiler/language.md#a-form-that-giulia-does-not-have-yet). A matrix and a list give a list, as in Julia.

## Loops over another collection

`take`, `drop`, `flatten`, `countfrom`, `partition` and `product` give a value with a loop. A program writes them without a module: `take(items, 3)` and not `Iterators.take(items, 3)`. `partition` of a list gives views, and of a range it gives ranges.
`length` does not take the first four values.

`enumerate(items)` gives an `Enumerate` with the field `itr`. Its loop gives a tuple with the count and the item, and `map`, `collect`, `Dict`, `first` and the other functions for a loop take it:

```julia
names = map(((place, name),) -> string(place, ". ", name), enumerate(["a", "b"]))      # ["1. a", "2. b"]
```

`zip(items, others)` and `zip(items, others, more)` give a `Zip` with the field `is`, a tuple with the collections. Its loop gives a tuple with an item of each one, and the shortest collection ends it:

```julia
places = Dict(zip(["a", "b"], 1:2))      # Dict("a" => 1, "b" => 2)
```

`zip` and `enumerate` say the type of their items, and this type gives the type of a dictionary, of a set and of the array of `unique`, as in Julia: `Dict(zip(Any[1], ["a"]))` is a `Dict{Any,String}`. A rule without brackets says no type, so its values
give it: `Dict(x => 1 for x in Any[1])` is a `Dict{Int,Int}`.

`product(items, others...)` gives each choice of one item of each collection, as a tuple. The first collection changes the fastest:

```julia
for (column, row) in product(1:2, ["a", "b"])      # a1, a2, b1, b2
    println(row, column)
end
```

- **What `product` does not have yet:** in Julia, `collect(product(1:2, 1:3))` and `[f(choice) for choice in product(1:2, 1:3)]` are arrays with a dimension for each collection. Here, `collect` throws an `ArgumentError`, and the rule is an error of the edit.
  When only the run knows that the values of a rule are a product, the rule gives a list. A rule with an `if` gives a list in Julia too, as in `[f(choice) for choice in items if true]`. `eltype` of the choices from three collections or more is `Tuple`.
- **A `for` over `enumerate(items)` or `zip(items, others)` makes no such value.** It is [a form of the language](../compiler/language.md#the-count-and-the-element-and-two-lists-together), and it is faster.
- **What differs from Julia:** `eltype(enumerate((1, "a")))` throws, as `eltype` of each tuple does. `collect(enumerate(5))` is an array with one item, which has no dimension in Julia. For items from a tuple, `collect` gives
  the nearest type above the items, and Julia takes the type of the tuple. `zip` takes no list of one collection and none of four, and its `length` needs a length of each collection, so `length(zip(items, countfrom(1)))` throws.

## A loop from the last item

`reverse_iterator(items)` gives a value whose loop goes from the last item to the first one, without a new list. A program writes it in the place of `Iterators.reverse(items)`:

```julia
for (place, name) in reverse_iterator(enumerate(["a", "b"]))      # (2, "b"), then (1, "a")
    println(place, " ", name)
end
```

- **The value is a `ReverseIterator` with the field `itr`,** which holds the collection. `reverse_iterator` of this value gives the collection back. A range gives a range, a `zip` gives a `zip`, and a rule gives a rule, as in Julia.
- **A program can have its own loop** with a method `Base.iterate(items::ReverseIterator{Tree}, state)` for its type `Tree`. `ReverseIterator(tree)` makes the value.
- **`Filter(test, items)`** is the value of `Iterators.filter(test, items)`, with the fields `flt` and `itr`. It is also the value of a [rule with an `if`](#the-rules-without-brackets). It can be the value of a field and of a function, and each loop
  computes the items again.
- **A `zip` with collections of different lengths** throws an `ArgumentError`, as in Julia. A dictionary, a set, a `take` and a `drop` have no last item, so a loop over them is an error. Julia has a loop for a matrix and for a `flatten`, which are missing here.

## What a collection says about its items

`collect(items)` takes each value with an own `iterate`. It asks the type of the collection two questions before the loop, as in Julia, and a program answers them with methods for its own type:

```julia
function IteratorSize(::Type{<:Lexer})
    return SizeUnknown()                     # no `length` says how many tokens come
end
function eltype(::Type{<:Lexer})
    return Token                             # so `collect(lexer)` is a `Vector{Token}`
end
```

- **The names have no `Base.`,** because they belong to the library: `IteratorSize` with the values `HasLength()`, `HasShape{N}()`, `SizeUnknown()` and `IsInfinite()`, and `IteratorEltype` with `HasEltype()` and `EltypeUnknown()`.
- **Without a method,** a collection has a `length` and an `eltype`, as in Julia. So `collect` of a type without a method of `length` is an error, until `IteratorSize` says `SizeUnknown()`. `eltype` is then `Any`, and so is the type of the items in the array.
- **With `EltypeUnknown()`,** the type of the array is the nearest one above the items.
- **A `take`, a `drop`, an `enumerate`, a `zip`, a `reverse_iterator` and a rule** answer with what the collection says that they take their items from. So `collect(take(lexer, 2))` is a `Vector{Token}` too. `length(take(items, 3))` and `length(drop(items, 3))` give their count.
- **The collections of the library** answer as in Julia: `eachsplit`, `eachmatch`, `skipmissing`, `eachline` and a `Channel` say `SizeUnknown()`. A test asks each type with a method of `Base.iterate`, so a new collection needs an entry there.
- **What differs from Julia:** `IteratorEltype` of a tuple is `EltypeUnknown()`, because the library has no `eltype` of a tuple. A list with a rule in brackets, such as `[f(token) for token in tokens]`, asks nothing, so it needs no `length`. A collection with fewer
  items than its `length` says gives an array with these items, where Julia has places without a value. `collect(5)` and a collection with more than one dimension that is no matrix are errors.

## A value without a place

`number[]` gives the number itself, and `items[]` gives the item of a list with one item. A list with another count throws a `BoundsError`.

## A copy with all that a value holds

`deepcopy(value)` copies arrays, dictionaries, sets, tuples and structs with all values in them. A value that stands at two places of the old value is also one value in the copy, and a value that holds itself has a copy that holds itself.

```julia
mutable struct Ring
    name::String
    next::Union{Nothing,Ring}
end

ring = Ring("a", nothing)
ring.next = ring
deepcopy(ring).next === ring                 # false: the copy holds itself
```

- **A struct needs no method.** The copy has the type of the value and a copy of each field, and no constructor runs, as in Julia. So a value that a constructor would refuse now also has a copy. A field without a value has none in the copy.
- **A program can write a method for its own struct,** as in Julia: `deepcopy_internal(value::Thing, copies::IdDict)`, for example to share a field between the old value and the copy. The method asks `copies` first and puts the new value into it when the struct can change.
  A result of another type than the value is a `TypeError` where the value stands in a field or in an array.
- **What can not change stays the same value:** a text, a symbol, a type, a function without variables, and also a `Task` and a `Regex`. A closure gets a copy of each variable that it uses.
- **The copy of a `ReentrantLock` is free,** and no task waits for the copy of a `Base.Condition`.
- **An own method can meet a copy that has not all its fields yet,** when the values hold each other in a circle. In Julia, a read of such a field throws an `UndefRefError`. Here it can end the run.
- **What the language does not show as fields ends the run,** such as an `IOBuffer`.

[Decision 303](../../design/architecture-decisions.md#303-deepcopy-copies-the-fields-of-a-struct-without-its-constructor) says how the library makes such a value.

## The time as a text

`strftime(format, time())` calls the function `wcsftime` of the C library, as Julia does, and `TmStruct(seconds)` calls `localtime_r`. The result depends on the time zone and on the language of the machine. So a call has an effect
outside of the program, and a kept test must declare `outside_effect` to make one. The text is empty when it has more than 127 characters, as in Julia.

## Days and moments

A program writes the names of the package `Dates` without the module, as `Date("2026-11-24")` and `DateTime(2026, 1, 31) + Month(1)`, because the language has no modules. The results, the texts and the messages of the errors are those of Julia. A `Date` is the
count of days from the last day before the year 1, and a `DateTime` is the count of milliseconds from the same start.

- **A period that ends on a day that does not exist** ends on the last day of the month: `Date(2026, 1, 31) + Month(1)` is `Date("2026-02-28")`.
- **`format` and the read of a text have nine codes.** The codes `U`, `e`, `E`, `I`, `p` and `n` of Julia are an error that names the codes that are there. So no such letter goes into a text as it is. The names of the months are English. The code `y` writes only the last digits of the year, and it keeps the sign of a negative one: the year -4 is `-0004` with `yyyy`, as in Julia since 1.14.0-rc2.
- **A form for many texts is a `DateFormat`:** `form = DateFormat("yyyy-mm-dd")`, and then `Date(text, form)`, `DateTime(text, form)` and `format(time, form)`. The program reads the text of the form one time. In Julia, the type has two parameters, as in
  `DateFormat{S,T}`. Here it has none, so write `DateFormat` as the type of an argument or of a field. Two forms with the same text are equal, as in Julia, but not the same object (`===`).
- **A `Date` with the code of an hour** is an `ArgumentError`. Julia throws a `MethodError` there.
- **Two periods with different units compare as counts,** as in Julia: `Week(1) == Day(7)` is `true`. A count of years or months and one of days have no order, so `Month(1) < Day(31)` is an `ArgumentError`, and `==` gives `true` for them only when both counts are 0. Julia throws a `MethodError` for the order.
- **A period that is too long for a comparison** is an `OverflowError`, as `Week(typemax(Int)) == Day(1)`. Julia throws an `InexactError`.
- **The print of an array of days, moments or periods shows the type,** as `Date[Date("2026-11-24")]` and `Hour[Hour(3)]`. Julia leaves the type out before the bracket.
- **`now()` depends on the clock and on the time zone of the machine,** so a kept test must declare `outside_effect` to call it.
- **What is missing:** the types `Time`, `Timestamp` and `CompoundPeriod`, the periods `Quarter`, `Microsecond` and `Nanosecond`, `dateformat"…"`, the language of a `DateFormat`, `today`, the arithmetic of two periods, ranges of days, the functions that round a time, a period or a time that is made from other periods, such as `Day(Week(1))` and `Date(Year(2026), Month(1))`, `typemin` and `typemax` of a time,
  and the other functions that find a day, such as `lastdayofmonth`.
- **`format` and `value` are common names.** A program with functions of these names for its own types calls its own ones, and the ones of the library stay beside them.

## The power of two floats

`x ^ 2.4` is a call of a method of `library/power.gl`. The language itself has the power only for a whole number as the exponent. The method follows `^(::Float64, ::Float64)` of Julia line by line: for a whole
exponent from -4,096 to 24,576 it multiplies, and for each other one it computes `exp(y * log(x))`, where the logarithm has two parts and about 68 bits.

- **The tables** are the two texts `LOG_TABLE` and `EXP_TABLE`, with 7 KB together. An entry has 64 bits in 13 digits. [PowerTest.jl](../../../test/PowerTest.jl) compares them with the tables of Julia.
- **Each `muladd` of Julia is an `fma` here.** Julia lets the compiler join a multiplication and an addition into one operation, and its compiler does this on each processor that has it. So `x ^ y` has the bits of
  Julia there, and the library has the same bits on each processor. Without the join, 51 of 40,000,000 random powers have another last bit.
- **`fma` is the function of the C library,** as `fmod` in `mod`. It is exact on each processor. An executable needs `libm.so.6` only when its program calls one of the two.
- **`x ^ 2.0` and `x ^ 2` can differ in the last bit,** as in Julia: `x ^ 2` is `x * x`, and `x ^ 2.0` also adds the error of the product. This is so only for results near the smallest numbers, below about 4e-292.
- **A negative base with an exponent that is not whole** throws the `DomainError` of Julia.
- **The time:** one power in a loop with 10,000,000 different bases needed 82 ns, and 17 ns in Julia. It calls `fma` 21 times and reads 39 digits of the tables.

## The logarithms and the power of 10

`log(x)`, `log10(x)` and `exp10(x)` follow the functions of Julia for a `Float64` line by line, and each result has the bits of Julia. An `Int` becomes a `Float64` first. They stand in `library/power.gl`, because both use `fma`, and `exp10` uses the table `EXP_TABLE`.

- **`log10`** has a table of its own, `LOG_STEP_TABLE`, with 3 KB: the logarithms of the 129 numbers from 1 to 2 in steps of 1/128. It throws the `DomainError` of Julia for a number below 0. `log10(0.0)` is `-Inf`.
- **`exp10`** gives `Inf` above 308.25 and 0 below -323.6, as in Julia. Between them, results below 2.2e-308 have fewer digits, and they are those of Julia too.
- **The comparison:** 66,000,000 results with stock Julia have no difference. The inputs were random bits, numbers near 1 and near each limit, whole powers of 10, whole numbers, and very small and very large numbers.
- **`log`** and `log10` are one function with another factor, as in Julia, so they share the table and the code for a number near 1.
- **What is missing:** `exp` and `exp2`, and each of these functions for a `Float32`.

## The types of the large numbers

Giulia has whole numbers with at most 64 bits. The library has the types of Julia for larger ones, so a program can name them, but no value has one of these types:

```julia
value isa Union{Int128,UInt128,BigInt}       # false for each value
BigInt <: Signed                             # true
tryparse(Int, "9223372036854775808")         # nothing
BigInt(5)                                    # an error
```

- **Each call that would make such a number stops,** so a program never gets a wrong number from it: `BigInt(x)`, `Int128(x)` and `UInt128(x)` with a number or a character, also when only the run knows the type of `x`, and `parse` and `tryparse` with one of these types. The message names the
  type and the value: `` `BigInt` is a type for numbers with more than 64 bits, which Giulia does not have, so it can not take 5 ``.
- **`tryparse` stops for each text,** also for one that is no number. Julia gives `nothing` for such a text.
- **The types have the place that they have in Julia:** `Int128` and `BigInt` are below `Signed`, and `UInt128` is below `Unsigned`. `isprimitivetype(Int128)` is `false`, and in Julia it is `true`.
- **What is missing:** `big(x)`, and a number in the text of a program with more than 64 bits.

## The digits and the next float

```julia
digits(123)                       # [3, 2, 1]
digits(5; base = 2, pad = 4)      # [1, 0, 1, 0]
digits(UInt8, 255; base = 16)     # UInt8[0x0f, 0x0f]
nextfloat(1.0)                    # 1.0000000000000002
prevfloat(1.0f0, 2)               # 0.9999999f0
```

- **The last digit stands first,** and zeros follow up to `pad` digits. The digits of a negative number are 0 or negative. With a base below 0 no digit is negative.
- **`base` and `pad` are of the type `Int`.** A base from -1 to 1 throws the `DomainError` of Julia, and a base whose digits are too large for the wanted type throws its `ArgumentError`.
- **The type before the number must be known at the edit,** as in `digits(UInt8, number)`. The run stops at a type that only the run knows. The number itself can have an open type.
- **`nextfloat(x, count)`** goes `count` floats up, and down for a count below 0. It ends at `Inf` and at `-Inf`, and a `NaN` stays a `NaN`.
- **What is missing:** `digits!`, and `nextfloat` of a `Float16`.

## The functions for arrays

The groups `library/array.gl`, `library/function.gl` and `library/order.gl` have the functions for arrays that the cells of the editor call:

```julia
function drop_reader!(readers::Vector{WeakRef}, reader)
    place = findfirst(entry -> entry.value === reader, readers)
    place === nothing && return false
    readers[place] = readers[length(readers)]
    resize!(readers, length(readers) - 1)
    return true
end
```

- **The type of the array can be open.** Each function has a type parameter for the items, so the run selects the method for `isempty(value)` with a `value::Any`. An array of an exact type makes the call faster.
- **`item in items` compares with `other == item`,** as Julia does. So it calls the `==` of the program for its structs, two values without such a method are equal when `===` says it, `1 in [1.0]` is `true`, and a `NaN` is
  in no array and in no tuple. The answer is always a `Bool`: [the run ends](#missing) where Julia gives `missing`. The type of `item` can be open too.
- **`sort!` keeps the places of two items that are equal in the order,** also with `rev = true`, as in Julia. How often it calls `lt` and `by` differs from Julia.
- **An argument with a type makes a closure faster:** `any((entry::Entry) -> entry.place > 3, entries)` takes no measurable time beside the loop. Without the type, each item gets a box.
- **`Vector{T}(items)` makes a new array of the type `Vector{T}`** from each list, as `Vector{Any}([1, 2])` and `Vector{Float64}(1:3)`. It changes each item to the type `T`, and throws a `MethodError` for an item that has no such value.
  `Vector{UInt8}(text)` has the bytes of a text.
  `Vector(items)` keeps the type of the items. `Vector{T}()` and `Vector()` are empty, and `Vector{T}(nothing, count)` has `nothing` in each place, as `Vector{T}(missing, count)` has `missing`.
- **`resize!` to a longer array makes places without an item,** as `Vector{T}(undef, count)` does. `isassigned` is `false` for such a place, and a read throws an `UndefRefError`. A number is 0 there, where Julia gives any bits: `resize!([7], 3)` is
  `[7, 0, 0]`. For a `Bool` this is `false`, and for a `Char` it is the character 0. A union of `nothing` or `missing` with such types has this value.
- **`resize!` to a shorter array also removes places without an item,** as in Julia, such as the end of `Vector{Any}(undef, 16)`.
- **`_unsetindex!(items, place)` takes the item out of a place,** so the array does not keep it alive. The place has no item then, as in a new array. An item that is only bits stays, as in Julia. The package OrderedCollections calls this function for
  each key that it deletes, and its `rehash!` leaves out the places without an item. Julia 1.14 gives the function the name `Base.unsetindex!`, which the library does not have.
- **`circshift(items, count)`** moves each item `count` places to the end, and the items that pass it start again at the first place: `circshift([1, 2, 3], 1)` is `[3, 1, 2]`. A count below 0 moves them to the start.
- **`permute!(items, places)`** puts the items in another order, as `items .= items[places]` in Julia: `permute!(["b", "a"], [2, 1])` is `["a", "b"]`. A place that the list does not have throws a `BoundsError`
  before an item moves. One place alone gives its item to all places, as in Julia, and each other wrong count of places throws a `DimensionMismatch`.
- **What is missing:** `checkbounds` with two places or with a list of the type `Bool`; and `findfirst` for a tuple, a set or a dictionary.

## The functions for each list

A type below `AbstractVector` with a `size` and a `getindex` is a list, as in Julia. The group `library/list.gl` gives it the other functions:

```julia
struct Steps <: AbstractVector{Int}
    last::Int
end
function size(steps::Steps)
    return (steps.last,)
end
function Base.getindex(steps::Steps, place::Int)::Int
    return 2 * place
end
function describe(steps::Steps)
    for step in steps
        step in [2, 4] || return string(steps, " ends with ", steps[end])        # [2, 4, 6] ends with 6
    end
    return "short"
end
```

- **`size` is a function of the library,** so a program writes its method without `Base.`. `length`, `getindex`, `iterate`, `copy`, `==`, `isequal` and `hash` are functions of the language, and their methods have `Base.`.
- **An own method of the program wins** against that of the library, because its type is below `AbstractVector`. An own `length` is enough in place of a `size`.
- **The language keeps its own arrays:** `length([1, 2])` calls no method of the library ([decision 234](../../design/architecture-decisions.md#234-a-method-can-take-an-abstract-type-of-the-arrays-and-the-language-keeps-its-own-arrays)).
- **Two lists with equal items are equal** and have one hash, also when one of them is an array.
- **The list has its exact type in the methods:** they have the form `f(items::A) where {A<:AbstractVector}`. The form `f(items::AbstractVector{T}) where {T}` gives the same results, and each call inside of it selects its method in the run.
  A pass of a loop then takes 116 to 138 ns in place of 8 ns.
- **A count has a type parameter too,** as in `zeros(count::C) where {C<:Integer}`. With `count::Integer`, the method knows the type of the count only in the run, and each call needs 121 instructions more.
- **What is missing:** `collect` of a tuple, and `axes` and an index with a list that is no range, as in `items[[1, 3]]`.

### An array of the kind of another one

`similar(items)` gives a new array without items. Its size and its item type are those of `items`:

```julia
similar([1, 2, 3])                  # a `Vector{Int}` with 3 places
similar(1:3, String)                # a `Vector{String}` with 3 places
similar(["a", "b"], 5)              # a `Vector{String}` with 5 places
similar(trues(3), Bool, 2, 4)       # a `BitMatrix` with 2 rows and 4 columns
```

- **The kind of the new array** is that of Julia: flags give flags for the type `Bool`, and each other array gives a `Vector` or a `Matrix`. A view gives what its whole array gives.
- **The sizes** are numbers of each type of whole numbers, or one tuple. Two sizes give a matrix. An array with three sizes is not in the library yet.
- **A place has no item:** a read throws an `UndefRefError`. A number is 0 there, where Julia gives any bits.
- **An own array type** gives its own kind with one method, `similar(items::Own, ::Type{T}, size::Tuple)`. The other forms call it.
- **The result of a view of a view** has the type `AbstractArray{T}` for the compiler, and a loop over it selects its methods in the run. So does a view of an array type of the program.

### Writes of many items

`copyto!` and `map!` write into an array that is there, and give this array:

```julia
items = [1, 2, 3, 4]
copyto!(items, 2, items, 1, 3)      # `[1, 1, 2, 3]`: from the place 1 on, 3 items go to the place 2 and behind it
map!(x -> 2x, items, items)         # `[2, 2, 4, 6]`
map!(-, items, items, [1, 1])       # `[1, 1, 4, 6]`: the loop ends with the shortest array
```

- **Both arrays can be the same one,** or a view of it. `copyto!` writes the items from before the call, and `map!` reads each item just before it writes its result.
- **The places and the count** of `copyto!` are numbers of each type of whole numbers. A wrong one throws the `BoundsError` or the `ArgumentError` of Julia before the first write. For two lists of flags, the error can name another place than in Julia.
- **A view in the call** costs a new list with the items, because the view can have the items of the other array.
- **What is missing:** `copyto!` of a place without an item, which throws an `UndefRefError` here and empties the other place in Julia, `copyto!` without the count, and `map!` with more than two arrays or with one.

## The ranges

A range is a list that holds only its ends. The group `library/range.gl` has the types of Julia for it, and the methods of the sign `:`:

```julia
function show_places(names::Vector{String})
    places = 2:length(names)                             # a UnitRange{Int}
    first(places) in places || return "nothing"
    return string(places, " ", names[places], reverse(eachindex(names)))
end
```

- **`first:last` is a `UnitRange{Int}`,** and `first:step:last` is a `StepRange{Int,Int}`. A range of characters, such as `'a':'e'`, is a `StepRange{Char,Int}`. `eachindex(items)` gives a `OneTo{Int}`, the places from 1. `UnitRange(1, 3)` and `StepRange(1, 2, 9)` make a range too. Julia has the name
  `Base.OneTo` for it, also in a print of the type.
- **The types above them are those of Julia:** `AbstractRange{T}`, `OrdinalRange{T,S}` and `AbstractUnitRange{T}`, below `AbstractVector{T}`. So a range has [the functions for each list](#the-functions-for-each-list).
- **`items[2:end]` makes a new array** with the items at these places, `text[2:end]` a new text, and a part of a range is a range. A place that the list does not have throws a `BoundsError` with the range. For an array and a range with
  a step, the error has the first place outside, as in Julia. An empty range fits each list.
- **`items[[1, 3, 3]]` makes a new array** with the items at these places, which can stand there two times and in each order. It first looks at all places, and a place outside of the list throws a `BoundsError` with the list of the places, as in Julia.
- **`text[end:-1:1]` and `(1, "a", 2.5)[2:end]`** read each place of the range. The tuple with these parts has the type `Tuple`, because only the run knows how many parts it has.
- **A loop over `first:last` with two values of the type `Int` makes no range,** and so does a loop over `eachindex` of an array. A loop over a range in a variable calls `iterate`.
- **`first:last` takes each type of whole numbers,** also `Bool`: `c in UInt8('A'):UInt8('Z')` tests a byte, and `UInt32(2):UInt32(5)` is a `UnitRange{UInt32}`. Two numbers of different types first get the type that their sum has, so `UInt32(2):5` is a
  `UnitRange{Int}`. A number that does not fit into this type throws an `InexactError`, as in `Int8(-1):UInt64(1)`.
- **An `Int` and a `UInt64` make no range.** The items are of the type `UInt64` in Julia, so write `UInt64(1):last` or `1:Int(last)`. This way each item of `1:count` is an `Int`, also when only the run knows the type of `count`, and the code of
  such a loop is fast.
- **A range with a step** has items of the type `Int` when one of its ends is an `Int` and the other one is a `Bool` or a whole number of at most 32 bits. So `5:-1:UInt32(3)` and `UInt8(1):2:9` are a `StepRange{Int,Int}`, as in Julia. The step is an `Int`.
- **The length of such a range and its places are of the type `Int`.** Julia gives the length of a range of `UInt64` as a `UInt64`. `sort`, `unique`, `reverse` and `view` give an array with the same items, where Julia gives a range.
- **`items[range]` and `text[range]`** take a range of each of these types but `Bool`, as in `bytes[UInt32(2):UInt32(5)]`.
- **`eachindex(text)`** gives the places where the characters of the text start, for a loop, `collect`, `length`, `first` and `last`.
- **`range`** takes the start, the stop, the step and the length: `range(3; length = 4)`, `range(3, 10; step = 2)`, `range(3; step = 2, length = 4)` and `range(; stop = 8, length = 3)`. Its result has the type of Julia. The type of the
  call is a `Union` of the possible ranges, because the keywords decide it. `range(1, 10; length = 4)` has items of the type `Float64`, as in Julia, also for whole numbers.
  The start and the stop can be a `Bool` or a whole number of at most 32 bits, both of one type or one of them an `Int`: `range(0x01, 0x09; length = 3)` is `1.0:4.0:9.0`.
- **What is missing:** a step of another type than `Int`, a range with a step whose two ends are no `Int` and no `Char`, `range` with a step or without a stop for other types than `Int` and `Float64`,
  `items[range] = others`, an array or an own list as the index of a tuple or of a text, an array of the type `Bool` as an index, and `view`. When only the run knows the types, such an index ends the run, and no `catch` takes this end.

## The ranges of `Float64`

`0.1:0.1:0.3` and `range(0, 1; length = 5)` are a `StepRangeLen` in the group `library/floatrange.gl`. It has the names, the fields and the prints of Julia, and each item has the bits of Julia:

```julia
function place_marks(first::Float64, last::Float64)::Vector{Float64}
    marks = range(first, last; length = 5)      # a StepRangeLen{Float64,Base.TwicePrecision{Float64},Base.TwicePrecision{Float64},Int64} in Julia
    return [mark * 2 for mark in marks]
end
```

- **An item is not `first + place * step` in numbers of the type `Float64`.** The third item of `0.1:0.1:0.3` is then 0.30000000000000004. Julia holds one item and the step with twice the precision, in a `TwicePrecision` with the fields `hi` and
  `lo`, and the item is the nearest `Float64` of the exact sum: 0.3.
- **The start and the step become quotients of small whole numbers** where such quotients exist, so 0.1 is 1 / 10. `range(first, last; length)` with whole numbers uses their exact quotient, for which it counts with 128 bits. The language has no
  such number, so three functions of the group count with two numbers of the type `UInt64`.
- **`1:2.5` and `1:2:7.5` have no method,** and Julia has them. Write `1.0:2.5`. So `1:count` with a `count` of an open type stays a range of the type `Int` ([the reason](../compiler/language.md#limits-of-today)).
- **`sum`, `in`, `==`, `reverse`, `step`, `first`, `last` and `items[2:5]`** have the results of Julia too. `sum` of such a range is the exact sum, and not the sum of its items one after the other.
- **An item needs a call:** 13 ns in a loop and 11 ns for `items[place]`, where Julia needs 3 ns, because Julia puts the code of the item into the loop. `collect(items)` makes an array for a loop that runs many times.
- **`sort`, `unique` and `view` of such a range** give an array or a list with the same items. Julia gives a range for each of the three.
- **What is missing:** `Float32` and `Float16`, `LinRange`, `logrange`, `range + range`, `extrema` of such a range, and the item type that `StepRangeLen{Float32}(…)` gives.

## The sum, the smallest item and the places

- **`sum` of floats has one order of its additions on each processor** ([decision 58](../../design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia)): rows of 8 floats, as Julia on a processor with AVX-512. Up to 15 floats it is the order of
  the list. Stock Julia gives another order in some processes on the same computer, so the last bits of a long sum can differ from it.
- **`sum(measure, items)`** adds one item after the other, and a list with more than 1,024 items in halves.
- **A sum of small whole numbers is an `Int`, or a `UInt64` for numbers without a sign,** so `sum(UInt8[200, 100])` is `UInt64(300)`. The first two numbers of a list decide this, and the first one of a tuple and of a rule, as in Julia: `sum(Any[UInt8(1), 2])` is an `Int`, and `sum((UInt8(1), 2))` is a `UInt64`. The sum of a range `first:last` comes from its start and its length, as in Julia. So `sum(1:n)` needs no loop, and `sum(0x01:0x03)` and `sum(x for x in 0x01:0x03)` are an `Int`.
- **A call without `init` has methods of its own:** `sum` of a `Vector`, of a range and of a matrix, `mapreduce` of a `Vector`, and `sum`, `maximum` and `minimum` of a generator. The value of `init` can have each type, so a method with this keyword needs the constructors of
  many types, and an executable with it is larger: 813 kB for `sum([3, 1, 2]; init = 10)`, and 497 kB for `sum([3, 1, 2])`. Both calls give the results of Julia.
- **The first item of a fold gets the type of the result, as in Julia:** `reduce(+, [true])` is the `Int` 1, and `reduce(*, ['a'])` is the `String` `"a"`. The same is true for `foldl`, `foldr` and `mapreduce` of each collection. With `init`, `init` is the first value.
- **The result of `sum` has the type `Any`,** because `init` can decide its type: `sum(Int[]; init = 0.5)` is `0.5`. Write the type where the code after it needs it: `sum(sizes)::Int`.
- **A call of `minimum` or `maximum` with `init` takes more time than one without it,** because the value of a keyword has an open type in the function. For a list with 1,000 numbers it takes more than 300 times the
  instructions. `max(maximum(sizes), 1)` is the fast form for a list with items.
- **`argmin` gives the first smallest item,** and a `NaN` is less than each other number, as in Julia.
- **`zeros` has a method for each type,** so a call with a type that only the run knows finds it too. `fill(0x0001, 3)` makes an array for each other value.
- **What is missing:** `argmin` and `argmax` of a dictionary; `argmax(items)` without a function.

## The order of values

```julia
sort(names)                                          # texts, by their bytes
sort(entries; by = entry -> (entry.size, entry.name))
places = sortperm(sizes; rev = true)
insert!(sizes, searchsortedfirst(sizes, size), size)
```

- **`isless` is the order of `sort` and of the others,** as in Julia. The language computes it for numbers and characters, and the library has
  [the methods](../compiler/language.md#the-own-methods-of-an-operation) for two texts, two symbols, two pairs, two tuples and two lists. The first parts that differ decide, and a list that is the start of the other one stands before it.
- **`a < b` of two tuples** compares the parts with `==` and `<`, and `isless` with `isequal` and `isless`. So `isless((1.0,), (NaN,))` is `true`, and `(1.0,) < (NaN,)` is `false`. For two texts, two symbols, two pairs and two lists, `<` is `isless`.
- **An own type** gets its order by its own `Base.isless`, also as a part of a tuple.
- **A list with a wrong order** gives the same place in `searchsortedfirst` and `searchsortedlast` as in Julia, because both look at the same items.
- **A sort by `isless` is the fastest,** also with `rev = true`: the compiler makes exact code for it. The functions of `lt` and `by` and another `order` are open values, so each comparison calls them with values in boxes. It needs 6 to 15 times the instructions.
  A sort of a `Vector` without a keyword also makes a smaller executable, because only such a sort needs no code for a call of each value.
- **`sort` of a range gives the range,** as in Julia. The keyword `alg` of `sort!`, `sort` and `sortperm` takes only `MergeSort`, and it changes nothing: each sort here keeps the places of two items that are equal in the order.

### The values that describe an order

```julia
sort(words; order = By(length, Reverse))             # the longest word first
places = sort([3, 1, 2]; order = Perm(Forward, sizes))   # places, by the sizes there

struct EvenFirst <: Ordering
end
function lt(order::EvenFirst, a::Int, b::Int)::Bool
    if iseven(a) == iseven(b)
        return a < b
    end
    return iseven(a)
end
```

- **`Forward` is the order of `isless`, and `Reverse` is its opposite.** `By(f)` compares the results of `f`, `Lt(f)` asks `f(a, b)`, and `Perm(order, items)` compares the items at two places. `By`, `Perm` and `ReverseOrdering` take another order in them.
- **`lt(order, a, b)`** says whether `a` stands before `b`. The functions that sort and search compare two items only with it, so a type below `Ordering` with a method of `lt` is an order of its own.
- **`ord(lt, by, rev, order)`** gives the order that these four keywords describe together. As in Julia, `lt` together with an `order` other than `Forward` and `Reverse` throws an `ErrorException`.
- **The opposite of a `By` or a `Perm` has a wide type,** `By` or `Perm`. Write `By(f, Reverse)` or `Perm(Reverse, items)`, which have an exact type. `issorted`, `searchsortedfirst` and `searchsortedlast` have exact code for an order with an exact type as their last argument.
- **`ord` and `reverse` take no order with a closure of the same method,** because they have no written result type. `By(x -> -x, Reverse)` and `ReverseOrdering(By(x -> -x))` work there.
- **`issorted`, `searchsortedfirst` and `searchsortedlast`** also take an order as their last argument, and the last two take the first and the last place before it.
- **These names are plain names of the library.** Julia has them in its module `Base.Order`. So a program with the library can not use one of them for a thing of its own
  ([decision 329](../../design/architecture-decisions.md#329-an-order-is-a-value-with-a-plain-name)).
- **What is missing:** `searchsorted`, `insorted`, `partialsort`, `partialsortperm`, `sortperm!`, `sortslices`, `sort` of a tuple, `sort` of a part of a list, and `issorted` of a value that is no list.

## One list from many values

- **`vcat(items, others)`** makes one new list from lists and other values, and `[items; others]` is [the same call](../compiler/language.md#a-joined-list). Each value that is no list is one item. The items have the type of Julia: `vcat([1], 2.5)` is `[1.0, 2.5]`, and
  `vcat(steps, FieldStep("name"))` is a `Vector{Step}` when the items of `steps` are steps. `vcat()` is `Any[]`. A method for an own type has the name `Base.vcat`, as in Julia.
- **`typed_vcat(T, items, others)`** is the same with the type `T` of the items, for `T[items; others]`. Julia has it as `Base.typed_vcat`.
- **`foldr(join, items; init = last)`** joins from the end: `join(items[1], join(items[2], last))`. The result of `foldl`, `foldr` and `reduce` is open. `init` can also be `nothing`.
- **`reduce` and `mapreduce` join a list with more than 1,024 items in halves** when the call has no `init`, as in Julia.
- **Each value that a loop takes** goes into `any`, `all`, `count`, `minimum`, `maximum`, `extrema`, `sum`, `prod`, `foldl`, `reduce` and `mapreduce`: a set, the keys and the values of a dictionary, the parts of `eachsplit`, a range, a rule, and a value of
  the program that has only a method of `iterate`. The items join from the first one to the last one. `eltype` of a value of the program is `Any` without a [method of its own](#what-a-collection-says-about-its-items), so `sum` of such a value without items throws a `MethodError`, as in Julia.
- **A list, a set, a text or the values of a dictionary without items** give the value of Julia: `reduce(+, Int[])` is 0, `foldl(*, Float64[])` is 1.0, `&` gives `true`, `|` gives `false`, and `*` of texts and characters gives the empty text. `mapreduce` does
  this only with `identity`, `abs` and `abs2` as its function. Each other call throws the `ArgumentError` of Julia. A program can add methods to `reduce_empty` and `mapreduce_empty`, which give these values.
- **A type is a function here,** as in Julia: `foldr(Path, steps; init = nothing)`, `sum(Float64, items)` and `"a" |> Label`. `withenv`, `lock`, `acquire`, `timedwait` and `accept` take only a function, and Julia takes a type there too.
  `Bool` can not stand there, because the language has no `Bool(x)`.
- **What is missing:** a matrix as a part of a `vcat` with more than three parts, or with a part that is no list and no matrix; `foldr` for a set or a dictionary; and the empty text for a join of the parts of `eachsplit` when there is no part, which is a `MethodError` here.

## A function from functions

`!test` gives the opposite of a test, as in `filter(!isempty, names)`, and `f ∘ g` gives `f(g(value))`. Each one takes one or two values.

- **`f ∘ g` is a `ComposedFunction`** with the fields `outer` and `inner`, as in Julia. The result of its call is open, because `f` can be a closure of the caller. So write its type, as in `(f ∘ g)(value)::Int`.
- **`!test` is an `OppositeFunction`,** and its result is a `Bool`. It costs about 2 ns for a call, and a `ComposedFunction` with `!` costs 34 ns, because each open result needs a box. `!(!test)` is `test` again.
- **Their text is that of Julia:** `uppercase ∘ first`, `(-) ∘ sin`, `!isnan` and `!(cos ∘ !sin)`. The methods of `show` are in the group `library/operator.gl`, because an operator gets parentheses.

A function of the language that is no value, such as `string`, needs a closure: `(text -> string(text)) ∘ uppercase`.

## The rules without brackets

The language makes a call from [a rule without brackets](../compiler/language.md#a-rule-without-brackets), and the group `library/generator.gl` has the methods and the structs of Julia for it:

| The rule | The value |
| --- | --- |
| `(f(x) for x in items)` | `Generator` with the function `f` and the list `iter` |
| `(f(x) for x in items if test(x))` | a `Generator` whose list is a `Filter` with the function `flt` and the list `itr` |
| `(f(x, y) for x in items for y in x)` | `Flatten` of a `Generator` that gives a `Generator` for each `x` |

- **The functions stop as those of Julia do:** `any`, `all` and `in` at the first item that gives the answer, `first` after one item, and `isempty` of a rule with an `if` after the first item that stays. Each item is computed one time
  for each loop.
- **`sum(rule; init = 0)` begins with `init`,** and it is the sum of no items. The same is true for `prod`, `minimum`, `maximum`, `foldl` and `reduce`.
- **`Dict(rule)` takes pairs, and tuples with two parts.** When a later key or value does not fit the types of the entries before it, the dictionary gets the nearest types above all of them, as in Julia.
- **The result has the type `Any`, `Vector`, `Set` or `Dict` for the compiler,** and the value has its exact type. A method that gives a closure of its own to another one needs a written result type there, so write the type where the
  code after it needs it: `sum(x * x for x in items)::Int`.
- **The sum of no items** is a zero when no function of the rule changes the items, as in `sum(x for x in numbers if x > 1)`, or when `init` gives it. Else the function throws an `ArgumentError`, as in Julia. Julia has a second
  text for this exception when it does not know the type of the items, as in `sum(take((f(x) for x in items), 2))`, and here all of them have one text.
- **`last(rule)` calls the function of the rule only for the last item.** With an `if`, the loop goes through all items, and Julia goes from the last one back to the first one that stays. So this call
  also takes a rule over a `take` or a `drop`, for which Julia has no method.
- **What differs from Julia:** a generator with a function has the type `Generator{I,F}` without the name `Base` in front of it.
- **What takes a rule too, because it takes each value with a loop:** `join`, `foreach`, `append!`, `union!`, `merge!`, `Set{T}(rule)`, `Dict{K,V}(rule)`, `IdSet{T}(rule)` and `IdDict{K,V}(rule)`.
- **`Tuple(rule)` and `f(rule...)`** are forms of the [language](../compiler/language.md#a-rule-without-brackets). `max(rule...)` and `min(rule...)` take two or three numbers, because the library has no `max` for more of them. Use `maximum(rule)`.
- **What is missing:** the value that `reduce(+, rule)`, `foldl(*, rule)`, `mapreduce(abs, +, rule)` and `sum(abs, rule)` have in Julia for a rule without items, which is an `ArgumentError` here when the call has no `init`; `allequal`,
  `IdDict(rule)`, and `length` of a rule with two `for`.

## The functions for collections, and `something`

The JSON window of the editor calls more functions for arrays and tuples. They stand in `library/array.gl` and `library/function.gl`, and `something` stands in `library/some.gl`:

```julia
function find_name(names::Vector{Symbol}, name::Symbol)
    return something(findfirst(==(name), names), length(names) + 1)
end
function add_steps!(path::Vector{Any}, steps::Vector{Any})
    append!(path, steps)
    path[1] === nothing && return reverse(path)
    return path
end
```

- **A tuple works too** for `first`, `last`, `reverse`, `argmax` and the items that `append!` adds. The type of the array and of the tuple can be open: the run then selects the method.
- **`name in (:left, :right)`, `any` and `all` take a tuple,** also one with names, of which the values count and not the names. The compiler makes the code for the type of the tuple. So a number in three
  numbers needs 1.3 ns, and a text in two texts 2.6 ns. A symbol in the text needs 5 ns, because [the run searches its record](../compiler/machine-code.md#symbols) at each evaluation. With a value or a
  tuple of an open type, the run selects the method and each comparison, and the call needs 90 to 120 ns.
- **`any` and `all` stop at the first item that gives the answer,** and a test that gives no `Bool` throws a `TypeError`, as in Julia.
- **`append!` changes nothing when an item of a tuple does not fit** the type of the array. When an item of an array does not fit, the items before it stay in the array. Both are as in Julia.
- **`prepend!` reads the whole collection before the first change,** so `prepend!(items, items)` works. It then puts the items in from the last to the first. When an item does not fit, the items behind it
  stay in the array, and an item of a tuple that does not fit changes nothing. Both are as in Julia.
- **`filter!`, `append!` and `pushfirst!` change the array while they read it** in the order of Julia, so a test that throws, `append!(items, items)` and a loop that reads the array give what Julia gives.
- **`==(x)` gives a `Fix2`,** as in Julia: a struct with the function `f` and the second value `x`, and `test isa Function` is `true` for it. A call needs 1 ns. The five other comparisons and `isequal` do the same.
  `in(items)` is such a function too, as in `any(in(names), words)`, and so is `∉(items)`. It also takes [a rule without brackets](#the-rules-without-brackets), as in `filter(in(2x for x in sizes), widths)`, and `isequal(action)` takes a closure of the method that calls it.
  `Fix1(f, x)` holds the first value of the call. A program writes both names without `Base`, and `test isa Fix2` asks for the type.
- **`prevpow` counts with whole numbers.** Julia uses a logarithm for each base but 2, so `prevpow(8, typemax(Int))` is negative there. The one of the library gives the right power, 8^20.
- **Two `Some` are equal** when their values are equal, by `==` or by `isequal`. So `Some([1])` and `Some([1.0])` are equal, and are one key of a dictionary.
- **`something(value, other)` gives a value of the type `Any`** when the type of `value` is a union or open, because the run selects the method. Write the type where the code after it needs it:
  `something(role.weight, 400)::Int`.
- **`isnothing(value)` gives a `Bool`, and the compiler knows no more about `value` behind it.** Use it as a function, as in `any(isnothing, items)`. For a test, write `value === nothing`, which
  [gives the type](../compiler/language.md#the-type-of-a-variable) of `value` in the code after it.

What differs from Julia, and what is missing:

- **`pushfirst!` moves each item by one place** for each call, so its time grows with the length of the array. Julia keeps free places before the first item. For many items, use `push!` and `reverse`.
- **`append!` of an array that has a place without a value** throws an `UndefRefError`. Julia copies the place.
- **Missing:** `push!` of an array with more than one item, `something` with more than four values, and all these functions but `append!` and `prepend!` for a
  range, a set or a dictionary.

## `missing`

[`missing`](../compiler/language.md#missing-a-value-that-is-not-known) is a constant of `library/missing.gl`, and these functions ask for it:

- **`ismissing(value)`** is `value === missing`.
- **`coalesce(value, other)`** gives the first value that is not `missing`. For a value of a union, the run selects the method, so the result has an open type: write `coalesce(size, 400)::Int` where a function needs the type.
- **`nonmissingtype(T)`** gives the type without `Missing`: `Int` for `Union{Missing,Int}`, and `Union{}` for `Missing`.
- **`skipmissing(items)`** gives the items of a list that are not `missing`, for a loop, for `collect`, for `eltype` and for `isempty`. It makes no new list, and an item of a loop over a `Vector{Union{Missing,Int}}` has the type `Int`.
  `skipmissing(items)[3]` is the item at the place 3 of `items`, and it throws a `MissingException` when this item is `missing`.
- **`min`, `max`, `minimum`, `maximum` and `extrema`** give `missing` in Julia when one of two different values is `missing`, so [the run ends](../compiler/language.md#missing-a-value-that-is-not-known). `argmin` gives the place of the first `missing`, as in Julia.
- **What is missing:** `in` and `==(x)` where Julia gives `missing`: `2 in [1, missing]`, `missing in [1]` and `any(==(2), [1, missing])` stop the run with an error that names `==`, and `1 in [1, missing]` is `true`;
  `skipmissing` of a tuple, a set or a dictionary, `sum`, `minimum`, `maximum`, `keys` and `eachindex` of a `skipmissing`, and `coalesce` with more than four values.

## The methods of `convert`

A place with a type calls [`convert`](../compiler/language.md#an-own-method-of-convert) for a value that has another type. The library has the methods of Julia for its own types. So a field `sizes::Vector{Float64}`
takes `[1, 2]`, and a field `names::Dict{String,Any}` takes a `Dict{String,Int}`. The call `convert(Vector{Float64}, [1, 2])` gives the same value.

| The type of the place | Takes | The new value |
| --- | --- | --- |
| `Vector{T}` | each other list | a new array. Each item changes into `T`. |
| `AbstractVector{T}` | a list with another type of items | a new `Vector{T}` |
| `UnitRange{Int}` | `Base.OneTo(3)` | `1:3` |
| `StepRange{Int,Int}` | `1:3` and `Base.OneTo(3)` | `1:1:3` |
| `Dict{K,V}`, `IdDict{K,V}` | each other dictionary | a new dictionary. Two keys that become equal throw an error, as in Julia. |
| `Set{T}`, `IdSet{T}` | each other set | a new set |
| `Pair{A,B}`, `Some{T}` | another pair, another `Some` | a value whose parts change into the types of the place |
| `Tuple{A,B}`, `Tuple{A,B,C}` | a tuple with as many parts | a tuple whose parts change |
| `String` | a `SubString{String}` | a copy of the bytes |
| `SubString{String}` | a `String` | a part that is the whole text |

- **A value that has the type of the place comes back itself.** So a change of the array in the field changes the array that the program gave.
- **Each other value is a copy.** A later `push!` into `[1, 2]` does not change the `Vector{Float64}` of the field.
- **The parts of a tuple can have types that only the run knows.** `Tuple{Float64,Float64}[get_centre(box)]` takes the tuple of a function whose argument `box` has no type.
- **A part of a list can call a method too:** a `Vector{Radius}` takes `[1, 2]` when the program has a method `convert(::Type{Radius}, value::Real)`.
- **What is missing:** a method for a tuple with more than three parts and for a tuple with names, whose parts [change only without a method](../compiler/language.md#two-kinds-of-numbers), and `Type{T}` with a free part, such as `convert(Vector, 1:3)`.

## Pairs

`name => 3` is a `Pair{String,Int}` with the fields `first` and `second`. The language takes a pair apart in `a, b = pair` and in `for (a, b) in pairs` ([language.md](../compiler/language.md#pairs)). A loop over one pair gives its two values.

- **Two pairs are equal** when their first values and their second values are equal, by `==` or by `isequal`. So `1 => 2` and `1.0 => 2.0` are equal, and have one `hash`.
- **The first values decide the order,** and the second values decide it when the first ones are equal. `sort!(pairs)` works when both values have [an order](#the-order-of-values).
- **The print** is that of Julia: `1 => 2`, `Pair{Any, Int64}(1, 2)` for a pair with an open type, and `(1 => 2) => 3` for a pair as the first value.
- **`pair[1]` and `pair[2]`** are the two values, and `collect(pair)` is an array with them.
- **What is missing:** `length(pair)` and `reverse(pair)`.

## The sets

A `Set{T}` and an `IdSet{T}` hold keys of the type `T`, each one time. In a `Set`, two keys are the same one when `isequal` says it, and in an `IdSet` when `===` says it. The cells of the editor use an `IdSet` to find a cell that stands in a list two times:

```julia
function drop_repeats(cells::Vector{AbstractCell})::Vector{AbstractCell}
    seen = IdSet{AbstractCell}()
    first_ones = AbstractCell[]
    for cell in cells
        if !(cell in seen)
            push!(seen, cell)
            push!(first_ones, cell)
        end
    end
    return first_ones
end
```

- **The keys stand in the order in which the program put them in.** A key that a program removes and puts in again goes to the end. The `Set` of Julia has another order, so a program for both must not use it.
- **A loop can remove keys,** also the one of its step, and it sees each key that stays one time. After a new key, the next step of the loop throws an `ErrorException`, and Julia goes on with a wrong list there
  ([decision 224](../../design/architecture-decisions.md#224-a-dictionary-holds-two-lists-and-the-index-of-the-sets-and-a-loop-ends-at-a-new-key)).
- **A key of a `Set` needs a `hash` that agrees with its `isequal`.** The language gives it to each struct without an own `==` and an own `isequal`. A struct with one of them needs its own `hash`. Without it, an edit gives a warning when it knows the type of the key, and the first use of the key throws a `MethodError`
  ([language.md](../compiler/language.md#a-key-isequal-and-hash)).
- **In an `IdSet`, an object that can change is a key of its own,** also when another object has equal fields. Two numbers, texts or structs that can not change are one key when they have the same type and contents: `1` and `1.0` are two keys, a `NaN` is one,
  and `0.0` and `-0.0` are two. An `IdSet` never calls an own method.
- **A key of another type:** a `Set{Float64}` changes a number into its type, as an array does, and throws a `TypeError` when the new key is not `isequal` to the old one. An `IdSet` throws it for each key of another type. Both stay as they were, and so do
  a `Dict` and an `IdDict`. The field `func` of this exception is `Symbol("dict key")`, as in Julia.
- **Two sets are equal** when they have the same keys, in any order. The types of their keys can differ. `hash` gives two equal sets one number.
- **A key can be a struct with a field of an open type,** such as `struct Opt a::Union{Nothing,Int} end`. The search compares it with `===`, and the run process compares these fields
  ([decision 108](../../design/architecture-decisions.md#108--with-two-values-of-open-types-compares-them-by-the-descriptions-of-their-types)).
- **A new set from two collections can hold the items of both.** `union`, `symdiff` and `intersect` give it the type that `promote_type` finds for the two types: `union(Set([1, 2]), [2.5])` is a `Set{Float64}`, and with `["a"]` it is a `Set{Any}`.
  The keys of an `IdSet` stay as they are, so its type is the nearest one above both: `IdSet{Real}` for `Int` and `Float64`. `setdiff` and the functions with a `!` keep the type of the first set.
- **`intersect(items, others)`** gives a set when a set stands first. Its keys come from the first set when the second collection is a larger set, dictionary or range, and else from the second collection, as in Julia. Without a set first, it takes a list or a tuple first, and a set, a list or a tuple second. The items of a tuple must then have one type, and it must have at least one item. The result is a `Vector` with the items of the first one that stand in the other one too, each one time and in the order of the first one.
  Its items have the type that [`vcat`](#one-list-from-many-values) gives. Two values `1:9` and `3:12` give the range `3:9`. Two ranges with steps have no method yet, and the run stops. An empty tuple and a
  tuple with items of different types have no method either.
- **The hash of an `IdSet` comes from `objectid`.** So a method that uses a set of objects can not declare `same_result`, because an object can have another number in each run.
- **A set shows itself** as `Set([1, 2])` and `IdSet{Int64}([1, 2])`. Julia shows the fields of an `IdSet`.
- **`Set(items)` takes each collection with a loop,** as `Set("abc")`, `Set(1 => 2)` and `Set((1, "a"))`. The type of its keys is that of the items of the collection. For a collection that does not tell it, such as a tuple, it is the nearest type above the items.
- **A program can add a constructor,** such as `function Set(basket::Basket)`, and in the same way one for a dictionary.
- **`in!(key, set)`** says whether the set has the key, and puts it in when it does not. A `Set` changes a number into its type and does not compare it with the old one, as in Julia: `in!(0.1, Set{Float32}())` puts `0.1f0` in.
- **`union` of lists** is a `Vector` with each item one time, in the order of the lists. Its items have the type that `vcat` gives. `union` of two `Base.OneTo` is a `Vector`, where Julia gives a `Base.OneTo`.
- **`sizehint!(set, count)`** gives the set back and changes nothing, because its lists grow by two times when they are full. For an `IdSet` it gives `nothing`, as in Julia.
- **`isdisjoint(first, second)`** takes each collection with a `length` and an `in`. The `in` of each collection must take the items of the other one: the number in `isdisjoint("ab", [1])` is [a form that Giulia does not have yet](../compiler/language.md#a-form-that-giulia-does-not-have-yet), and Julia gives `true` there.
- **What is missing:** `union` of three values with a set among them, and `first(set)`.

## The dictionaries

A `Dict{K,V}` finds a value by its key with `isequal`, and an `IdDict{K,V}` with `===`:

```julia
function count_words(words::Vector{String})::Dict{String,Int}
    counts = Dict{String,Int}()
    for word in words
        counts[word] = get(counts, word, 0) + 1
    end
    for (word, count) in counts
        if count == 1
            delete!(counts, word)                   # a loop can remove entries
        end
    end
    return counts
end
```

- **The order is that of the first `dictionary[key] = value` of each key.** A new value keeps the place of its key. The rules for a loop, for the keys and for a key of another type are those of [the sets](#the-sets): a `Dict` follows a `Set`, and an `IdDict` an `IdSet`.
- **`dictionary[key]` without the key** throws a `KeyError`, as in Julia. `get(dictionary, key, default)` and `get(make, dictionary, key)` give a value for this case, and `get!` also puts it in.
  `get!(make, dictionary, key)` looks for the key again after the call of `make`, because `make` can change the dictionary.
- **`get(dictionary, key, default)` has the type of the values with that of the default.** So `tile = get(tiles, key, nothing)` has the type `Union{Nothing,Tile}`, and `tile` is a `Tile` after `if tile === nothing` … `tile = Tile(7)` … `end`.
  Two types that do not join, such as `Int` and `String`, give `Any`. A variable with such a value takes no value of a third type, as each other variable. The default can not be a `Val`.
  A function as the default, such as `get(actions, key, x -> x)`, gives `Any`. For a variable that takes values of any type, and for a `Val`, write the default as a function without arguments:
  `count = get(() -> 0, counts, key)` has the type `Any`.
- **`get` also takes [a list, a matrix, a tuple and a tuple with names](#a-default-for-a-part-that-is-not-there),** with a place or a name in the place of the key. As for a dictionary, the value that makes the default can be a type:
  `get(Measure, options, :measure)` calls `Measure()` when `options` has no part `measure`.
- **An exception in an own `hash` or `isequal`** leaves the dictionary as it was.
- **`keys(dictionary)` and `values(dictionary)`** are looks at the dictionary and no copies. `keys` is a set, so `union(keys(a), keys(b))` works. `collect` gives an array.
- **A dictionary with entries:** `Dict(:width => 1, :title => "x")` has two entries and is a `Dict{Symbol,Any}`, as in Julia ([decision 318](../../design/architecture-decisions.md#318-a-dictionary-from-pairs-of-different-types-has-the-types-of-a-list-from-a-rule)).
  - **The types of the keys and of the values are the nearest types above them all,** as for [a list from a rule](../compiler/language.md#a-list-from-a-rule). `Dict(1 => 2, 1.5 => 3)` is a `Dict{Real,Int}`, and no number changes. The array `[1 => 2, 1.5 => 3]` changes the `1` into `1.0`, so `Dict([1 => 2, 1.5 => 3])` is a `Dict{Float64,Int}`.
  - **The compiler knows the type for pairs of one type.** For other pairs it knows only `Dict`, and a call with the dictionary selects its method in the run. `Dict{Symbol,Any}(:width => 1, :title => "x")` says the type to the compiler.
  - **An `IdDict` has the type of the keys only when all pairs have it,** and in the same way that of the values. `IdDict(1 => 2, 1.5 => 3)` is an `IdDict{Any,Int}`, as in Julia.
- **A dictionary from a list:** `Dict(pairs)` takes an array of pairs or of tuples with two parts, a tuple of pairs, or another dictionary, and `Dict{K,V}(pairs)` also each other value with a loop that gives pairs. The entries of an `Any[]` can be pairs, tuples and arrays with two parts.
  In a function with `pairs::Pair...`, write `Dict(pairs)` and not `Dict(pairs...)`, which is an error of the edit when only the run knows the count of the pairs.
  From a dictionary of the same type it makes a copy and hashes no key again, also when only the run knows the type. The sets have the same rule.
- **Two dictionaries are equal** when they have the same keys with equal values, in any order. A `Dict` and an `IdDict` are never equal, as in Julia.
- **A program can write its own dictionary,** a struct below `AbstractDict{K,V}` with own methods of `length`, `iterate` and `get(dictionary, key, default)`, as in Julia.
  - **`length` and `iterate` are enough** for `keys`, `values`, `pairs`, `collect`, `isempty`, `filter` and each loop. `filter` gives a `Dict`.
  - **`get` is also necessary** for `dictionary[key]`, `haskey`, `key in keys(dictionary)`, `entry in dictionary` and `==`.
  - **It equals each other dictionary with the same entries,** also a `Dict`, and it has the same hash. `==` looks up each entry of the first dictionary with the `get` of the second one. `isequal` is `true` at once for two values that are `===`.
- **An own set** is a struct below `AbstractSet{T}` with `length`, `iterate` and `in`. It has `isempty`, `collect`, `Set(set)`, `union`, `issubset`, `==` and `hash`.
- **What an own dictionary and an own set do not have yet:** `copy`, `merge`, `first(dictionary)`, `keytype` and `valtype`. The keys and the values of each dictionary have no `first`. The checker refuses each of these calls.
  An own dictionary prints as a struct, and Julia prints its entries.
- **The code of a dictionary is exact** when the compiler knows its type. When only the run knows it, the general code works in the same way and needs more time.
  A key and a value can be tuples there too, as in `sizes[("a", 14)] = value` with `value::Any`. An own function such as `find_place(items::Vector{T}, item::T)` takes no tuple of an open type yet, because its
  header compares the tuple with `T`.
- **A key or a value that a program removes** can stay in the memory until a new key closes the gaps of the lists, or until the dictionary is empty. `empty!` keeps nothing.
- **`sizehint!(dictionary, count)`** gives the dictionary back and changes nothing, because its lists grow by two times when they are full.
- **What is missing:** `IdDict(pairs)` with an array or a tuple and without written types; `WeakKeyDict`; `mapvalues` and `findfirst` over a dictionary; `mergewith!`.

### The items of a list as entries

`pairs(items)` of a list, of a tuple or of a tuple with names gives a `Pairs`, which is a dictionary with the places or the names as its keys. It reads the collection and makes no copy:

```julia
for (name, value) in pairs((width = 3, height = 4))      # :width => 3, :height => 4
    println(name, " ", value)
end
```

`Pairs` takes the functions for a dictionary, such as `keys`, `values`, `length`, `haskey`, `get`, `first` and `==`. `pairs(dictionary)` is the dictionary, as in Julia.

- **What differs from Julia:** the keys of a list are a `OneTo{Int64}`, and a `LinearIndices` in Julia. Only the name of the type shows it, as in `string(pairs([1, 2]))`.

## `Ref`

A `Ref{T}` holds one value of the type `T`, which can change. A program uses it for a value that a closure or another method changes, and for a value that C reads or writes:

```julia
width = Ref{Cint}(0)
height = Ref{Cint}(0)
ccall((:SDL_GetWindowSize, SDL), Cvoid, (Ptr{Cvoid}, Ptr{Cint}, Ptr{Cint}), window, width, height)
width[] + height[]                           # what C wrote
```

- **It is ordinary code:** a struct with one field, its two ways to make one, and three methods. Only the call of C is a rule of the compiler ([language.md](../compiler/language.md)), and it knows the struct by its name and its form.
  So a rename of `Ref` gives an error at each call of C that takes one.
- **`Ref{T}()` starts with zeros** when `T` is a type of numbers, an address, or a struct with only such fields. In Julia its bytes can be of any value. For another type, such as `String`,
  it is empty until the first write, as [a field without a value](../compiler/language.md#a-field-without-a-value): `isassigned(reference)` is `false`, and a read throws an `UndefRefError`.
- **A place can take a function of the method**, as in `later[] = () -> length(text)` with `later = Ref{Any}(nothing)`. The method `setindex!` of `Ref` says its result, the `Ref` itself, so the
  compiler knows the result for such a function too.
- **What is missing:** `Ref(values, 2)`, the `Ref` of an element of an array, and `Ref` as an abstract type with structs of the program below it.

## A name of a module

`GlobalRef(mod, name)` holds a module and a name in it. The code that the parser of Julia makes has such a value where it calls a macro of `Core`:

```julia
reference = GlobalRef(mod, Symbol("@doc"))
reference.name == Symbol("@doc")             # true
reference == GlobalRef(mod, Symbol("@doc"))  # true
string(reference)                            # Core.var"@doc"
repr(GlobalRef(mod, :+))                     # :(Core.:+)
```

- **Two of them are equal** when their modules are the same value and their names are the same, as in Julia. Equal ones have the same hash.
- **The print is that of Julia,** also for a name that is an operator or a word of the language, such as `Core.:(==)` and `Core.var"if"`.
- **The field `mod` takes each value,** because the library has no type for a module. A program gives a value of its own there, and the print of this value is the text before the point.

## A list that is no tuple

`svec(a, b)` makes a `SimpleVector`, the list that Julia uses inside its own code. It can not change, and it is no tuple and no array:

```julia
parts = svec(nothing, 3)
length(parts)                                # 2
parts[2]                                     # 3
parts == svec(nothing, 3)                    # true
parts == (nothing, 3)                        # false
string(parts)                                # svec(nothing, 3)
```

- **An item can have each type,** so the type of `parts[2]` is `Any`. `parts[1:1]` is a new `SimpleVector`.
- **Two lists are equal** when they have the same length and each item is `==` to the one at the same place.
- **`a, b = parts`** takes the first items, also when only the run knows that the value is such a list.
- **What is missing:** `first`, `last`, `map` and `in` with such a list. Julia has the name `svec` only in its module `Core`, and prints the type as `Core.SimpleVector`.

## The tasks

The groups `library/task.gl` and `library/channel.gl` have what tasks use to wait for each other, and `library/asyncmap.gl` has [a function for a whole list](#a-list-in-many-tasks). Each part is ordinary code on `Base.Condition`, the list of tasks that [the language](../compiler/language.md#tasks) has:

```julia
function add_all(names::Vector{String}, owned::ReentrantLock, added::Event)
    for name in names
        lock(owned) do
            write_name(name)                     # no other task that takes the lock is here
        end
    end
    notify(added)                                # each `wait(added)` goes on
end
```

- **The order is that of Julia with one thread.** A task that wants a lock first lets the other tasks run 40 times, and then it waits in the list. So the task that gets the lock is the same one as in Julia, and a
  comparison of random programs shows it.
- **Some names differ,** because a definition has no module: `LockedCondition` is `Threads.Condition`, `Event` is `Base.Event`, and `Lockable`, `Semaphore`, `acquire` and `release` are those of `Base`. A program that has a struct `Event` of its own keeps it beside the one of the library.
- **An exception from outside** (`schedule(task, exception; error = true)`) ends the wait for a lock, for an event or for a timer. A task that waits for a condition takes its lock again before it gets the exception.
  A stop by a person does the same, and a lock that `lock(owned) do` took always goes back.
- **A timer has a task of its own,** which starts at its first time. The time counts from the moment when the program makes the timer, so late timers call their functions in the order of their times, as in Julia. So a run with an open timer is no run in which each task waits. `close(timer)` ends the waits for it with an `EOFError`, and lets the other tasks run, as in Julia.
  The function of a timer runs in one more task, and an exception in it is one line on the standard error.
- **A channel holds values of each type.** So `take!(channel)` has the type `Any`, and a program writes `take!(channel)::Int`. `Channel{T}` comes with the type parameters. A channel has no lock, because its functions stop
  only where they wait.
- **What is missing:** the keyword `first` of `wait(condition)`, `trylock(action, owned)`, `lock` of a timer or of a channel, `Channel(f)` with the function of a task, `for value in channel`, `isfull`, and `push!`, `popfirst!`
  and `empty!` of a channel.

### A value with its lock

A `Lockable` keeps a value together with the lock that protects it:

```julia
function count_word!(counts::Lockable{Dict{String,Int},ReentrantLock}, word::String)
    lock(counts) do items                        # `items` is the dictionary
        items[word] = get(items, word, 0) + 1
    end
end

counts = Lockable(Dict{String,Int}())            # with a new lock
```

- **`lock(action, counts)`** gives the value to the function and returns its result. The lock goes back also after an exception.
- **`counts[]`** is the value for the task that has the lock, as between `lock(counts)` and `unlock(counts)`. In each other task, it throws a `ConcurrencyViolationError`.
- **A constant can not hold a value that changes,** also not with a lock ([constants](../compiler/language.md#constants)), and `NAME[]` of a constant is an empty list. So give the `Lockable` to the functions that need it.
- **What is missing:** a lock of another type than `ReentrantLock`. Write `lock(counts) do items` for `@lock counts …`.

### Permits

A `Semaphore` limits how many tasks do something at the same time. Each task takes a permit before its work and gives it back at the end:

```julia
function answer_all(server::TCPServer, limit::Int)
    permits = Semaphore(limit)
    while isopen(server)
        acquire(permits)                         # waits while `limit` connections are open
        connection = accept(server)
        @async try
            answer(connection)
        finally
            release(permits)
        end
    end
end
```

- **`acquire(action, semaphore)`** calls a function while the task has a permit, and gives the permit back also after an exception. Its result is that of the function.
- **Any task can give a permit back.** The semaphore does not know which task took it. A `release` without an `acquire` before it is an error.
- **A task that takes two permits of one semaphore** can wait for itself, because each `acquire` takes one more. A `ReentrantLock` knows its task, and a semaphore does not.
- **What is missing:** a limit of another type than `Int`, and the macro `Base.@acquire`.

### A list in many tasks

`asyncmap(f, items; ntasks)` calls a function for each item of a list, and gives the results in the order of the items. While one call waits, for example for a program, the others go on:

```julia
function read_versions(names::Vector{String})::Vector{String}
    return asyncmap(names; ntasks = 8) do name
        return readchomp(`$name --version`)         # at most 8 programs run at the same time
    end
end
```

- **At most `ntasks` calls run at the same time.** Without it, or with 0, there is a task for each item, and at most 100 tasks. The order in which the calls start is that of Julia.
- **The type of the list comes from the results,** as for [a list from a rule](../compiler/language.md#a-list-from-a-rule). The compiler knows only that it is a `Vector`, so write the type where the program uses it, as above. An empty list gives an `Any[]`.
  In an instance, the text of the program must name the type of the list, such as `Vector{Nothing}` for a function that gives `nothing`. Otherwise the request stops.
- **An exception of the function comes out as a `CapturedException`** with the exception in `ex`. The tasks then take no more items. Calls that wait go on after the exception, as in Julia, so a request of an instance that catches it must give them time to end.
- **The function must not change the length of the list.** Otherwise the call ends with an `ArgumentError`. Julia throws a `DimensionMismatch`, which the library does not have.
- **What is missing:** more than one list, a tuple, a text or a set as the items, a function for `ntasks`, `batch_size`, and `asyncmap!`.

### The storage of a task

`task_local_storage()` gives a dictionary that belongs to the task that runs. It has the meaning of Julia:

```julia
task_local_storage(:depth, 1)
fetch(@async haskey(task_local_storage(), :depth))     # false
```

- **A new task starts without a value,** also when its maker has some. A [scoped value](../compiler/language.md#scoped-values) is the other way: a new task gets it.
- **`task_local_storage(body, key, value)`** calls `body` while the key has the value. After it, the key has the value from before, or none.
- **The dictionary is an `IdDict{Any,Any}`** in the field `storage` of the `Task`. The first use makes it, and it goes away with the task.
- **The first task starts with an empty storage.** In Julia, a script has the entry `:SOURCE_PATH` there.

### The threads

A program has one thread. Its answers are those of Julia with `--threads=1,0`: `threadid()` is 1, `nthreads()` is 1, `threadpooltids(:default)` is `[1]`, and `threadpooltids(:interactive)` is empty.

- **The names have no `Threads.` before them,** because a definition has no module: `threadid()` is `Threads.threadid()`, and `Atomic{Int}(0)` is `Threads.Atomic{Int}(0)`. Only `Threads.@spawn` of [the language](../compiler/language.md#tasks) keeps it.
- **Each `atomic_…!` gives the value from before,** as in Julia. `atomic_cas!(atomic, expected, value)` writes only when the value is `expected`, and `===` compares them.
- **What is missing:** `atomic_nand!`.
- **`Atomic{T}` takes each type `T`,** as in Julia. A struct of the program can also have [a field with `@atomic`](../compiler/language.md#atomic-fields).

## Files

The groups `library/path.gl` and `library/file.gl` have the functions of Julia for the names of files and for files. Each one that reaches a file is ordinary code on [`call_system`](../compiler/language.md#a-call-of-the-system):

```julia
function copy_results(from::String, to::String)
    mkpath(to)
    for name in readdir(from)
        if endswith(name, ".txt") && isfile(joinpath(from, name))
            cp(joinpath(from, name), joinpath(to, name); force = true)
        end
    end
end
```

- **An error is the exception of Julia with its text:** `SystemError` for a file that does not open, `IOError` for the other calls, and `ArgumentError` for a name with a byte 0, for a wrong mode, and for a copy onto itself.
  `IOError` is the `Base.IOError` of Julia. In the text of an error, a byte 0 in a name is `\0`, and another
  byte that Julia writes as `\x` or `\u` stays as it is. `showerror` gives a `SystemError` the words of the system, as in `SystemError: opening file "a.txt": No such file or directory`.
- **`readdir` always gives the names in their order,** also with `sort = false`.
- **`walkdir` and `eachline` give an array** with all values. Julia finds the values while the loop runs, so a program that changes the files in the loop can see another result there.
  An `ArgumentError` of `walkdir` comes directly, and Julia puts it into a `TaskFailedException`.
- **`read(path, String)`** takes no other type than `String`. `read(path, Int)` is an error of the edit.
- **`tempname(; cleanup = true)`** takes the keyword and removes nothing at the end of the program.
- **`mktempdir()` without a `do` leaves its folder,** where Julia deletes it at the end of the program. In a test, nothing stays.
- **What is missing:** `cd`, `chown`, `hardlink`, `diskstat`, the keyword `onerror` of `walkdir`, the keyword `cleanup` of `mktempdir`, and the forms of `stat` and of its
  questions with more than one name.

### A file that stays open

`open` gives an `IOStream`, which is an [`IO`](../compiler/language.md#an-output). So `print(file, …)`, `show(file, value)` and each function that takes an `IO` can write into it:

```julia
function copy_long_lines(from::String, to::String)
    open(to, "w") do output
        open(from) do input
            while !eof(input)
                line = readline(input)
                if ncodeunits(line) > 80
                    println(output, line)
                end
            end
        end
    end
end
```

- **A write goes to the file at once** ([decision 212](../../design/architecture-decisions.md#212-a-write-to-an-open-file-goes-to-the-file-at-once)). So `flush` does nothing, and a file that nobody closes loses nothing. Julia
  collects up to 32,768 bytes first. For many short parts, write them into an `IOBuffer`, and then write its bytes in one call.
- **A file that nobody closes stays open** until the end of the run. Julia closes it when nothing in the program holds it any more.
- **A read takes 32,768 bytes** and keeps the rest for the next read. When another open file changes the same bytes, a `seek` forgets the rest.
- **After the end of a file, each read asks the file again,** and finds bytes that came later. In Julia, `readline`, `readuntil` and `peek` find them only after an `eof` or a `seek`.
- **`peek(file)`** gives the next byte. A program can add a method for a type of its own, such as `function peek(shelf::Shelf)`.
- **`read(file, Type)`** takes the types `String`, `UInt8` and `Int32`, and the compiler knows the type of the result. The first byte of an `Int32` is its lowest one. At the end of the file, both numbers throw an `EOFError`, and the bytes that are too few
  for an `Int32` stay there for the next read. Only `stdin` loses them, because it keeps no bytes.
- **`write(file, first, second, others...)`** writes each value and gives the count of all bytes. [Each value](#the-writes-of-other-values) that a `write` alone takes can stand there.
- **A pipe and a terminal** have no position, so `position` and `seek` throw a `SystemError`.
- **Where stock Julia is wrong, Giulia gives the right bytes.** After a read, `truncate` of Julia to a size before the position leaves a wrong size of its buffer, so later reads give other bytes or end Julia. And `readuntil(file, byte)`
  keeps a byte from 128 on when the buffer did not have it yet. The random comparison leaves out both cases, and [StreamTest.jl](../../../test/StreamTest.jl) has them with fixed values.
- **What is missing:** `readbytes!`, `read!`, `countlines`, `fd`, the other types of numbers and `Char` in `read(file, Type)`, and the keyword `lock` of `open`.

### A new file that nobody needs later

`mktemp` makes a file with a name that no other file has, and opens it for reads and writes:

```julia
function count_bytes(lines::Vector{String})::Int
    return mktemp() do path, file
        for line in lines
            println(file, line)
        end
        return filesize(path)
    end
end
```

- **With a function,** `mktemp` closes and deletes the file after the call, also when the function throws.
- **`path, file = mktemp()`** gives both, and the program closes and deletes the file. Without this, the file stays after the end of the program, also with `cleanup = true`, as [the folder of `mktempdir`](#files). Julia deletes it there. In a test, nothing stays.
- **Only the user of the process can read and write the file.** A folder before it, as in `mktemp(folder)`, is the place of the file. A folder that does not exist throws the `SystemError` of Julia.

### The reads of a buffer

`IOBuffer(text)` and `IOBuffer(bytes)` give [a buffer](../compiler/language.md#an-output) whose bytes a program reads as those of a file:

```julia
function count_long_lines(text::String)::Int
    count = 0
    for line in eachline(IOBuffer(text))
        if length(line) > 80
            count = count + 1
        end
    end
    return count
end
```

- **The reads are those of an open file,** with the same results and exceptions. The value in `IOBuffer(…)` can have an open type, and it can be a `SubString`.
- **A read and a write use one place,** as in Julia. After a `write`, a read finds nothing until a `seekstart(io)`. After a `seek`, a write takes the places of the bytes that are there.
- **A place outside of the buffer** is the nearest one in it, for `seek` and for `skip`.
- **`bytesavailable(io)`** is the count of the bytes that a read can still take.
- **`truncate(io, size)`** gives the buffer this size. New bytes are 0. The position stays, or it is the new end of the buffer. A buffer without writes throws an `ArgumentError`.
- **What is missing:** `mark`, `reset`, `close` and `copy` of a buffer.

### The writes of other values

`write(io, value)` gives the count of the bytes that go out, for each `IO`:

| Value | Its bytes |
| --- | --- |
| a `Char`, a `Symbol` | those of its text |
| a number | the bytes that it has in memory, the lowest one first. `write(io, 1)` writes 8 bytes. |
| a `Bool` | one byte, 0 or 1 |
| a list or a matrix of numbers, a view, a range, an own list type | those of each number |
| a list of `Bool` | one byte for each item |
| a list of `Char` | 4 bytes for each item, which are those of its place in the memory and not those of its text |
| a `BitVector`, a `BitMatrix` | 8 bytes for each 64 flags |
| another stream | all bytes that it still has |
| several values | those of each value, one after the other |

- **An own type below `IO`** needs only a `write` of a byte, and gets all of these.
- **`flush(io)`** gives `nothing` for an `IOBuffer` and for an own type, and a program can add a method for its own type. For an `IOContext` it is an error, because the library does not know the output inside. In Julia, it reaches this output. So call `flush` with the output itself.
- **An own type below `IO` that a `write` reads** needs an `eof` and a `readavailable`, as in Julia.
- **An own list type** needs only its `size` and its `getindex` ([decision 415](../../design/architecture-decisions.md#415-write-takes-each-list)). Its items can have each type of the table. A list with another type of items, such as
  `Any[]` or `["a"]`, throws the error of Julia.
- **What is missing:** a `write` of a struct, of a tuple, and of a list of these. The run ends with a message that names the missing form.

### The standard streams

`stdout`, `stderr`, `stdin` and `devnull` are values, as in Julia, so a function can take one of them as its `IO`:

```julia
function greet(output::IO = stdout)
    println(stderr, "write a name")
    for name in eachline(stdin)
        println(output, "hello ", name)           # before the next name comes
    end
end
```

- **`println(stdout, value)` is `println(value)`,** and a text for `stderr` goes out at once ([a print](../compiler/language.md#a-print)). Both are no effect of a test. `flush(stdout)` writes what an executable holds in its buffer.
- **A read of `stdin` lets the other tasks run** until the next bytes come. A read takes only the bytes of its result, and the process holds the others for the next read.
- **`eachline(stdin)` finds each line when the loop asks for it.** So a program can answer a person line by line. `eachline` of a file gives an array.
- **In a run of the server,** `stdin` is empty, so `readline()` gives `""`. A test that reads it needs `declares(outside_effect)`.
- **`devnull`** takes each text and gives none.
- **What is different:** `isopen(stdin)` is always `true` and `iswritable(stdin)` always `false`, where Julia gives `true` for a file as the input. The types have other names than in Julia, where they depend on the terminal. `readavailable` and `bytesavailable` work for `stdin` only.
- **`displaysize(io)`** gives the key `:displaysize` of an `IOContext`. Without the key, it gives the numbers of the variables `LINES` and `COLUMNS`, or 24 and 80, as Julia does for an output that is no terminal.
- **What is missing:** `redirect_stdout`, `redirect_stderr`, `close` of a standard stream, the size of the terminal in `displaysize(stdout)`, and `read(stdin, Char)`.

### The end of a program

`atexit(action)` keeps a function without arguments for the end of the program, and `exit(code)` ends the program:

```julia
function start(arguments::Vector{String})
    folder = mktempdir()
    atexit(() -> rm(folder; recursive = true))
    if isempty(arguments)
        println(stderr, "the name of a file is missing")
        exit(2)
    end
    return 0
end
```

- **The function of the last `atexit` runs first.** They also run after an error, whose text comes before them, and after `exit`. [The document of the tasks](../runtime/tasks.md#the-functions-of-atexit) lists each end of a program.
- **The exception of one of them** goes to `stderr`, and the others still run. Julia also writes the calls of the exception there.
- **`exit(code)` runs no `catch` and no `finally`.** The code is 0 without a value, and the system takes its last 8 bits. An `exit` in a function of `atexit` changes the code.
- **What differs from Julia:** a function of `atexit` takes no exit code as its argument, and it does not see the `ScopedValue` of the place of the `atexit`. After the signal `SIGTERM`, as the commands `kill` and `timeout` send it, these functions run, as in Julia. Julia also
  prints a report with the calls to the standard error, and here nothing is printed. After the signal `SIGQUIT`, Julia runs these functions too, and here none runs.
- **A test runs them at its end,** and its result is that of its own function. A test can call `exit` only when it declares `outside_effect`. It then stops with the reason `` `exit(1)` ended the run ``.

### Commands and programs

[A command](../compiler/language.md#a-command) is a value of the type `Cmd`. The groups `library/command.gl` and `library/process.gl` have the functions of Julia that change it, connect it and start its program:

```julia
function read_branch(folder::String)::String
    command = Cmd(`git branch --show-current`; dir = folder)
    return readchomp(pipeline(command; stderr = devnull))   # the other tasks run while git runs
end

function follow_log(path::String)
    process = open(`tail -f $path`, "r")
    for line in eachline(process)                           # each line when it comes
        println(stderr, "log: ", line)
    end
end
```

- **Each program that runs has a task,** which waits for its end and notes the exit code ([decision 247](../../design/architecture-decisions.md#247-a-program-that-runs-has-a-task-of-the-library-which-waits-for-its-end)). So `process_running` asks nobody, and many tasks can
  `wait` for one program.
- **The search for a program** goes through the `PATH` of the environment that the program gets. A path that is not absolute starts at the folder of the command. The shell runs a script without `#!`.
  In stock Julia, a command with an environment of its own runs no such script, and the error is that of the last folder of the `PATH`, also when a folder before it had a program without the right to start.
- **A program gets three files and nothing else** of the process that starts it. `run(command)` gives it the standard streams of this process. `run(command; wait = false)` gives it none, as in Julia, so its text goes nowhere.
- **A stream without an open file,** such as an `IOBuffer`, gets its bytes from a task that reads a pipe. `run` waits for this task too, so the buffer is complete after it.
- **An `IOBuffer` as the input** gives the program its bytes from the position on, and then it stands at its end. A program that ends before it reads a large input gives a `TaskFailedException` with an `IOError`, as in Julia.
  A small input gives it only when the program ends before the write. Julia also writes the warning `Process I/O error` to `stderr`, and Giulia writes no warning.
  Another `IO` as the input, such as an `IOContext`, throws an `ArgumentError`, where Julia reads it.
- **An `IOStream` writes the bytes that it holds before a program gets its file.** So the text of the program stands behind them. A program that reads from it starts at its position.
  In stock Julia, both hold only after a `flush` or before the first read.
- **An error at the start** is the `IOError` of Julia, such as `could not spawn` with the command for a program that does not exist. A program that ends with another code than 0 gives a `ProcessFailedException`.
- **A write into a program that ended** throws an `IOError`, and no signal ends the process.
- **In a run of the server,** the text of a program goes where a print goes: into the output of `evaluate`, `explain` or `giulia run`. Its standard input is empty.
- **The text of a program is in the answer of the run that started it.** The run takes it while it waits and at its end, also when the run stops, comes to its time limit or crashes.
  A program that still runs after this answer can write later, and its text is in the next answer of the same instance.
- **When an instance ends,** a program that it started and that still writes gets the signal `SIGPIPE`, as when a terminal closes. No test checks this case.
- **A request of an instance** must wait for each program that it starts, with `wait(process)`. Otherwise it stops with the reason `1 task of the request did not end` ([instance.md](../runtime/instance.md#the-tasks-of-a-request)).
- **A test** that starts a program needs `declares(outside_effect)`. At its end, each program that it left behind ends with `SIGKILL`, also one that another program started. This holds for a test that crashes too.
- **Two commands are equal** when they have the same words, folder, environment and flags. Then they are also one key of a dictionary.
- **The print of a command hides the value of a variable** whose name says that it is a secret, such as `GITHUB_TOKEN`, as in Julia.
- **`addenv` keeps the variables in the order in which each name came first.** Julia gives them in the order of a hash table. A pair with the value `nothing` takes its variable away. In `setenv` it gives the variable the text `nothing`, as in Julia.
- **`shell_escape("cat", "/a b")` gives the text `cat '/a b'`,** for a program that takes a whole command as one text, such as `ssh`. A word has quotes when it has a space or one of the signs `\`, `'`, `"` and `$`, or a character of
  the keyword `special`. The signs of a shell such as `*` and `;` get quotes only with `special = "*;"`. Julia has it as `Base.shell_escape`.
- **`which(name)`** gives the whole path of a program, or `nothing`. It is a method of the same function as `which(f, Tuple{T...})`, which finds [the method of a call](../compiler/language.md#the-questions-about-the-methods-of-a-function). It looks in the `PATH` of this process, and not in that of a command. Julia has it as `Sys.which`.
- **`eachline(command)` ends with a wait** for the program, so a loop over the lines of a program that fails throws at its end.
- **What is missing:** `&` between two commands, `cpus`, `uid` and `gid` of a `Cmd`, `run` with a number of a file above 2, the signal of a group of programs, and `read(stream, Char)`, which no other stream has either. A call of `pipeline`
  takes at most three values. For a fourth one, write `pipeline(pipeline(first, second, third), fourth)`.

### Connections

The groups `library/address.gl` and `library/socket.gl` have the functions of the package `Sockets` of Julia, without the name of the package:

```julia
function answer_requests(server::TCPServer)
    while isopen(server)
        connection = accept(server)                         # the other tasks run while this one waits
        @async try
            println(connection, uppercase(readline(connection)))
        finally
            close(connection)
        end
    end
end

function ask(port::Int, text::String)::String
    connection = connect(port)
    timer = Timer(timer -> close(connection), 5.0)          # the time limit: `close` ends the read
    println(connection, text)
    answer = read(connection, String)
    close(timer)
    return answer
end

port, server = listenany(8000)                              # the first free port from 8000 on, at 127.0.0.1
```

- **A connection and the end of a pipe are one kind of stream,** `LibuvStream`, as in Julia. Both share each read, each write, `close` and `closewrite`.
- **An address with a port, or a path.** `listen(port)` and `connect(port)` use the address `127.0.0.1`. `listen(path)` makes a file of the kind socket, and `close` of the server takes it away.
- **`close` first lets the writes end that other tasks started,** as in Julia. So it waits for the other end to read. A read or an `accept` of another task ends at once: the read gives the end of the bytes, and the `accept` throws an `IOError`.
- **`closewrite`** ends the writes, and the other end can still answer. A `TCPSocket` that read the last byte still takes writes. A connection through a path closes then.
- **`accept(action, server)`** calls `action` with each connection in one task, one after the other, until the server closes.
- **`eachline(connection)` finds each line when the loop asks for it,** as for `stdin`, for a pipe and for a program. So a loop can answer each line before the next one comes.
- **`getaddrinfo(name)` lets the other tasks run** while a thread of the C library asks for the address. A text with the numbers of an address, and `localhost`, need no thread. A copy of the process that the system makes during a search has no such thread, and it asks again without one.
- **A test** that uses a connection needs `declares(outside_effect)`.
- **In an instance,** the [backup](../runtime/instance.md) holds the connections of the requests before too. So the other end sees a `close` of such a connection at the end of the request, and not at once.
- **What is different:** the print of a stream says `open` where Julia can also say `active` or `paused`. `IPv6` has the fields `upper` and `lower` in place of `host`, because no value has the type `UInt128`. A number in an address of the version 6 that is above `ffff` or has a sign is an `ArgumentError`, where Julia takes some of them.
  A connection that nobody closes stays open until the process ends, because no code runs when the memory of a value goes back.
- **What is missing:** the literals `ip"127.0.0.1"`, `parse(IPv4, text)` (`IPv4(text)` does the same), `UDPSocket`, `getnameinfo`, `getipaddr`, and names of computers that are not ASCII.

### Watched folders

The group `library/monitor.gl` has `FolderMonitor` and `FileEvent` of the package `FileWatching` of Julia, without the name of the package:

```julia
function show_changes(folder::String)
    monitor = FolderMonitor(folder)
    timer = Timer(timer -> close(monitor), 60.0)            # the end: `close` ends the wait
    try
        while true
            name, event = wait(monitor)                     # the other tasks run while this one waits
            println(name, event.renamed ? " came or went" : " has another content")
        end
    catch exception
        exception isa EOFError || rethrow()
    end
    close(timer)
end
```

- **`wait(monitor)`,** or `take!(monitor)`, gives one change as `name => event`. `renamed` says that the name came, went or moved, and `changed` that the bytes or the properties of the file changed. A new file with bytes gives both events, one after the other.
- **A monitor of a folder sees its files and its folders,** and not what is inside of these folders. A change of the watched folder or file itself has the last name of its path.
- **The changes wait in Linux** until a `wait` reads them. Equal changes that follow each other then count as one, and after 16,384 of them the others are lost. Both are so in Julia while no task waits.
- **After `close`,** each `wait` throws an `EOFError`, also that of a task that waits already.
- **A program that watches many folders gives its monitors one place at its start:** `with(WATCH_PLACE => make_watch_place()) do … end`, beside [that of the log](#the-log) as `with(LOG_PLACE => make_log_place(), WATCH_PLACE => make_watch_place()) do`.
  All its monitors then share one open file of `inotify`, as in Julia. Without the place, each monitor has a file of its own. Linux gives a user 128 of these files at one time, the sum over all programs, so the next `FolderMonitor` of any program then
  throws an `IOError` with `EMFILE`.
- **The end of a monitor** ends only the waits for this monitor. The others of the same place go on, also those of the same folder.
- **A test** that uses a monitor needs `declares(outside_effect)`.
- **What is missing:** `FileMonitor`, `PollingFileWatcher`, `FDWatcher`, `watch_folder`, `watch_file`, `poll_file` and `poll_fd`.

### The environment

```julia
function find_editor()::String
    return get(ENV, "EDITOR", "vi")
end
```

- **`ENV`** has `ENV[name]`, `ENV[name] = value`, `get`, `haskey`, `delete!`, `keys` and `length`. A name that does not exist throws the `KeyError` of Julia, and a wrong name such as `""` a `SystemError`. A value gets its text as with `string`.
- **A loop over `ENV`** gives a pair of the name and the value for each variable, in the order of the system. So `Dict{String,String}(ENV)` works. The loop sees each change that the program makes in it, as in Julia:
  after `delete!` of a variable that the loop had, the next ones move one place forward, and the loop leaves one out.
- **A text of another process can have an unusual form.** The first `=` ends the name, so `=A=1` is the name `""` with the value `A=1`. Bytes that belong to no character stay as they are. A name can be there twice:
  the loop gives both, `ENV[name]` the first one, and a dictionary keeps the last one. A text without a `=` is no variable. Julia also writes a warning for it, and this library does not.
- **It is the environment of the process:** for an executable that of the person who starts it, and for a run of the server that of the server.
- **A change holds for this process** and for the programs that it starts.
- **`withenv(action, "EDITOR" => "vi")`** calls `action` with other values and gives the old ones back at the end, also after an exception. The value `nothing` takes a variable away for this time. All tasks of the process see the change, as in Julia.
- **`homedir()`** gives the value of `HOME`. Without it, Julia asks the list of the users of the system, and this library throws an `IOError`.
- **`expanduser(path)`** puts the folder of `homedir()` in the place of a `~` at the start, and for `~name` the home folder of this user from the list of the users. A path with a name that the list does not have stays as it is.
- **`username()`** gives the name of the user as whom the process runs, from the list of the users of the system. It does not read `ENV["USER"]`. Julia has it as `Sys.username`. A user that is not in the list gives an `IOError`.
- **`getpid()`** gives the number of the process.
- **`count_processors()`** gives the number of processors of the system, also when the process can use only some of them. Julia has it as `Sys.CPU_THREADS`. It is a function here, because each computer has its own number: the value
  goes neither into the machine code nor into a kept result of a test. It does not read the variable `JULIA_CPU_THREADS`.
- **A test** that uses one of them needs `declares(outside_effect)`.
- **What is missing:** `ENV` is no `AbstractDict` here. So `Dict(ENV)` without types, `pairs`, `values`, `merge`, `isempty`, `get!`, `pop!` and `push!` do not take it.

### The files of a test

A test can use files without a statement. It has a folder of its own, and `tempdir()` gives its name, `/tmp/giulia-test`:

```julia
function test_copy()
    from = mktempdir()                               # "/tmp/giulia-test/jl_1", in each run
    to = mktempdir()                                 # "/tmp/giulia-test/jl_2"
    write(joinpath(from, "a.txt"), "text")
    copy_results(from, to)
    return read(joinpath(to, "a.txt"), String) == "text"
end
```

- **The folder is empty at the start of the test,** and all in it goes away at the end, however the test ends. Two tests that run at the same time have two folders with one name.
- **All that a test sees is the same in each run:** the names of `mktempdir` and `tempname`, and what `stat` gives. The times come from [the clock of the test](../runtime/tasks.md#the-line), the inodes are 1, 2 and 3 in the order in
  which the test asks for them, a folder has 4,096 bytes, and the rights of a new file do not depend on the `umask` of the agent.
- **A change of another place ends the test,** with a reason that names the function of the system and the path: ``a test has no effect outside of the program unless it declares `outside_effect`, and its run called `mkdir` with the path /home/agent/results``.
  No `catch` takes this end. A link and a `..` can name another place too.
- **The folders above,** `/tmp` and `/`, exist for `stat` and its questions, such as `isdir`, and for `realpath`, so that `mkpath` and `cp` work.
- **A test can write 1 GB,** and the write that comes above it ends the test. The folder can lie in the memory of the machine.
- **A test that declares `outside_effect`** uses the files of the machine. Its result can be old then.

### The files of the machine in a test

A test can read each file of the machine, also without a statement:

```julia
function test_person()
    return find_name("person.json") == "Ada"         # it runs again when the bytes of person.json change
end
```

- **What a test asks about a file is an input of its result,** as the code that ran is. The store keeps each question and a hash of its answer. An old result holds as long as each question has the same answer. So an edit of
  `person.json` runs `test_person` again, and no other test.
- **Ask only for what the test needs.** `isfile`, `isdir`, `ispath`, `filesize`, `filemode` and `read` ask for one thing each. `stat` and `mtime` also ask for the time of the file, so such a test runs again after each write of the file, also of
  the same bytes. `readdir` asks for the names in a folder.
- **A path that does not start with `/` starts at the folder in which the agent gave the command `giulia`.** Two agents with equal files in two folders share the results. A test that asks for the folder itself, with `pwd()`, `abspath` or
  `realpath`, has a result for one folder.
- **A read gives a copy of the file** at the time of its `open`. When another process changes the file while the test runs, the result has two answers for one question, and it holds for no later request.
- **What ends the test:** a file in `/proc`, `/sys` or `/dev`, a pipe and a socket, because they give something else at each read, and more than 1 GB from all files that it reads.

## The log

A program writes a line of the log with `log_message`, and a logger decides what happens with it:

```julia
function read_settings(path::String)
    if !isfile(path)
        log_message(Warn, :Main, :settings, :settings_1, "settings.gl", 3) do
            return ("the settings file is missing", (; path = path))
        end
    end
end

function main()::Int
    with(LOG_PLACE => make_log_place()) do
        read_settings("settings.toml")
    end
    return 0
end
```

```
┌ Warning: the settings file is missing
│   path = "settings.toml"
└ @ Main settings.gl:3
```

- **A line has** a level, the name of its module, its group, its own name, the name of the file and the number of the line. The `do` block gives the message and a tuple with the names and the values. **Nobody calls the block of a line that no logger takes,**
  so such a line computes nothing. In Julia, `@warn "the settings file is missing" path` makes all this from its place in the text.
- **`with_logger(work, logger)`** gives the lines of `work` to `logger`, also those of a task that starts in it.
- **`global_logger()`** is the logger of the lines outside of each `with_logger`, and `global_logger(logger)` changes it and gives the one from before. **The start of the program gives it its place,** with `with(LOG_PLACE => make_log_place()) do`, because
  Giulia has no variable of the whole program ([decision 295](../../design/architecture-decisions.md#295-the-log-has-one-scoped-value-which-the-start-of-a-program-gives)). `LOG_PLACE` is the only value of the library that needs this, and Julia has neither the line nor the name.
  So a test starts with its own place, and it can not change the logger of another test.
- **Without the place,** each line goes to a `ConsoleLogger` on `stderr` from `Info` on, as in Julia. `global_logger(logger)` and a line with `maxlog` then throw an error that names the line to write, because there is nothing that could keep the change.
- **`ConsoleLogger(stream, level)`** writes the text of Julia, with the keywords `right_justify` and `show_limited`. A value `maxlog = 3` of a line says how often this line comes. An exception has the text of its `showerror`, and `exception = (exception, catch_backtrace())` adds the calls.
- **`SimpleLogger(stream, level)`** writes each value as `print` does, and the place of each line. An exception in the code of a line leaves the call.
- **An own logger** is a struct below `AbstractLogger` with methods of `min_enabled_level`, `shouldlog` and `handle_message`. The values of a line are the keywords of `handle_message`. A method that asks another logger, as `min_enabled_level(logger.previous)`, needs its result type
  `::LogLevel` or `::Bool`.
- **An exception in the code of a line** becomes a line of the level `Error`, and the program goes on. When `catch_exceptions(logger)` is `false`, the exception leaves the call.
- **A test can write lines** without a `declares`, because a text for `stderr` is no effect of a test.
- **What is different:** a list, a dictionary, a set, a `Char` and a function have the print of `show`, where Julia writes them as its REPL does. A long text is whole, where Julia leaves out its middle. The text has no colors, and a path stays as it is, where Julia writes `~` for the home folder.
- **What is missing:** `disable_logging`, the keyword `meta_formatter`, the variable `JULIA_DEBUG`, and `+` and `-` of a level. A level compares with a level, and not with a number.

## A program takes the library

The library is a branch with the name `library` in a store. Git brings it there, from the folder of a clone of Giulia:

```
giulia load library library                  # the folder `library`, into the branch `library`
giulia branch hanoi library                  # a new program that starts with the whole library
giulia merge library main                    # the library, or its newer version, for a program that exists
giulia merge library main --only min         # one function
```

- **Its definitions are things as all others.** A use holds the number of its thing and not its name. So a program can have a `max` of its own beside the one of the library, and each
  use keeps its own one. The answer of the merge names both under `same_names`, and the text shows them with their numbers, as `max₁` and `max₂₃`.
- **An unused function costs nothing in a run.** The server compiles a function when a test or a program calls it.
- **A program changes a function of the library** as each other function, and it can add a method to one. The next merge keeps this change.
- **One function comes without what it calls.** `--only min` is enough, because `min` calls only itself. `startswith` calls `nextind`, and `nextind` calls others. The answer names what is missing
  under `errors`, one step at a time, and the next merge can name it. [Step 3 of the plan of the small merge](../../../plan/pending/a-merge-brings-single-definitions.md#4-the-steps) gives one option for all of them.

## Add or change a function

1. Load the library into a store, and change the branch `library` with `giulia set`, as each other program. A new function goes into the group of its kind of value. `giulia load` reads the last commit of
   the clone and not its files, so commit a change before you load again.
2. Write our own simple code for the kinds of values that a program needs now ([decision 56](../../design/architecture-decisions.md#56-the-library-is-our-own-code-and-only-its-hard-parts-are-copies)). A kind that is missing is an error. It must never give a wrong
   result. Code that follows a file of Julia line by line needs a row in [THIRD-PARTY.md](../../../THIRD-PARTY.md).
3. Write the program back with `giulia save library <clone>/library`. Do not change the files with an editor: the numbers of the definitions and the file `hash` must fit to the text ([git.md](../server/git.md)). Start this server without the variable `GIULIA_SEED`: with it, two servers can give one long number to two different definitions, and a load of the merged library then refuses it.
4. Add the kind of call to `LIBRARY_CALLS` in [LibraryComparison.jl](../../../test/LibraryComparison.jl), with a function that draws random arguments. Draw the arguments that are hard: the ends of the range, an empty text, a byte
   that belongs to no character, `-0.0`, `NaN`. The test fails when a function has no kind of call.
5. Run `julia --project test/runtests.jl LibraryFunctionTest` and `julia --project=comparison comparison/compare.jl library 4`.

## What shows that a function is right

Each kind of call of a text or of a number gets the same random arguments in three ways, and the three results must be equal:

| Way | A difference means |
| --- | --- |
| stock Julia with its own function | this is the expected result |
| stock Julia with the code of the library | the code of the library is wrong |
| Giulia with the code of the library | the compiler or the run process of Giulia is wrong |

- **A result is** the value with its bits, or the type of the exception, and the index of a `StringIndexError`. Two `NaN`s are equal, and the comparison counts those with other bits
  ([decision 58](../../design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia)).
- **Random programs of the whole language** also call the functions of the library, so each function is copied into other code and runs beside it.
- **The short comparison** before a land gives each kind of call 20,000 random arguments ([testing-guide.md](../../guide/testing-guide.md#the-random-comparisons)).

[LibraryFunctionTest.jl](../../../test/LibraryFunctionTest.jl) makes 100 calls of each kind in the three ways, without the random programs. It compares each character with Julia. It also loads the folder into a new store, writes it
again and compares the files, and merges the library into a program that has a `max` of its own. A program with each use of a `Ref`, also in calls of C, gives what it gives with the `Ref` of Julia.

[ArrayLibraryTest.jl](../../../test/ArrayLibraryTest.jl) runs the functions for arrays with random arrays of numbers, texts, symbols, tuples, structs, arrays and open values, in Giulia and in stock Julia with its own functions. It has the
calls that the cells of the editor make, and functions that change the array while the library reads it. [EmptyPlaceTest.jl](../../../test/EmptyPlaceTest.jl) takes items out of places
and makes arrays longer and shorter, also with a search for free memory between the steps, and it checks that the array keeps no item that it gave up.

[CollectionLibraryTest.jl](../../../test/CollectionLibraryTest.jl) does the same for `append!`, `first`, `last`, `reverse`, `pushfirst!`, `isassigned`, `filter!`, `argmax`, `==(x)`, `something` and `all`, and for `in` and `any` with a tuple. It calls
them with known and with open types, and in a loop that reads the array.

[ConvertLibraryTest.jl](../../../test/ConvertLibraryTest.jl) gives 30 values to a place of each of 24 types and to a written call of `convert`, with known and with open types, and compares each text with stock Julia. It also shows which places keep the value itself.
[ConvertedPartTest.jl](../../../test/ConvertedPartTest.jl) puts tuples whose parts only the run knows into fields, arrays and results with the types of exact tuples. It does the same with values of a union, with types that leave a part open, and with a method of `convert` that gives a wrong value.

[MissingLibraryTest.jl](../../../test/MissingLibraryTest.jl) makes random lists with `missing` between numbers, texts, structs and open values. It calls `ismissing`, `coalesce`, `nonmissingtype` and each use of a `skipmissing` with them, with known and with open types. It also compares the smallest and the largest value of lists with `missing`.

[ConstructorConvertTest.jl](../../../test/ConstructorConvertTest.jl) gives values to structs with an own method beside the default constructors, with known and with open types, and compares with stock Julia which one takes the call.

[ConversionTest.jl](../../../test/ConversionTest.jl) compares `String(value)` for known and for open types with stock Julia. The random comparison does not have it, because it runs the code of the library in Julia, and a `Base.String` of
the library would replace the one of Julia there.

[TextPartTest.jl](../../../test/TextPartTest.jl) splits 31 texts, also ones with bytes that are no UTF-8, and [TypeFunctionTest.jl](../../../test/TypeFunctionTest.jl) calls the functions that take a type, with a type in the text and with a type
that only the run knows. Both compare each text with stock Julia.

[SmallFunctionTest.jl](../../../test/SmallFunctionTest.jl) makes random calls of the groups `library/trim.gl`, `library/search.gl` and `library/sum.gl` and of the functions of their kind in other groups, with known and with open types. It has 300 calls of each
function, and with the variable `GIULIA_SMALL_FUNCTION_TEXTS` set to 100 it has 10,000. It also compares `isspace` and `titlecase` of each character with stock Julia, and the sum of long lists with a model of the order.

[OrderFunctionTest.jl](../../../test/OrderFunctionTest.jl) does the same for the functions that order, join and change lists, for `isless` and `<` of texts, symbols, lists and tuples, for `items[places]`, for the short forms such as `!test`, and for `isuppercase` and `islowercase` of each character.
[PartFunctionTest.jl](../../../test/PartFunctionTest.jl) calls the functions for texts, for the names of files and for files with parts of texts. The parts start and end at each character of a random text, also of one that is not UTF-8.
[CollectionFunctionTest.jl](../../../test/CollectionFunctionTest.jl) calls the functions that take values of many types: `join`, `split`, `lpad`, `summary`, `issubset`, `allunique`, `checkbounds`, `isapprox`, `isinteger` and `Dict` with pairs.
[SmallFunctionUse.jl](../../../test/SmallFunctionUse.jl) has what the four tests use. [PowerTest.jl](../../../test/PowerTest.jl) compares the bits of `x ^ y`, `log10` and `exp10`.

These tests run the same calls in Giulia and in stock Julia, with [LibraryCalls.jl](../../../test/LibraryCalls.jl): [NumberFunctionTest.jl](../../../test/NumberFunctionTest.jl) for `digits`, `nextfloat`, `signed`, `isprimitivetype`, `circshift`, `permute!` and `isdisjoint`,
[UnionMemberTest.jl](../../../test/UnionMemberTest.jl) for `issingletontype`, `nonnothingtype` and `uniontypes`, [CharacterCategoryTest.jl](../../../test/CharacterCategoryTest.jl) for the category of each character, for `isidentifier` of each character at the start of a name and behind it, and for `unsafe_wrap`,
[TextFunctionTest.jl](../../../test/TextFunctionTest.jl) for the bytes, the lines and the parts of a text,
[OpenNumberTextTest.jl](../../../test/OpenNumberTextTest.jl) for `parse` and `tryparse` with a type or a value that only the run knows, [NumberBaseTest.jl](../../../test/NumberBaseTest.jl) for their `base`,
[JoinedTextTest.jl](../../../test/JoinedTextTest.jl) for the text that `error` and `Symbol` make from many values,
[JoinedListTest.jl](../../../test/JoinedListTest.jl), [JoinedValueTest.jl](../../../test/JoinedValueTest.jl) and [JoinedPlaceTest.jl](../../../test/JoinedPlaceTest.jl) for `[a; b]`, [MatrixRowTest.jl](../../../test/MatrixRowTest.jl) for `[a b; c d]`,
[MatrixFormTest.jl](../../../test/MatrixFormTest.jl) for `[f(r, c) for r in a, c in b]`, [CartesianIndexTest.jl](../../../test/CartesianIndexTest.jl) for the places of a matrix, [ListPartTest.jl](../../../test/ListPartTest.jl) for views, `splice!` and `copyto!`, [FlagListTest.jl](../../../test/FlagListTest.jl) for the lists of `true` and `false`, [SimilarTest.jl](../../../test/SimilarTest.jl) for `similar`, [CopyingTest.jl](../../../test/CopyingTest.jl) for `copyto!` with places, `map!` and `zeros`, [MatrixLibraryTest.jl](../../../test/MatrixLibraryTest.jl) for the matrices, [MatrixPlaceTest.jl](../../../test/MatrixPlaceTest.jl) and [MatrixItemsTest.jl](../../../test/MatrixItemsTest.jl) for the reads and the writes of many places of a matrix, [MatrixRandomTest.jl](../../../test/MatrixRandomTest.jl) for 2,000 random reads and writes of matrices,
[IteratorFunctionTest.jl](../../../test/IteratorFunctionTest.jl) for the loops over another collection,
[ReverseLoopTest.jl](../../../test/ReverseLoopTest.jl) for the loops from the last item and the value of a filter, [IteratorSizeTest.jl](../../../test/IteratorSizeTest.jl) for what a collection says about its items and [CollectionSizeTest.jl](../../../test/CollectionSizeTest.jl) for what each collection of the library says about them, [NumberRangeTest.jl](../../../test/NumberRangeTest.jl) for the ranges of each type of whole numbers and for the places of a list,
[AddedItemsTest.jl](../../../test/AddedItemsTest.jl) and [PrependedItemsTest.jl](../../../test/PrependedItemsTest.jl) for the items of each collection that `append!` and `prepend!` add,
[SeveralAddedItemsTest.jl](../../../test/SeveralAddedItemsTest.jl) for several collections and items in one call of `append!`, `prepend!` and `pushfirst!`,
[DeepCopyTest.jl](../../../test/DeepCopyTest.jl) and [DeepCopyStructTest.jl](../../../test/DeepCopyStructTest.jl) for copies, [EncodingFunctionTest.jl](../../../test/EncodingFunctionTest.jl) for bytes and texts in another form,
[EscapeFunctionTest.jl](../../../test/EscapeFunctionTest.jl) for the marks before the special characters of a text, [OperatorFunctionTest.jl](../../../test/OperatorFunctionTest.jl) for the operators and their classes, [ComposedPrintTest.jl](../../../test/ComposedPrintTest.jl) for the text of `f ∘ g` and `!f`, [NewestMethodTest.jl](../../../test/NewestMethodTest.jl) for `invokelatest`, [ClockTest.jl](../../../test/ClockTest.jl) for `strftime` in three time zones, [DateTest.jl](../../../test/DateTest.jl) for days and moments, [DateTextTest.jl](../../../test/DateTextTest.jl) for their texts with a format, and [AngleFunctionTest.jl](../../../test/AngleFunctionTest.jl), which also has 20,000 random
values for each function of an angle.

[PatternTest.jl](../../../test/PatternTest.jl) compares the regular expressions with stock Julia: 100 patterns of the editor with 102 texts each, 4,000 random patterns with 8 texts each, and wrong patterns.
[PatternCharacterTest.jl](../../../test/PatternCharacterTest.jl) compares the classes and the cases of each character. A random pattern also
draws the texts that it can find, so two of three searches have a match. The comparison `patterns` of [run-comparisons.jl](../../guide/testing-guide.md#the-random-comparisons) takes more patterns. It switches off three parts of PCRE2: its machine code, which has the fault above, and two
optimizations that change a result. When a result still differs, it asks PCRE2 again without the optimization that computes the least length of a match, because this search is slow.

[EqualValueTest.jl](../../../test/EqualValueTest.jl) compares `==`, `isequal` and `hash` of a `Some` and of a command with stock Julia, with known and with open types, as keys and in other values.

[ListLibraryTest.jl](../../../test/ListLibraryTest.jl) calls the functions for each list with four own list types and with arrays, with known and with open types, and compares each text with stock Julia.

[SetLibraryTest.jl](../../../test/SetLibraryTest.jl) makes 10,000 random series of `push!`, `in`, `length`, `isempty` and `==` with ten kinds of keys, and compares them with the `IdSet` of stock Julia. It has different keys with one hash,
and searches of the memory at each new value. [JoinedSetTest.jl](../../../test/JoinedSetTest.jl) compares the type of the keys of a set from two collections with stock Julia. [SetUseTest.jl](../../../test/SetUseTest.jl) has the use of a set in the cells of ProjecturEd and the union of lists. It also compares the machine code of a program without a set, with and without the
group in the program.

[DictionaryTest.jl](../../../test/DictionaryTest.jl) makes 10,080 random series of edits, also in loops, with a `Dict`, an `IdDict`, a `Set` and an `IdSet` and with nine kinds of keys. It compares them with a model in stock Julia that keeps the
order of the new keys. [DictionaryUseTest.jl](../../../test/DictionaryUseTest.jl) compares small programs with the dictionaries of stock Julia: each function, the prints, and own methods of `hash` that
throw. [DictionaryErrorTest.jl](../../../test/DictionaryErrorTest.jl) has the exceptions, the calls that an edit refuses, and the constructors of a program for these types. A dictionary with 2,000 keys that all
have one hash has a limit of time. [DictionaryTypeTest.jl](../../../test/DictionaryTypeTest.jl) makes dictionaries from random pairs of different types, and compares their type, their entries and
their print with stock Julia.

[RangeFormTest.jl](../../../test/RangeFormTest.jl) compares each form of `range`, and `Fix1`, with stock Julia.
[RangeTypeTest.jl](../../../test/RangeTypeTest.jl) compares the types and the sums of the same ranges. [FloatRangeTest.jl](../../../test/FloatRangeTest.jl) makes 7,512 ranges of `Float64`, with random and with hard numbers. It compares the bits of the
fields, of the items, of the sum and of parts of the range, the prints and the texts of the exceptions.

[LogTest.jl](../../../test/LogTest.jl) compares the text of a `ConsoleLogger` and of a `SimpleLogger` for each level, place, message and kind of value with stock Julia.
[LogProgramTest.jl](../../../test/LogProgramTest.jl) compares programs with own loggers, with `with_logger`, with a changed global logger and with tasks.

[OwnCollectionTest.jl](../../../test/OwnCollectionTest.jl) and [OwnEntryTest.jl](../../../test/OwnEntryTest.jl) compare a dictionary and a set of the program with stock Julia. The first one has `==`, `isequal` and `hash` in both orders, with a `Dict`, with
an `IdDict`, in another dictionary, as a key, with a NaN and with open values. It also has the folds, such as `maximum` and `sum`, of a value that has only a loop. The second one has the loops, the reads and the copies.

[PairTest.jl](../../../test/PairTest.jl) compares the values, the order and the prints of pairs with stock Julia, with exact code and with general code, and with a search of the memory at each new value.

[FileTest.jl](../../../test/FileTest.jl) compares the group `library/file.gl` in the three ways: random actions change and read a small tree of files in a new folder, and the three logs must be equal, also the texts of the exceptions.
[StreamTest.jl](../../../test/StreamTest.jl) does the same for the group `library/stream.gl`, with random actions on two files that open and close again and again.
[LibraryOutsideTest.jl](../../../test/LibraryOutsideTest.jl) compares the standard streams and the environment with those of stock Julia. An executable and a script of Julia get the same input, from a file or from a pipe that waits in the middle.

[TaskLibraryTest.jl](../../../test/TaskLibraryTest.jl) compares the groups of the tasks. A random program has up to 12 tasks with two locks, two conditions and two events, or with four channels, or it calls `asyncmap` with a function that yields, throws, and calls `asyncmap` itself. Each task takes its next action from one list, so a task that
runs too early changes each action after it. The three ways of the table above must give one log. [ThreadTest.jl](../../../test/ThreadTest.jl) compares the storage of a task with random programs, and also the names of the threads and the atomic fields. A program with timers looks at the clock before each wait, and tries again with longer pauses when the machine was too slow for its order.

## Limits of today

- **Only the functions for arrays that the cells and the JSON window call.** The text of the others is in [probe/library-of-arrays/](../../../probe/library-of-arrays/), and stock Julia gives the right results with it. They wait for the
  ranges, `AbstractVector{T}` and the lists from a rule ([the plan](../../../plan/pending/the-language-gets-the-values-of-julia.md#what-the-first-half-of-part-52-found)).
- **Functions that are missing:** `split` with a list of characters as the separator, and `rsplit` with another separator than a `Char`.
- **Kinds of values that are missing:** other numbers than `Int` and `Float64` for most functions of numbers, more than three values for `max` and `min`, and `floor` and `ceil` with another type than `Int`.
  The compiler names the methods that exist.
- **A `Char` whose bytes are not the UTF-8 of its code point** throws an error in `join`, `repeat`, `lpad`, `rpad` and `String` when it is the separator, the text, the pad or one of the characters, because the language has no way to read its bytes.
- **Time:** `join`, `repeat`, `lpad`, `rpad` and the functions for the case of a text write one byte after the other and copy the result once, and `endswith` compares one byte after the other. [The plan](../../../plan/pending/the-language-gets-the-values-of-julia.md#what-part-51-found) has the
  time of each function beside that of Julia.
