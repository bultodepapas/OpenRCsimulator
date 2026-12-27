#!/usr/bin/env bash
# Called in the private build directory by test_echo.sh.
set -euo pipefail
mode=$1
root=$2
shift 2
save_path=
if [[ ${1:-} == --save-motion ]]; then save_path="$root/tmp"; shift; fi
options=("$@")
work=$PWD
[[ -f codec.gdextension && -x club && -f ca.pem ]]
packed=0
if [[ -x runtime/godot && ( -s runtime/godot.pck || -s runtime/native/kernel/package-receipt.json ) ]]; then packed=1; fi
[[ -f room_trial.gd || $packed == 1 ]]
bridge=
pilot1=
address=127.0.0.1
impaired=0
capture=0
if [[ $mode == room && $packed == 0 && ${OPENRC_MP_CAPTURE:-} == 1 ]]; then capture=1; fi
case $mode in
    impaired|asymmetric|duplicates|circuit|crossing|roll|receipt-loss|request-loss|baseline-loss|admission-loss|dive) impaired=1 ;;
    taxi|landing|burst|outage) impaired=1; options=(--runway) ;;
esac
if [[ $mode == lan-check || $mode == churn || $impaired == 1 ]]; then
    if [[ $(uname) == Linux ]]; then address=127.0.0.2; fi
    OPENRC_MP_TIMING="$impaired" ./club "$address" >relay.log 2>&1 &
else
    ./club >relay.log 2>&1 &
