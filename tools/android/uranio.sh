#!/usr/bin/env bash
# AND-01. Start the existing, idle Android guest for one trusted, already built preview.
set -euo pipefail
if [[ $# -lt 2 || $# -gt 4 || ! $1 =~ ^[a-f0-9]{40}$ || ! $2 =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ||
      ! ${3:-phone} =~ ^(phone|x86|minimum|wide|page16k|cycles|splits)$ ||
      ( $# == 4 && $4 != --archive ) ]]; then
  echo "Usage: $0 COMMIT DIRECTORY_UNDER_GUEST_SRC_TMP [phone|x86|minimum|wide|page16k|cycles|splits] [--archive]" >&2
  exit 2
fi

# Restrict all arguments as SSH sends a command string.
exec ssh -T -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=10 uranio-pve \
  bash -s -- "$1" "$2" "${3:-phone}" "${4:-json}" <<'NODE'
set -euo pipefail
[[ $(hostname -s) == uranio ]]
pct config 616 | grep -Fxq 'hostname: openrc-android'
pct config 616 | grep -Fxq 'unprivileged: 1'
if [[ $(pct status 603) == "status: running" ]]; then
  gpu_pid=$(lxc-info -n 603 -pH)
  [[ "$gpu_pid" =~ ^[0-9]+$ ]]
  exec 8< "/proc/$gpu_pid/root/var/tmp/openrc-testqueue/pool.lock"
  flock -w 900 8
fi
exec 9< /var/tmp/openrc-ct603-benchmark.lock
flock -w 120 9
[[ $(pct status 616) == "status: stopped" ]] || { echo "CT 616 already in use" >&2; exit 1; }
# Keep enough headroom for the guest, its 8 GiB AVD data partition and logs.
memory=$(pct config 616 | awk '/^memory:/ {print $2}')
[[ "$memory" =~ ^[0-9]+$ ]]
awk -v need="$((memory * 1024))" '/^MemAvailable:/ {ok = $2 >= need} END {exit !ok}' /proc/meminfo ||
  { echo "Insufficient memory for CT 616" >&2; exit 1; }
pvesm status --storage local-lvm | awk '$1 == "local-lvm" && $3 == "active" && $6 >= 10485760 {ok=1} END {exit !ok}' ||
  { echo "Insufficient free space on local-lvm" >&2; exit 1; }
for sensor in /sys/class/hwmon/hwmon*/name; do
  if [[ $(cat "$sensor") == k10temp ]]; then
    (( $(cat "${sensor%name}temp1_input") < 80000 ))
  fi
done
if pgrep -x vzdump >/dev/null; then echo "Host backup in progress" >&2; exit 1; fi

# Reserve stdout for the report or evidence archive.
pct start 616 >&2
trap 'pct shutdown 616 --timeout 60 >&2' EXIT
pct exec 616 8<&- 9<&- -- runuser -u openrc -- bash -s -- "$1" "$2" "$3" "$4" <<'GUEST'
set -euo pipefail
[[ $(hostname -s) == openrc-android ]]
cd /home/openrc
source ./lab-env
df -Pk "${TMPDIR:-/tmp}" | awk 'NR == 2 {ok = $4 >= 10485760} END {exit !ok}' ||
  { echo "Insufficient AVD scratch space" >&2; exit 1; }
cd src
out="tmp/virtual-$3-$(date -u +%Y%m%dT%H%M%SZ)"
echo "Android evidence in $PWD/$out" >&2
status=0
# Bash is reading this script on stdin. Keep Android tools from consuming the
# remaining commands that return the report and propagate the test status.
tools/android/run_virtual.sh "tmp/$2" "$1" "$out" "$3" </dev/null >&2 || status=$?
if [[ $status == 0 && ! -s $out/flight/summary.json ]]; then status=1; fi
if [[ $4 == --archive && -d $out ]]; then
  cd "$out"
  shopt -s nullglob
  tar -cf - emulator.log flight/*.json flight/*.log flight/*.png
elif [[ -f $out/flight/summary.json ]]; then
  cat "$out/flight/summary.json"
else
  exit 1
fi
exit "$status"
GUEST
NODE
