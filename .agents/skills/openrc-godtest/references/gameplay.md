# Gameplay and frame pacing across devices

Start with [host selection and turns](../../../../docs/tools/test-hosts.md). Check availability every time. A machine name in a previous report does not reserve a turn. Check the fleet and running jobs, then keep the ticket or standalone session handle. Split independent routes across machines. Serialize cases on a timed device, including transfers, imports and other GPU work. Keep each before/after pair on one physical machine.

## Select a device

| Device | Run and verify |
| --- | --- |
| Ángela | First choice for a visible M1 run (`openrc-m1-angela`). Use an isolated workspace and honor the Mac pool lock. Check AC, available disk, the unlocked desktop and focus. A locked screen still permits approved headless checks. |
| Ángel | Owner's Mac (`openrc-m1-angel`). Confirm the owner authorized the job and its screen use. Give an estimate including setup. Keep the editor, display configuration and player data intact. Use a separate workspace. The thermal modification can affect sustained results. |
| Uranio | Follow the private GPU guest runbook through the [Linux route](../../../../docs/tools/linux-ssh.md). Verify the guest and RTX 3060 Ti, exclusive turn, service state, thermal guard, VRAM and RAM. Use a private GPU compositor and verify the Godot adapter. Restore only the session and guest state you own. |
| Primis | Use the [Intel test guest](../../../../docs/tools/primis-testlab.md) for admitted 1080p low-end coverage. Verify the active renderer and hardware adapter. A rendered script check alone cannot qualify gameplay FPS. |
| DEVIL | Use the [managed Windows adapter](../../../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission) for RTX 3090 runs. Keep bulk on the designated scratch volume under the current host rules. |
| Megatrón | Short functional smoke or focused checked scripts only. Leave benchmarking, large imports and stress campaigns to the other hosts. |

Follow the [Mac setup and measurement guide](../../../../docs/tools/macos-m1.md). Use the pinned engine and the same sources, imports and scene settings. On the authorized Mac, inspect the actual desktop before choosing a borderless size. Record panel pixels, window pixels, logical viewport and render scale separately. A 2560×1600 panel can report a 2880×1800 window. Repeat a size mismatch or focus loss without disabling validation. Keep the Mac awake only for the command, for example with `caffeinate -dis`. Check `pmset -g therm` before and after. Leave space for the immutable source snapshot and each private launch copy.

