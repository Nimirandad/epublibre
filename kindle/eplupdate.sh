#!/bin/sh
# Name: ePubLibre Update
# Author: Nimirandad
set -eu
umask 077
us=/mnt/us
registry=/usr/share/app/kpp_sys_cmds.json
url=https://github.com/Nimirandad/epublibre/releases/latest/download
live="$us/koreader/plugins/epublibre.koplugin/ui/app.lua"
out="$us/epl-update.zip"
status="$us/epl-update.txt"
mode="Library only"
say() {
    printf '%s\n%s\n' "$mode" "$1" > "$status"
    if command -v eips >/dev/null 2>&1; then
        eips 1 4 "$mode                        " 2>/dev/null || :
        eips 1 5 "$1       " 2>/dev/null || :
    fi
}
# A private temporary copy shadows only this file, until reboot.
register() {
    [ -r "$registry" ] && [ -f "$0" ] && [ "$(id -u)" = 0 ] || return 1
    if grep -Fq '";eplupdate"' "$registry"; then
        grep -Fq '";eplupdate":"/bin/sh /tmp/eplcmd.' "$registry" || return 1
        return 0
    fi
    d=$(mktemp -d /tmp/eplcmd.XXXXXX) || return 1
    cp "$0" "$d/run.sh" || return 1
    # Require a nonempty flat JSON map of string values, as used by KPP.
    awk -v dir="$d" '
    {s=s $0 " "}
    END {
        if(s !~ /^[[:space:]]*[{]/ || s !~ /[}][[:space:]]*$/) exit 1
        t=s
        gsub(/"([^"\\]|\\.)*"/,"S",t)
        gsub(/[[:space:]]/,"",t)
        if(t !~ /^[{]S:S(,S:S)*[}]$/) exit 1
        sub(/[{]/,"{\";eplupdate\":\"/bin/sh " dir "/run.sh\",",s)
        print s
    }' "$registry" > "$d/map" || return 1
    chmod 644 "$d/map" || return 1
    mount -o bind "$d/map" "$registry" || return 1
    grep -Fq '";eplupdate"' "$registry"
}
case "$0" in
    /tmp/eplcmd.*/run.sh) mode=";eplupdate" ;;
    *) if register 2>/dev/null; then mode=";eplupdate registered"; fi ;;
esac
work=$(mktemp -d "$us/.eplupdate.XXXXXX") || exit 1
trap 'rm -f "$work/hash" "$work/zip" "$work/app"; rmdir "$work" || :' EXIT
fail() { say "$1"; exit 1; }
get() {
    curl -q -fsSL --proto '=https' --proto-redir '=https' --max-redirs 5 --connect-timeout 8 --max-time 45 --max-filesize "$2" -o "$work/$1" "$url/epl-update.zip$3"
}
say "Checking GitHub..."
get hash 256 .sha256 || fail "GitHub error. Check Wi-Fi."
read -r sum name < "$work/hash" || fail "Bad checksum file."
[ "$name" = epl-update.zip ] && [ "${#sum}" = 64 ] || fail "Bad checksum."
case "$sum" in *[!a-f0-9]*) fail "Bad checksum.";; esac
digest() { sha256sum "$1" | cut -c1-64; }
if [ -f "$out" ] && [ "$(digest "$out")" = "$sum" ]; then
    say "Latest ZIP already saved."; exit 0
fi
get zip 524288 '' || fail "Download failed."
[ "$(digest "$work/zip")" = "$sum" ] || fail "SHA-256 mismatch."
unzip -p "$work/zip" app.lua > "$work/app" || fail "Invalid ZIP."
version() { head -n 1 "$1" | awk '$1=="--" && $2=="ePubLibre" && $3~/^[0-9]+[.][0-9]+[.][0-9]+$/ {print $3}'; }
new=$(version "$work/app")
[ -n "$new" ] || fail "Invalid version."
if [ -f "$live" ]; then
    old=$(version "$live")
    if [ -n "$old" ] && awk -v a="$old" -v b="$new" 'BEGIN{split(a,x,"[.]");split(b,y,"[.]");for(i=1;i<=3;i++)if(x[i]+0!=y[i]+0)exit (x[i]+0<y[i]+0);exit 0}'; then
        say "Already up to date: $old"; exit 0
    fi
fi
[ ! -d "$out" ] && mv -f "$work/zip" "$out" || fail "Cannot save ZIP."
say "Verified $new. ZIP saved."
