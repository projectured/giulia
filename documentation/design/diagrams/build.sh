#!/bin/sh
# Make the SVG picture of each diagram of this folder, with Graphviz.
cd "$(dirname "$0")" || exit 1
for f in *.dot; do dot -Tsvg "$f" -o "${f%.dot}.svg"; done
