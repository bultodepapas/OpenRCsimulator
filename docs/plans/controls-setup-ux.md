# Controls setup UX plan

The graphical Controls workspace, radio calibration and assignment assistant are implemented. [First launch](../FIRST-LAUNCH.md#controller-settings-current-source) explains how to use them. This plan owns the setup interface and its remaining usability work. [Controller support](controller-support.md) owns input behavior and qualification on physical devices. See the [roadmap](../../ROADMAP.md) for project priority.

## Ownership and step IDs

UI owns `UI-15-UX-*` in `app/ui/`, translations and interface tests. Input owns `D6-UX-*` in `app/input/`. The shell and flight-session owners integrate their respective calibration routes. [Track registry](../TRACKS.md)

| Implemented steps | Current behavior |
| --- | --- |
| UI-15-UX-01 | Home and in-flight calibration share a visual guide with Mode 1/2 gimbals, requested positions, progress and a raw channel monitor. The in-flight card leaves focus with the flight. The draft wizard adds a final FULL-to-LOW throttle check. [Radio setup](../FIRST-LAUNCH.md#radio-setup) |
| UI-15-UX-02, UI-15-UX-02b, UI-15-UX-02c | Action-specific accessible names, focusable help and field errors identify the control being edited. Closing a dirty workspace offers Save current, Discard or Keep editing. Saving the displayed profile leaves other dirty drafts open. Vehicle filters preserve hidden assignments. |
| UI-15-UX-03, UI-15-UX-04, UI-15-UX-08 | The workspace fits the device rail, live picture and editors to the available space and text scale. Focusing or pressing a control highlights it. The response curve uses the flight channel transform. The Keyboard card is read-only. Drafts and capture orchestration still live in the [editor](../../app/ui/controller_setup.gd). [Workspace](../../app/ui/controls/controls_workspace.gd) · [Response curve](../../app/ui/controls/response_curve.gd) |
| UI-15-UX-05, UI-15-UX-06 | Detect assigns a flight axis from sustained movement and rejects ambiguous motion. The capture panel supports AUX endpoint learning, action remaps and search by input. Swap and Replace validate the candidate draft. Reset applies to the displayed action category or all actions. [Assignment tests](../../app/tests/test_controls_assign.gd) |
| UI-15-UX-07 | The pilot opens the six-step assistant on demand. Devices needing setup get a one-time hint. Radios can enter calibration. Generic joysticks hand off to Flight axes for detection and explicit flight enablement. Cancel restores the previous draft and its calibration and menu evidence. [Assistant integration tests](../../app/tests/test_setup_assistant_wiring.gd) |
| D6-UX-01 | The quad exposes named Arm and Flight mode AUX bindings. Existing gear-bound arm profiles still work. The flight controller requires OFF then fresh ON at low throttle. [Quad input tests](../../app/tests/test_multirotor_arm_mode_aux.gd) |

The [implementation record](../research/controls-ux-2026-11-12/README.md#implementation-2026-11-12) identifies the tested source, synthetic journeys and native 1080p review. The [later controls audit](../research/controller-support-2026-10-14/README.md#external-controls-audit-corrections-2026-11-14) covers retained drafts, stale connections, raw-joystick setup and calibration conflicts.

## Remaining work

| Step | Evidence to collect or work to deliver |
| --- | --- |
| UI-15-UX-00 | Complete the pre-change layout and node-name test inventory and 1080p baseline for gamepad and radio fixtures, including the radio wizard. The [original audit](../research/controls-ux-2026-11-12/README.md#method) identified its revision and captured the no-device screen. Label later views with their own revision. |
| UI-15-UX-01 through UI-15-UX-08, native acceptance | Check calibration steps, focus, scrolling, control labels and gamepad-only editing at 1080p first, then 1440p/4K and 720p, in English and Spanish at 100% and 200% text. The November review recorded clipped radio Advanced preview text at 1080p. Retain the settings, device or fixture and observed result for each claim. |
| UI-15-UX-09 | Add trigger and stick-direction glyphs from the pinned Kenney pack when the archive can be retrieved and its hash verified. Automated retrieval previously returned HTTP 403. Record the added files in the [CC0 provenance](../../app/assets/input_prompts/PROVENANCE.md). |
| D6-UX-02 | Add keyboard flight-axis and shortcut remapping using physical keycodes, conflict checks and reset. Help, Home and hints must read the effective bindings. Exercise the default and remapped keys through the input path and retain the default-flight replay check. |
| UI-15-UX-10 | Observe at least three first-time users per available family (radio, gamepad, keyboard) setting up and flying unaided. Record time to first flight, wrong turns, failures and any assistance. The separate [proposed timings](controller-support.md#physical-acceptance-procedure) measure time to the gamepad test view and time to complete requested calibration. |

## Contracts the redesign must keep

- A preview reads the draft. It cannot drive the aircraft or establish physical centre, OFF or low-throttle evidence. The two calibration hosts share the picture. Their persistence boundaries differ. For an already verified in-flight mapping, **Save controller settings and calibrate** commits settings before the flight wizard opens. [Radio setup](../FIRST-LAUNCH.md#radio-setup)
- Edits and captures belong to the selected connection and generation. Reconnection, focus loss or cancellation can end capture. Consume its release before navigation resumes. During **Confirm OFF** the capturing controller's Back is ignored. Escape and the overlay's Cancel remain available. Preserve Back and Pause through conflict resolution.
- Radio recalibration retains unrelated settings and valid AUX bindings, lists displaced AUX sources and keeps measured channels for correction when action bindings conflict. A stale connection requires new measurements. Family identification can offer a starter. A radio reported as a known gamepad needs F1 evidence and an owner decision before changing that classification. [EdgeTX recognition](edgetx-airplane-controls.md#recognition-d6-etx-01)
- The workspace samples the visible device picture at bounded intervals and redraws changed controls. The assistant polls live previews only on its visible Test step. Glyph families change presentation. Bindings retain the physical controls. Preserve the [shell's focus and layout rules](menu-redesign.md#settings-and-controls) and check the affected [controller regressions](controller-support.md#automated-verification) for changes to the editor.

## Explicitly out of scope

Profiles have no vehicle field. Activity filtering and the approved airplane/quad AUX sharing rules cover the current need. Transmitter mixing stays with the radio unless a documented ownership setting selects simulator aircraft rates or flap compensation. [EdgeTX decisions](edgetx-airplane-controls.md#decisions) · [Flap compensation](../FIRST-LAUNCH.md#controller-settings-current-source)

Hardware mappings belong to SDL/Godot. Optional effects belong to the [controller plan](controller-support.md). Use existing glyphs and generic transmitter art. A branded JETI representation requires the [separate asset and permission review](jeti-support.md#steps-and-acceptance).
