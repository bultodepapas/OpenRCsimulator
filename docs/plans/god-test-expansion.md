# GOD TEST: Scenario and Configuration Expansion Plan

**OpenRC Simulator — December 6, 2026**\
**Reviewed source:** `1c7bcdd9189acf895a98c269478e1ab80282eddd`\
**Status:** Source-grounded design proposal following the GOD TEST audit. No product code was changed and no simulator, GPU, native audio or physical-device run was performed for this expansion.

## Ownership and related work

This is a proposed functional expansion of the [GOD TEST owning plan](god-test.md). The [hardening work packages](god-test-hardening.md) address the confirmed execution, result and UI-boundary defects first. The [machine-readable scenario catalog](god-test-scenario-catalog.json) carries the same 64 proposed cases; it is not an executable current GOD TEST manifest. The [6 December audit](../research/god-test/2026-12-06-code-audit.md) and [7 December deeper review](../research/god-test/2026-12-07-deep-code-audit.md) retain the evidence. No feature or hardware qualification is implied by adding this specification.

## Recommendation

The later [physical-course implementation and phased plan](god-test-physical-courses.md)
owns runway friction/contact evidence, drone gates and car laps/jumps. Its 20
experimental executable presets are separate from this document's 64 proposed
functional cases; audio, display and Settings coverage below remains planned.

Expand GOD TEST with **curated scenario packs, reusable configuration profiles and a typed adapter over existing tools**. The highest-value work is complete user workflows: edit a setting, observe its live effect, Keep or Revert, reopen, relaunch, and verify what actually took effect. Audio, display, camera, input and lifecycle coverage should share that framework.

The repository already has substantial capability. GOD TEST exposes vehicle/environment/render options; the application has many more Settings controls; the debug bridge offers UI interaction and MCP tools; the audio tools provide focused native captures. Integrating these behind a consistent plan/result contract will save more work than rebuilding their mechanisms. [S01–S09]

This document proposes **64 scenarios in eight packs**. All catalog entries are proposed GOD TEST integrations, extensions or future routes. An existing application feature or standalone test is not the same as existing GOD TEST coverage. The accompanying JSON is an implementation backlog, **not an executable GOD TEST v1 manifest**.

## 1. What exists and what needs integration

| Area | Existing capability in the reviewed source | Expansion needed |
|---|---|---|
| GOD TEST | Named scenarios; vehicle families; time, weather, sky, landscape, camera; resolution, renderer/driver, cap, VSync, fixed and experimental dynamic scale; fixed/automatic graphics. | More workflows, per-case profile composition, settings transactions, audio modes and structured integration adapters. |
| Settings | Keep/Revert, close-discard, 15-second display trial; graphics, sound, camera, language, text size and presentation settings. | Exercise actual edits and lifecycle; record requested, effective, persisted and reloaded values independently. |
| Profile setup | GOD TEST creates fresh owned settings, refuses existing settings and seeds Master volume to zero. | A separate owned functional profile mode supporting deliberate reuse and relaunch. Preserve existing benchmark isolation and silent defaults. |
| Debug tools | `look`, typed UI actions, `catalog`, `prefs`, window/render state, scripts, crawl, seeded monkey, soak, checkpoints and MCP. | Stable scenario semantics, typed assertions, machine-readable step records, explicit mandatory coverage and cleanup orchestration. |
| Audio tools | Menu, gameplay, wind, mechanical, contact, pump-stress and fleet captures, with integrity checkers. | Common GOD TEST receipts and configuration, appropriate native-driver admission, a validated final-output observation where required. |
| Display evidence | Window/viewport and rendering observations; screenshot support with a renderer. | Actual target-device qualification for drawable pixels, OS focus and physical display claims; no inference from saved preferences alone. |

The source details matter. `menu_settings` opens, dwells and closes Settings while checking paused state. The separate phase called `settings` changes paused lighting/sky. Neither is a general Settings transaction suite. Language, update preferences and telemetry have their own immediate-save contracts, unlike reversible presentation drafts; routine isolated suites should keep service activity controlled. `prefs` reads application/config state; it is not independent evidence of disk persistence. [S03, S04, S06, S08]

## 2. Configuration design

### Three things a user chooses first

1. **Goal:** smoke, settings, audio, display, lifecycle, regression or performance.
2. **Target:** supported vehicle/scene plus execution environment and declared device capabilities.
3. **Budget:** maximum cases, wall time, repeats and artifact volume.

Show a resolved plan before launch: accepted cases, excluded combinations with reasons, expected evidence, required devices, settings that need relaunch and coverage still missing. Advanced controls remain available without making every run start with dozens of options.

### Profile composition

Use a versioned functional campaign envelope while retaining the current `openrc-godtest-scenario-v1` contract. Resolve **defaults → named profile → campaign overrides → case overrides**, then validate the complete result with the product and GOD TEST constraints. CLI overrides should have an explicit, documented final position if introduced; do not add hidden precedence.

Record each resolved value with its origin and application boundary. Preserve explicit `false`, `0` and `off`. Reject unknown keys and ambiguous targets. Distinguish a test fixture's starting preferences from settings changed through the real UI.

Profile reuse is platform-specific. The debug launcher's `--profile DIR` isolation works on Linux/Windows; it does not by itself redirect Godot's macOS user directory. A Mac persistence scenario must use and verify the unique-project/owned user-directory mechanism, preserve that verified identity for relaunch, or report unsupported. Reuse the existing GOD TEST isolation owner instead of treating a path argument as proof of isolation. [S03, S07]

| Configuration group | Useful fields to expose through the proposed layer | Important boundary |
|---|---|---|
| Scenario | Pack, case IDs/tags, vehicle, accepted route/start, environment, deterministic seeds, repeat count. | Discover admissible starts/maneuvers by family; do not assume a single pilot works for all vehicles. |
| Display | Admitted resolution/mode, cap, VSync, scale, renderer, reconstruction and capability-derived alternatives. | Product availability and GOD TEST admission are separate; actual output must be observed. |
| Graphics | Scene/aircraft/tree/ground detail, shadows, birds, meadow, lighting and existing effects. | Each setting applies live, at next flight or at restart according to its actual owner. |
| Sound | Silent/logical/native-capture intent, Master/Menu levels, audio seed, required driver, tap, duration and capture limit. | New GOD TEST fields; silent gain is not equivalent to no mixer work. |
| Camera | Admitted view, FOV, auto zoom/law, aids, magnifier, chase distance, sensitivity, inversion. | Use current product option sets, not arbitrary values. |
| Interface/input | Locale, text size, motion/panel preferences, keyboard path or explicitly synthetic/physical device fixture. | Simulated input does not qualify HID hardware or assistive technology. |
| Profile lifecycle | Fresh fixture, clone of a declared test fixture, or deliberate same-run owned reuse; reopen/relaunch policy. | Never reuse a player's live profile accidentally; current GOD TEST fresh-only behavior stays intact. |
| Evidence | Structured events, snapshots, screenshots, PCM, frame watch, counters, retention limits. | Capture can perturb timings; measured performance windows declare observer cost/mode. |

### A useful audio mode contract

- **Silent:** preserve current silent desk-run behavior; Master is muted while normal stream/mixer workload may remain.
- **Logical:** use the appropriate headless/Dummy path for bus state, configuration, events and lifecycle; no signal or audibility claim.
- **Native capture:** explicitly request and verify a supported native driver, declared gains and validated observation points. Retain actual driver, sample rate/channels, tap/effect order, sample counts and wall clocks.
- **Listening review:** an optional review activity using a known output device and retained captures; subjective source fit is recorded separately from automated pass/fail.

Do not silently fall back from a required native capture to Dummy. Audio output device selection, live device changes and a separate aircraft/environment/effects mixer are potential **product additions**, not current GOD TEST controls established by this review. Begin with read-only device/driver diagnostics and existing Master/Menu settings. [S03, S04, S09, S17]

### Illustrative recipe — proposed syntax only

```json
{
  "schema": "openrc-functional-campaign-proposal-v1",
  "id": "sound-settings-persistence",
  "intent": "functional",
  "profile": "settings-owned-profile",
  "requires": ["settings_ui", "owned_profile_relaunch"],
  "cases": [{
    "id": "SET-05-AUD-01",
    "steps": [
      {"action": "open", "screen": "settings"},
      {"action": "choose", "control": "settings.master_volume", "value": 0.35},
      {"action": "choose", "control": "settings.menu_volume", "value": 0.0},
      {"action": "press", "control": "settings.keep"},
      {"action": "assert_setting", "scope": "effective", "key": "master_volume", "value": 0.35},
      {"action": "relaunch", "profile": "same_owned_profile"},
      {"action": "assert_setting", "scope": "reloaded", "key": "master_volume", "value": 0.35}
    ],
    "evidence": ["step_events", "configuration_diff", "profile_receipt"]
  }]
}
```

