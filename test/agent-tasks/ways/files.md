# The way of work: files

The program is a project of Julia in this folder, which is a git repository. Its files are in `source/`, and `Shop.jl` includes them. The program uses no
package.

| You want to | Do |
| --- | --- |
| run all tests | `julia run-tests.jl` |
| run some tests | `julia run-tests.jl test_is_before test_add_days` |
| try code | `julia -e 'include("Shop.jl"); println(print_invoice(make_sample_shop(), 3))'` |
| see what changed | `git log -p main`, or `git diff <branch> main` when the task names a branch |
| bring a branch into `main` | `git merge <branch>` |

The branch `main` is checked out. The files that `Shop.jl` includes are your result, as they are in this folder at the end. A commit is not necessary.
