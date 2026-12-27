#!/bin/sh
# SG-08/10. Optional Linux x86-64 research extension, reusing a built NK godot-cpp.
set -eu
if [ "$#" -ne 2 ]; then
    echo "usage: $0 GODOT_CPP_DIR OUTPUT_DIR" >&2
    exit 2
fi
cpp=$1
out=$2
src=$(CDPATH='' cd "$(dirname "$0")" && pwd)
archive="$cpp/bin/libgodot-cpp.linux.template_release.x86_64.a"
test -f "$archive" || { echo "Missing $archive" >&2; exit 1; }
mkdir -p "$out"
"${CXX:-g++}" -std=c++17 -O3 -fno-fast-math -ffp-contract=off -fexceptions \
    -march=x86-64 -fvisibility=hidden -fPIC -shared -Wl,-z,defs \
    -DLINUX_ENABLED -DUNIX_ENABLED -DTHREADS_ENABLED -DNDEBUG -DGDEXTENSION \
    -I"$cpp/include" -I"$cpp/gen/include" \
    "$src/flight_line_binding.cpp" "$archive" -o "$out/libopenrc_tow_line.so"
cat > "$out/openrc_tow_line.gdextension" <<'DESCRIPTOR'
[configuration]
entry_symbol = "openrc_tow_line_init"
compatibility_minimum = "4.7"
reloadable = false

[libraries]
linux.x86_64 = "libopenrc_tow_line.so"
DESCRIPTOR
