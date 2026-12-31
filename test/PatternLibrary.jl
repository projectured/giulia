# The library with the regular expressions, and the function that makes one, for `PatternComparison.jl` and `PatternCharacterTest.jl`.

load_helpers("LanguageRun", "SmallFunctionUse")

const PATTERN_LIBRARY = string(SMALL_LIBRARY, "\n", join(map(read_library_group, ["eachsplit.gl", "pattern.gl", "match.gl", "replacement.gl"]), "\n"))

const MAKE_EXPRESSION = """
    function make_expression(pattern::String, flags::String)::Regex
        return Regex(pattern, flags)
    end
    """
