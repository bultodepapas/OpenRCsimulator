#!/bin/sh
set -eu
umask 077
cd -P -- "$(dirname -- "$0")"
if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ "$1" != check ]; }; then
    echo "Usage: ./openrc-vr-hangar.sh [check]" >&2
    exit 2
fi
for file in override.cfg app_state/vr_hangar.gd app_state/vr_hangar.tscn app_state/vr_hangar_actions.tres; do
    test -s "$file" || { echo "Missing $file. Extract the entire Hangar add-on." >&2; exit 1; }
done
./openrc-vr.sh check
if [ "$#" -eq 1 ]; then exit 0; fi
export OPENRC_TELEMETRY_DISABLE=1 OPENRC_VR_HANGAR=1
unset OPENRC_DEBUG_BRIDGE OPENRC_VR_DEMO_LOOK SIMXR_DATA_DIR SIMXR_AUTOMATION_ONLY
profile="${XDG_DATA_HOME:-$HOME/.local/share}/OpenRC Simulator VR"
mkdir -p -- "$profile"
trial=$(mktemp -d -- "$profile/hangar-XXXXXXXX")
echo "Highly experimental. Headset behavior is unverified. Stop if uncomfortable."
echo "F12 switches view. Ctrl+End recalls the screen. Local log: $trial/hangar.log"
exec ./openrc-simulator-vr.x86_64 --log-file "$trial/hangar.log" \
    --xr-mode on --rendering-method mobile --rendering-driver vulkan
