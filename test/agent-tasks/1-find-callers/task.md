# Which functions does a change of the rounding reach?

The function `compute_part` rounds half a cent up. The shop thinks about another rule, where half a cent goes to the even cent. This change can
change the result of each function that calls `compute_part`, directly or through other functions.

Write the names of all these functions as the answer, one name on each line. Leave out `compute_part` itself. Leave out the tests, and
`get_sample_total`, because only tests use it.

Do not change the program.
