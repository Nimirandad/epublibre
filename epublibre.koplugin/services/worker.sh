#!/bin/sh
# Private job directory. Only signal the process started by this shell.
stage=$1
shift
"$@" >"$stage.log" 2>&1 &
child=$!
while kill -0 "$child" 2>/dev/null; do
    if [ -f cancel ]; then
        kill -TERM "$child" 2>/dev/null
        break
    fi
    sleep 1
done
wait "$child"
code=$?
echo "$code" >"$stage.exit"
