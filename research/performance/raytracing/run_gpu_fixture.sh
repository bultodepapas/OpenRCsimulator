#!/usr/bin/env bash
# VQ-RT-F1: guarded launch of one short RenderingDevice fixture on a shared Linux NVIDIA host.
# It refuses to start beside another engine run, owns a private headless Weston/Xwayland display,
# stops only its own engine process at the thermal limit and leaves a receipt.
#
#   run_gpu_fixture.sh <godot> <project-dir> <script | -> <new-out-dir> [extra engine arguments...]
#   A script of `-` runs the project's main scene with RT_USER_ARGS as its only arguments.
#
# A run that outlives RT_TIMEOUT_S is left running and reported (exit 6); RT_ON_TIMEOUT=kill restores the old ending.
# Environment: RT_TEMP_LIMIT_C (80), RT_START_TEMP_C (75), RT_MIN_FREE_VRAM_MIB (1024),
# RT_MIN_AVAILABLE_KIB (8388608), RT_TIMEOUT_S (120), RT_RESOLUTION (640x360), RT_USER_ARGS (extra fixture
# arguments after `--`, space separated).
set -euo pipefail

if [ "$#" -lt 4 ]; then
  sed -n '2,9p' "$0" >&2
  exit 2
fi
GODOT=$1
PROJECT=$2
SCRIPT=$3
OUT=$4
shift 4
LIMIT_C=${RT_TEMP_LIMIT_C:-80}
START_C=${RT_START_TEMP_C:-75}
MIN_VRAM=${RT_MIN_FREE_VRAM_MIB:-1024}
MIN_AVAIL=${RT_MIN_AVAILABLE_KIB:-8388608}
TIMEOUT_S=${RT_TIMEOUT_S:-120}
RESOLUTION=${RT_RESOLUTION:-640x360}

test -x "$GODOT" || { echo "engine not executable: $GODOT" >&2; exit 2; }
test -f "$PROJECT/project.godot" || { echo "not a Godot project: $PROJECT" >&2; exit 2; }
if [ -e "$OUT" ] && [ -n "$(ls -A "$OUT" 2>/dev/null)" ]; then
  echo "output directory is not empty: $OUT" >&2
  exit 2
fi
mkdir -p "$OUT"

# Integer part only: some drivers report fractional temperatures.
gpu() { nvidia-smi --query-gpu="$1" --format=csv,noheader,nounits | head -1 | tr -d ' ' | sed 's/\..*$//'; }
refuse() { echo "ADMISSION REFUSED: $1" | tee "$OUT/refused.txt" >&2; exit 3; }

# Admission: one engine run at a time on the shared GPU.
# Match the process name, not command lines: this script's own arguments name the engine binary.
if pgrep 'Godot_v' >/dev/null 2>&1 || pgrep 'godot\.linuxbsd' >/dev/null 2>&1; then
  refuse "another engine process is running"
fi
TEMP0=$(gpu temperature.gpu)
FREE0=$(gpu memory.free)
AVAIL0=$(awk '/MemAvailable/ {print $2}' /proc/meminfo)
[ "$TEMP0" -lt "$START_C" ] || refuse "GPU at ${TEMP0} C, start limit ${START_C} C"
[ "$FREE0" -ge "$MIN_VRAM" ] || refuse "free VRAM ${FREE0} MiB, minimum ${MIN_VRAM} MiB"
[ "$AVAIL0" -ge "$MIN_AVAIL" ] || refuse "MemAvailable ${AVAIL0} KiB, minimum ${MIN_AVAIL} KiB"
nvidia-smi --query-compute-apps=pid,name,used_memory --format=csv > "$OUT/gpu-apps-before.csv" 2>&1 || true

# Private display.
export LC_ALL=C.UTF-8
export XDG_RUNTIME_DIR
XDG_RUNTIME_DIR=$(mktemp -d /tmp/openrc-rt-display-XXXXXX)
chmod 700 "$XDG_RUNTIME_DIR"
unset DISPLAY WAYLAND_DISPLAY
weston --no-config --backend=headless --renderer=gl --shell=desktop --width=1920 --height=1080 \
  --socket="wl-openrc-rt-$$" --idle-time=0 --xwayland > "$OUT/weston.log" 2>&1 &
