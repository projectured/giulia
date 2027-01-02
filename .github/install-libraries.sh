#!/bin/bash
# Installs the libraries of the system that the tests need on a machine of GitHub. `bubblewrap` and SDL2 are only for two tests, which a machine without them skips.
#
#   .github/install-libraries.sh                       download the packages and install them
#   .github/install-libraries.sh <folder>              install the packages of the folder. Without packages there, or when they do not fit to the machine, download them
#   .github/install-libraries.sh --download <folder>   only put the packages into the folder
#
# The workflow keeps the folder in the cache of GitHub, for each version of the machine. Most of the download is the lists of all packages of the system, and not the packages.
# It needs about 10 s, but sometimes a server sends for minutes with almost no speed. So a try has 60 s, and the next one keeps the files that are complete.
set -eu
libraries=(libsqlite3-0 libllvm22 bubblewrap libsdl2-2.0-0)
install=(apt-get install -y -q --no-install-recommends)
download() {
    for try in 1 2; do
        sudo timeout 60 sh -c 'apt-get update -q && "$@"' sh "${install[@]}" --download-only "$@" "${libraries[@]}" && return
        echo "try $try of the download did not end in 60 s"
    done
    return 1
}
if [ "${1:-}" = --download ]; then
    mkdir -p "$2/partial"
    download -o "Dir::Cache::archives=$(realpath "$2")"
    exit
fi
packages=("${1:-/none}"/*.deb)
if [ -f "${packages[0]}" ]; then
    sudo "${install[@]}" --no-download "${packages[@]}" && exit
    echo "the packages of the folder do not fit to this machine"
fi
download || true
sudo "${install[@]}" "${libraries[@]}"
