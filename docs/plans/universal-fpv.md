# Universal FPV, gimbal and autopilot-style OSD

Every vehicle family has a forward FPV view. This plan covers what is still missing: cockpit and tail positions, usable cockpit interiors and glass, stabilized gimbal modes, controller axes for the camera, shared telemetry for every family, and INAV-style and ArduPilot-style OSD screens.

**Owner:** CAM, with HUD, UI/input and each vehicle owner. **Prefix:** `CAM-FPV-00…08`. It carries out CAM-11/13 and the reusable parts of DR-31. CAM-12 keeps lens distortion. [Registry](../TRACKS.md) · [Boundaries](../decisions/fpv.md) · [Camera views](camera-views.md) · [Quad OSD and racing](drone-racing.md)

## 1. Product outcome and scope

### Current behavior

| Family | FPV today | Owner in code |
| --- | --- | --- |
| Airplanes | Nose view on all 20 configurations: 12 Home airplanes, 5 Mega Stick variants and 3 hidden glow Stiks. The historical X8 ID also resolves. The lens sits 40 mm ahead of a measured nose or shaft point, with 90° horizontal FOV, 0.03 m near plane and ±12° yaw / ±8° pitch. Each mount is tied to the SHA-256 of its model manifest, so a changed model loses FPV until its entry is renewed. | [Stock mounts](../../app/render/camera/fpv_stock_mounts.gd) · [gimbal](../../app/render/camera/fpv_gimbal.gd) · [rig](../../app/render/camera/camera_rig.gd) |
| Helicopter | Rigid 90° forward view on the stock HX-700 visual | [helicopter_main.gd](../../app/helicopter_main.gd) |
| Blimp | Rigid 90° forward view, rebound when the skin or scale changes | [airship_scene.gd](../../app/vehicles/airship/airship_scene.gd) |
| Trucks | Rigid 90° view from a virtual bracket above the front bumper, for any catalog car with a `Bumper_F` mesh (all four). The FPV test covers the MT8 and Monster Car 2, not the Sendero 318 or Névé 360. | [ground_camera.gd](../../app/vehicles/ground/ground_camera.gd) |
| Quad | Its own rigid camera with tilt and FOV control, and a 27-element OSD | [Camera](../../app/vehicles/multirotor/multirotor_camera.gd) · [OSD model](../../app/vehicles/multirotor/osd_model.gd) |

In a running airplane press **3**, hold the right mouse button and drag to look, and press **Backspace** to recenter. Mouse input is stamped for the next accepted tick and the joints move at 90°/s on accepted ticks, so the result does not depend on frame rate. A pause, menu or focus loss holds the attained aim. The airplane rig composes the lens with Godot transforms, and an expanded-axis reference is selectable in fixtures. No C++ pose evaluator exists. [November evidence](../research/universal-fpv/2026-11-28-main.md)

`app/render/fpv/` does not exist. There is no shared telemetry adapter, no OSD outside the quad, no cockpit or tail mount, no stabilized gimbal and no camera-axis input.

### User-facing configuration

| Choice | Target behavior |
| --- | --- |
| Mount | Nose, Cockpit or Tail, offered only when admitted for that aircraft. Overrides are saved per vehicle and mount and never change physics. |
| Camera | Fixed or manual pan/tilt. Stabilized modes appear only for axes the mount can achieve. |
| OSD | OpenRC, INAV-style or ArduPilot-style. Style changes presentation only. |
| Screen | Minimal, piloting, navigation and custom layouts, adapted to vehicle capabilities |
| Presentation | Horizontal FOV, permitted tilt, character-grid or HD treatment, safe area, element visibility and position, text scale, units |
| Cockpit glass | Clear or Realistic. Posts, frames and useful interior stay visible in both. |
| Gimbal controls | Angle or rate input, sensitivity, inversion, limits, recenter, follow/lock, active source |
| Telemetry | OpenRC simulation first. Unavailable fields say so. An external source must identify its firmware and connection. |

Camera view, gimbal mode, OSD screen and vehicle flight mode are four separate choices. Existing defaults and shortcuts keep their behavior.

### Delivery boundaries

The full release needs the aircraft positions in §3.2, usable cockpit structure and glass, gimbal operation, both OSD styles, persistence and family coverage. Fixed FPV with reliable core telemetry is a useful intermediate release.

