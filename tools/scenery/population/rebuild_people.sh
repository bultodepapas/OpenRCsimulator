#!/usr/bin/env bash
# Rebuilds the field people (SC-HUM-14): generate_people.py poses and dresses each one at full detail,
# finish_people.py drapes the clothes and models hats and sunglasses, bake_people.py writes the meshes and maps of
# each quality tier to .tools/sc-hum-authoring/baked. Install the result with install_people.py.
#   tools/scenery/population/rebuild_people.sh                       # all 12
#   tools/scenery/population/rebuild_people.sh pilot_polo:pilot woman_tee:seated
# JOBS sets how many run at once (default 2; each uses up to 6 threads and about 3 GB). Baking uses an OptiX or CUDA
# GPU when there is one. Needs the isolated MPFB setup in .tools/sc-hum-authoring
# (docs/research/scenery-implementation/SC-HUM-00).
set -euo pipefail
ROOT="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
export ST="$ROOT/.tools/sc-hum-authoring" HERE="$ROOT/tools/scenery/population"
export BLENDER="${BLENDER_PATH:-$ROOT/.tools/blender-5.2.2-linux-x64/blender}"
ALL="pilot_polo:pilot pilot_veteran:pilot pilot_woman:pilot casual_shirt:standing woman_tee:standing
casual_jacket:standing mechanic_overalls:standing woman_tee:seated veteran_cap:seated mechanic_overalls:working
casual_shirt:working woman_tee:working"
export BLENDER_USER_CONFIG="$ST/blender-user/config" BLENDER_USER_SCRIPTS="$ST/blender-user/scripts" \
  BLENDER_USER_DATAFILES="$ST/blender-user/datafiles" BLENDER_USER_EXTENSIONS="$ST/blender-user/extensions"
[ -d "$ST/mpfb/data" ] || { echo "MPFB data missing in $ST/mpfb (see SC-HUM-00)" >&2; exit 1; }

build_one() {
  local outfit="${1%%:*}" pose="${1##*:}" id work
  if [ "$pose" = pilot ]; then id="$outfit"; else id="${outfit}_${pose/seated/sitting}"; fi
  work="$ST/people/$id"
  mkdir -p "$work" "$ST/baked"
  stage() {
    local log="$work/$1.log"; shift
    # Blender can report a script error and still exit zero.
    if ! "$BLENDER" --background --factory-startup -t 6 --python-exit-code 3 --python "$@" > "$log" 2>&1 \
        || grep -q "^Traceback" "$log"; then
      echo "FAILED $id (see $log)" >&2; return 1
    fi
  }
  stage 1-generate "$HERE/generate_people.py" -- --pose "$pose" --outfit "$HERE/outfits/$outfit.json" \
    --mpfb-user-data "$ST/mpfb" --output-dir "$work" || return 1
  stage 2-finish "$HERE/finish_people.py" -- "$HERE/outfits/$outfit.json" "$work/person_${outfit}_${pose}_full.blend" \
    "$work/shaped.blend" || return 1
  stage 3-bake "$HERE/bake_people.py" -- "$work/shaped.blend" "$ST/baked" "$id" || return 1
  grep "^TIER" "$work/3-bake.log"
}
export -f build_one
printf '%s\n' ${*:-$ALL} | xargs -P "${JOBS:-2}" -I{} bash -c 'build_one "$1"' _ {}
echo "baked in $ST/baked; install with: python3 tools/scenery/population/install_people.py $ST/baked"
