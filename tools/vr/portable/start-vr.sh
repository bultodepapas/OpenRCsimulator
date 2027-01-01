#!/bin/sh
set -eu
umask 077
unset OPENRC_VR_HANGAR
export OPENRC_TELEMETRY_DISABLE=1
incomplete() {
    echo "Extract the entire OpenRC VR ZIP into a new writable folder." >&2
    exit 1
}
if [ "$#" -gt 1 ]; then exit 2; fi
case "${1-}" in
    ''|check|desktop|headset) ;;
    *) echo "Usage: sh start-vr.sh [headset|desktop|check]" >&2; exit 2 ;;
esac
cd -P -- "$(dirname -- "$0")/OpenRC" || incomplete
for file in openrc-vr.sh openrc-vr-hangar.sh openrc-simulator-vr.x86_64 libopenrc_vr_exit.so \
    override.cfg app_state/vr_hangar.gd app_state/vr_hangar.tscn app_state/vr_hangar_actions.tres; do
    if [ ! -f "$file" ] || [ ! -s "$file" ] || [ -L "$file" ]; then incomplete; fi
done
# Some ZIP extractors drop the Unix executable bit.
for file in openrc-vr.sh openrc-vr-hangar.sh openrc-simulator-vr.x86_64; do
    [ -x "$file" ] || chmod u+x "$file" || incomplete
done
case "${1-}" in
    check) exec ./openrc-vr-hangar.sh check ;;
    desktop) exec ./openrc-vr.sh setup ;;
    headset) exec ./openrc-vr-hangar.sh ;;
esac
if ! [ -t 0 ] || ! [ -t 1 ]; then
    exec ./openrc-vr-hangar.sh
fi
cat <<'MENU'

  OPENRC SIMULATOR     /     VR HANGAR 03
  -------------------------------------------------------

    1   Play with my headset    Active PC OpenXR runtime
    2   Desktop and controls    Try without a headset

    0   Exit

  Highly experimental. Headset behavior is unverified.
  Start seated. Stop if uncomfortable.

MENU
while printf '  Choose 1, 2 or 0  '; do
    read -r choice || exit 0
    case "$choice" in
        1) exec ./openrc-vr-hangar.sh ;;
        2) exec ./openrc-vr.sh setup ;;
        0) exit 0 ;;
    esac
done
