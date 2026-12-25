# Godot 4.8 upgrade plan

Official Godot **4.8-beta2** (`4.8.beta2.official.cafc17a19`) is the development pin. The export/CI maintainer (DT/PT) owns `GDU-`. Track owners accept their changes. GDU-10 remains open for owner comparisons and target hardware. [Project priorities](../../ROADMAP.md#execution-order-and-release-gates) · [Engine decision](../decisions/platform.md#native-desktop-godot-with-an-explicit-engine-pin)

## Goal and rules

- Change one dependency at a time. The migration retained [godot-cpp 10.0.0-stable and extension API 4.7](../../research/rc-monster-truck/native/toolchain-lock.json), compiler, SCons, Python and Node pins. Standard builds use the official [editor](../../app/get-godot.sh) and [templates](../../app/get-templates.sh). The [Windows NVIDIA package](../../tools/graphics/native/README.md) and [patched Apple MetalFX builds](../../tools/graphics/metalfx/README.md) each require their own matched editor, template and receipts.
- Preserve golden flights, traces and fleet fingerprints byte for byte. Stop on an unexplained difference. Visual/audio rebaselines need an explained pair and track-owner acceptance.
- Separate pin, settings, reimport, identity and documentation commits. Roll back the matching engine, generated identities and resources together, preserving unrelated changes in shared commits. The companion branch contains only core and admission changes. [Source and ancestry](../research/engine-upgrade/GDU-03/companions/final-core/README.md)

## Qualification criteria retained after the authorized switch (GDU-03)

Verify official archive SHA-512s and explain every GDU-02 failure. Compatibility shader globals and macOS universal templates need upstream fixes or accepted, tested, removable workarounds. Beta2 includes all three post-beta1 fixes. GDU-05a and GDU-08b still require target tests. [Compatibility globals #124742](https://github.com/godotengine/godot/compare/5d1cd20f9...cafc17a19) · [macOS templates #124744](https://github.com/godotengine/godot/compare/ff6882317...cafc17a19) · [X11-to-Wayland fallback #124731](https://github.com/godotengine/godot/compare/a7cb6c2e5...cafc17a19)

## Phases

### Phase 0: Audit (done)

**GDU-00** audited 1,523 changelog PRs, breaking changes, regressions and `app/` exposure on 2026-10-21. [Audit and primary sources](../research/engine-upgrade/GDU-00/README.md) · [Exposure scanner](../../research/engine-upgrade/gdu00_exposure.py)

### Phase 1: Upstream watch and early reports

**GDU-01** repeats the regression query and scanner at each beta/RC in a dated addendum. **GDU-01a** reports reproduced regressions upstream with a minimal project and issue link. [Beta1 addendum and issue links](../research/engine-upgrade/GDU-02/README.md#gdu-01-update-upstream-state)

### Phase 2: Disposable trial on the current candidate

Use an isolated checkout, candidate editor/cache and profile. Retain only trial evidence. [Trial, triage and reproduction](../research/engine-upgrade/GDU-02/README.md)

- **GDU-02a** recorded 307 changed `.import` files (767 added lines) on Windows beta1. No `.tscn` or `.tres` changed.
- **GDU-02b** classifies [suite](../../app/test.sh) failures as regressions, required adaptations or intended changes. Beta1 covered 709 Windows unit scripts and all integration steps through documented continuations. Four late UI edits have separate evidence from the packages. [Suite and failures](../research/engine-upgrade/GDU-03/suite/README.md) · [Late UI](../research/engine-upgrade/GDU-03/suite/late-ui/README.md)
- **GDU-02c** needs same-host [captures](../../app/capture.sh) against 4.7.2 for field, landscape, sky, moon, lake, smoke and Workshop. Local beta2 recovery retained partial captures and mismatched UI inputs. [Capture limits](../research/engine-upgrade/GDU-12/visual/README.md)
- **GDU-02d** verified Linux startup/package checks. The matched 4.7.2 size comparison remains open. [Frozen exports](../research/engine-upgrade/GDU-03/exports/README.md)

### Phase 3: Owner-authorized development switch

- **GDU-03a** pinned the editor/templates, hashes, install directory and project feature level `4.8`. Windows CI now selects the editor through the getter. Editor/template cache keys follow their getters. [Adoption](../research/engine-upgrade/GDU-03/README.md) · [CI configuration](../../.github/workflows/ci.yml)
- **GDU-03b** preserves legacy focus, permits unfocused joypad input and disables the fullscreen shortcut (D1). Physical-device focus remains open. [Project settings](../../app/project.godot) · [Windows UI checks](../research/engine-upgrade/GDU-03/ui/README.md)
- **GDU-03c** requires a mechanical import-only commit. Beta1 audited the import and 422 final sidecars. The separate commit remains unverified. [Import audit](../research/engine-upgrade/GDU-03/imports/README.md) · [Export source receipt](../research/engine-upgrade/GDU-03/exports/source-receipt.json)
- **GDU-03d** qualified Windows and WSL Linux ground-evaluator artifacts through the locked builders. Load/float64, 733 evaluator checks and 2,676 exact lake scalars passed per host. The 10,000-state gate remains open. [Beta1 receipts](../research/engine-upgrade/GDU-03/native/README.md) · [Beta2 receipts and separate aircraft evaluator](../research/engine-upgrade/GDU-12/native/README.md)

### Phase 4: Simulation and replay equivalence (physics/SF/FL owners)

- **GDU-04a** requires exact goldens, SF fleet fingerprints and kernel trajectories. Windows fixtures produced byte-identical fixed-wing trajectories in 18 cases on 4.7.2/beta1 and 20 on beta1/beta2. H6/H7 passed. [Final core](../research/engine-upgrade/GDU-03/numerical/final-core/README.md) · [Integration](../research/engine-upgrade/GDU-03/integration/final/README.md) · [Beta2 comparison](../research/engine-upgrade/GDU-12/numerical-comparison.json)
- **GDU-04b** matched five PCG32 and five OU streams, including raw words against the [independent recurrence](../../app/tests/check_wind_trace.py). Turbulence and fixed-FPS checks passed. One Linux P-51 run retained an unexplained lifecycle warning. [Wind and FPS checks](../research/engine-upgrade/GDU-03/integration/final/README.md)
- **GDU-04c** requires complete exact `.orfl` replay with the recorded engine, timestep, backend and solver identity (raw source bytes or verified package). Exact replay refuses an engine/source mismatch. A changed solver requires explicit candidate replay. GDU-04a/b compare frozen states across engines. [Replay contract](../FLIGHT-LOGGING.md#export-inspect-and-replay) · [Rejection controls](../research/engine-upgrade/GDU-03/tooling/README.md)
- **GDU-04d** needs paired 4.7.2/candidate tick p50/p95 on the H4/H5 host against 500 µs.

### Phase 5: Rendering (VQ/FW/LU/SC/SM owners)

- **GDU-05a**: the October GDU-00 scan found 29 shaders with non-sampler globals. Use the candidate's GDU-01 inventory to check correctness and frame cost, starting with ground and trees. RTX 3090 checks passed. Full coverage and affected 16-slot GPUs remain open. [GPU controls](../research/engine-upgrade/GDU-03/rendering/gpu-correctness/README.md)
- **GDU-05b** needs accepted day/dusk/night/fog pairs before retuning `sky_state.gd`. Fourteen beta1 1080p captures and bounded beta1/beta2 RTX 3090 pairs are available. [Production captures](../research/engine-upgrade/GDU-03/rendering/native/README.md) · [Paired pixels](../research/engine-upgrade/GDU-12/paired-render-comparison.json)
- **GDU-05c** confirmed the FW-MOON-01 cubemap radiance invariant on 4.7.2 and beta1. The 28 RTX 3090 invocations at native 1080p detect the rebuild path. [Amplified probe](../research/engine-upgrade/GDU-03/rendering/moon/README.md)
- **GDU-05d** needs the US-V09b dP/du tangent test and normal-map captures on glTF/GLB models. **GDU-05e** needs lake-probe ambient, MultiMesh scenery, per-instance flower colour, smoke and dust captures.

### Phase 6: Audio (AUD owner)

- **GDU-06a** needs the mixed engine/soundscape/crash/menu bench against 4.7.2. Beta1 Windows WASAPI checks covered menu cues, worker stress and paired wind. [Audio bench](../../tools/audio/bench.sh) · [Audio evidence](../research/engine-upgrade/GDU-03/audio/README.md)
- **GDU-06b** needs isolated tests for WAV padding (`Soundscape.seamless_loop`), squared high-shelf gain, limiter/hard-limiter release and 3D start-at-listener level before retiring any workaround. [Source audit](../research/engine-upgrade/GDU-03/audio/README.md#version-scoped-workarounds)

### Phase 7: Input, UI and shell (UI/controller owners)

- **GDU-07a** needs real EdgeTX, JETI, Xbox and DualSense GUID, VID:PID, name and saved-calibration matches on Windows and Linux with SDL 3.4.16.
- **GDU-07b** needs D1 display-mode and Alt/Enter binding tests, plus Windows Shift raw input.
- **GDU-07c** covers dialog titles and `es.po`, focus navigation, embedded popups and focus-out (UI-31/TOD-08b). Eight beta1 editor scenarios, both menu crawls, responsive focus and compiled Windows UI/livery checks passed. Full packaged interaction and physical inputs remain open. [UI](../research/engine-upgrade/GDU-03/ui/README.md) · [Focus](../research/engine-upgrade/GDU-03/integration/overlay-focus/README.md) · [Package checks](../research/engine-upgrade/GDU-03/exports/README.md)

### Phase 8: Export and delivery (DT/PT owners)

- **GDU-08a** verifies release templates, resources, native receipts, package identities, checksums and Mach-O minimums. Run release builds without `-d`. Windows/Linux embed the PCK. The universal Mac ZIP carries an ad-hoc signed app with a separate PCK. Beta1 used a local template correction, retained nonfatal UID fallbacks and declared arm64 13.0/x86_64 11.0. Beta2 uses the unmodified official template. [Exporter](../../app/export.sh) · [Minimum OS readback](../research/engine-upgrade/GDU-03/exports/macos-minimum-os.json) · [Beta2 development archives](../research/engine-upgrade/GDU-12/exports/README.md)
- **GDU-08b** recorded a beta1 Windows release at 1080p and Windows/WSL headless trim. M1 later ran a local [beta1 reference ZIP with 2,654-tick exact replay](../research/desktop-delivery-investigations/DT-MAC-02/README.md#native-candidate-zip-and-exact-replay-2026-11-02) and the distinct [R10 native development app](../research/desktop-delivery-investigations/DT-MAC-11a/README.md#2026-11-16-owner-directed-native-default). The [November 28 native source tour](../research/god-test/2026-11-28-m1-native-tour.md) used a 2880×1800 drawable on a 2560×1600 panel. The generic Mac ZIP uses reference physics. DT-01a records the Mac test host. Qualify downloaded packages, controllers, displays and sustained performance on the claimed targets, including Intel Mac and Linux Xorg, XWayland and native Wayland without X11. [Desktop acceptance](../DESKTOP-DELIVERY-PLAN.md) · [Apple qualification](apple-silicon-performance.md)

### Phase 9: Identities and documentation

- **GDU-09a** updated AE-24 presentation/source pins, versioned tests and AFC qualification. Generators preserved Turbo Lumber Evolution and insulator geometry. Deliver the historical companion pins with their core/admission ancestry. The normalized admission hash differs from the raw `.orfl` source identity. [Companion evidence](../research/engine-upgrade/GDU-03/companions/final-core/README.md) · [Beta2 regeneration and requalification](../research/engine-upgrade/GDU-12/README.md)
- **GDU-09b** updated stack, tooling, delivery guidance and the engine decision. Keep historical results bound to their engine/source unless reverified. [Stack](../STACK.md) · [Setup](../TOOLS.md#developer-setup) · [Engine decision](../decisions/platform.md#native-desktop-godot-with-an-explicit-engine-pin)

### Phase 10: Acceptance

**GDU-10** requires CI, captures and package checks on the merged candidate. The [beta1 preview](../releases/v0.1.9-beta.1.md) and [v0.1.10 notes](../releases/v0.1.10.md) identify their engine changes. [v0.1.10 tag CI](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/41906314098) passed and published three-platform packages. [Main CI at 259165077](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46246716129) passed application, capture, export and selected native jobs. Owner sign-off on paired visual, audio and packaging differences and target-hardware acceptance remain open.

### Phase 11: Owner-authorized 4.8 improvements

On 2026-10-25 the owner authorized bounded feature work before GDU-10. Each track retains paired evidence. Performance claims require comparative measurements. [Opportunities and upstream sources](../research/engine-upgrade/GDU-11/opportunities.md) · [Implementation evidence](../research/engine-upgrade/GDU-11/implementation.md)

| Step and owner | Decision and remaining gate |
| --- | --- |
| GDU-11a · L6/VQ | Coverage-preserving mipmaps for the maple leaf atlas only. Source pixels, cutoff and geometry stayed fixed in the 1080p/1440p comparison. [Maple evidence](../research/engine-upgrade/GDU-11/README.md) |
| [GDU-11b](../research/engine-upgrade/GDU-11/implementation.md#gdu-11b--terrain-crash-marks) · CR | Eight terrain-only Compatibility decals. The ninth mark falls back to a plane. Sixteen marks on a slope, reset and Windows fleet crash checks passed. |
| [GDU-11c](https://github.com/godotengine/godot/pull/117107) · SM | Defer `Trail3D`. Ribbons lack the smoke model's advection, buoyancy, residual and presentation-clock behavior. |
| [GDU-11d](https://github.com/godotengine/godot/pull/113429) · DT/VQ | Defer texture streaming. Compatibility lacks support. A Forward+/Mobile trial needs a qualified profile and measured memory pressure. |
| [GDU-11e](../research/engine-upgrade/GDU-11/implementation.md#gdu-11e--workshop-search) · UI | Workshop build search keeps stable IDs, ranks exact matches before fuzzy matches, and covers favorites, selection and libraries above 100 results. |
| [GDU-11f](../research/engine-upgrade/GDU-11/implementation.md#gdu-11f--bounded-title-fitting) · UI | Workshop titles fit bounded font sizes with an ellipsis fallback. Checks cover English/Spanish at 1080p and 200% text. |
| [GDU-11g](../research/engine-upgrade/GDU-11/implementation.md#gdu-11g--high-contact-shadow-experiment) · VQ-07e | Rejected. Beta1 drew bands on walls, and beta2 draws [stripes on grass](../research/dynamic-lighting/phase-d-2026-12-25.md#contact-shadows-of-the-engine). The switch is removed; `capture.gd --contact-shadows=on` stays for the next engine version. |
| [GDU-11h](../research/engine-upgrade/GDU-11/implementation.md#gdu-11h--forward-multi-bounce-occlusion) · VQ-07b/e | Forward+ consumes multi-bounce AO at startup with High SSAO. Six paired 1080p views preserved Standard and showed restrained High brightening. |
| [GDU-11i](../research/engine-upgrade/GDU-11/implementation.md#gdu-11i--bounded-integrated-lifecycle-regression) · PT/DT/AS/LU/input | Nine lifecycle scenarios and stable fly/Home counters passed on frozen inputs. Comparative timings, high-poll mouse/radio, tangent/model construction, High cold/warm shader loading and probe blending remain open. |
| GDU-11j · DT-MAC/VQ | Gate ASTC 6×6 on an ASTC-capable target and measured memory need. Compare paint, normals and foliage. The option leaves S3TC/BC7 output unchanged. |

## Owner decisions

- **D1** disabled the engine fullscreen shortcut (Alt+Enter, Ctrl+Cmd+F on macOS) so Settings can keep display mode and preferences in sync.
- **D2** accepted prerelease risk after the 2026-10-25 parallel trial. Official beta1 became the development engine without waiting for 4.8.0/4.8.1. **D3** puts any visual or audio rebaseline in a follow-up with its paired evidence.

### GDU-12: beta 2 follow-up

The owner adopted the October 29 official beta2 on 2026-11-01. Editor/templates, tool defaults, companion admission and native build identities advanced together. Nine fresh beta2 companion tapes replayed exactly. The brake gate reproduces 16 historical goldens on beta1, then compares reconstructed historical and candidate sources on beta2. The local suite and capture attempts retain their frozen inputs and limits. [Migration](../research/engine-upgrade/GDU-12/README.md) · [Companion qualification](../research/ai-companions/AFC-02-R5/README.md) · [Brake verification](../research/engine-upgrade/GDU-12/verification/final-brake-post-fix/README.md) · [Local suite record](../research/engine-upgrade/GDU-12/verification/app-suite/README.md)