This is a design example, not a command to paste into the current CLI. Stable semantic control IDs, `assert_setting`, the campaign envelope and the relaunch action require implementation. Underneath, the adapter should resolve current live UI controls and use their supported interaction path rather than bypassing the UI to write a setting. [S07, S08]

## 3. Evidence and outcome model

Every scenario should answer: **what was requested, what was done, what was observed, what was saved, and what survived the required lifecycle boundary?**

| Observation | Can establish | Cannot establish alone |
|---|---|---|
| Config/bridge readback | Accepted/current values and logical state. | Disk persistence, visible layout or physical output. |
| Saved file plus clean relaunch | Persisted and reloaded values for the owned profile. | That every renderer/device applied them correctly. |
| Rendered screenshot/sequence | Captured scene, layout and visible state at the observed times. | Physical monitor refresh, tearing, HDR or controller-to-photon latency. |
| Native PCM capture | Digital signal at a known tap, waveform integrity and bounded mixer observations. | Speaker output, subjective realism or hardware output latency. |
| Accepted simulation telemetry | Achieved state/contact/session invariants within the declared model contract. | That a scheduled phase happened physically just because its name appears. |
| Target-device review | The specifically measured hardware behavior and human observations. | Every OS/GPU/display/device combination. |

Preserve separate outcomes: `passed`, `failed`, `unsupported`, `skipped`, `cancelled`, `inconclusive`. A mandatory case that did not run or lacks required evidence prevents a complete suite pass. Keep original attempts; a later successful retry does not erase an earlier failure.

Common evidence should include source/engine/config identity; run/case/attempt/session/profile IDs; ordered typed steps and replies; accepted simulation ticks and monotonic wall times; requested/effective/persisted/reloaded settings; actual runtime/device capabilities; original logs and checksummed attachments; cleanup/finalization status. This extends the audit's evidence-integrity fixes rather than relying on a green exit code.

### Audio capture boundary that must be fixed in the integration

The current gameplay probe attaches capture to the Soundscape output bus, which is subsequently sent to Master. It therefore does not by itself establish whole-game Master mute, the final Master limiter behavior, or the combined menu/crash/flight mix. A final-output check needs an appropriate observed tap with effect/volume order verified by a known gain/mute stimulus; keep isolated buses for diagnosis. [S06, S09–S11]

### Clock and physics rules

UI trial and timeout behavior uses monotonic wall time. Audio duration uses sample frames and wall time. Simulation claims use accepted ticks and session/attempt epochs. Keep these clocks explicit. Retain the established 240 Hz float64 simulation contract; graphics and audio settings must not silently alter physics. Match exact replay comparisons only within their supported source/model/backend contract. [S03, S09, S16]

## 4. Scenario catalog

**Priority:** P1 = a correctness prerequisite when its pack is enabled; P2 = broader coverage after that foundation; P3 = future route work. These are backlog priorities, not severity labels for newly discovered bugs. The first delivery should select a small subset of the P1 cases, not attempt all packs at once.

**Delivery kind:** `adapter` reuses an existing app/tool capability; `orchestration` composes lifecycle/coverage behavior; `instrumentation` needs a new explicit observation or fault seam; `new_capability` adds runner semantics or a new qualified route. Every scenario remains proposed until implemented and executed with its required evidence.

| Pack | Proposed cases |
|---|---:|
| SET — Settings transactions and persistence | 9 |
| DSP — Display and graphics | 12 |
| AUD — Audio | 15 |
| UI — Interface, accessibility and input | 5 |
| ENV — Environment and effects | 5 |
| CAM — Camera | 4 |
| LIF — Lifecycle and fleet integration | 6 |
| WF — Developer and agent workflow contracts | 8 |

### SET: Settings transactions and persistence

#### SET-01 — Keep, close and reopen (P1; adapter)

**Workflow:** Open Settings from Home, change an admitted frame cap and menu volume, Keep, close and reopen.

**Assertions:** Draft, live values and committed values agree; reopening reads the committed values; focus returns to Home.

**Evidence:** Before/draft/after configuration, UI action receipts, engine readback, profile file hash. **Execution scope:** Logic for values; rendered UI for visibility and focus.

**Reuse:** Settings and bridge choose/press/prefs. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd), [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S21](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/tests/test_ui_settings_integration.gd)

#### SET-02 — Revert and close without saving (P1; adapter)

**Workflow:** Preview display, sound and reversible interface edits (text size, opaque panels, reduced motion); Revert. Repeat, then close without Keep.

**Assertions:** Saved values and reversible live previews return to the accepted baseline; no leftover trial; Home remains usable.

**Evidence:** Saved baseline, preview and restored readbacks, action sequence, settings hashes. **Execution scope:** Logic; native window session for actual window restoration.

**Reuse:** Settings revert and close semantics. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S14](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/settings_revert.txt)

**Boundary:** Language, update preferences and telemetry have separate immediate-save contracts. SET-04 covers language; update/telemetry service tests require controlled stubs and are outside this reversible-draft case.

#### SET-03 — Mixed draft with timed display rollback (P1; adapter)

**Workflow:** Change a display-trial key, then sound and text size; let the unconfirmed display test expire; resolve remaining edits explicitly.

**Assertions:** Only display-trial keys revert after the wall-time deadline; sound/accessibility edits remain pending until Keep, Revert or Close.

**Evidence:** Monotonic trial deadlines, before/after draft fields, route/focus and screenshots. **Execution scope:** Logic plus rendered/native window verification.

**Reuse:** Existing 15-second display trial. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S21](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/tests/test_ui_settings_integration.gd)

**Boundary:** A blocked main thread cannot execute a rollback while blocked; retain render-barrier timing instead of inventing a real-time guarantee.

#### SET-04 — Language immediate save (P1; adapter)

**Workflow:** Change language with an unrelated display draft open; Revert the display draft; reopen and relaunch the owned profile.

**Assertions:** Language applies and persists immediately; reverting unrelated settings does not undo it; save errors are visible.

**Evidence:** Locale, localized UI snapshot, independent persisted/reloaded locale and unrelated draft state. **Execution scope:** Logic; rendered UI for glyphs and layout.

**Reuse:** Language picker and language save status. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S21](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/tests/test_ui_settings_integration.gd)

#### SET-05 — Persistence across an owned relaunch (P1; orchestration)

**Workflow:** Start with fresh owned preferences, Keep supported settings, stop cleanly, relaunch the same owned profile and open Settings.

**Assertions:** New process/session identities are recorded; persisted settings reload correctly; required next-launch changes take effect.

**Evidence:** Both launch receipts, profile identity and hashes, on-disk values, post-launch effective readbacks. **Execution scope:** Logic for portable preferences; target OS/backend for native settings.

**Reuse:** Debug launcher profile support and product preferences. [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd), [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md)

**Boundary:** Current GOD TEST refuses pre-existing settings. Add an explicit functional profile lifecycle. Debug --profile isolation applies on Linux/Windows; macOS requires the verified unique-project/owned user-dir mechanism and the same verified identity across relaunch, otherwise this case is unsupported. --profile alone does not isolate macOS player preferences.

#### SET-06 — Save failure and retry (P1; instrumentation)

**Workflow:** Inject a controlled write failure into a disposable profile, attempt Keep, repair only the fixture and retry.

**Assertions:** No false successful-save result; prior accepted data survives; visible error and pending edits remain coherent; retry commits.

**Evidence:** Injected fault, write result, saved file hashes, UI error state and retry outcome. **Execution scope:** Logic; rendered UI for error visibility.

**Reuse:** Existing persistence error handling. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd)

**Boundary:** Requires a bounded test seam or fixture. Never damage or make a player profile unwritable.

#### SET-07 — Invalid and future-version preferences (P2; instrumentation)

**Workflow:** Launch disposable fixtures with invalid values, malformed content and a future schema, one case at a time.

**Assertions:** Product-defined rejection, backup, recovery or safe defaults occur explicitly; no silent destructive rewrite or partial success.

