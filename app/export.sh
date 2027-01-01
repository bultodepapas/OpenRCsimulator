#!/usr/bin/env bash
# Release builds (PT1/DT-LNX-02a): Windows, Linux and macOS exports into one new output directory per run.
#   - the exported Linux binary qualifies NK-3 and flies the app-level trimmed-flight check headless;
#   - the macOS zip is a universal, ad-hoc signed app bundle (tests/check_macos_export.py);
#   - UI-04a: one build identity (version, commit, dirty, commit date), computed here once, names the ZIPs, is
#     written into every pack as res://build_info.json (addons/build_info) and is checked in the exported binary's
#     trace header; the .exe and Info.plist carry project.godot's numeric config/version (tests/check_build_versions.py).
# Needs: app/get-godot.sh, app/get-templates.sh (downloads 1.36 GB once), zip, binutils, python3, git. No display or GPU.
# Usage: app/export.sh [--output-dir NEW_DIRECTORY] (default: <repo>/dist/export-XXXXXXXX).
# Local versions use git describe. CI non-tag candidates use the commit; tag runs use their triggering tag.
# Existing outputs are never replaced, including after a failed run.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"
ROOT="$(cd "$HERE/.." && pwd -P)"
OUTPUT_ARG=""
case "$#:${1:-}" in
  0:) ;;
  2:--output-dir) OUTPUT_ARG="$2"; [ -n "$OUTPUT_ARG" ] || { echo "--output-dir must name a new directory" >&2; exit 1; } ;;
  1:--help) echo "Usage: app/export.sh [--output-dir NEW_DIRECTORY] (default: dist/export-XXXXXXXX; Linux host required)"; exit 0 ;;
  *) echo "export.sh takes no version argument: use [--output-dir NEW_DIRECTORY]; build identity is selected from Git (UI-04a)" >&2; exit 1 ;;
esac
VERSION="$(git -C "$ROOT" describe --tags --always --dirty)"
# Godot discovers untracked project resources too; git describe only sees
# tracked changes. Ignored generated native artifacts have their own receipt
# validation below and do not change the source identity.
UNTRACKED_APP="$(git -C "$ROOT" ls-files --others --exclude-standard -- app/)"
if [[ -n "$UNTRACKED_APP" && "$VERSION" != *-dirty ]]; then
  VERSION="${VERSION}-dirty"