Outside this plan: working cockpit instruments, VR, a second simultaneous viewport, a video-link model, automatic navigation, gimbal mass, and live firmware control. Head tracking and ROI tracking may later use the same camera command source. Cosmetic analog noise must not create invented link measurements. Nothing here changes the 240 Hz physics.

## 2. What to reuse, adapt and keep separate

| Existing component | Use | Needed change |
| --- | --- | --- |
| [Shared optics](../../app/render/camera/fpv_optics.gd) and [camera rig](../../app/render/camera/camera_rig.gd) | Pose composition, mount admission, view selection, one history cut | Per-mount selection and settings |
| [Quad OSD model](../../app/vehicles/multirotor/osd_model.gd) and [painter](../../app/vehicles/multirotor/osd_painter.gd) | Outlined text, tapes, ladder, home arrow, units, layout validation | Extract primitives. Keep controller constants, motor arrays, arm-home logic and race statistics behind the quad adapter. |
| [Quad HUD](../../app/vehicles/multirotor/multirotor_hud.gd) and [OSD panel](../../app/vehicles/multirotor/osd_settings_panel.gd) | Settings interaction, cached redraws, visible save failures | Race results, countdown, arming help and crash messages stay with the activity |
| [Overlay telemetry](../../app/render/overlays/telemetry.gd), [units](../../app/render/overlays/units.gd), [navigation data](../../app/render/overlays/navigation_data.gd) | SI calculations and measurement distinctions | Feed detached samples. The overlay manager's snapshot is fixed-wing only. |
| [Overlay settings](../../app/render/overlays/overlay_settings.gd) and [dialog](../../app/ui/overlays_dialog.gd) | Positions, lock/reset, presets, preview | A separate FPV layout context that keeps the player's non-FPV layout |
| [Battery sensors](../../app/render/overlays/battery_sensors.gd), [alert policy](../../app/render/overlays/alert_policy.gd), [alert audio](../../app/render/overlays/alert_audio.gd) | Observed battery readings, alert priority, single playback | Family-specific sources. Do not copy quad voltage thresholds to every pack. |
| [Controller actions](../../app/input/controller_actions.gd) and [camera settings](../../app/render/camera/camera_settings.gd) | Semantic actions, validation, saved preferences | Continuous camera axes and source arbitration. Today camera actions are presses only. |
| [Model registry](../../app/aircraft/model_registry.gd) and aircraft builders | Validated datum, real nodes, canopy/frame/cockpit geometry | Mount and visibility bindings through the owning asset pipeline |