fi
relay=$!
# shellcheck disable=SC2317 # Invoked by the exit trap.
cleanup_room() {
    if [[ -n ${bridge:-} ]]; then
        kill "$bridge" 2>/dev/null || true
        wait "$bridge" 2>/dev/null || true
    fi
    kill "$relay" 2>/dev/null || true
    wait "$relay" 2>/dev/null || true
    cat "$work/relay.log"
}
trap cleanup_room EXIT
cd "$root"
export OPENRC_TELEMETRY_DISABLE=1
wait_for_room() {
    local attempts=600
    # Allow the normal loading lease for the rendered client's cold start.
    if [[ $capture == 1 && -n $pilot1 ]]; then attempts=1550; fi
    for ((attempt=0; attempt<attempts; ++attempt)); do
        if grep -q "^$1" "$work/relay.log"; then return; fi
        kill -0 "$relay" 2>/dev/null || break
        if [[ -n ${pilot1:-} ]] && ! kill -0 "$pilot1" 2>/dev/null; then break; fi
        sleep .1
    done
    echo "Club trial timed out or stopped before $1" >&2
    return 1
}
wait_for_room 'PORT '
port=$(awk '/^PORT / {print $2; exit}' "$work/relay.log")
[[ $port =~ ^[0-9]+$ ]]
if [[ $impaired == 1 ]]; then
    fixture=$root/services/multiplayer/impairment.py
    python3 -B "$root/services/multiplayer/test_impairment.py"
    (cd "$work" && exec python3 "$fixture" bridge "$port" "$mode") >"$work/links.log" &
    bridge=$!
    for ((i=0; i<50; ++i)); do
        if grep -q '^PORTS ' "$work/links.log"; then break; fi
        kill -0 "$bridge" || exit 1
        sleep .1
    done
    read -r -a ports <"$work/links.log"
    [[ ${ports[0]} == PORTS && ${#ports[@]} == 3 ]]
fi
run_pilot() {
    local pilot=$1
    local timeout=150 target=$port
    local script="$work/pilot$pilot/room_runner.gd"
    local -a display=(--headless) args=(--check) expected=(--require-text "MP-PUB two pilots ok=true pilot=$pilot")
    if [[ $mode == churn ]]; then
        if [[ $pilot == 2 ]]; then
            printf '%s\n%s\n' "$address" "$port" >"$work/pilot2/endpoint"
            OPENRC_MP_CHECK=churn OPENRC_MP_INVITATION='' python3 tools/godot/run_checked.py \
                --timeout "$timeout" --label mp-rejoin --warnings-as-errors \
                --require-text "MP-PUB lobby ok=true cycles=2 " -- "$OPENRC_GODOT" \
                --path "$OPENRC_MP_APP" --headless --audio-driver Dummy --resolution 1920x1080 \
                --script "$work/lobby_check.gd"
            return
        fi
        expected=(--require-text "MP-PUB continuous flight ok=true visits=2")
    fi
    if [[ $impaired == 1 ]]; then
        target=${ports[pilot]}
        if [[ -n ${OPENRC_MP_PASSES:-} ]]; then
            timeout=$((timeout + 60 * OPENRC_MP_PASSES))
            expected+=(--require-text "MP-PUB pass=$OPENRC_MP_PASSES pilot=$pilot ")
        fi
    fi
    if [[ $mode == fly ]]; then
        timeout=900
        display=(--resolution 960x540 --position "$(( (pilot-1)*960 )),100")
        args=()
        expected=()
    fi
    if [[ $capture == 1 && $pilot == 1 ]]; then
        timeout=240
        display=(--resolution 1920x1080)
        if [[ $(uname) == Linux ]]; then display+=(--rendering-method forward_plus --rendering-driver vulkan); fi
        args+=(--capture)
        expected+=(--require-text 'MP-PUB room capture ')
    fi
    if [[ $mode == lan-check || $packed == 1 ]]; then
        # Use the same untrusted-folder path as a pilot on another machine.
        export OPENRC_MP_INVITATION="$work/pilot$pilot"
        printf '%s\n%s\n' "$address" "$target" >"$OPENRC_MP_INVITATION/endpoint"
        if [[ $packed == 1 ]]; then
            if [[ $mode == room ]]; then
                expected=(--require-text "MP-PUB field pilot=$pilot " --require-text "MP-PUB field return ok=true pilot=$pilot")
                if [[ $(uname) == Linux ]]; then
                    expected+=(--require-text "MP-PUB packaged replay pilot=$pilot ")
                fi
            fi
            python3 tools/godot/run_checked.py --timeout "$timeout" --label "mp-field-$pilot" \
                ${expected[@]+"${expected[@]}"} -- "$work/runtime/godot" --audio-driver Dummy "${display[@]}" -- \
                "--pilot=$pilot" ${args[@]+"${args[@]}"}
            return
        fi
        script="$work/room_runner.gd"
    else
        args+=("--port=$target" "--address=$address")
    fi
    # Bash 3.2 with nounset needs the explicit expansion guard for empty arrays.
    OPENRC_MP_CHECK=$mode python3 tools/godot/run_checked.py --timeout "$timeout" --label "mp-pilot-$pilot" ${expected[@]+"${expected[@]}"} -- \
        "$OPENRC_GODOT" --path "$OPENRC_MP_APP" --audio-driver Dummy "${display[@]}" --script "$script" -- \
        "--pilot=$pilot" "${args[@]}" ${options[@]+"${options[@]}"}
}
run_pilot 1 &
pilot1=$!
if ! wait_for_room 'Admitted subject 1 '; then
    wait "$pilot1" || true
    exit 1
fi
sleep 1.6
status=0
run_pilot 2 || status=1
wait "$pilot1" || status=1
if [[ $mode == churn && $status == 0 ]]; then
    [[ -s $work/pilot1/pilot-1.orfl ]] || { echo "Missing private continuous-flight log" >&2; exit 1; }
fi
if [[ $impaired == 1 && $status == 0 ]]; then
    kill "$bridge"
    wait "$bridge"
    bridge=
    cat "$work/links.log"
    if [[ -n ${OPENRC_MP_PASSES:-} ]]; then
        (cd "$work" && python3 "$fixture" series "$mode" "$OPENRC_MP_PASSES" ${save_path:+"$save_path"})
    else
        (cd "$work" && python3 "$fixture" grade "$mode" ${save_path:+"$save_path"})
    fi
fi
exit "$status"
