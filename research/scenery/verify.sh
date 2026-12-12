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
for id in balloon airliner passes night; do
    case "$id" in
        balloon) inputs=("${native[@]}" "$lab/balloon/BalloonLab.cpp") ;;
        airliner) inputs=("$lab/airliner/AirlinerLab.cpp") ;;
        passes) inputs=("$lab/PassLab.cpp") ;;
        night) inputs=("$lab/NightLab.cpp") ;;
    esac
    compile -O2 "${inputs[@]}" -o "$out/$id"
    "$out/$id" > "$out/$id.log"
    cat "$out/$id.log"
    compile -O1 -g -no-pie -fno-omit-frame-pointer -fsanitize=address,undefined \
        -fno-sanitize-recover=all "${inputs[@]}" -o "$out/$id-check"
    ASAN_OPTIONS=detect_leaks=0 "$out/$id-check" > "$out/$id-check.log"
    cmp "$out/$id.log" "$out/$id-check.log"
done
"$out/balloon" --csv > "$out/trace.csv"
for mode in box sweep slow fine; do
    "$out/balloon" "--$mode" > "$out/$mode.csv"
done
python3 "$lab/balloon/check.py" "$out"
ASAN_OPTIONS=detect_leaks=0 "$out/balloon-check" --sweep > "$out/checked.csv"
cmp "$out/checked.csv" "$out/sweep.csv"
echo 'PASS offline checks only'
