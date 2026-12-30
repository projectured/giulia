# Fault 254 of the branch `type-of-an-open-tuple`, found on 211f8ff4d before its land. A value of an open type is a tuple with names, and a program reads a field that it does not have. The run now throws the `FieldError`
# of Julia with the exact type of the tuple, but `showerror` writes another name of the type:
#
#   get_size(value) = value.size;  get_size((a = 1,))
#   Giulia   FieldError: type @NamedTuple has no field `size`
#   Julia    FieldError: type NamedTuple has no field `size`, available fields: `a`
#
# The end of the line with the names of the fields is not in Giulia for any type, also not for a struct, so the test does not ask for it. `find_type_start` in `compiler/LanguagePrint.gl` takes the text of the type
# before its `{`, and the text of such a type starts with `@NamedTuple{`.
#
#   julia --project test/runtests.jl test/adversarial/FieldErrorOfNamedTuple.jl

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const FIELD_PROGRAM = """
    struct Holder
        size::Int
    end
    function get_size(value)
        return value.size
    end
    # Whether the text of the error starts with the name of a type. Julia also writes the names of the fields at its end.
    function names_type(value, name::String)::Bool
        try
            return get_size(value) == 0
        catch exception
            return startswith(sprint(showerror, exception), string("FieldError: type ", name, " has no field `size`"))
        end
    end
    """

const ERROR_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "list.gl", "range.gl", "array.gl", "function.gl", "text.gl", "character.gl",
                                                    "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl", "conversion.gl"]), "\n") * "\n" * TEXT_FUNCTIONS

@testset "the name of the type in the text of a FieldError" begin
    calls = ["names_type((1, 2), \"Tuple\")", "names_type((a = 1,), \"NamedTuple\")", "names_type((a = 1, b = (2, \"x\")), \"NamedTuple\")", "names_type(NamedTuple(), \"NamedTuple\")"]
    @test find_call_differences(FIELD_PROGRAM, ["string($call)" for call in calls]; library = ERROR_LIBRARY) == []
end
