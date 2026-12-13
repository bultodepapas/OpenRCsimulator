# Universal toy parachute drop — implementation and qualification plan

**Workshop and Practice build on `feature/toy-parachute-drop` · December 13, 2026.** The [audit and numerical experiments](../research/toy-parachute-2026-12-12.md) cover the [reviewed branch](https://github.com/bultodepapas/OpenRCsimulator/commit/8842685bf1d26f4434dbc4eb59993e92d48eb83c) and relevant changes since its [base](https://github.com/bultodepapas/OpenRCsimulator/commit/21457b0754e059bc97b0b4c630202715439fbedf). The [playable reference flight](#playable-reference-flight--december-13-2026) covers seven player-selectable airplanes and three internal configurations. The remaining sections describe the broader target. TPD and TPD-N are provisional [track IDs](../TRACKS.md). [ROADMAP](../../ROADMAP.md) owns priority.

**Start with one daylight flight.** On an Ugly Stik, show one packed toy, open the hatch, release on a banked pass, let the canopy fill and find the same toy in the grass on the next circuit. Save mid-opening and reproduce the flight from that point. Prove the aircraft still flies the same command tape with the same backend. Expand to four slots, imports and night lighting after this works.

[Player stories](#player-stories) · [Tick contract](#51-state-and-release-lifecycle) · [Integration order](#integration-order) · [Test matrix](#9-test-and-evidence-matrix) · [Night lighting](#12-night-flight-autonomous-toy-lighting-and-optional-show-effects-tpd-n) · [45 new sources and three experiments](../research/toy-parachute-studies-2026-12-12.md)

## Playable reference flight · December 13, 2026

**Aircraft Workshop → Flight setup → Toy parachutes** lets you fit the bay for a trial. Use Club field with the RC track off.

1. Enable **Fit cargo bay for trials**. Choose one to four toys. Select a numbered swatch to set its diameter, primary color and alternate panel color. **Single color** keeps the alternate available for later editing. **Reset parachute** restores just the selected slot.
2. Use **Open hatch in preview** to inspect the packed rolls in release order. Switch on **Preview canopy** to orbit the selected toy and play, pause or restart its opening. Choose **Auto**, **Always on** or **Always off** for the whole load. This setting is independent of the airplane lights.
3. Choose **Airborne → Test fly**. The shutters start closed. Press **I** once per toy. With **Release all in sequence** selected, one press sends the whole load at quarter-second intervals. **R** reloads the bay. Return to the same editor to adjust the load. Starting another build or shrinking below the fit limit removes the bay. The load stays out of saves, recovery and ordinary Fly.

**Optional controller button.** Under **Controls → Buttons**, choose **Auxiliary → Release toy parachute**. From Home, enable **Show actions for all vehicles** to reveal the action. Assign a spare gamepad, joystick or USB radio button and save the profile. The flight guide shows the assigned button on equipped flights. No button is preassigned. A radio or raw joystick must send a release before its first press can count. A transmitter channel exposed only as an axis is unsupported.

![Underside of the four-roll bay with the shutters closed on the left and open on the right](../research/toy-parachute-bay.jpg)

*Geometry inspection, TPD-05.* Both poses use the project's [procedural bay](../../app/render/toy_parachute_pod.gd) and [preview assembly](../../app/render/toy_parachute_view.gd). Sample `setup_preview` at unit scale with the four [stock colors](../../app/accessories/parachute/toy_parachute_loadout.gd) and `preview_opening` at 0 and 1. Each pose has 13 mesh instances and 1,438 triangles. This original Blender 4.3.2 Cycles render uses those transformed vertices and colors with diagnostic lighting. In-game lighting still needs a rendered check.

![Small coral and amber, medium solid teal and large blue and cream toy parachutes at one scale](../research/toy-parachute-canopies.jpg)

*Canopy geometry, TPD-02c and TPD-05.* From left to right the diameters are 0.35, 0.55 and 0.80 m. Pass the sRGB pairs `ff5438/ffcb5a`, `00bfa6/00bfa6` and `4e64ed/fff1ce` through [Loadout.recipes](../../app/accessories/parachute/toy_parachute_loadout.gd) with lights off. Sample `setup_sample` and `present_sample` at tick 180, fully open. Each toy has 608 cloth triangles, 840 figure triangles and 16 line segments. Blender 4.3.2 Cycles uses an orthographic camera, aligned feet, curves along the extracted lines and an approximation of the cloth shader under studio lighting. Use this view to compare geometry and proportions. Check actual pixels in Godot separately.

| Selectable airplane | Bay size at stock scale | Minimum airframe scale for geometry |
| --- | ---: | ---: |
| Ugly Stick and Ugly Stick Electric 6S | 1.00× | 80% |
| Extra 300S and Turbo Lumber | 1.00× | 95% |
| F4U Corsair | 1.40× | 60% |
| P-51D Mustang | 1.20× | 90% |
| Vantage Jet | 1.25× | 80% |

The [mounts](../../app/accessories/parachute/toy_parachute_mount.gd) define geometric limits. Workshop compilation and start checks still decide which scales can fly. For example, use the Corsair at stock size. Three internal glow Stik configurations share the Stik seat. Extra 300 EP and Twin Porter lack clearance for this bay. The MoonRunner belly lands. There is no generic fallback for unknown aircraft, imports or other vehicle families.

**Home → Practice → Toy parachutes · Ugly Stik** starts a solo airborne pass over the Club. Leave the RC car circuit off. The flight uses your weather and time of day, keeps your usual aircraft and launch selections, and starts with three rolls. Press **I** once per toy. Hold the plane level for the first pass and turn back to find the folded cloth. **R** reloads the pod on restart. The aircraft lights switch remains independent.

For a night pass with four slots, run from the repository root with the pinned Godot 4.8-beta2 executable. The optional list gives the slot order. Omitting `--toy-batch` releases one toy per press.

```sh
godot --path app -- --start=airborne --toy-parachutes=small,medium,large,medium --toy-batch --toy-lights=auto --time-of-day=20:00 --rc_track=off
```

| Control or event | Current behavior |
| --- | --- |
| Bare `--toy-parachutes` | Small coral, medium indigo and large turquoise with cream stripes. A fourth slot adds gold. Choose 1–4 sizes from `small`, `medium`, `large`. |
| Release accepted at tick k | The two sliding shutters uncover a 73.9 mm aperture for a 70 mm roll at unit scale. The first toy separates at k + 48. A batch spaces departures by 60 ticks. The hatch takes 48 ticks to close. |
| Ground contact, pause or lost focus | A ground request cannot reserve a toy. A pause freezes flight, clears a pending press and schedules cancellation of any remaining batch on the next accepted tick. Toys already outside continue on resume. |
| Descent and landing | Packed for 36 ticks, then 144 ticks to inflate. Wind and density come from the installed flight field. First surface contact arrests inflation, followed by 96 ticks of collapse. A landed toy stays at that contact point until restart. Water has no subsequent drift. |
| `--toy-lights=auto`, `on` or `off` | Auto uses the aircraft night threshold. The steady locator, lantern and twin lenses use the existing aircraft lamp shader, local exposure and scene-light detail. The lantern illuminates its own cloth at supported detail. No additional scene lights or shadow slots are allocated. |

### Integration with the game

- The [Workshop controls](../../app/ui/workshop_parachutes.gd) and [preview](../../app/ui/workshop_preview.gd) share load and seat data with flight. [Trial preparation](../../app/workshop/trial.gd) validates and copies the selection separately from the aircraft identity. The original comparison model remains clean.
- [Practice entry](../../app/ui/home.gd) and [flight launch](../../app/app_root.gd) select the preset for this flight. [Main](../../app/main.gd) loads the accessory only on request. The physical I key uses the flight-only `toy_release` action. The regular Fly button leaves the pod off.
- [Reference session](../../app/accessories/parachute/toy_parachute_session.gd) prepares a detached replacement immediately before the inherited commit. A failed sample rejects both candidates before either public signal. Keep the narrow setup and commit overrides in sync with FlightSession and Simulation until a shared participant interface qualifies. The extension selects `gdscript_reference` explicitly. The production kernel, source pins and native receipts remain unchanged.
- [Outlet and batch binding](../../app/accessories/parachute/toy_parachute_flight.gd) uses the installed datum, the station of the next roll, accepted attitude and body rates. Each endpoint uses its own gear state during retraction. [Descent](../../app/accessories/parachute/toy_parachute.gd) integrates gravity and quadratic drag in float64 at 240 Hz. The [field adapter](../../app/accessories/parachute/toy_parachute_field.gd) reads the same turbulence interval and sweeps the payload probe over dry terrain, lake and bank.
- [Presentation](../../app/render/toy_parachute_drop.gd) interpolates accepted poses, resets interpolation on seek and keeps the counter off the flight controls. [Pod and toys](../../app/render/toy_parachute_view.gd) use [five geometry poses](../../app/render/toy_parachute_mesh.gd) with eight attached suspension lines, a helmeted figure, stitched gores and folded landing shapes. Mesh data is shared by diameter.
- The enabled session wraps its physics record in `openrc-toy-flight v1` and uses the existing [visual checkpoint](../../app/app_state/visual_checkpoint.gd) digest. A matching installation, scale, fabric, light setting, schedule and tick are required. Custom colors extend the checkpoint identity without changing standard-color records or the aircraft solver. Old center-outlet toy checkpoints cannot resume with the new per-roll recipe. The ordinary checkpoint format is unchanged. Flight recording shortcuts are unavailable in this preset.

### Verification and next gates

Linux headless checks used Godot 4.8-beta2 (`cafc17a19`) with the Club scenery merged through [85bba204](https://github.com/bultodepapas/OpenRCsimulator/commit/85bba2049f02943973a3b0300488a709632b2d65). The customization and button changes were tested headless on Linux from `2c416826` with the same engine, Club field, dummy audio and `OPENRC_SCENERY=off`. Run the [checked runner](../../tools/godot/run_checked.py) on each script after importing the project.

| Fixture | Evidence |
| --- | --- |
| [Law](../../app/tests/test_toy_parachute.gd) and [field](../../app/tests/test_toy_parachute_field.gd) | 88 + 38 checks of the schedule, numerical limits, rollback, air sampling, terrain and water sweeps. |
| [Session](../../app/tests/test_toy_parachute_session.gd) | 29 checks including a rotating outlet, runway and banked wingtip contact, cancellation, failed second separation with no tick publication and a 5 m pass through full inflation, touchdown and stable rest. |
| [Flight](../../app/tests/test_toy_parachute_flight.gd) | 40 checks including temporary detach, reattachment and immediate visual refresh after restore and restart. With seeded turbulence the aircraft kernel checkpoint matched an unequipped flight byte for byte through tick 110. A seek from tick 109 reproduced the second separation. A mismatched tick was refused. |
| [Geometry and light state](../../app/tests/test_toy_parachute_view.gd) | 178 checks including the shutter sweep, packed rolls, preview reuse and independent world poses. |
| [Practice launch](../../app/tests/test_toy_parachute_home.gd) and [Home](../../app/tests/test_ui_home.gd) | Eight checks from menu selection through one open canopy and its light state, plus keyboard and controller focus and 1080p Practice fit in nine languages. |
| [Mounts](../../app/tests/test_toy_parachute_mount.gd) and [fleet](../../app/tests/test_toy_parachute_fleet.gd) | 400 geometry checks including model datums and nominal unloaded wheel planes. All seven selectable builds accept a four-toy Workshop trial. Ten stock configurations exercise two releases each in seeded weather, at ticks 49 and 109. |
| [Workshop](../../app/tests/test_toy_parachute_workshop.gd) and [trial](../../app/tests/test_toy_parachute_trial.gd) | 44 Workshop checks and 50 trial checks. The Corsair carries a custom 0.80 m burgundy and cream canopy. The law receives the diameter, the shader receives both colors and restore refuses a different fabric. A stock Corsair and a 125% Ugly Stick each release three toys with one I press. Each separation matches the visible roll outlet within 0.1 mm. Both return to the same editor with their load selected. |
| [Controller routing](../../app/tests/test_toy_parachute_controls.gd) and [guide](../../app/tests/test_overlay_manager.gd) | 36 routing checks cover simulated button presses, held input across menus, device replacement, the first gamepad press and conflict handling. The 225-check overlay suite covers equipped-only prompts. Hardware qualification remains open. |

### Implementation audit and next work

The [original work packages](#8-work-packages-and-gates) remain the release criteria. The current branch supports trials with a cosmetic mount. The carrier receives no mass or drag feedback.

| Work | In this build | Next acceptance test |
| --- | --- | --- |
| TPD-01 and 02 | Seven selectable airplanes, authored mounts, per-slot size and fabric, load-wide lights, isolated animated preview and frozen Test fly data | Round-trip an equipped build and preserve a never-equipped build byte for byte. Keep unsupported imports blocked pending geometry evidence. |
| TPD-03 | Reference descent, transactional release, keyboard and optional device button | Prove physical radio behavior. For level AUX, require `auxiliary_request_valid()` before treating zero as OFF. Exclude toggle-edge sources and dual ownership with the button action. |
| TPD-04 | Enabled flights explicitly select GDScript reference physics | Port the four-slot batch to C++ behind the same commit boundary. Compare accepted ticks, contact, rollback and restore against the reference before backend admission. Measure allocations and p95/p99 cost. |
| TPD-05 and TPD-N | Procedural pod, opening and landing poses, individual colors and steady lights | Capture day and night flights on target renderers. Check seams, tiny distant silhouettes, gear travel, banked exits, slopes and GPU cost. Keep optional show effects separate. |
| TPD-06 | Ground and water contact, reset and paired checkpoints | Version the ORFL command tape and replay interrupted batches through touchdown. Keep the recorder unavailable on equipped flights until this passes. Stress repeated teardown. |
| TPD-07 and 08 | Field, fleet, input and UI fixtures plus [player instructions](../AIRCRAFT-WORKSHOP.md) | Verify device, accessibility, language layout, disabled-flight performance and packaging on the supported hosts. Record a release decision for each route. |

**Next implementation priority is TPD-02d.** [Store._load_from_directory](../../app/workshop/store.gd) tries the backup manifest when the current revision cannot load. An older client could recover an unequipped revision, then save over the equipped one. Test that downgrade before enabling writes.

1. Prototype **Save a copy** with a new ID for the first equipped revision of an existing build. Keep the old ID readable. Preserve v2 variants and v1 bundles byte for byte when never equipped. Reject unknown versions explicitly and distinguish them from recoverable damage.
2. Introduce a versioned optional record alongside the aircraft recipe. Pin mount, scale, ordered sizes and release mode separately from fabric and lighting. Retain inactive choices for editing and exclude them from flight. Revalidate the installed mount after compilation.
3. Update store validation, [bundle projection](../../app/workshop/bundle.gd), [draft recovery](../../app/workshop/draft_store.gd) and the [trial comparison baseline](../../app/workshop/trial.gd) together. Test save, reopen, undo, redo, duplicate, export, import, recovery and failed writes with one and four slots. Reject stale mount pins and unknown fields without replacing the last usable revision.

## 1. Product goal and scope

Fit a visible, removable belly pod to a supported fixed-wing build. Each of its one to four toys inherits the airplane's motion, unfolds, sways, drifts in the field's weather and settles on the local surface. Keep the airplane under normal pilot control throughout free flight. Leave the feature **off by default**. Disabled flights retain the existing aircraft and skip toy work after one guard.

Cover stock aircraft, scaled Workshop builds and compatible Creator imports through one installation contract. Keep qualification per installation. Defer other vehicle families, AI-operated drops, multiplayer, cloth simulation and aerodynamic coupling to the carrier. Exclude scoring, aiming help, scripted missions, emergency recovery and real equipment design.

## 2. User experience and feature contract

In [Workshop](../../app/ui/workshop.gd), put **Toy parachutes** under **Accessories** for this build. Start with capacity, appearance and release mode. Show a folded swatch for each slot, a plain-language reason for any clearance failure, and the actual assigned control or **Unbound**. Keep lighting and mount adjustment collapsed until requested. Allow orbit, preview and localized keyboard/gamepad navigation without touching a live flight.

| Setting | Proposed initial behavior |
|---|---|
| Enable capsule | Off for existing/default aircraft; explicit per-build opt-in |
| Capacity | Integer 1–4, default 3 when enabled |
| Size | Small / Medium / Large; nominal diameters 0.35 / 0.55 / 0.80 m, art/physics defaults subject to visual and flight tests |
| Per-chute color | Independent primary and optional alternate panel color; bright palette + custom picker; no texture imports needed |
| Pattern | Solid or alternating panels; optional rainbow preset if cheap |
| Release mode | One per press (default), or release all remaining sequentially |
| Capsule finish | Neutral white/gray, optional color; cosmetic only |
| Mount | Automatic by default; bounded fore/aft and vertical adjustment with preview and clearance warnings |
| Test preview | Open/close door and unfold a sample canopy using the isolated Workshop clock; never spawn into a live flight |

### Player stories

| Moment | What the pilot should see | How to review it |
| --- | --- | --- |
| My first club flight | I hold the switch on a pass. One hatch opens, one bundle leaves and the counter changes from 3/3 to 2/3. | Start in ground-pilot view, keep turning through release and hold for two seconds. Confirm one departure, uninterrupted inputs, no cut or forced zoom. |
| The one with the cream stripe | I choose dark teal and cream panels. I can recognize my toy when I fly back. | Follow one slot from swatch to packed band, open underside, collapsed fabric and replay. Check contrasting values in grayscale and stable panel order when two toys cross. |
| The late opener | My lowest pass ends with a crumpled bundle. The next pass gives it time to open. | Capture packed, partial and full openings with the same size. Contact arrests inflation at its actual fraction. No invented bounce or pop to full size. |
| Two different breezes | A pair separates in a thermal. The large canopy hangs above the trees while its smaller neighbor continues down. | Use a controlled updraft between their settling speeds. Repeat in uniform air. Remove the thermal and mirror the wind to check that separation follows the field. |
| Last light at the lake | I switch off my airplane's lamps and can still see my little lanterns. One comes to rest near the bank. | Verify the real first surface, independent power, collapse and steady locator with reduced flashes. Repeat in daylight with the kit absent. |

The first two stories draw on [club accounts and toy history](../research/toy-parachute-2026-12-12.md#inspiration). These are playtest scenarios. They add no mandatory mission, camera, sound bank or collectible system.

### Three art trials

Use the [club stories and design studies](../research/toy-parachute-studies-2026-12-12.md#round-1) to make one inexpensive identity test before commissioning new art. Keep the two existing pattern choices for the first build.

| Trial | What the pilot sees | What stays the same |
| --- | --- | --- |
| **August in Boyacá** · A01–03, A07 | A small coral, medium indigo and large turquoise canopy each open to reveal cream panels. Repeat the cream edge on the packed band and the folded skirt in the grass. Try the trio against a busy treeline, then in the last light above the lake. | Use existing colors and sizes. The palette is an original nod to Villa de Leyva's kite festival. No extra sky objects, festival assets or event mode. |
| **Dandelion** · A05 | From underneath, pale ribs fan out from a charcoal center. From far away only a warm disk and a darker rim remain. Compare this sketch against two broad colors in a slow pan. | A close-up material trial only. Drop the spokes as they become subpixel. The center is printed fabric with no vent or added lift. |
| **The club mascot** · A04 | A round-eared passenger with one crooked stitch peeks out, vanishes below the wing and sits beside the folded cloth. Compare it with the plain aviator after one circuit. | Fit both inside one payload envelope and triangle allowance. Keep mass, contact point, mounting and timing identical. Judge ears and stitching only at close range. |

Author the first trial as a fixture using ordinary recipe fields. Keep the second and third in art review until pilot preference and renderer cost justify a separately versioned appearance change. Do not extend the accepted recipe implicitly.

**Two views of the same breeze** · A06, A15. After TPD-02c, try an optional paused Workshop card with small and large open samples, the same horizon and a shared grid. First show them side by side at one second. Then step to each arrival and label both elapsed times. Use the [flat-plane fixture](../research/toy-parachute-studies-2026-12-12.md#experiment-1) with a common origin, label it illustrative and explain the longer drift in one line. “Both move east together. The larger canopy stays in the air longer.” Change one variable at a time. Use isolated preview data and manual steps, with no live wind writes, simulated inputs, new flight mode or landing prediction. Keep the two stills as developer fixtures if the comparison distracts from building the plane.

### Controls and feedback

- Add a flight-only press action `toy_release` to [ControllerActions](../../app/input/controller_actions.gd) and route keyboard and device input through [main](../../app/main.gd). Check the entire registry before picking a keyboard default. Leave P for resume and T for recording. Offer explicit reassignment. Never steal a switch or auto-map a radio channel. Hide unavailable prompts and enforce the installed capability again at the session.
- Wire the AUX ID, capability maps, optional actions, semantic conflicts, [profile](../../app/input/controller_profile.gd) and [RC input](../../app/input/rc_input.gd) together. A bound level switch needs valid OFF evidence before its next rising edge. Reuse calibrated hysteresis. Exclude [toggle_edge](../../app/input/smoke_aux.gd) from the level path because every second press toggles low. Reject simultaneous action/AUX ownership for the same function. A disconnected or unarmed zero cannot arm it.
- Latch a quick down/up between ticks once. Coalesce simultaneous sources into one intent per tick. Ignore echoes, held controls, busy and empty presses. Give brief **Opening**, **Empty** or **On ground** feedback near the opt-in count. On pause, lost focus, menu, device change or reconnect clear unconsumed live edges and require fresh neutral evidence. Freeze accepted motion on pause. For an interrupted pending batch use the explicit cancellation in §5.1. Workshop preview stays isolated.
- Display slots **1–4** from stable IDs **0–3**. Never renumber after a cancellation. Keep next-slot number distinct from remaining count. In Workshop pair each swatch with pattern and status. Make one localized status available to accessibility services per accepted departure, for example “Toy 2 released. Two remaining.” Suppress stale announcements on restore. Test four identical colors with grayscale, muted audio, keyboard and gamepad. For standard text target 4.5∶1 against its composited backing across cloud, water, grass and dusk. Use a local backing where required. Keep previews paused during focus changes. See [B13–15](../research/toy-parachute-studies-2026-12-12.md#round-2).
- **Optional sound study** · C14–15. After daylight qualification, audition a short close-range fabric rustle on the first accepted transition to fully open. Use [flight audio](../AUDIO-PLAN.md) with one distance law and one delivery ID. Skip a touchdown that preempts opening. Suppress audition playback on seek, restore, replay, duplicate delivery and stale generations. No second listener in the inset. Keep status intelligible in silence and add a localized equivalent for any new information. Discard the cue if it competes with the engine or radio feedback.

## 3. Verified architecture and integration boundaries

The [architecture](../STACK.md) pins Godot 4.8-beta2 and a 240 Hz float64 simulation. One [VehicleModel](../../app/sim/vehicle_model.gd) drives [Simulation](../../app/sim/simulation.gd). Keep the accessory in the [fixed-wing session](../../app/sim/flight_session.gd). Preserve the ABI 2 aircraft path, [native policy](../decisions/native-execution.md) and [native qualification gates](native-kernel-roadmap.md). Follow [ONE-4d publication](one-engine-observations.md) as it becomes available. The transaction below is a proposed extension.

### One accepted tick

1. **Capture.** Record generation, prior tick, run, branch revision and operation. Latch the command separately from the airplane's control vector. After the owner's pre-tick sample, keep the interval's immutable weather inputs. Never advance toys inside a stage callback.
2. **Prepare.** Both the native whole-tick path and the reference path reach `_commit_step`. Before its first write, let an optional generic participant declared by the installed model validate a detached candidate and prepare a bounded swap. Give the session the endpoint, pending contact/crash decision including native clear bookkeeping, interval aux and the accepted predecessor. The session owns all toy rules. Leave stage callbacks, endpoint policy and native eligibility intact. Do not wrap the native stage or add toy branches in the kernel.
3. **Reject or commit.** Guard against mutation, recursive step, reset and restore during preparation. Validate the whole batch before any swap. On failure discard scratch and use the existing fault/last-valid restoration route. Verify previous aircraft, aux, RNG, contact, door, count, events and queue, including what pause/fault observers see. Stage any session side effects that could otherwise survive a later refusal, particularly engine state on water contact. Check that native clear markers are applied just once. A fault clears pending live input. A controlled retry must explicitly resubmit the command. On success swap the validated buffers without allocation, signals or failure inside the commit, before `_remember_valid_state` and `events_located`. Extend restore and owner guards to cover the participant.
4. **Deliver.** Preserve legacy signal order. `_on_sim_stepped` finishes native, contact, failure and crash-pause work. Seal the session result once after those decisions, only for a real +1 advance. The writer and detached presenter consume that result once. Recheck generation and branch after reentrant delivery. A later observer or I/O failure reports the committed tick and affected sink. Never rewind a published aircraft to conceal a sink error.

**First blocking test.** Trace a passive participant in both paths before implementing the pod. Inject a nonfinite result into the scratch record for slot 3 while slot 0 is due. Validate inactive slot invariants too. Expect zero committed releases, no new log row, no event or light, intact prior accepted state and the normal fault diagnostics. Compare against a successful run with a simultaneous carrier crash. There the aircraft incident commits and pending releases cancel. If the common hook cannot preserve this distinction and native participation, stop integration at TPD-03d. Continue on detached fixtures while SF and ONE resolve the boundary.

### Existing owners

- Workshop UI currently exposes appearance, setup, lighting, smoke, audio and compare. [Descriptor](../../app/workshop/descriptor.gd) is a strict v3 descriptor with legacy v1/v2 support. [Presentation](../../app/workshop/presentation.gd) is a strict v4 data-only profile with separate binding identity. [Store](../../app/workshop/store.gd), [bundle](../../app/workshop/bundle.gd), [trial](../../app/workshop/trial.gd), [launch](../../app/workshop/launch.gd) and compiler own the saved build and validated launch payload. Extend their owning contracts, not arbitrary dictionaries bypassing validation.
- [Controller actions](../../app/input/controller_actions.gd) and the flight shell supply input semantics. Capability filtering is a UI convenience. Runtime admission belongs to the session.
- [Environment](../../app/sim/environment.gd) already exposes `wind_world(position_ned, time_s)`, `air_world(position_ned)`, terrain/ground/water and gravity. [Spatial wind](../../app/physics/wind_spatial_field.gd) already composes thermal fields; [thermal law](../../app/physics/wind_thermal_field.gd) owns thermals. Reuse them with the same accepted weather identity, coordinate convention and time. Do not add a second random wind generator or count turbulence twice.
- [Mass inventory](../../app/physics/mass_inventory.gd) provides mass/CG/inertia relative to a fixed body datum. [Aircraft contract](../AIRCRAFT_CONTRACT.md) governs physical quantities and installation bindings. [Native weather](../../app/sim/native/native_weather.gd) prepares and guards the native weather identity; [native build guide](../../research/native-kernel/README.md) governs source/package admission.
- Rendering is downstream of detached state; [render rules](../../app/render/AGENTS.md) forbid shader TIME and require accepted simulation clocks. Use the existing frame conversion and aircraft presentation ownership. No Godot single-precision math in physics/sim. [Flight logging](../FLIGHT-LOGGING.md) owns replay policy.

Proposed module boundaries (names are new candidates, not claims of existing files):

| Layer | Proposed owner/interface |
|---|---|
| Configuration | Workshop accessory recipe validator/normalizer; immutable launch config and mount resolver |
| Physics reference | `app/physics/toy_parachute.gd`, pure float64 law and deterministic state transitions |
| Runtime | `app/sim/toy_parachute_runtime.gd`, bounded session-owned slots, events, snapshots and reset |
| Native | existing native-kernel research/build tree, independent toy batch law and GDScript adapter under `app/sim/native/`; no new third-party runtime |
| Rendering | `app/render/toy_parachutes/` proposed shared pod, hatch, canopy, lines and landed mesh presenter |
| Tests | existing `app/tests/` and native qualification harness; focused fixtures and reproducible rendered captures |

## 4. Universal mounting and persistence

1. **Normalize once.** Resolve trusted geometry, handedness, units, origin, installed scale and body datum. Prefer a validated authored anchor. For fallback, search deterministic candidate stations near the datum along the underside of the fuselage. Whole-airframe bounds only narrow the search. Require actual local support and a valid outward direction. Rank valid candidates by clearance, then distance to the preferred station, then stable index.
2. **Prove clearance.** Check the closed pod, swept hinge, folded contents and exit point against the propeller envelope including pushers and twins, controls, gear travel, wheels, other accessories and supported ground poses. Check intermediate angles as well as endpoints using conservative swept bounds. Re-run the same checks on bounded manual offsets. Unknown or invalid geometry produces an explicit refusal with a reason and a way to disable the pod. Preserve the accepted flight on failed launch.
3. **Pin the result.** Save model/manifest identity, scale, resolver version, anchor or validated offset, dimensioned pod/door envelope and exit offset relative to datum O. Derive the preview, carrier attachment and spawn from that one resolved result. Invalidate on source or scale change. Compare three non-collinear landmarks and the exit in local coordinates before and after import. Keep toy sizes in SI even when the pod adapts to a scaled airframe. Refuse a fit that cannot contain its selected bundles.
4. **Version the data at its owner.** The [generated descriptor](../../app/workshop/descriptor.gd) describes the base. Change it through its generator only if adding authored metadata. Keep the accessory in its own versioned field alongside the existing recipe in the [store](../../app/workshop/store.gd) and bundle. The [parameters validator](../../app/workshop/parameters.gd) and [compiler](../../app/workshop/compiler.gd) accept a closed aircraft recipe. Pass them only those aircraft fields, then resolve the accessory against the compiled model. Verify this split in [Creator trials](../../app/workshop/creator/trial.gd) too. Pin the data-only extension on save and [bundle](../../app/workshop/bundle.gd) import. Keep controls in controller profiles.

| Identity | Required fields and invariants |
| --- | --- |
| Accessory dynamics | Recipe version, capacity 1–4, ordered slots numbered 0 to count minus one with size enum, release mode, resolved mount identity, timing and law revision. Freeze at launch. Preserve aircraft coefficients and control layout. |
| Appearance | Matching slot IDs, solid/alternating fabric, opaque sRGB primary and optional secondary, pod finish, [optional toy lights](#123-workshop-specification-and-persistence) and presentation revision. Colors cannot change motion or deterministic seeds. |
| Legacy / disabled | Omit the extension for old and never-equipped builds. Retain inactive user choices in a versioned saved draft or inactive record. Exclude them from the launched physics and render schedule. An older reader must refuse an unsupported equipped format explicitly. |

Check exact keys and types, duplicate IDs, finite values, bounds, stale pins and total nesting/byte limits. Reject arbitrary paths, scripts, extra assets and mismatched slots. Exercise save, load, recovery, duplicate, Save a copy, undo/redo, import/export, preview, trial and restart. Reuse one procedural rounded pod, its hinge and packed color bands across models without changing stock meshes.

## 5. Free-flight physics: native-first, reduced-order

### 5.1 State and release lifecycle

Use integer ticks. For the first deterministic fixture choose 48 opening ticks, 60 between departures, 48 closing, 36 packed after separation, 144 inflating and 96 collapsing. These are test defaults. Tune within the original opening range of 0.15–0.25 s, packed delay 0.10–0.25 s, inflation 0.45–0.90 s and stagger 0.20–0.35 s using recorded visual trials. Changing timing changes the law revision.

| Boundary | Accepted operation |
| --- | --- |
| Intent on tick k | If closed, loaded, admitted and airborne, enter OPENING at age zero. Reserve the next stowed ID or all remaining IDs in order. Remaining count still includes reservations. |
| Opening complete | At k+48 the door is open. Check eligibility again, detach exactly one reserved slot, debit once and emit one ordered separation. Stay open for a batch. Start closing after the last departure. |
| Next departure | At k+48+60j for zero-based j, recheck the current candidate. Ignore requests during any busy phase, including the interval that finishes closing. |
| Interruption | On an advancing tick with loss of flight eligibility or a pending crash, cancel every remaining reservation, keep stowed inventory and close from the current angle. A user pause, menu, focus loss or device boundary during a pending release latches cancellation for the first subsequent live tick, before any due departure. Freeze until then. Re-arming requires a fresh press. |
| Closed | Return to CLOSED or EMPTY after closing. No in-flight refill. Show the committed remaining/initial count. |

For each interval, advance previously detached toys up to the candidate endpoint first. Resolve first contact or a proved domain boundary before a coincident phase change. Then process cancellation before any new release. Within simultaneous toy transitions use stable slot order. Record the ordered events only on commit. A new slot starts at the endpoint with age zero. Its first integration spans the **next** interval.

At request and each due departure, require a flying, active carrier clear of wheel, hull, water and other supported contact, plus clearance at the exit and at the lowest payload probe including its fixed offset. Use accepted predecessor and candidate contact evidence and the installed geometry. A compressed wheel or pending terminal contact blocks the release. Check unloaded wheels touching the runway too. The training helper `_failure_airborne` imposes five metres. The hull helper `touches_ground` excludes wheels. Neither answers this question. Refuse uncertain clearance without consuming a toy.

**Release frame.** [Rigid-body state](../../app/physics/rigid_body.gd) stores world position and body-frame velocity and rates. Use the candidate fixed datum O, body-to-NED rotation R and resolved body-frame exit offset r in metres.

    p0 = p_O_ned + R * r
    v0 = R * (v_O_body + cross(omega_body, r))

An example with +90° yaw, body velocity (10,0,0) m/s, roll rate (2,0,0) rad/s and r = (0,0,0.2) m gives NED velocity (0.4,10,0) m/s. Test opposite roll too. Spawn at the true outlet without a velocity kick, render-derived offset or second scale conversion. Never copy later airplane motion into the toy.

**Slot timeline.** STOWED → FREE_FALL at separation s → INFLATING at s+36 → DESCENDING at s+180. The last phase means open even when climbing. Any airborne state may reach TOUCHDOWN, then COLLAPSING and LANDED with a land or water tag. A proved exit reaches RETIRED. A fault rejects the candidate. Keep stable IDs through culling and landing.

**Trace to automate.** With four loaded, an accepted batch request at 100 gives departures 148, 208, 268, 328 and counts 3, 2, 1, 0. Slot 0 begins inflation at 184 and reaches full opening at 328 if still aloft. The door closes at 376. At 328 expect slot 0 fully open before slot 3 separates. Repeat with a runway contact at 208. Only slot 0 has left. Three remain. A user pause at 147 followed by resume cancels before 148. Restoring the recorded checkpoint at 147 to replay the uninterrupted tape still releases at 148.

**Capture sheet • Follow the cream stripe.** For this tape keep slot 0 aloft through 328. Capture simulation endpoints in a fixed side view and from below, then compare the uninterrupted ground-pilot view. These are inspection angles only. The flight camera stays with the pilot. Label the accepted tick on every capture.

| Tick | Frame to inspect | Failure to look for |
| --- | --- | --- |
| 100 / 147 | A thin cream band under the wing, still inside the opening pod | Inventory or color changes before departure |
| 148 / 184 | One bundle clears the door. The same band is visible as the skirt begins unfolding. | An inset duplicate, a gap in the main view or a canopy already at full width |
| 213 / 256 / 300 | The band spreads into cream panels as the normalized area ramp first reaches 10%, 50% and 90%. Compare these views with the immediately preceding ticks. | One rigid disk grows, the mark slides across seams or perspective is mistaken for area |
| 327 / 328 | The first canopy reaches full opening just as the fourth bundle leaves the carrier. | The wrong toy lights up, changes paint or inherits an old interpolation endpoint |
| First contact / end of collapse / next circuit | The bright hem folds beside the passenger and remains on the same patch of grass. | A jump to the other side of the slope or a fresh pose after returning from offscreen |

The [capture check](../../research/toy-parachute/observations.py) evaluates the §5.2 smoothstep at integer **endpoints**. The drag solver still samples at the interval midpoint. The percentages refer to the ramp between packed and open drag area. They do not imply equal visible widths or that a 60 Hz player sees every tick.

### 5.2 Aerodynamics and atmospheric coupling

Use an effective canopy-plus-toy mass, projected canopy area and direction-opposing quadratic drag, in SI:

    u = v_world - wind_world(p, t)
    A = pi * diameter_m^2 / 4
    CdA = CdA_packed + smoothstep(inflation) * (Cd_open * A - CdA_packed)
    F_drag = -0.5 * rho(p) * CdA * norm(u) * u
    a = g_NED + F_drag / mass
    v_terminal = sqrt(2 * mass * g / (rho * Cd_open * A))

Here `smoothstep(x) = x*x*(3-2*x)` after clamping normalized inflation age to [0,1]. Use a single projected reference area and effective drag coefficient. For test inputs m = 0.075 kg, Cd_open = 1.2, density 1.225 kg/m³ and g = 9.80665 m/s², the open S/M/L values are about **3.225, 2.052 and 1.411 m/s** relative to air. At a uniform NED vertical wind of −3 m/s the medium toy tends toward −0.948 m/s in world down. These are illustrative values. A terminal descent observation constrains CdA/m. It cannot identify mass, diameter, drag and inflation timing independently.

Use the same physical environment at each toy's position. Add owner turbulence once. Let density, shear, thermals, return flow, gusts and downdrafts act through the sampled air. Do not add a second wind displacement, propulsion, visual rain, an invented wake or direct weather randomness. Gravity acts down. Drag opposes relative velocity even if the toy climbs.

**Wind control for TPD-03c.** Reproduce [the co-moving drift test](../research/toy-parachute-studies-2026-12-12.md#experiment-1) in both kernels. Start each size open at 12 m, with wind and velocity both (0, 2.25, 0) m/s in NED. At 240 ticks all three are 2.25 m east. Require numerical contact within 3 ms of the analytic time in this fixture and check east displacement against the actual chord time. Mirror east to west, then set horizontal wind and velocity to zero. A larger final displacement with identical eastward speed is expected here. Double-counting wind will fail the one-second check.

**First integrator to qualify.** Hold the production interval h at 1/240 s. Evaluate the field at predicted midpoint position and time. Keep the arithmetic order shared with C++. The [independent refinement study](../research/toy-parachute-2026-12-12.md#reproduce) tests both a vertical release and smooth spatial variation.

    tm = t + h/2
    age_mid = (prior_tick - slot.separation_tick + 0.5) * h
    pm = p + v*h/2
    (w, rho) = interval_air(pm, tm)
    k = rho * CdA(age_mid) / (2*m)
    u = (v + g_NED*h/2) - w
    v1 = w + u/(1 + k*norm(u)*h) + g_NED*h/2
    p1 = p + (v + v1)*h/2

This solves only the frozen drag substep exactly. Zero relative speed is well-defined. Test drag dissipation in the air frame, finite states and convergence without hard velocity caps. Examine abrupt changes, contact and domain crossings separately. Keep each phase boundary on the accepted clock. Use bounded subdivisions only where supported by measurements. A divided update rate requires independent determinism and accuracy evidence.

**Atmosphere adapter.** Use absolute simulation time for weather and slot age for inflation. With turbulence disabled, preserve the provider wind unchanged. With turbulence active, take the newly prepared pair of turbulence samples and interval origin from the flight owner's pre-tick output. Use `FlightSession.turbulence_at` with that interval, including a midpoint check against the mean of the pair. Reuse the environment's composition once. Verify the interval before interpolation because it clamps the time fraction. Validate finite wind, `air_world.ok` and finite positive `rho_kgm3`. Pin gravity, weather and field identity. Never sample old aux, a future interval or a mutable renderer callback.

### 5.3 Aircraft physical coupling decision

Keep the first playable carrier's coefficients, trim, CG, mass and inertia unchanged. The toy's own mass governs its descent. Explain the approximation in Workshop as **Carried toys do not affect airplane handling**. Compare matching aircraft inputs with the pod absent, loaded and empty. This stage makes no conservation claim across separation.

A later optional realistic carried-load mode may use the existing mass inventory/fixed datum and accepted event model to update mass, CG and inertia as toys detach, with no spurious impulse. It requires model, native admission, trim, collision and golden-flight qualification across powertrain families before activation. Do not add a partial mass-only correction to existing aircraft code. This is an explicit proposed staging decision for maintainer review, not an implicit permanent restriction.

### 5.4 Contact and persistence

Use one point at the lowest payload contact location, with an explicit fixed offset from the integrated point. Treat the accepted step as a chord. Check initial overlap, flat ground, both directions across a slope, seams, bank and water. After separation an early touchdown is valid even before inflation starts.

1. **Solid candidate.** [Environment](../../app/sim/environment.gd) provides `ground(n,e)` with the actual lake terrain and track composition. Compute gap = −probe_down − height_up. [GroundSupport](../../app/physics/ground_support.gd) gives solid gap and provenance where supported. It refuses a road or terrain overlay. Use the field owner's composed height/slopes and validated [track](../../app/physics/ground_vehicle/airfield_track.gd) coverage on a track field. Refuse an unsupported accessory/field combination at admission, preserving ordinary flight.
2. **Find first contact.** Split at known region edges. Start overlap counts at fraction zero. For a continuous piece with a certified absolute gap slope bound L per unit chord fraction, a midpoint gap greater than L times half the interval width plus the numerical error bound proves clearance. Include probe motion in L. Alternatively use a conservative provider height bound. Process unresolved intervals left first, preserving the earliest possible root. A sign bracket alone cannot rule out an earlier pair of crossings. Accept a certified tangency or refine an isolated earliest bracket to the contact tolerance. A provider that certifies existence on subintervals can instead narrow the earliest containing interval directly. Begin with a total cap of 32 subdivisions per slot per tick and 12 bisections for an isolated bracket. Count splits across pieces. Record budget usage and the earliest unresolved interval. An unresolved earlier interval blocks a later hit and follows §5.5. Tune caps only against measured cost and certified field bounds.
3. **Liquid and bank candidate.** A solid bed or `Environment.water` terrain record cannot provide the wave hit. For a lake call [LakeSurface.sweep_probe](../../app/physics/lake_surface.gd) on the same probe chord, times and installed wave set. Inspect `ok` before `hit`. Keep its `fraction`, `material` (water or bank_ground) and `surface_down_m`. Exclude submerged bed as a competing dry surface in water coverage. Choose the earliest eligible hit. Prefer valid dry support on exact ties and emit one event.
4. **Settle.** Store hit tick, fraction, NED pose, surface and normal where defined. Stop at support, zero velocity, discard the rest of this interval and start collapse from the reached fill fraction. A packed arrival stays bundled. Freeze the landed anchor at contact height even on water. Any later hint of bobbing or fabric flutter is visual only, with no new physical sampling. No sliding, re-entrainment, mutual collision, damage or repair costs. Defer trees and roofs until an authoritative sweep is available.

**TPD-06a review fixture.** Run the four [analytic gaps](../research/toy-parachute-studies-2026-12-12.md#experiment-2) before provider integration. Expect a first root at 0.25, a tangent at 0.390625, a proved miss and an entry at 0.380625. First compare against the exact rational minimum in the research script. Its 12 splits enclose the first root to 1/4096 of the chord. Repeat with a deliberately insufficient query budget. The second run must report unresolved wherever it lacks proof. Check rollback with a simultaneous due departure. Positive endpoints or 33 positive samples do not prove clearance. The 2 cm gate in §9 applies only after detecting contact.

### 5.5 Numerical and transaction refinement

**Distinguish exit from corruption.** [WindField.sample_world](../../app/physics/wind_field.gd) maps a failed spatial sample to NaNs. Add a typed status at the [spatial provider](../../app/physics/wind_spatial_field.gd) and propagate it through the environment adapter while preserving existing callers. Use the owner's north/east extent, flat-site height, ground extension, time horizon and epoch. A NaN or error string alone cannot establish escape.

For an existing slot leaving that domain, bracket the first boundary before querying beyond it. If the midpoint lies outside, refine the interval using only valid samples. Compare first support within the valid prefix against exit, giving coincident valid support priority. On proved exit, emit one retirement, keep the last finite pose, stop sampling and release visual grants immediately. Fade only the passive silhouette. Never refund the inventory. An invalid in-domain sample, ambiguous crossing after the bounded search or failed native result takes the precommit fault path in §3. A proposed exit point already outside coverage blocks separation.

**Batch contract.** Pass ordered active IDs, immutable law and mount data, previous states, proposed commands, interval data, contact context and the candidate endpoint. Return bounded candidate states, ordered events and status. Validate all slots before publishing any. For every accepted tick, stowed plus detached (including landed and retired) equals capacity. Reservations are a subset of stowed. No slot can detach twice. Restoring a checkpoint reinstates these invariants atomically.

## 6. Native implementation and graphics performance

### Native batch and cost controls

Use the existing C++ GDExtension build and qualification pipeline. Keep a pure float64 GDScript specification and a selectable reference backend. Freeze four fixed slots at installation with current and scratch buffers plus a bounded event buffer. Derive the worst simultaneous event count from §5, including contact, cancel, phase and door events. Test capacity and one deliberately undersized buffer. No truncation, scene calls, heap work, new threads or logging inside the native law.

Use a single active mask and a stable 0–3 scan. Skip the law when all slots are stowed, landed or retired. Keep busy door and collapse timers on the accepted clock. Prepare midpoint samples together and pass packed arrays across the boundary. For a first working reference, the owner may resolve swept support on the returned candidate chords before commit. Measure that service separately. Existing environment dictionaries may allocate. A native-only zero-allocation measurement cannot clear the end-to-end gate. If sampling dominates, qualify a packed owner adapter first. Extend native provider coverage only against exact reference samples and statuses. Never call back to script per slot from C++.

Record actual aircraft stage, integrated-tick counts, toy backend, guard refusals, active mask, bridge crossings, provider calls, subdivisions and allocations. Keep the toy law and version distinct from the aircraft ABI. Compare bytes and event order on each admitted platform with the existing FP rules. Missing or unqualified toy binaries can select a disclosed reference route at live admission. Exact playback requires its recorded route. Runtime faults never trigger silent backend changes.

### Canopy art and readability

Use one shared indexed dome, reusable rounded payload, fixed seams, eight pooled suspension strands at close range and compact shared materials. Favor opaque double-sided fabric with a darker underside, broad contrasting panels, a stitched hem and a small crown dimple. Keep an original silhouette. No per-frame mesh construction, mandatory bloom, full-screen effect or shader `TIME`. Animate world and preview from their separate accepted clocks.

| Beat | Geometry and motion | Rejection cue |
| --- | --- | --- |
| Door and bundle | Packed stripes match the selected slot. Open around the actual hinge. Transfer visibility to the world object on the separation tick. | Missing frame, double bundle or a streak from the origin |
| Line stretch | The narrow folded canopy trails opposite relative velocity. Extend the lines before opening the skirt. | A full disk appears at release or lines intersect the toy |
| Inflation | Raise the crown, unfold broad lobes with small deterministic phase offsets, then put tension on the rim. Keep the visible envelope consistent with effective area. | Uniform scaling of a rigid dome, stretched texture or light inside the pod |
| Open flight | Use a bounded damped two-axis lean toward the relative-flow direction. Hold the last valid direction near zero airspeed. Let the payload lag changes of direction. Reuse the deformed rim points for lines and LEDs. | Pendulum driven by camera turns, synchronized flutter or a flip at zero speed |
| Touchdown | Slack lines first. Settle fabric to one side of the anchored figure using the last valid horizontal airflow and surface frame. Fold only the fabric already extended. | A stiff umbrella, a floating rim or an upright beam shining through the field |

Keep authoritative payload position and support fixed under visual lean. Derive swing from accepted samples, retain any filter history needed for reconstruction in a presentation snapshot and keep it out of the physical digest. No cloth state drives drag. On spawn, restore, discontinuity or slot reuse seed both presentation endpoints from the new pose. Interpolate once in world space via the [frame conversion](../../app/render/frames.gd). Preserve seam indexing and color identity through all LOD changes.

### Motion and fabric trials

Test one change per clip. Use [A08–14](../research/toy-parachute-studies-2026-12-12.md#round-1) for observation methods and [B01–12](../research/toy-parachute-studies-2026-12-12.md#round-2) for rendering options. Keep the first playable slice on the simplest stable variant.

1. **Measure the opening.** TPD-05b/c records the first ticks where the normalized drag-area ramp passes 10%, 50% and 90%. Capture synchronized side and underside views with fixed scale. Log projected rim width, crown height, center relative to payload and the eight attachment points. Separate apparent foreshortening from material expansion. Compare zero, low and high relative airflow with the same accepted timeline. Early contact can leave thresholds unreached. Never estimate drag from one silhouette.
2. **Separate swing from breathing.** In steady air, a cross-gust and a turning gust, plot both transverse center offsets and opposite-rim distance in the canopy plane. Compare lean alone with a subtle open-only radial pulse, initially capped at ±2% radius as an art trial. Compare fixed cadence against a bounded cadence proportional to relative speed divided by diameter. Fade toward stillness at negligible flow or contact. Save the phase or reconstruct from accepted history after culling and restore. No render-delta integration, new weather queries or changes to drag, lamp power, light timing or grants. Rim lenses follow the deformed fabric. Disable the pulse for reduced-motion trials or if the canopy looks rubbery.
3. **Fold along the fabric.** Give each shared vertex stable material coordinates, seam stiffness, hem and delay weights independent of paint. Add a few radial pleats where the skirt bunches, smoothing them under tension. Use one deformation function or a tested equivalent at the rim for lines and lamps. Recolor the mesh, reverse view and resume mid-inflation. Reject sliding seams, crossed lines or visible gaps at attachment points. Fall back to the broad lobes if the extra folds do not read.
4. **Light both faces.** Check deformed tangents against finite differences away from the pole. Supply a finite pole normal. Confirm a single back-face normal reversal under a moving light. Keep fabric on the opaque path throughout. Compare its broad highlights with the harder pod in low sun and lantern light. Verify two unlike palettes sharing one material on Compatibility before packing more instance data.

### Projection and view ownership

Choose detail by projected extent in the main view or the isolated preview. Start with 16–24 radial segments nearby, 8–12 at midrange and a simple depth-tested silhouette far away. For a centered face-on canopy estimate pixel width as `H * D / (2 * z * tan(vertical_fov / 2))`. At 1080 px tall with 60° vertical FOV, a 0.55 m canopy spans about 5.1 px at 100 m. Judge continuity there and panel detail up close. Use actual projected bounds for tilted fabric. Start trials with switches at 8 and 32 pixels and 15% hysteresis. Sweep in both directions and pan past terrain. Disable distant strands, expensive deformation and far shadows first. Measure shared meshes against MultiMesh only if submission is significant.

**Keep the pattern stable.** Compare eight equal alternating panels with [the sampling experiment](../research/toy-parachute-studies-2026-12-12.md#experiment-3). For a procedural candidate, estimate angular footprint from continuous local coordinates before wrapping. Blend the two linear colors by covered fraction. Use the area mean at the singular crown and when full repeats become unresolved. For supported texture paths compare mipmapped coverage. Preserve actual color weights for unequal areas. Try one mean color at far LOD. Choose the cheapest passing path per renderer. Check seam, oblique underside, 8/32 px hysteresis and one-pixel pans over nine frames. A pass requires no crawling detail, hue jump or outline pop in reviewed motion. The synthetic error comparison alone cannot pass TPD-05d.

**Preserve visibility.** Bound maximal spread, lean, line length and sideways collapse in the CPU culling box. Sweep a displaced rim across the frustum. For a near-plane straddler use conservative clipped bounds or retain near detail. Suppress behind-eye screen markers without discarding visible geometry. Hide a toy behind the treeline, toggle its uplight, then restore. Compare any stale outline with temporal processing disabled where available. Diagnose local history first. Avoid global history resets.

**Respect [CAM-18](camera-views.md).** The [magnifier](../../app/render/camera/magnifier.gd) tags the carrier and its registered aircraft effects over sky with a tight aircraft depth range. Build the pod, door and stowed meshes under the carrier before tagging. On the accepted separation tick hide the stowed copy and show the detached pool entry outside both tagged roots. Clear `Magnifier.LAYER` on reused world geometry, strands, halos and effects. Never borrow the carrier's `VFX_ROOT_META` or steer the inset toward a toy. Ground-pilot, chase and onboard views retain normal world depth. The inset receives no detached drawing, LOD demand, light grant or audio cue.

**Proposed performance gates**

- **Off** allows one cheap guard. No toy-specific samples, allocations, drawing or tick processing. Compare the original flight trace and timing against the disabled build.
- **Four airborne** target at most 25 µs incremental native p95 per accepted tick, including the bridge and providers, with no steady allocations. Target at most 100 µs on the reference path. Include event outliers and keep the existing 500 µs whole-physics target. Report kernel and live session costs separately.
- **Four visible** target at most 0.2 ms added p95 CPU frame preparation and 0.5 ms GPU at 1080p, including enabled lighting and shadows. Test Windows/Linux x86_64, physical Apple Silicon and an admitted weak-GPU Compatibility path. Use the matched runs in §9.1. Investigate LOD, provider and bridge costs first if budgets fail.
- **Settled** requires zero recurring physics, weather or terrain queries for landed slots. Use existing cached render information for any cosmetic movement. Pause freezes world, door and canopy.

## 7. Recording, deterministic lifecycle and compatibility

### Enabled-only recording extension

1. **Pin the header.** Follow [flight logging](../FLIGHT-LOGGING.md). Introduce an explicit enabled format understood by [FlightLog](../../app/sim/flight_log.gd), the [CLI](../../app/tools/flight_log_cli.gd), [Python tools](../../tools/flight_log/flight_log.py) and all inspection, recovery and export consumers. Old readers reject it. Preserve the disabled format. Record accessory dynamics, seed, resolved mount, field/weather, law, actual backend and schema identities. Pin appearance separately.
2. **Checkpoint all authoritative state.** Version the enabled wrapper with the existing failure, spatial, out-of-trim, native and servo layers. Preserve the nested aircraft identity. Validate before replacing either owner. Include slot order, stowed/retired masks, pending batch, next due tick, door phase and age, each released pose/velocity, inflation state, contact fraction, surface, landing pose and event sequence. Include any accepted random state. Session identity and slot IDs survive replay. Store any live interruption affecting the next interval as a typed command, never as a raw device sample.
3. **Log the interval.** The initial diagnostic row observes the restored boundary. It carries no command and advances nothing. On each subsequent accepted row for tick k, encode the conditioned intent for k−1→k as NONE, RELEASE or CANCEL, plus a digest of the canonical physical toy state and ordered transitions. CANCEL wins over a simultaneous RELEASE. Derive single or batch behavior from pinned configuration. Keep airplane input width unchanged. Record outcomes for comparison, never as commands that force a matching result. A rejected tick has no row.
4. **Replay before stepping.** After applying the row's interventions, stage its intent before the CLI calls `flight.sim.step()`. Replay uses the explicit driver even when the restored session is operationally paused. It bypasses live switch arming and still checks physical eligibility. Never synthesize a live cancellation from a replay pause. Compare tick, digest including ordered events, and final checkpoint in exact mode. Preserve the established `solver_changed`, completeness and candidate distinctions. Logs without toys decode as disabled. Historical exact runs still require matching solver/package identities.
5. **Bound the encoding.** Start with one command byte and 32 SHA-256 bytes per accepted tick in packed chunk columns. Freeze field order and enum tags in an owned codec. Use unsigned 8-bit commands (0 NONE, 1 RELEASE, 2 CANCEL), little-endian 64-bit ticks and float64 state, canonical inactive values and rejection of nonfinite data. Prefix each enabled block with its typed column length. Require exactly one pair per advancing row and no pair for the initial diagnostic. Hash only deterministic physical state and ordered events. Keep full snapshots at header/footer. At 864,000 advances, these two columns cost 27.2 MiB before framing. Six float64s × four slots alone would cost 158.2 MiB. Update both the fast hash/packing path and its whole-block fallback. Verify identical framed bytes with initial, partial, full and events-only blocks. Check the 240-row chunk, [16 MiB packet](../../app/sim/orfl_packet.gd), 512 MiB and duration limits with actual serialized max-layout rows, reserving footer space. Report any earlier stop. Handle full disk and truncation explicitly.
6. **Close on a known boundary.** Compare the footer with the last sealed row at the same tick. A live checkpoint can be empty after a fault or include later mixture or engine interventions. Preserve the writer's old closing context during reset. If a closing snapshot cannot be reconciled, label the recording diagnostic-only. Never synthesize another row or claim exact completion. Test a stop after an intervention with no subsequent step, a fault, and a reset while recording.

### Restore and ownership

Use stable replay identity (recorded run seed, slot, separation tick, transition kind and ordinal). Keep delivery identity separate (current generation, run, branch revision, operation, tick and ordinal). Never seed a trajectory from an operational generation counter. Dedupe on delivery and reject callbacks after a superseding restore.

| Transition | Required outcome |
| --- | --- |
| Committed new start, restart or field replacement | Capture old closing context for the writer. Install the new inventory once, dispose of old presenters and grants. Tick-zero notifications never consume input. |
| Pending shaft or weather selection | The session can emit `resetting` without starting a new flight. Inspect `last_transition().kind`. Preserve accepted slots and block new launches pending reset. |
| Successful restore | Validate both owners, restore the saved queue and count, pause without stepping, rebuild the new presentation generation and clear stale live edges. A structural restore never creates a CANCEL command. |
| Rejected start, reload or restore | Retain previous slots, HUD, clocks and grants. No replacement or count mutation. |
| Crash on an accepted advance | Cancel the remaining batch on the incident tick. Freeze detached toys with the accepted clock. |
| Crash in the pre-step guard | No physical advance. Suppress new live input and freeze the queue without an invented CANCEL, row or debit. Discard old state on committed restart. |
| Exit | Dispose of all state, grants and subscriptions on teardown. |

## 8. Work packages and gates

Night lighting adds 22 detailed subphases under the original eight parent gates; see [TPD-N execution and dependencies](#129-detailed-phases-and-subphases). Core night lighting and optional show effects have separate release gates.

| ID | Deliverable | Acceptance gate |
|---|---|---|
| TPD-01 | Audit contracts and define accessory recipe, placement, physical/cosmetic boundaries | All fixed-wing stock/variant/import routes enumerated; owner approvals; no runtime changes yet |
| TPD-02 | Workshop panel, preview pod and save/load/bundle/trial migrations | Legacy builds unchanged, 1–4 colors/sizes round-trip, validated mount fallback and clearance |
| TPD-03 | Reference law + transactional release input, toy slots and event lifecycle | Analytic descent, wind/thermal fixtures, tick failure and restore tests; 1–4 toys release correctly |
| TPD-04 | Native C++ batch, platform guards, parity and visible fallback | Reference/native receipts, no heap churn, no aircraft solver regressions, explicit backend telemetry |
| TPD-05 | Shared capsule/door, unfolding, canopy, lines and payload presentation | Attractive captures, no clipping, correct color/size, interpolation, paused clock, all renderers |
| TPD-06 | Terrain/water landing, persistence, reset/reload and recording | Slope/lake tests, long session bounded memory, deterministic replay/checkpoint, no dangling nodes |
| TPD-07 | Integrated fleet/host qualification and player feedback | Test matrix below, performance budget, control conflict checks, no disabled regression |
| TPD-08 | Documentation, accessibility/i18n, release decision and optional follow-up mass mode | Player guide/controls, actual qualification receipts and known limits; no release claim before gates |

### Integration order

Treat the numbered subphases as work IDs. Execute in the following order so that release, landing and replay meet before visual polish.

| Step | Work and dependencies | Proof before expanding |
| --- | --- | --- |
| 1. Baseline | TPD-01a–e. Pin the new integration base, trace both commit paths, inventory geometry and record paired pod-off commands. TPD-N01 may research in parallel. | A sequence trace distinguishes accepted step, rejected step, reset, selection and paused restore. Keep old bundle, aircraft bytes and backend counters. |
| 2. Contracts and fixtures | TPD-02a/b, 03a–c. Freeze one valid and one refused mount, command and checkpoint examples, numeric fixtures and stable IDs. Sketch 05a/b from synthetic snapshots. | Reject corrupt inputs and match the analytic and refinement cases. Verify the rotation fixture and a contact trace before exposing a live control. |
| 3. One toy end to end | TPD-03d plus the first flat-support, restore and recording cases from 06a–d. Use an internal command tape, one medium slot, the Ugly Stik and a daylight field. | Prove the fault and crash cases in §3. Restore mid-opening and mid-inflation. Compare the first landing and closing footer. Record the first synthetic visual sequence. |
| 4. Full daylight behavior | Finish TPD-06a–d for land, water, overlay, reset and failure. Integrate 02c/d, 03e and 05a–d. Expand 1→2→4, then try glow/electric, pusher, retracts, scaled builds and imports. | Execute the four-slot trace, paired pilot stories and a repeated teardown. Prove command eligibility on a real radio and duplicate-free replay across render rates. |
| 5. Native and visual cost | TPD-04a may start off-line after step 2. Complete 04b/c against frozen reference and contact outcomes, then 04d on the integrated candidate. TPD-N follows its own dependency table. | Record true native counters and bytes for each admitted route. Demonstrate that disabled, settled and culled states skip the right work. |
| 6. Qualification and handoff | TPD-07a–d after integrated 02–06. TPD-08a/b after 07. Run the optional night gates independently. | Publish the supported-installation matrix, evidence links, limitations, rollback rehearsal and separate day/night admission decisions. |

If a gate fails, keep the feature opt-in and unadvertised on the affected route. Fix the owning layer and repeat that gate and its consumers. Defer carried mass, obstacles and other families.

**Use the new evidence in order.** Step 2 takes the drift and contact controls. Step 3 records the first cream-stripe sequence, including the inset handoff. Step 4 adds the mixed sizes and cold restarts. Step 5 compares color filtering and fold variants under load. Step 6 asks pilots to find the same toy again. Keep the optional card, alternative passenger, extra radial motion and rustle outside the critical path.

### 8.1 Detailed implementation work breakdown (32 independently reviewable subphases)

Use the [integration order](#integration-order) for sequencing. Each subphase below owns its deliverable and exit test.

| Subphase | Engineering task and artifact | Gate |
| --- | --- | --- |
| TPD-01a | Pin branch head, inspect scoped instructions, map actual session final acceptance, native registration, input and replay owners | source map with actual file names and call order |
| TPD-01b | Inventory fixed-wing catalog, imported axes/scaling and airframe mounting geometry | compatibility/clearance matrix and representative Ugly Stik fixture |
| TPD-01c | Freeze optional recipe, physical/cosmetic hashes, state/event IDs, SI units, migration and downgrade | reviewed schema and invalid-input fixtures |
| TPD-01d | Capture disabled reference/native baseline, current replay and known independent solo/companion issues; define measurement protocol | saved baseline identity and review; no feature yet |
| TPD-01e | Independent adversarial review of clocks, transaction rollback, mount safety, native admission and scope | risks resolved or tracked with blocking criteria |
| TPD-02a | Add versioned recipe, compiler and presentation validation. Regenerate descriptors only for authored metadata. | Omitted/off launch identities and existing saves remain valid |
| TPD-02b | Mount resolver with authored anchor, geometric fallback, bounded manual adjustment and ground/propeller/gear clearance | stock and imported placement fixtures |
| TPD-02c | Workshop count, per-slot color/size, pattern, release mode, neutral orbit preview | localized controls and accessible keyboard/focus |
| TPD-02d | Save, Undo/Redo, recovery, bundle, copy, Test fly and version pins | round-trip and malformed input rejection |
| TPD-03a | Pure GDScript float64 reference law, zero-drag and still-air analytic tests | convergence report and bounded domain |
| TPD-03b | Release kinematics from accepted aircraft datum/attitude/angular rate; tick-indexed packed and inflated phases | inherited motion and deterministic event ordering |
| TPD-03c | Shared wind/density sampling, thermal/return-flow and spatial-domain fixtures | no duplicated turbulence or calm fallback |
| TPD-03d | Prepare, validate, swap and seal the session result. Separate stable replay IDs from delivery generations. | No partial event, changed backend or count on rollback |
| TPD-03e | Keyboard, USB radio and gamepad edge semantics, AUX conflict validation and remaining-count HUD | pause/reconnect/held input/empty tests |
| TPD-04a | Native pure batch with four fixed slots, preallocated buffers, explicit backend ID | no per-toy boundary crossings or steady allocation |
| TPD-04b | Strict floating-point order and reference/native fixtures, including environment sampling | existing parity policy, no relaxed comparisons |
| TPD-04c | Admission/build manifests, runtime guards, explicit reference fallback at launch | source and package paths distinguished; counters prove actual native calls |
| TPD-04d | Profile baseline and candidate, weather sampling/bridge/solver breakdown | measured p95/p99 and optimization priorities |
| TPD-05a | Original shared capsule, hinge and packed color hints | pod scale and placement review |
| TPD-05b | Shared dome mesh, radial color panels, toy figure and pooled lines | packed band, open panels and collapsed hem preserve identity |
| TPD-05c | Tick-driven extension, inflation, damped swing and wind-reactive deformation | no screen-dependent motion or physical shader feedback |
| TPD-05d | Interpolated snapshots, LOD/shadow policy and renderer matrix | seam and clip sweeps, inset handoff, no streaks or trajectory changes |
| TPD-06a | Swept support contact, local terrain and slope, low-drop and water behavior | first contact, certified clearance or explicit unresolved interval on authoritative surfaces |
| TPD-06b | Collapse/settle and persistent landed pose, explicit domain failure | bounded idle cost and valid terminal state |
| TPD-06c | Checkpoint/ORFL versioned state and release event tape, restore and fault injection | exact matching-backend enabled replay; old disabled logs unchanged |
| TPD-06d | Pause, restart, failed reload, field change, teardown and long-session stress | no leaks, stale objects or dangling signals |
| TPD-07a | Catalog-wide fixed-wing stock and Creator/imported compatibility | all admitted catalog routes have receipts or explicit blockers |
| TPD-07b | Integrate smoke, failures and supported controls; test coexistence with companion configurations or explicitly refuse unsupported combination | ordinary solo/companion regressions isolated |
| TPD-07c | Real hardware matched flights, render cost, native/reference, weak GPU and Retina/Metal | performance gates in section 6 and existing whole-session target |
| TPD-07d | Package/CI checks, physical radio and independent pilot/visual review | distinct software, performance and subjective evidence |
| TPD-08a | User guide, controls, i18n, limitations and release notes | off-by-default experimental gate and clear upgrade/downgrade story |
| TPD-08b | Independent release review, rollback rehearsal and optional future research decision | no runtime promotion until mandatory receipts complete |

The transaction, checkpoint and native preparation can share the same immutable fixtures. Rendering may use synthetic snapshots while integration is blocked. Pilot, software, physical and device qualification each need their own evidence.

## 9. Test and evidence matrix

Keep toy tests separate from aircraft goldens. Use [numerical checks](../tools/physics.md), the [checked execution guide](../tools/shared.md) and [test queue](../../tools/testqueue/README.md) with host admission. The following are proposed additions alongside existing controls.

| Test owner and existing control | Add a discriminating case | Required evidence |
| --- | --- | --- |
| AE · [Workshop bundle](../../app/tests/test_workshop_bundle.gd) | Catalog sweep plus Ugly Stik glow/electric, Timber, aerobat, P-51, Corsair, Vantage Jet, MoonRunner pusher and Twin Porter where present. Scaled and rotated imports, stale model pins, missing anchor, bad geometry and manual offsets. | One row per build with source hash, scale, resolved pose, smallest clearance, preview/flight match or explicit incompatibility. |
| Input · [Controller actions](../../app/tests/test_controller_actions.gd) | Binding conflict, noisy threshold, invalid zero, short tap, held switch, reconnect, empty, batch, focus loss and a real USB transmitter. | Command count, accepted separation ticks and visible count. Existing gear, rates, smoke, flaps and radio menus work unchanged. |
| SF/ONE · [Simulation](../../app/tests/test_simulation.gd) and [companion restore](../../app/tests/test_companions_restore.gd) | Reject a stage, fourth slot, new start and restore. Inject a crash on a due tick and a superseding restore during delivery. | Before/after aircraft and slot bytes, diagnostics, backend calls, event order, old-generation callbacks and zero duplicates. |
| M5 · [Wind](../../app/tests/test_wind_field.gd) and [integrator](../../app/tests/test_integrator.gd) | Open from rest, zero drag, co-moving and mirrored fields, thermal core and return, wrong turbulence interval, negative density and a true boundary exit. | Distinguish physical motion, retired slot and rejected tick. Compare against closed form and finer RK4 samples. |
| Field · [Lake](../../app/tests/test_lake_surface.gd) and [event refinement](../../app/tests/test_sf_event_refinement.gd) | Thin crest with both ends clear, bank crossing with both ends outside water, active waves, bank tie, track, request below 5 m, packed/partial contact and failed query. | First hit time, probe gap, pose, surface, count and one collapse. Compare a linear plane chord to fraction `gap0 / (gap0 - gap1)` for opposite signs. |
| FL · [Flight log](../../app/tests/test_flight_log.gd) | Start recording mid-batch, rewind at 147 and 184, change a command byte, omit or reorder a row, corrupt a slot, remove the required native package and fill the file. | Exact complete log or a specific refusal. Historical and candidate behavior stays distinct. |
| VQ · [Pilot stories](#player-stories) | Capture pod, partial fill, open, collapse and a later return to the field. Check ground, chase, FPV and magnifier at day and dusk, wind and rain where available. | Labeled frames and pilot observations. Offscreen flight, pause, failed reload, lower quality and Restore preserve the expected physical state. |
| CAM · [Magnifier](../../app/tests/test_camera_magnifier.gd) | Extend the existing camera tests. Toggle off/auto/on before and after ticks 147/148. Restore, reuse all slots, switch pilot → chase → pilot and put terrain between pilot and toy. | When active the inset keeps the pod and remaining bundles. Zero detached duplicates or halo leaks in the inset. Main view shows one departing toy if visible. No framing change, through-ground marker or new grants. |
| COLD · [Restart controls](../research/toy-parachute-studies-2026-12-12.md#round-3) | Restore the uninterrupted four-slot tape in fresh processes at 147, 184 and 327. Perturb presentation-pool and worker completion order independently. Compare the first resumed row, tick 328 and footer. | Match ordered events, physical digest and expected native calls per interval. At 328, full opening of slot 0 precedes separation of slot 3. Keep live cancellation at 147 as a distinct negative control. |
| SEQ · C01–02 | Generate seeded sequences with valid preconditions. Include down/up inside one tick, simultaneous polling, echo, held reconnect, pause, fault, retry and restore. Check §5.5 after every operation and shrink a failing sequence while retaining its preconditions. | One tap produces at most one intent. A valid isolated tap produces one. Preserve the minimized tape, seed, first divergent field and owner. |

### 9.1 Quantitative acceptance refinement and reproducible evidence

All targets below are proposed engineering gates, not measured results. Existing section 6 performance gates remain authoritative for this plan and may be changed only with baseline evidence.

| Test | Required result/evidence |
| --- | --- |
| Analytic still air | Relative terminal speed error <= 1% after convergence for all three initial sizes. Zero-drag ballistic reference and zero-relative-speed finite test. Drag-only subflow never reverses relative velocity. |
| Refinement | dt, dt/2, dt/4 convergence versus independent high-resolution trajectory. Provisional smooth-fixture target <= 0.10 m position difference after 30 s; report event/ground crossing error separately. Characterize gust and inflation transitions. |
| Weather | Constant crosswind convergence, mirrored winds, distinct world-position samples; updraft weaker/equal/stronger than settling speed; balanced thermal return flow, explicit out-of-domain and malformed samples. |
| Tick determinism | Same accepted input tape at 30/60/120/144 render FPS gives identical toy event order and physical state on matching backend; changing color, graphics or camera leaves dynamics unchanged. |
| Contact | Flat and sloped support, high ground, seam, lake edge, high speed and packed release. Pass the four §5.4 gap controls including the exhaustion path. After hit detection, target ≤2 cm penetration for simple support pending agreement with contact conventions. |
| Transaction | Inject faults at validation, native update, release scheduling, before publication, restore and reload; no partial inventory consumption, event duplication or stale generation. |
| Native | Prove selected backend with counters; strict existing parity policy; missing extension does not switch an admitted aircraft backend mid-flight. |
| Memory | No steady native heap allocations, max four slots, repeated resets and 20-minute landed idle; no per-frame mesh construction or per-landed-object weather queries. |
| Timing | Existing section 6 goals: incremental p95 <=25 us native, <=100 us reference, 500 us overall where applicable; disabled overhead near noise. Separate bridge, weather, law, contact and render costs. |
| Render | Existing section 6 goals: added p95 CPU <=0.2 ms and GPU <=0.5 ms. Same renderer/field/camera/graphics and backend in matched A/B; no invented FPS claims. |
| Packaging | Actual Windows/Linux x86_64 and applicable macOS ARM64 source/package routes, generic macOS reference, Compatibility/OpenGL, Mobile/Metal and Forward+ where available. 1080p first, native Retina per repository rules. |

Use at least five matched pairs per representative real-flight A/B when consistent with the campaign. Balance AB and BA across pairs to within one run of each order. Prefer six pairs with three of each. Shuffle the pair order using a recorded seed, warm shaders and keep aircraft, input tape, field, camera, sun, weather, exposure, display and backend fixed. Run disabled, installed idle, one airborne, four airborne, four settled for 20 minutes, then mixed illumination. Also compare the untouched build with the disabled candidate. Include cold-start, landing, restore and repeated restart spikes separately. Keep the physical trace identical when only presentation changes.

**Cost controls** · [C10–13](../research/toy-parachute-studies-2026-12-12.md#round-3). Pair within device, power state, preset and scene. Add unchanged A/A runs to estimate noise. Record inset on/off separately, enable viewport timing before capture and associate each completed sample with its frame and viewport once. Preserve whole-frame GPU time separately. Never sum overlapping scopes or treat an unavailable counter as a measured zero. On Windows cross-check displayed cadence where available. If a result depends on order or falls inside control noise, report it as inconclusive and repeat before making a cost claim.

**Recognition before preference** · [C07–09](../research/toy-parachute-studies-2026-12-12.md#round-3). Counterbalance unlabeled clips on one display at matched exposure, cadence and resolution. Show a packed swatch, let two toys cross, hide one behind trees and ask which reappears and where it settled. Repeat over water and grass. Record correct, wrong and unsure per distance plus time to answer. Mark a fully occluded target unobservable. Ask separately which motion feels natural. Follow with a normal piloted circuit and record missed controls or forced camera adjustments. Keep the simpler variant if decoration hurts recognition or aircraft control. Archive clips, denominators and disagreements. A favorable still cannot settle a motion question.

Record commit, seed, law, actual stage and whole-tick counts, device/driver, output/drawable/internal resolution, p50/p95/p99, paired differences, variance, RAM/VRAM, allocation counts, active slots and grants. Save compact reproductions with the failing input and first divergent tick. Hardware timing, numerical correctness, physical calibration and pilot acceptance remain separate. A skipped receiver test or an unmeasured host leaves that claim open.

### 9.2 Risk register and change control

| Risk | Release blocker or mitigation |
| --- | --- |
| Invalid installation | Require a verified fit, or refuse the pod on that build with a reason. |
| Weather or native mismatch | Prove the backend on each claimed route. Distinguish domain exit, unsupported provider and malformed sample. |
| Half-committed aircraft and toy | Block activation until both paths pass the precommit and both crash tests in §§3 and 7. |
| Accidental launch | Require fresh valid neutral and reject conflicting action/AUX ownership. |
| Excessive render cost | Share geometry and measure per-camera culling and shader cost. Never change dynamics to meet a graphics preset. |
| Schema drift | Preserve omitted recipe and tape layouts. Refuse incomplete or incompatible enabled recordings explicitly. |
| Stale state | Limit inventory to four slots and invalidate callbacks with the delivery generation. |
| Overstated realism | Explain the carried-load approximation. Require measured toy data before claiming calibration. |

Rollback: gate off by default, keep older data readable, document downgrade limits for enabled format, revert small feature commits independently. Do not touch unrelated main or change release priority without maintainer review.

## 10. Research basis and alternatives

[Three research rounds](../research/toy-parachute-studies-2026-12-12.md) add 45 sources to the earlier evidence. Start with [club identity and observed motion](../research/toy-parachute-studies-2026-12-12.md#round-1), then [fabric, cameras and accessible feedback](../research/toy-parachute-studies-2026-12-12.md#round-2), then [attempts to break the design](../research/toy-parachute-studies-2026-12-12.md#round-3). Run the [synthetic controls](../research/toy-parachute-studies-2026-12-12.md#reproduce) before commissioning new art or timing the full scene.

- [NASA Glenn — drag equation](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/drag-equation/) and [terminal velocity](https://www.grc.nasa.gov/www/k-12/VirtualAero/BottleRocket/airplane/termv.html): quadratic aerodynamic drag and equilibrium; no toy-specific measured coefficients assumed.
- [NASA — Application of System Identification to Parachute Modeling](https://ntrs.nasa.gov/citations/20190032136): geometric estimates are a starting point and need experimental validation; informs the tuning/evidence split.
- [NASA — inflation/descent simulation research](https://www.nasa.gov/directorates/stmd/space-tech-research-grants/advancing-the-state-of-the-art-in-the-simulation-of-parachute-inflation-and-descent-dynamics-multiscale-modelingperformance-acceleration-and-validation/): canopy inflation, pendular motion and fluid/structure coupling inspire a lightweight surrogate, not a claim of equivalent fidelity.
- [Godot — godot-cpp](https://docs.godotengine.org/en/stable/tutorials/scripting/cpp/about_godot_cpp.html) and [MultiMesh optimization](https://docs.godotengine.org/en/4.7/tutorials/performance/using_multimesh.html): native batching and instancing options; confirm API against OpenRC's pinned engine and bindings before implementation.

Rejected for MVP: full cloth solver (cost, nondeterminism and collision complexity); particle-only falling sprites (no independent persistent physical state); per-aircraft baked capsule meshes (maintenance and imported-model exclusion); separate wind system (inconsistent thermals/weather); new generic rigid-body world (duplicates the accepted custom simulation). Adopt bounded deterministic toys plus procedural visual deformation. All art is original procedural geometry unless a future asset is explicitly licensed and documented.

### 10.1 Second-pass research: 14 independent investigations, 2026-12-12

The following public references were inspected as documentation, source excerpts or literature records. Findings are design inputs, not executed benchmarks or measured toy coefficients. Upstream branch links are mutable; pin exact commits and check licenses before any reuse. Implement independently; no external code or assets imported.

| ID | Source | Finding → OpenRC decision |
| --- | --- | --- |
| R01 | [NASA Glenn: flight equations with drag](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/flight-equations-with-drag/) | Quadratic resistance and terminal equilibrium provide analytic fixtures; use air-relative velocity and density. |
| R02 | [NASA Glenn: velocity during recovery](https://www.grc.nasa.gov/www/k-12/VirtualAero/BottleRocket/airplane/rktvrecv.html) | Reference area controls settling speed; preserve physical diameter and mass as explicit parameters. |
| R03 | [RocketPy Parachute API](https://docs.rocketpy.org/en/latest/reference/classes/Parachute.html) | Explicit CdS, lag and shape-dependent drag; separate packed/line-extension/inflation phases and tune toy CdA independently of rocket-scale defaults. |
| R04 | [RocketPy flight.py](https://github.com/RocketPy-Team/RocketPy/blob/master/rocketpy/simulation/flight.py) | Trigger processing and delayed inflation are discrete flight phases. Adopt event sequencing, not adaptive stepping or rocket-specific laws. |
| R05 | [OpenRocket recovery documentation source](https://github.com/openrocket/openrocket/blob/unstable/docs/source/user_guide/advanced_rocket_design.rst) | Ideal drag differs from real canopy behavior; require calibration and avoid universal Cd claims. |
| R06 | [JSBSim FGWinds.cpp](https://github.com/JSBSim-Team/jsbsim/blob/master/src/models/atmosphere/FGWinds.cpp) | Exposes total wind NED and an independent weather seed. Use existing immutable OpenRC weather and accepted clock, not per-toy weather randomness. |
| R07 | [ArduPilot SITL SIM_Aircraft.cpp](https://github.com/ArduPilot/ardupilot/blob/master/libraries/SITL/SIM_Aircraft.cpp) | Accessory updates are separated from aircraft simulation; inspected parachute section contains an aerodynamic drag TODO. Inspiration for lifecycle only, not a validated drag model. |
| R08 | [Macklin, Müller, Chentanez: XPBD (2016)](https://doi.org/10.1145/2994258.2994272) | Compliant constraints address timestep/iteration-dependent stiffness. Candidate for optional detailed suspension only after simple visual pendulum is evaluated. |
| R09 | [Godot fixed-tick interpolation](https://docs.godotengine.org/en/stable/tutorials/physics/interpolation/physics_interpolation_introduction.html) | Decouple fixed physics from variable render rate; initialize/reset interpolation on spawn and restart. |
| R10 | [Godot MultiMesh optimization](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) | C++ can submit linear instance buffers in one call. Measure ordinary shared meshes first because four toys may not justify batching complexity. |
| R11 | [Godot godot-cpp](https://docs.godotengine.org/en/latest/tutorials/scripting/cpp/about_godot_cpp.html) | Official native binding approach; reuse pinned OpenRC GDExtension ABI and toolchain, not latest external binaries. |
| R12 | [Glenn Fiedler: Fix Your Timestep](https://new.gafferongames.com/post/fix_your_timestep/) | Bound timestep and catch-up workload; never feed render delta into authoritative law or change parent 240 Hz clock. |
| R13 | [FAA Glider Flying Handbook](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/glider_handbook) | Soaring-weather reference index, including thermals; informs scenarios, not a calibrated thermal law. Reuse OpenRC's existing circulation. |
| R14 | [Unity parachute simulation demo](https://github.com/N3VERS4YDIE/parachute-simulation) | Visible release and descent provide interaction inspiration. Reject its empirical drift shortcut: integrate local air velocity instead. |

Additional alternatives screened: [Godot Jolt](https://github.com/godot-jolt/godot-jolt) (native rigid bodies, but not an appropriate second authoritative physics world); [Müller's cloth tutorial](https://matthias-research.github.io/pages/tenMinutePhysics/14-cloth.html) (potential optional visual exploration). Neither becomes a dependency.

The [source audit, experiment and visual references](../research/toy-parachute-2026-12-12.md) explain the accepted changes, the limits of the numerical evidence and the newer main-branch controls to repeat on integration.

## 11. Definition of done and open decisions

Done means a pilot can enable the accessory on every qualified fixed-wing route, choose 1–4 individual colors and sizes, save the build, assign controls, release toys in free flight, observe convincing wind/thermal-driven descent and durable landings, restart without residue, and reproduce the behavior in a recording; disabled builds and ordinary airplane flight remain unchanged. Native execution must be real and qualified where advertised, with an explicit reference fallback elsewhere. Evidence must establish compatibility, appearance and performance separately.

**Maintainer review at TPD-01.** Confirm capacity three by default, S/M/L calibration inputs, release timing, cancellation feedback, keyboard mapping, mount evidence and performance targets. Keep the initial carrier uncoupled. Require SF/ONE review of the proposed precommit participant and FL review of the enabled format before enabling it in flight. Qualify a supported installation only after the corresponding receipts exist.

## 12. Night flight, autonomous toy lighting and optional show effects (TPD-N)

**Proposed extension.** The first night milestone covers Firefly, Twin LED and Lantern with a reliable fallback. Festival is opt-in after core illumination qualification. TPD-N work is independent of daylight admission. The [audit of newer main lighting work](../research/toy-parachute-2026-12-12.md#integration-base) identifies controls to repeat on the integration commit.

### 12.1 Product experience and feature catalog

At dusk or night, let the pilot follow the lights of individual toys from separation to touchdown. Their miniature lamps remain independent of the carrier switch. Treat the battery pack as a visible detail. A separate pod status light is optional.

| Preset (proposed catalog v1) | Hardware / pattern | Stage behavior |
| --- | --- | --- |
| Dark / None (default) | No optional lighting hardware | Original daytime/night silhouette, no cost |
| Firefly | One payload lens, selectable color, gentle pulse | Starts at release; soft steady marker after landing |
| Twin LED | Two small payload LEDs, matching or contrasting colors, steady or slow alternating pattern | Both independently identifiable; steady on ground |
| Lantern / Canopy Glow | One small upward-facing warm-white or RGB lamp illuminates the underside; optional dim payload marker | Starts after line extension; illumination ramps with inflation; reduces or extinguishes upward lamp when collapsed |
| Star Canopy | Three or four low-power emissive points distributed on the canopy rim; no direct light per point | Rim positions follow deformation; fade into a subtle ground marker at collapse |
| Aurora | Upward canopy lamp with two slowly blended colors | Smooth change without a full-screen flash |
| Festival | Firefly or Twin LED plus one tiny cosmetic sparkle on inflation | No continuous sparks, no flame/smoke/damage; requires show effects enabled and scene grant |
| Custom | Bounded combination of the above supported hardware and pattern choices | Same strict limits; no arbitrary shader, scripts, sequence payload or imported lights |

Default to **None** on every build. For a selected lit preset, start with AUTO. Try a gentle 1.2 s pulse for Firefly and a 2.4 s alternating cycle for Twin. A real projected lamp requires an upward-lamp configuration and a grant. Tune these visual choices on the admitted renderer.

More ideas, gated behind measured value: a small glowing pod window when loaded, soft door-ready indicator during opening, a two-tone canopy edge, subdued touchdown twinkle, soft lantern glow through fabric. Do not add an arbitrary searchlight, projected target, fireworks explosion, dynamic fire, flame, volumetric beam, global exposure override, persistent sparks or an emitter on every suspension line. Never change toy position in order to make it easier to see.

### 12.2 Verified OpenRC lighting architecture — reuse matrix

Inspected existing code and the current guide on the branch, not merely proposed file names. The existing aircraft implementation is a strong source of shared primitives but not a generic detached-object rig.

| Existing owner / source | Observed contract | Required reuse / restriction |
| --- | --- | --- |
| [Aircraft lighting guide](../AIRCRAFT-LIGHTING.md) and [night qualification](night-flight-lighting.md) | Removable physical LED kit, Classic RC/Night Radian/Neon/Festival, local exposure, world grants, isolated preview, reduced flashes | Follow the same user conventions and visual vocabulary; do not duplicate a second lighting settings page. |
| [LightingProfile](../../app/render/lighting/lighting_profile.gd) | Strict aircraft v1/v2, preset rev 2, up to 32 zones, two enabled effects, fixed aircraft semantic zones and wingtip anchors | Reuse pure field validators/pattern schema only through a reviewed common helper; do not pass invented toy zone IDs into the aircraft-only validator or modify old preset bytes. |
| [LightingPatterns](../../app/render/lighting/lighting_patterns.gd) | steady/breath/pulse/chase/wave/rainbow/segments/sequence; 240 Hz clock; resolve/sample/uniforms and sRGB handling | Reuse pattern evaluation and color conversion with toy-local accepted phase. Initial toy subset steady/breath/pulse/slow alternating, no full aircraft timeline editor. |
| [LightingPolicy](../../app/render/lighting/lighting_policy.gd) | Global low/standard/high, show_vfx, reduced_flashes; effects_allowed and density; reduced flashes maps animated patterns to steady | Consume existing preferences for every toy, including isolated preview. Extend only shared helper if justified. Never bypass accessibility with raw shader pulse. |
| [RGB lamp shader](../../app/render/lighting/rgb_lamp.gdshader) | exposure-aware radiance, min_px, display_cap, local_clock, flash, billboard or oriented VFX | Reuse existing lens/halo appearance and cap conventions. Physical aperture and halo are distinct. Never rely on bloom alone for visibility. |
| [AircraftLightState](../../app/render/world/aircraft_light_state.gd) | auto/all/nav/off; evening at 17:30 civil simulator time, otherwise adapter solar gain; no wall clock | Use shared world automatic-light input, not carrier's selected active_mode or gain after manual override. No new time-of-day law. |
| [AircraftLightingRig3D](../../app/render/lighting/aircraft_lighting_rig_3d.gd) | NightKit bindings, per-aircraft lamp names, gear gates, mode and accepted clock, material write budgets | Do not instantiate this whole rig for each toy. Create a small dedicated presenter using common primitives; no fake aircraft mesh or wingtip names. |
| [LightingVfx](../../app/render/lighting/lighting_vfx.gd) | Two effects, spark/burst/trail; 32 spark capacity per pool, world-space residuals, near/far LOD and magnifier, existing cue/maneuver triggers; requires kit ancestor for births | Extract/reuse generic bounded spark pool and billboard helpers under their owner if necessary; do not fabricate a wingtip, maneuver telemetry or kit. Toy triggers are accepted release/inflation/landing observations. |
| [LightingSceneBudget](../../app/render/lighting/lighting_scene_budget.gd) | One coordinator per World3D; register_owner/submit/apply_scene_budget/unregister; low=0, standard=2, high=4 spill and VFX; one independent strobe grant except low; fitted standard supplemental slot; stable priority/distance/ID, decreases before increases | One toy-subsystem budget owner per flight, not four independent allocators. Non-fitted request limits apply; use only spare grants after aircraft. No separate budget or fitted supplement. No toy real strobe request in v1. |
| [Field lights](../../app/render/world/field_lights.gd) and [raster receiver plan](raster-local-lighting.md) | Native positional light, existing exposure cap, Compatibility field/aircraft spot reservation and receiver fixtures | Upward beam must actually light canopy when granted; test interaction with field and carrier. Never increase global per-mesh limits to mask budget bugs. |
| [Workshop lighting editor](../../app/ui/workshop_lighting.gd), [editor state](../../app/workshop/lighting_editor_state.gd), [sequence edits](../../app/workshop/lighting_sequence.gd) | Existing widgets, validation, pending values and isolated 240 Hz preview | Reuse common palette/control widgets and apply/cancel/undo lifecycle; toy settings belong inside Accessories, not a duplicate aircraft lighting editor. |
| [Presentation envelope](../../app/workshop/presentation.gd) | strict v4 identity and bindings, 64 KiB/8192 node total limits, presentation source paths and accepted tick schedule | Version/pin only as required; older absent lighting remains unchanged; toy appearance must not change physical fingerprints. |
| [Render rules](../../app/render/AGENTS.md) | simulation clock or isolated Workshop clock; no shader TIME; detached rendering | No new real-time timers, GPU-derived physics or shared preview/flight phase. |
| [Display preferences](../../app/app_state/display_preferences.gd) | Existing persisted lighting quality, show effects and reduce flashes | Use existing settings persistence, Keep/Revert semantics and default values. No second preference that conflicts with aircraft global policy. |

Important upstream detail: the current lighting profile and VFX implementation are tied to aircraft semantic anchors, gear and maneuver telemetry. Blindly reusing AircraftLightingRig3D or LightingVfx.configure() on a toy is not an acceptable design. Audit the smallest common extraction, preserve existing shader/source companion identities, run existing FW-RGB regression tests and regenerate only affected source bindings through their owner if needed. Do not silently invalidate saved aircraft appearance.

### 12.3 Workshop specification and persistence

Within Accessories > Toy parachutes, show a collapsed Night lighting section and per-slot editing. A simple Apply to all operation copies lighting settings only, as a single undoable edit; preserve individual canopy colors. Provide preset selector, primary/secondary light colors (opaque sRGB hex and picker), brightness Low/Medium/High (bounded normalized art control), power mode, optional canopy uplight, and optional inflation sparkle. Reveal advanced choices only when applicable. Lighting controls are disabled when the accessory or toy slot is disabled; never discard the user's saved selection on toggle. Each slot preview includes its actual fabric color, upward light direction and collapsed state. Day / Dusk / Night preview, pause/restart demonstration, and reduced-flashes/show-effects state follow existing isolated Workshop preview conventions. Preview never launches a real toy, affects a live flight, or acquires live World3D grants.

Proposed strict, optional presentation record, not an implemented schema:

    toy_lighting:
      format: openrc-toy-lighting
      version: 1
      preset_revision: 1
      slots:
        - slot_id: 0
          preset: lantern
          power: auto
          primary: "#FFE0AE"
          secondary: "#64BFFF"
          brightness: medium
          pattern: breath
          uplight: true
          sparkle: none
          landed: steady

This example shows one slot. Resolve preset revision and all required fields at save. Require one record per equipped slot in stable order, up to four. Limit each to two payload lenses, four rim emitters, one uplight candidate, one cosmetic effect anchor and at most two colors per pattern. Validate exact keys, enums, opaque sRGB hex, hardware/pattern compatibility, finite values and unique IDs. No user-authored shaders, scripts, assets, sequences or arbitrary lamp energy/range.

Keep the proposed 4 KiB and 256-node lighting allowance **inside** the total presentation limits of 65,536 bytes, 8,192 nodes and depth 12. Test the largest existing build. When every slot has None, omit the lighting extension. Fitted hardware set to OFF keeps its appearance and settings. Toggling power or changing color preserves motion. Pin shared accessory assets separately from any aircraft lighting companion. Test the save and migration routes in §4.

### 12.4 Autonomy, activation, clock and lifecycle

Default power choices for a fitted toy: AUTO (same world darkness input as aircraft automatic policy), ALWAYS AFTER RELEASE, OFF. AUTO follows simulator dusk/night and transitions across midnight/daybreak; no use of device time. Carrier's manual L/NAV/OFF mode is independent. While stowed, toy lights are off to avoid glowing through the capsule; optional separately configured pod indicator is presentation-only. No default extra radio channel. Accessibility and global quality controls always override optional effects; no binding that changes physics.

| Accepted toy phase | Light and VFX policy |
| --- | --- |
| STOWED, including door opening | No toy light, phase clock, grant or effect. A separate pod indicator may show the door. Cancellation produces no toy emissions. |
| FREE_FALL | Start the toy clock at accepted separation. Power permits a payload marker only for a fitted lens. No projection or sparks. |
| INFLATING | Ramp the upward light with visible fill. Festival has one eligible cue on accepted entry, subject to grants and accessibility. |
| DESCENDING / climbing in thermal | Independent per-toy deterministic patterns and stable colors; no aircraft gear/throttle/roll coupling |
| TOUCHDOWN / COLLAPSING | Stop births; allow short already accepted world-space residuals to expire; fade canopy projection, keep low steady marker |
| LANDED | Keep a steady fitted locator if powered until restart or exit. Release direct lights. No new weather samples or particle births. |
| RETIRED or disposed | Release grants immediately. Fade the last valid passive silhouette on retirement. Dispose on teardown. |
| Rejected tick or failed reload | Retain the last accepted pose, phase, inventory and valid grants. Suppress new cues. |

Derive age from accepted tick minus separation tick and a stable per-slot phase. The delivery key combines the §7 delivery identity with slot and cue kind. On pause freeze the world, including residuals. Use the independent preview clock only in Workshop. After restore reconstruct continuous effects from accepted age and pinned appearance, reset transients and suppress elapsed one-shots. Invalidate stale callbacks on generation changes. Never infer a release from interpolation or grant acquisition. A committed crash freezes detached lights with the accepted clock and prevents new decorative births. Battery expiry is deferred.

### 12.5 Physical-looking LEDs and optical transport

Use shared passive lens/socket geometry and a projection-aware emissive halo: the unpowered hardware remains visible on the toy by daylight. Two payload LEDs may mount on opposite shoulders or a small battery pack; canopy rim markers are shared emissive points tied to normalized radial coordinates and inflation deformation. No individually instantiated OmniLight3D for each rim LED.

The upward lamp is a small native Godot SpotLight3D oriented from payload toward the currently displayed canopy underside, accounting for swing, deployment and collapsed pose. Derive normalized direction at the presentation boundary, guard zero-length or invalid geometry and hide direct projection until target exists. For v1, choose art-directed bounded range from canopy/line length and cone covering the fabric without painting large parts of the field. Provisional optics for fixtures: 0.35–1.5 m maximum range, 30–55 degree cone half angle, no shadows, low display-capped energy; refine against actual size presets and renderer readback. These are visual tuning bounds, not measured lumen/candela output. Preserve existing exposure and tone mapping; no auto-exposure reset. Light color matches selected emitter, with sRGB handling from shared patterns. Separate physical-looking lens, exposure-capped halo, actual receiver illumination and optional localized emissive fabric fallback.

When a real-light grant is denied, preserve any eligible fitted marker and, if canopy glow is permitted, approximate localized canopy glow using per-instance material/vertex parameters, respecting canopy color, inflation, direction and global policy. This is explicitly a visual fallback, not real illumination; avoid double-counting the material contribution when direct light is granted. The shader may affect only its own canopy and never the carrier or other scene receivers in fallback. When granted, verify with bloom disabled that underside receiver pixels change with light color and orientation. Upper canopy should not become a uniformly luminous opaque disc. A small ground glow may be optional only with a grant; default landed steady marker needs no real light. No shadow map, volumetric light shaft, screen-space flare or additional postprocessing pass.

Reuse the current RGB lamp's capped screen-space visibility and projection concepts. Test ground-pilot view, chase, FPV and the independent preview. Enforce [view ownership](#projection-and-view-ownership) when the aircraft magnifier is active. Check for light spilling on the carrier in a shared world even if the emitter mesh is masked. Compare with the inset closed. Never issue a second lighting request. Preserve ordinary physical illumination in the main scene. Avoid four identical oversized circles or markers through terrain. Far toys may retain a small depth-tested marker as fabric and effects simplify. Camera and LOD changes never influence physical flight or release events.

### 12.6 Sparkles and optional trails — bounded cosmetic effects

Use the Festival/Fireworks precedent and existing spark/burst/ribbon pool implementation as inspiration. Candidate shared extraction: generic presentation-side world-space effect pool taking stable emitter identity, accepted cue, detached position/velocity, color, lifetime, projection and grant. Keep aircraft-specific maneuver detection, kit ancestor tests and semantic anchor mapping in aircraft adapter. Do not fake throttle or roll to trigger toy sparks. Keep particles purely decorative emissive quads, no true combustion, temperature, fire spread, collision or physical light per particle. No external particle dependency.

At most one small cluster of up to eight decorative stars per accepted inflation cue, fading over 0.25–0.6 s. Use deterministic cue and particle indices, detached motion and optional cached wind. Never sample new weather. Keep residuals world-fixed as the toy moves on. If hidden, denied, stale, disabled in Show effects or suppressed by Reduce flashes, consume the cue without a burst. Never replay missed births on re-enable. Consider a ribbon or touchdown twinkle only in a later measured experiment.

### 12.7 Native-first performance, shared world grants and accessibility

Use the [adaptive lighting proposal](adaptive-lighting-budget.md) only once its LB-08c adapter is admitted. Locator, uplight, rim and spark map to classes 2, 3, 4 and 5 respectively. Until then use one non-fitted flight owner in the existing coordinator. Keep the toy caps below as demand limits during migration. Register with only one allocation path at a time. A scalar spare grant alone cannot establish that a canopy spot is safe. Require [typed receiver headroom](https://github.com/bultodepapas/OpenRCsimulator/blob/8d08c1f6adcd31cae3e4f6e65e3b51d93a46f358/docs/plans/adaptive-lighting-budget.md#resource-accounting) for every real uplight. If the current owner cannot prove it, use the local material fallback.

**Proposed Managed mapping.** Level 1 retains a small steady point for a fitted, powered locator only. Keep an unfitted or switched-off lens dark. Level 2 admits the normal locator pattern and halo. Level 3 admits the localized canopy fallback and a possible direct spot. Level 4 admits rim detail. Level 5 admits a bounded inflation cue only with permission and effect capacity. Reduce flashes and the existing power and visibility rules always apply. Under Legacy, use the existing quality choices below. A lamp denied by scene detail cannot regain its effect through fallback.

Use native Godot meshes/materials/Light3D and RenderingServer/MultiMesh where measured. Lighting is presentation-only and should not enter C++ physics kernel or its 240 Hz hot loop. Reference/native physics remains identical with lighting on/off. Prefer data-only fixed arrays, shared meshes and bounded per-instance uniforms; no custom C++ lighting backend until profiling proves a need. No GPU compute or extra thread merely to animate four toys. Cache resolved pattern uniforms, update only changed values, skip hidden/off/settled unused emitters; avoid per-frame dictionary rebuilding and duplicating materials unnecessarily. Use main-thread scene publication, as required by render rules.

Budget proposal:

| Quality | Visible lens/halo | Projected lamp candidates (toy subsystem, granted only) | Sparkle |
| --- | --- | --- | --- |
| Low | Steady or globally allowed slow pattern, inexpensive lens/halo and localized fallback | 0 | 0 |
| Standard | Same marker and canopy material fallback | Request <=1 shared spare steady slot | At most 1 spare effect anchor, half density |
| High | Same marker, finer close-range canopy | Request <=2 shared spare steady slots | At most 2 spare effect anchors, full proposed density |

Request spare capacity only, below protected aircraft and field demands. Use stable ID ties and distance hysteresis within the toy owner. Publish decreases before increases. No fitted supplement, real strobe or second budget for the magnifier. If the allocator cannot preserve protected owners, use only the material fallback. Remove stale owners and denied/offscreen grants promptly. Run a contention case where every spare slot is taken and another where one returns mid-inflation. A grant change must not double the canopy's contribution or create a fresh cue.

Across four toys, at most 24 simple emitters (two body and four rim per toy), two real lights, two active effect anchors and 16 new spark records per simultaneous cue window on High. Reuse a bounded pool for residuals and define exhaustion as dropping the new cue. Keep landed work to visible markers. Target lighting-only added p95 of at most 0.05 ms CPU frame preparation and 0.20 ms GPU at 1080p, inside the §6 limits. Measure allocations, writes, grants and fallback. No toy lighting work on 240 Hz physical steps.

Accessibility: existing Reduce aircraft flashes maps toy patterns to steady base colors and suppresses all toy sparks, pulse, reactive brightness and alternating transitions. No hidden bypass in shader flash uniforms. Default patterns are smooth, slow and low contrast; avoid simultaneous synchronized bright transitions across all four toys and carrier. Adopt conservative nominal cadence <=1 pulse/s per marker, slow alternating and breath patterns; count combined bright area/flash transitions from the whole rendered frame including carrier, close camera and magnifier, not per LED alone. W3C SC 2.3.1 is a useful conservative reference (not a claim of game WCAG certification); if combined flashes cannot be verified within thresholds, use steady fallback and/or further reduce contrast/cadence. No fullscreen flash, saturated red high contrast strobe, or high-frequency override. Reduced flashes and show effects changes apply synchronously in live and preview worlds, and reenabling never catches up past spark cues.

### 12.8 Additional external research and resulting decisions

New sources inspected alongside the internal code review; external docs must be checked against the exact pinned Godot 4.8-beta2 build when implementing.

| ID | Source | Design consequence |
| --- | --- | --- |
| N-R01 | [Godot 4.8 SpotLight3D](https://docs.godotengine.org/en/4.8/classes/class_spotlight3d.html) | A directional cone suits payload-to-canopy illumination; Compatibility has per-mesh spot limits. Use existing reservation and grants. |
| N-R02 | [Godot OmniLight3D](https://docs.godotengine.org/en/stable/classes/class_omnilight3d.html) | Positional lights affect overlapping receiver bounds on Mobile/Compatibility, and per-mesh light counts are limited. Avoid one omni per LED; explicitly test canopy receiver bounds. |
| N-R03 | [Godot 3D lights and shadows](https://docs.godotengine.org/en/latest/tutorials/3d/lights_and_shadows.html) | Different renderer lighting paths and shadow costs; use native shadowless limited direct lights with material fallback, not new global settings. |
| N-R04 | [Godot environment and post-processing](https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html) | Exposure/tonemap/glow determine appearance. Retain existing local exposure and ensure readable marker without bloom. |
| N-R05 | [Godot 3D particle properties](https://docs.godotengine.org/en/stable/tutorials/3d/particles/properties.html) | Lifetime, fixed FPS and visibility bounds affect cost/culling. Prefer existing deterministic pool over independent unbounded particle clocks. |
| N-R06 | [Godot GPUParticles3D](https://docs.godotengine.org/en/stable/classes/class_gpuparticles3d.html) | Native GPU particles are available but require qualified clock/visibility semantics; no new GPU particle system by default. |
| N-R07 | [Godot 3D particle systems](https://docs.godotengine.org/en/stable/tutorials/3d/particles/index.html) | CPU/GPU emitter alternatives exist; four bounded tiny effects favor measured reuse, not a speculative solver or particle backend. |
| N-R08 | [W3C Understanding SC 2.3.1 Three Flashes or Below Threshold](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold) | Adopt conservative flash policies and combined-view verification; existing reduce-flashes switch remains authoritative. |

### 12.9 Detailed phases and subphases

These are added work packages under the original TPD phases, not a separate implementation branch or alternate canonical plan.

| ID | Task / deliverable | Exit gate |
| --- | --- | --- |
| TPD-N01a | Trace real lighting profile, shader, VFX, grant, exposure, preview and identity owners at current base; inspect nested rules | exact integration map; no code yet |
| TPD-N01b | Define preset catalog, hardware/behavior compatibility, strict schema and absent/off identity | reviewed fixtures for all presets and 4-slot maximum |
| TPD-N01c | Specify independent power and accepted-phase event contract; review accessibility and aircraft priority | state table, fault/replay and grant design approved |
| TPD-N02a | Extend accessory presentation persistence and dependency pin, no physical schema changes | legacy identity and disabled hashes preserved |
| TPD-N02b | Workshop simple controls, per-slot color/brightness/power, apply-all, pending invalid values | save, undo, copy, recovery and import tests |
| TPD-N02c | Day/dusk/night preview, isolated clock, packed/inflated/collapsed examples | no live state or world grant contamination |
| TPD-N03a | Shared passive lens/socket and marker halo using existing shader/pattern conventions | visible hardware OFF, stable color and correct exposure |
| TPD-N03b | One/two LED and rim marker geometry, shared mesh, deterministic phase | four different colors, no carrier attachment after release |
| TPD-N03c | Native upward spotlight plus per-instance canopy fallback and receiver oracle | real underside illumination when granted, correct axis/color and no double-counting |
| TPD-N03d | AUTO/ALWAYS/OFF, day/night clock and landing behavior | pause/restore/restart/aircraft switch independence |
| TPD-N04a | Shared world budget adapter with low priority, stable candidate order, quality policies | no aircraft grant regression, no cap overshoot |
| TPD-N04b | Culling, projection-aware halo, LOD, inset isolation and shared-world lighting | readable main view, zero detached inset draws or extra grants, no physics change |
| TPD-N04c | Caching, per-instance uniforms, resource pooling and no disabled work | paired cost and allocation receipt |
| TPD-N05a | Extract generic sparkle pool only where existing owner boundaries require it; maintain aircraft behavior | current FW-RGB tests pass and source identity impacts recorded |
| TPD-N05b | Implement opt-in accepted inflation sparkle, stable seed/event dedup and world residuals | one bounded cue per toy, no retrigger after grant/setting change |
| TPD-N05c | Integrate Reduce flashes and show effects, including shader uniform override | immediate steady markers, zero new effects, no hidden bypass |
| TPD-N06a | Record/freeze visual config, release epoch and cue identity; restore/replay policy | exact physical replay unchanged, presentation phase reconstructs |
| TPD-N06b | Fault/reload/reset/teardown, settled markers and stale owner cleanup | no leaks, stale lights, signals or world particles |
| TPD-N07a | Receiver fixture, near/far readability, dusk/daybreak, carrier and field contention | deterministic grants, optics and visual evidence across renderers |
| TPD-N07b | Real hardware day/night A/B, four Lantern/Festival mixed and maximum load | measured subset and overall budgets, report variance and fallbacks |
| TPD-N07c | Accessibility combined-frame review, keyboard/gamepad preview, localization and pilot feedback | no unverified high-contrast flashing; steady fallback where needed |
| TPD-N08a | Update owning user guide, profile/limitations, release notes and rollback review | feature opt-in, core night release and optional Festival separately admitted |

N01 precedes N02 and N03. Start N02 on the frozen TPD-02 schema. N03 uses TPD-05 geometry and snapshots. N04 integrates grants and repeats the newer landing-beam regression controls from the [integration check](../research/toy-parachute-2026-12-12.md#integration-base). N06 requires TPD-06 recording and lifecycle. Run N07 for the integrated core after N02–04 and N06. N08 also needs TPD-07. N05 requires N04 and an FW-RGB baseline. If Festival ships, repeat N06–08 with N05 enabled. Core markers always honor Reduce flashes, even with N05 omitted.

### 12.10 Acceptance tests, evidence and adversarial review

| Fixture / campaign | Required observation |
| --- | --- |
| Recipe and identity | None/absent preserves legacy identities. Fitted OFF survives save, shows passive hardware and requests zero grants. Color, power and quality never change motion. Four profiles round-trip. Reject invalid keys, hex, counts and presets. Apply-all is one undo. |
| Day/night transition | Fixed dusk, moonlit night, midnight, dawn, moving world clock, no civil clock and manual carrier OFF/ALL; toy AUTO uses shared auto input; ALWAYS and OFF respected. |
| Release event | 1–4 markers activate on correct accepted slot tick, body/rim mounts follow separate falling toys, no light left attached to plane, canopy ramp follows inflation; no emissions before allowed state. |
| Optical receiver | OFF, halo-only, real-light-only and fallback captures at same pose/exposure with bloom disabled; compare unclipped linear RGB on underside target, color channel dominance on gray, reversed axis and out-of-cone controls. Follow existing raster receiver fixture's noise/attenuation method; validate art-directed aperture/energy separately from photometry. |
| Collapsed toy | After touchdown no orphan upward beam or floating LED, steady marker remains with landed pose, no recurring weather/physics/effect births. |
| Shared budgets | Active aircraft ALL/NAV, fitted supplemental slot, field lights, companions if supported, four toys, multiple cameras, low/standard/high transitions; toy grants never displace protected sources; no oversubscription or stale grant. |
| Effects | Grant denial/reenabling, offscreen, dropped frames, skipped cue, pause, rewind, restore, crash, domain exit, failed reload; no duplicate or backlog burst; reduced flashes/show effects suppress immediately. |
| Accessibility | Combined bright transitions and screen area across four toys + aircraft, close camera, magnifier and exposure extremes; steady safe fallback if thresholds not qualified. |
| Renderer | Compatibility/OpenGL with bloom disabled, Mobile/Metal, Forward+ where admitted; 1080p first and native Retina per repo rules; no visibility dependent on HDR glow. |
| Performance | 0/1/4 toy markers, 4 lit+landed, 4 uplight candidates, competing aircraft grants, High Festival, low-end quality; paired day/night and off/on at same scene/time/camera/physics; distinguish CPU render, GPU, shader writes, draw calls, allocation, grants and physical tick costs. |
| Lifetime | Repeated Workshop preview edits, return to flight, resets, new fields and failed launches; no leaked World3D owner, Light3D, material, pool, signal or particle residual. |

Reuse existing tests where applicable: [lighting profile](../../app/tests/test_lighting_profile.gd), [hidden lamps](../../app/tests/test_lighting_hidden_lamps.gd), [fleet attachment](../../app/tests/test_lighting_fleet_attachment.gd), [spill receivers](../../app/tests/test_lighting_spill_receivers.gd), [field lighting](../../app/tests/test_landscape_lighting.gd). Proposed dedicated fixture names: test_toy_lighting_profile.gd, test_toy_lighting_clock.gd, test_toy_lighting_budget.gd, test_toy_lighting_receivers.gd, test_toy_lighting_lifecycle.gd. Confirm naming, runner, scoped rules and test ownership before creating. Do not claim these new tests already exist.

Retain compact evidence with exact commit, engine/backend/renderer, field, civil/solar inputs, exposure, camera, resolution, quality, grant receipt and slot profiles. Separate visual appearance, real receiver illumination, accessibility, software correctness and real-device performance. Independent review should specifically attack shared shader regressions, source-pin compatibility, dual-world preview leakage, budget priority, effect cue duplication, aircraft manual switch coupling and hidden flashes. No rendered evidence collected in this planning pass.

### 12.11 Release decisions, limits and first implementation action

Keep night hardware opt-in. Admit Firefly, Twin and Lantern only with receiver, accessibility and fallback evidence. Keep rim lighting and Aurora optional. Gate Festival independently. When flash behavior is unverified, force steady markers and suppress sparkles. Document the measured renderer coverage and art-directed nature of the lighting. N01a may run alongside TPD-01a. Keep native simulation, the weather law, saved aircraft light kits and the engine pin unchanged by lighting work.
