# Flight overlays plan

Fixed-wing flights launched from Home offer nine fixed panels and 19 movable instruments on one canvas layer. HUD owns their presentation, settings contract and alerts. The flight session owns the observations. The statistics service owns session counters. **HUD-12 remains open** for the owner to read the Pilot preset in flight on target hardware at 1920×1080 and 1280×720. [Player controls](../FIRST-LAUNCH.md#4-settings-and-flight-options) · [Track ownership](../TRACKS.md) · [Roadmap](../../ROADMAP.md#features-authoring-and-longer-term-decisions)

## 1. What exists

| Fixed panel | What it shows |
| --- | --- |
| O1 Flight data | True airspeed, horizontal ground speed, height above ground (AGL), climb/sink, throttle, slant distance to the pilot's eye and elapsed simulation time. Valid finite fuel adds volume and fill. |
| O2 Transmitter | Six photographed JETI, RadioMaster and RadioLink radios share Mode 1/2 gimbals, trim marks, a simulated LCD and a source/status footer. Pause opens the model and screen-page picker. [Models and indication sources](transmitter-faceplates.md) |
| O3 Warnings | Prioritized alert cards with actions and overflow. See [warning triggers](#warning-triggers). |
| O4 Wind | Horizontal speed, meteorological *from* bearing and vertical air. The arrow points downwind relative to the camera heading and disappears in calm air. |
| O5 Telemetry | Angle of attack, sideslip, pitch, bank, true heading, signed body load and fixed-wing engine RPM. |
| O6 Diagnostics | Developer input and flight labels, plus available battery model truth. Docks beside the control guide and below active warnings. |
| O7 Performance | Frame rate, frame-time p95 and physics time per tick. |
| O8 Control guide | Keyboard reference and selected controller axes, buttons and AUX bindings, including equipment availability, gear, flaps, smoke, rates and switches awaiting OFF. |
| O9 Battery | Dynamic packs only. Compact by default in Pilot. Enabling O5 selects detail, including available cell, current, power, temperature, mAh, estimated charge, ESC state and 60-second voltage/current histories. [BAT-14/15](../plans/battery-realism.md#6-telemetry-hud-and-pilot-information) |

### Presets and settings

| F2 preset, in cycle order | Visible set |
| --- | --- |
| Off | None |
| Pilot (default) | O1–O4, O8, O9 |
| Full | Pilot plus O5 |
| Developer | O1–O9 |
| Player | O3 and four modern instruments for speed, height, energy and wind |
| All instruments | O3 and all seven modern instruments |
| Classic cockpit | O3 and the five classic dials |
| RC navigation | O3 and the three navigation instruments |
| Training | O3 and the three training instruments |

Named presets restore their defined panels. Custom preserves the saved recognized IDs, and its next F2 selects Off. F1 toggles the airplane control guide. F3 toggles Diagnostics and Performance together. Each × closes its panel without taking keyboard focus. **Pause → Session options → Flight overlays** previews changes over the paused flight. Its six tabs are Modern, Classic, Flight tools, Appearance, Other overlays and Alerts. Other overlays shares its face, page and stick-mode picker with **Pause → Radio appearance**. Alerts controls categories, detail, card limit, motion and sound. Home saves validated options under `[hud]` in `settings.cfg`. The optional latency marker has a separate `[flight]` preference and stops sampling while hidden. [Settings and preset definitions](../../app/render/overlays/overlay_settings.gd) · [Persistence](../../app/app_state/preferences.gd) · [Dialog](../../app/ui/overlays_dialog.gd) · [Latency camera protocol](../FIRST-LAUNCH.md#8-film-stick-to-screen-latency-f6a)

### Telemetry and automation

The fixed-wing manager reads the accepted float64 state, air and wind at the session endpoint. Terrain clearance uses the composed environment under the aircraft, with the session surface table for older adapters. Invalid terrain leaves AGL unavailable. Signed load is −Fz/(mass × gravity) from the accepted non-gravitational body force and current mass when available. Level flight reads +1 g. The classic altimeter also shows datum height. SI enters the formatter. Auto selects imperial for English and metric otherwise. Imperial uses the exact conversions 0.44704 m/s per mph and 0.3048 m per foot, with climb in ft/min. Metric speed is km/h and SI speed is m/s. [Snapshot](../../app/render/overlays/overlay_manager.gd) · [Telemetry](../../app/render/overlays/telemetry.gd) · [Units](../../app/render/overlays/units.gd)

Main refreshes numbers at about 10 Hz and visible transmitter sticks each frame. Hiding panels skips presentation work. Peak airspeed, bounded flight aggregates, fuel observations and dynamic-pack sensing/alarms continue. Closing Cruise efficiency discards its rolling window. Battery history is exported only to a visible detailed panel. Reset clears flight extrema and sensor histories. [Manager](../../app/render/overlays/overlay_manager.gd) · [Flight metrics](../../app/render/overlays/flight_metrics.gd) · [Battery sampler](../../app/render/overlays/battery_sensors.gd)

Direct fixed-wing launches default to `--hud=legacy`. Pass `--hud=overlays` after the engine's `--` to select the manager. Other values are refused. The capture harness still obtains diagnostic text from the flight's `_hud` label. Scripted or synthetic poses produce an empty overlay snapshot. [Launch flags](../tools/shared.md#launch-flags) · [Main](../../app/main.gd) · [Capture harness](../../app/tests/capture_ui.gd)

The quad uses its own OSD and race state. Helicopter, blimp and ground activities own their displays. The proposed shared FPV telemetry and INAV-style/ArduPilot-style screens require family adapters. Fixed-wing RPM (`sim.aux[0]`), terrain clearance and radio observations cannot be assumed for other vehicles. Check physical invariance against the appropriate family record on matching build, solver and backend identities. Fixed-wing, blimp and quad logs, ground control/action replay and helicopter recorder rows have distinct contracts. Reproducing the camera or widgets requires separate visual evidence. [Universal FPV interfaces](universal-fpv.md#33-telemetry-contract) · [Family replay and visual identity](universal-fpv.md#36-settings-lifecycle-and-replay) · [Flight logging](../FLIGHT-LOGGING.md)

### Warning triggers

Controller, fuel, pack and model status come from the session or its sensor readings. The numerical stall, terrain, range and coaching thresholds below are display heuristics. Aircraft operating limits and physical energy cutoffs belong to their models. [Telemetry triggers](../../app/render/overlays/telemetry.gd) · [Alert selection and coaching](../../app/render/overlays/alert_policy.gd)

| Condition | Observed trigger |
| --- | --- |
| Controller lost / radio lost / radio safe | A lost selected controller takes priority over a “radio disconnected” pause. Safe requires a connected, unarmed radio profile other than a gamepad. |
| Stall | Above 1 m AGL at ≥3 m/s airspeed, angle of attack reaches the 2° margin inside either solved stall-blend onset (`envelope.a1` or `n1`) or passes it. Both angles must be finite. |
| Low altitude | Above 1 m AGL, sink exceeds 2 m/s and the aircraft would reach the ground in **less than** 2 s at that rate. |
| Far from pilot | Pilot-eye slant distance makes the face-on span smaller than 30 pixels at a 1080-pixel reference height and 6° minimum FOV. The reference gives about 523 m for the 1.524 m Stik fixture. [CAM-23](../research/camera-views/CAM-23-27/README.md) |
| Battery | Legacy OCV/resistance warns on exhaustion or model charge below 20%. A finite `pack_ecm` uses sampled low/critical cell, used capacity, cutoff, hot and empty alarms. The radio-side percentage integrates sampled current. [Sensor thresholds and alarm mapping](../research/battery/BAT-15/README.md#alarms-and-warning-codes) |
| Fuel | An accepted finite `mass_properties()` sample supplies the reserve flag and estimated qualifier. A finite usable mass of exactly zero raises No usable fuel even if unusable fuel remains. A scheduled failure alone cannot supply that reading. |
| Training (off by default) | Above 10 m AGL at ≥3 m/s airspeed, descent faster than 6 m/s, absolute bank >75° or absolute body load >4 g. Onset requires 0.6 s and clearing requires 0.4 s of accepted simulation time. Reset, rewind or leaving the flight conditions clears the window. |
| Experimental model | Main marks the experimental aircraft-data path. |

Danger alerts bypass advisory switches. Stronger battery, fuel and terrain alerts suppress redundant reminders. The rail shows 1, 3 (default) or 5 cards and names any hidden danger in the overflow summary, even with details off. Closing Warnings hides the whole rail. **Pause → Session options → Review active alerts** takes a frozen copy of the complete category-filtered selection, including overflow or a hidden rail. It distinguishes a clear sample from one that has yet to arrive. [Rail](../../app/render/overlays/warnings_bar.gd) · [Paused review](../../app/ui/active_alerts.gd)

The rail supports opaque glass. Global reduced motion overrides Playful and Subtle arrivals. One voice reuses the CC0 menu sounds, gives priority to new danger, limits repeats by code and can confirm a sustained clear. Volume, preview and clear confirmation are configurable. Initial samples, ordinary pauses, menus, hidden warnings, resets and rewinds establish a silent baseline. An automatic radio/controller-loss pause can still announce the danger. [Audio director](../../app/render/overlays/alert_audio.gd) · [Glass alert evidence](../research/flight-overlays/HUD-01-10/README.md#glass-flight-alerts-2026-11-06-hud-09-r1) · [Motion and audio evidence](../research/flight-overlays/HUD-01-10/README.md#alert-motion-and-sound-2026-11-06-hud-09-r3)

## 2. Steps

| Step or dependency | Evidence and remaining work |
| --- | --- |
| HUD-00–11 | The 2026-10-13 record ties the initial 3-second legacy/overlay comparisons on Stik and Extra to `b0b0347` (base `69a7b5e`). The merge review extended the comparison to all five then-catalog aircraft, excluding only the creation timestamp. English/Spanish Pilot captures at 720p/1080p and the later real Pause-to-dialog review are rendered evidence. The current CLI trace steps synchronously and does not exercise live rail drawing or audio. [Trace recipe](../research/flight-overlays/HUD-01-10/README.md#trace-identity) · [Merge review](../research/flight-overlays/HUD-01-10/README.md#hud-030611-merge-integration-2026-10-13) · [Visual repairs](../research/flight-overlays/HUD-01-10/README.md#visual-review-and-repairs-2026-10-13-hud-11-r1) |
| **HUD-12** | **Open.** Read the default Pilot overlay while flying at both target sizes. The original no-GPU VM benchmark reported 63 µs/frame for Pilot and 60 µs/frame for Full. Later alert comparisons cover callbacks and matched images. The November 28 Corsair flight profile measured overlay callbacks on its M1 and Windows configurations. Whole-flight cost across presets and pilot readability require separate observations. [Corsair flight profile](global-performance-visual-quality.md#november-28-presentation-and-ground-profile) · [Benchmark and scope](../research/flight-overlays/HUD-01-10/README.md#cost) · [Native callback comparison](../research/flight-overlays/HUD-01-10/README.md#alert-callback-efficiency-2026-11-06-hud-09-r4) |
| HUD-13, HUD-14 / UI-FS-05 | The movable instruments are implemented. The HUD-14 Session statistics view reads the statistics service. UI-FS owns collection, qualification and recovery. [HUD-13 record](../research/flight-overlays/HUD-01-10/README.md#player-instruments-2026-10-24-hud-13) · [Statistics qualification](flight-statistics.md) On 2026-12-10, [optimization review](../research/optimization-roi-review-2026-12-04.md) row 9 began building player instruments when they are first shown. With the default Pilot preset, the overlay layer has 273 nodes instead of 699, and it is built and attached in 48–50 ms instead of 147–151 ms on the Linux VM. Shared peak, fuel, battery, navigation, metric and statistics state stays in the manager, so a first reveal shows the same readings as an instrument visible the whole flight. Saved position, appearance, lock and the original draw order are kept. [Test](../../app/tests/test_overlay_lazy_widgets.gd) |
| HUD-15–19 | Six models, quick selection, three LCD pages and isolated motion tests are implemented. HUD-18 retains presented-frame performance and pilot readability gates. [Faceplate qualification](../research/flight-overlays/HUD-15-19/README.md) |
| HUD-ETX-01–04 | HUD owns the guide changes. The EdgeTX plan tracks English/Spanish 1080p captures at 200% text, F1 for the quad’s existing help, a bindable help action, the one-time switch reminder and the profile-revision banner. [EdgeTX step register](edgetx-airplane-controls.md#steps) |

## 3. Decisions

HUD-00 D1–D6 established the UI-27 handoff, Pilot default, language-based units, Mode 2 depiction, aircraft-specific stall cue and local terrain reference. F2 keeps preset cycling independent of the H smoke control. [Presentation decision](../decisions/presentation.md#flight-overlays-read-accepted-state) · [Menu UI-27](menu-redesign.md) · [Integration evidence](../research/flight-overlays/HUD-01-10/README.md#hud-030611-merge-integration-2026-10-13)

## 4. Player instruments and remaining limits

### HUD-13 — Player instruments (2026-10-24)

| Family and settings IDs | Measurement contract |
| --- | --- |
| Modern · `speed`, `height`, `power`, `weather`, `fuel`, `trims`, `engine` | Sampled TAS/flight maximum, AGL, radio-side charge or finite fuel, north-referenced wind, tank volume/mass/reserve, signed trim axes and propeller-shaft or turbine-spool RPM. Ground time counts toward elapsed simulation time. |
| Classic · `airspeed_dial`, `attitude`, `altimeter`, `heading`, `variometer` | True airspeed, pitch/bank, datum height plus AGL, true heading and instantaneous climb/sink. An over-range mark preserves the numerical reading. Missing inputs suppress the indication. Pitot, pressure-setting, magnetic and gyroscopic behavior would need instrument models. [Classic reference and checks](../research/flight-overlays/HUD-01-10/README.md#classic-cockpit-2026-10-24-hud-13-r3) |
| Navigation · `pilot_radar`, `wind_track`, `cruise_efficiency` | North-up horizontal offset from the pilot, ground course relative to nose heading and rolling electrical energy per ground distance. Efficiency needs ≥2 s at ≥3 m/s across a window of up to 10 s. Range prediction would require further inputs. [Navigation data](../../app/render/overlays/navigation_data.gd) |
| Training · `maneuver`, `glide`, `flight_summary` | Signed load and extrema, instantaneous wind-dependent ground glide ratio in eligible flight, and since-reset flight maxima and distance. Distance is marked partial across missing intervals. [Training evidence](../research/flight-overlays/HUD-01-10/README.md#training-instruments-2026-10-24-hud-13-r7) |
| Statistics · `session_stats` | Individually enabled outside the named presets. Shows session landings, crashes and restarts for all or the selected aircraft. Its airborne time comes from the local statistics service, which keeps recording eligible activity with the widget closed. [Statistics guide](../FLIGHT-STATISTICS.md) |

Movable instruments share a size (85/100/120%), background opacity (80/94/100%) and compact option. A drag saves a changed position on release as a finite normalized pair within 12 px viewport margins. Locking blocks drags. An unlocked header double-click resets that widget. Static faces reuse cached draws. The shared crystal surface is allocated on first display. Classic dials have exposed bezels with the title and controls below. Narrow Developer layouts can overlap on long diagnostic lines, as can custom instrument placements. [Player frame](../../app/render/overlays/player_instrument.gd) · [Layout and input checks](../research/flight-overlays/HUD-01-10/README.md#widget-runtime-audit-2026-10-24-hud-13-r9) · [Glass allocation](../research/flight-overlays/HUD-01-10/README.md#lazy-glass-allocation-2026-10-31-hud-13-r11) · [Classic design and verification](../research/flight-overlays/HUD-01-10/README.md#open-classic-dials-and-lower-titles-2026-10-31-hud-13-r13)

The liquid fuel display derives apparent down from accepted body-right and vertical force, with bank as a fallback for older snapshots. A damped surface animates on the simulation clock and pauses with it. Quantity, reserve and usable-empty state come from the finite-fuel sample. The two-dimensional effect illustrates motion. Tank geometry, pickup and starvation belong to physical modeling. The dated full-scene review reported intermittent missing glyphs on its test build despite clear controlled fixtures. The shader comparison found no reliable speedup. [Force-driven tank and visual limits](../research/flight-overlays/HUD-01-10/README.md#g-driven-waves-bubbles-and-foam-2026-11-06-hud-13-r14-r2) · [Image and timing comparison](../research/flight-overlays/HUD-01-10/README.md#liquid-shader-efficiency-2026-11-06-hud-13-r14-r3)

EdgeTX informed configurable widgets and flight extrema. The transmitter records identify the exact product images, reproduction steps and owner-stated permissions. The seven Lucide icons are pinned to release 1.61.0, and the fuel shader adapts PWira's MIT-licensed noise and foam. [EdgeTX widgets](https://manual.edgetx.org/v2.10/color-radios/screen-settings/widgets) · [Flight extrema](https://manual.edgetx.org/v2.10/color-radios/model-settings/telemetry/common-telemetry-sensors) · [Godot Control input](https://docs.godotengine.org/en/stable/classes/class_control.html) · [JETI source and captures](../research/flight-overlays/HUD-05-R1/README.md) · [Radiolink source and captures](../research/flight-overlays/HUD-05-R2/README.md) · [Lucide pin and license](../../app/assets/ui/instruments/LICENSE.txt) · [2D Liquid Wave](https://godotshaders.com/shader/2d-liquid-wave/) · [Shader notice](../../app/render/overlays/FUEL_LIQUID_LICENSE.txt)
