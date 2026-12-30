#!/bin/bash
# Installs the libraries of the system that the tests need on a machine of GitHub. `bubblewrap` and SDL2 are only for two tests, which a machine without them skips.
#
# The download needs about 10 s, but sometimes a server sends for minutes with almost no speed. So a try has 60 s, and the next one keeps the files that are complete.
set -eu
libraries=(libsqlite3-0 libllvm22 bubblewrap libsdl2-2.0-0)
for try in 1 2; do
    sudo timeout 60 sh -c 'apt-get update -q && apt-get install -y -q --no-install-recommends --download-only "$@"' sh "${libraries[@]}" && break
    echo "try $try of the download did not end in 60 s"
done
sudo apt-get install -y -q --no-install-recommends "${libraries[@]}"