**Evidence:** Input fixture hash, load/recovery result, retained original, effective values and visible diagnostics. **Execution scope:** Logic; rendered UI if a recovery notice is expected.

**Reuse:** Preference validators and backup/recovery owners. [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd)

**Boundary:** Specify expected behavior per file/version from its owner before adding a pass oracle; different preference files may differ.

#### SET-08 — Restore recommended graphics defaults (P1; adapter)

**Workflow:** Change graphics and RC circuit settings; Restore graphics defaults, Revert; repeat and Keep.

**Assertions:** Only the owned graphics fields return to recommendations; the physical RC circuit setting remains intact; calibration reset errors are explicit.

**Evidence:** Recommendation inputs, graphics key set, draft/committed values and calibration status. **Execution scope:** Logic for policy fixtures; target GPU for its actual recommendation.

**Reuse:** Restore-defaults transaction and GPU ownership. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd)

#### SET-09 — Apply settings at their real boundary (P1; adapter)

**Workflow:** Change representative live, next-flight and restart-dependent settings; inspect now, after next flight and after relaunch as required.

**Assertions:** Each setting changes only at its documented boundary; the UI accurately reports pending/restart requirements; inactive values are preserved.

**Evidence:** Per-setting application contract, requested/effective/persisted/reloaded values and lifecycle events. **Execution scope:** Logic plus the renderer/device needed by the setting.

**Reuse:** Application presentation and settings handlers. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd), [S13](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/render/camera/camera_settings.gd)

**Boundary:** Derive boundaries per field. A successful setter or prefs response is not independent disk or next-launch proof.

### DSP: Display and graphics

#### DSP-01 — Windowed and borderless transaction (P1; adapter)

**Workflow:** Preview windowed to borderless; Keep and return. Repeat with Revert and with Close.

**Assertions:** Actual mode changes as supported; resolution selection is disabled in borderless; restored geometry remains usable.

**Evidence:** Requested mode, OS/window readback, position/size, viewport, screenshots and restored state. **Execution scope:** Owned native window manager session; logic only can check control policy.

**Reuse:** Window settings and debug window command. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd), [S08](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/debug_bridge.gd)

**Boundary:** The exposed product modes here are windowed and borderless, not a claim of exclusive fullscreen.

#### DSP-02 — Supported resolutions and desktop fitting (P1; adapter)

**Workflow:** Run admitted sizes, beginning at 1920x1080; request a supported size larger than the usable desktop and inspect fitted geometry.

**Assertions:** Actual fitted size follows product policy; title bar and Keep/Revert/Close remain reachable; requested and actual sizes are distinct.

**Evidence:** Usable desktop rectangle, requested/actual window size, viewport and UI capture. **Execution scope:** Owned native display; rendered offscreen coverage must retain its narrower scope.

**Reuse:** Resolution admission and window fitting. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd)

#### DSP-03 — Frame cap and VSync changes (P1; adapter)

**Workflow:** Preview admitted caps and VSync modes, Keep and Revert in separate cases, then observe a matched rendered workload.

**Assertions:** Engine cap and display-server VSync readback match the admitted effective settings; configuration and timing results remain separate.

**Evidence:** Requested/effective values, backend, callback intervals and workload identity. **Execution scope:** Logic for controls; rendered target driver for behavior.

**Reuse:** Existing GOD TEST controls and Settings. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S02](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/godtest.py), [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd)

**Boundary:** A configured cap is not achieved FPS. Callback intervals do not establish monitor refresh, tearing or physical presentation.

#### DSP-04 — Fixed 3D render scale (P1; adapter)

**Workflow:** Use native reconstruction and admitted fixed scales in separate matched runs; Keep/Revert through Settings where supported.

**Assertions:** Observed viewport scaling agrees with effective policy; UI output size and internal 3D resolution are recorded separately.

**Evidence:** Window, viewport and observed 3D scale/output receipt, render configuration and screenshots. **Execution scope:** Rendered target GPU/backend.

**Reuse:** Existing render_scale admission and viewport diagnostics. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S08](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/debug_bridge.gd)

#### DSP-05 — Experimental dynamic resolution (P2; adapter)

**Workflow:** Request an admitted target and ceiling on a supported patched renderer; observe a declared demanding scene.

**Assertions:** Capability, activation, scale bounds and fallback are explicit; a target is never reported as achieved FPS without measurement.

**Evidence:** Runtime capability, requested/effective target, scale/time series, backend and phase timing. **Execution scope:** Supported rendered Vulkan/Metal path under current GOD TEST admission.

**Reuse:** Existing dynamic-resolution controls. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd)

**Boundary:** GOD TEST currently admits fewer combinations than the Settings UI. Do not broaden support merely because a picker contains an option.

#### DSP-06 — Reconstruction and unavailable choices (P2; adapter)

**Workflow:** Discover actual Native/FSR/DLSS/MetalFX availability, exercise available modes and inspect unavailable ones with a reason.

**Assertions:** Selection, effective reconstruction and any fallback agree; preserved inactive MSAA/scale values survive mode switches.

**Evidence:** Hardware/backend capability receipt, UI options, effective renderer values and screenshots. **Execution scope:** Each required GPU/OS/renderer; policy-only fixtures are separate.

**Reuse:** Existing reconstruction UI and capability checks. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd), [S08](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/debug_bridge.gd)

**Boundary:** These product options are capability-dependent and are not all current GOD TEST manifest fields.

#### DSP-07 — Automatic graphics and manual overrides (P1; adapter)

**Workflow:** Capture a fresh recommendation; Keep selected manual changes; relaunch the owned profile and re-evaluate policy.

**Assertions:** Manual fields retain their saved ownership and values; automatic fields follow the actual recommendation; provenance is visible.

**Evidence:** Policy inputs/recommendation, GPU-owned keys, user overrides and reloaded values. **Execution scope:** Logic policy fixtures; actual target GPU for hardware-derived results.

**Reuse:** Automatic graphics policy and preferences ownership. [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd)

**Boundary:** GOD TEST automatic seeding is not by itself the complete first-install/onboarding flow.

#### DSP-08 — Scene and aircraft detail levels (P2; adapter)

**Workflow:** Exercise supported scene/aircraft detail, tree and ground settings at their actual live or next-flight boundary.

**Assertions:** Visible/detail state changes as intended; disabled features release the work/resources their owners promise; physics contract is unchanged.

**Evidence:** Effective settings, scene diagnostics, screenshots, resource counters and separate performance passes. **Execution scope:** Logic for policy; rendered scene for appearance and target hardware for cost.

**Reuse:** Existing detail preferences and application handlers. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd)

**Boundary:** A screenshot cannot prove avoided CPU/GPU work; use owner diagnostics and matched measurements.

#### DSP-09 — Shadows and aircraft lighting (P2; adapter)

**Workflow:** Use day/night fixtures to vary available shadow quality/technique/distance, aircraft lighting and reduced flashes.

**Assertions:** Effective choices and supported fallbacks agree; shadow/light visibility and reduced-flash policy match the selected mode.

**Evidence:** Configuration receipts, light/shadow state, fixed-view captures and separate cost measurements. **Execution scope:** Rendered target backend; temporal/light comfort still needs human review.

**Reuse:** Existing shadow and aircraft-lighting controls. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd)

#### DSP-10 — Settings transitions and graphics cost (P2; orchestration)

**Workflow:** Measure entering Settings, previewing a graphics change, committing and returning to the same accepted scene; run a separate steady interval.

**Assertions:** Transition hitches are attributed to actions; steady-state cost is separated from warmup, capture and configuration changes.

**Evidence:** Step timestamps, frame-watch incidents, workload/config identity and steady/transition labels. **Execution scope:** Rendered target hardware with exclusive measurement admission.

**Reuse:** Existing frame watch and GOD TEST phase reporting. [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S15](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md)

**Boundary:** Functional screenshot/profiling passes are not interchangeable with a quiet performance baseline.

#### DSP-11 — Native focus loss and return (P1; adapter)

**Workflow:** Lose OS focus during a stable flight or bounded load checkpoint, return, then explicitly Continue.

**Assertions:** Expected hold/pause and released inputs occur; returning focus does not silently resume an unsafe/held session; Continue resumes appropriately.

**Evidence:** OS focus events, route/hold state, accepted ticks, inputs and explicit resume receipt. **Execution scope:** Owned native OS session; synthetic notifications qualify logic only.

**Reuse:** Existing focus/pause handlers. [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd), [S16](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/tools/shared.md)

