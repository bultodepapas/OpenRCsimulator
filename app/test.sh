#!/usr/bin/env bash
# Headless checks (no display needed). Fails if any script fails to parse or any test fails.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# Validate before submitting a new suite. An inherited attempt first installs
# its normal receipt trap, then rejects invalid values without resolving Godot.
validate_import_timeout() {
  IMPORT_TIMEOUT="${OPENRC_IMPORT_TIMEOUT-600}"
  if [[ ! "$IMPORT_TIMEOUT" =~ ^[0-9]{1,4}$ ]] || (( 10#$IMPORT_TIMEOUT < 1 || 10#$IMPORT_TIMEOUT > 1800 )); then
    echo "OPENRC_IMPORT_TIMEOUT must be an integer from 1 to 1800 seconds" >&2
    exit 2
  fi
  IMPORT_TIMEOUT="$((10#$IMPORT_TIMEOUT))"
}
if [[ -z "${OPENRC_TESTQUEUE_CONTEXT:-}" ]]; then validate_import_timeout; fi
if python3 "$HERE/../tools/testqueue/entry.py" suite -- "$@"; then
  exit 0
else
  queue_status=$?
  [[ "$queue_status" == 100 ]] || exit "$queue_status"
fi
if [[ -n "${OPENRC_TESTQUEUE_CONTEXT:-}" ]]; then
  trap 'queue_status=$?; python3 "$HERE/../tools/testqueue/entry.py" receipt suite "$queue_status"' EXIT
  validate_import_timeout
fi
# Full local verification remains the default. CI runs every partition as a required job.
TEST_PART="${OPENRC_TEST_PART:-all}"
UNIT_SHARDS="${OPENRC_UNIT_SHARDS:-1}"
UNIT_SHARD="${OPENRC_UNIT_SHARD:-0}"
UNIT_FAILURE_LIMIT="${OPENRC_UNIT_FAILURE_LIMIT-1}"
[[ "$UNIT_FAILURE_LIMIT" =~ ^[123]$ ]] || { echo "OPENRC_UNIT_FAILURE_LIMIT must be 1, 2 or 3" >&2; exit 2; }
CHECK_OUT="${OPENRC_CHECK_OUT:-$HERE/../tmp/godot-checks}"
EXPECTED_CHECK_OUT="${OPENRC_EXPECTED_CHECK_OUT:-$HERE/../tmp/godot-checks-expected}"
case "$TEST_PART" in all|integration|integration-source|integration-parse|integration-runtime|units) ;; *) echo "invalid OPENRC_TEST_PART" >&2; exit 2 ;; esac
PARSE_COVERAGE=full
if [[ "${OPENRC_PARSE_WITH_UNITS+x}" ]]; then
  [[ "$OPENRC_PARSE_WITH_UNITS" == 1 && "$TEST_PART" == integration ]] || {
    echo "OPENRC_PARSE_WITH_UNITS=1 requires OPENRC_TEST_PART=integration" >&2; exit 2
  }
  PARSE_COVERAGE=excluding-units
elif [[ "$TEST_PART" == all ]]; then
  PARSE_COVERAGE=excluding-units
fi
[[ "$UNIT_SHARDS" =~ ^[1-9][0-9]*$ && "$UNIT_SHARD" =~ ^(0|[1-9][0-9]*)$ ]] || { echo "invalid unit shard numbers" >&2; exit 2; }
(( UNIT_SHARDS <= 128 && UNIT_SHARD < UNIT_SHARDS )) || { echo "unit shard out of range" >&2; exit 2; }
if [[ "$TEST_PART" != units && ( "$UNIT_SHARDS" != 1 || "$UNIT_SHARD" != 0 ) ]]; then
  echo "unit shard selection requires OPENRC_TEST_PART=units" >&2; exit 2
fi
python3 - "$CHECK_OUT" "$EXPECTED_CHECK_OUT" <<'PY'
from pathlib import Path
import sys

positive, expected = (Path(value).resolve() for value in sys.argv[1:])
def contains(parent: Path, child: Path) -> bool:
    return parent == child or parent in child.parents

if contains(positive, expected) or contains(expected, positive):
    raise SystemExit("positive and expected-failure evidence collections must be disjoint")
PY
mkdir -p "$EXPECTED_CHECK_OUT"
GODOT="$("$HERE/get-godot.sh")"
run_with_timeout() {
  local timeout_seconds="$1"
  shift
  local out_dir="${OPENRC_CHECK_OUT:-$CHECK_OUT}"
  local runner_args=(--timeout "$timeout_seconds")
  if [[ "$out_dir" != "$CHECK_OUT" ]]; then
    if [[ -n "${OPENRC_CHECK_LABEL:-}" ]]; then runner_args+=(--label "$OPENRC_CHECK_LABEL"); fi
    if [[ -n "${OPENRC_CHECK_REQUIRED_TEXT:-}" ]]; then runner_args+=(--require-text "$OPENRC_CHECK_REQUIRED_TEXT"); fi
  fi
  runner_args+=(--out-dir "$out_dir")
  python3 "$HERE/../tools/godot/run_checked.py" "${runner_args[@]}" \
    -- "$GODOT" --headless --path "$HERE" --audio-driver Dummy "$@"
}
run() { run_with_timeout 60 "$@"; }
run_reference_unit() {
  # Full runs (and CI integration paired with every unit shard) execute the
  # stronger oracle-enabled form once in the unit phase. Standalone source /
  # integration checks must retain their runtime reference comparisons.
  if [[ "$PARSE_COVERAGE" == excluding-units ]]; then return 0; fi
  run "$@"
}

