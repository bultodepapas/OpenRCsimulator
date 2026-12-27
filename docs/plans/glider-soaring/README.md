# Glider implementation handoff — start here

Try the three solo lessons or the [experimental AI tow](#fly-the-experimental-ai-tow). The [master plan](../glider-soaring.md) owns scope and status. Its [source audit](../glider-soaring.md#3-what-exists-and-what-this-project-must-add) supersedes November implementation assumptions. The [implementation status](../glider-soaring.md#7-delivery-sequence-and-canonical-step-status) lists completed checks and outstanding qualification.

## Fly the trainer

Open **Home → Hangar → Airplanes → Soaring Trainer** and choose **Fly**. This experimental 1.8 m glider uses the keyboard and a dedicated flat grass field. Each lesson supplies its weather and start. The last powered airplane and its start remain saved separately. The [lesson scene](../../../app/vehicles/glider/glider_scene.gd) uses a fixed-wing session and the [Blender trainer](../../../assets/aircraft/glider-trainer/README.md). It opens paused at 30 m and 10 m/s in calm air.

For a direct launch, run the [command-line wrapper](../../../research/glider-soaring/play.gd) from an imported checkout on a [suitable graphics host](../../tools/test-hosts.md).

```sh
OPENRC_TELEMETRY_DISABLE=1 "$(app/get-godot.sh)" --path app \
  --script "$PWD/research/glider-soaring/play.gd"
```

While paused, press **1**, **2** or **3** to select a solo lesson. Switching between solo lessons closes an active log and starts a fresh session.

| Key | Lesson | What to try |
| --- | --- | --- |
| **1** | Calm glide | Press **Space** to start a trimmed descent. Keep the wings level for a belly landing. |
| **2** | Hand launch | Center the controls. **Space** starts a three-second countdown. Press it again to cancel. The throw starts an automatic recording. In this simulation a short **Down** tap near 0.45 m can soften touchdown. A hands-off throw can result in a contact incident. |
| **3** | Wide first lift | Start at 80 m and 8.5 m/s, heading east toward a drifting thermal. Try rolling into a 35° turn after about 1.4 s. Use the climb reading and core bearing to circle in lift. Return toward **Home**, the ground point below the start. The cell fades over the remaining 300 seconds. |

Append `-- --hand` or `-- --thermal` to open that lesson directly. After release **Space** pauses and resumes. Use **Left/Right** to roll, **Down** to pull up, **Up** to push over and **A/D** for rudder. **C** switches between inspection and pilot views. **R** resets the selected lesson and returns a hand launch to the held state. **L** starts or stops an [ORFL recording](../../FLIGHT-LOGGING.md) and **Esc** returns to Home or exits the command-line session. Losing focus pauses flight and cancels a throw countdown. Belly contact describes the current supporting points. A banked touchdown can trigger a contact incident. Wait for the [flight detector](../../../app/statistics/detector.gd) to confirm a controlled full stop. The summary shows airborne time and peak airspeed when available. Reset clears the summary. The scene never saves player statistics.

The lift aid shows the simulated position of the core. The climb reading is the aircraft’s vertical speed over ground with a 0.4 s filter and a 0.5 s warmup. It includes changes from pitching and airspeed. It does not estimate the strength of the thermal. Reset restores the same weather epoch and clears the filter.

Home requests an installed C++ stage. The command-line wrapper defaults to GDScript and accepts `-- --native` for the same request. The fixed-wing session uses reference RK4 with either stage. The HUD shows the actual backend and the console gives any fallback reason.

For a headless scene check use the [checked runner](../../tools/shared.md#one-godot-script) with the absolute script path and `-- --smoke`. Use `-- --smoke-landing` for a banked approach, reset, supported stop and debrief. Use `-- --smoke-lessons` for cancellation, release, switching and reset. Run [test_hand_landing.gd](../../../research/glider-soaring/test_hand_landing.gd) and [test_thermal.gd](../../../research/glider-soaring/test_thermal.gd) separately through the same runner without extra arguments. For the longer turn comparison, append `-- --turn` to the thermal test. Run `python3 research/glider-soaring/build_trainer.py --check` after changes to the geometry or generator.

After [installing the native kernel](../../../research/native-kernel/README.md), run [test_glider_installed.gd](../../../research/native-kernel/test_glider_installed.gd) through the checked runner. It refuses fallback and compares 1,200 ticks with reference flights. [test_glider_home.gd](../../../app/tests/test_glider_home.gd) also covers the fallback-capable Home path. The [calibration workflow](../../../research/glider-soaring/calibration/README.md) accepts measured observations when available. The [paired flight checks](../../../research/glider-soaring/tow/README.md#airborne-flight-cards) exercise the separate tow activity.

## Fly the experimental Minuet 42

Use the [Minuet GLB](../../../assets/aircraft/minuet-e/README.md) with its original pivot names. This [research launcher](../../../research/glider-soaring/minuet_play.gd) loads it by absolute path. The Minuet has no Hangar entry. Use the same field, views, pause, log, reset and flight controls as the trainer. Choose the exercise at launch. Keys **1** through **3** are disabled.

```sh
OPENRC_TELEMETRY_DISABLE=1 "$(app/get-godot.sh)" --path app \
  --script "$PWD/research/glider-soaring/minuet_play.gd" -- \
  --model="/absolute/path/to/Minuet-42.glb"
```

- The default start is level at 80 m and 12 m/s. Use **W/S** to increase or decrease throttle. Ease the nose down as power falls and watch the shaft coast to rest. The HUD shows duty, rpm, loaded voltage, pack current, terminal power and charge.
- Append `--thermal` to start at 10 m/s with the motor disabled and blades folded. Start rolling toward a 35° bank immediately. Pull progressively to hold speed in the turn. Reset or relaunch in still air for powered flight.
- Append `--native` to request the installed C++ stage and check the displayed backend. The checked headless `--smoke` run requires native selection when requested.

This airborne experiment ends at impact. Propeller parking and folding are visual states. The [calibration record](../../../research/glider-soaring/calibration/2026-12-27-soaring.md) describes assumptions, performance and limitations.

## Fly the experimental AI tow

Select **Soaring Trainer** in Hangar, then open the **Flight** tab. Choose **Add AI aerotow** and press **Fly**. The card starts in calm air. Select the wind row to switch to light southeasterly wind. Expand the card and choose **Remove** to return to a solo start. Home remembers this choice separately from powered aircraft settings.

You can also switch from a paused, intact solo lesson. Stop any solo recording and press **4** for calm air or **5** for light wind. The Trainer flies behind the Turbo Lumber. The Minuet research launcher pairs it with the electric Stik 6S and keeps the Minuet motor off throughout. Either launcher accepts `--tow` after the argument separator, optionally with `--breeze`. Keep the Minuet model argument. Use `--tow --smoke` for a checked scene test.

1. Start already airborne at 40 m. Press **Space** to fly. Use **C** for a close view looking along the line, or switch back to the pilot on the ground.
2. Fly the glider with the solo flight keys. Make small corrections. Follow the broad left turn instead of cutting across it. The HUD shows local true airspeed, hook tension and loss of tension.
3. Press **J** once while flying to release at any time. The HUD prompts at 18 s. The tug releases at 24 s if still connected, or earlier if the pair exceeds a trial limit. Keep flying the glider while the tug circles.
4. The exercise pauses at the 3 m height boundary or a separation limit. There is no landing score. **R** resets both aircraft. Pause and press **4** to restore the untouched solo lesson. **Esc** leaves the scene.

**L** before the first step starts a separate `user://flight_logs/tow-*.ortow` recording. Press **L** again to finish it. Reset, exercise completion and exit also close the tape. The [flight cards](../../../research/glider-soaring/tow/README.md#airborne-flight-cards) explain replay and the estimated installation. See the [mission design](10-ai-aerotow.md) for the remaining qualification and runway work.

## Initial work packages

| Work | First reviewable change | Handoff |
| --- | --- | --- |
| WP-01 · AS, physics and NK | Capture the powered baseline. Add a generated, nonselectable absence fixture and contradictory cases. Extend the [installation contract](06-interface-contracts.md#first-installation), then the reference and [native paths](06-interface-contracts.md#native-execution). | M0 cases of SC-01 and SC-22. Preserve the powered fleet and exclude invalid starts. |
| WP-02 + WP-14 · aircraft and flight test | Prepare the installation sheet, inventory, support geometry, control throws, estimates and file rights. | SG-02A closes M0 with WP-01. Measured validation can continue independently. |
| WP-16 · aircraft art and AS | Start the [Blender phase](09-blender-modeling.md) from that geometry sheet. Build and bind the pure nose, wing, four moving surfaces and belly. | M0B accepts the reproducible imported model under SC-21. |
| WP-03 · session, physics, input and FL | Test descending trim and reset against M0 while art proceeds. Integrate the M0B asset for the playable loop. | M1a requires integrated SC-01/02/03, SC-21…23, controls, landing and incident cases, restart and exact replay. |
| WP-04/05 + WP-06 · SF, physics and FL | Independently build the [synthetic pair](06-interface-contracts.md#first-pair-experiment). Use the analytic line fixture before aircraft aerodynamics. | M2a selects the representation and event policy. Prove both replay modes on the fixture before integrating controllers. |

After M1a, hand launch and a finite thermal exercise can proceed independently. Require the installation, exclusion, controller and recording gates before qualifying interactive tow for distribution. Apply WP-15 to every distributed candidate. The [dependency map](05-implementation-packets.md#dependency-map) lists all prerequisites. Packet numbers identify work, not execution order.

## Read by responsibility

| Role / decision | Start with | Work and evidence |
| --- | --- | --- |
| Technical lead / scope | [Current audit](../glider-soaring.md#3-what-exists-and-what-this-project-must-add), [November audit](https://github.com/bultodepapas/OpenRCsimulator/blob/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059/docs/research/glider-soaring/2026-11-15-plan-audit.md) | Assign packets; keep implementation, physical claims and release scope distinct |
| AS / aircraft / assets | [Aircraft and weather](03-aircraft-and-weather.md), [absence contract](06-interface-contracts.md#2-proposed-admission-and-absent-propulsion-semantics) | WP-01/02/14; SC-01/03; build, parameter and per-file provenance cards |
| Aircraft art / rendering | [Blender modeling](09-blender-modeling.md), [model receipt](08-data-and-evidence-kit.md#blender-model-receipt) | WP-16 and WP-09 for the installed hooks, SC-21 |
| Native kernel / physics | [Native execution](06-interface-contracts.md#native-execution), [backend policy](../../STACK.md#native-backend-policy) | WP-01/03/04/05/15, SC-22/23 |
| SF / physics / GP/CR | [Physics and tow](02-physics-and-tow.md), [interface contracts](06-interface-contracts.md) | WP-04/05/09/12; SC-05…10/14/17/18; solver, state, event and clearance receipts |
| AFC / session / input | [Launch and control](01-launch-and-control.md), [action contract](06-interface-contracts.md#5-arbitration-and-action-results) | WP-03/07/10/11; SC-02/04/10…12/17/19; role, timing, fallback and device proof |
| M5 / scenarios / HUD | [Weather recipes](03-aircraft-and-weather.md), [acceptance gates](04-acceptance-and-delivery.md) | WP-08; SC-15/16; complete field/epoch, instrument and task-feasibility evidence |
| FL / UI-FS | [Record/replay contract](06-interface-contracts.md#7-checkpoint-tapes-and-replay), [acceptance](04-acceptance-and-delivery.md#7-recording-telemetry-and-debrief-schema) | WP-03/06/13; SC-03/08…13/17/20; complete accepted outcomes and honest replay domains |
| QA / flight test / release | [Scenario cards](07-acceptance-scenarios.md), [evidence kit](08-data-and-evidence-kit.md) | Applicable positive/negative cases and claim receipts; WP-14/15 with actual owners |

## Document map

Use the [packets](05-implementation-packets.md) to assign work, [interface contracts](06-interface-contracts.md) to implement it, [scenarios](07-acceptance-scenarios.md) to test it and [evidence kit](08-data-and-evidence-kit.md) to report what passed. The [Blender phase](09-blender-modeling.md) owns model delivery.

The [24-investigation index](https://github.com/bultodepapas/OpenRCsimulator/blob/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059/docs/research/glider-soaring/2026-11-15-investigations.md) links primary evidence and proposed discriminating experiments across aerodynamics, towing, weather and delivery. The [source review](https://github.com/bultodepapas/OpenRCsimulator/blob/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059/docs/research/glider-soaring/2026-11-15-source-review.md) records the earlier repository inspection; the [audit](https://github.com/bultodepapas/OpenRCsimulator/blob/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059/docs/research/glider-soaring/2026-11-15-plan-audit.md) records corrected planning gaps and the senior integration pass. Keep new implementation decisions in the existing project decision process and SG evidence in its owning paths.

## Contract boundaries to settle first

AS must admit absence through identity, generated data, runtime observations and consumers; an empty propulsion object is insufficient. SF/session must demonstrate one same-stage pair transaction, both-body validation/projection and complete rejection/restore. External checkpoint serialization alone does not make controllers, intent queues or RNG transactional.

Test the [proposed release timeline](06-interface-contracts.md#6-timing-events-and-failure-boundaries) between guidance updates and version it with SF/AFC/input/FL. Define request/result identity and mechanical opening independently of ownership. The ordinary pair publication fault path needs its own proof; the existing guarded reset/restore path is only a precedent. Final-command physics replay requires timed external interventions and a declared comparison projection; full decision replay also regenerates controller and arbiter state.

Every packet needs a successful supported case and its discriminating refusal/fault cases. Select numerical tolerances before judging results. Use the [existing tool index](../../tools/README.md) and repository queue/owner rules for execution; this handoff introduces no glider-specific CLI or mandatory third-party solver.

Accept narrower, explicitly described experimental results when their applicable gates pass. Physical fidelity, device support, usable exercises and learning-effect claims each need their own evidence. Preserve failures and omissions in the release receipt; do not promote a synthetic oracle, exact replay, mocked radio or plausible rendered scene into a different kind of proof.
