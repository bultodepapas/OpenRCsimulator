#!/usr/bin/env bash
# MP-PUB-00b/02. Run from the repository root.
set -euo pipefail
umask 077
src=$(realpath "$(dirname "$0")")
platform=$(uname -sm)
case "$platform" in
    "Linux x86_64") digest=11b96591504d07d1153edadec931e8b6e8beee088bf67a1ef089f379e7454885 ;;
    "Darwin arm64") digest=ccfae4d7f48d4f9acf562d6120ce125b76857ab473bd4cf60218048e9aaf33fa ;;
    *) echo "No pinned quiche package for $platform." >&2; exit 1 ;;
esac
mkdir -p tmp
work=$(mktemp -d "$PWD/tmp/mp-echo.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
client=0
room=
lan_host=
invite=
pilot=
options=()
package=
field=
release_dir=
save_motion=
unset OPENRC_MP_PASSES
if [[ ${1:-} == --source ]]; then
    package=$(realpath "${2:?Expected local build_quiche.py package directory}")
    shift 2
fi
if [[ ${1:-} == --pack ]]; then
    [[ -n $package ]] || { echo "Use --source PACKAGE before --pack." >&2; exit 1; }
    [[ ! -L ${2:?Expected a locally built field} ]] || { echo "Use the original field file." >&2; exit 1; }
    field=$(realpath "$2")
    [[ -f $field && -s $field ]] || { echo "Missing trial pack." >&2; exit 1; }
    shift 2
    case ${1:-} in
        --bundle|--room|--fly|--online|--join|--pilot-check) ;;
        *) echo "Choose --bundle, --room, --fly, --online, --join or --pilot-check with --pack." >&2; exit 1 ;;
    esac