Extraction must start from what the quad OSD does today. Some Custom elements depend on a visible parent, analog style keeps some color, speed is 3-D magnitude, and home, G and statistics observe rendered updates. [Element disposition](../research/universal-fpv/2026-11-22-osd-deep-dive.md#all-27-elements-disposition) · [Widget reuse map](../research/universal-fpv/2026-11-22-osd-deep-dive.md#2-reuse-the-widget-data-preserve-its-owners) · [Source inventory](../research/universal-fpv/2026-11-22-audit.md#2-reuse-and-gap-inventory)

`app/telemetry/` is opt-in application analytics, not an instrument bus. This plan adds no analytics.

## 3. Architecture and engineering contracts

The family owns the drawn body and accepted observations. A pure calculation gives the optical pose and achieved joints. One active `Camera3D` owns the projection. The OSD draws from detached samples.

### 3.1 One adapter per vehicle family

The proposed `FpvVehicleAdapter` is read-only. It supplies vehicle identity, session generation, accepted tick and time, pause/crash state, the drawn pose, mount metadata, available measurements and lifecycle events. It never changes inputs, runs a second plant or controller, interpolates the body a second time, or rewrites a recorded tape. A failed vehicle replacement leaves the previous adapter and camera intact.

Each activity keeps its one camera writer. Fixed wing, helicopter and blimp use `CameraRig`. Ground and quad have dedicated writers. The ground adapter must use the final displayed chassis basis, because the quaternion slots in its drawn state still hold the current tick. Keep deliberate restrictions such as `fixed_pilot_eye`.

### 3.2 Mounts, frames and optical geometry

A full mount descriptor (proposed) has a stable ID, model revision, position, frame, structural attachment, orientation, gimbal axes and joint order, neutral, limits, rates, FOV, near plane, mesh/material bindings and provenance: authored, derived, estimated or user override. The code has a smaller form: ID, transform, FOV, near plane, look limits and provenance, keyed by manifest hash.

- Use NED world, FRD body and body-to-NED quaternions, and convert at `frames.gd`. Keep the model datum separate from the CG, so a fuel change does not move the lens through the fuselage. Apply imported transforms and Workshop scale once.
- Check with independent expected axes, including translated mounts and noncommuting rotations such as a 90° bank with mount yaw and pitch. `q` and `-q` must agree and zero quaternions must be refused. A round trip alone cannot expose two frame errors that cancel.
- Prefer an authored mount, then a bounded estimate with its provenance shown. Without trustworthy bounds, report an unsupported mount. Never place a camera at an arbitrary origin.
- The quad's `camera_mount` node takes precedence over its prepared fallback.
- Horizontal FOV is the user value. Derive vertical FOV from the actual picture rectangle. Never call a wide rectilinear view a calibrated fisheye. CAM-12 owns overscan and distortion.
- Onboard cameras do not use the chase boom's terrain push-out. Visibility changes affect render meshes only, never colliders or other cameras.

#### Aircraft positions and catalog coverage

Owner's rule: a cabin plus a suitable conventional fin gives **Nose + Cockpit + Tail**. A cabin without a suitable tail gives **Nose + Cockpit**. No cabin gives **Nose only**. Do not invent wing or winglet cameras.

| Airplane | Required positions | Remaining preparation |
| --- | --- | --- |
| `jensen-das-ugly-stik-60`, `stik-electric-6s`, `stik-glow-61fx-2t`, `stik-glow-55ax-2t`, `stik-glow-fs64v-4t` | `front` | None beyond qualification. The cabinless rule excludes the Stik's possible tail position. |
| `gp-extra-300s-60` | `front`, `cockpit`, `tail` | Eye space, pilot occlusion and paint-dependent glass |
| `p51d-mustang-120` | `front`, `cockpit`, `tail` | Pilot, armour and coaming clearance, large propeller envelope |
| `f4u-corsair-250` | `front`, `cockpit`, `tail` | Inward faces and every offered livery |
| `sebart-avanti-s-a200-p100rx` | `front`, `cockpit`, `tail` | Imported cockpit, frame, glass and fixed fin |
| `turbo-lumber-evolution` | `front`, `cockpit`, `tail` | Cabin glass exists. Interior and posts need asset work. |
| `moonrunner-x99` | `front` | None. `canopy_hatch` is an equipment cover, and the propeller is at the rear. |
| `extra-300-electric`, `big-gasser-123`, `guaro3d-twin-porter`, `mega-stick` and its five variants | `front` works. **Cockpit and tail are not classified.** | These joined the catalog after the November audit. Apply the owner's rule to each before freezing the release matrix. |

The audited airplanes need 18 selectable position pairs plus 3 hidden Stik pairs. A missing required stock position blocks the full release. New imports may offer only the positions they support. [Audit matrix](../research/universal-fpv/2026-11-22-aircraft-camera-mounts.md#2-complete-airplane-matrix) · [Installed mounts](../../app/render/camera/fpv_stock_mounts.gd) · [Catalog](../../app/app_state/aircraft_catalog.gd)

#### Placement, cockpit control and glass

- **Nose (`front`):** on fixed structure, clear of the spinner and propeller sweep across the whole offered FOV in the neutral picture. Never attach the lens to a rotating part.
- **Cockpit (`cockpit`):** an eye inside the real cabin, with posts, frames and useful interior visible. Two look axes, yaw then local pitch, with authored limits and recenter. No independent roll axis. Limit the look envelope to usable interior; do not hide the aircraft.
- **Tail (`tail`):** a forward-facing point high on the fixed fin, clear of the moving rudder. Never bind it to `rudder_hinge`.
- **Clear glass** removes tint and reflections for the cockpit picture only. **Realistic glass** adds restrained tint, highlights and supported reflections, with its own strength setting. An expensive reflection technique is not required.
- Keep glass separate from structure at surface level. Use instance-local materials and restore the exact prior state on exit, because builders cache materials and paints replace overrides. If paint changes during FPV, recompose against the new base appearance. Do not add a second scene render for glass.
- Coordinate render layers with the magnifier and crash debris. The model manifest has a closed field set, so bindings need a versioned extension or an identity-bound companion.
- Transparent sorting and reflections differ by renderer. Qualify glass with prop blur, smoke and exposure on each supported renderer. [Renderer limits](../research/universal-fpv/2026-11-22-aircraft-camera-mounts.md#5-renderer-evidence-and-limits)

### 3.3 Telemetry contract

The proposed `FpvTelemetryFrame` carries schema version, vehicle/session identity, source identity and generation, accepted tick and sample time. Each measurement has a value, unit, availability (valid, unavailable, stale, failed), provenance (simulation, sensor model, estimate, external), its component instance and, where relevant, a datum.

| Group | Distinctions to keep |
| --- | --- |
| Motion | Horizontal groundspeed, 3-D speed, signed forward speed and vertical speed. The quad shows 3-D speed today. Airspeed carries its kind: OpenRC's true airspeed must not appear as the EAS that ArduPilot requests. |
| Orientation | Vehicle heading, course over ground, body attitude and camera attitude. Course is unavailable near zero motion. |
| Height | Datum altitude, AGL and home-relative altitude. MSL needs a georeference. The quad's AGL must not become an ArduPilot-style home altitude. |
| Home | Origin, policy and generation. Quad home follows the accepted arm event. Other vehicles use the accepted session start. Distance to the pilot is a different measurement. |
| Energy | Pack and cell voltage, current, charge, power and fuel per instance. Separate estimates from measurements. |
| Derived | Specific-force magnitude versus signed load. Instantaneous versus rolling efficiency, with window and validity. |
| Mode | The actual controller, arming and interlock state. Style cannot invent ACRO, AUTO or RTL. |
| Optional sensors | GPS, RSSI, LQ, VTX and ESC data only from an explicit source. A connected USB radio is not a link measurement. |
| Activity | Race, drivetrain and rotor data are extension groups. The race session keeps scoring authority. |

- An unknown value never becomes zero, and a real zero (north, zero current, the equator) stays valid. Reject non-finite values at the adapter. Decode protocol sentinels before scaling.
- Freshness is per stream. Fresh GPS must not refresh stale attitude. Local sample age follows simulation time and freezes in a pause. External freshness follows reception time.
- Keep simulation, source, reception, imported-log and video clocks separate. Gaps and source changes break interpolation.
- Numbers refresh at a bounded rate, starting at the current 10 Hz. Horizon and markers use the same frame's drawn pose. Latch committed events so one shorter than 100 ms is not lost.
- One owner observes each source. OSD and widgets share it, so there is one battery integration, one alert stream and one statistics credit. Closing one consumer cannot reset an estimate another still uses. Hidden elements stop formatting, but alert truth continues.
- Keep a held battery reading's original timestamp. Do not present simulator state of charge as a radio observation.

### 3.4 Gimbal and input authority

| Mode | Behavior | State |
| --- | --- | --- |
| Fixed | Rigid, full vehicle roll, no smoothing | Shipped (helicopter, blimp, trucks, quad) |
| Manual pan/tilt | Axes move relative to the mount | Shipped on airplane noses, mouse only |
| Stabilized, yaw follow | Pitch and roll hold the horizon. Yaw follows the vehicle heading plus an offset. | Open |
| Stabilized, yaw lock | As above with a world yaw target within travel and rate limits | Open |
| Recenter | Slews to neutral. A reset may snap under one cut. | Shipped on airplane noses |

- A two-axis mount cannot cancel arbitrary roll. Offer only what the mount can achieve and show the remaining error and limits. Defaults are simulator presets, not a commercial gimbal.
- Authority: an open menu first, then the selected camera source. Flight input keeps its own authority. Never take the flight sticks by default.
- Rate input stops on release, disconnect or focus loss and holds the last valid target. Recovery must not resume movement or rearm a vehicle.
- Advance joints from each family's *final* acceptance. For ground that is the session's `tick_advanced`, not the kernel's `stepped`, because the session can still roll back. Refused ticks use no commands. Catch-up ticks keep their order. A fault in the camera observer holds the last view and never refuses a physical tick.
- For an external gimbal, a request, an acknowledgement, observed ownership and achieved attitude are four different states.

### 3.5 OSD profiles and projection

Use one element registry and one telemetry and alert pipeline. A profile chooses names, glyphs, grid, formatting, layout and message style. It cannot change physics, availability or controller authority.

| Layer | Contract |
| --- | --- |
| Observation | Family adapters give detached values. Controller constants, scoring and arming stay with their owners. |
| Element | A stable ID with its inputs, capabilities, placeholder policy, declared dependencies, footprint and refresh class. It cannot read a session. |
| Profile/screen | A versioned map to formatting, units, layout and message policy. It keeps unsupported choices and explains them. |
| Rendering | The quad painter for the vector path. A character-cell path for firmware-style grids. Both use the same evaluated values. |
| Editor | The same evaluation and composition as live drawing, with isolated preview states |

- A new element must work with its own data. Showing current, power, efficiency, vario or up/down must not need another visible element, unless declared as a compound.
- Profile, renderer, screen, grid, palette and units are separate settings with an admitted combination list. A system-font HUD at 12 Hz is not a character OSD.
- INAV-style: documented default plus three alternate screens. ArduPilot-style: positioned panels, selectable screens and aviation units. Verify defaults against a pinned, compatible firmware and configurator pair. Independently inspected default branches are not a compatible pair. Font or artwork reuse needs its license and provenance.
- Keep two horizons apart: the *attitude instrument* shows vehicle roll and pitch, and the *camera-aligned horizon* projects the level plane through the actual lens. Home relative to the nose also differs from a marker in the picture. Handle targets behind the camera, off-screen and near vertical.
- The displayed picture rectangle, including letterboxing, owns projection. A fixed 16:9 canvas is not enough.

**Screens and messages.** Each profile has a deterministic table for screen selection, temporary overrides, arm/disarm/failsafe events and recovery. A screen change never changes flight mode or camera. Critical warnings stay visible through statistics screens. Expired notices are separate from active conditions. Equal-priority messages rotate fairly and overflow is shown. Do not apply quad arming or throttle-stick dismissal to cars. Statistics screens read the existing service and never create a second flight record.

**Redraw and layout.** Keep static tapes, moving geometry, numbers and messages in separate layers. Redraw when value, source, profile, font, units, scale, picture size or projection changes, and clear the old footprint. Check footprints in two dimensions before flattening: a two-cell value at x = 29 on a 30-column grid overflows and must not wrap. Bound every cache. Off means no formatting or drawing.

**Settings.** Keep non-FPV widget positions and existing quad OSD preferences. Migrate the quad file explicitly, because its writer keeps only known keys and would drop a future schema. Keep unsaved edits after a failed save and never overwrite a newer schema. [OSD evidence and cases](../research/universal-fpv/2026-11-22-osd-deep-dive.md#5-verification-to-reuse-and-add)

### 3.6 Settings, lifecycle and replay

Save the mount ID per vehicle and check it against the model revision. Save FOV, gimbal and glass per mount. Each family keeps its own first view. Direct and automation launches ignore personal preferences. An invalid saved mount never borrows another model's coordinates.

| Event | Required result |
| --- | --- |
| Enter or leave FPV, change mount or FOV | Place the final pose, then one history cut. Rates clear. Telemetry, home, battery windows, alerts and statistics continue. |
| Pause, menu, focus loss | Hold pose and telemetry time. Stop camera rates. |
| Reset or accepted replacement | New generation. Mount, home and camera history reset. Snap to the new pose. |
| Refused reset or replacement | Keep the previous vehicle, camera, preferences and recording |
| Crash | The activity owns the outcome. When a live mount disappears, cut to orbit. FPV on a moving wreck needs an admitted wreck pose. |
| Replay seek | Rebuild or reset presentation state, then one cut |

View, profile and gimbal commands never change physical replay. Reproducing camera movement is a separate optional sidecar bound to the log identity. Verify exact physical replay with the original engine, backend and package. [Flight-log identity](../FLIGHT-LOGGING.md)

Optional log or video inspection keeps the original data and decoder identity, uses bounded cancellable decoding, and shows gaps instead of an old image. It is not evidence of physical replay or firmware correctness.

### 3.7 External-code adoption boundary

This plan imports no external source, font or ground-control stack. The [20-repository survey](../research/universal-fpv/2026-11-22-github-code-survey.md#integration-decisions) maps each accepted lesson to a packet. Record a file-level license before any reuse.

Optional live, log or DisplayPort input needs bounded parsing with explicit handling of malformed data, overflow, cancellation and reconnect. Never wait on a socket, decode, video conversion or save inside an accepted-tick observer. Recorded sensor injection and a SITL session belong to the firmware track.

### 3.8 Native pose, gimbal and OSD work

| Work | Boundary | Evidence needed |
| --- | --- | --- |
| Pose and optics (01b/01e) | One pure C++ call per displayed pose, float64 up to the render boundary | Compare full pose, FOV and projected landmarks with the GDScript reference. Count call and copy cost. |
| Gimbal (04a/04b/04d) | Previous joints, body attitude, elapsed time, limits and command in; achieved joints, rates and saturation out | Same achieved angles at 30/60/144 render Hz. A refusal uses no command. |
| OSD and telemetry (03a/05a/05e) | Reuse native endpoint readings where meaning and time match. Batch cues in C++ only if measured cost supports it. | Same consumer output on the same input. The 27-element quad baseline is preserved. |

**Packaging (00d).** Prefer presentation methods in the existing GDExtension, if it can load from a cold start in every activity without preparing a physical model. Otherwise use a separately identified presentation extension. Reference FPV stays available where the native payload is absent or refused. Record camera and physics backends separately. [Delivery constraints](../research/universal-fpv/2026-11-28-main.md#native-delivery-constraints)

**Independent geometry fixture.** Origin at NED (100, 200, −20) m, yaw 90° east, level. An offset of (0.5, 0.2, −0.1) m FRD puts the lens at NED (99.8, 200.5, −20.1) m, facing east. A point directly ahead projects to the image center. Repeat with a banked mount, a target behind the eye, a non-square picture and a known shake.

## 4. Phases and subphases

Every packet carries its `CAM-FPV` ID. An open packet needs its implementation and its proof.

### Delivered

| Packets | What exists |
| --- | --- |
| CAM-FPV-00a, CAM-FPV-00b | Source, mount, OSD and 20-repository audits (inspection only) |
| CAM-FPV-02a | Stik nose route with view switching, crash fallback and 48 identical physical checkpoints across pilot and both FPV paths |
| CAM-FPV-02b (nose part), CAM-FPV-04a (nose part) | Nose mounts across the airplane catalog, manual yaw/pitch and recenter |
| CAM-FPV-02c, CAM-FPV-02d (views) | Trucks, helicopter, blimp and quad connected to shared optics |

### Open

[PR #32](https://github.com/bultodepapas/OpenRCsimulator/pull/32) contains a [prototype of cockpit and tail mounts, OSD and native optics](https://github.com/bultodepapas/OpenRCsimulator/tree/1aaf422e8ecbdbf2105f227a552724030385967a). Evaluate each capability separately against the current nose and forward routes. Keep the existing stock mount and replay checks as controls.

| ID | Work | Proof |
| --- | --- | --- |
| CAM-FPV-00b | Pin compatible firmware, configurator and backend pairs for both styles | Reference captures |
| CAM-FPV-00c | Baseline pictures and settings of the quad OSD before it changes: layouts, Custom dependencies, HD/analog, Off, alerts, statistics, menus | 1080p images with asset, font, renderer, clock and camera identity |
| CAM-FPV-00d | Freeze frame contract, native package choice, tolerances and a camera reference independent of physics | Pose/pixel fixtures and a cold-launch matrix per OS and backend |
| CAM-FPV-01a | Full mount, telemetry and command schemas with stable position IDs | Valid and invalid descriptors, cabinless and tailless cases, noncommuting frames |
| CAM-FPV-01b | Finish the quad reference extraction: both mount sources, tilt, shake and legacy picture | Compare with 00c |
| CAM-FPV-01c | Extract painter and formatter primitives behind a legacy wrapper | All 27 IDs, layouts, saves, cadence and pictures preserved. Caches bounded. |
| CAM-FPV-01d | Shared presentation lifecycle and final-acceptance events | Refused ticks, stale async results, failed replacement, one cut |
| CAM-FPV-01e | C++ pose candidate | §3.8 evidence and native export gates |
| CAM-FPV-02b | Cockpit and tail bindings, mount selector, per-mount settings. Classify the nine newer airplanes. | Clearance at every FOV, propeller, paint, fuel and scale |
| CAM-FPV-02c, CAM-FPV-02d | Pilot and target-hardware review, fleet and legacy-image qualification | Recorded configurations |
| CAM-FPV-02e | Cockpit shells, posts and coamings for the five audited cabin airplanes, and both glass modes | Inside and outside, day and night, every paint, exact restoration, 4:3 / 16:9 / ultrawide, near and far clipping |
| CAM-FPV-03a | Family telemetry adapters | All five families, hook on/off, invalid terrain, TAS versus unavailable EAS |
| CAM-FPV-03b | One owner for units, height, home, battery, fuel and efficiency | Closing one consumer, no double integration |
| CAM-FPV-03c | Per-stream validity, event home and timers, generation-aware filters | Valid zero and north, short events, reset on the same tick, overflow, rewind |
| CAM-FPV-03d | Core OSD elements on the shared alert and audio owner | Critical warning during statistics, one audio and statistics credit |
| CAM-FPV-04a | Cockpit joints and asymmetric limits | Known angles and stops |
| CAM-FPV-04b | Stabilization, yaw follow and yaw lock | Banked plane, turning car, residual error, no false roll cancellation |
| CAM-FPV-04c | Continuous camera axes and source arbitration | Radio, gamepad and mouse, modal conflicts, unplug, no stolen flight axes |
| CAM-FPV-04d | Gimbal settings, limit indicator and update policy for every family | 30/60/144 Hz replay, catch-up, refusal, pause |
| CAM-FPV-05a | Element registry, profile manifest, canvas and character rendering | Independent elements, glyph pages, footprint clearing, hidden-work bounds |
| CAM-FPV-05b | INAV-style screens | Grid and glyph captures, declared deviations |
| CAM-FPV-05c | ArduPilot-style screens, altitude and airspeed kinds, aviation units | Screen arbitration, TAS never relabelled EAS |
| CAM-FPV-05d | Layout editor with preview, overlap and bounds feedback, migration | Same input gives the same live and preview result. Failed save and newer schema handled. |
| CAM-FPV-05e | Horizon, home and waypoint projection for the achieved gimbal pose | Banked vehicle versus stabilized picture, behind-camera arrows |
| CAM-FPV-06a | Home, direct launch, Workshop, mount switch, failed load, restart and crash journeys together | No stale mount, leaked subscription or writer conflict |
| CAM-FPV-06b | Reconstruction, exposure, lens and audio-listener handoff | One cut, no gain dip |
| CAM-FPV-06c | Keep each family's recording and replay contract. Sidecar only if visual replay ships. | Matching identities, original artifacts for old logs |
| CAM-FPV-06d | World detail for moving cameras. The quad already promotes nearby trees ([fpv_field_trees.gd](../../app/render/fpv_field_trees.gd)); survey the other routes. | Near and far handoff, unchanged collision and race identity |
| CAM-FPV-07a | Every current catalog entry and mount, re-enumerated at release | Every required position selectable and qualified |
| CAM-FPV-07b | Input invariance, lifecycle, projection and HUD suites | Test identities with zero script errors |
| CAM-FPV-07c | Legacy, fixed, gimbal and full-OSD cost in matched captures | Frame p50/p95/p99, per-call cost and pixels at 1080p or native Retina |
| CAM-FPV-07d | Visual, pilot, accessibility and localization review. Update Help and FIRST-LAUNCH. | Recorded review |
| CAM-FPV-07e | Independently reversible rollout | Applicable CI and package gates |
| CAM-FPV-08a | Optional: versioned firmware adapters with the firmware owner | Source authority, clock and frame mapping |
| CAM-FPV-08b | Optional: read-only MAVLink/MSP or log sources | Sentinels, wrap, reorder, stale streams, corrupt packets |
| CAM-FPV-08c | Optional: DisplayPort screens and MAVLink gimbal manager | Screen completion across packet splits, ownership states |

**Cost target:** +0.5 ms p95 of added visual time in a matched capture. This is provisional and unmeasured; reconcile it with the host budget first. Phase 8 cannot replace the firmware track's control, rollback or safety gates.

**Order.** Next for 02b: start with the Extra 300S. Its builder already separates the fixed fin from the rudder, so add a tail view, sweep the rudder through both stops, and check that switching mounts keeps the flight checkpoint. Next for 02e: the Extra's cockpit eye and both glass modes. A cockpit stays unavailable until its interior, glass and two-axis look are admitted. OSD extraction (01c) can run independently after its 00c baseline. Phases 3 and 4 can overlap. 05e needs the achieved gimbal pose. Ship the common core OSD before the two firmware-style profiles if their gates close at different times.

## 5. Acceptance matrix

Optional extensions add no gate until they ship.

| Scenario | Required evidence |
| --- | --- |
| Plane banks 45° with stabilized FPV | The picture stays level within the mount's capability. The attitude instrument reads the bank. |
| Car turns 90° | Follow turns with the car. Lock holds its world target until a documented limit. |
| Hover, reverse, sideslip, stopped car | Heading is body orientation, course and groundspeed stay separate, and no direction appears at zero motion |
| Vertical, inverted, ±180° crossing | Continuous pose, no Euler flip, explicit invalid horizon |
| CG, scale or imported visual change | The lens stays on its structure with no doubled offset |
| Ground vehicle between ticks | The camera uses the displayed chassis basis |
| No sensors or georeference | No invented satellites, link quality, MSL, airspeed sensor or firmware mode |
| Uneven terrain, home at another height | AGL and home altitude differ correctly |
| Menu editing and device loss | No unintended motion, duplicate binding or automatic rearm |
| Same-tick reset, refused replacement, seek | Correct generation, no stale value, one cut |
| Refused tick, several catch-up ticks | No command used on refusal. Same joint motion at every render rate. |
| Critical event between refreshes | Latched and shown, including after a hidden OSD. No false lasting fault. |
| Cold export with reference physics, or no native payload | The camera works and the diagnostic names the path that ran |
| Crash event before or after the tick notice | One notification per accepted event, also in catch-up. Rebuild after a ground replay that suppresses signals. |
| Blimp skin change while paused in FPV | Mount and HUD choice rebind, or the previous view stays |
| Same tape with every view and profile | Identical checkpoints within one build, family and backend |
| Resize, letterbox, ultrawide, Retina | FOV, projection and safe area stay consistent |
| Hidden OSD and long session | No history growth. Alert truth kept. |
| Nose FOV and propulsion variants | The neutral picture clears skin, spinner and propeller sweep at every FOV, propeller and scale |
| Cockpit at look limits and in a bank | The eye stays in the cabin, interior surfaces are coherent, no invented roll axis |
| Full rudder in tail view | The lens does not move with the rudder |
| Glass mode, then exterior view | Materials, livery and visibility restore exactly. Another instance is unchanged. |
| Cabinless or tailless aircraft | Only the positions its class allows |
| Mount switch or stale model revision | One cut and correct settings, or the previous view stays. Observations persist. |
| Multiple sources and real zeros | Instances stay separate and zeros stay valid |
| Custom single element | It draws from its own source or states its requirement |
| Shared observation, one consumer closes | One integration and alert stream, with the other's window kept |
| Shrinking or overlapping text | The old footprint clears and the content beneath returns |
| Two-cell text in the last column | Explicit overflow, no row wrap |
| Legacy migration | Old settings and unsaved edits survive a failure |
| Malformed protocol data or slow decoder (optional) | Affected data rejected, recovery on the next valid frame, physics timing unchanged |

Extend the existing suites with these independent outcomes: [stock mounts](../../app/tests/test_fpv_stock_mounts.gd), [airplane routes](../../app/tests/test_fpv_airplane_routes.gd), [camera route](../../app/tests/test_camera_route.gd), [gimbal](../../app/tests/test_fpv_gimbal.gd), [nose pixels](../../app/tests/check_fpv_nose_pixels.gd), [quad camera](../../app/tests/test_mr_camera.gd), [quad OSD](../../app/tests/test_mr_osd.gd), [ground](../../app/tests/test_ground_fpv.gd), [helicopter](../../app/tests/test_helicopter_fpv.gd) and [blimp](../../app/tests/test_airship_presentation.gd). [Verification scope](../tools/shared.md#verification-scope)

## 6. Integration map and release order

| Area | Home | Coordination |
| --- | --- | --- |
| Pose and gimbal | `app/render/camera/`, C++ behind the 00d choice | CAM and NK own binding and parity. Family owners admit mounts. |
| Mounts, cockpit and glass | Aircraft sources, builders and imported-scene pipeline | CAM, AS and aircraft owners. Regenerate manifests, then renew the hash in the mount registry. |
| Adapters, telemetry, OSD profiles | A new FPV folder under `app/render/` (proposed) | HUD and DR. Keep a compatibility wrapper during migration. |
| Controls and settings | `app/input/`, `app/ui/`, `app/app_state/` | UI and D6 |
| Evidence | [docs/research/universal-fpv/](../research/universal-fpv/) | PT, VQ and DT keep their gates |

Evidence so far is November 2026 software and selected captures: a Windows Stik nose view at 1920×1080 and a Corsair mouse check at 1920×1061. Fleet pictures of the newer airplanes, pilot review, controller devices and native-package gates are open.

**Sources:** [November 28 source and delivery record](../research/universal-fpv/2026-11-28-main.md) · [source audit and reference register](../research/universal-fpv/2026-11-22-audit.md#4-primary-reference-register) · [GitHub survey](../research/universal-fpv/2026-11-22-github-code-survey.md) · [OSD audit](../research/universal-fpv/2026-11-22-osd-deep-dive.md) · [aircraft mounts](../research/universal-fpv/2026-11-22-aircraft-camera-mounts.md)
