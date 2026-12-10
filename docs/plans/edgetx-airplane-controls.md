# EdgeTX airplane controls plan

OpenRC pairs measured stick calibration with a switch check for EdgeTX/OpenTX airplane profiles. It supports aircraft flap detents, one profile for airplane and quad, and a choice of rate owner. The November 17 software checks used synthetic devices. Physical USB mappings, exported builds and pilot acceptance remain open. [Player setup](../FIRST-LAUNCH.md#radio-setup) · [Implementation evidence](../research/radio-input/D6-ETX-01/README.md) · [Roadmap priorities](../../ROADMAP.md)

## Ownership and step IDs

Input owns D6-ETX in `app/input/` and the controller tests. Physics/session owns D6-ETX-08 rate selection in `app/sim/flight_session.gd`. UI owns UI-15-ETX in Controls, Help and translations. HUD owns HUD-ETX in the guide, snapshot and keyboard reference. Coordinate shared changes in `app/main.gd` and the quad activity with their owners. F1-ETX and F4-ETX retain device evidence under `docs/research/radio-input/`. [Track registry](../TRACKS.md) · [Controls workspace](controls-setup-ux.md) · [Flight overlays](flight-overlays.md)

## Target experience

1. Set the radio model to **USB Joystick (Classic)**, turn RF off and program the mixer channels. In Controls, an uncalibrated radio gets the generic one-time setup hint. The pilot opens **Set up this device**. A matching saved profile takes precedence over a new draft.
2. Calibrate at 100% radio rates. Confirm stick order, direction, endpoints and the final full-to-low throttle sweep. On **Switches**, assign or skip the functions the airplane supports. The draft preview cannot fly or arm the aircraft. Save activates a validated mapping. Cancel restores the previous draft.
3. In a fixed-wing flight launched from Home, the default **Pilot** overlay includes the control guide. **F1** toggles it (Fn+F1 on keyboards configured for media keys). **Pause → Session options → Flight overlays** also opens its settings.

## OpenRC EdgeTX layout v1

The layout recommends mixer channels and switch letters. The firmware revision inspected for D6-ETX-00 sends the radio model's channel outputs over Classic USB. CH1–CH8 are eight 11-bit axes (0–2047). CH9–CH32 are 24 buttons, pressed above zero. A three-position switch on one Classic button channel therefore exposes two states. The expected raw Classic indices below use Godot's zero-based numbering. [Firmware, Plane wizard and mapping sources, D6-ETX-00](../research/radio-input/D6-ETX-00/README.md#1-edgetx-facts-primary-sources)

| Channel | Airplane | FPV quad | Suggested source / raw Classic control |
| --- | --- | --- | --- |
| CH1–4 | Aileron, elevator, throttle, rudder (AETR) | Roll, pitch, throttle, yaw | Sticks / axes 0–3 before calibration |
| CH5 | Gear, OFF = down | Arm at the high end | SD / axis 4 |
| CH6 | Flaps, OFF = up | Flight mode | SA / axis 5, preferably three positions |
| CH7 | Optional simulator rate selection | — | SC / axis 6 |
| CH8 | Free | Free | Axis 7 |
| CH9 | Restart | Restart on pad | SH, momentary / button 0 |
| CH10 | Smoke, OFF = off | — | SE (or SB) / button 1 |
| On the radio | Throttle cut | Throttle cut | SF, Special Function overriding the motor channel to −100 (CH3 for AETR) |

Gear and flaps use CH5/CH6 because the Plane wizard's CH7/CH8 can be unreliable through a host mapping. Windows DirectInput may reverse the two sliders. Linux Classic may expose six mapped gamepad axes, including two triggers, and omit CH7/CH8. Where supported, Advanced with the **Joystick** interface and three **Normal** position buttons is a candidate for simulator rates. Radio-owned rates need no extra channel. F1-ETX-01 must establish what each radio, firmware, mode and OS actually exposes.

## Design

### Recognition (D6-ETX-01)

The full USB pair `1209:4F54` accepts integer, decimal-string and hexadecimal-string IDs. This classifier excludes SDL-known gamepads and devices claiming JETI identity. A separate legacy `RcInput.RADIO_NAMES` check can already recognize a radio by name. The broader EdgeTX family matcher (including “Pocket” and “Boxer”) chooses the preset for a device classified as a radio. Changing classification from the USB pair alone for known gamepads requires F1-ETX-01 and an owner decision. [USB matcher and layout](../../app/input/edgetx_radio.gd) · [Device enumeration](../../app/input/controller_service.gd)

### Airplane preset and switch check (D6-ETX-02…04, UI-15-ETX-01)

**D6-ETX-02 / UI-15-ETX-01.** The revision-1 `edgetx_airplane` starter has AETR on axes 0–3 and restart on button 0. Its AUX list starts empty. The assistant offers gear, flaps, smoke, simulator rates when selected, restart and Pause according to capability. For an unbound AUX, confirm OFF, then move one axis to ON and back to OFF, or press the desired level button. Axis capture rejects ambiguous motion and measures reversed or reduced endpoints. Swap/Replace validates the draft. Advanced one-button-per-position switches use the existing [maintained-group editor and arming rules](jeti-support.md#implemented-contract). [Preset defaults](../../app/input/controller_profile.gd) · [Diagnostics](../../app/input/controller_diagnostics.gd) · [Switch-check tests](../../app/tests/test_edgetx_switch_check.gd)

**D6-ETX-03.** Optional AUX `channel` (integer 1–32) and `label` (nonblank, at most 24 characters) affect presentation only. The assistant adds the suggested channel and letter when the captured index matches the layout's raw Classic position. Off-layout controls still bind. The letter in “CH5 · SD” comes from the suggested layout. Godot supplies the observed index. Restart still displays its numeric binding.

**D6-ETX-04.** A learned flap binding gets `detents: "aircraft"`. Equal bands select up, take-off and full (P-51D 0 / ⅓ / 1, Vantage 0 / 0.4 / 1). Two aircraft detents select up/full. Without the field or with fewer than two detents, a centred linear axis still requests 0.5. The activity supplies the aircraft's detents. Capture stores endpoints, with no table of learned middle positions. [Detent and metadata tests](../../app/tests/test_edgetx_airplane.gd) · [Linear AUX](../../app/tests/test_controller_aux_runtime.gd) · [JETI groups](../../app/tests/test_jeti_runtime.gd)

### In-flight help (HUD-ETX-01…04)

The guide shows gear state, requested flap percentage and actual angle, smoke, throttle cut and the flap-mix owner. For rates it identifies the transmitter as owner or shows the active simulator profile. Unnamed controls show their axis/button indices. A bound switch waiting for fresh OFF gets a cue in its row, including an active simulator rate switch. The quad currently opens its own help with **H** or its menu. [Airplane guide](../../app/render/overlays/controls_guide.gd) · [Quad key handler](../../app/vehicles/multirotor/multirotor_scene.gd)

<a id="phase-2-one-profile-for-airplane-and-quad-d6-etx-05-d6-etx-06"></a>

### One profile for airplane and quad

**D6-ETX-05, D6-ETX-06, UI-15-ETX-03.** Each activity gives a switch its own meaning. The validator allows one airplane AUX (gear, flaps, smoke or rates) and one quad AUX (arm or flight mode) to share a source. It rejects same-vehicle overlaps, primary-axis collisions and conflicting flight actions, including two ways to command the same equipment. Controls proposes `edgetx_airplane` for a newly recognized radio in an airplane and `edgetx_fpv` in the quad. A saved FPV profile gets the airplane switch check when flown as an airplane.

A learned gear/flaps **axis** can supply an unbound quad arm/mode axis. A previously derived binding follows a relearned axis when its old axis and quad endpoints match. Other quad assignments stay in place. The quad uses its own endpoints. Only high can arm, after OFF then ON at low throttle. Low mode selects Angle, middle/high Acro. [Conflict validator](../../app/input/controller_actions.gd) · [Quad preset and restart](drone-racing.md#171-dr-14d-preconfigured-controls) · [Arm/mode regressions](../../app/tests/test_multirotor_arm_mode_aux.gd)

<a id="rates-in-phase-1"></a>
<a id="phase-3-dual-rates-simulated-by-openrc-or-native-on-the-radio-d6-etx-07-d6-etx-08"></a>

### Rates and flap compensation

**D6-ETX-07, D6-ETX-08.** In **Controls → Extra channels → Dual rates and expo**, `rates_owner` determines who shapes the sticks. Radios, including saved profiles without the field, default to `transmitter`. Joysticks and gamepads default to `simulator`. A radio or joystick may explicitly select an owner. Unknown owners are invalid.

| Radio rate owner | Transmitter setup | Fixed-wing result |
| --- | --- | --- |
| Transmitter | Use the radio's Inputs. The Plane wizard uses SC with 100/75/50% weights and 30% expo on aileron/elevator. | OpenRC adds no aircraft rate/expo shaping and ignores the rate switch. This avoids silently applying an existing radio curve twice. |
| Simulator | Send linear sticks with Inputs at 100%, expo 0, no D/R or flight-mode lines and Outputs ±100%. Optionally mix SC to CH7 at 100%. | For aircraft with `controls.rates`, low/middle/high select normal/sport/full. A two-position switch selects normal/full. Full bypasses aircraft rate shaping. A bound switch owns selection, so the **Dual rates** action and **N** are refused. Without the switch, they toggle normal and the selected high profile. |

The session reads a valid rate request while unpaused and emits `rate_profile_changed` once per change. Keeping shaping in the session reuses `shape_sticks` and gives the guide and recorder the same active profile. [Rate research](../research/radio-input/D6-ETX-01/README.md#dual-rates-research) · [Ownership and session tests](../../app/tests/test_edgetx_rates.gd)

Flap-to-elevator compensation has an independent owner. `flap_elevator_mix_owner` defaults to `simulator` so existing flights follow actual flap travel. Select `transmitter` for a radio/joystick whose elevator channel already includes the mix. OpenRC then skips its own compensation and retains trim, failures and servo travel. Flap-equipped recordings retain the owner per accepted interval. [AV-17-R5 evidence](../research/avanti-realism/AV-17-R5/README.md)

## Decisions

On November 17, 2026 the owner approved vehicle-scoped sharing and the two rate owners. F1 is the airplane guide key. A shipped model template or original Lua setup tool still needs research and owner approval under UI-15-ETX-04. [Flight-control decision record](../decisions/flight-sessions.md#distinguish-device-ownership-input-shaping-and-aircraft-mechanics)

## Steps

D6-ETX-00 retains the firmware and wizard revisions, OS hypotheses and original source audit. D6-ETX-01 records 89 passing Windows headless suites on its November 17 tree, including simulated radio inputs. The remaining gates apply to their respective configurations.

[Issue #37](https://github.com/bultodepapas/OpenRCsimulator/issues/37) reports a RadioMaster Pocket absent from OpenRC v4.0.2 on macOS 27.0.1. Firmware, USB mode, macOS HID enumeration and Godot events are unreported. For F1-ETX-01, compare the [packaged macOS radio reports](../TOOLS.md#radio-diagnostics) with the OS USB entry before changing classification or selecting an input bridge. A source-only or synthetic classification pass cannot settle this device report.

| Step | Acceptance still needed |
| --- | --- |
| F1-ETX-01 | On native Windows first, then Linux and macOS where available, run `"$(app/get-godot.sh)" --path app -- --input-report=input-report.json --t=20`. Use a test model with one switch per channel CH5–CH10. Repeat Classic and supported Advanced/Joystick/three-position Normal. Annotate build, OS, radio, firmware, mode, Godot `name`/`raw_name`, VID/PID, GUID, `is_joy_known`, axis indices/ranges, button transitions and any observations omitted by the bounded report. Resolve E5/E6 and A2/A3 before adding OS defaults or Linux-order fixtures. [Diagnostic route](../TOOLS.md#radio-diagnostics) · [F1 format](../research/radio-input/F1/README.md) |
| UI-15-ETX-01, UI-15-ETX-02, HUD-ETX-01 | Capture English/Spanish setup and guide at 1080p, including 200% text, then 1440p/4K and 720p last. Check Linux-order and Advanced-button journeys against F1. Help, preset text and the player guide describe Classic. The Help and preset text still describe transmitter rates unconditionally. Check owner wording and tie the layout text to the constants in the English source and all eight [configured translation catalogs](../../app/project.godot). |
| D6-ETX-03, HUD-ETX-02, HUD-ETX-03, HUD-ETX-04 | Add restart channel/label display, F1 for the quad's existing help and a bindable `controls_help` action. Exercise the guide's fresh-OFF cue in a live session and add its one-time warnings-bar entry. The proposed startup banner names switches and F1, appears once per profile revision, and clears after eight seconds outside the 1080p instruments. |
| D6-ETX-08 | Record a real radio flight with an in-flight rate change. Check live input, rate events and response, then complete exact replay on the matching engine/solver/backend. Replay consumes post-conditioning commands. Device mapping, calibration, rates/expo processing and pilot adaptation require live checks. NK owns backend requalification for the actual source or package. [Replay contract](../FLIGHT-LOGGING.md#compare-a-physics-change) · [Native qualification](../../research/native-kernel/README.md#normal-flight-backend-selection) |
| F4-ETX-01 | Qualify native Windows source and an actual exported build. Exercise detection through Save/restart, both activities, rate owners, P-51D gear/flap detents and supported smoke, Vantage with both flap-mix owners, and fixed-gear/unavailable equipment. Check focus loss, unplug/reconnect, stale switches, safe hold and deliberate recovery. Record each build/OS/firmware/radio/mode and pilot outcome separately. Linux and macOS require their own rows. [Hardware procedure and filmed F6 latency](controller-support.md#physical-acceptance-procedure) |
| D6-ETX-09, UI-15-ETX-04 | Optional bindings for wheel brake (hold), wing fold, canopy and tailhook need capability tests and unavailable-equipment feedback. For a template/Lua tool, investigate family-specific YAML, switch availability and licensing. The EdgeTX wizard is GPLv2. Ship original setup code only after hardware testing and owner approval. |

## Contracts kept

Selection, reconnect and focus recovery require fresh low throttle. A bound AUX needs fresh OFF evidence after a hold. Gear and flaps retain their last accepted targets, smoke stays off and a rate switch retains the current choice until rearmed. Weight on the wheels blocks gear retraction. Optional radio menus require separate verification of calibrated roll/pitch and distinct Accept, Back and Pause controls. Throttle never navigates. An invalid active mapping blocks flight commands. A nonfinite sample neutralizes outputs and revokes readiness. Preserve keyboard recovery and the last valid saved mapping on failure. [Input and recovery rules](controller-support.md#input-and-recovery-rules) · [Draft and capture contracts](controls-setup-ux.md#contracts-the-redesign-must-keep)

## Out of scope

Firmware changes, general mixer curves/reorder/failsafe, per-vehicle profile storage, branded radio art, telemetry, trainer links and F1 support in helicopter, airship or ground scenes.

## Risks

Treat physical switch labels, channel order and end-to-end latency as properties of a measured configuration. F1 observes Godot callbacks. Physical latency needs filming. Changes to session code can change exact-replay identity. The stale native receipts described in the [November implementation record](../research/radio-input/D6-ETX-01/README.md) apply to that recorded tree.