WESTON_PID=$!
ENGINE_PID=
cleanup() {
  [ -z "$ENGINE_PID" ] || kill "$ENGINE_PID" 2>/dev/null || true
  kill "$WESTON_PID" 2>/dev/null || true
  wait "$WESTON_PID" 2>/dev/null || true
  rm -rf "$XDG_RUNTIME_DIR" 2>/dev/null || true
}
trap cleanup EXIT
DISPLAY_ID=
for _ in $(seq 1 150); do
  DISPLAY_ID=$(grep -o 'xserver listening on display :[0-9]*' "$OUT/weston.log" | grep -o ':[0-9]*' | tail -1) || true
  [ -z "$DISPLAY_ID" ] || break
  kill -0 "$WESTON_PID"
  sleep 0.1
done
[ -n "$DISPLAY_ID" ] || { echo "no Xwayland display" >&2; exit 4; }
export DISPLAY=$DISPLAY_ID

START=$(date +%s)
if [ "$SCRIPT" = "-" ]; then
  # The project's own main scene; its arguments come from RT_USER_ARGS only.
  "$GODOT" --path "$PROJECT" --display-driver x11 --rendering-method forward_plus --rendering-driver vulkan \
    --resolution "$RESOLUTION" --audio-driver Dummy "$@" -- ${RT_USER_ARGS:-} > "$OUT/engine.log" 2>&1 &
else
  "$GODOT" --path "$PROJECT" --display-driver x11 --rendering-method forward_plus --rendering-driver vulkan \
    --resolution "$RESOLUTION" --audio-driver Dummy "$@" --script "$SCRIPT" -- --out="$OUT/result.json" ${RT_USER_ARGS:-} \
    > "$OUT/engine.log" 2>&1 &
fi
ENGINE_PID=$!
PEAK=$TEMP0
STOP_REASON=completed
while kill -0 "$ENGINE_PID" 2>/dev/null; do
  NOW_C=$(gpu temperature.gpu)
  [ "$NOW_C" -le "$PEAK" ] || PEAK=$NOW_C
  if [ "$NOW_C" -ge "$LIMIT_C" ]; then
    STOP_REASON=thermal
    kill "$ENGINE_PID" 2>/dev/null || true
    break
  fi
  if [ $(( $(date +%s) - START )) -ge "$TIMEOUT_S" ]; then
    if [ "${RT_ON_TIMEOUT:-leave}" = kill ]; then
      STOP_REASON=timeout
      kill "$ENGINE_PID" 2>/dev/null || true
      break
    fi
    # Default: never end a hung engine on a shared host. Leave it and its display running, name it, and stop.
    echo "{\"step\": \"VQ-RT-F1 guarded fixture run\", \"stop_reason\": \"timeout_left_running\", \"engine_pid\": $ENGINE_PID, \"display_pid\": $WESTON_PID, \"duration_s\": $(( $(date +%s) - START ))}" > "$OUT/receipt.json"
    echo "TIMEOUT: engine $ENGINE_PID is still running after ${TIMEOUT_S} s and was left alone (display $WESTON_PID). Inspect it before anything else is launched." >&2
    ENGINE_PID=
    trap - EXIT
    exit 6
  fi
  sleep 1
done
set +e
wait "$ENGINE_PID"
ENGINE_EXIT=$?
set -e
ENGINE_PID=
nvidia-smi --query-compute-apps=pid,name,used_memory --format=csv > "$OUT/gpu-apps-after.csv" 2>&1 || true

cat > "$OUT/receipt.json" <<EOF
{
  "step": "VQ-RT-F1 guarded fixture run",
  "started_utc": "$(date -u -d "@$START" +%Y-%m-%dT%H:%M:%SZ)",
  "duration_s": $(( $(date +%s) - START )),
  "stop_reason": "$STOP_REASON",
  "engine_exit": $ENGINE_EXIT,
  "engine_sha256": "$(sha256sum "$GODOT" | cut -d' ' -f1)",
  "script": "$SCRIPT",
  "extra_arguments": "$*",
  "gpu": "$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1)",
  "driver": "$(nvidia-smi --query-gpu=driver_version --format=csv,noheader | head -1)",
  "gpu_temp_start_c": $TEMP0,
  "gpu_temp_peak_c": $PEAK,
  "gpu_temp_limit_c": $LIMIT_C,
  "free_vram_start_mib": $FREE0,
  "mem_available_start_kib": $AVAIL0
}
EOF
echo "fixture exit $ENGINE_EXIT ($STOP_REASON); receipt in $OUT"
[ "$STOP_REASON" = completed ] || exit 5
exit "$ENGINE_EXIT"
