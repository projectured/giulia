# A list from a rule without brackets, such as `sum(x * x for x in items if x > 1)`: the calls with a list of numbers or with a text. `GeneratorValueTest` and `GeneratorPairTest` have the
# calls with other values, and `GeneratorErrorTest` has what the language refuses.

load_helpers("GeneratorUse")

test_rules(("numbers", "text"))
