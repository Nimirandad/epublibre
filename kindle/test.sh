#!/bin/sh
set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
export fixture="$PWD/dist"
export PATH="$d:$PATH"
mkdir -p "$d/koreader/plugins/epublibre.koplugin/ui"
sed "s|^us=.*|us=$d|;s|^registry=.*|registry=$d/registry|;s|/tmp/eplcmd|$d/eplcmd|g" kindle/eplupdate.sh > "$d/update"
printf '{";dm":"/usr/bin/dm.sh",";foo":"example"}' > "$d/registry"
printf '#!/bin/sh\necho 0\n' > "$d/id"
printf '#!/bin/sh\ncp "$3" "$4"\n' > "$d/mount"
cat > "$d/curl" <<'MOCK'
#!/bin/sh
while [ "$1" != -o ]; do shift; done
cp "$fixture/${3##*/}" "$2"
if [ "${bad:-}" = yes ]; then case "$2" in */zip) echo bad >> "$2";; esac; fi
MOCK
chmod +x "$d/id" "$d/mount" "$d/curl"
echo old > "$d/epl-update.zip"
if bad=yes sh "$d/update"; then exit 1; fi
grep -q 'mismatch' "$d/epl-update.txt"
grep -q old "$d/epl-update.zip"
python3 - "$d/registry" <<'PY'
import json,sys
m=json.load(open(sys.argv[1]))
assert m.pop(';eplupdate').endswith('/run.sh')
assert m=={';dm':'/usr/bin/dm.sh',';foo':'example'}
PY
sh "$d"/eplcmd.*/run.sh
cmp "$d/epl-update.zip" dist/epl-update.zip
sh "$d/update"
grep -q 'already saved' "$d/epl-update.txt"
rm "$d/epl-update.zip"
cp dist/app.lua "$d/koreader/plugins/epublibre.koplugin/ui/app.lua"
echo malformed > "$d/registry"
sh "$d/update"
grep -q 'Already up to date' "$d/epl-update.txt"
grep -q 'Library only' "$d/epl-update.txt"
test ! -f "$d/epl-update.zip"
echo 'Scriptlet and simulated registration OK'