#### DSP-12 — Output pixels and display scale (P2; instrumentation)

**Workflow:** On each admitted display target, record requested size, window coordinates, drawable/output pixels and internal 3D pixels where observable.

**Assertions:** The report never equates logical window size with drawable or reconstructed output; missing observations remain unavailable.

**Evidence:** Display identity/scale, backend, actual output/drawable/internal sizes, screen capture and instrumentation provenance. **Execution scope:** Actual target display/GPU; Apple Silicon Retina requires its own native-pixel evidence.

**Reuse:** Existing viewport/render diagnostics plus missing observation adapters. [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S08](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/debug_bridge.gd), [S16](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/tools/shared.md)

**Boundary:** Monitor switching, HDR, variable refresh and physical presentation require separate future capability-specific tests.

### AUD: Audio

#### AUD-01 — Sound settings preview and persistence (P1; adapter)

**Workflow:** Change Game and Menu volume through zero, 35% and full level; Keep/reopen/relaunch, then repeat with Revert.

**Assertions:** Slider values, live Master mute/gain, menu gain and saved/reloaded settings agree; Revert restores the baseline.

**Evidence:** UI receipts, bus state, owned profile hashes and optional verified native output capture. **Execution scope:** Logic; rendered UI for layout; native capture for digital output.

**Reuse:** Sound settings and presentation application. [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd), [S21](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/tests/test_ui_settings_integration.gd)

**Boundary:** Current GOD TEST seeds Master=0. An opt-in functional audio profile is new work.

#### AUD-02 — Master and Menu mute matrix (P1; instrumentation)

**Workflow:** Cross Master zero/nonzero with Menu zero/nonzero during a known active aircraft voice and a requested menu cue.

**Assertions:** Master gates whole-game output; Menu gates its own cues; Test sound is disabled at zero Menu; voice activity is not mistaken for audible output.

**Evidence:** Logical cue/voice state, separate upstream and verified final-output captures, gain/mute stimulus and tap position. **Execution scope:** Logic for routing; verified native post-Master output for silence/gain.

**Reuse:** Menu service, Master application and audio capture tools. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd), [S10](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/gameplay_probe.gd), [S11](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/soundscape.gd), [S18](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/menu_audio.gd)

**Boundary:** The current gameplay Soundscape tap is before Master. Add and validate the correct output observation rather than claiming whole-game mute from that tap.

#### AUD-03 — Menu cues and committed Quit tail (P1; adapter)

**Workflow:** Navigate, focus, select, Test sound, Back, Pause/Continue and committed Quit at declared audible and zero levels.

**Assertions:** Logical cues have correct order/ownership; voice limits hold; quit callback/tail behavior meets its existing contract.

**Evidence:** Cue order, bounded voice state, native WAV, wall timing, quit callback and trailing silence. **Execution scope:** Logic; native capture for signal/tail; human listening for cue clarity.

**Reuse:** Existing menu_probe and menu audio. [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S18](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/menu_audio.gd)

**Boundary:** A requested cue can be logically recorded while muted. Mixer timing is not device latency.

#### AUD-04 — Paused sound edit and resume (P1; adapter)

**Workflow:** From a live supported flight open Pause/Settings/Sound, edit and Keep or Revert, dwell and Continue.

**Assertions:** Same session and unchanged accepted state during pause; correct bus/player state; advancing ticks and correct gain after resume.

**Evidence:** Session/ticks/state, UI steps, audio state and optional captured fade/continuity. **Execution scope:** Logic; rendered UI and native capture for corresponding claims.

**Reuse:** Existing pause invariants and sound lifecycle. [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S11](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/soundscape.gd)

#### AUD-05 — Glow two- and four-stroke lifecycle (P2; adapter)

**Workflow:** Choose supported installed engines; drive declared accepted idle, power and cutoff inputs or reuse a labeled audio fixture.

**Assertions:** Engine family/profile, accepted RPM and running state agree; worker lifecycle and source skip/underrun counters remain valid.

**Evidence:** Accepted telemetry, bank identity, worker/capture counters, PCM and stage times. **Execution scope:** Logic for state; native capture for signal; listening for source fit.

**Reuse:** Fleet captures, glow pump checks and installed profiles. [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S12](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/AUDIO-PLAN.md), [S17](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/flight_audio.gd)

#### AUD-06 — Gasoline and propeller coast (P2; adapter)

**Workflow:** Run a supported gasoline installation through accepted power, source cutoff and rotor coast.

**Assertions:** Correct bank and source state; propeller coast follows accepted RPM rather than a fabricated scheduled spin-down.

**Evidence:** Accepted RPM/running telemetry, source identity, isolated aircraft PCM and phase events. **Execution scope:** Logic; native capture; listening for realism.

**Reuse:** Existing powertrain and fleet audio fixtures. [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S12](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/AUDIO-PLAN.md), [S17](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/flight_audio.gd)

#### AUD-07 — Electric motor response (P2; adapter)

**Workflow:** Use an admitted electric installation at accepted stopped, low/high RPM and shutdown states.

**Assertions:** Electric bank and pitch/gain targets track accepted activity; no combustion idle assumption; cleanup is complete.

**Evidence:** RPM/targets, bank identity, native PCM and teardown counters. **Execution scope:** Logic; native capture; listening for source fit.

**Reuse:** Existing electric installations and recording-bank checks. [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S12](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/AUDIO-PLAN.md), [S17](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/flight_audio.gd)

#### AUD-08 — Turbine spool and directivity (P2; adapter)

**Workflow:** Exercise available accepted idle/spool/power states and declared source/listener angles.

**Assertions:** Bank identity and authored level/directivity targets agree with source state; capture idle and powered stages separately.

**Evidence:** Accepted spool/running state, angle/distance, bank provenance and PCM. **Execution scope:** Logic; native capture; listening for character.

**Reuse:** Existing turbine sound design and fleet probes. [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S12](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/AUDIO-PLAN.md)

**Boundary:** A designed turbine sound is not evidence of a measured recording of the modeled real engine.

#### AUD-09 — Helicopter spool, hover and coast (P2; adapter)

**Workflow:** Use X-Cell arm/spool/takeoff/hover; use the separately qualified continuous-helicopter fixture for landing/coast/disarm.

**Assertions:** Accepted rotor activity drives the correct bank; transitions and cleanup are bounded; skids do not emit wheel-roll behavior.

**Evidence:** Accepted rotor/phase/contact state, native PCM, skips and lifecycle receipts. **Execution scope:** Logic; native capture; listening for rotor character.

**Reuse:** Existing hover scenario and continuous helicopter audio fixture. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S12](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/AUDIO-PLAN.md)

**Boundary:** Current GOD TEST hover does not establish landing/coast coverage. Preserve the fixture adapter identity.

#### AUD-10 — Wind, ambience and wildlife (P2; adapter)

**Workflow:** Compare declared calm/windy and day/night environments with a recorded independent audio seed.

**Assertions:** Actual environment and scheduled audio events agree; voice/gain bounds and legacy suppression hold; rare events need not occur in every short run.

**Evidence:** Environment and audio seeds, live weather/sun, event schedule, environment PCM and voice counts. **Execution scope:** Logic; native capture; optional rendered correlation and longer listening.

**Reuse:** Environment, wind and wildlife probes. [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S12](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/AUDIO-PLAN.md), [S17](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/flight_audio.gd)

**Boundary:** The existing GOD TEST seed is not automatically an audio seed. Add explicit seed plumbing and retain its value.

#### AUD-11 — Distance, propagation and camera transitions (P2; adapter)

**Workflow:** Use a matched accepted route with supported cameras, or a separately labeled staged source/listener fixture.

**Assertions:** Distance, delay, filter and Doppler targets stay bounded; camera discontinuities reset history correctly; delay is allowed in comparisons.

**Evidence:** Source/listener state, target histories, spatial PCM and camera events. **Execution scope:** Logic; native capture; rendered correlation; listening for stereo impression.

**Reuse:** Soundscape and existing gameplay camera sequence. [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S11](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/soundscape.gd)

**Boundary:** Do not demand exact per-frame monotonic loudness from moving geometry or infer calibrated acoustics from a screenshot.

#### AUD-12 — Touchdown, rollout and reset sound (P2; adapter)

**Workflow:** Use an independently contact-verified continuous flight; retain a separate staged contact rig for targeted diagnostics.

