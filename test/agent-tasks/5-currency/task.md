# Each shop has its own currency

The constant `CURRENCY` gives the currency of all amounts. Change the program so that each shop has its own currency:

- `Shop` gets the new last field `currency::String`, with a value such as `"EUR"`.
- `format_money` gets the currency as its new last argument. The constant `CURRENCY` goes away.
- A function that gets a shop and needs the currency takes it from the shop. Its arguments stay as they are.
- Each other function that needs the currency gets the new last argument `currency::String`.
- `make_sample_shop` and `make_large_shop` make shops with the currency `"EUR"`.

With `"EUR"`, each text that the program makes stays the same. Adapt the tests to the new arguments.