fi
case ${1:-} in
    --release-linux|--release-macos)
        [[ -n $package ]] || { echo "Club release requires --source PACKAGE." >&2; exit 1; }
        case "$platform:$1" in
            "Linux x86_64:--release-linux"|"Darwin arm64:--release-macos") ;;
            *) echo "Build Club on its target platform." >&2; exit 1 ;;
        esac
        release_dir=$(python3 -c 'import os,sys; print(os.path.abspath(sys.argv[1]))' "${2:?Expected new Club directory}")
        [[ ! -e $release_dir ]] || { echo "Club directory already exists." >&2; exit 1; }
        client=1; room=release; shift 2 ;;
    --bundle)
        [[ -n $field ]] || { echo "Use --source PACKAGE --pack FIELD before --bundle." >&2; exit 1; }
        client=1; room=bundle; shift ;;
    --template)
        [[ -n $package ]] || { echo "Use --source PACKAGE --template." >&2; exit 1; }
        client=1; room=template; shift ;;
    --client) client=1; shift ;;
    --transport|--four|--room|--churn|--fly|--recovery|--circuit|--taxi|--landing|--crossing|--roll|--receipt-loss|--request-loss|--baseline-loss|--admission-loss|--dive|--impaired|--asymmetric|--duplicates|--burst|--outage|\
    --home|--home-check|--home-cycles|--online|--online-check|--online-cycles|--lan-check) client=1; room=${1#--}; shift ;;
    --host) lan_host=${2:?Expected private IPv4 bind address}; shift 2 ;;
    --join|--pilot-check)
        invite=${2:?Expected invitation directory}
        [[ $invite == /* ]] || invite="$PWD/$invite"
        client=1
        if [[ $1 == --pilot-check ]]; then
            pilot=${3:?Expected pilot number 1 or 2}
            [[ $pilot == 1 || $pilot == 2 ]] || { echo "Expected pilot number 1 or 2." >&2; exit 1; }
            room=pilot; shift 3
        else
            room=online; shift 2
        fi
        ;;
esac
# The pack uses the lobby for all device and start choices.
if [[ -z $field ]]; then
    case $room in
        room|fly|pilot|online|lan-check|impaired|circuit|outage)
            if [[ ${1:-} == --runway ]]; then options+=(--runway); shift; fi
            if [[ $room == online && ${1:-} == --device=* ]]; then options+=("$1"); shift; fi
            ;;
    esac
fi
if [[ ${1:-} == --passes ]]; then
    case $room in
        impaired|circuit|crossing|roll|taxi|landing|dive|duplicates|asymmetric) ;;
        *) echo "Choose a repeatable impairment maneuver before --passes." >&2; exit 1 ;;
    esac
    if [[ ! ${2:-} =~ ^[1-9][0-9]{0,3}$ ]] || (( $2 < 2 || $2 > 1200 )); then
        echo "Expected 2 to 1200 passes." >&2
        exit 1
    fi
    export OPENRC_MP_PASSES=$2
    shift 2
fi
if [[ ${1:-} == --save-motion ]]; then
    case $room in
        impaired|circuit|crossing|roll|receipt-loss|request-loss|baseline-loss|admission-loss|dive|taxi|landing|asymmetric|duplicates|burst|outage) save_motion=--save-motion; shift ;;
        *) echo "--save-motion requires a scripted impairment trial." >&2; exit 1 ;;
    esac
fi
if [[ -n $lan_host && $platform != "Linux x86_64" ]]; then
    echo "The LAN relay requires Linux x86_64." >&2
    exit 1
fi
if [[ -n $package && $# != 0 ]]; then
    echo "A source package replaces the bottle argument." >&2
    exit 1
elif [[ $# == 1 ]]; then
    archive=$(realpath "$1")
elif [[ $# == 0 ]]; then
    archive="$work/quiche.tar.gz"
else
    echo "Usage: $0 [--source PACKAGE [--pack PACK]] [--release-linux DEST|--release-macos DEST|--bundle|--client|--transport|--template|--four|--room|--churn|--fly|--lan-check|--circuit|--taxi|--landing|--crossing|--roll|--receipt-loss|--request-loss|--baseline-loss|--admission-loss|--dive|--impaired|--asymmetric|--duplicates|--burst|--outage|--recovery|--host ADDRESS|--home|--home-check|--home-cycles|--online|--online-check|--online-cycles|--join DIR|--pilot-check DIR NUMBER] [--runway] [--device=ID] [--passes COUNT] [--save-motion] [local-quiche-bottle.tar.gz]" >&2
    exit 1
fi
cd "$work"
export OPENRC_TELEMETRY_DISABLE=1
if [[ $# == 0 && -z $package ]]; then
    # Anonymous Homebrew registry download. No personal token.
    curl -fsSL --proto '=https' --max-time 120 -H 'Authorization: Bearer QQ==' \
        "https://ghcr.io/v2/homebrew/core/cloudflare-quiche/blobs/sha256:$digest" -o "$archive"
fi
dep=cloudflare-quiche/0.30.2
codec="$src/../../shared/multiplayer"
flags=(-std=c++17 -Wall -Wextra -Werror -pedantic -I"$dep/include" -I"$codec")
if [[ -n $package ]]; then
    python3 -B "$src/build_quiche.py" "$package" --stage "$work/$dep"
else
    mkdir empty-ca-dir
    touch empty-ca-file
    export SSL_CERT_FILE="$PWD/empty-ca-file" SSL_CERT_DIR="$PWD/empty-ca-dir"
fi
if [[ $platform == "Darwin arm64" ]]; then
    if [[ -n $package ]]; then
        lib="$dep/lib/libopenrc_quiche.dylib"
        codesign --verify --strict "$lib"
    else
        echo "$digest  $archive" | shasum -a256 -c -
        lib="$dep/lib/libquiche.0.30.2.dylib"
        tar xzf "$archive" "$dep/COPYING" "$dep/include/quiche.h" "$lib"
        chmod u+w "$lib"
        install_name_tool -id "@loader_path/$lib" "$lib"
        codesign --force --sign - "$lib"
    fi
    clang++ --version
    binding=libgodot-cpp.macos.template_release.arm64.a
    extension=codec.dylib
    link=("$lib")
    extlink=(-dynamiclib "$lib")
    compiler=(clang++ -isystem "$(xcrun --show-sdk-path)/usr/include/c++/v1")
else
    if [[ -z $package ]]; then
        echo "$digest  $archive" | sha256sum -c -
        tar xzf "$archive" "$dep/COPYING" "$dep/include/quiche.h" "$dep/lib/libquiche.so.0.30.2"
        ln -s libquiche.so.0.30.2 "$dep/lib/libquiche.so.0"
        lib="$dep/lib/libquiche.so.0"
        link=("$lib" "-Wl,-rpath,$PWD/$dep/lib")
    else
        lib="$dep/lib/libopenrc_quiche.so"
        link=("$lib" "-Wl,-rpath,\$ORIGIN/$dep/lib")
    fi
    g++ --version
    compiler=(g++)
    binding=libgodot-cpp.linux.template_release.x86_64.a
    extension=codec.so
    extlink=(-shared "-Wl,-z,defs" "${link[@]}")
fi
if [[ -z $package ]]; then compiler+=(-DOPENRC_BOTTLE_TRIAL); fi
if [[ -n $lan_host ]]; then
    [[ $lan_host != 127.0.0.1 ]] || { echo "Use --room for loopback." >&2; exit 1; }
    "$src/trial_credentials.sh"
    "${compiler[@]}" "${flags[@]}" -pthread "$src/club.cpp" "$codec"/{pose,lifecycle,transport}.cpp "${link[@]}" -o club
    "$src/serve_lan.sh" "$lan_host"
    exit
fi
if [[ $room != online && $room != home && $room != pilot ]]; then
    "${compiler[@]}" "${flags[@]}" "$src/echo.cpp" "$codec/pose.cpp" "$codec/lifecycle.cpp" "${link[@]}" -o echo-trial
    openssl version
    "$src/trial_credentials.sh" --negative-tests
    trial="$src/../../research/multiplayer-public-beta"
    if [[ -n $package ]]; then
        SSL_CERT_FILE="$PWD/ca.pem" ./echo-trial "$trial/club-pass.txt"
    else
        ./echo-trial "$trial/club-pass.txt"
    fi
    "${compiler[@]}" "${flags[@]}" "$codec"/{pose,test_pose}.cpp -o test-pose
    ./test-pose "$trial/club-pass.txt"
    python3 -B "$trial/check_wire.py" ./test-pose "$PWD"
    "${compiler[@]}" "${flags[@]}" "$codec"/{pose,lifecycle,test_lifecycle}.cpp -o test-lifecycle
    ./test-lifecycle
    python3 -B "$trial/check_lifecycle.py" ./test-lifecycle
    if [[ $client == 0 ]]; then exit 0; fi
fi
root=$(realpath "$src/../..")
if [[ -n $room && $room != online && $room != home && $room != pilot && $room != template && -z $field ]]; then
    "${compiler[@]}" "${flags[@]}" "$codec"/{test_club,pose,lifecycle}.cpp -o test-club
    ./test-club
    "${compiler[@]}" "${flags[@]}" "$codec/test_invitation.cpp" -o test-invitation
    ./test-invitation "$PWD"
    "${compiler[@]}" "${flags[@]}" "$src/test_loopback.cpp" "$codec/transport.cpp" "${link[@]}" -o test-loop
    mkdir wrong-ca
    cp other.pem wrong-ca/ca.pem
    mkdir wrong-pilot no-pilot wrong-relay
    cp ca.pem pilot.pem pilot.key wrong-relay/
    cp pilot2.der wrong-relay/server.der
    cp ca.pem server.der wrong-pilot/
    cp ca.pem server.der no-pilot/
    cp client-only.pem wrong-pilot/pilot.pem
    cp server.key wrong-pilot/pilot.key
    # The wrong-CA client must fail even with the right CA in the environment.
    (
        if [[ -n $package ]]; then export SSL_CERT_FILE="$PWD/ca.pem"; fi
        ./test-loop "$PWD" "$PWD/wrong-ca" "$PWD/wrong-pilot" "$PWD/no-pilot"
    )
    "${compiler[@]}" "${flags[@]}" -pthread -I"$root/app/networking/native" "$src/test_workers.cpp" \
        "$codec"/{pose,lifecycle,transport}.cpp "${link[@]}" -o test-workers
    ./test-workers "$PWD" > workers.log || { tail workers.log; exit 1; }
    grep -F "MP-PUB four pilots PASS." workers.log
    tail -1 workers.log
    if [[ $room == transport ]]; then
        ./test-workers "$PWD" --rejoin > rejoin.log || { tail rejoin.log; exit 1; }
        tail -1 rejoin.log
    fi
fi
if [[ -n $room && $room != online && $room != home && $room != pilot ]]; then
    "${compiler[@]}" "${flags[@]}" -pthread "$src/club.cpp" "$codec"/{pose,lifecycle,transport}.cpp "${link[@]}" -o club
fi
if [[ $room == transport ]]; then exit 0; fi
# Prefer the standalone bindings. A matching kernel build can also supply them.
cpp="$root/tmp/mp-bindings/godot-cpp"
if [[ ! -f $cpp/bin/$binding ]]; then cpp="$root/tmp/native-kernel/godot-cpp"; fi
[[ -f $cpp/bin/$binding ]] || { echo "Run python3 services/multiplayer/build_bindings.py first." >&2; exit 1; }
pin=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["godot_cpp"]["commit"])' \
    "$root/research/native-kernel/toolchain-lock.json")
[[ $(git -C "$cpp" rev-parse HEAD) == "$pin" ]] || { echo "Missing pinned godot-cpp checkout." >&2; exit 1; }
if [[ -z ${OPENRC_GODOT:-} ]]; then
    OPENRC_GODOT=$(cd "$root" && app/get-godot.sh)
fi
export OPENRC_GODOT OPENRC_MP_APP=${OPENRC_MP_APP:-"$root/app"}
version=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["godot"]["version"])' \
    "$root/research/native-kernel/toolchain-lock.json")
[[ $("$OPENRC_GODOT" --version) == "$version" ]] || { echo "Wrong engine for Club trial." >&2; exit 1; }
if [[ -n $room ]]; then
    compiler+=(-pthread -DOPENRC_CLUB_TRIAL "$codec/transport.cpp")
fi
"${compiler[@]}" -std=c++17 -fPIC -fvisibility=hidden -O1 -Wall -Wextra -Werror \
    -isystem "$cpp/include" -isystem "$cpp/gen/include" -isystem "$cpp/gdextension" \
    -I"$dep/include" -I"$codec" "$root/app/networking/native/pose_codec.cpp" "$codec/pose.cpp" "$codec/lifecycle.cpp" \
    "$cpp/bin/$binding" "${extlink[@]}" -o "$extension"
if [[ $platform == "Darwin arm64" ]]; then
    codesign --force --sign - "$extension"
    codesign --verify --strict "$extension"
fi
cat > codec.gdextension <<'DESCRIPTOR'
[configuration]
entry_symbol = "openrc_flight_codec_init"
compatibility_minimum = "4.7"
reloadable = false
[libraries]
linux.x86_64 = "codec.so"
macos.arm64 = "codec.dylib"
DESCRIPTOR
if [[ $room == template || $room == release || -n $field ]]; then
    export OPENRC_MP_INVITATION="$invite"
    if [[ $room == bundle || $room == release ]]; then
        export OPENRC_MP_PACKAGE="$package" OPENRC_MP_BINDINGS="$cpp"
        export OPENRC_MP_RELEASE_DIR="$release_dir"
    fi
    "$src/test_template.sh" "$root" "$extension" "$lib" "$room" "$field" "$pilot"
    exit
fi
if [[ $room == four ]]; then
    "$src/run_four.sh" "$root"
    exit
fi
if [[ $room == online* || $room == home* ]]; then
    entry=${room%%-*}
    cp "$root/research/multiplayer-public-beta/${entry}_runner.gd" .
    export OPENRC_MP_INVITATION="$invite"
    if [[ $room != "$entry" ]]; then
        check=lobby
        if [[ $entry == home ]]; then check=home; fi
        cp "$root/research/multiplayer-public-beta/${check}_check.gd" .
        python3 "$src/test_recovery.py" "$root" "${room#online-}"
    else
        cd "$root"
        python3 tools/godot/run_checked.py --timeout 7200 --label mp-lan -- "$OPENRC_GODOT" \
            --path "$OPENRC_MP_APP" --resolution 1920x1080 --script "$work/${entry}_runner.gd" -- ${options[@]+"${options[@]}"}
    fi
    exit
fi
cp "$root"/research/multiplayer-public-beta/{client_trial,club_pass}.gd .
wc -c "$extension" "$lib"
if [[ -n $room ]]; then
    cp "$root/research/multiplayer-public-beta/"{room_runner,room_trial,recovery_trial,impaired_trial,circuit_trial}.gd .
    if [[ $room == pilot ]]; then
        cd "$root"
        export OPENRC_MP_CHECK=pilot OPENRC_MP_INVITATION="$invite"
        python3 tools/godot/run_checked.py --timeout 360 --label "mp-invited-$pilot" \
            --require-text "MP-PUB two pilots ok=true pilot=$pilot" -- \
            "$OPENRC_GODOT" --path "$OPENRC_MP_APP" --audio-driver Dummy --headless \
            --script "$work/room_runner.gd" -- --check "--pilot=$pilot" ${options[@]+"${options[@]}"}
        exit
    fi
    for id in 1 2; do
        if [[ $room == lan-check ]]; then break; fi
        if [[ $room == churn && $id == 2 ]]; then
            cp "$root/research/multiplayer-public-beta/"{online_runner,lobby_check}.gd .
            break
        fi
        cp codec.gdextension "$extension" {room_runner,room_trial,recovery_trial,impaired_trial,circuit_trial}.gd "pilot$id/"
        # The signed dylib resolves quiche relative to its own directory.
        if [[ $platform == "Darwin arm64" || -n $package ]]; then
            ln -s ../cloudflare-quiche "pilot$id/cloudflare-quiche"
        fi
    done
    if [[ $room == recovery ]]; then
        python3 "$src/test_recovery.py" "$root"
    else
        "$src/run_room.sh" "$room" "$root" ${save_motion:+"$save_motion"} ${options[@]+"${options[@]}"}
    fi
    exit
fi
cd "$root"
python3 tools/godot/run_checked.py --timeout 90 --require-text 'MP-PUB native client samples=81' \
    --require-text 'ok=true' -- "$OPENRC_GODOT" --headless --path "$OPENRC_MP_APP" --audio-driver Dummy \
    --script "$work/client_trial.gd" -- --check
