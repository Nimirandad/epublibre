#!/bin/sh
set -eu
python3 build.py
sh kindle/test.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp -R epublibre.koplugin "$tmp/plugin"
cp dist/app.lua "$tmp/plugin/ui/app.lua"
mkdir -p "$tmp/cache" "$tmp/plugin/data"
cd "$tmp/plugin"
if [ ! -f data/epl.tsv ]; then
  awk 'BEGIN{print "14612\tLegión emperador\tSanderson\tlegion emperador sanderson"; for(i=1;i<=1600;i++) print i "\tLa prueba\tAutor\tla prueba autor"}' > data/epl.tsv
fi
texlua tests/run.lua
texlua tests/reader.lua
texlua tests/dht.lua "$tmp"
sh tests/releases.sh
sh tests/flow.sh
