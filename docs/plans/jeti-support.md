# JETI transmitter support plan

**Scope:** JETI DC/DS USB input, setup and maintained switches under [controller support](controller-support.md). Input/UI software is delivered; native device mapping, exported-package acceptance and physical latency remain open. [First launch](../FIRST-LAUNCH.md#controller-settings-current-source) owns player instructions; [the roadmap](../../ROADMAP.md) owns priority.

## Ownership and scope

Input owns D6-JETI identity/profile work, F1-JETI observations, F4-JETI device qualification and optional F6-JETI latency. UI owns UI-15-JETI setup, labels and selection; DT/PT owns packages. Reuse the registry, V2 store, conditioning, actions and AUX pipeline. Coordinate UI, overlays and session callers with their owners. Aircraft, helicopter and truck semantics remain with their activities; this work does not introduce a JETI branch in the simulation kernel. Do not tune aircraft data, solver or goldens to compensate for input.

USB joystick support excludes wireless telemetry, EX Bus, receiver integration and firmware modification. Keyboard/mouse and a separately selected menu controller remain recovery routes. Verified radio menu navigation follows the [shared ownership and recovery rules](controller-support.md#input-and-recovery-rules).

## Evidence-driven design

| Decision | Current contract and rationale |
| --- | --- |
| Recognize the family conservatively | [`JetiRadio`](../../app/input/jeti_radio.gd) requires VID `0x0483` / PID `0xA07C` plus corroborating JETI text. Ambiguous, emulated or contradictory identity cannot acquire the automatic family starter. The shared ST vendor ID, product string `JETI DC/DS Mass Storage` and observed GUID do not identify an exact model. |
| Offer a draft, preserve existing profiles | A fresh [Mode 2 starter](../../app/input/controller_profile.gd) uses roll 0, inverted pitch 1, absolute throttle 2 and yaw 3, with a new UUID and no copied association. Applying Mode 2 to an existing draft preserves its identity, calibration values, AUX and explicit actions while selecting the preset's primary axis indices. Recognized unsaved radios need setup/calibration; [stored V2/legacy mappings take precedence](../../app/input/controller_service.gd). Do not silently change a saved joystick's kind or replace its calibration. |
| Clear actions explicitly | The JETI starter explicitly unbinds actions and retains Backspace/Escape recovery. **An empty `actions` dictionary still inherits base bindings**, including on legacy profiles. “Use safe radio actions in draft” is an explicit Save/Cancel operation preserving identity, calibration and AUX. [Action resolution](../../app/input/controller_actions.gd) · [Setup](../../app/ui/controller_setup.gd) |
| Distinguish labels from observations | [Prompts](../../app/ui/controller_prompts.gd) use configured switch names and numeric indices, without gamepad glyphs for radio buttons. The user captures/names controls; no factory Sa–Sj map is installed. Full raw identity remains available alongside the short family label. |
| Treat positions as absolute requests | Two-/three-position groups serve supported equipment through the shared AUX contract below. Repeatedly toggling/cycling a function cannot represent a maintained switch. [Rate and flap ownership](edgetx-airplane-controls.md#rates-and-flap-compensation) remains explicit so transmitter shaping is not applied twice. |

The [original correspondence, four-page PDF, CFG and USB dump](../research/radio-input/D6-JETI-00/README.md) remain frozen. Windows Sa=1/2/3 and Sb=4/5/6 are not verified Godot indices. Eight analog values and 32 HID button usages do not prove eight usable Godot axes or 32 physical buttons. Sc–Sj, spare buttons 31/32 and P5–P8 ordering need observation. `bcdDevice` is not transmitter firmware; the mass-storage interface requires no drive access for joystick control.

## Implemented contract

The additive V2 AUX form is `{"type":"switch","buttons":[up,middle,down],"invert":false,"label":"Sa"}`; two-position hardware uses `[up,down]`. Members are distinct integers **0–127**, `invert` is required, and an optional nonempty label is at most **24 characters**. [Binding validation and sampling](../../app/input/smoke_aux.gd) is shared across radios.

Every member is reserved against same-vehicle AUX and conflicting flight actions. One airplane AUX and one quad AUX may share a physical control under the [later ownership decision](edgetx-airplane-controls.md#decisions); same-vehicle overlaps remain invalid.

One complete group is sampled per poll. Exactly one active position yields 0/0.5/1, or 0/1 for two positions, reversed by inversion. Zero/multiple positions fail closed and reset arming. Initial enumeration never arms: after a baseline, move away from OFF and back, or return an initially ON switch to OFF. A selected-device OFF press plus coherent OFF sample arms at zero. This equipment gate remains separate from radio low-throttle evidence and explicit recovery. Capture consumes its source transition without requiring every maintained switch to be released together. Same-group capture permutations swap atomically. [Runtime controls](../../app/tests/test_jeti_runtime.gd) · [Identity controls](../../app/tests/test_jeti_identity.gd)

## Feedback update — 2026-10-26

The [October 19 intake](../research/radio-input/D6-JETI-00/README.md) and [October 26 reply](../research/radio-input/D6-JETI-00/feedback-2026-10-26.md) report DC-16II basic flight, recognition, clean initial assignments, button mapping and stick preview. The exact tested binary, firmware and complete switch installation were not supplied; the October 26 reply also did not restate the OS. The v0.1.6 invitation does not establish the binary used.

The reported scroll reset has a [software repair and retained regression evidence](../research/radio-input/D6-JETI-01/scroll-repair-2026-10-26.md). The identical 1,296-check case changed from 544 failures to zero; the final 1,344-check fixture covered successive assignments and explicit scrolling. Native Windows 1080p keyboard evidence did not use a transmitter. The initial 64×64 headless reproduction and failed full-suite import retain their limits. A physical/package retest remains open.

## Steps and acceptance

| ID | Status, remaining work and proof |
| --- | --- |
| **D6-JETI-00** | Intake complete; preserve original attachments and [source manifest](../research/radio-input/D6-JETI-00/source-manifest.json). |
| **D6-JETI-01 / D6-JETI-02 / D6-JETI-03** | Software delivered: family recognition/Mode 2 draft, explicit clean actions and maintained-switch AUX. [Implementation](../research/radio-input/D6-JETI-01/README.md) retains focused results, initial full-suite preflight failure and golden-failure isolation. Fixtures do not qualify devices. |
| **UI-15-JETI-01 / UI-15-JETI-02** | Family/raw names, configured labels, previews, EN/ES guidance, per-position capture, inversion, conflict checks and Save/Cancel are implemented. Synthetic captures do not resolve the original device's reported missing initial `J`. |
| **UI-15-JETI-04 / UI-15-JETI-04-R1 / UI-15-JETI-04-R2** | Scroll/focus and malformed-value diagnostics repaired. Same-section capture preserves navigation; reflow keeps the edited mapping visible while explicit scrolling wins. Fixtures cover EN/ES, 100%/200% text and 1080p/1440p/4K/720p; physical/package acceptance remains F4. |
| **UI-15-JETI-05** | Related Workshop lighting rejection, controller reflow and Statistics history repairs have [cross-menu evidence](../research/menu-investigations/scroll-focus-2026-10-26.md), including separately reproduced layout failures. |
| **F1-JETI-01** | First correlate an actual DC-16II's analog controls, switch positions, signs/ranges and initial held states with Godot. Record the identity fields in the protocol below. This gates model-specific labels and automatic assignments. |
| **F4-JETI-01** | After input/UI work, complete native Windows and exported-package protocol; retain a reproducible build/profile for the original tester's next authorized review. Limited external success does not close the row. |
| **F4-JETI-02** | Additional DC/DS models, stick modes and native Linux/macOS each need a separate model/firmware/mode/OS result. |
| **F6-JETI-01** | Optional after functional qualification: at least **30 filmed transitions**, median/p95 and uncertainty using [F6](../research/radio-input/F6a/README.md#owner-camera-protocol-f6-still-pending). Descriptor `bInterval=5 ms` is not end-to-end latency. |
| **UI-15-JETI-03** | Optional 3D transmitter representation remains proposed. The existing selectable **photo-based HUD-05 overlay** is a separate delivered feature; see [overlay behavior](flight-overlays.md) and [its provenance](../../assets/ui/jeti-ds24-ii/README.md). The owner reports permission for website photographs/resources in this simulator, not a general license. Prefer a suitable existing free asset after checking its terms, rather than recreating an available model. Record source and terms, and obtain or document JETI permission covering any proposed branded 3D representation before integration. The existing website-photo permission and intake PDF supply no such grant. Functional support proceeds independently. |

## Verification protocol

Use [radio diagnostics](../TOOLS.md#radio-diagnostics), the [F1 report](../research/radio-input/F1/README.md), existing OS controller tools and the [shared automated checks](controller-support.md#automated-verification). For changed runtime code, check profile/store/registry/actions/prompts/setup/AUX and affected activity consumers, then integrated parse/suite requirements. Fixed-wing replay consumes post-conditioned commands and cannot verify new calibration, mapping or rate processing.

For each physical DC-16II row:

1. Record build, engine, native OS, firmware, stick mode, switch installation, USB connection and driver/wrapper. Move all P1–P8 controls and each installed switch separately; compare signs/endpoints with the supplied Mode 2 map and verify real low throttle. **F1 is bounded/event-based:** separately document unmoved startup positions, split/repeat truncated reports and leave unknown controls unknown.
2. Start with disposable preferences, select/calibrate the radio, review the draft and map smoke/gear/flaps only where supported. Assign five successive lower-list actions, reject a duplicate, cancel another capture and check AUX positions. Save/restart; repeat EN/ES, narrow-window setup, Back/Pause and dirty-draft cancellation.
3. Hold switches through launch, menu entry, capture and focus changes. Require no synthetic pause, trim, calibration, restart or equipment action; deliberate movement produces the intended request/state. Check the independent equipment and low-throttle recovery gates above.
4. Complete at least **ten disconnect/reconnect cycles**, including raised throttle and active switches, plus focus loss and host sleep/resume. Require a safe hold, fresh low-throttle evidence and explicit **Continue** before resuming the held flight. A second gamepad or ambiguous controller must not silently take over flight or menus.
5. Fly the configured airplane and check helicopter/truck selection and safety regressions without extending the airplane's qualification to those activities. Repeat the core flow outside the editor in the exported Windows package. Retain identities and `pass`, `limited`, `fail` or `untested`; redact serials/host identifiers. Pilot feel, physical realism and latency have separate evidence.

## Open evidence requests and rollback

The next authorized hardware handoff needs the actual tested version, firmware and switch configuration, Godot Sa–Sj/spare-button and P5–P8 maps, stick-mode effects, RF-module behavior in USB mode and descriptor differences across models. The tester's voluntary availability is not a delivery dependency.

Keep preset revisions separate from user profiles. Preserve the supplied CFG and its provenance; use disposable copies for the [supplier-profile probe](../../research/input/jeti/verify_supplied_profile.gd). Keep legacy axis/single-button profiles readable, reject invalid extended bindings and preserve the last working store on failed edits or rollback.
