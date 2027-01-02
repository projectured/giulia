# A list from a rule without brackets: the calls with a text, such as `join(c for c in text if c != ' ')`. `GeneratorTest` has the calls with a list of numbers.

load_helpers("GeneratorUse")

test_rules(("text",))