# BEGIN section helpers
# Each integration gate is written as
#   section "label"; section_body() {
#   ...commands...
#   }; end_section
# end_section runs the body in its own subshell with errexit, so one gate cannot change
# another's variables or directory. OPENRC_KEEP_GOING=1 (CI) records a failed gate and
# continues with the next gates and phases; the exit status still fails and the EXIT trap
# lists every failed gate. The default 0 stops at the first failure.
KEEP_GOING="${OPENRC_KEEP_GOING-0}"
[[ "$KEEP_GOING" == 0 || "$KEEP_GOING" == 1 ]] || { echo "OPENRC_KEEP_GOING must be 0 or 1" >&2; exit 2; }
FAILED_SECTIONS=()
SECTION_LABEL=""
section() {
  if [[ -n "$SECTION_LABEL" ]] || declare -F section_body > /dev/null; then
    echo "test.sh: section '${SECTION_LABEL:-?}' is not closed by end_section before '$1'" >&2
    exit 2
  fi
  SECTION_LABEL="$1"
  SECTION_START="${EPOCHREALTIME:-$SECONDS}"
  echo "== $1"
}
end_section() {
  local status=0
  [[ -n "$SECTION_LABEL" ]] && declare -F section_body > /dev/null \
    || { echo "test.sh: end_section without section and section_body" >&2; exit 2; }
  set +e
  ( set -e; section_body )
  status=$?
  set -e
  unset -f section_body
  if [[ -n "${CASE_LOG:-}" ]]; then
    printf 'section\t%s\t%s\t%s\t%s\n' "$SECTION_LABEL" "$SECTION_START" "${EPOCHREALTIME:-$SECONDS}" "$status" >> "$CASE_LOG"
  fi
  if (( status != 0 )); then
    FAILED_SECTIONS+=("$SECTION_LABEL (exit $status)")
    echo "FAILED: $SECTION_LABEL (exit $status)" >&2
    SECTION_LABEL=""
    [[ "$KEEP_GOING" == 1 ]] || exit "$status"
  fi
  SECTION_LABEL=""
}
# Prints the failed gates; returns nonzero when any gate failed or one was left unclosed.
report_sections() {
  if [[ -n "$SECTION_LABEL" ]]; then
    FAILED_SECTIONS+=("$SECTION_LABEL (interrupted, or not closed by end_section)")
    SECTION_LABEL=""
  fi
  (( ${#FAILED_SECTIONS[@]} == 0 )) && return 0
  echo "== ${#FAILED_SECTIONS[@]} failed section(s):" >&2
  printf '  %s\n' "${FAILED_SECTIONS[@]}" >&2
  return 1
}
# END section helpers

# L6a imports the runtime PNG before tests; a clean checkout has no editor cache.
IMPORT_LOG="$(mktemp)"
echo "== import resource dependencies"
if ! run_with_timeout "$IMPORT_TIMEOUT" --import > "$IMPORT_LOG" 2>&1; then
  cat "$IMPORT_LOG"; rm -f "$IMPORT_LOG"; exit 1
fi
rm -f "$IMPORT_LOG"

# The receipt records only successful, individually executed parse and unit scripts.
# Give each run fresh receipt filenames; checked diagnostic directories remain separate.
mkdir -p "$CHECK_OUT"
LOG="$(mktemp)"
RUN_SUFFIX="${LOG##*/}"
CASE_LOG="$CHECK_OUT/cases-$TEST_PART-$UNIT_SHARD-$RUN_SUFFIX.tsv"
: > "$CASE_LOG"
ROSTER="$(mktemp)"; ROSTER_CURRENT="$(mktemp)"; ROSTER_DONE="$(mktemp)"; ROSTER_STATE="$(mktemp)"
trap 'queue_status=$?; if ! report_sections && (( queue_status == 0 )); then queue_status=1; fi; rm -f "$LOG" "$ROSTER" "$ROSTER_CURRENT" "$ROSTER_DONE" "$ROSTER_STATE"; if [[ -n "${OPENRC_TESTQUEUE_CONTEXT:-}" ]]; then python3 "$HERE/../tools/testqueue/entry.py" receipt suite "$queue_status"; fi; exit "$queue_status"' EXIT
ROSTER_HELPER="$HERE/../tools/ci/phase_roster.py"
collect_parse_roster() {
  python3 "$ROSTER_HELPER" collect "$HERE" parse "$PARSE_COVERAGE"
}
collect_unit_roster() {
  python3 "$ROSTER_HELPER" collect "$HERE" units units
}

if [[ "$TEST_PART" == all || "$TEST_PART" == integration || "$TEST_PART" == integration-source ]]; then
section "CI and local generated source checks"; section_body() {
bash "$HERE/../tools/ci/check-sources.sh"
}; end_section
section "Mass trace contract mutations"; section_body() {
python3 "$HERE/tests/test_mass_trace_contract.py"
}; end_section
section "GP-12: fixed-brake comparison failure controls"; section_body() {
python3 -m unittest discover -s "$HERE/../tools/godot" -p test_fixed_brake_legacy.py
}; end_section

section "LU-30: downloaded power-line extracts stay current"; section_body() {
python3 "$HERE/../tools/scenery/bake_power_cable.py" --check
python3 "$HERE/../tools/scenery/bake_power_insulator.py" --check --godot "$GODOT"
}; end_section

section "PT1h-R1: real-engine diagnostic failure matrix"; section_body() {
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/../tools/godot/test_run_checked.py" NativeGodotTests
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/../tools/godot/test_frame_capture.py"
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/../tools/godot/test_lifecycle_probe.py" LifecycleProbeFixtureTests
}; end_section

section "HELI-03a/04: independent mean-inflow reference stays current"; section_body() {
python3 "$HERE/../research/helicopter/reference/test_johnson_inflow.py"
python3 "$HERE/../research/helicopter/reference/make_oracle.py" --check
run_reference_unit --script res://tests/test_heli_inflow.gd -- --oracle="$HERE/../research/helicopter/reference/oracle.json"
}; end_section

section "HELI-04-R1/05: transient flow and main-rotor references stay current"; section_body() {
python3 "$HERE/../research/helicopter/reference/test_dynamic_inflow.py"
python3 "$HERE/../research/helicopter/reference/test_main_rotor.py"
python3 "$HERE/../research/helicopter/reference/make_dynamic_oracle.py" --check
python3 "$HERE/../research/helicopter/reference/make_main_rotor_oracle.py" --check
run_reference_unit --script res://tests/test_heli_dynamic_inflow.gd -- --oracle="$HERE/../research/helicopter/reference/dynamic_oracle.json"
run_reference_unit --script res://tests/test_heli_main_rotor.gd -- --oracle="$HERE/../research/helicopter/reference/main_rotor_oracle.json"
}; end_section

section "HELI-06a: linearized tail-rotor reference stays current"; section_body() {
python3 "$HERE/../research/helicopter/reference/test_tail_rotor.py"
python3 "$HERE/../research/helicopter/reference/make_tail_rotor_oracle.py" --check
run_reference_unit --script res://tests/test_heli_tail_rotor.gd -- --oracle="$HERE/../research/helicopter/reference/tail_rotor_oracle.json"
}; end_section

section "HELI-06b/c: passive airframe and joint aerodynamic stage"; section_body() {
python3 "$HERE/../research/helicopter/reference/test_airframe.py"
python3 "$HERE/../research/helicopter/reference/make_airframe_oracle.py" --check
run_reference_unit --script res://tests/test_heli_airframe.gd -- --oracle="$HERE/../research/helicopter/reference/airframe_oracle.json"
run_reference_unit --script res://tests/test_heli_aerodynamic_stage.gd
}; end_section

section "HELI-16: generated experimental rotorcraft quantities stay current"; section_body() {
python3 "$HERE/../research/helicopter/xcell/derive.py" --check
python3 "$HERE/../research/helicopter/xcell/test_derive.py"
}; end_section

section "HELI-36a: advanced laboratory candidate identity and admission"; section_body() {
python3 "$HERE/../research/helicopter/hx700/derive.py" --check
python3 "$HERE/../research/helicopter/hx700/test_derive.py"
}; end_section

section "HELI-25c: articulated inspection source, bindings and copy identity"; section_body() {
python3 "$HERE/../research/helicopter/assets/compile_hx700_articulated.py"
python3 "$HERE/../research/helicopter/assets/compile_hx700_motion.py" --check
python3 "$HERE/../research/helicopter/assets/test_compile_hx700_motion.py"
}; end_section

section "D11-R1: induced-flow aileron derivation"; section_body() {
python3 -m unittest discover -s "$HERE/../research/aero" -p "test_aileron_effectiveness.py"
}; end_section

section "AS-01/02: versioned aircraft contract and migration stay current"; section_body() {
python3 "$HERE/../research/aircraft-standardization/build_schema.py" --check
python3 "$HERE/../research/aircraft-standardization/parameter_register.py" --check
python3 "$HERE/../research/aircraft-standardization/migrate.py" --check-known
python3 "$HERE/../research/aircraft-standardization/test_migrate.py"
python3 "$HERE/../research/aircraft-standardization/test_physical_identity_sources.py"
}; end_section

section "AS-07/09: shared aircraft modules and generated model bindings"; section_body() {
python3 "$HERE/../research/aircraft-standardization/test_conformance.py"
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/../research/aircraft-standardization/test_modules.py"
python3 "$HERE/../research/aircraft-standardization/build_models.py" --check
python3 "$HERE/../research/aircraft-standardization/test_models.py"
python3 "$HERE/../research/aircraft-standardization/test_moonrunner_geometry.py"
python3 "$HERE/../research/aircraft-standardization/test_moonrunner_overlay.py"
python3 "$HERE/../tools/aircraft/moonrunner/test_lab.py"
python3 "$HERE/../tools/skins/test_skin_kits.py"
python3 "$HERE/../tools/skins/test_audit_stock_paints.py"
}; end_section

section "AS-VF: Extra 300 EP source geometry, textures and aircraft data"; section_body() {
extra="$HERE/../research/extra-300-electric"
python3 "$extra/build_aircraft.py" --check
python3 "$extra/build_wheel_profile.py" --check
python3 "$extra/build_costing_entry.py" --check
python3 "$extra/build_visual.py" --check
python3 "$extra/test_visual.py"
}; end_section

section "BG-02: experimental Big Gasser costing and presentation"; section_body() {
gasser="$HERE/../research/big-gasser"
python3 "$gasser/test_build_aircraft.py"
python3 "$gasser/build_costing_entry.py" --check
python3 "$gasser/test_visual.py"
python3 "$gasser/test_review_roll.py"
}; end_section

section "GTP-04: experimental Twin Porter source outputs stay current"; section_body() {
porter="$HERE/../research/guaro3d-twin-porter"
python3 "$porter/build_aircraft.py" --check
python3 "$porter/build_wheel_profile.py" --check
python3 "$porter/build_costing_entry.py" --check
python3 "$porter/build_game_visual.py" --check
python3 "$porter/test_inspect_source.py"
}; end_section

section "CR-29: sourced economics catalog and aircraft coverage stay current"; section_body() {
python3 "$HERE/../research/crash-economics/build_catalog.py" --check
python3 "$HERE/../research/crash-economics/build_runtime.py" --check
python3 -m unittest discover -s "$HERE/../research/crash-economics" -p 'test_*.py'
}; end_section

section "AE-01: generated Workshop descriptors and exact-byte checkout bindings"; section_body() {
python3 "$HERE/../research/aircraft-editor/build_descriptors.py" --check
python3 "$HERE/../research/aircraft-editor/test_descriptor_checkout.py"
}; end_section

section "AE-24: generated presentation bindings and source pins stay current"; section_body() {
python3 "$HERE/../research/aircraft-standardization/build_customization.py" --check
python3 "$HERE/../research/aircraft-standardization/test_customization.py"
}; end_section

section "AUD-12: generated Master safety-limiter bus layout stays current"; section_body() {
run --script "$HERE/../tools/audio/make_bus_layout.gd" -- --check
}; end_section

section "BAT-05/06: generated battery data and the independent pack_ecm reference stay current"; section_body() {
python3 "$HERE/../research/battery/bat-05/build_batteries.py" --check
python3 "$HERE/../research/battery/test_ecm_reference.py"
BAT06_PROBE="$(mktemp)"
run --script "$HERE/../research/battery/bat-06/law_probe.gd" -- --out="$BAT06_PROBE" > /dev/null
python3 "$HERE/../research/battery/bat-06/compare_law.py" "$BAT06_PROBE" > /dev/null || { rm -f "$BAT06_PROBE"; echo "BAT-06 runtime law disagrees with the reference"; exit 1; }
rm -f "$BAT06_PROBE"
}; end_section

section "NITRO-02: distinct 2T/4T profiles and finite-fuel installations stay current"; section_body() {
python3 "$HERE/../research/glow-engines/build_profiles.py" --check
python3 "$HERE/../research/glow-engines/build_installations.py" --check
python3 "$HERE/../research/glow-engines/installation_schema.py" --check
python3 "$HERE/../research/glow-engines/test_profiles.py"
python3 "$HERE/../research/glow-engines/test_calibration_report.py"
python3 "$HERE/../research/glow-engines/test_cycle_oracle.py"
python3 "$HERE/../research/glow-engines/test_installation_schema.py"
python3 "$HERE/../research/glow-engines/test_carburetor.py"
python3 "$HERE/../research/glow-engines/test_installation_line_endings.py"
python3 "$HERE/../research/glow-engines/test_build_installations.py"
python3 "$HERE/../research/glow-engines/test_refinement_report.py"
python3 "$HERE/../research/glow-engines/test_pilot_review.py"
python3 "$HERE/../research/fuel-systems/test_fuel_registry.py"
python3 "$HERE/../research/fuel-systems/test_mass_balance_report.py"
python3 "$HERE/../research/fuel-systems/mass_balance_report.py" --check "$HERE/../research/fuel-systems/mass_balance_current.json" --fail-on-drift
python3 "$HERE/../research/glow-engines/reference/test_reference.py"
}; end_section

section "P51-16: separated hardware inventory and physical inertia stay consistent"; section_body() {
python3 "$HERE/../research/p51/p51-15/test_inventory.py"
}; end_section

section "D11g: Stik rate derivatives and provenance match the current local law"; section_body() {
run --script "$HERE/../research/aero/d11g/derive_rate_derivatives.gd" -- --check
}; end_section

section "AV-15: independent geometry, inventory and fixed-build sensitivity checks"; section_body() {
python3 "$HERE/../research/avanti-s/av14/test_geometry_inventory.py"
python3 "$HERE/../research/avanti-s/av14/test_sensitivity.py"
python3 "$HERE/../research/avanti-s/av17-r2/test_build_polar.py"
}; end_section

section "L6b offline tree placement matches committed positions"; section_body() {
python3 "$HERE/../tools/trees/place.py" --field "$HERE/data/fields/default.json" --check
python3 "$HERE/../tools/trees/test_place.py"
}; end_section

section "AFC-02-R3: companion re-bind tool and its qualification record stay consistent"; section_body() {
python3 "$HERE/../tools/companions/test_rebind.py"
run --check-only --script "$HERE/../tools/companions/solver_identity.gd"
}; end_section

section "L7-R1 woodland-edge recipe and full-envelope exclusions stay current"; section_body() {
python3 "$HERE/../tools/trees/place_woodland_edges.py" --check
python3 "$HERE/../tools/trees/test_place_woodland_edges.py"
}; end_section

section "No tracked file above 50 MiB without a recorded reason, none above GitHub's 100 MiB limit"; section_body() {
python3 "$HERE/../tools/repo/check_large_files.py"
}; end_section

section "LU-34-R1 scene budget report counts every instance of instanced LOD meshes"; section_body() {
python3 "$HERE/../tools/scenery/test_attribution_report.py"
}; end_section

section "SC-HUM-07 field-people outfits, shipped variants and manifests agree; scenery layout matches its generator"; section_body() {
python3 "$HERE/../tools/scenery/population/test_outfits.py"
python3 "$HERE/../tools/scenery/place.py" --check
}; end_section

section "SC-26 club property layout matches its generator and passes its clearance rules"; section_body() {
python3 "$HERE/../tools/scenery/property/test_place.py"
}; end_section

section "L11a offline grass placement matches committed offsets"; section_body() {
python3 "$HERE/../tools/grass/place.py" --check
python3 "$HERE/../tools/grass/test_place.py"
}; end_section

section "L9e packed turf data matches its deterministic generator"; section_body() {
python3 "$HERE/../tools/ground/turf_generate.py" --check
if [[ "$(uname -s)" == Linux ]] && command -v "${CXX:-c++}" >/dev/null; then
  grass_cooker="$(mktemp)"
  trap 'rm -f "$grass_cooker"' EXIT
  "${CXX:-c++}" -std=c++17 -O2 -ffp-contract=off "$HERE/../tools/ground/cook_grass_sampling.cpp" -o "$grass_cooker"
  "$grass_cooker" | diff -u "$HERE/render/grass_sampling_tables.gdshaderinc" -
fi
}; end_section

section "L7 offline hill profile matches committed heights"; section_body() {
python3 "$HERE/../tools/terrain/gen_terrain.py" --check
# Byte-check the cooked mesh with its canonical Linux x86_64 editor.
if [[ "$(uname -s)/$(uname -m)" == Linux/x86_64 ]]; then
  run --script "$HERE/../tools/terrain/cook_horizon_lods.gd" -- --check
fi
}; end_section

section "FW-21/FW-24 sky table and star list match their generators"; section_body() {
python3 "$HERE/../tools/world/sky_table.py" --check
python3 "$HERE/../tools/world/twilight_check.py"
python3 "$HERE/../tools/world/stars.py" --check
}; end_section

section "E0b2: Stik hub and neutral tail geometry stay current"; section_body() {
python3 "$HERE/../research/propwash/e0b2/derive_geometry.py" --check
python3 "$HERE/../research/propwash/e0b2/test_geometry.py"
}; end_section

section "E0b3b: neutral Stik wash profiles stay current"; section_body() {
python3 "$HERE/../research/propwash/e0b3b/derive_profile.py" --check
python3 "$HERE/../research/propwash/e0b3b/test_profile.py"
}; end_section

section "RCV-04a: independent suspension reference and headless bench exports"; section_body() {
python3 "$HERE/../research/rc-monster-truck/generate_suspension_reference.py" --check
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_rcv_suspension_cli.py"
}; end_section

section "RCV-04b: coupled support reference and headless experiments"; section_body() {
python3 "$HERE/../research/rc-monster-truck/generate_support_reference.py" --check
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_rcv_support_cli.py"
}; end_section

section "RCV-14a: supplied MT8 visual intake and isolated inspector"; section_body() {
python3 "$HERE/../research/rc-monster-truck/build_visual.py" --check
python3 "$HERE/../research/rc-monster-truck/build_vehicle_data.py" --check
python3 "$HERE/../research/rc-monster-truck/test_vehicle_data_generator.py"
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/../research/rc-monster-truck/test_experiments.py"
python3 "$HERE/../research/rc-monster-truck/asset_intake.py" --check
python3 "$HERE/../research/rc-monster-truck/test_asset_intake.py"
run_with_timeout 180 --script "$HERE/../research/rc-monster-truck/visual/test_mt8_visual.gd"
run --script "$HERE/../research/rc-monster-truck/visual/test_preview.gd" -- --lang=en
run --script "$HERE/../research/rc-monster-truck/visual/test_preview.gd" -- --lang=es
}; end_section

section "RCV-35: source-derived MONSTER CAR 2 data stays current"; section_body() {
python3 "$HERE/../research/rc-monster-truck/monster-car-2/build_vehicle_data.py" --check
python3 "$HERE/../research/rc-monster-truck/monster-car-2/test_build_vehicle_data.py"
python3 "$HERE/../research/rc-monster-truck/monster-car-2/visual_verify.py"
}; end_section

section "float64 guard: no 32-bit math types in simulation code"; section_body() {
# Godot's Vector3/Basis/Quaternion/Transform3D are 32-bit; simulation state must stay in 64-bit floats.
# Comment lines are ignored. Rendering code (render/) may use them at the boundary.
SIM_DIRS=()
for d in sim physics; do [ -d "$HERE/$d" ] && SIM_DIRS+=("$HERE/$d"); done
if [ ${#SIM_DIRS[@]} -gt 0 ] && grep -rnE '^\s*[^#[:space:]].*\b(Vector2|Vector3|Vector4|Basis|Quaternion|Transform3D)\b' "${SIM_DIRS[@]}"; then
  echo "32-bit math type found in simulation code (see lines above)"; exit 1
fi
}; end_section

section "H6: transcendental calls stay behind math3d"; section_body() {
python3 "$HERE/tests/check_transcendentals.py"
python3 "$HERE/tests/check_transcendentals.py" --self-test
}; end_section

section "shaders never read TIME (LANDSCAPE-PLAN L0d: animation runs on sim_clock, so captures repeat)"; section_body() {
# Shader files, plus any script that embeds shader code. Comment lines (// or #) are ignored.
SHADER_FILES=$(cd "$HERE" && { find . \( -name '*.gdshader' -o -name '*.gdshaderinc' \) -not -path './.godot/*'; grep -rl --include='*.gd' 'shader_type' . 2>/dev/null | grep -v '^./.godot/' || true; } | sort -u)
for f in $SHADER_FILES; do
  if grep -nE '^\s*[^/#[:space:]].*\bTIME\b' "$HERE/$f"; then echo "TIME used in $f (use the sim_clock global uniform)"; exit 1; fi
done
}; end_section

fi # offline generators and references

if [[ "$TEST_PART" == all || "$TEST_PART" == integration || "$TEST_PART" == integration-parse ]]; then
section "parse check: $PARSE_COVERAGE"; section_body() {
collect_parse_roster > "$ROSTER"
: > "$ROSTER_DONE"
PARSE_RECEIPT="$CHECK_OUT/roster-parse-$RUN_SUFFIX.json"
python3 "$ROSTER_HELPER" begin "$HERE" parse "$ROSTER" "$ROSTER_STATE" "$PARSE_RECEIPT" 0 1 "$PARSE_COVERAGE"
while IFS= read -r -d '' f; do
  run --check-only --script "res://${f#./}" > /dev/null || { echo "parse error in $f"; exit 1; }
  printf '%s\0' "$f" >> "$ROSTER_DONE"
done < "$ROSTER"
collect_parse_roster > "$ROSTER_CURRENT"
python3 "$ROSTER_HELPER" finish "$HERE" "$ROSTER_CURRENT" "$ROSTER_DONE" "$ROSTER_STATE" "$PARSE_RECEIPT" "$PARSE_COVERAGE"
}; end_section
fi

expected_failure() {
  local label="$1" expected_exit="$2" expected_error="$3"
  shift 3
  local run_dir actual_exit
  if (
    export OPENRC_CHECK_OUT="$EXPECTED_CHECK_OUT"
    export OPENRC_CHECK_LABEL="$label"
    export OPENRC_CHECK_REQUIRED_TEXT="$expected_error"
    run "$@"
  ) > "$LOG" 2>&1; then
    actual_exit=0
  else
    actual_exit=$?
  fi
  if [[ "$actual_exit" -ne "$expected_exit" ]]; then
    echo "$label exited $actual_exit; expected $expected_exit" >&2
    cat "$LOG"
    exit 1
  fi
  if ! run_dir="$(python3 - "$LOG" "$EXPECTED_CHECK_OUT" <<'PY'
from pathlib import Path
import sys

log = Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace")
collection = Path(sys.argv[2]).resolve()
report_path = ""
for line in log.splitlines():
    if line.startswith("Godot check failed: ") and "report: " in line:
        report_path = line.split("report: ", 1)[1]
if not report_path:
    raise SystemExit("checked runner did not report its failure evidence path")
report = Path(report_path).resolve()
if report.name != "report.json" or report.parent.parent != collection:
    raise SystemExit("checked runner wrote outside the expected-failure collection")
print(report.parent)
PY
  )"; then
    echo "$label did not produce an expected-failure report path" >&2
    cat "$LOG"
    exit 1
  fi
  python3 "$HERE/tests/check_expected_cli_failure.py" "$run_dir" "$EXPECTED_CHECK_OUT" "$expected_exit" "$expected_error"
  printf 'expected\t%s\t-\t-\t%s\n' "$label" "$expected_exit" >> "$CASE_LOG"
}
if [[ "$TEST_PART" == all || "$TEST_PART" == units ]]; then
collect_unit_roster > "$ROSTER"
mapfile -d '' -t unit_tests < "$ROSTER"
(( ${#unit_tests[@]} > UNIT_SHARD )) || { echo "empty unit partition" >&2; exit 2; }
: > "$ROSTER_DONE"
UNIT_RECEIPT="$CHECK_OUT/roster-units-$UNIT_SHARD-of-$UNIT_SHARDS-$RUN_SUFFIX.json"
python3 "$ROSTER_HELPER" begin "$HERE" units "$ROSTER" "$ROSTER_STATE" "$UNIT_RECEIPT" "$UNIT_SHARD" "$UNIT_SHARDS" units
unit_failures=0
first_failure=0
unit_index=0
selected_units=0
for t in "${unit_tests[@]}"; do
  t="$HERE/$t"
  shard_for_test=$((unit_index % UNIT_SHARDS))
  unit_index=$((unit_index + 1))
  [[ "$shard_for_test" == "$UNIT_SHARD" ]] || continue
  selected_units=$((selected_units + 1))
  echo "== $(basename "$t")"
  test_timeout=60
  # Four 46-second simulated landings at 240/480 Hz: measured 75–82 s wall time on Linux (PT1-rc8).
  if [ "$(basename "$t")" = "test_landing_maneuver.gd" ]; then test_timeout=300; fi # 145 s on hosted Linux for v0.8.1.
  # Seven catalog aircraft rebuild and crash twice: measured 82.90 s in PT1-rc9.
  if [ "$(basename "$t")" = "test_crash_integration.gd" ]; then test_timeout=180; fi
  # Wreck lifecycle checks include timed scene updates: measured 65.46 s in PT1-rc9.
  # MGS-16 added five Mega Stick airframes (21 catalog entries): 196 s on the shared VM under four fleet shards.
  if [ "$(basename "$t")" = "test_crash_wreck.gd" ]; then test_timeout=360; fi
  # Multiple complete scenery/aircraft rebuilds; not a physics-tick performance gate.
  case "$(basename "$t")" in
    test_vr_hangar.gd) test_timeout=240 ;; # Six Home launches and a 1,200-tick takeoff took 75 s on Linux.
    test_longitudinal_wind_landing.gd) test_timeout=360 ;; # Three matched command tapes and three same-surface rollouts at 240 Hz.
    test_crosswind_landing.gd) test_timeout=480 ;; # Four full 240 Hz finals, fixed-command controls and spatial rollouts.
    test_exit_transaction.gd) test_timeout=180 ;; # Six app journeys; 42-53 s on hosted runners, and a 29 % slower one passed 60 s.
    # 48-49 s on hosted runners at 18002b990, too close to the 60 s default for a slower one.
    test_instrument_focus_help.gd|test_ground_stiction.gd|test_ui_change_aircraft.gd|test_ui_help.gd|test_telemetry_app.gd) test_timeout=180 ;;
    test_crash_pose.gd) test_timeout=180 ;; # A full scene per aircraft. A hosted run reached all 622 checks at the 60 s cutoff.
    test_spatial_weather_session.gd) test_timeout=180 ;; # The spatial session exceeded the hosted 60 s default.
    test_runway_approach.gd) test_timeout=180 ;; # Reciprocal practice starts, reset and direct Main; 53 s on the shared Linux host.
    test_banked_thermal_glide.gd) test_timeout=600 ;; # Matched, stopped-prop turning glides through the drifting cell.
    test_traveling_band_flight.gd) test_timeout=180 ;; # Three timestep refinements, active-band rollback and a 240 Hz final.
    test_thermal_glide_card.gd) test_timeout=180 ;; # Paired 1,920-tick spatial glides.
    test_half_power_start.gd) test_timeout=600 ;; # D6e-R3: eight airplanes, each solved and flown three times at 240 Hz; measured 219 s on the shared VM, 300 s under load
    test_glow_session.gd) test_timeout=180 ;; # Four coupled installations with replay and takeoff; measured 67 s on Linux.
    test_native_liquid_terminal.gd) test_timeout=180 ;; # Five installations and paired contact flights took 71 s on Primis.
    test_companions_lifecycle.gd) test_timeout=180 ;; # 50 headless + 10 visual/audio rebuild cycles; measured 67.719 s natively on 4.8 beta1.
    test_glow_dive_support.gd) test_timeout=120 ;; # NITRO-61FX-R1: two 12 s full-throttle dives at 240 Hz; measured 32 s on the shared VM.
    test_extra_handling.gd|test_extra_runway.gd) test_timeout=120 ;; # EX-14c tail slipstream: measured 66 s / 46 s on the quiet shared VM (53 / 41 s before), 77 / 51 s under load.
    test_race_session.gd|test_race_session_replay.gd) test_timeout=240 ;; # DR-25/26: a complete three-lap race at 240 Hz (and its exact replay); measured 34 s / 40 s on the Windows dev PC.
    test_mr_activity.gd|test_mr_sample_rate.gd|test_mr_flight_log.gd) test_timeout=180 ;; # DR-17/21/36a: activity journey, 240/960/1920 Hz closed loops, record and replay; measured 25 s / 28 s / 16 s on the Windows dev PC.
    test_pilot_trim.gd) test_timeout=300 ;; # Fleet controls plus frozen/live inventory comparisons; measured 117 s natively.
    test_fpv_airplane_routes.gd) test_timeout=180 ;; # CAM-FPV-02b: 12 complete flight scenes took 54 s on the shared Linux runner.
    test_mega_stick_variants_ground.gd) test_timeout=300 ;; # MGS-16: six airframes, a takeoff roll and a roll-out each at 240 Hz; 202 s on the shared VM under four fleet shards.
    test_accident_integration.gd) test_timeout=180 ;; # Multiple complete aircraft/effects rebuilds; native 77-check gate, WSL mounted source exceeds 60 s.
    test_damage_flight_events.gd) test_timeout=120 ;; # Measured 63.8 s on the shared Windows host; retain every assertion.
    test_scenery_trace.gd) test_timeout=180 ;; # Six full child launches: 68.9 s on Windows and exceeded 60 s on hosted Linux; assertions remain unchanged.
    test_p51_envelope.gd) test_timeout=180 ;; # Segmented slipstream full-flight checks measured 61 s on the native editor.
    test_rcv_crawler_drive.gd|test_rcv_sendero.gd) test_timeout=300 ;; # Hosted units use the GDScript car: 138 s and 64 s on the Linux VM (9 s native crawler).
    test_rcv_neve_drive.gd|test_rcv_track_controls.gd) test_timeout=300 ;; # Hosted units use the GDScript car: 78 s and 91 s on the shared Linux host, over 60 s on hosted Linux at 0d7b5591.
    test_rcv_powertrain.gd) test_timeout=180 ;; # Nine complete powertrain checks; measured 64 s at 240/480 Hz.
    test_rcv_vehicle_water.gd|test_rcv_air_drag.gd) test_timeout=300 ;; # GDScript cars: two lake drives took 200 s and the top speeds 153 s on a busy Linux host.
    test_belly_landing.gd|test_heron_bill.gd|test_rcv_impact_scale.gd) test_timeout=180 ;; # Whole touchdowns and complete Heron activities: 38 to 63 s on a busy Linux host.
    test_rcv_passivity.gd) test_timeout=300 ;; # RK-stage drive/reversal and 240/480 Hz checks took 52 s on a shared Windows host.
    test_session_reach_bounds.gd) test_timeout=180 ;; # NK-6e fleet reach sweeps (propeller, probe, takeoff pairs): 58.3 s on hosted Linux at 8d4169f8, over 60 s at c84c2f8b.
    # Full scene transitions and subprocess startup can exceed 60 s; benchmark tools own timing gates.
    test_android_preview.gd|test_flight_loading.gd|test_flight_loading_cancel_wait.gd|test_ui_pause.gd|test_ui_screen_stack.gd|test_ui_time_of_day.gd|test_landing_variations.gd) test_timeout=180 ;;
    test_input_report_cli.gd) test_timeout=300 ;; # F1: thirteen app starts, 172 s on hosted Linux for v0.8.1 and over 180 s at e52f4731.
    test_workshop_name_integrity.gd|test_rcv_scenery_collision.gd) test_timeout=120 ;; # 52 s and 47 s on hosted Linux for v0.8.1.
    test_latency_patch_cli.gd) test_timeout=420 ;; # F6a: thirteen app starts, 138 s on a usual hosted runner and 234 s at e52f4731.
    test_ui_home_preview_cache.gd) test_timeout=180 ;; # F4U-20-R2: all 13 imported paints, fresh/cached light parity and eviction; 46 s natively.
    test_home_launch_conditions.gd) test_timeout=180 ;; # 1,329 two-locale layout and input checks: 74 s on the shared Linux VM, over 60 s on hosted Linux at 7fdc037f.
    test_ui_home_layout.gd|test_ui_update_notice.gd) test_timeout=180 ;; # Nine-locale layout matrices and real input routes exceed 60 s on Linux.
    test_workshop_lighting_drafts.gd|test_workshop_recovery_ui.gd) test_timeout=180 ;; # Multiple complete Workshop drafts and recoveries reached the 60 s hosted limit.
    test_ui_modal_responsive.gd) test_timeout=600 ;; # Nine-locale modal matrix: 3,534 cases (incl. the telemetry notice), measured 309 s under shared-host load.
    test_toy_load_store.gd|test_toy_parachute_home.gd|test_home_smoke.gd|test_toy_parachute_workshop.gd) test_timeout=180 ;; # TPD-14: nine-locale card layouts and four Workshop editors.
    test_toy_drop.gd|test_toy_flight.gd|test_toy_realism.gd) test_timeout=300 ;; # TPD: whole flights over four fields, restarts and exact replays; --part= runs one part alone.
    test_toy_parachute_trial.gd) test_timeout=300 ;; # TPD-14: four complete flights from Home and the Workshop.
    test_heli_session.gd|test_heli_ground_session.gd|test_heli_ground_heading.gd) test_timeout=300 ;; # Actual hover/landing, signed ground-heading tapes, liftoff and checkpoint replay.
    test_failure_session.gd|test_failure_shutdown.gd) test_timeout=180 ;; # EM: real 20-second onsets at 240 Hz, fleet parity and replay
    test_failure_routes.gd) test_timeout=180 ;; # EM: two complete flights and Home/Pause transitions
    test_creator_flow.gd) test_timeout=180 ;; # AC-11: three complete Creator trial flights through root and Main plus the wizard journey; 24 s natively on Windows.
    test_creator_store.gd) test_timeout=180 ;; # AC-13: every transaction fault stage plus two real peer processes on one lock; 18 s natively on Windows.
    test_creator_persistence_ui.gd) test_timeout=180 ;; # AC-13..17: save, publish, reopen, backup and leave-guard journeys through the wizard; 13 s natively on Windows.
    test_landing_practice.gd) test_timeout=360 ;; # Two complete approach episodes through Home, the classifier and the save transaction.
    test_trim_throttle.gd) test_timeout=300 ;; # D6e-R4: fleet-wide cruise-trim runway starts (three glow solves) and four 40 s hands-off flights; measured 78 s on the shared VM
    # v0.1.4 CI max 53.452 s; v0.1.5 prop-strike measured 55.943 s on WSL and hit CI's 60 s cap.
    # Raise supervision only; bounded test loops and all assertion gates remain unchanged.
    test_workshop_starts.gd|test_p51_ground.gd|test_prop_strike.gd|test_p51_handling.gd|test_rcv_handling.gd) test_timeout=120 ;;
    test_rcv_vehicle_dynamics.gd|test_rcv_session.gd|test_rcv_airfield_course.gd|test_rcv_airfield_track.gd|test_rcv_obstacle_contacts.gd|test_rcv_activity.gd|test_rcv_presentation.gd|test_rcv_menu.gd|test_rcv_nitro_activity.gd|test_rcv_nitro_session.gd|test_rcv_recovery_replay.gd|test_nitro_dynamics.gd) test_timeout=300 ;;
    test_aircraft_catalog.gd|test_aircraft_light_control.gd|test_ui_aircraft.gd|test_ui_runway.gd|test_landscapes.gd|test_runway_cli.gd|test_runway_fleet.gd|test_workshop_integration.gd|test_workshop_ui.gd|test_ui_natural_random.gd) test_timeout=600 ;;
  esac
  test_args=()
  # Include independent references in the one required unit execution, rather
  # than repeating all of its ordinary assertions in the integration phase.
  case "$(basename "$t")" in
    test_heli_inflow.gd) test_args=(-- --oracle="$HERE/../research/helicopter/reference/oracle.json") ;;
    test_heli_dynamic_inflow.gd) test_args=(-- --oracle="$HERE/../research/helicopter/reference/dynamic_oracle.json") ;;
    test_heli_main_rotor.gd) test_args=(-- --oracle="$HERE/../research/helicopter/reference/main_rotor_oracle.json") ;;
    test_heli_tail_rotor.gd) test_args=(-- --oracle="$HERE/../research/helicopter/reference/tail_rotor_oracle.json") ;;
    test_heli_airframe.gd) test_args=(-- --oracle="$HERE/../research/helicopter/reference/airframe_oracle.json") ;;
  esac
  # Only these two named physical gates are pending for explicitly experimental aircraft behavior.
  # Stable software releases may include these disclosed experimental limits (release policy, 2026-10-16).
  # Direct script invocation without its matching flag remains strict; all other checks stay mandatory.
  case "$(basename "$t")" in
    test_rudder_authority.gd) test_args=(-- --allow-known-stik-rudder-sideslip) ;;
    test_yaw_damping.gd) test_args=(-- --allow-known-r02-yaw-alpha11) ;;
  esac
  unit_status=0
  unit_start="${EPOCHREALTIME:-$SECONDS}"
  if [ "$(basename "$t")" = "test_fixed_gear_brake_input.gd" ]; then
    python3 "$HERE/../tools/godot/fixed_brake_legacy.py" --godot "$GODOT" --out-dir "$CHECK_OUT" 2>&1 | tee "$LOG" || unit_status=$?
  else
    run_with_timeout "$test_timeout" --script "res://tests/$(basename "$t")" "${test_args[@]}" 2>&1 | tee "$LOG" || unit_status=$?
  fi
  printf 'unit\t%s\t%s\t%s\t%s\n' "${t#"$HERE"/}" "$unit_start" "${EPOCHREALTIME:-$SECONDS}" "$unit_status" >> "$CASE_LOG"
  if (( unit_status != 0 )); then
    echo "FAILED: ${t#"$HERE"/} (exit $unit_status)" >&2
    if (( unit_failures == 0 )); then first_failure=$unit_status; fi
    unit_failures=$((unit_failures + 1))
    if (( unit_failures >= UNIT_FAILURE_LIMIT )); then break; fi
    continue
  fi
  printf '%s\0' "${t#"$HERE"/}" >> "$ROSTER_DONE"
  # run_with_timeout checks every invocation for engine/script/shader errors,
  # including errors printed with a successful process exit.
