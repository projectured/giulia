# Code from other projects

Each file of Giulia that copies code from another project, or follows its rules line by line, is named here with the file of the other project,
its version and its licence. The notice of each licence is at the end.

| File of Giulia | What it takes | From | Version | Licence |
| --- | --- | --- | --- | --- |
| [probe/library-in-own-code.jl](probe/library-in-own-code.jl) | the rules of `thisind` and `nextind` of a `String` | `base/strings/string.jl` of Julia | v1.14.0-beta2 | MIT |
| [probe/library-in-own-code.jl](probe/library-in-own-code.jl) | the order of the additions of `sum` | `base/reduce.jl` of Julia | v1.14.0-beta2 | MIT |
| [probe/library-of-arrays/function.gl](probe/library-of-arrays/function.gl) | the order of the additions of `sum` | `base/reduce.jl` of Julia | v1.14.0-beta2 | MIT |
| [library/library/text.gl](library/library/text.gl) | the rules of `thisind` and `nextind` of a `String` | `base/strings/string.jl` of Julia | v1.14.0-beta2 | MIT |
| [library/library/power.gl](library/library/power.gl) | the power of two floats, `log`, `log2`, `log10` and `exp10`, with the logarithm in two parts, the exponential function and the tables of all of them | `base/special/pow.jl`, `base/special/log.jl` and `base/special/exp.jl` of Julia; the logarithm comes from `math/pow.c` of the Arm Optimized Routines | v1.14.0-beta2 | MIT |
| [library/library/power.gl](library/library/power.gl) | `cbrt` | `base/special/cbrt.jl` of Julia, which follows FDLIBM and FreeBSD | v1.14.0-beta2 | MIT and the notice of Sun |
| [library/library/trigonometry.gl](library/library/trigonometry.gl) | `sin`, `cos`, `atan`, `sind` and `cosd`, and the steps that take the quarter turns from an angle, with the table of `1 / 2π` | `base/special/trig.jl` and `base/special/rem_pio2.jl` of Julia, which follow FDLIBM | v1.14.0-beta2 | MIT and the notice of Sun |
| [library/library/trigonometry.gl](library/library/trigonometry.gl) | `hypot` | `base/math.jl` of Julia | v1.14.0-beta2 | MIT |
| [library/library/floatrange.gl](library/library/floatrange.gl) | the numbers with twice the precision, the first item, the step and the count of a range of `Float64`, its items and its sum, and the rules and the errors of `range` | `base/twiceprecision.jl` and `base/range.jl` of Julia | v1.14.0-beta2 | MIT |
| [library/library/character.gl](library/library/character.gl) | the classes, the cases and the widths of characters, which [test/make-character-tables.jl](test/make-character-tables.jl) reads from the functions of Julia | the library utf8proc, with the data of Unicode | the copy in Julia v1.14.0-beta2 | MIT and Unicode |
| [library/library/pattern.gl](library/library/pattern.gl), [library/library/match.gl](library/library/match.gl) | the texts of the errors, and the classes and the cases of characters in regular expressions, which [test/make-character-tables.jl](test/make-character-tables.jl) reads from the answers of `Regex` of Julia. The engine itself has no code of PCRE2 | the library PCRE2, with the data of Unicode | 10.49, the copy in Julia v1.14.0-beta2 | BSD and Unicode |
| [library/library/operator.gl](library/library/operator.gl) | the classes of the operators, of which [test/make-character-tables.jl](test/make-character-tables.jl) reads a part from the answers of Julia, and the rule for the characters behind an operator | `src/julia-parser.scm` and `base/meta.jl` of Julia | v1.14.0-beta2 | MIT |
| [library/library/encoding.gl](library/library/encoding.gl) | the rules of `escape_string`: which character gets which form, and when a number needs all its digits | `base/strings/io.jl` of Julia | v1.14.0-beta2 | MIT |
| [library/library/order.gl](library/library/order.gl) | the values that describe an order, and the rules of `lt`, `ord` and `ordtype` | `base/ordering.jl` of Julia | v1.14.0-beta2 | MIT |
| [library/library/fold.gl](library/library/fold.gl) | the values of `reduce_empty` and `mapreduce_empty` for a list without items | `base/reduce.jl` of Julia | v1.14.0-beta2 | MIT |
| [library/library/generator.gl](library/library/generator.gl), [library/library/sum.gl](library/library/sum.gl) | the structs `Generator`, `Filter` and `Flatten` with their fields and the steps of their loops, the types of the results of `sum`, and the texts of the errors | `base/generator.jl`, `base/iterators.jl` and `base/reduce.jl` of Julia | v1.14.0-beta2 | MIT |
| [library/library/log.gl](library/library/log.gl) | the text of a line of a `ConsoleLogger` and of a `SimpleLogger`, and the order of the questions to a logger | `base/logging/ConsoleLogger.jl` and `base/logging/logging.jl` of Julia | v1.14.0-beta2 | MIT |
| [library/library/date.gl](library/library/date.gl) | the number of a day (`totaldays`) and the year, the month and the day of a number (`yearmonthday`), and the rules and the messages for the codes of a time in a text | `stdlib/Dates/src/types.jl`, `accessors.jl`, `io.jl` and `parse.jl` of Julia. The rule of `yearmonthday` comes from "Date Algorithms" of Peter Baum | v1.14.0-beta2 | MIT |
| [runtime/FloatText.c](runtime/FloatText.c) | the algorithm Ryū and the rules of `writeshortest` for the text of a float | `base/ryu/shortest.jl` and `base/ryu/utils.jl` of Julia | v1.14.0-beta2 | Boost |
| [runtime/NumberText.c](runtime/NumberText.c) | the rules and the messages of `parse` and `tryparse`, the read of eight digits in one step, and the product of Eisel and Lemire for a float | `base/parse.jl`, `base/parsers/ints.jl` and `base/parsers/floats.jl` of Julia | v1.14.0-beta2 | MIT |
| [runtime/FloatArithmetic.c](runtime/FloatArithmetic.c) | the power of a float with a whole exponent, and `power_by_squaring` | `base/special/pow.jl` and `base/intfuncs.jl` of Julia | v1.14.0-beta2 | MIT |
| [runtime/Random.c](runtime/Random.c) | the generator xoshiro256++ with the seeds, the ranges, the arrays of floats and the state of a new task | `stdlib/Random/src/Xoshiro.jl`, `XoshiroSimd.jl`, `generation.jl` and `RNGs.jl`, and `src/task.c` of Julia | v1.14.0-beta2 | MIT |
| [runtime/Print.c](runtime/Print.c), [compiler/LanguagePrint.gl](compiler/LanguagePrint.gl) | the rules of `show` of a `Symbol`: `show_quoted_sym`, `isidentifier`, `isvalid` and `isspace` of a character, and the operator test of the parser | `base/show.jl`, `base/meta.jl` and `base/strings/unicode.jl` of Julia, and `operator?` of `src/julia-parser.scm` | v1.14.0-beta2 | MIT |
| [runtime/Print.c](runtime/Print.c) | `u8_nextchar`, which reads a character as the parser of Julia reads it | `src/support/utf8.c` of Julia | v1.14.0-beta2 | public domain |
| [runtime/SymbolText.h](runtime/SymbolText.h), [compiler/CharacterClass.gl](compiler/CharacterClass.gl) | the operators and the classes of characters of the parser, which [test/make-symbol-text.jl](test/make-symbol-text.jl) reads from it | `src/julia-parser.scm` and `src/flisp/julia_extensions.c` of Julia | v1.14.0-beta2 | MIT |

