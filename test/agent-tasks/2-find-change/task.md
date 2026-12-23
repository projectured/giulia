# Which change moved the total of an order?

The branch `release` has the program that the shop uses. The branch `main` has the work since then. Some of its changes give the shop new rules. The
others must only make the code simpler.

In `release`, `print_invoice(make_sample_shop(), 3)` shows the total 111.91 EUR. In `main`, the same call shows 111.65 EUR, and nobody wanted
this difference. It comes from the change of one function.

Write the name of this function as the answer. Do not change the program.
