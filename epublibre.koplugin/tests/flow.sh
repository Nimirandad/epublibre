#!/bin/sh
set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
mkdir -p "$d/services" "$d/META-INF"
cp services/worker.sh "$d/services/"
printf application/epub+zip >"$d/mimetype"
printf '<container/>' >"$d/META-INF/container.xml"
(cd "$d" && zip -q0 fixture.epub mimetype META-INF/container.xml)
texlua tests/flow.lua "$d"