done

if (( unit_failures )); then
  echo "Incomplete unit partition $UNIT_SHARD/$UNIT_SHARDS after $unit_failures failure(s), no receipt" >&2
  exit "$first_failure"
fi
echo "== unit partition $UNIT_SHARD/$UNIT_SHARDS: $selected_units of $unit_index scripts"
(( selected_units > 0 )) || { echo "empty unit partition" >&2; exit 2; }
collect_unit_roster > "$ROSTER_CURRENT"
python3 "$ROSTER_HELPER" finish "$HERE" "$ROSTER_CURRENT" "$ROSTER_DONE" "$ROSTER_STATE" "$UNIT_RECEIPT" units
fi
if [[ "$TEST_PART" != all && "$TEST_PART" != integration && "$TEST_PART" != integration-runtime ]]; then exit 0; fi

if [[ "$(uname -s)" == Linux ]]; then
section "ONE-1c: ORFL writes at a Linux file size limit"; section_body() {
python3 "$HERE/../tools/flight_log/check_packet_writes.py" --godot "$GODOT" --out "$CHECK_OUT"
}; end_section
fi

section "GOD-13: complete Automatic profile survives persistence and Home loading"; section_body() {
PROFILE_DIR="$(mktemp -d "$CHECK_OUT/godtest-profile.XXXXXX")"
trap 'rm -rf -- "$PROFILE_DIR"' EXIT
OPENRC_GODTEST_TEST_PROFILE="$PROFILE_DIR" \
  run_with_timeout 180 --script "$HERE/../research/performance/godtest/test_graphics_profile.gd"
}; end_section

