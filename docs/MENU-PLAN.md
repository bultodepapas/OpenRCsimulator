# Product shell and menus

The shell takes the player from launch to Home, into an activity and back. The menu track (prefix `UI-`) owns `app/app_root.*`, `app/ui/`, `app/app_state/`, `app/i18n/`, the build-info export integration and UI tests. Coordinate simulation holds and recording with physics, world construction with rendering, weather with M5-W/ATM, lighting with TOD/FW, and display settings with DT.

**Status.** The shell, Home, Hangar, Practice, Pause, Settings, Help and update notice are implemented. Pilot, extended accessibility and release acceptance are open.

| Work on | Page |
| --- | --- |
| Design rules, UI-40 steps and visual acceptance | [Menu design](plans/menu-redesign.md) |
| Home camera, pit table and startup overlap | [Home showcase](plans/home-showcase.md) |
| Switching vehicles and paints | [Vehicle switching](plans/instant-home-vehicle-switching.md) |
| Idle Home, Workshop and paused cost | [Menu performance](plans/menu-performance.md) |
| The transition into flight | [Home-to-flight loading](plans/home-to-flight-loading.md) |
| Controllers and radio | [Controls setup](plans/controls-setup-ux.md) · [Controller support](plans/controller-support.md) |
| Player instructions | [First launch](FIRST-LAUNCH.md) |

## Implemented behavior

