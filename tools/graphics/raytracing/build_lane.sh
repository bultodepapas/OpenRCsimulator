#!/usr/bin/env bash
# VQ-RT-E1: build the pinned Godot source plus the ordered ray-tracing lane patches on a Linux build host.
#
#   build_lane.sh <work-dir> [editor|template_release]
#
# <work-dir>/godot is created on first use as a shallow checkout of the pinned commit. Every patch under
# tools/graphics/raytracing/patches is applied in name order to a clean tree before each build, so an empty patch
# directory reproduces the official engine. The build stops itself when any hardware sensor reaches the limit.
# Environment: JOBS (4), RT_TEMP_LIMIT_C (80), EXTRA (additional scons arguments).
set -euo pipefail

PIN=cafc17a192acf67903910a68aeb3c076c0907a4b
WORK=${1:?work directory}
TARGET=${2:-editor}
JOBS=${JOBS:-4}
LIMIT_MC=$(( ${RT_TEMP_LIMIT_C:-80} * 1000 ))
PATCHES="$(cd "$(dirname "$0")" && pwd)/patches"
SRC="$WORK/godot"
LOG="$WORK/build-$TARGET.log"

mkdir -p "$WORK"
if [ ! -d "$SRC/.git" ]; then
  git init -q "$SRC"
  git -C "$SRC" remote add origin https://github.com/godotengine/godot.git
  git -C "$SRC" fetch -q --depth 1 origin "$PIN"
  git -C "$SRC" checkout -q FETCH_HEAD
fi
test "$(git -C "$SRC" rev-parse HEAD)" = "$PIN" || { echo "source is not at the pin" >&2; exit 2; }

# Start from the pinned tree every time, then apply the lane in order.
git -C "$SRC" checkout -q -- .
git -C "$SRC" clean -qfd -e bin -e '*.o' -e '.scons*' -e '*.gen.*' >/dev/null 2>&1 || true
APPLIED=()
if [ -d "$PATCHES" ]; then
  for patch in "$PATCHES"/*.patch; do
    [ -e "$patch" ] || continue
    git -C "$SRC" apply --check "$patch"
    git -C "$SRC" apply "$patch"
    APPLIED+=("$(basename "$patch"):$(sha256sum "$patch" | cut -c1-16)")
  done
fi

{
  echo "start $(date -u +%FT%TZ) pin=$PIN target=$TARGET jobs=$JOBS"
  echo "patches: ${APPLIED[*]:-none}"
} > "$LOG"
# AccessKit needs a separately downloaded SDK; it does not affect rendering.
nice -n 10 scons -C "$SRC" platform=linuxbsd target="$TARGET" accesskit=no ${EXTRA:-} -j"$JOBS" >> "$LOG" 2>&1 &
BUILD=$!
while kill -0 "$BUILD" 2>/dev/null; do
  for sensor in /sys/class/hwmon/hwmon*/temp*_input; do
    value=$(cat "$sensor" 2>/dev/null || echo 0)
    if [ "$value" -ge "$LIMIT_MC" ]; then
      echo "THERMAL STOP $sensor $value" >> "$LOG"
      pkill -P "$BUILD" 2>/dev/null || true
      kill "$BUILD" 2>/dev/null || true
    fi
  done
  sleep 5
done
set +e
wait "$BUILD"
STATUS=$?
set -e
echo "exit=$STATUS end $(date -u +%FT%TZ)" >> "$LOG"
ls -la "$SRC/bin" >> "$LOG" 2>&1 || true
exit "$STATUS"