For Mac trucks, check the backend in the session receipt even if the route passes. A source checkout can use the verified [Apple Silicon ground extension](../../../../research/rc-monster-truck/native/README.md#apple-silicon-source-builds). Build and check it before freezing a fresh snapshot. Confirm `rcv_native_steps` actually ran and the new report says `native`. Keep source and packaged results separate. In a universal release, preserve the adjacent bundle receipt and expect native ground physics on arm64. Check the signed library hash. Intel Macs and missing or mismatched receipts use the reference evaluator.

## Choose real maneuvers

These examples use the standalone launcher from the repository root with its directory on PATH. On an enrolled host, use the supported adapter and let it own the snapshot, engine and output. Check the [current scenarios and limits](../../../../tools/godtest/README.md#commands), preview each command with `--dry-run`, then run it. A dry run only validates the request.

```sh
godtest campaign drone-hover helicopter-hover
godtest run drone-hover --camera pilot --sample-s 12
godtest campaign bisonte-drive sendero-drive nitro-drive --sample-s 6
godtest campaign bisonte-ramp bisonte-ramp-full
godtest campaign sprint-oval sprint-waves --camera chase --sample-s 8
godtest campaign blimp-cruise blimp-turn
godtest run ugly-standard --phase roll
godtest run ugly-standard --phase large_loop
```

- Compare FPV and pilot hover on the quad. Keep the rotor routes calm and clear in daytime at Club Field. The helicopter supports pilot view. Record arming, climb, drift, clearance and the continuous hold. Expect reference physics on the quad.
- Compare truck entry speed, surface, braking distance, upright tire contact and stop duration. Separate the two ramp speeds. Check airborne and landing ticks, impact, actual damage and any disable reason. Read `pilot.maneuver` on the `car_drive` phase of `runtime.json`. Subtract the launch tick from the landing tick and divide by 240 for air time. Check `car_damage` in `events.jsonl` even on PASS. A truck can finish with reduced drive power. On the stock eastern bend, entry is near 46.8 m north and 12 m east. The stop is near 39.6 m north and 19.2 m east. Verify at least two independent trajectory samples in the final hold. If the sampler missed the stop, rerun with adequate sampling and retain the failed receipt.
- Compare [Sprint 460 and both Manta 720 drives](../../../../tools/godtest/README.md#club-boats) in calm water and waves. Inspect `boat_oval`, gates, speed and charge or fuel. Hold the [paint](../../../../tools/godtest/README.md#boat-paints) constant when comparing effects. Repeat the same bend with `OPENRC_BOAT_EFFECTS=0` and a separate `OPENRC_BOAT_REFERENCE=1` run. Check the recorded hull each time. Inspect shore, chase and onboard cameras separately. Use the [offline driver](../../../../research/rc-speedboat/README.md#exercise) for complete laps.
- Check blimp outbound distance, clearance, turn and return distance against the pilot events. Use the stock Stik for the automatic roll and loop. Inspect the full manifest for setup and exit phases. For example, `--phase large_loop` includes the preceding roll and recovery in a continuous flight.
- For 1080p NVIDIA timing add `--window-mode borderless --resolution 1920x1080 --rendering-method forward_plus --rendering-driver vulkan --max-fps 60 --vsync-mode disabled --resources`. For M1 use the verified window size, `--window-mode borderless --rendering-method mobile --rendering-driver metal --resources`. Record the advertised and actual cap, scene detail, sky, RC track and backend. Keep overrides specific to each vehicle family.

## Deliberate impacts and resets

Check `godtest list --brief` before promising a crash route. When the catalog lacks one, keep the automatic control run and use a separate [debug bridge session](../../openrc-debug/SKILL.md) with a disposable profile. Check the live controls and selected model. Drive through player inputs, without writing physics state. Start a frame capture before the maneuver, hold a bounded stick or drive command, then release it explicitly before restart. A crash can preserve held inputs. Record the last healthy tick, contact or damage event, crash or disable reason, and state after reset and return to Home. Verify that time advances again. A stopped trajectory, a contact and a process crash have different meanings. Report any missing coverage.

With the bridge pinned to your own launch, select one route from Home. Wait for `app.ground_vehicle != null and app.ground_vehicle.session != null` and check `state`. This activity slot also holds the quad, blimp and boat. For the boat use [its own controls](../../../../docs/plans/rc-speedboat.md#first-run) and resume disarmed with P. Call `handle_action` with `["resume"]` on the activity only when ready and paused. Use `key name=W action=press` and a matching `action=release` for held keys. Log ticks and position between inputs. Wall-clock holds vary with load.

| AppRoot method and arguments | Keyboard exercise with default bindings |
| --- | --- |
| `start_multirotor` with `["openrc-fpv5-x1"]` | On the pad, arm with E at low throttle. Verify the current mode before toggling M for Acro. Climb with W, roll with Right and lower throttle with S. Releasing W alone leaves integrated throttle. For a power-off drop, disarm while airborne. Check the crash tick separately from the end of the aftermath. Press R, check the latch, rearm and lift off. |
| `start_airship` with `[]` | Use Down and W to climb. Release Down and pulse D to yaw. Hold Up to vector into the ground and read the envelope impact speed. After R, check for the low-throttle resume prompt. |
| `start_ground_vehicle` with `["mt8-bisonte"]` | On the runway, accelerate with W, pulse D after reaching about 6 m/s and brake with Space. Repeat straight ahead past 50 m east. Read `session.telemetry_snapshot().damage` and `airborne`. R can return to the garage with a nonzero tick. Verify damage resets and driving resumes. |

## Separate hitches from test overhead

1. Inspect startup, selection, flight entry, active play, pause, lighting and Home separately. Compare the time to the Home ready event with the worst interval **after** that event. Background preview work can start after the menu appears. Check pause tick and state invariants.
2. Retain a cold run and repeat the original after the patched run with the same manifest, device and input snapshot for that original. A first Metal launch and a first camera cut may compile pipelines. Keep image capture outside timing comparisons. Record actual frame counts, P99, maximum, relative stutters and intervals above 50 ms. A partial hardware monitor limits qualification even with a valid frame stream.
3. For a location-specific truck hitch, replay a tick-indexed control sequence through the activity’s `scripted_controls`. Check the actual native backend, contact batch counts and omitted scenery wall totals at those ticks. Compare full state and telemetry bytes before and after a performance change. Keep the warning and collision budget observable.
4. Use [frame analysis](../../../../tools/godtest/README.md#callback-fps-and-stutters) to align spikes with phase and event timestamps. For a roughly one-second pattern, compare late process time with progress publication and log flush timings in `runtime.json` when present. Test recording can introduce its own hitch. Verify ordered trajectory rows and paired phase events after changing recording.
5. Check engine errors, direct exit status, forced termination and ObjectDB warnings even after PASS. Repeat with verbose logging separately. Verify the backend receipt and imported asset identities before diagnosing simulation or texture regressions.
6. Save reports, logs, requested manifests, raw streams and checksums outside Git. Keep failed attempts distinct. Exclude bridge credentials and player profiles. Follow [cleanup](../../openrc-cleanup/SKILL.md) after verifying custody and shutdown. Removing a snapshot prevents exact reuse until it is recreated.