section "GOD-14a: driver outcome semantics, menu guards, startup refusals, pilot seam, lap geometry and frame stream"; section_body() {
GODTEST_DIR="$HERE/../research/performance/godtest"
SCRATCH="$(mktemp -d "$CHECK_OUT/godtest-fixtures.XXXXXX")"
trap 'rm -rf -- "$SCRATCH"' EXIT
run_with_timeout 120 --script "$GODTEST_DIR/test_outcome_semantics.gd"
mkdir -p "$SCRATCH/menu-profile"
OPENRC_GODTEST_TEST_PROFILE="$SCRATCH/menu-profile" XDG_DATA_HOME="$SCRATCH/menu-profile" APPDATA="$SCRATCH/menu-profile" \
  run_with_timeout 120 --script "$GODTEST_DIR/test_menu_safety.gd"
mkdir -p "$SCRATCH/startup-profile"
OPENRC_GODTEST_TEST_PROFILE="$SCRATCH/startup-profile" XDG_DATA_HOME="$SCRATCH/startup-profile" APPDATA="$SCRATCH/startup-profile" \
  run_with_timeout 120 --script "$GODTEST_DIR/test_startup_guard.gd"
# Three car drives, two ramp jumps and a blimp turn on the GDScript models: 160-173 s hosted, and a slow runner passed 180 s.
run_with_timeout 420 --script "$GODTEST_DIR/test_pilot.gd"
run_with_timeout 120 --script "$GODTEST_DIR/test_runway_circuit.gd"
run_with_timeout 120 --script "$GODTEST_DIR/test_frames.gd" -- --test-output="$SCRATCH/frames-out"
run_with_timeout 120 --script "$GODTEST_DIR/test_club_capture.gd" -- --test-output="$SCRATCH/capture-out"
}; end_section