**Assertions:** Actual material/load/contact events drive touchdown and roll cues; spawn, pause and reset do not invent touchdown; skids follow their own contract.

**Evidence:** Accepted contact ticks/material/load, event receipts, isolated ground PCM and route outcome. **Execution scope:** Logic; native capture; listening for texture/masking.

**Reuse:** Continuous fleet and contact_mix probes. [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S12](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/AUDIO-PLAN.md)

**Boundary:** A scheduled landing stage is not proof of an achieved landing; fixture resets stay explicitly marked.

#### AUD-13 — Servos, retracts and masking (P2; adapter)

**Workflow:** On compatible aircraft exercise small/slow and large/fast motion, reversals, pause/reset and scene detach.

**Assertions:** Accepted movement drives bounded voices/culling; setting combinations behave correctly; no stale playback after detach.

**Evidence:** Accepted-motion and profile receipts, voice diagnostics, PCM and cleanup. **Execution scope:** Logic; native capture; listening for source fit.

**Reuse:** Mechanical probe and gameplay mechanical review. [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S12](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/AUDIO-PLAN.md)

**Boundary:** The staged mechanical rig and production flight adapter establish different coverage and need separate labels.

#### AUD-14 — Headroom, stalls and repeated teardown (P1; instrumentation)

**Workflow:** Run representative engine/ground/weather/menu combinations at declared gains; pair quiet captures with bounded stress and repeated load/Home cycles.

**Assertions:** Finite PCM, meaningful peaks, duration and capture accounting; source underruns distinct from capture drops; buses/workers return to expected ownership.

**Evidence:** Verified tap/effect order, sample/true peak, sample count versus wall time, pushed/recorded/flushed/discarded counters and worker census. **Execution scope:** Native capture for mixer evidence; logic for lifecycle; listening for click review; target rendered pass for combined cost.

**Reuse:** Existing capture checkers, pump stress and waveform analysis. [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S10](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/gameplay_probe.gd), [S11](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/soundscape.gd), [S22](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/check_captures.py), [S23](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/bench_analyze.py)

**Boundary:** Use a validated final-output observation for Master headroom. A detached 600 ms stall fixture does not qualify a loaded flight or device latency.

#### AUD-15 — Drone, car and blimp activity sound (P2; adapter)

**Workflow:** Extend supported hover, drive and cruise cases with family-specific audio state, pause/resume and Home teardown receipts.

**Assertions:** Achieved activity drives the applicable motor/engine voices; state and cleanup follow each family rather than fixed-wing Soundscape assumptions.

**Evidence:** Family/source identity, accepted activity, voice state, PCM and lifecycle events. **Execution scope:** Logic; native capture; listening for fit.

**Reuse:** Existing activity scenarios and family audio owners. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S15](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md)

**Boundary:** Current activity admission excludes generic menu/pause phases. Add a reviewed family adapter before claiming that sequence.

### UI: Interface, accessibility and input

#### UI-01 — Keyboard-only nested navigation (P1; adapter)

**Workflow:** From Home and paused flight traverse Settings, Controls and Help using keys, with a draft and a focused scrolled row.

**Assertions:** Focus and screen stack restore correctly; required actions are reachable; paused session/state remains held until explicit Continue.

**Evidence:** UI snapshots/ref identities, focus route, key/action receipts and accepted ticks/state. **Execution scope:** Logic for navigation; rendered UI for visible focus/reachability.

**Reuse:** Menu-focus scripts and GOD TEST pause invariants. [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S26](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/menu_focus_retention.txt)

#### UI-02 — Text size, compact layout and accessibility preferences (P1; adapter)

**Workflow:** Exercise 100–200% text, opaque panels and reduced motion across categories; start at 1080p, then higher targets and 720p.

**Assertions:** Focused controls, category selector and Keep/Revert/Close remain reachable; preferences preview/revert/commit correctly.

**Evidence:** Effective UI values, focus path, scroll state and fixed-size captures for visual review. **Execution scope:** Rendered UI plus logic; assistive technology needs its own target-device check.

**Reuse:** Existing text-size and accessibility controls. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd), [S26](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/menu_focus_retention.txt)

**Boundary:** Do not label a state check or screenshot as complete screen-reader/accessibility certification.

#### UI-03 — Supported locale layout and target stability (P2; adapter)

**Workflow:** Use English, Spanish and discovered long/non-Latin supported locales; navigate the same settings workflow.

**Assertions:** Correct active locale, visible labels and usable layout; agent targets remain unambiguous after the UI is rebuilt.

**Evidence:** Discovered locale list, UI snapshots, target resolutions, screenshots and missing-translation diagnostics. **Execution scope:** Logic for locale/targets; rendered UI for glyphs/clipping.

**Reuse:** Language picker, catalog and bridge look. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S08](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/debug_bridge.gd)

**Boundary:** Use supported locales returned by the product. Stable semantic targeting may require an adapter; do not hard-code ephemeral refs across rebuilds.

#### UI-04 — Calibration cancellation and disconnect recovery (P1; adapter)

**Workflow:** Use the existing synthetic radio fixture; enter calibration, disconnect/cancel and navigate Controls with Tab/Down.

**Assertions:** Controls and focus recover; invalid sweep cannot advance; no synthetic profile is persisted; cleanup restores discovery.

**Evidence:** Fixture identity, route/focus, profile before/after and cleanup result. **Execution scope:** Logic fixture; separate real radio/device run for physical qualification.

**Reuse:** Existing calibration/disconnect scripts. [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S19](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/calibration_disconnect_focus.txt)

**Boundary:** Synthetic device injection does not test physical USB/HID transport, unplug delivery or analog axis quality.

#### UI-05 — Mapping capture, scrolling and cancellation (P2; adapter)

**Workflow:** Scroll to an input mapping row, capture an admitted assignment, cancel a second capture and revisit the row.

**Assertions:** Correct mapping commits or cancels; focused/scrolled row remains reachable; no stuck capture or unintended flight input.

**Evidence:** Requested/effective mapping, capture state, focus and scroll receipts. **Execution scope:** Logic plus rendered interaction; hardware separate when applicable.

**Reuse:** Existing controller_capture_scroll scenario. [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S25](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/controller_capture_scroll.txt)

### ENV: Environment and effects

#### ENV-01 — Paused lighting and sky change (P1; adapter)

**Workflow:** Open the real time/sky dialog during pause, apply supported presets, return and Continue.

**Assertions:** Same flight/session and unchanged paused accepted state; effective lighting/sky changes; explicit resume advances ticks.

**Evidence:** Before/after configs, state/ticks, UI steps and rendered captures. **Execution scope:** Logic for invariants; rendered scene for appearance.

**Reuse:** Existing GOD TEST settings phase. [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S15](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md)

**Boundary:** The existing phase named settings is specifically this lighting transition, not general Settings-page editing.

#### ENV-02 — Weather presets applied to the next flight (P2; adapter)

**Workflow:** Return Home, edit admitted calm/crosswind/gusty/turbulent or density presets for compatible vehicles, Apply and start a new flight; separately exercise Cancel.

**Assertions:** Home Apply commits the admitted weather for the next flight; Cancel retains the prior selection; the new flight observes the selected weather; invalid family combinations are unsupported.

**Evidence:** Home draft/committed weather and seed, prior/new session IDs, accepted weather observations, family constraints and loading events. **Execution scope:** Logic for configuration; accepted simulation for response; rendered/audio passes for presentation.

**Reuse:** Existing weather catalog and environment phase. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S03](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd), [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md)

**Boundary:** Weather editing is Home-only in the current product. Same-session live weather editing is future capability, unlike paused lighting/sky edits. Rotor/activity families have narrower admission.

#### ENV-03 — Sky, storm and night combinations (P2; adapter)

**Workflow:** Select representative admitted day/night and clear/overcast/storm combinations with deterministic scene configuration.

**Assertions:** Effective sky/time and owned effect states agree; temporal effects remain bounded and reduced-flash controls are respected where applicable.

**Evidence:** Settings and seeds, effect state, timed captures and separate audio evidence. **Execution scope:** Rendered scene; native capture for thunder/audio claims.

**Reuse:** Sky/time catalog, lighting and ambience owners. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md)

**Boundary:** Do not require a stochastic lightning or wildlife event to occur during every short sample; inspect the declared schedule/fixture.

#### ENV-04 — Birds, meadow, trees and RC circuit (P2; adapter)

**Workflow:** Change existing scene options, preview/revert/keep and enter a new flight when a setting requires it.

