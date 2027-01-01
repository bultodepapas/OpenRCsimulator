#!/usr/bin/env bash
# Linux development build. Reuse the pinned, reduced godot-cpp archive.
set -euo pipefail
cd "$(dirname "$0")/../.."
cpp=.tools/native-ground-vehicle/godot-cpp
archive="$cpp/bin/libgodot-cpp.linux.template_release.x86_64.a"
headers=${OPENXR_INCLUDE_DIR:-/usr/include}
if [[ $(uname -sm) != 'Linux x86_64' || ! -f $archive || ! -f "$headers/openxr/openxr.h" ]]; then
    echo "Requires Linux x86_64, $archive and OpenXR headers under $headers/openxr" >&2
    exit 1
fi
out=${OPENRC_VR_EXIT_OUTPUT:-app/native/vr_exit}
mkdir -p "$out"
touch "$out/.gdignore"
tmp=$(mktemp -d "$out/.build.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
"${CXX:-g++}" -std=c++17 -O2 -fPIC -shared -fvisibility=hidden -Wl,--exclude-libs,ALL -Wl,-z,defs \
    -I"$cpp/include" -I"$cpp/gen/include" -I"$headers" tools/vr/session_exit.cpp "$archive" \
    -o "$tmp/libopenrc_vr_exit.so"
cat > "$tmp/vr_exit.gdextension" <<'DESC'
[configuration]
entry_symbol = "openrc_vr_exit_init"
compatibility_minimum = "4.8"

[libraries]
linux.x86_64 = "res://native/vr_exit/libopenrc_vr_exit.so"
DESC
cp "$cpp/LICENSE.md" "$out/LICENSE.godot-cpp.md"
mv "$tmp/libopenrc_vr_exit.so" "$tmp/vr_exit.gdextension" "$out/"