## The notice of Julia

```
MIT License

Copyright (c) 2009-2025: Jeff Bezanson, Stefan Karpinski, Viral B. Shah, and other contributors: https://github.com/JuliaLang/julia/contributors

Permission is hereby granted, free of charge, to any person obtaining
a copy of this software and associated documentation files (the
"Software"), to deal in the Software without restriction, including
without limitation the rights to use, copy, modify, merge, publish,
distribute, sublicense, and/or sell copies of the Software, and to
permit persons to whom the Software is furnished to do so, subject to
the following conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

## The notice of the Arm Optimized Routines in Julia

The logarithm of `base/special/log.jl` is adapted from <https://github.com/ARM-software/optimized-routines/blob/master/math/pow.c>, and Julia changed the form of its table. Its licence is the MIT licence too, with the
text of the notice of Julia above and this line:

```
Copyright (c) 2018-2020, Arm Limited.
```

## The notice of FDLIBM in Julia

The files `base/special/trig.jl`, `base/special/rem_pio2.jl` and `base/special/cbrt.jl` of Julia follow FDLIBM, <https://www.netlib.org/fdlibm/>, and have this notice:

```
Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.

Developed at SunPro, a Sun Microsystems, Inc. business.
Permission to use, copy, modify, and distribute this
software is freely granted, provided that this notice
is preserved.
```

## The notice of Ryū in Julia

This is the file `base/ryu/LICENSE.md` of Julia.

```
The code in this directory (base/ryu) is a derivative based on the work in the https://github.com/ulfjack/ryu repository, which allows the use of the Boost software license, included below.

Boost Software License - Version 1.0 - August 17th, 2003