**Assertions:** Effective scene policy matches the setting boundary; graphics reset does not alter physical RC circuit intent; disabled features follow owner cleanup contracts.

**Evidence:** Preference diff, actual scene counters/state, screenshots and next-flight identity. **Execution scope:** Logic plus rendered scene; cost measured separately.

**Reuse:** Birds scenario and existing scenery controls. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd), [S29](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/birds_setting.txt)

#### ENV-05 — Lens effects and reduced visual disturbance (P2; adapter)

**Workflow:** Exercise exposed lens/rain/grime/clear-center and impact presentation controls in relevant admitted scenes, with reduced motion/flashes.

**Assertions:** Effective presentation policy and preview/revert behavior agree; protected center and reduced effects are visibly reviewed; physics is unaffected.

**Evidence:** Settings, effect state, matched rendered captures and accepted simulation comparison where applicable. **Execution scope:** Rendered scene plus logic; subjective comfort needs human review.

**Reuse:** Existing lens, impact and lighting preferences. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd), [S06](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd)

**Boundary:** Controlled impact delivery is separate from ordinary settings validation and may depend on the future crash scenario.

### CAM: Camera

#### CAM-01 — Supported camera cycling by vehicle (P1; adapter)

**Workflow:** Resolve static vehicle view constraints, read flight-rig available views where exposed, then cycle supported choices during an accepted route and pause/resume.

**Assertions:** Selected and effective view agree; unsupported views are refused explicitly; session/input ownership survives changes.

**Evidence:** Catalog/capability snapshot, view events, state and rendered captures. **Execution scope:** Logic for state; rendered scene for image.

**Reuse:** Bridge catalog/view and GOD TEST camera constraints. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S08](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/debug_bridge.gd), [S13](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/render/camera/camera_settings.gd)

**Boundary:** Bridge catalog returns a global camera list, not a per-family oracle; view uses the flight camera rig. Separate activity/ground camera adapters and per-family discovery need implementation, otherwise those combinations remain unsupported.

#### CAM-02 — Pilot FOV, auto zoom and view aids (P2; adapter)

**Workflow:** Exercise admitted FOV, auto-zoom laws, horizon/overhead aids and magnifier preferences on a repeatable supported route.

**Assertions:** Effective camera policy and persistence agree; new bounded visual oracles check framing without changing simulation state.

**Evidence:** Camera settings/targets, accepted trajectory and fixed-view/time captures. **Execution scope:** Logic plus rendered scene; human review for comfort.

**Reuse:** Existing Camera settings page and owner. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S13](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/render/camera/camera_settings.gd)

**Boundary:** Smoothness and perceived latency need defined temporal evidence; a correct preference alone cannot pass them.

#### CAM-03 — Chase and orbit controls (P2; adapter)

**Workflow:** Change chase distance, orbit sensitivity and invert-Y, preview/revert/keep and drive bounded camera input.

**Assertions:** Direction, distance and sensitivity follow the effective values; input is not left active after menu close or focus change.

**Evidence:** Input/action receipts, camera state, saved values and rendered output. **Execution scope:** Logic plus rendered interaction; device-specific input separately.

**Reuse:** Existing camera preference validation/application. [S04](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd), [S13](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/render/camera/camera_settings.gd)

#### CAM-04 — Camera history across restart and restore (P2; instrumentation)

**Workflow:** Switch camera, restart or perform a labeled checkpoint restore, then observe the first rendered frames and associated audio listener state.

**Assertions:** No stale camera/propagation history crosses the lifecycle boundary; checkpoints retain their documented simulation scope.

**Evidence:** Attempt/session IDs, reset reason, camera/listener history diagnostics and temporal captures. **Execution scope:** Logic plus rendered sequence; native capture for audio transition.

**Reuse:** Existing checkpoint/rewind and presentation reset behavior. [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S11](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/soundscape.gd), [S13](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/render/camera/camera_settings.gd)

**Boundary:** Debug rewind is not an exact shareable input replay; use the flight-log contract for replay claims.

### LIF: Lifecycle and fleet integration

#### LIF-01 — Fly, restart, statistics and Home (P1; adapter)

**Workflow:** Fly, open a modal, try its blocked restart shortcut, close it, restart normally and return Home.

**Assertions:** Modal input ownership holds; accepted restart/session counters are correct; no old session/overlay survives Home.

**Evidence:** Action sequence, session/attempt IDs, statistics, route and teardown. **Execution scope:** Logic; rendered UI for visual state.

**Reuse:** Existing fly_restart_home and flight_statistics scenarios. [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S27](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/flight_statistics.txt)

#### LIF-02 — Loading cancellation and Home ambience (P1; adapter)

**Workflow:** Cancel through the existing bounded loading seam after Home detaches, then return to Home.

**Assertions:** Loading reports cancelled; retained Home is reattached; no flight is published; ambience returns to its expected playback state.

**Evidence:** Loading event/status, scene ownership, route and ambience state. **Execution scope:** Logic for lifecycle; native capture for actual sound.

**Reuse:** Existing home_ambience_cancel scenario and cleanup. [S20](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/home_ambience_cancel.txt)

**Boundary:** A playing flag does not prove physical sound output.

#### LIF-03 — Mixed fleet with compatibility checks (P1; orchestration)

**Workflow:** Run supported fixed-wing, helicopter, drone, car and blimp profiles; include explicit invalid-start/view/backend admission cases.

**Assertions:** Each vehicle uses its valid route, maneuver and backend; expected rejections are distinct from run failures; coverage names the actual fleet subset.

**Evidence:** Resolved catalog, accepted/rejected cases, source/backend identity and achieved phase/route outcomes. **Execution scope:** Per-family admitted execution mode; native/display claims use their own gates.

**Reuse:** Existing GOD TEST family catalog and campaign profiles. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S15](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md)

**Boundary:** Do not run an uncalibrated fixed-wing pilot against every vehicle or label a successful subset full-fleet coverage.

#### LIF-04 — Repeated load/Home resource recovery (P1; orchestration)

**Workflow:** Repeat supported load, brief flight, menu and Home cycles after a declared warmup; inspect nodes, voices, workers and memory.

**Assertions:** Required owned resources are released; sustained growth is reported with its observations and reproducible cycle, not immediately called a proven leak.

**Evidence:** Per-cycle object/bus/worker census, memory samples, warmup definition and cleanup receipts. **Execution scope:** Logic for object lifecycle; native audio/rendered target for their resources.

**Reuse:** Existing memory/soak profiles, objects and audio teardown checks. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S09](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md), [S24](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/debugctl.py)

**Boundary:** Debug soak does not execute sibling cleanup files. Use self-restoring cycles or a new explicit cleanup wrapper.

#### LIF-05 — Intentional crash and recovery (P3; new_capability)

**Workflow:** Add a separately qualified controlled-crash route, inspect aftermath, restart and return Home.

**Assertions:** An actual accepted impact and correct crash transition occur; aftermath controls/audio remain usable; restart recovers cleanly.

**Evidence:** Accepted impact/contact and crash events, session identity, aftermath UI/audio and restart evidence. **Execution scope:** Accepted simulation, rendered aftermath and native capture for corresponding claims.

**Reuse:** Planned GOD-12-R2 scope and existing crash owners. [S15](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md), [S16](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/tools/shared.md)

**Boundary:** This is future GOD TEST route work. Phase labels or a forced presentation fixture do not establish a real crash.

#### LIF-06 — Workshop drafts and document recovery (P2; adapter)

**Workflow:** Exercise existing Workshop edit, invalid numeric commit, discard/close and document reopen flows inside owned fixtures.

**Assertions:** Drafts do not silently become accepted aircraft data; focus and validation recover; saved document identity matches the chosen action.

**Evidence:** Fixture/document hashes, validation and draft state, UI focus and reopen result. **Execution scope:** Logic plus rendered UI; physical model qualification remains a separate gate.

**Reuse:** Existing Workshop scenario scripts. [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S26](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/menu_focus_retention.txt), [S28](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/workshop_document_flow.txt)

**Boundary:** A passing Workshop UI scenario does not validate a newly modified aircraft model.

### WF: Developer and agent workflow contracts

#### WF-01 — Deterministic constrained planning (P1; new_capability)

**Workflow:** Resolve a profile/campaign with bounded axes and pairwise strategy before launching; repeat with the same inputs and seed.

**Assertions:** Stable case IDs/order; unsupported combinations rejected with reasons; feasible-pair coverage and omissions are explicit.