section "H7: exact one-ulp math sensitivity and golden branch signatures"; section_body() {
python3 "$HERE/tests/test_check_math_sensitivity_imports.py"
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/check_math_sensitivity.py"
}; end_section

section "L5: invalid field files fail before Home or flight can start"; section_body() {
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_field_failures.py" FieldFailureRoutes.test_headless_invalid_fields_fail_both_routes
}; end_section

section "aircraft model contract (aircraft/verify_model.gd, owned by the model team)"; section_body() {
run --script res://aircraft/verify_model.gd 2>&1 | tee "$LOG" | tail -1
if grep -qE "^(SCRIPT )?ERROR:|FAIL" "$LOG"; then echo "aircraft model contract failed (see above)"; exit 1; fi
}; end_section

section "Extra 300S .60 model contract (aircraft/verify_extra.gd: geometry, finish, articulation clearances)"; section_body() {
run --script res://aircraft/verify_extra.gd 2>&1 | tee "$LOG" | tail -2
if grep -qE "^(SCRIPT )?ERROR:|FAIL" "$LOG"; then echo "Extra preview contract failed (see above)"; exit 1; fi
}; end_section

section "P-51D finish parameters are not stale (assets/aircraft/p51d-mustang-120/compile_appearance.py --check, V08)"; section_body() {
python3 "$HERE/../assets/aircraft/p51d-mustang-120/compile_appearance.py" --check || exit 1
}; end_section
section "P-51D ground-effect table is not stale (p51-20/ground_effect_vlm.py --check)"; section_body() {
python3 "$HERE/../research/p51/p51-20/ground_effect_vlm.py" --check || exit 1
}; end_section