Permission is hereby granted, free of charge, to any person or organization
obtaining a copy of the software and accompanying documentation covered by
this license (the "Software") to use, reproduce, display, distribute,
execute, and transmit the Software, and to prepare derivative works of the
Software, and to permit third-parties to whom the Software is furnished to
do so, all subject to the following:

The copyright notices in the Software and this entire statement, including
the above license grant, this restriction and the following disclaimer,
must be included in all copies of the Software, in whole or in part, and
all derivative works of the Software, unless such copies or derivative
works are solely in the form of machine-executable object code generated by
a source language processor.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE, TITLE AND NON-INFRINGEMENT. IN NO EVENT
SHALL THE COPYRIGHT HOLDERS OR ANYONE DISTRIBUTING THE SOFTWARE BE LIABLE
FOR ANY DAMAGES OR OTHER LIABILITY, WHETHER IN CONTRACT, TORT OR OTHERWISE,
ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
DEALINGS IN THE SOFTWARE.
```

## The notice of PCRE2

This is the notice in `pcre2.h` of the copy in Julia. The notice of the data of Unicode is [below](#the-notice-of-utf8proc-and-of-the-data-of-unicode).

```
Copyright (c) 2016-2024 University of Cambridge

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

    * Redistributions of source code must retain the above copyright notice,
      this list of conditions and the following disclaimer.

    * Redistributions in binary form must reproduce the above copyright
      notice, this list of conditions and the following disclaimer in the
      documentation and/or other materials provided with the distribution.

    * Neither the name of the University of Cambridge nor the names of its
      contributors may be used to endorse or promote products derived from
      this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
```

## The notice of utf8proc and of the data of Unicode

This is the file `LICENSE.md` of utf8proc, which Julia uses. The tables of `library/character.gl` and of `library/pattern.gl` have a part of the data in another form.

```
## utf8proc license ##

**utf8proc** is a software package originally developed
by Jan Behrens and the rest of the Public Software Group, who
deserve nearly all of the credit for this library, that is now maintained by the Julia-language developers.  Like the original utf8proc,
whose copyright and license statements are reproduced below, all new
work on the utf8proc library is licensed under the [MIT "expat"
license](http://opensource.org/licenses/MIT):

*Copyright &copy; 2014-2021 by Steven G. Johnson, Jiahao Chen, Tony Kelman, Jonas Fonseca, and other contributors listed in the git history.*

Permission is hereby granted, free of charge, to any person obtaining a
copy of this software and associated documentation files (the "Software"),
to deal in the Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, sublicense,
and/or sell copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
DEALINGS IN THE SOFTWARE.

## Original utf8proc license ##

*Copyright (c) 2009, 2013 Public Software Group e. V., Berlin, Germany*

Permission is hereby granted, free of charge, to any person obtaining a
copy of this software and associated documentation files (the "Software"),
to deal in the Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, sublicense,
and/or sell copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
DEALINGS IN THE SOFTWARE.

## Unicode data license ##

This software contains data (`utf8proc_data.c`) derived from processing
the Unicode data files. The following license applies to that data:

**COPYRIGHT AND PERMISSION NOTICE**

*Copyright (c) 1991-2007 Unicode, Inc. All rights reserved. Distributed
under the Terms of Use in http://www.unicode.org/copyright.html.*

Permission is hereby granted, free of charge, to any person obtaining a
copy of the Unicode data files and any associated documentation (the "Data
Files") or Unicode software and any associated documentation (the
"Software") to deal in the Data Files or Software without restriction,
including without limitation the rights to use, copy, modify, merge,
publish, distribute, and/or sell copies of the Data Files or Software, and
to permit persons to whom the Data Files or Software are furnished to do
so, provided that (a) the above copyright notice(s) and this permission
notice appear with all copies of the Data Files or Software, (b) both the
above copyright notice(s) and this permission notice appear in associated
documentation, and (c) there is clear notice in each modified Data File or
in the Software as well as in the documentation associated with the Data
File(s) or Software that the data or software has been modified.

THE DATA FILES AND SOFTWARE ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY
KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF
THIRD PARTY RIGHTS. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS
INCLUDED IN THIS NOTICE BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL INDIRECT OR
CONSEQUENTIAL DAMAGES, OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF
USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER
TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
PERFORMANCE OF THE DATA FILES OR SOFTWARE.

Except as contained in this notice, the name of a copyright holder shall
not be used in advertising or otherwise to promote the sale, use or other
dealings in these Data Files or Software without prior written
authorization of the copyright holder.

Unicode and the Unicode logo are trademarks of Unicode, Inc., and may be
registered in some jurisdictions. All other trademarks and registered
trademarks mentioned herein are the property of their respective owners.
```
