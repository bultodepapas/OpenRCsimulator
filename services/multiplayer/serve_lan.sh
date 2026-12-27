#!/usr/bin/env bash
# The test runner supplies an isolated directory. The standalone launcher
# supplies the relay executable and needs fresh credentials on every start.
set -euo pipefail
umask 077
address=$1
executable=${2:-./club}
room=
relay=
cleanup() {
    if [[ -n $relay ]]; then
        kill "$relay" 2>/dev/null || true
        wait "$relay" 2>/dev/null || true
    fi
    if [[ -n $room ]]; then rm -rf -- "$room"; fi
}
trap cleanup EXIT
trap 'exit 0' INT HUP TERM
if [[ $# == 2 ]]; then
    [[ $executable == /* && $HOME == /* ]]
    room=$(mktemp -d "$HOME/.openrc-room.XXXXXXXX")
    cd "$room"
    "$(dirname "$executable")/trial_credentials.sh" >credentials.log 2>&1 || {
        echo "Cannot issue invitations. Check OpenSSL 3 is installed." >&2
        exit 1
    }
fi
[[ -x $executable && -f pilot4.der && -f server.key ]]
"$executable" "$address" >relay.log &
relay=$!
for ((i=0; i<50; ++i)); do
    if grep -q '^PORT ' relay.log; then break; fi
    kill -0 "$relay" 2>/dev/null || exit 1
    sleep .1
done
port=$(awk '/^PORT / {print $2; exit}' relay.log)
[[ $port =~ ^[0-9]+$ ]]
for id in 1 2 3 4; do
    printf '%s\n%s\n' "$address" "$port" >"pilot$id/endpoint"
    echo "Private invitation for pilot $id at $PWD/pilot$id"
done
echo "Club ready. Keep each invitation private. Press Ctrl+C to close the room."
while kill -0 "$relay" 2>/dev/null; do
    if grep -q '^Admitted subject ' relay.log; then
        echo "First pilot admitted. The other pilots can join now."
        break
    fi
    sleep 1
done
wait "$relay"
