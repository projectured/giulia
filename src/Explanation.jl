# The first compiler makes no code for a traced run. `bridge/src/Explanation.jl` has the command for the compiler in its own language.

answer_explanation!(::Server, ::String, ::String) = throw(RequestException("the first compiler can not explain a result"))
