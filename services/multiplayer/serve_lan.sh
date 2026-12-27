#!/usr/bin/env bash
# Called by test_echo.sh in a private temporary directory on the relay.
set -euo pipefail
address=$1
[[ -x club && -f pilot2.der && -f server.key ]]
./club "$address" >relay.log &
relay=$!
trap 'kill "$relay" 2>/dev/null || true; wait "$relay" 2>/dev/null || true' EXIT
for ((i=0; i<50; ++i)); do
    if grep -q '^PORT ' relay.log; then break; fi
    kill -0 "$relay" 2>/dev/null || exit 1
    sleep .1
done
port=$(awk '/^PORT / {print $2; exit}' relay.log)
[[ $port =~ ^[0-9]+$ ]]
for id in 1 2; do
    printf '%s\n%s\n' "$address" "$port" >"pilot$id/endpoint"
    echo "Private invitation for pilot $id at $PWD/pilot$id"
done
echo "Club ready. Keep each invitation private. Press Ctrl+C to close the room."
while kill -0 "$relay" 2>/dev/null; do
    if grep -q '^Admitted subject ' relay.log; then
        echo "First pilot admitted. The second automated pilot can start now."
        break
    fi
    sleep 1
done
wait "$relay"