fi
if [[ "${GITHUB_ACTIONS:-}" == true && "${GITHUB_REF:-}" != refs/tags/* ]]; then
  # Exact or newly created tags on this commit must not change candidate identity.
  DIRTY_SUFFIX=""
  [[ "$VERSION" != *-dirty ]] || DIRTY_SUFFIX="-dirty"
  VERSION="$(git -C "$ROOT" rev-parse HEAD)${DIRTY_SUFFIX}"
fi
# git describe prefers annotated tags when several tags name HEAD. A release
# must carry its triggering tag even when another tag exists on that commit.
if [[ "${GITHUB_REF:-}" == refs/tags/* ]]; then
  RELEASE_TAG="${GITHUB_REF#refs/tags/}"
  [[ "$RELEASE_TAG" =~ ^v([0-9]+\.[0-9]+\.[0-9]+)(-[0-9A-Za-z]+(\.[0-9A-Za-z]+)*)?$ ]] \
    || { echo "release tag must be vX.Y.Z or vX.Y.Z-prerelease: $RELEASE_TAG"; exit 1; }
  TAG_OBJECT_ARGS=()
  if [[ -n "${OPENRC_EXPECTED_TAG_OBJECT:-}" ]]; then
    TAG_OBJECT_ARGS=(--expected-object "$OPENRC_EXPECTED_TAG_OBJECT")
  elif [[ "${GITHUB_ACTIONS:-}" == true ]]; then
    echo "CI tagged export requires the preflight tag object" >&2; exit 1
  fi
  python3 "$ROOT/tools/release/tag_identity.py" --root "$ROOT" --ref "$GITHUB_REF" \
    --tag "$RELEASE_TAG" --commit "$(git -C "$ROOT" rev-parse HEAD)" "${TAG_OBJECT_ARGS[@]}" >/dev/null
  [[ "$VERSION" != *-dirty ]] || { echo "tagged release requires a clean working tree"; exit 1; }
  VERSION="$RELEASE_TAG"
fi
# Local builds and manual CI runs can also be at an exact tag. Never inherit a production
# destination into them. Only the official release job may arm the export plugin.
unset OPENRC_TELEMETRY_RELEASE_TAG
if [[ "${GITHUB_ACTIONS:-}" != true || "${OPENRC_PUBLIC_RELEASE:-}" != true || "${GITHUB_EVENT_NAME:-}" != push \
      || "${GITHUB_REPOSITORY:-}" != bultodepapas/OpenRCsimulator || "${GITHUB_REF:-}" != refs/tags/v* ]]; then
  unset OPENRC_TELEMETRY_ENDPOINT OPENRC_TELEMETRY_OPERATOR OPENRC_TELEMETRY_CONTACT
fi
# TELEM-02: a build configured for telemetry must carry a configuration the game accepts (telemetry_release.gd
# valid_endpoint/valid_text), and a tagged release must use a tag the client can offer telemetry from
# (telemetry_contract.gd RELEASE_PATTERN). Otherwise it would ship with telemetry silently off. None set: off.
TELEMETRY_SET=0
for name in OPENRC_TELEMETRY_ENDPOINT OPENRC_TELEMETRY_OPERATOR OPENRC_TELEMETRY_CONTACT; do
  [[ -z "${!name:-}" ]] || TELEMETRY_SET=$((TELEMETRY_SET + 1))
done
if (( TELEMETRY_SET > 0 )); then
  (( TELEMETRY_SET == 3 )) || { echo "telemetry: set all of OPENRC_TELEMETRY_ENDPOINT, _OPERATOR and _CONTACT, or none" >&2; exit 1; }
  ENDPOINT_RE='^https://[^/?#@\[:space:]]+/[^?#@\[:space:]]*$'
  ENDPOINT_HOST="${OPENRC_TELEMETRY_ENDPOINT#https://}"; ENDPOINT_HOST="${ENDPOINT_HOST%%/*}"
  case "$ENDPOINT_HOST" in localhost|localhost:*|127.0.0.1|127.0.0.1:*|"[::1]"|"[::1]:"*) ENDPOINT_HOST="" ;; esac
  [[ "$OPENRC_TELEMETRY_ENDPOINT" =~ $ENDPOINT_RE && ${#OPENRC_TELEMETRY_ENDPOINT} -le 512 && -n "$ENDPOINT_HOST" ]] \
    || { echo "telemetry: OPENRC_TELEMETRY_ENDPOINT must be https://host/path (not loopback, no query, credentials or spaces)" >&2; exit 1; }
  for name in OPENRC_TELEMETRY_OPERATOR OPENRC_TELEMETRY_CONTACT; do
    TELEMETRY_TEXT="${!name}"
    [[ ${#TELEMETRY_TEXT} -le 200 && "$TELEMETRY_TEXT" != *$'\n'* && -n "${TELEMETRY_TEXT//[[:space:]]/}" ]] \
      || { echo "telemetry: $name must be one line of at most 200 characters" >&2; exit 1; }
  done
  if [[ -n "${RELEASE_TAG:-}" ]]; then
    [[ ${#RELEASE_TAG} -le 32 && "$RELEASE_TAG" =~ ^v[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}(-(alpha|beta|rc)\.?[0-9]{1,3})?$ ]] \
      || { echo "telemetry: release tag $RELEASE_TAG cannot offer telemetry (use vX.Y.Z or vX.Y.Z-alpha/beta/rc.N, or unset the telemetry variables)" >&2; exit 1; }
  fi
  export OPENRC_TELEMETRY_RELEASE_TAG="$RELEASE_TAG"
  echo "== telemetry: this build carries the receiving service configuration (${ENDPOINT_HOST})"
fi
NUMERIC="$(sed -n 's/\r$//; s/^config\/version="\(.*\)"$/\1/p' "$HERE/project.godot")"
[[ "$NUMERIC" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "project.godot config/version must be x.y.z (found '$NUMERIC')"; exit 1; }
# Exact tags on local exports and requested release tags must match the project version.
if [[ "${GITHUB_ACTIONS:-}" != true || "${GITHUB_REF:-}" == refs/tags/* ]] \
    && git -C "$ROOT" describe --exact-match --tags HEAD >/dev/null 2>&1 \
    && [[ "$VERSION" =~ ^v([0-9]+\.[0-9]+\.[0-9]+) ]] && [ "${BASH_REMATCH[1]}" != "$NUMERIC" ]; then
  echo "tag ${BASH_REMATCH[1]} (git describe: $VERSION) does not match project.godot config/version $NUMERIC"; exit 1
fi
export OPENRC_BUILD_DESCRIBE="$VERSION"
export OPENRC_BUILD_COMMIT="$(git -C "$ROOT" rev-parse HEAD)"
export OPENRC_BUILD_DIRTY="$([[ "$VERSION" == *-dirty ]] && echo 1 || echo 0)"
export OPENRC_BUILD_DATE="$(git -C "$ROOT" show -s --format=%cI HEAD)"
echo "== build identity: $VERSION (commit $OPENRC_BUILD_COMMIT, $OPENRC_BUILD_DATE), numeric $NUMERIC"
[[ "$(uname -s)" == Linux ]] || { echo "export and native package smoke require a Linux host" >&2; exit 1; }
# Imports and NK-3 prepare mutate this checkout. Keep independent checkouts parallel,
# but refuse a second exporter here before it can touch shared source-side caches.
GIT_DIR="$(realpath -- "$(git -C "$ROOT" rev-parse --absolute-git-dir)")"
GIT_COMMON_DIR="$(git -C "$ROOT" rev-parse --git-common-dir)"
[[ "$GIT_COMMON_DIR" == /* ]] || GIT_COMMON_DIR="$ROOT/$GIT_COMMON_DIR"
GIT_COMMON_DIR="$(realpath -- "$GIT_COMMON_DIR")"
EXPORT_LOCK="$GIT_DIR/openrc-export.lock"
if [[ -L "$EXPORT_LOCK" || ( -e "$EXPORT_LOCK" && ! -f "$EXPORT_LOCK" ) ]]; then
  echo "export lock must be a regular file: $EXPORT_LOCK" >&2; exit 1
fi
exec 9>>"$EXPORT_LOCK"
flock -n 9 || { echo "another export is using this checkout; use a separate checkout or wait" >&2; exit 1; }
validate_output_path() {
  case "$1/" in
    "$HERE/"*|"$GIT_DIR/"*|"$GIT_COMMON_DIR/"*) echo "export output must be outside app/ and Git metadata: $1" >&2; exit 1 ;;
  esac
  [[ "$1" != *$'\n'* && "$1" != *$'\r'* ]] || { echo "export output path must not contain newlines" >&2; exit 1; }
}
if [[ -n "$OUTPUT_ARG" ]]; then
  # Check the requested path before realpath, which otherwise follows dangling symlinks.
  [[ ! -e "$OUTPUT_ARG" && ! -L "$OUTPUT_ARG" ]] || { echo "export output already exists; choose a new directory: $OUTPUT_ARG" >&2; exit 1; }
  DIST="$(realpath -m -- "$OUTPUT_ARG")"
  validate_output_path "$DIST"
  mkdir -p -- "$(dirname "$DIST")"
  mkdir -- "$DIST" # Atomic reservation; never reuse or delete a competing run's directory.
else
  DIST_PARENT="$(realpath -m -- "$ROOT/dist")"
  validate_output_path "$DIST_PARENT"
  mkdir -p -- "$DIST_PARENT"
  DIST="$(mktemp -d "$DIST_PARENT/export-XXXXXXXX")"
fi
LOG=""
PACK_PROBE=""
HOST_PROBE=""
cleanup() {
  local export_status=$?
  trap - EXIT
  if [[ "$export_status" -ne 0 ]]; then
    if [[ -n "$LOG" && -f "$LOG" ]]; then
      cp -- "$LOG" "$DIST/export-failure.log" || true
    fi
    {
      printf '%s\n' '== tracked changes in all paths (names only) =='
      timeout -k 2s 30s git -C "$ROOT" diff --name-only --no-ext-diff --no-textconv --no-renames HEAD -- 2>/dev/null ||
        printf '%s\n' '[tracked changes unavailable or timed out]'
      printf '%s\n' '== untracked app paths (excluding ignored; names only) =='
      timeout -k 2s 30s git -C "$ROOT" ls-files --others --exclude-standard -- app/ 2>/dev/null ||
        printf '%s\n' '[untracked app paths unavailable or timed out]'
    } > "$DIST/export-source-status.txt" || true
    [[ -z "$LOG" ]] || rm -f -- "$LOG" || true
    [[ -z "$PACK_PROBE" ]] || rm -rf -- "$PACK_PROBE" || true
    [[ -z "$HOST_PROBE" ]] || rm -rf -- "$HOST_PROBE" || true
    echo "export failed; partial output retained: $DIST" >&2 || true
    exit "$export_status"
  fi
  [[ -z "$LOG" ]] || rm -f -- "$LOG"
  [[ -z "$PACK_PROBE" ]] || rm -rf -- "$PACK_PROBE"
  [[ -z "$HOST_PROBE" ]] || rm -rf -- "$HOST_PROBE"
}
trap cleanup EXIT
echo "== export output: $DIST"
mkdir -- "$DIST/linux" "$DIST/windows" "$DIST/macos"
GODOT="$("$HERE/get-godot.sh")"
TEMPLATE_DIR="$("$HERE/get-templates.sh")"
LOG="$(mktemp)"
PACK_PROBE="$(mktemp -d)"
HOST_PROBE="$(mktemp -d)"
mkdir -p "$ROOT/tmp"
NK3_EVIDENCE="$(mktemp -d "$ROOT/tmp/nk3-export-XXXXXXXX")"
run_checked() {
  local label="$1" budget="$2"
  shift 2
  python3 "$ROOT/tools/godot/run_checked.py" --timeout "$budget" --out-dir "$NK3_EVIDENCE/checks" \
    --label "$label" "$@"
}
require_completion_line() {
  python3 - "$LOG" "$1" <<'PYCOMPLETION'
from pathlib import Path
import re
import sys

log, marker = sys.argv[1:]
ansi = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
lines = Path(log).read_text(encoding="utf-8").splitlines()
count = sum(ansi.sub("", line) == marker for line in lines)
if count != 1:
    raise SystemExit(f"expected exactly one complete marker line {marker!r}; found {count}")
PYCOMPLETION
}

echo "== verify Apple Silicon ground release inputs"
python3 "$ROOT/research/rc-monster-truck/native/build_macos.py" --check-export

echo "== import (a fresh clone has no .godot cache)"
# Match the cold import budget of the hosted native and visual jobs.
run_checked export-import 1800 -- "$GODOT" --headless --path "$HERE" --audio-driver Dummy --import > "$LOG" 2>&1 \
  || { cat "$LOG"; echo "engine error while importing"; exit 1; }
echo "== verify companion qualification before capturing release inputs"
if [[ -n "${OPENRC_COMPANION_BINDING:-}" ]]; then
  python3 "$ROOT/tools/companions/qualify.py" --receive
else
  python3 "$ROOT/tools/companions/qualify.py" --godot "$GODOT"
fi
echo "== capture source, tool and native receipt identities before export"
python3 "$ROOT/tools/release/manifest.py" capture --root "$ROOT" --editor "$GODOT" \
  --templates "$TEMPLATE_DIR" --output "$DIST/.release-inputs.json"

echo "== prepare verified NK-3 export identity"
python3 "$ROOT/research/native-kernel/package.py" prepare
# NK-4 (owner decision 2026-11-18, native kernel always): Windows packages carry the verified DLL as well. CI's
# native-kernel-windows job supplies the DLL, its receipt and the oracle evidence it cites in this tool root;
# native-kernel-windows-package then qualifies the exported executable on Windows.
NK4_TOOL_ROOT="${OPENRC_NK4_TOOL_ROOT:-$ROOT/tmp/native-kernel-windows}"
echo "== prepare verified NK-4 Windows export identity ($NK4_TOOL_ROOT)"
python3 "$ROOT/research/native-kernel/package.py" prepare-windows --tool-root "$NK4_TOOL_ROOT"
echo "== package size: imported scenes keep one copy of each embedded texture"
run_checked export-scene-textures 180 --require-text "with repeated textures" -- "$GODOT" --headless --path "$HERE" --audio-driver Dummy \
  --script res://tests/check_scene_textures.gd > "$LOG" 2>&1 || { cat "$LOG"; echo "an imported scene stores repeated textures"; exit 1; }
# The pack pins the descriptor and both native binaries for its own platform.
echo "== prepare experimental Club clients"
(
  cd "$ROOT"
  for platform in windows macos; do
    python3 services/multiplayer/desktop_package.py verify "$ROOT/tmp/club-$platform/experimental-club" \
      --platform "$platform" --commit "$OPENRC_BUILD_COMMIT"
  done
  python3 services/multiplayer/build_quiche.py "$NK3_EVIDENCE/club-quic"
  OPENRC_GODOT="$GODOT" services/multiplayer/test_echo.sh --source "$NK3_EVIDENCE/club-quic" \
    --release-linux "$NK3_EVIDENCE/club-linux"
)
for preset in Linux Windows macOS; do
  case "$preset" in
    Linux) club="$NK3_EVIDENCE/club-linux"; out="$DIST/linux/openrc-simulator.x86_64" ;;
    Windows) club="$ROOT/tmp/club-windows/experimental-club"; out="$DIST/windows/OpenRC Simulator.exe" ;;
    macOS) club="$ROOT/tmp/club-macos/experimental-club"; out="$DIST/macos/OpenRC Simulator.zip" ;;
  esac
  echo "== export $preset"
  OPENRC_CLUB_DIRECTORY="$club" run_checked "export-$preset" 600 -- "$GODOT" --headless --path "$HERE" --audio-driver Dummy \
    --export-release "$preset" "$out" > "$LOG" 2>&1 || { cat "$LOG"; echo "export $preset failed"; exit 1; }
  [ -s "$out" ] || { echo "export $preset produced no file"; exit 1; }
  if [[ "$preset" == Linux ]]; then
    echo "== stage verified NK-3 sidecars for the exact exported executable"
    python3 "$ROOT/research/native-kernel/package.py" finalize \
      --executable "$out" --template "$TEMPLATE_DIR/linux_release.x86_64"
  elif [[ "$preset" == Windows ]]; then
    echo "== stage verified NK-4 sidecars for the exact exported Windows executable"
    python3 "$ROOT/research/native-kernel/package.py" finalize-windows --executable "$out" \
      --template "$TEMPLATE_DIR/windows_release_x86_64.exe" --tool-root "$NK4_TOOL_ROOT"
  fi
done

echo "== native package artifacts: verify both platform rows against exported binaries"
python3 - "$HERE/native/ground_vehicle/build-receipt.json" \
  "$DIST/linux/libopenrc_ground_vehicle.so" "$DIST/windows/openrc_ground_vehicle.dll" \
  "$ROOT/research/rc-monster-truck/native/build.py" <<'PYRECEIPT'
import hashlib
import importlib.util
import json
import pathlib
import re
import sys

receipt_path, linux_path, windows_path, builder_path = map(pathlib.Path, sys.argv[1:])
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("openrc_native_receipt_builder", builder_path)
if spec is None or spec.loader is None:
    raise SystemExit(f"could not load native receipt validator: {builder_path}")
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)
lock = builder.locked.load_lock()
expected_source_hash = builder.source_digest()
receipt = json.loads(receipt_path.read_text(encoding="utf-8"))
if not isinstance(receipt, dict) or receipt.get("format") != "openrc-ground-vehicle-native-receipt":
    raise SystemExit("native build receipt is missing or has the wrong format")
if receipt.get("backend") != "native" or type(receipt.get("abi_version")) is not int or receipt["abi_version"] != 1:
    raise SystemExit("native receipt does not identify the supported native ABI")
backend_version = receipt.get("backend_version")
solver_version = receipt.get("solver_version")
if not isinstance(backend_version, str) or not backend_version or not isinstance(solver_version, str) or not solver_version:
    raise SystemExit("native receipt has no backend/solver identity")
platforms = receipt.get("platforms")
if not isinstance(platforms, dict):
    raise SystemExit("native receipt has no platform map")
common = ("backend", "backend_version", "abi_version", "solver_version")
hex64 = re.compile(r"[0-9a-f]{64}\Z")
expected_paths = {"linux": linux_path, "windows": windows_path}
declared_source = receipt.get("source_sha256")
if "source_sha256" in receipt and (not isinstance(declared_source, str) or not hex64.fullmatch(declared_source)):
    raise SystemExit("native receipt has an invalid envelope source_sha256")
source_hash = declared_source if "source_sha256" in receipt else None
verified = {}
for platform, binary_path in expected_paths.items():
    row = platforms.get(platform)
    if not isinstance(row, dict):
        raise SystemExit(f"native receipt lacks the {platform} platform row")
    builder.validate_platform_receipt(platform, row, lock, expected_source_hash)
    if row.get("platform") != platform or row.get("architecture") != "x86_64":
        raise SystemExit(f"native {platform} receipt row has the wrong platform/architecture")
    if type(row.get("abi_version")) is not int or row["abi_version"] != 1:
        raise SystemExit(f"native {platform} receipt row has a non-integer or unsupported ABI version")
    for key in common:
        if row.get(key) != receipt.get(key):
            raise SystemExit(f"native {platform} receipt row disagrees with envelope field {key}")
    for key in ("source_sha256", "toolchain_sha256", "binary_sha256"):
        value = row.get(key)
        if not isinstance(value, str) or not hex64.fullmatch(value):
            raise SystemExit(f"native {platform} receipt has an invalid {key}")
    if source_hash is None:
        source_hash = row["source_sha256"]
    elif row["source_sha256"] != source_hash:
        raise SystemExit(f"native {platform} receipt row disagrees with the shared source identity")
    if not isinstance(row.get("toolchain"), dict):
        raise SystemExit(f"native {platform} receipt has no toolchain details")
    if not binary_path.is_file():
        raise SystemExit(f"export omitted required native artifact: {binary_path}")
    actual_hash = hashlib.sha256(binary_path.read_bytes()).hexdigest()
    if actual_hash != row["binary_sha256"]:
        raise SystemExit(f"exported {platform} native artifact differs from its receipt: {binary_path}")
    verified[platform] = {
        "binary": str(binary_path),
        "binary_sha256": actual_hash,
        "toolchain_sha256": row["toolchain_sha256"],
    }
print(json.dumps({
    "format": "openrc-native-export-artifacts-v1",
    "backend": receipt["backend"],
    "backend_version": backend_version,
    "abi_version": receipt["abi_version"],
    "solver_version": solver_version,
    "source_sha256": source_hash,
    "platforms": verified,
}, sort_keys=True))
PYRECEIPT

echo "== prepare empty-project host probe with the exact Linux editor sidecar"
[[ "$(uname -s)" == "Linux" ]] || { echo "native package smoke requires a Linux host editor"; exit 1; }
HOST_GODOT="$HOST_PROBE/$(basename "$GODOT")"
HOST_SIDECAR="$HOST_PROBE/libopenrc_ground_vehicle.so"
cp "$GODOT" "$HOST_GODOT"
chmod 755 "$HOST_GODOT"
cp "$DIST/linux/libopenrc_ground_vehicle.so" "$HOST_SIDECAR"
cmp -s "$GODOT" "$HOST_GODOT" || { echo "host editor staging changed the pinned binary"; exit 1; }
cmp -s "$DIST/linux/libopenrc_ground_vehicle.so" "$HOST_SIDECAR" || { echo "host native sidecar staging changed the exported binary"; exit 1; }
echo "host editor $(sha256sum "$HOST_GODOT" | cut -d ' ' -f1); Linux sidecar $(sha256sum "$HOST_SIDECAR" | cut -d ' ' -f1)"

mkdir -p "$NK3_EVIDENCE/user-data"
LINUX_EXE="$DIST/linux/openrc-simulator.x86_64"
echo "== NK-3: qualify the exact exported Linux executable"
for mode in stage lifecycle replay helicopter helicopter-radio; do
  required_markers=(--require-text "NATIVE_QUALIFICATION preloaded=false"
                    --require-text "NATIVE_QUALIFICATION mode=$mode verdict=pass")
  case "$mode" in
    helicopter) required_markers+=(--require-text "NK3_NATIVE_HELICOPTER_NATIVE verdict=pass") ;;
    helicopter-radio) required_markers+=(--require-text "NK3_NATIVE_HELICOPTER_RADIO_NATIVE verdict=pass") ;;
  esac
  XDG_DATA_HOME="$NK3_EVIDENCE/user-data" python3 "$ROOT/tools/godot/run_checked.py" --timeout 600 --out-dir "$NK3_EVIDENCE/checks" \
    --label "nk3-package-$mode" "${required_markers[@]}" -- \
    "$LINUX_EXE" --headless --audio-driver Dummy -- --quick-flight "--native-qualification=$mode"
done

echo "== NK-3: replay the recorded native flight with the shipped executable and player CLI"
mapfile -d '' -t NK3_NATIVE_LOGS < <(find "$NK3_EVIDENCE/user-data" -type f -name native.orfl -print0)
if [[ "${#NK3_NATIVE_LOGS[@]}" -ne 1 ]]; then
  echo "expected exactly one recorded native flight in $NK3_EVIDENCE/user-data"; exit 1
fi
python3 "$ROOT/tools/flight_log/flight_log.py" replay "${NK3_NATIVE_LOGS[0]}" \
  --release-executable "$LINUX_EXE" --out "$NK3_EVIDENCE/player-replay" --timeout 300
python3 - "$NK3_EVIDENCE/player-replay/replay.json" <<'PYREPLAY'
import json
import pathlib
import sys

report = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
baseline = report.get("baseline_stage_backend")
if not isinstance(baseline, dict) or baseline.get("backend") != "native" \
        or report.get("current_stage_backend") != baseline:
    raise SystemExit("player replay did not use the recorded native stage")
print("player CLI exactly replayed the recorded native stage")
PYREPLAY

echo "== NK-3: compare reference and native production sessions in the exported executable"
python3 "$ROOT/research/performance/session_baseline.py" --release-executable --godot "$LINUX_EXE" \
  --out "$NK3_EVIDENCE/production-pair" --aircraft jensen-das-ugly-stik-60 --case trim,runway \
  --warmup-ticks 24 --sample-ticks 240 --repeats 1 --compare-backends --timeout 300

echo "== NK-3: check default selection, explicit reference and fallback in the exported executable"
python3 "$ROOT/research/native-kernel/test_default_route.py" --release-executable "$LINUX_EXE" \
  --out "$NK3_EVIDENCE/default-route"

echo "== smoke test: the exported Linux binary flies trimmed level flight with native physics"
TRACE="$NK3_EVIDENCE/trimmed.csv"
python3 "$ROOT/tools/godot/run_checked.py" --timeout 180 --out-dir "$NK3_EVIDENCE/checks" \
  --label nk3-package-trimmed -- "$LINUX_EXE" --headless --audio-driver Dummy -- --trace="$TRACE" --t=3 > "$LOG" 2>&1 \
  || { cat "$LOG"; echo "exported binary failed"; exit 1; }
cat "$LOG"
python3 - "$LOG" "$TRACE" <<'PYBACKEND'
import json
from pathlib import Path
import sys

log, trace = (Path(path).read_text(encoding="utf-8") for path in sys.argv[1:])
statuses = [line.removeprefix("physics backend: ") for line in log.splitlines() if line.startswith("physics backend: ")]
identities = [line.removeprefix("# stage_backend: ") for line in trace.splitlines() if line.startswith("# stage_backend: ")]
if len(statuses) != 1 or len(identities) != 1:
    raise SystemExit("exported flight did not report exactly one backend status and trace identity")
status = json.loads(statuses[0])
identity = json.loads(identities[0].replace('&"', '"'))
if status.get("requested") != "native" or status.get("reason") != "" \
        or status.get("identity", {}).get("backend") != "native" or identity != status["identity"]:
    raise SystemExit("exported default flight did not install and record the verified native stage")
print("exported flight requested, installed and recorded the native stage")
PYBACKEND
python3 "$HERE/tests/check_trimmed_flight.py" "$TRACE" --duration=3
grep -qxF "# app_build: $VERSION" "$TRACE" || { grep "^# app_" "$TRACE"; echo "the exported binary does not report build $VERSION"; exit 1; }
echo "exported binary reports build $VERSION; NK-3 evidence: $NK3_EVIDENCE"

echo "== macOS bundle: universal and ad-hoc signed"
python3 "$HERE/tests/check_macos_export.py" "$DIST/macos/OpenRC Simulator.zip"

python3 "$ROOT/research/rc-monster-truck/native/build_macos.py" --check-export --archive "$DIST/macos/OpenRC Simulator.zip"

echo "== version fields: .exe VERSIONINFO and Info.plist carry config/version $NUMERIC"
python3 "$HERE/tests/check_build_versions.py" "$DIST/windows/OpenRC Simulator.exe" "$DIST/macos/OpenRC Simulator.zip" "$NUMERIC"

echo "== default field and compiled loader are present in all three packs (empty-project smoke)"
# Do not use --path app: that would mask a missing JSON with the loose source file.
FIELD_SHA="$(sha256sum "$HERE/data/fields/default.json" | cut -d ' ' -f1)"
export OPENRC_EXPECTED_COMPANION_BINDING=absent
if [[ -f "$HERE/data/ai/companions/source-binding.json" ]]; then
  OPENRC_EXPECTED_COMPANION_BINDING="$(sha256sum "$HERE/data/ai/companions/source-binding.json" | cut -d ' ' -f1)"
fi
FIELD_COMPLETION="$(python3 - "$HERE/data/fields/default.json" <<'PYFIELD'
import json
from pathlib import Path
import sys

try:
    positions = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))["objects"][0]["positions"]["value"]
    if not isinstance(positions, list) or not positions:
        raise ValueError("default field has no tree positions")
except (OSError, ValueError, KeyError, IndexError, TypeError) as error:
    raise SystemExit(f"cannot determine default field completion marker: {error}")
print(f"Pack tree catalog, imported atlas, license and {len(positions)}-tree field validated")
PYFIELD
)"
python3 - "$DIST/macos/OpenRC Simulator.zip" "$PACK_PROBE/macos.pck" <<'PYPACK'
import pathlib, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    packs = [name for name in archive.namelist() if name.endswith(".pck")]
    assert len(packs) == 1, packs
    pathlib.Path(sys.argv[2]).write_bytes(archive.read(packs[0]))
PYPACK
MAC_GROUND_COMPLETION="Mac ground release resources verified"
run_checked export-mac-ground 60 --require-text "$MAC_GROUND_COMPLETION" -- \
  "$GODOT" --headless --path "$PACK_PROBE" --audio-driver Dummy \
  --script "$HERE/tests/check_mac_ground_pack.gd" -- "$PACK_PROBE/macos.pck" \
  "$HERE/native/ground_vehicle/macos-release" > "$LOG" 2>&1 \
  || { cat "$LOG"; echo "Mac ground pack check failed"; exit 1; }
require_completion_line "$MAC_GROUND_COMPLETION" >> "$LOG" 2>&1 \
  || { cat "$LOG"; echo "Mac ground pack check failed"; exit 1; }
cat "$LOG"
for pack in "$DIST/linux/openrc-simulator.x86_64" "$DIST/windows/OpenRC Simulator.exe" "$PACK_PROBE/macos.pck"; do
  pack_label="$(basename "$pack")"
  run_checked "export-field-$pack_label" 60 --require-text "$FIELD_COMPLETION" -- \
    "$GODOT" --headless --path "$PACK_PROBE" --audio-driver Dummy \
    --script "$HERE/tests/check_field_pack.gd" -- "$pack" "$FIELD_SHA" > "$LOG" 2>&1 \
    || { cat "$LOG"; echo "field pack check failed: $pack"; exit 1; }
  require_completion_line "$FIELD_COMPLETION" >> "$LOG" 2>&1 \
    || { cat "$LOG"; echo "field pack check failed: $pack"; exit 1; }
  cat "$LOG"
  echo "host-side resource check on Linux editor; this does not execute the target OS binary: $pack"
  run_checked "export-rotorcraft-$pack_label" 60 \
    --require-text "Rotorcraft package smoke: 8 checks, 0 failures" -- \
    "$HOST_GODOT" --headless --path "$PACK_PROBE" --audio-driver Dummy \
    --main-pack "$pack" --script "$ROOT/research/aircraft-standardization/rotorcraft_package_smoke.gd" > "$LOG" 2>&1 \
    || { cat "$LOG"; echo "rotorcraft pack check failed: $pack"; exit 1; }
  require_completion_line "Rotorcraft package smoke: 8 checks, 0 failures" >> "$LOG" 2>&1 \
    || { cat "$LOG"; echo "rotorcraft pack check failed: $pack"; exit 1; }
  cat "$LOG"
done

echo "== exported Linux pack selects its exact host-native implementation from an empty project"
run_checked export-native-package 60 --require-text "R11_NATIVE_PACKAGE_SMOKE " \
  --require-text '"passed":true' -- "$HOST_GODOT" --headless --path "$PACK_PROBE" --audio-driver Dummy \
  --main-pack "$DIST/linux/openrc-simulator.x86_64" \
  --script "$HERE/tests/check_native_pack.gd" > "$LOG" 2>&1 \
  || { cat "$LOG"; echo "native package identity check failed"; exit 1; }
cat "$LOG"
python3 - "$LOG" <<'PYNATIVE'
import json
from pathlib import Path
import re
import sys

prefix = "R11_NATIVE_PACKAGE_SMOKE "
lines = (re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", line) for line in
         Path(sys.argv[1]).read_text(encoding="utf-8").splitlines())
reports = [line.removeprefix(prefix) for line in lines if line.startswith(prefix)]
try:
    if len(reports) != 1:
        raise ValueError("expected exactly one native package report")
    report = json.loads(reports[0])
    if not isinstance(report, dict) or report.get("format") != "openrc-r11-host-native-package-smoke-v1" \
            or report.get("passed") is not True:
        raise ValueError("native package report is not a successful host-native result")
except (ValueError, TypeError) as error:
    raise SystemExit(f"native package identity check failed: {error}")
PYNATIVE

echo "== MP-PUB-03: experimental four-pilot Club in the Linux download"
(
  cd "$ROOT"
  unset OPENRC_MP_INVITATION OPENRC_CLUB_CLOCK OPENRC_CLUB_VPN_PEER OPENRC_RC_TRACK
  export OPENRC_TELEMETRY_DISABLE=1
  for mode in offline installed; do
    installed=false
    if [[ $mode == installed ]]; then
      cp -R "$NK3_EVIDENCE/club-linux" "$DIST/linux/experimental-club"
      installed=true
    fi
    XDG_DATA_HOME="$NK3_EVIDENCE/club-$mode" OPENRC_CLUB_PACKAGE_CHECK="$mode" \
      run_checked "club-$mode" 300 --require-text "MP-PUB package installed=$installed home_return=true" \
      -- "$LINUX_EXE" --headless --audio-driver Dummy > "$LOG" 2>&1 || { cat "$LOG"; exit 1; }
  done
)
echo "== packages"
python3 "$ROOT/tools/release/legal_notices.py" --root "$ROOT" --inputs "$DIST/.release-inputs.json" \
  --output "$DIST/linux/legal"
cp -R "$DIST/linux/legal" "$DIST/windows/legal"
cp -R "$ROOT/tmp/club-windows/experimental-club" "$DIST/windows/experimental-club"
# Include exporter-managed GDExtension libraries beside the executable, preserving their relative paths.
(cd "$DIST/linux" && zip -q -9 -r "$DIST/openrc-simulator-$VERSION-linux-x86_64.zip" .)
python3 "$ROOT/services/multiplayer/check_release.py" "$DIST/openrc-simulator-$VERSION-linux-x86_64.zip" \
  "$NK3_EVIDENCE/club-quic" "$DIST/linux/experimental-club"
(cd "$DIST/windows" && zip -q -9 -r "$DIST/openrc-simulator-$VERSION-windows-x86_64.zip" .)
python3 "$ROOT/tools/release/macos_reference_receipt.py" package-zip \
  "$DIST/macos/OpenRC Simulator.zip" --output "$DIST/openrc-simulator-$VERSION-macos-universal.zip" \
  --inputs "$DIST/.release-inputs.json" --root "$ROOT" --legal-notices "$DIST/linux/legal" \
  --club-dir "$ROOT/tmp/club-macos/experimental-club"
echo "== final macOS archive: universal and ad-hoc signed"
python3 "$HERE/tests/check_macos_export.py" "$DIST/openrc-simulator-$VERSION-macos-universal.zip"
PACKAGES=("openrc-simulator-$VERSION-linux-x86_64.zip"
          "openrc-simulator-$VERSION-windows-x86_64.zip"
          "openrc-simulator-$VERSION-macos-universal.zip")
for package in "${PACKAGES[@]}"; do
  [ -s "$DIST/$package" ] || { echo "missing package: $package" >&2; exit 1; }
  if [[ "${GITHUB_REF:-}" == refs/tags/* ]]; then
    bytes=$(stat -c %s "$DIST/$package")
    if (( bytes >= 2147483648 )); then
      echo "$package is $bytes bytes. GitHub release assets must be smaller than 2 GiB." >&2
      exit 1
    fi
  fi
done
echo "== final archive ABI inventory and release manifest"
python3 "$ROOT/tools/release/elf_audit.py" "$DIST/${PACKAGES[0]}" --output "$DIST/linux-abi.json"
python3 "$ROOT/tools/release/manifest.py" finalize --root "$ROOT" --directory "$DIST" \
  --inputs "$DIST/.release-inputs.json"
(cd "$DIST" && sha256sum --check --strict SHA256SUMS)
# CI consumes only this successful run; a failed export must never publish an output handle.
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  printf 'package_dir=%s\nversion=%s\n' "$DIST" "$VERSION" >> "$GITHUB_OUTPUT"
fi
echo "== verified packages: $DIST"
