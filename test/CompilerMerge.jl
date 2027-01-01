# A program that takes the compiler from the branch `giulia-compiler`, for `RunCodeProgramTest`, which checks the merge, and for `PreparedMerge`, which keeps a store with it.

load_helpers("RunCodePrograms")

"The compiler has a struct and a function with these names too."
const NAMES_OF_COMPILER = """
    struct Node
        name::String
    end

    function get_text(node::Node, count::Int)
        return string(node.name, count)
    end
    """

"""
Two types of which the finished code makes no value. It names `Tagged` only as the type of a method that an open call can select, so its file does not have the constructor. It names `Checked` only in a test.
"""
const UNUSED_TYPES = """
    struct Tagged
        text::String
        function Tagged(text)
            return new(string("tag ", text))
        end
    end

    struct Checked
        text::String
        function Checked(text)
            return new(string("checked ", text))
        end
    end

    @noinline function has_mark(value)::Bool
        return value isa Checked
    end

    @noinline function has_mark(value::Tagged)::Bool
        return true
    end
    """

"The program before the merge."
const MERGE_PROGRAM = join([replace(RUN_CODE_PROGRAM, "elseif text == \"lists\"" => "elseif has_mark(Any[text][1])\n                return\n            elseif text == \"lists\""), NAMES_OF_COMPILER, UNUSED_TYPES], '\n')
const MERGE_COMMAND = ("merge", "giulia-compiler", "main", "--only", "run_code", "parse_code", "parse_written_code", "convert_julia_code", "--with-used")

"Give the branch `main` the program, and merge the compiler into it. Return the code and the answer of both commands."
merge_compiler(send) = (send("set", "main"; input = MERGE_PROGRAM, limit = 120), send(MERGE_COMMAND...; limit = 120))

"Whether the answer of the merge names no error."
has_good_merge((code, answer)) = code == 0 && contains(answer, "\"errors\": []") && contains(answer, "\"blocked_count\": 0")
