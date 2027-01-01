#!/usr/bin/env bash
# AND-01 through AND-03. Own one disposable Linux AVD from launch through cleanup.
set -euo pipefail
if [[ $# -lt 3 || $# -gt 4 ]]; then
  echo "Usage: $0 PREVIEW_DIRECTORY COMMIT NEW_RESULTS_DIRECTORY [phone|x86|wide|minimum|page16k|splits|cycles]" >&2
  echo "       $0 PROBE_DIRECTORY RECEIPT_SHA256 NEW_RESULTS_DIRECTORY kernel|kernel-mutant|kernel-splits" >&2
  exit 2
fi
root=$(cd "$(dirname "$0")/../.." && pwd)
artifact=$(realpath "$1")
out=$(realpath -m "$3")
[[ "$out/" != "$artifact/"* && "$out/" != "$root/app/"* ]]
if [[ ${4:-phone} == kernel* ]]; then
  [[ -f "$artifact/probe.json" && $2 =~ ^[a-f0-9]{64}$ ]]
else
  [[ -f "$artifact/preview.json" && $2 =~ ^[a-f0-9]{40}$ ]]
fi
export OPENRC_TELEMETRY_DISABLE=1
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
api=36
tag=google_apis
width=1920
limit=40m
args=()
case ${4:-phone} in
  phone) ;;
  kernel) limit=6m ;;
  kernel-mutant) limit=6m; args+=(--mutant) ;;
  kernel-splits) limit=10m; args+=(--splits) ;;
  x86) args+=(--abi x86_64) ;;
  minimum) api=30 ;;
  page16k) tag=google_apis_ps16k; args+=(--page-size 16384) ;;
  wide) width=2400; args+=(--extended) ;;
  splits) args+=(--extended --mode splits) ;;
  cycles) limit=120m; args+=(--extended --cycles 10) ;;
  *) echo "Unknown virtual device case" >&2; exit 2 ;;
esac
mkdir -p "$(dirname "$out")"
mkdir "$out"
log="$out/emulator.log"
emulator -version > "$log" 2>&1
emulator -accel-check | tee -a "$log"
serial=emulator-5554
devices=$(timeout 20 adb devices)
if grep -q "^${serial}[[:space:]]" <<< "$devices"; then
  echo "$serial is already in use" >&2
  exit 1
fi
scratch=$(mktemp -d)
export ANDROID_AVD_HOME="$scratch"
name="openrc_${scratch##*.}"
pid=
dispose_avd() {
  if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
    kill -TERM "$pid" || true
    timeout 15 tail --pid="$pid" -f /dev/null || kill -KILL "$pid" 2>/dev/null || true
    wait "$pid" || true
  fi
  rm -rf -- "$scratch"
}
trap dispose_avd EXIT
trap 'exit 130' INT TERM HUP
timeout 90 avdmanager create avd -n "$name" -k "system-images;android-$api;$tag;x86_64" \
  -d pixel_2 -p "$scratch/$name.avd" <<< no >> "$log" 2>&1
cfg="$scratch/$name.avd/config.ini"
sed -i -E '/^(hw.ramSize|disk.dataPartition.size)[[:space:]]*=/d' "$cfg"
printf '\nhw.ramSize=4096\ndisk.dataPartition.size=8G\n' >> "$cfg"
emulator -avd "$name" -port 5554 -accel on -cores 3 -no-window -no-snapshot -gpu software \
  -noaudio -no-boot-anim >> "$log" 2>&1 &
pid=$!
deadline=$((SECONDS + 360))
until [[ $(timeout 10 adb -s "$serial" shell getprop sys.boot_completed 2>/dev/null) == 1 ]] &&
      timeout 10 adb -s "$serial" shell pm path android 2>/dev/null | grep -q '^package:'; do
  if ! kill -0 "$pid" 2>/dev/null || (( SECONDS > deadline )); then
    echo "Emulator failed to boot. See $log" >&2
    exit 1
  fi
  sleep 2
done
kill -0 "$pid"
actual=$(timeout 10 adb -s "$serial" emu avd name | tr -d '\r')
if ! grep -Fxq "$name" <<< "$actual"; then
  echo "Expected AVD $name, got $actual" >&2
  exit 1
fi
echo "ready_after_s=$SECONDS" | tee -a "$log"
timeout 20 adb -s "$serial" shell wm size "1080x$width"
if [[ ${4:-phone} == kernel* ]]; then
  timeout "$limit" python3 -B "$root/research/native-kernel/android_probe.py" run --artifact "$artifact" \
    --receipt "$2" --serial "$serial" --avd "$name" --out "$out/kernel" "${args[@]}"
  exit
fi
timeout "$limit" python3 -B "$root/tools/android/virtual.py" --artifact "$artifact" --commit "$2" \
  --serial "$serial" --out "$out/flight" --api "$api" --width "$width" "${args[@]}"
