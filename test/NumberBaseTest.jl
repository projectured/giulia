# `parse(T, text; base = 16)` and `tryparse(T, text; base = 16)`: the number in a text or in a character whose digits have another base than 10. The library reads the digits (`library/parse.gl`). Each result
# and each exception is compared with the one of stock Julia.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const WHOLE_TYPES = ["Int", "Int32", "Int16", "Int8", "UInt64", "UInt32", "UInt16", "UInt8", "Bool"]

const BASE_FUNCTIONS = """
    const BASED_TEXTS = ["ff", "FF", "1f", " - 7f ", "+7f", "-1", "-80", "-81", "0x1f", "zZ", "12 3", "1 g", "é", "1é", "", "  ", "-", "7fffffffffffffff", "8000000000000000", "-8000000000000000", "-8000000000000001",
                         "ffffffffffffffff", "10000000000000000", "1ffg", "100 100", "\\u2003ff\\u2003", "0", "1", "01", "true", " false ", "t", "101", "9"]
    const NUMBER_BASES = Any[2, 8, 10, 16, 36, 37, 62, 1, 63, -3, 0x10, nothing]
    hide(value)::Any = value
    function describe(value)
        return string(typeof(value), " ", value, "; ")
    end
    function try_call(call::Function)::String
        try
            return describe(call())
        catch exception
            return string("throws ", first(split(sprint(showerror, exception), '\\n')), "; ")
        end
    end
    """

const BASE_BODIES = [
    ["parts = String[]\nfor text in BASED_TEXTS\nfor base in NUMBER_BASES\npush!(parts, try_call(() -> parse($type, text; base = base)))\npush!(parts, try_call(() -> tryparse($type, text; base)))\nend\nend\nreturn join(parts)" for type in WHOLE_TYPES];
    ["parts = String[]\nfor type in Any[$(join(WHOLE_TYPES, ", "))]\nfor text in Any[\"ff\", SubString(\"x101\", 2), 'a', '1', nothing]\npush!(parts, try_call(() -> parse(type, text; base = 16)))\nend\nend\nreturn join(parts)",
     "parts = String[]\nfor character in \"09azAZé \"\nfor base in Any[2, 16, 36, 37, 62, 1, 0x10]\n$(join(("push!(parts, try_call(() -> parse($type, character; base)))\n" for type in WHOLE_TYPES)))end\nend\nreturn join(parts)",
     "return string(parse(Int, \"ff\", base = 16), \" \", tryparse(UInt16, SubString(\"xff\", 2); base = 16), \" \", [parse(UInt8, part; base = 16) for part in [\"0a\", \"ff\"]], parse(Int, \"-101\"; base = 2) + 1)",
     "digits = \"1b\"\nreturn join([parse(Int, digits[place:place]; base = 16) / 15 for place in 1:2], \",\")"]]

@testset "a number with a base is that of stock Julia" begin
    @test compare_bodies(string(CALL_LIBRARY, "\n", read_groups("parse.gl", "iterator.gl", "generator.gl")), BASE_FUNCTIONS, BASE_BODIES; forget = text -> replace(text, "Core.TypeEgal{" => "Type{", r"(MethodError: [^\n]*)\n.*"s => s"\1")) == []
end

@testset "a base needs the library, and no other keyword is there" begin
    find_messages(text) = last.(find_errors(ask_about(text)))
    @test any(contains("needs the group `library/parse.gl` of the library"), find_messages("f(text::String) = parse(Int, text; base = 16)\n"))
    reading = Compiler.read_definitions("f(text::String) = parse(Int, text; digits = 2)\ng(text::String) = tryparse(Int; base = 2)\n", Compiler.make_program().names)
    @test reading.error_messages == ["`parse(Int, text; digits = 2)`: `parse` takes only the keyword `base`, as in `parse(Int, text; base = 16)`", "`tryparse(Int; base = 2)`: `tryparse` takes only the keyword `base`, as in `tryparse(Int, text; base = 16)`"]
end