section "P-51D Mustang 1/4 model contract (aircraft/verify_p51.gd, P51-02: geometry, articulation, determinism)"; section_body() {
run --script res://aircraft/verify_p51.gd 2>&1 | tee "$LOG" | tail -1
if grep -qE "^(SCRIPT )?ERROR:|FAIL" "$LOG"; then echo "P-51 model contract failed (see above)"; exit 1; fi
}; end_section

section "P-51D hinge clearances (aircraft/verify_p51_clearance.gd, P51-04/V01/V14: rudder, elevators and flaps at the flown throws and 45 deg; ~75 s native)"; section_body() {
# 116 s on a usual hosted runner and 166 s on a slow one.
run_with_timeout 360 --script res://aircraft/verify_p51_clearance.gd 2>&1 | tee "$LOG" | tail -1
if grep -qE "^(SCRIPT )?ERROR:|FAIL" "$LOG"; then echo "P-51 clearance contract failed (see above)"; exit 1; fi
}; end_section

section "Vantage Jet Blender source and visual contract (AV-31: imported geometry, controls, sections, no propeller)"; section_body() {
python3 "$HERE/../assets/aircraft/avanti-s-a200/compile_blender.py" --check || exit 1
run --script res://aircraft/verify_avanti.gd 2>&1 | tee "$LOG" | tail -1
if grep -qE "^(SCRIPT )?ERROR:|FAIL" "$LOG"; then echo "Vantage Jet visual contract failed (see above)"; exit 1; fi
}; end_section

