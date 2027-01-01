---
name: openrc-debug
description: Fly an aircraft in the running OpenRC game with stick inputs, or use the debug bridge for live UI, screenshots, profiling and bug reproduction.
---

# Drive the running app

Check [host limits and turns](../../../docs/tools/test-hosts.md#parallel-work-and-turns) before launching.
Managed debug sessions are [exclusive](../../../tools/testqueue/README.md#jobs-and-session-ownership), even headless. If `sim_launch` returns `ready: false`, follow `sim_session_status` until ready. Leave other agents' sessions alone.
Use the returned `OPENRC_TESTQUEUE_HANDLE` for every CLI control; MCP retains its own.

For a standalone Bash session, start at the repository root. Set `D="python3 tools/debug/debugctl.py"` and run `$D launch --headless` for logic checks or `$D launch` for pictures. Use the printed `OPENRC_DEBUG_BRIDGE` prefix on **every** subsequent command, including `$D stop`. The last launch may belong to another agent.

| Goal | Start here |
| --- | --- |
| Live app | `$D look` for controls, `$D catalog` before `setup` or `fly`, `$D state` and `$D logs --summary` for diagnosis |
| MCP | [Typed controls](../../../tools/debug/README.md#agents-and-mcp-pt1h-r11) return a snapshot or acknowledgement. Check state after a partial result. |
| Reproduction | `$D run repro.txt --fail-on-error` or [smoke and soak tests](../../../tools/debug/README.md#hunting-stutter-leaks-and-bugs-pt1h-r8) |
| Hitches or leaks | `$D frames`, [session watch](../../../tools/debug/README.md#automatic-session-watch-pt1h-r15-s2), `$D objects baseline=true` then `$D objects diff=true` |
| Physics or GPU | [Watchpoints, rewind, profiling and captures](../../../tools/debug/README.md#i-want-to). Missing or stale GPU timings cannot qualify performance. Use [flight logs](../../../docs/FLIGHT-LOGGING.md) for exact replay. |

Collect evidence, stop only your own session and confirm cleanup.

Traps that cost time:

- **Sticks return at once.** `for_s` is simulated time. A second `sticks` command replaces the first, so sleep or use `step` between them. Run `sticks release=true` before `restart`, or the held input flies the next flight into the ground.
- **Cars, boats, floatplanes, the glider, the drone and the blimp** start with `setup vehicle=<id>` and then `press path=AppRoot/Home/HomeRail/PrimaryActions/Fly`. They live in `app.ground_vehicle`, not `app.flight`, and wait for a key: Space for boats and floatplanes, "Drive" for cars. `home` leaves any of them.
- **Wait for the load to end**, not for the object: `wait until="app.ground_vehicle != null and not app._loading_active"`. On Home, wait for `not app.home_build_pending`.
- **`frames reset=true` before the action**, and read `frames` once after it. `timeline --hitch` needs a session started with `--verbose`.

## Fly a fixed-wing aircraft

Launch with graphics enabled for screenshots of the same flight. Exact replay checks physics and cannot recreate the camera view.

1. From Home, check `catalog`. For a Gasser runway start, run `fly aircraft=big-gasser-123 start=runway`, then `pause` and `state fresh=true`. Check aircraft, tick, holds and `flight.physics_backend.backend`.
2. Check `eval expr='flight.session.effective_rate_profile()'` before recording. For a Full rates test, use `eval expr='flight.session.select_rate_profile("full")'` and verify the effective profile again.
3. To log the flight, run `record action=start` before the first input and keep the returned path. Mark manoeuvres with `record action=mark label=roll`.
4. Send all four targets together, as in `sticks roll=0 pitch=0.05 yaw=0 throttle=0.6`. Omitted axes stay held. Positive pitch pulls back. Throttle ramps toward its target. A connected radio or gamepad takes priority, so check the reply for a warning.
5. Use `step ticks=24` for 0.1 s. Read the returned commands, attitude, body rates and position before choosing the next input. Shorten steps near roll stops and touchdown. If interrupted, check the actual tick before retrying.
6. Release with `sticks release=true`. Finish any log with `record action=stop` and [verify exact replay](../../../docs/FLIGHT-LOGGING.md#export-inspect-and-replay). Report [stepped flight](../../../tools/debug/README.md#how-it-works-and-limits) separately from continuous pilot testing.

## Check a fixed-wing skin in game

Use an isolated profile. Check `catalog`, then select **Variants** and **Change skin** where available. A saved favorite can differ from the requested paint. After each selection, wait for the preview and check the visible material.

Close the picker. For registry paints, run these bridge commands in order. Compare the requested aircraft and paint IDs with the loaded IDs in Home and flight. Leave `fly` free of overrides to test the handoff.

```text
wait until='app.home_scene.preview_state() == "ready"'
eval expr='[app.home.selected_id(), app.home.livery_id, app.home_scene.airplane.aircraft_id, app.home_scene.airplane.root.get_meta("vehicle_paint")]'
fly
pause
eval expr='[app.flight.aircraft_id, app.flight.livery, app.flight._airplane.root.get_meta("vehicle_paint")]'
step ticks=48
```

- Compare the `pause` and `step` ticks. Check backend, faults and logs. A reference fallback can verify visuals but cannot establish native performance.
- Check `window` for viewport size. Record GPU, scene, weather, camera and detail settings. Pair a distant view with `view name=closeup` and orbit both sides and the underside. Click the [first-flight hint](../../../app/ui/first_flight_hint.gd) if it covers the model. Paused time does not expire it.
- Daylight and calm wind can still leave the aircraft under heavy cloud. Select a clear sky in the weather dialog and verify `app.flight.sky_config.preset` for matched paint reviews. Keep sky, camera and time fixed while comparing tiers.
- Return with `home`, then `wait until='app.home_build_pending == false and app.screens.is_top("home")'`. Repeat the preview wait and Home query. Include a non-base variant, shader → default and a cached choice. For a full audit, track each requested variant and paint ID, including the empty default ID.

For repeat selection checks, record the aircraft and paint ID after each preview settles. Before stopping, inspect the [public preparation snapshot](../../../app/app_root.gd) and pending preview work. The preview can be ready while the flight scene loads. An unfocused window can skip preparation entirely, so the private worker may be null.

```text
eval expr='app.home_flight_preparation'
wait until='not app.home_flight_preparation.scene_active and (not app.home_flight_preparation.trim_active or app.home_flight_preparation.get("trim_ready", false))'
```

Check whether a focus-loss pause menu obscures the wing. For a clean capture, hide a visible `app.pause_menu` layer only while taking the screenshot, then restore it. Keep the simulation paused. On a shutdown warning, repeat with `--verbose` and a known finish under the same sequence. Distinguish a successful selection from a clean exit. A generic `RefCounted` warning alone does not identify its owner.

Inspect saved images before closing the session. Keep galleries outside Git. Report studio renders, game captures and headless checks separately.

## Sprint 460

Choose Hangar → Boats → OpenRC Sprint 460. Toggle the Club lake condition on the launch page and press Launch, then wait for `app.ground_vehicle` and its `session`. Verify `vehicle_id` is `openrc-speedboat-460`. Read `session.sim.model.identity.hull`, `session.sim.tick`, `session.armed`, `session.paused` and the optional `session.course` on that activity. Follow the [boat keys](../../../docs/plans/rc-speedboat.md#first-run). Release held keys before retrieving or replaying. Check that focus loss disarms and pauses. Run `test_boat_home.gd` for the field, plant materials and return path. Check `test_mp_home.gd` for the single-player boundary. Compare the [automated oval](../../../tools/godtest/README.md#sprint-460) with a manual slalom and retrieval.

For a [boat incident](../../../docs/research/rc-speedboat/audit.md#shore-buoy-and-capsize-review), log the first accepted event and inspect the full 360-tick response. Check that the propeller cannot push the hull through a returning buoy. Wait for the automatic pause before comparing F and L. Verify that R preserves live damage and charge during playback, N repairs and U starts disarmed practice after a capsize when the prompt appears. Use `test_boat_activity.gd` for the seeded approaches and inverted fixture.
