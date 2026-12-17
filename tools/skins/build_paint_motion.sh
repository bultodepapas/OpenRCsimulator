#!/usr/bin/env bash
# Linux development build using the pinned godot-cpp archive from the ground vehicle bootstrap.
set -euo pipefail
cd "$(dirname "$0")/../.."
cpp=.tools/native-ground-vehicle/godot-cpp
archive="$cpp/bin/libgodot-cpp.linux.template_release.x86_64.a"
if [[ $(uname -sm) != 'Linux x86_64' || ! -f $archive ]]; then
    echo "Requires Linux x86_64 and $archive (see research/rc-monster-truck/native)." >&2
    exit 1
fi
out=app/native/paint_motion
mkdir -p "$out"
# Load explicitly in development. Keep the host-only library out of cross-platform exports.
touch "$out/.gdignore"
tmp=$(mktemp -d "$out/.build.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
g++ -std=c++17 -O2 -fPIC -shared -fvisibility=hidden -Wl,--exclude-libs,ALL -Wl,-z,defs \
    -I"$cpp/include" -I"$cpp/gen/include" tools/skins/paint_motion.cpp "$archive" \
    -o "$tmp/libopenrc_paint_motion.so"
cat > "$tmp/paint_motion.gdextension" <<'DESC'
[configuration]
entry_symbol = "openrc_paint_motion_init"
compatibility_minimum = "4.7"

[libraries]
linux.x86_64 = "res://native/paint_motion/libopenrc_paint_motion.so"
DESC
cp "$cpp/LICENSE.md" "$out/LICENSE.godot-cpp.md"
mv "$tmp/libopenrc_paint_motion.so" "$tmp/paint_motion.gdextension" "$out/"
