#!/bin/sh
# Deliver the independent monitor's bounded incident history to the operator account.
set -eu
umask 077
dir=${XDG_DATA_HOME:-"$HOME/.local/share"}/openrc/operator-telemetry
mkdir -p "$dir"
tmp=$(mktemp "$dir/.receiver-alerts.XXXXXX")
trap 'rm -f "$tmp"' EXIT
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=10 -- "${OPENRC_STATS_MONITOR_HOST:?}" \
    cat /var/lib/openrc-receiver-alerts/inbox.json > "$tmp"
python3 -c 'import json, sys; d=json.load(open(sys.argv[1])); assert isinstance(d["events"],list) and isinstance(d["active"],dict)' "$tmp"
mv -f "$tmp" "$dir/receiver-alerts.json"
