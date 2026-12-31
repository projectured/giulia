# The library and the functions of the programs with the forms of a matrix, for `MatrixFormTest`, `MatrixRowTest` and `CartesianIndexTest`.

load_helpers("LibraryCalls", "MatrixPrograms")

const FORM_LIBRARY = string(MATRIX_LIBRARY, "\n", read_groups("cartesian.gl", "eachsplit.gl"))

const FORM_FUNCTIONS = """
    function hide(value)::Any
        return value
    end
    mutable struct Counter
        count::Int
    end
    function count_up!(counter::Counter)
        counter.count = counter.count + 1
        return counter.count
    end
    function describe(value)
        return string(typeof(value), " ", value, "; ")
    end
    function make_list(counter::Counter, items::Vector{Int})
        count_up!(counter)
        return items
    end
    """

"The bodies with another result in Giulia than in stock Julia, in programs of at most 35 bodies. `functions` is the text of more functions that the bodies call."
compare_form_bodies(bodies, functions = "") = compare_matrix_bodies(bodies; library = FORM_LIBRARY, text = FORM_FUNCTIONS * functions, size = 35, open_size = 35)
