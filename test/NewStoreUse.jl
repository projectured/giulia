# A git repository for a test, and the servers in the language that share their programs through it.

load_helpers("GitUse", "NewServerUse")

"Call a function with the folder of a new git repository and some servers in the language, each with a store of its own."
function with_new_stores(action, count)
    mktempdir() do folder
        git(folder, "init", "-q", "-b", "main")
        add_server(servers) = length(servers) == count ? action(folder, servers) : mktempdir(store -> with_new_server(send -> add_server([servers; send]), store))
        add_server([])
    end
end