section "Turbo Lumber Evolution asset identity and generated geometry (TT-01/02/03: manifest, mesh measurements, geometry, constants)"; section_body() {
run --script "$HERE/../research/timber/tt02/measure_mesh.gd" -- --out="$HERE/../assets/aircraft/turbo-lumber-evolution/mesh-measurements.json" --check 2>&1 | tee "$LOG" | tail -1
if grep -qE "^(SCRIPT )?ERROR:|differ" "$LOG"; then echo "Lumber mesh measurements are stale or the importer changed (see above)"; exit 1; fi
python3 "$HERE/../research/timber/tt03/check_asset.py" --check || exit 1
python3 "$HERE/../research/timber/tt07/sensitivity.py" --check
python3 "$HERE/../research/timber/tt07/test_derive.py"
}; end_section

section "Turbo Lumber Evolution model contract (aircraft/verify_timber.gd, TT-03/TT-05: imported scene, pivots, signs, propeller, gear)"; section_body() {
run --script res://aircraft/verify_timber.gd 2>&1 | tee "$LOG" | tail -1
if grep -qE "^(SCRIPT )?ERROR:|FAIL" "$LOG"; then echo "Lumber model contract failed (see above)"; exit 1; fi
}; end_section

section "F4U Corsair identity, generated data and model contract (F4U-03/05/07/11/12: manifest, rig, physics, costing, imported scene)"; section_body() {
python3 "$HERE/../research/f4u-corsair/F4U-03/manifest.py" --check || exit 1
python3 "$HERE/../research/f4u-corsair/F4U-05/compile_model.py" --check || exit 1
python3 "$HERE/../research/f4u-corsair/F4U-07/ground_effect_vlm.py" --check || exit 1
python3 "$HERE/../research/f4u-corsair/F4U-07/fit_propeller.py" --check || exit 1
python3 "$HERE/../research/f4u-corsair/F4U-11/extract_crash_geometry.py" --check || exit 1
python3 "$HERE/../research/f4u-corsair/F4U-07/derive_physics.py" --check || exit 1
python3 "$HERE/../research/f4u-corsair/F4U-11/costing_entry.py" --check || exit 1
run --script res://aircraft/verify_f4u.gd 2>&1 | tee "$LOG" | tail -1
if grep -qE "^(SCRIPT )?ERROR:|FAIL" "$LOG"; then echo "F4U Corsair model contract failed (see above)"; exit 1; fi
}; end_section

section "MoonRunner X99 identity, generated data and model contract (X8-00/02/06: manifest, assets, model, physics, imported scene)"; section_body() {
run --script res://aircraft/verify_moonrunner_x99.gd 2>&1 | tee "$LOG" | tail -1
if grep -qE "^(SCRIPT )?ERROR:|FAIL" "$LOG"; then echo "X8 model contract failed (see above)"; exit 1; fi
}; end_section

section "C7-R1: trace completion, finite samples and failure exits"; section_body() {
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_trace_acceptance.py"
}; end_section

section "GP-12: fixed-gear brake trace roles and version boundaries"; section_body() {
python3 "$HERE/tests/test_fixed_brake_trace_contract.py"
}; end_section

section "D8b-R2: synthetic polar fixtures, FASER-analog and post-stall-v2 candidates (D8b-R2d) and explicit experimental flight route"; section_body() {
run --script "$HERE/../research/flight-robustness/d8b-r2/make_candidates.gd" -- --check
run --script "$HERE/../research/flight-robustness/d8b-r2/analog/make_analog.gd" -- --check
run --script "$HERE/../research/flight-robustness/d8b-r2/analog/make_v2.gd" -- --check
}; end_section
section "EX-14h: the Extra's post-stall wing polar fit is not stale (research/extra-300/ex14/fit_wing_polar.gd --check)"; section_body() {
run --script "$HERE/../research/extra-300/ex14/fit_wing_polar.gd" -- --check
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_pullup_cli.py"
}; end_section

section "M5-W01d: weather CLI, explicit v4 clocks/velocity fields and reader negative controls"; section_body() {
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_weather_cli.py"
}; end_section

section "M5-W04a: seeded turbulence trace oracle and complete-state FPS independence"; section_body() {
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_turbulence_cli.py"
}; end_section

section "M5-ATM: independent atmosphere, EAS and environment replay checks"; section_body() {
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_atmosphere_cli.py"
}; end_section

section "M5-ATM-4 / VAL-AUD-R09: complete v11 standard-column CLI traces and endpoint/k1 ISA reader"; section_body() {
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_atmosphere_column_cli.py"
}; end_section

section "TOD-09a: independent Gregorian clock fixtures stay current"; section_body() {
python3 "$HERE/../research/time-of-day/tod-09a/calendar_oracles.py" --check
}; end_section

section "TOD-05/07: selected time, visual context and unchanged flight physics"; section_body() {
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_time_of_day_cli.py"
}; end_section

section "G2a/G2b: coupled shaft launch, model identity and complete-state FPS independence"; section_body() {
OPENRC_TEST_GODOT="$GODOT" python3 "$HERE/tests/test_shaft_cli.py"
}; end_section

