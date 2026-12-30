START=''
# No macro runs yet, so each test here is blocked. What can be checked: a merge brings the macro and what its code names, and `--reached-by` names an edit of them.
GROW='function grow(number::Int)::Int\n    return number + 1\nend\n\n'
MACRO='macro grown(target)\n    return quote\n        grow($target)\n    end\nend\n\n'
CASES=[
('the macro',GROW+MACRO+'function test_a()::Bool\n    return @grown(1) == 2\nend\n',['macro grown(target)\n    return quote\n        $target\n    end\nend\n'],['@grown']),
('the function in the quote',GROW+MACRO+'function test_a()::Bool\n    return @grown(1) == 2\nend\n',['function grow(number::Int)::Int\n    return number + 2\nend\n'],['grow(Int)']),
('a function between',GROW+MACRO+'function use(number::Int)::Int\n    return @grown(number)\nend\n\nfunction test_a()::Bool\n    return use(1) == 2\nend\n',['macro grown(target)\n    return quote\n        $target\n    end\nend\n'],['@grown']),
('a helper of the macro',GROW+'function make_code(target)\n    return quote\n        grow($target)\n    end\nend\n\nmacro grown(target)\n    return make_code(target)\nend\n\nfunction test_a()::Bool\n    return @grown(1) == 2\nend\n',['function make_code(target)\n    return target\nend\n'],['make_code(Any)']),
('a macro in a macro',GROW+MACRO+'macro twice(target)\n    return quote\n        @grown(@grown($target))\n    end\nend\n\nfunction test_a()::Bool\n    return @twice(1) == 3\nend\n',['macro grown(target)\n    return quote\n        $target\n    end\nend\n'],['@grown']),
('a second method of the macro',GROW+MACRO+'macro grown(first, second)\n    return quote\n        grow($first) + $second\n    end\nend\n\nfunction test_a()::Bool\n    return @grown(1, 2) == 4\nend\n',['macro grown(first, second)\n    return quote\n        $first + $second\n    end\nend\n'],['@grown']),
('a test beside a macro',GROW+MACRO+'function other()::Int\n    return @grown(1)\nend\n\nfunction test_a()::Bool\n    return grow(1) == 2\nend\n',['function grow(number::Int)::Int\n    return number + 2\nend\n'],['grow(Int)'])]
