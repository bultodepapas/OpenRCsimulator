#!/usr/bin/env bash
# Run from the private test_echo.sh work directory, never from a pilot invitation.
set -euo pipefail
root=$1
extension=$2
lib=$3
mode=$4
field=$5
pilot=$6
work=$PWD
replay=()
if [[ $mode == release ]]; then
    mkdir runtime
elif [[ $(uname) == Linux && -n $field ]]; then
    python3 -B "$root/services/multiplayer/build_field.py" runtime --stage-linux "$field"
    replay=(--require-text "MP-PUB packaged replay pilot=$pilot ")
else
    templates=$("$root/app/get-templates.sh")
    mkdir runtime
    if [[ $(uname) == Darwin ]]; then
        preset=macOS
        unzip -p "$templates/macos.zip" macos_template.app/Contents/MacOS/godot_macos_release.arm64 >runtime/godot
        codesign --verify --strict runtime/godot
        if [[ -n $field ]]; then cp "$field" runtime/godot.pck; fi
    else
        preset=Linux
        cp "$templates/linux_release.x86_64" runtime/godot
    fi
    chmod u+x runtime/godot
fi
stage_client() {
    mkdir -p "runtime/$(dirname "$lib")"
    cp "$lib" "runtime/$lib"
    cp codec.gdextension "$extension" runtime/
    wc -c "runtime/$extension" "runtime/$lib"
}
if [[ -n $field || $mode == release ]]; then
    stage_client
    if [[ $mode == bundle || $mode == release ]]; then
        # Only the staged runtime is portable. The parent contains test
        # certificates, negative fixtures, log files and the signing key.
        src="$root/services/multiplayer"
        cp "$src/PLAY.md" "$root/LICENSE" runtime/
        if [[ $mode == bundle || $(uname) == Linux ]]; then cp "$src/openrc-club" runtime/; fi
        mkdir runtime/quiche
        cp -R "${OPENRC_MP_PACKAGE:?}"/{LICENSE,dependencies.json,notices,receipt.json,Cargo.lock} runtime/quiche/
        if [[ $(uname) == Linux ]]; then
            cp club "$src/serve_lan.sh" "$src/trial_credentials.sh" runtime/
        else
            cp "${OPENRC_MP_BINDINGS:?}/LICENSE.md" runtime/LICENSE.godot-cpp.md
        fi
        if [[ $mode == release ]]; then
            # The player's existing executable supplies the game and its native kernel.
            if [[ $(uname) == Linux ]]; then cp "$root/app/native/kernel/LICENSE.godot-cpp.md" runtime/; fi
            mkdir "${OPENRC_MP_RELEASE_DIR:?}"
            cp -R runtime/. "$OPENRC_MP_RELEASE_DIR/"
            exit 0
        fi
        cp "$root/ASSET-LICENSES.md" runtime/
        output=$(mktemp -d "$root/tmp/club-build.XXXXXXXX")
        mv runtime "$output/Club"
        echo "Club build at $output/Club"
    elif [[ $mode == online ]]; then
        python3 "$root/tools/godot/run_checked.py" --timeout 7200 --label mp-field-online -- \
            "$work/runtime/godot" --audio-driver Dummy --resolution 1920x1080
    elif [[ $mode == pilot ]]; then
        python3 "$root/tools/godot/run_checked.py" --timeout 360 --label "mp-field-$pilot" \
            ${replay[@]+"${replay[@]}"} \
            --require-text "MP-PUB field pilot=$pilot " --require-text "MP-PUB field return ok=true pilot=$pilot" -- \
            "$work/runtime/godot" --headless --audio-driver Dummy -- "--pilot=$pilot" --check
    else
        "$root/services/multiplayer/run_room.sh" "$mode" "$root"
    fi
    exit
fi
mkdir fixture
cp "$root/research/multiplayer-public-beta/template_trial.gd" fixture/main.gd
cat >fixture/project.godot <<'PROJECT'
config_version=5
[application]
config/name="OpenRC Club template trial"
run/main_scene="res://main.tscn"
PROJECT
cat >fixture/main.tscn <<'SCENE'
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://main.gd" id="1"]

[node name="Probe" type="Node"]
script = ExtResource("1")
SCENE
cat >fixture/export_presets.cfg <<PRESET
[preset.0]
name="$preset"
platform="$preset"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter=""
script_export_mode=2
[preset.0.options]
application/bundle_identifier="io.github.bultodepapas.clubtrial"
PRESET
runner=(python3 "$root/tools/godot/run_checked.py" --timeout 60)
"${runner[@]}" --label mp-template-pack -- "$OPENRC_GODOT" --headless --path "$work/fixture" \
    --audio-driver Dummy --export-pack "$preset" "$work/runtime/godot.pck"
manifest=$(awk -F'"' '/^const MANIFEST :=/ {print $2}' "$root/app/networking/club_flight.gd")
[[ $manifest =~ ^[0-9a-f]{64}$ ]]
port=0
check_template() {
    SSL_CERT_FILE="$work/ca.pem" "${runner[@]}" --label "mp-template-$1" \
        --require-text "MP-PUB release template $1 ok=true" -- "$work/runtime/godot" --headless \
        --audio-driver Dummy -- "$1" "$port" "$work/pilot1" "$manifest"
}
check_template offline
stage_client
# Keep the pin valid for each presented leaf. Only the intended check should fail.
printf 'subjectAltName=DNS:other.openrc.test\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:false\n' >name.cnf
openssl x509 -req -sha256 -in server.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 1 \
    -extfile name.cnf -out name.pem
relay=
stop_relay() {
    if [[ -n $relay ]]; then
        kill "$relay" 2>/dev/null || true
        wait "$relay" 2>/dev/null || true
        relay=
    fi
}
trap stop_relay EXIT
for mode in valid other expired client-only name; do
    mkdir "$mode-relay"
    leaf=$mode
    if [[ $mode == valid || $mode == other ]]; then leaf=server; fi
    cp "$leaf.pem" "$mode-relay/server.pem"
    cp server.key ca.pem pilot.der pilot2.der pilot3.der pilot4.der "$mode-relay/"
    openssl x509 -in "$leaf.pem" -outform DER -out pilot1/server.der
    if [[ $mode == other ]]; then cp other.pem pilot1/ca.pem; else cp ca.pem pilot1/ca.pem; fi
    (cd "$mode-relay" && exec ../club) >"$mode-relay/log" 2>&1 &
    relay=$!
    for ((i=0; i<100; ++i)); do
        if grep -q '^PORT ' "$mode-relay/log"; then break; fi
        sleep .05
    done
    port=$(awk '/^PORT / {print $2; exit}' "$mode-relay/log")
    [[ $port =~ ^[0-9]+$ ]]
    check_template "$mode"
    stop_relay
done