section "app: headless --trace starts in trimmed level flight (all five catalog aircraft)"; section_body() {
TRACE="$(mktemp --suffix=.csv)"
run -- --trace="$TRACE" --t=3 > /dev/null 2>&1
python3 "$HERE/tests/check_trimmed_flight.py" "$TRACE" --duration=3; rm -f "$TRACE"
TRACE="$(mktemp --suffix=.csv)"
run -- --aircraft=gp-extra-300s-60 --trace="$TRACE" --t=3 > /dev/null 2>&1
grep -q "gp-extra-300s-60" "$TRACE" || { echo "the Extra trace does not name the Extra"; exit 1; }
python3 "$HERE/tests/check_trimmed_flight.py" "$TRACE" --duration=3; rm -f "$TRACE"
TRACE="$(mktemp --suffix=.csv)"
run -- --aircraft=p51d-mustang-120 --trace="$TRACE" --t=3 > /dev/null 2>&1
grep -q "p51d-mustang-120" "$TRACE" || { echo "the P-51 trace does not name the P-51"; exit 1; }
python3 "$HERE/tests/check_trimmed_flight.py" "$TRACE" --duration=3; rm -f "$TRACE"
TRACE="$(mktemp --suffix=.csv)"
run -- --aircraft=sebart-avanti-s-a200-p100rx --trace="$TRACE" --t=3 > /dev/null 2>&1
grep -q "sebart-avanti-s-a200-p100rx" "$TRACE" || { echo "the Vantage Jet trace does not name the Vantage Jet"; exit 1; }
python3 "$HERE/tests/check_trimmed_flight.py" "$TRACE" --duration=3; rm -f "$TRACE"
TRACE="$(mktemp --suffix=.csv)"
run -- --aircraft=turbo-lumber-evolution --battery=ideal --trace="$TRACE" --t=3 > /dev/null 2>&1
grep -q "turbo-lumber-evolution" "$TRACE" || { echo "the Lumber trace does not name the Lumber"; exit 1; }
python3 "$HERE/tests/check_trimmed_flight.py" "$TRACE" --duration=3 --aircraft-input="$HERE/data/aircraft/turbo_lumber_evolution.json"; rm -f "$TRACE"
# BAT-13: v14 carries live mass; the base format still identifies the finite pack.
TRACE="$(mktemp --suffix=.csv)"
run -- --aircraft=turbo-lumber-evolution --trace="$TRACE" --t=3 > /dev/null 2>&1
grep -q "openrc-trace v14" "$TRACE" && grep -q "mass_base_trace_format.*openrc-trace v13" "$TRACE" || { echo "the default Lumber trace is not a finite-pack mass trace"; exit 1; }
python3 "$HERE/tests/check_trimmed_flight.py" "$TRACE" --duration=3 --aircraft-input="$HERE/data/aircraft/battery/turbo_lumber_evolution_4s_pack.json"; rm -f "$TRACE"
}; end_section
section "Vantage Jet physics data is not stale (research/avanti-s/av06/derive_physics.py --check, AV-06)"; section_body() {
python3 "$HERE/../research/avanti-s/av06/derive_physics.py" --check || exit 1
}; end_section
section "app: an unknown aircraft is refused on the direct route (exit 1, never another airplane)"; section_body() {
expected_failure unknown-aircraft 1 "aircraft 'no-such-aircraft' refused: not in the catalog (" \
  -- --aircraft=no-such-aircraft --trace=/dev/null --t=1
echo "refused"
}; end_section

section "NITRO-02: both finite-fuel glow catalog routes emit complete versioned traces"; section_body() {
GLOW_WORK="$(mktemp -d)"
python3 "$HERE/../research/glow-engines/packaged_smoke.py" --godot "$GODOT" --out "$GLOW_WORK/results"
rm -rf "$GLOW_WORK"
}; end_section

section "frame-time logger writes its report (LANDSCAPE-PLAN L0e; headless numbers are plumbing, not performance)"; section_body() {
FT="$(mktemp --suffix=.json)"
run -- --frametimes="$FT" --t=1.5 > /dev/null 2>&1
python3 - "$FT" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
ms = r["frame_ms"]
assert r["frames"] > 10 and r["seconds"] >= 1.5, r
assert r["format"] == "openrc-frametimes v2" and r["complete"] is True
assert r["route"] == "live-input" and r["input_enabled"] is True
assert len(r["frame_deltas_s"]) == r["frames"]
assert abs(sum(r["frame_deltas_s"]) - r["seconds"]) < 1e-8
assert all(len(values) == r["frames"] for values in r["raw_metrics"].values())
assert r["simulation"]["ticks"] > 0 and r["actual_warmup_s"] >= 1.0
assert 0 < ms["p50"] <= ms["p95"] <= ms["p99"] <= ms["max"], ms
assert all(k in r for k in ("adapter", "api", "godot", "os", "vsync", "physics_us_per_tick")), sorted(r)
print(f"frame-time report: {r['frames']} frames, p50 {ms['p50']:.2f} <= p95 {ms['p95']:.2f} <= p99 {ms['p99']:.2f} ms")
PY
rm -f "$FT"
}; end_section

section "VQ-01b: scripted logger disables input and identifies its route"; section_body() {
FT="$(mktemp --suffix=.json)"
run -- --frametimes="$FT" --warmup=0 --t=0.1 --scripted --case=logger-smoke > "$LOG" 2>&1
if grep -qE "^(SCRIPT )?ERROR:" "$LOG"; then cat "$LOG"; exit 1; fi
python3 - "$FT" <<'PYLOGGER'
import json, sys
r = json.load(open(sys.argv[1]))
assert r["route"] == "scripted-fixed" and r["case_id"] == "logger-smoke"
assert r["input_enabled"] is False and r["simulation"]["ticks"] == 0
assert r["complete"] is True and r["seconds"] >= 0.1
assert r["seconds"] - r["frame_deltas_s"][-1] < 0.100001
assert r["warmup_s"] == 0 and r["backend"] and r["preset"]
print("scripted route, raw samples and disabled input verified")
PYLOGGER
rm -f "$FT"
}; end_section
section "VQ-01b: invalid logger options and output write failures fail the process"; section_body() {
python3 "$HERE/tests/check_expected_cli_failure.py" --self-test
expected_failure frametimes-t-zero 31 "--t must be greater than 0 and at most 300 seconds" \
  -- --frametimes=/dev/null --t=0
expected_failure frametimes-t-nan 31 "--t requires a finite number" \
  -- --frametimes=/dev/null --t=nan
expected_failure frametimes-warmup-negative 31 "--warmup must be between 0 and 3600 seconds" \
  -- --frametimes=/dev/null --warmup=-1
expected_failure frametimes-capture-conflict 31 "--frametimes cannot be combined with --trace or --capture" \
  -- --frametimes=/dev/null --capture
expected_failure frametimes-trace-conflict 31 "--frametimes cannot be combined with --trace or --capture" \
  -- --frametimes=/dev/null --trace=/dev/null
expected_failure frametimes-write-failure 1 "Cannot write frame-time report '" \
  -- --frametimes="$HERE" --warmup=0 --t=0.01
}; end_section

section "fixed step: the real app with injected keys reaches the same state at 30, 60 and 144 fps rendering"; section_body() {
HASHES=()
for fps in 30 60 144; do
  out="$(run --fixed-fps "$fps" --script res://tests/run_fixed_step.gd 2>&1)"
  echo "$out" | grep -E "ticks=|ERROR"
  if echo "$out" | grep -qE "^(SCRIPT )?ERROR:"; then echo "engine error at $fps fps"; exit 1; fi
  digest="$(printf '%s\n' "$out" | python3 "$HERE/../tools/ci/fixed_fps_digest.py" state_sha256 "$fps")"
  HASHES+=("$digest")
done
if [[ "${HASHES[0]}" != "${HASHES[1]}" || "${HASHES[0]}" != "${HASHES[2]}" ]]; then
  echo "final state depends on the rendering frame rate: ${HASHES[*]}"; exit 1
fi
echo "identical"
}; end_section

section "TT-08: Lumber coupled electric flight is identical at 30/60/144 fps"; section_body() {
HASHES=()
for fps in 30 60 144; do
  out="$(run --fixed-fps "$fps" --script res://tests/run_fixed_step.gd -- --aircraft=turbo-lumber-evolution 2>&1)"
  echo "$out" | grep -E "ticks=|ERROR"
  if echo "$out" | grep -qE "^(SCRIPT )?ERROR:"; then echo "Lumber engine error at $fps fps"; exit 1; fi
  digest="$(printf '%s\n' "$out" | python3 "$HERE/../tools/ci/fixed_fps_digest.py" flight_sha256 "$fps")"
  HASHES+=("$digest")
done
if [[ "${HASHES[0]}" != "${HASHES[1]}" || "${HASHES[0]}" != "${HASHES[2]}" ]]; then
  echo "Lumber complete checkpoint depends on the rendering frame rate: ${HASHES[*]}"; exit 1
fi
echo "identical Lumber complete checkpoints"
}; end_section

section "E0b5: experimental wash transport at 30/60/144 fps"; section_body() {
python3 "$HERE/../research/propwash/e0b5/check_frames.py" --godot "$GODOT"
}; end_section

section "E0b6p: distributed swirl at 30/60/144 fps"; section_body() {
python3 "$HERE/../research/propwash/e0b6p/check_frames.py" --godot "$GODOT"
}; end_section

section "E5a: generated Extra taildragger contacts, P-51 review and session refinement"; section_body() {
E5A_WORK="$(mktemp -d)"
python3 "$HERE/../research/ground-contact/e5a/verify.py" --godot "$GODOT" --out "$E5A_WORK/results"
rm -rf "$E5A_WORK"
}; end_section

section "E5b: tail-up pitch threshold, rigid tail lift and synthetic resistance patches"; section_body() {
E5B_WORK="$(mktemp -d)"
python3 "$HERE/../research/ground-contact/e5b/verify.py" --godot "$GODOT" --out "$E5B_WORK/results"
rm -rf "$E5B_WORK"
}; end_section
