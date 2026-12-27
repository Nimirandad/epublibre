set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
cat > "$d/curl" <<'MOCK'
#!/bin/sh
cfg=$(cat)
args="$*"
while [ "$1" != "-o" ]; do shift; done
out=$2
case "$args" in
 *releases/latest*) printf manifest > "$out"; printf '200 ';;
 *releases/assets/124*) [ -z "$cfg" ] || exit 1
 printf '302 https://release-assets.githubusercontent.com/test';;
 *) [ "$cfg" = 'url = "https://release-assets.githubusercontent.com/test"' ] || exit 1
 cp "$MOCKDIR/fixture" "$out"; printf '200';;
esac
MOCK
chmod +x "$d/curl"
MOCKDIR="$d" PATH="$d:$PATH" texlua tests/releases.lua "$d"