**Evidence:** Resolved plan, constraint version, seed, admitted/excluded pairs and case/time caps. **Execution scope:** Offline planner checks; observed runtime capabilities still required after launch.

**Reuse:** Existing catalog validation and matrix risk rows. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S02](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/godtest.py)

**Boundary:** Current matrix is a small fixed risk matrix, not a general pairwise generator. Pairwise does not cover sequence or higher-order bugs.

#### WF-02 — Profile precedence and configuration diff (P1; new_capability)

**Workflow:** Resolve defaults, named profile, campaign overrides and case overrides; exercise explicit off/zero, invalid keys and conflicts.

**Assertions:** Documented precedence, types and provenance; explicit off survives merging; incompatible identities are never compared silently.

**Evidence:** Resolved values with origin, setting-application boundary and requested/effective/persisted/reloaded diff. **Execution scope:** Offline resolution; runtime readbacks where needed.

**Reuse:** Existing strict manifest validation and preferences. [S01](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py), [S05](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd), [S08](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/debug_bridge.gd)

**Boundary:** Do not invent an unrestricted generic setter. Discover and expose only reviewed typed fields.

#### WF-03 — Required coverage and truthful outcomes (P1; new_capability)

**Workflow:** Run a required/optional suite with an unavailable device, refused route, missing evidence and a deliberate assertion failure.

**Assertions:** Pass, fail, unsupported, skipped, cancelled and inconclusive remain distinct; missing mandatory coverage prevents a complete pass.

**Evidence:** Planned/executed/qualified case sets, per-assertion evidence and machine-readable reasons. **Execution scope:** Portable runner fixtures plus adapter-specific checks.

**Reuse:** Existing runner/reporting and debug crawl semantics. [S15](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md), [S24](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/debugctl.py)

**Boundary:** An unsupported case may be a valid plan outcome, but it is never counted as executed successful coverage.

#### WF-04 — Record a reproducible incident and minimize it (P2; new_capability)

**Workflow:** Retain an interaction trail and bug bundle; replay in an owned profile; optionally reduce steps while preserving one declared failure.

**Assertions:** Replay identifies source/config/inputs and the same failure; minimized sequences retain necessary lifecycle and cleanup prerequisites.

**Evidence:** Original and reduced trails, failure signature, seed, profile/source hashes and reproduction receipts. **Execution scope:** Adapter-specific; exact simulation replay uses flight logs, not arbitrary UI timing.

**Reuse:** Existing run, bugit/bugitgo, monkey trails and flight logs. [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S16](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/tools/shared.md), [S24](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/debugctl.py)

**Boundary:** Automatic minimization is new work. Keep the original evidence and do not confuse an acknowledged action with its intended effect.

#### WF-05 — Seeded UI exploration with coverage accounting (P2; adapter)

**Workflow:** Run existing crawl and seeded monkey in an owned functional session with route/action limits and guaranteed restoration.

**Assertions:** Visited/refused/unavailable screens are explicit; required routes are reached; failures retain an action trail and cleanup result.

**Evidence:** Seed, attempted actions, route coverage, errors, focus and per-step timing. **Execution scope:** Logic; rendered run for layout problems.

**Reuse:** Existing crawl, monkey and script cleanup. [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S24](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/debugctl.py)

**Boundary:** Exploration supplements curated workflows; its completion is not proof that all settings combinations were tested.

#### WF-06 — Failure finalization and evidence retention (P1; instrumentation)

**Workflow:** Inject bounded adapter/process/report-write failures at known boundaries using portable fixtures.

**Assertions:** The primary failure is preserved; teardown is attempted; a durable terminal receipt identifies missing artifacts and secondary cleanup failures.

**Evidence:** Failure stage, original exception, finalization/cleanup attempts and artifact hashes. **Execution scope:** Portable runner tests; no real engine crash is required for the contract.

**Reuse:** Existing execution/report pipeline and prior audit findings. [S02](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/godtest.py), [S15](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md)

**Boundary:** This is a prerequisite from the audit: new scenario breadth should not amplify false-green or missing-result behavior.

#### WF-07 — Cancellation and deliberate resume (P1; orchestration)

**Workflow:** Cancel a bounded multi-case run, retain completed evidence and resume only eligible unfinished work with matching declared inputs.

**Assertions:** Cancellation is terminal and explicit; original attempts remain immutable; ownership and source/engine/config identity are rechecked.

**Evidence:** Plan/run/attempt IDs, cancellation reason, original artifacts and resumed-case decisions. **Execution scope:** Portable runner fixtures; owned process lifecycle for integration.

**Reuse:** Existing resume and session ownership contracts. [S02](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/godtest.py), [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S15](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md)

**Boundary:** Never relabel a fresh rerun as a continuation of an earlier process or silently change the tested build.

#### WF-08 — Matched before/after performance runs (P2; orchestration)

**Workflow:** Run a functional validation pass, then matched low-observer baseline/candidate measurements on the required target.

**Assertions:** Same declared workload/config and qualified provenance; sufficient samples; functional/audio/layout evidence is not mixed into an incompatible timing claim.

**Evidence:** Baseline/candidate identities, warmup and intervals, frame/hardware data, observer modes and comparison eligibility. **Execution scope:** Target hardware and existing exclusive measurement admission.

**Reuse:** Existing GOD TEST compare, frame watch and hardware monitoring. [S07](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md), [S15](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md), [S16](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/tools/shared.md)

**Boundary:** Headless timing, captured screenshots and native monitor presentation are different measurements; preserve those distinctions.

## 5. Ready-made suites and a simple user experience

These are proposed friendly names, not existing CLI commands:

| Suite | Purpose | Suggested starting selection |
|---|---|---|
| `settings-core` | Catch lost settings, false saves and confusing rollback. | SET-01–06, SET-08–09, AUD-01, UI-01. |
| `audio-core` | Establish routing and trustworthy capture before expanding sound realism coverage. | AUD-01–04, AUD-14; add engine-family cases as needed. |
| `display-core` | Verify mode, resolution, graphics ownership and focus behavior. | DSP-01–04, DSP-07, DSP-11–12, UI-02. |
| `flight-experience` | Exercise ordinary menus, environment, cameras and return to Home. | ENV-01–04, CAM-01–03, LIF-01–02. |
| `input-recovery` | Test calibration, mapping, disconnect and focus recovery. | UI-01, UI-04–05, DSP-11. |
| `lifecycle-soak` | Find retained scenes, workers, voices or corrupt attempt state. | LIF-01–04, AUD-04, AUD-14, CAM-04. |
| `release-candidate` | Run required portable coverage and declared target-device suites. | Explicit required roster resolved for each release target; report missing device coverage. |

The first screen or CLI summary needs only goal, profile, target and budget. Show advanced fields by group. Before a run, show the configuration diff, unsupported choices with reasons, actual evidence requirements and resolved case count. During a run, show current case/step, last useful event, time remaining against the bound, and a cancellation action that still retains evidence. Afterward, show expected versus observed, a copyable reproduction recipe, the smallest useful artifact set and any missing qualification.

A graphical scenario builder can follow once the CLI/schema is stable. It should produce the same versioned plan the CLI and AI agents use, rather than maintain a second scenario engine.

## 6. Options that save developer and agent time

### Capability discovery before guessing

Combine static schema/catalog rules with observed runtime discovery. Static planning can reject known-invalid combinations; post-launch discovery verifies actual controls, options, renderer and driver. Return machine-readable names, allowed values, current value, application boundary, required device and an unavailable reason. Use the existing MCP/bridge surface as the transport. [S01, S07, S08]

### Configuration diff at four boundaries

Show requested, effective, persisted and reloaded values side by side. A useful failure is “Master requested 0.35, live 0.35, persisted 0.35, reloaded 1.0,” with the affected process/profile identity. That is more actionable than “settings test failed.” Distinguish UI target resolution from the change's observed effect and from subsequent screen refresh success.

### Bounded matrices with real coverage accounting

Provide curated risks first, then deterministic constrained pairwise generation. Apply family/renderer/display constraints before selecting cases. Report feasible pairs covered, excluded pairs and higher-order/sequence cases still required. Cap total cases and wall time. Keep handwritten three-way risks such as reconstruction + scale + VSync and pause + volume change + resume; pairwise coverage alone is insufficient. Current GOD TEST's `matrix` is a fixed set of risk rows, so general pairwise planning is new functionality. [S01]

