#!/usr/bin/env bash
# Run in the disposable native test directory prepared by test_echo.sh.
set -euo pipefail
root=$1
work=$PWD
./club 127.0.0.1 >relay.log 2>&1 &
relay=$!
# shellcheck disable=SC2317 # Invoked by the EXIT trap.
cleanup_four() {
    kill "$relay" 2>/dev/null || true
    wait "$relay" 2>/dev/null || true
    cat "$work/relay.log"
}
trap cleanup_four EXIT
for ((i=0;i<100;i++)); do
    if grep -q '^PORT ' relay.log; then break; fi
    kill -0 "$relay"
    sleep .1
done
port=$(awk '/^PORT / {print $2; exit}' relay.log)
[[ $port =~ ^[0-9]+$ ]]
cp "$root/research/multiplayer-public-beta/four_runner.gd" .
jobs=()
for id in 1 2 3 4; do
    pilot="$work/pilot$id"
    printf '127.0.0.1\n%s\n' "$port" >"$pilot/endpoint"
    HOME="$pilot" XDG_DATA_HOME="$pilot/data" XDG_CONFIG_HOME="$pilot/config" XDG_CACHE_HOME="$pilot/cache" \
        OPENRC_MP_INVITATION="$pilot" python3 "$root/tools/godot/run_checked.py" \
        --timeout 300 --label "club-four-$id" --require-text 'MP-PUB four pilots PASS' -- \
        "$OPENRC_GODOT" --headless --path "$OPENRC_MP_APP" --audio-driver Dummy \
        --script "$work/four_runner.gd" >"$work/pilot$id.log" 2>&1 &
    jobs+=("$!")
done
result=0
for id in 1 2 3 4; do
    wait "${jobs[id-1]}" || result=1
    cat "$work/pilot$id.log"
done
if (( result == 0 )); then
    for ((i=0;i<60;i++)); do
        if [[ $(grep -c '^Released subject ' relay.log) == 5 ]]; then break; fi
        kill -0 "$relay"
        sleep .1
    done
    for id in 1 2 3 4 5; do
        grep -q "^Admitted subject $id at revision " relay.log
        grep -qx "Released subject $id" relay.log
    done
    if grep -q '^Closing Club slot ' relay.log; then
        echo "Unexpected relay rejection during four-pilot flight" >&2
        result=1
    fi
fi
exit "$result"
