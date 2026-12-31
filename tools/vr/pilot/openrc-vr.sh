#!/bin/sh
# The active OpenXR runtime belongs to the user. Never install or select one.
set -eu
umask 077
cd -P -- "$(dirname -- "$0")"
game=./openrc-simulator-vr.x86_64
if [ "$#" -gt 1 ]; then
    echo "Usage: ./openrc-vr.sh [setup|check]" >&2
    exit 2
fi
if [ ! -x "$game" ] || [ ! -r ./libopenrc_vr_exit.so ]; then
    echo "Extract the full ZIP and check executable permissions. See README-Linux.txt." >&2
    exit 1
fi
export OPENRC_TELEMETRY_DISABLE=1
unset OPENRC_DEBUG_BRIDGE OPENRC_VR_DEMO_LOOK SIMXR_DATA_DIR SIMXR_AUTOMATION_ONLY
case "${1-}" in
    check) echo "Game and exit library found. No game launched."; exit 0 ;;
    setup) exec "$game" --xr-mode off --rendering-method gl_compatibility --rendering-driver opengl3 -- --vr-setup ;;
    '') ;;
    *) echo "Usage: ./openrc-vr.sh [setup|check]" >&2; exit 2 ;;
esac
echo "Highly experimental. Headset behavior is unverified. Stop if uncomfortable."
profile="${XDG_DATA_HOME:-$HOME/.local/share}/OpenRC Simulator VR"
mkdir -p -- "$profile"
trial=$(mktemp -d -- "$profile/trial-XXXXXXXX")
echo "Local log: $trial/pilot.log"
exec "$game" --log-file "$trial/pilot.log"