### Reproduction and targeted reruns

Retain the action trail, exact plan/config, original result and required fixture. Offer rerun-failed, rerun-one-case and a copyable existing-tool invocation where possible. An automatic sequence reducer can later remove unnecessary steps while preserving the same failure and cleanup prerequisites. Keep the original trace and never call a different failure the same reproduction. Reuse `run`, seeded `monkey`, `bugit`/`bugitgo` and the flight-log contract before adding another recording system. [S07, S16, S24]

### Fast triage, deeper evidence on demand

Use a short JSON summary for agents with per-case status, assertion, expected/observed values and attachment references. Keep large raw logs and PCM as separate retained files. Screenshots, profiling and native captures are opt-in evidence modes or targeted reproductions; quiet performance intervals use a declared observer configuration. A diagnostic rerun is a new attempt, not a retroactive replacement for the original measurement.

### Conservative change-based selection

Map changed owners to recommended packs: Settings/preferences → transactions and UI; audio → routing/lifecycle and affected engine families; camera → camera/presentation; lifecycle → loading/restart/soak. Keep mandatory smoke and evidence-integrity gates. Start with a reviewable owner map; do not let an opaque AI classifier silently exclude required regression coverage.

## 7. Additional product options worth considering

These are ideas for the simulator or its developer interface, not claims that they currently exist or commitments to implement them in this task.

| Idea | Value | Suggested order |
|---|---|---|
| Audio diagnostics panel: actual driver/device, mix format, active voices and output meters. | Makes silent-output and clipping reports much faster to diagnose. | After trustworthy audio receipts. |
| Optional aircraft/environment/effects volume controls. | More control for listening and targeted diagnosis; existing Master/Menu remain the starting point. | Only after defining routing and persistence contracts. |
| Developer solo/mute bus controls. | Isolates a suspect source quickly. | Explicit diagnostic mode that changes workload identity. |
| A read-only effective-settings inspector with origin and pending application boundary. | Explains why an automatic value differs from a selected or saved value. | Early; high debugging value. |
| Named test profiles with a preview diff and restore-to-baseline action. | Removes repetitive setup for developers and agents. | Early in the functional runner. |
| Built-in bug bundle action. | Exports the useful existing logs/config/incident/trace evidence in one reviewable package. | Reuse existing bugit and reporting owners. |
| Optional audio-device selection and recovery tests. | Helps test headphones/output changes and unavailable devices. | Capability-specific future work; requires native verification. |
| Multi-monitor, refresh-rate, HDR, VR or exclusive-fullscreen testing. | Potential future device coverage if those features enter product scope. | Defer until supported controls and measurable contracts exist. |

## 8. Delivery order and acceptance

### Wave 1: make settings workflows dependable

Implement the versioned functional plan, typed UI adapter, structured outcomes and explicit owned-profile relaunch. Deliver Keep/Revert/timeout/reopen/relaunch, Master/Menu state checks, basic display changes, keyboard navigation and focus recovery. Repair the audit's evidence-integrity and finalization gaps before using broad suite totals as a release gate.

Acceptance: unknown fields and invalid combinations fail before launch; exact ordered steps and their observed effects are retained; a failed assertion or cleanup cannot become green; cancelled/incomplete work is visible; no player preferences are mutated; persisted values are verified across a real owned relaunch.

### Wave 2: audio and rendered coverage

Adapt existing native menu/gameplay/wind/mechanical/fleet probes with honest scope labels. Add appropriate final-output observation, duration/accounting checks and source identities. Extend display/camera/scenery cases on actual supported targets. Keep capture and performance passes separate when their observer configurations differ.

Acceptance: native-required runs refuse silent Dummy fallback; no audio pass relies only on a playing flag; no physical display claim relies only on a requested resolution; missing devices yield explicit unsupported/incomplete coverage; successful phase schedules do not replace accepted contact/route evidence.

### Wave 3: reduce repeated work

Add profile libraries, constrained pairwise planning, targeted reruns, incident minimization and change-based pack suggestions. Extend the qualified crash/aftermath route and additional hardware behavior when their owning product contracts are ready.

Acceptance: plans are deterministic, constraints are explainable, required coverage is retained, original failures remain available and the graphical/agent/CLI surfaces share one schema and executor.

## Review scope and limitations

This expansion was derived from the pinned source and existing tools, with independent audio, display/settings and developer-workflow reviews. It is a design and backlog deliverable, not execution evidence for the proposed scenarios. No code implementation, engine import, GPU benchmark, sound playback, native device test or remote job was performed. Catalog structure, IDs, source references and artifact consistency were checked locally.

## Source index

Every source link below is pinned to the reviewed commit. References identify implemented behavior or existing reuse points; proposed workflows and priorities are engineering recommendations.

- **S01:** [GOD TEST scenario catalog and validation](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py) — `tools/godtest/catalog.py`.
- **S02:** [GOD TEST command-line options](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/godtest.py) — `tools/godtest/godtest.py`.
- **S03:** [GOD TEST application driver](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd) — `app/debug/godtest_driver.gd`.
- **S04:** [Settings controls and transaction semantics](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/settings_screen.gd) — `app/ui/settings_screen.gd`.
- **S05:** [Display preferences, defaults and persistence](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_state/display_preferences.gd) — `app/app_state/display_preferences.gd`.
- **S06:** [Application settings application and lifecycle](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/app_root.gd) — `app/app_root.gd`.
- **S07:** [Debug bridge, scripts, MCP and diagnostic guide](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/README.md) — `tools/debug/README.md`.
- **S08:** [Debug bridge command implementations](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/debug_bridge.gd) — `app/debug/debug_bridge.gd`.
- **S09:** [Audio probes and evidence boundaries](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/README.md) — `tools/audio/README.md`.
- **S10:** [Gameplay audio capture tap](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/gameplay_probe.gd) — `tools/audio/gameplay_probe.gd`.
- **S11:** [Soundscape buses and lifecycle](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/soundscape.gd) — `app/audio/soundscape.gd`.
- **S12:** [Audio implementation and source-fit scope](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/AUDIO-PLAN.md) — `docs/AUDIO-PLAN.md`.
- **S13:** [Camera settings and application boundaries](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/render/camera/camera_settings.gd) — `app/render/camera/camera_settings.gd`.
- **S14:** [Existing Settings revert script](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/settings_revert.txt) — `tools/debug/scenarios/settings_revert.txt`.
- **S15:** [GOD TEST guide and planned R2 scope](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md) — `tools/godtest/README.md`.
- **S16:** [Repository verification scope](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/tools/shared.md) — `docs/tools/shared.md`.
- **S17:** [Flight audio configuration and adapter](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/audio/flight_audio.gd) — `app/audio/flight_audio.gd`.
- **S18:** [Menu audio routing and cue state](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/ui/menu_audio.gd) — `app/ui/menu_audio.gd`.
- **S19:** [Synthetic controller disconnect and focus scenario](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/calibration_disconnect_focus.txt) — `tools/debug/scenarios/calibration_disconnect_focus.txt`.
- **S20:** [Loading cancellation and Home ambience scenario](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/home_ambience_cancel.txt) — `tools/debug/scenarios/home_ambience_cancel.txt`.
- **S21:** [Settings integration checks](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/tests/test_ui_settings_integration.gd) — `app/tests/test_ui_settings_integration.gd`.
- **S22:** [Audio capture integrity checks](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/check_captures.py) — `tools/audio/check_captures.py`.
- **S23:** [Audio waveform analysis](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/audio/bench_analyze.py) — `tools/audio/bench_analyze.py`.
- **S24:** [Debug script, soak, crawl and monkey runner](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/debugctl.py) — `tools/debug/debugctl.py`.
- **S25:** [Controller mapping capture and scroll scenario](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/controller_capture_scroll.txt) — `tools/debug/scenarios/controller_capture_scroll.txt`.
- **S26:** [Menu focus retention scenario](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/menu_focus_retention.txt) — `tools/debug/scenarios/menu_focus_retention.txt`.
- **S27:** [Flight statistics scenario](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/flight_statistics.txt) — `tools/debug/scenarios/flight_statistics.txt`.
- **S28:** [Workshop document lifecycle scenario](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/workshop_document_flow.txt) — `tools/debug/scenarios/workshop_document_flow.txt`.
- **S29:** [Bird setting scenario](https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/scenarios/birds_setting.txt) — `tools/debug/scenarios/birds_setting.txt`.