- **Startup.** With no user arguments the [brand entrance](../app/ui/startup.gd) loads the shell, builds the first Home and fades out when it is ready. Esc, Enter, Space, click or gamepad A skips it, and Home accepts input only after the skip key is released. It respects saved language, text size, reduced motion and both volumes. Arguments after `--` start a flight directly, in English, without reading or writing player preferences. `--input-report` prints diagnostics only. [Artwork and generator](../app/assets/branding/README.md)
- **Home.** Flight, Hangar, Practice, Workshop and Radio & controls. The [roster](../app/app_state/vehicle_roster.gd) lists stock aircraft first, then the dedicated activities: glider, quad, blimp, ground vehicles, boats and floatplanes. Each is selected the same way, and Fly or Drive starts its own activity. The [catalog](../app/app_state/aircraft_catalog.gd) holds identity and capability, never aircraft parameters. Shape variants and Change skin open try-on panels beside the model.
- **Field and conditions.** The [landscape catalog](../app/landscapes/catalog.gd) offers Club field, Green paradise and Kyoto. Cars, the quad and the blimp accept the first two. Landscape, wind and time of day cycle in place, and Conditions opens the full editor for the next flight. A wind preset changes wind and turbulence. The composite presets say **Wind + Atmosphere** and replace both. [Preset scope](research/menu-investigations/UI-32/README.md#wind-preset-scope-ui-32-r1-2026-11-06)
- **Natural Random** draws one of five stock airplanes with bounded weather and daylight at Club field, and explains why it is disabled elsewhere. Normal preferences stay unchanged. [Rules](plans/natural-random-flight.md)
- **Fly.** An airplane resumes directly once its controls are ready. A live gamepad is sampled without advancing incremental throttle. Unready controls open Pause. A refused launch returns to Home with its reason and is not saved.
- **Pause.** Esc or focus loss opens it. Resume and Restart lead, and leaving sits under **End flight**. Below 1000 logical pixels of height, less-used rows fold under **More options**. A direct flight has no Home destinations, and a Workshop trial returns to Workshop. Weather stays a Home setting.
- **Restart.** R, a mapped controller action, Pause and the accident card share one recovery flow. It resumes directly when controls are ready. A rejected restart keeps the menu hold and shows its reason. Helicopters still require Continue.
- **Leaving.** One request coordinates recording recovery, statistics and the destination. A failed save needs Retry, Stay or an explicit Discard, and repeated exit presses never imply discard. [Coordinated departures](research/menu-investigations/UI-31/README.md#coordinated-departures-ui-31-r2-2026-11-06)
- **Settings.** Display, Interface, Sound, Graphics, Camera and Lighting share one draft with a 15 s Keep/Revert for display changes. Language saves at once. Switching between Standard and High graphics restarts the app.
- **Languages.** English is the source. The others are in the [language guide](../app/i18n/README.md) and switch live. Flight keys follow physical positions, while labels follow the keyboard layout.
- **Update notice.** Home does not lose focus, and Download opens the release page in the browser. [Policy](plans/github-updates.md#current-discovery-and-notice)

## Architecture and saved state

- `app_root.gd` owns the route, accepted preferences, Home backdrop and current activity. Returning to Home frees the old activity, camera, audio and session.
- [`ScreenStack`](../app/ui/screen_stack.gd) owns membership, top-screen activation, input isolation, named session holds and focus restoration. [`Screen`](../app/ui/screen.gd) supplies modal and sidebar behavior, and [`Widgets`](../app/ui/widgets.gd) the common controls. Menus swallow flight shortcuts, and held keys must be released before they fly again. Resume cannot bypass a menu, an invalid start or a crash.
- `user://settings.cfg` is a validated ConfigFile. [`preferences_file.gd`](../app/app_state/preferences_file.gd) owns the schema numbers. Saves use the lowest schema that can hold the weather and lighting. Older schemas stay readable, and newer ones are read where valid and never overwritten. Unreadable files are kept as `.bad` with free numbered suffixes. If that copy fails, the original is protected from later saves.
- Prefer an additive key with a safe default over a schema change. Missing or stale IDs fall back to the default landscape or aircraft. Display settings, radio calibration and per-family first-flight hints are stored separately from flight choices.
- The start choice belongs to `FlightSession`, so every restart rebuilds the same equilibrium. New preferences use the Ugly Stik, Club field and a runway start. A field without a bundled runway starts airplanes airborne. Traces record the selected launch separately from the recording-start snapshot, and restoring a physics-only checkpoint clears inherited launch claims.
- The build-info plugin writes `build_info.json` only into exports. [Release sequence](TOOLS.md#release-sequence)

## Delivery evidence

| Step | Result | Evidence |
| --- | --- | --- |
| UI-00/01, UI-01-R1 | Home and direct entry, radio isolation, localization, direct resume | [Home](../app/tests/test_ui_home.gd) · [language](../app/tests/test_ui_language.gd) · [input](../app/tests/test_ui_input.gd) · [resume](research/menu-investigations/README.md#ui-01-r1--fly-directly-into-flight-2026-10-19) |
| UI-02/03, UI-02-R2 | Pause and focus holds, exit, trace-save policy, direct restart | [Pause](../app/tests/test_ui_pause.gd) · [restart](research/menu-investigations/README.md#ui-02-r2--restart-directly-into-flight-2026-10-19) |
| UI-04/05 | Help, hints, build identity, aircraft selection | [Controls](../app/tests/test_controls_reference.gd) · [Help](../app/tests/test_ui_help.gd) · [aircraft](../app/tests/test_ui_aircraft.gd) |
| UI-05-R1…R3 | Legend reuse, recent-model reuse, latest-selection loading | [R1](research/menu-investigations/UI-05-R1/README.md) · [R2](research/menu-investigations/UI-05-R2/README.md) · [R3](research/menu-investigations/UI-05-R3/README.md) · [investigation 26](research/menu-investigations/26-menu-responsiveness-loading.md) |
| UI-06a…c, UI-06a-R1, UI-06c-R1 | Persistent runway start, checkpoint attribution, export proof | [Session](research/menu-investigations/UI-06a/README.md) · [Home](research/menu-investigations/UI-06b/README.md) · [package](research/menu-investigations/UI-06c/README.md) · [repair](research/menu-investigations/UI-06a-R1/README.md) · [export](research/menu-investigations/UI-06c-R1/README.md) |
| UI-06d, UI-06d-R1…R3 | Interactive defaults, bounded captions, fleet runway default | [Defaults](research/menu-investigations/UI-06d/README.md) · [R1](research/menu-investigations/UI-06d-R1/README.md) · [R2](research/menu-investigations/UI-06d-R2/README.md) · [R3](research/menu-investigations/UI-06b/README.md#2026-10-16--fleet-runway-default-ui-06d-r3) |
| UI-16, UI-16-R1 | Update notice and browser handoff | [Rules](../app/tests/test_update_check.gd) · [card](../app/tests/test_ui_update_notice.gd) · [evidence](research/menu-investigations/UI-16/README.md) |
| UI-20…29 | Shared screens and redesign | [Delivered steps](plans/menu-redesign.md#delivered-steps) |
| UI-24-R3 / VQ-06b | Graphics category and window resolution | [Evidence](research/menu-investigations/UI-24-R3/README.md) |
| UI-28-R3/R4 | Menu sounds and brand entrance | [Feedback](research/menu-investigations/UI-28-R3/README.md) · [sound bank](../assets/ui-audio/README.md) · [probe](../tools/audio/README.md#menu-feedback) · [startup accessibility](research/menu-investigations/UI-32/README.md#startup-and-calibration-disclosure-ui-32-r7-2026-11-08) |
| UI-32-R8 | Launch summary and instrument help | [Evidence](research/menu-investigations/UI-32/README.md#instrument-help-and-launch-summary-ui-32-r8-2026-11-08) |
| UI-39 | One Hangar for every vehicle | [Decision](decisions/aircraft-authoring.md#home-lists-every-vehicle-the-aircraft-catalog-stays-aircraft-only) |
| UI-40 | Pause, accident card, paint panel, Settings, Help and Hangar pass | [Matrix](research/menu-investigations/UI-40/README.md#91-estado-de-implementación) |

[Menu investigations](research/menu-investigations/README.md) hold dated probes. Current code supersedes their older layouts.

## Remaining work and acceptance

- The open repairs, design steps and acceptance matrix are in [Menu design](plans/menu-redesign.md#10-acceptance-and-completion).
- Separate work: further UI-06 scenario selection, UI-14 model inspection and general UI-15 key remapping. UI-07/08/09 are superseded by the redesign.
- Fullscreen by default, screen-reader acceptance, macOS and Linux native display checks and hardware graphics presets are open.
- The [manual runway flight card](research/menu-investigations/UI-06c/FLIGHT-CARD.md) remains the PT2 pilot trial.

Use real input events in UI tests, check the exported Home route as well as direct flight, and inspect English and Spanish captures. Headless checks cover lifecycle and input. Native focus, screen readers, readability and GPU cost need their own acceptance.
