# The tables of names of the compiler against those of Julia: the names that no function can have, and the order of the operators.

load_test_definitions("NamesTest", "find_julia_names")

compare_names() = load_test_definitions("NamesTest", "the names of the compiler")
