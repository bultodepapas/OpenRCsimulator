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
python3 -B "$(dirname "$0")/deliver_receiver_alerts.py" "$tmp" "$dir/receiver-alerts.json"
