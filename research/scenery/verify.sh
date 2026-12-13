#!/usr/bin/env bash
# Offline C++ study checks. Run from any directory with GCC on Linux.
set -euo pipefail
cd "$(dirname "$0")/../.."
test "$#" -eq 0 || { echo "usage: bash research/scenery/verify.sh" >&2; exit 2; }
out=$(mktemp -d)
trap 'rm -rf -- "$out"' EXIT
lab=research/scenery
flags=(-std=c++17 -ffp-contract=off -Wall -Wextra -Werror -pedantic)
native=(-DWITH_OPENRC -Iresearch/native-kernel/src)
compile() { "${CXX:-g++}" "${flags[@]}" "$@"; }
compile -O2 "$lab/balloon/BalloonLab.cpp" -o "$out/basic"
"$out/basic" > "$out/basic.log"
for id in fireflies rainbow balloon airliner passes night frame flyby \
        ambient_balloon_test ambient_balloon_transfer_test ambient_habitat_test test_ambient_passes; do
    case "$id" in
        fireflies) inputs=("$lab/fireflies/FireflyLab.cpp") ;;
        rainbow) inputs=("$lab/rainbow/RainbowLab.cpp") ;;
        balloon) inputs=("${native[@]}" "$lab/balloon/BalloonLab.cpp") ;;
        airliner) inputs=("$lab/airliner/AirlinerLab.cpp") ;;
        passes) inputs=("$lab/PassLab.cpp") ;;
        night) inputs=("$lab/NightLab.cpp") ;;
        frame) inputs=("$lab/FrameLab.cpp") ;;
        flyby) inputs=("$lab/flyby/FlybyLab.cpp") ;;
        *test*) inputs=("research/native-kernel/$id.cpp") ;;
    esac
    compile -O2 "${inputs[@]}" -o "$out/$id"
    "$out/$id" > "$out/$id.log"
    cat "$out/$id.log"
    compile -O1 -g -no-pie -fno-omit-frame-pointer -fsanitize=address,undefined \
        -fno-sanitize-recover=all "${inputs[@]}" -o "$out/$id-check"
    ASAN_OPTIONS=detect_leaks=0 "$out/$id-check" > "$out/$id-check.log"
    cmp "$out/$id.log" "$out/$id-check.log"
done
"$out/flyby" --json > "$out/flyby.json"
ASAN_OPTIONS=detect_leaks=0 "$out/flyby-check" --json > "$out/flyby-checked.json"
cmp "$out/flyby.json" "$out/flyby-checked.json"
python3 - "$lab/flyby/Flyby-Study.html" "$out/flyby.json" <<'PYFLY'
import base64, json, pathlib, sys
html = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
expected = json.loads(pathlib.Path(sys.argv[2]).read_text())
data = json.loads(html.split('id="reference" type="application/json">', 1)[1].split("</script>", 1)[0])
if data != expected or len(base64.b64decode(data["pcm"], validate=True)) != 3 * data["rate"]:
    raise SystemExit("Flyby projection or audio drifted from FlybyLab.cpp --json")
print("Flyby constants and 36000 PCM samples match")
PYFLY
"$out/fireflies" --json > "$out/fireflies.json"
python3 "$lab/fireflies/check.py" "$out/fireflies.json"
"$out/rainbow" --json > "$out/optics.json"
python3 - "$lab/rainbow/Rainbow-Study.html" "$out/optics.json" <<'PYTABLE'
import json, pathlib, sys
html = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
expected = json.loads(pathlib.Path(sys.argv[2]).read_text())
actual = json.loads(html.split('id="spectrum">', 1)[1].split("</script>", 1)[0])
if len(actual) != 6144 or actual != expected:
    raise SystemExit("Rainbow study data drifted from RainbowLab.cpp --json")
print("Rainbow table matches all 2048 RGB samples")
PYTABLE
"$out/balloon" --csv > "$out/trace.csv"
for mode in box sweep slow fine; do
    "$out/balloon" "--$mode" > "$out/$mode.csv"
done
python3 "$lab/balloon/check.py" "$out"
ASAN_OPTIONS=detect_leaks=0 "$out/balloon-check" --sweep > "$out/checked.csv"
cmp "$out/checked.csv" "$out/sweep.csv"
echo 'PASS offline checks only'
