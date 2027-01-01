#!/bin/sh
set -eu
umask 077
unset OPENRC_VR_HANGAR OPENRC_DEBUG_BRIDGE OPENRC_VR_DEMO_LOOK SIMXR_DATA_DIR SIMXR_AUTOMATION_ONLY
export OPENRC_TELEMETRY_DISABLE=1
incomplete() {
    echo "Extract the entire OpenRC VR ZIP into a new writable folder." >&2
    exit 1
}
usage() {
    echo "Usage: sh start-vr.sh [headset|desktop|check]" >&2
    exit 2
}
if [ "$#" -gt 1 ]; then usage; fi
mode=${1-}
case "$mode" in
    check|desktop|headset) ;;
    '')
        if [ ! -t 0 ] || [ ! -t 1 ]; then usage; fi
        cat <<'MENU'

  OPENRC SIMULATOR     /     VR HANGAR 04
  -------------------------------------------------------

    1   Play with my headset    Active PC OpenXR runtime
    2   Desktop and controls    Try without a headset

    0   Exit

  Highly experimental. Headset behavior is unverified.
  Start seated. Stop if uncomfortable.

MENU
        while true; do
            printf '  Choose 1, 2 or 0  '
            read -r choice || exit 0
            case "$choice" in
                1) mode=headset; break ;;
                2) mode=desktop; break ;;
                0) exit 0 ;;
            esac
        done ;;
    *) usage ;;
esac
cd -P -- "$(dirname -- "$0")/OpenRC" || incomplete
# Some ZIP extractors drop the Unix executable bit.
require_executable() {
    if [ ! -f "$1" ] || [ ! -s "$1" ] || [ -L "$1" ]; then incomplete; fi
    [ -x "$1" ] || chmod u+x "$1" || incomplete
}
require_executable openrc-simulator-vr.x86_64
if [ "$mode" = desktop ]; then
    # Setup remains available without the native XR helper or shortcuts.
    exec ./openrc-simulator-vr.x86_64 --xr-mode off --rendering-method gl_compatibility --rendering-driver opengl3 -- --vr-setup
fi
require_executable openrc-vr.sh
require_executable openrc-vr-hangar.sh
for file in libopenrc_vr_exit.so override.cfg app_state/vr_hangar.gd app_state/vr_hangar.tscn app_state/vr_hangar_actions.tres; do
    if [ ! -f "$file" ] || [ ! -s "$file" ] || [ -L "$file" ]; then incomplete; fi
done
if [ "$mode" = check ]; then exec ./openrc-vr-hangar.sh check; fi
exec ./openrc-vr-hangar.sh
