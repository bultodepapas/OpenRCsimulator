# Wingtip sparks for night flying

**FW-RGB-19 · Proposed implementation · 12 December 2026**

Fixed-wing Workshop builds first. Field World owns the effect and its light budget. Aircraft authors own the fit. AE owns the edit and the frozen build. SM owns smoke. VQ owns renderer and device qualification. [Roadmap](../../ROADMAP.md) · [Lighting contract](../AIRCRAFT-LIGHTING.md) · [LED plan](night-flight-lighting.md) · [Raster receivers](raster-local-lighting.md) · [Source and branch review](../research/night-flight-lighting/wingtip-sparks/README.md)

**The shot to build first.** Fly the Ugly Stik past the pilot at blue hour. Two quiet navigation lamps establish the bank. The LED chase reaches the tips. Each tip sheds a short fan with a pale center, gold fragments and a few dim amber flecks. The aircraft rolls away while the older particles drift and fall through the space it just crossed. The next half-roll reads clearly against dark sky. Repeat on the Extra. If the pilot loses the wing line during the brightest frame, reduce the area of the halo first.

Start with [the RC controls and photo references](../research/night-flight-lighting/wingtip-sparks/visual.md), [open games and tools](../research/night-flight-lighting/wingtip-sparks/opensource.md) and [renderer evidence](../research/night-flight-lighting/wingtip-sparks/render.md). Use the [C++ probe](../../research/wingtip-sparks/probe.cpp) to check scheduling and motion before wiring up a renderer. All changes below are proposed. The branch contains a design and research fixtures only.

## What the artist should see

| Choice | At the tip | As it separates | Avoid |
| --- | --- | --- | --- |
| **Classic Gold** | A small ivory head and fine gaps in a warm fan | Amber shoulders, a handful of longer orange tails, uneven extinction | One orange cone, a hard-edged disc or identical sprays |
| **Silver** | A tighter, neutral-white glint | Fine cool-white threads disappear sooner, with a few isolated points | Blue neon, uniform snow or rapid full-wing flashes |
| **Color** | Small pale center with a saturated middle | One body hue per ember, then a dimmer version of that hue | White clipping that erases the selected hue |
| **Follow cue** | Choose from the active strip cue at birth | Earlier colors stay in the wake as the next cue begins | Recoloring old sparks or changing the navigation lamps |
| **Trail** | The existing continuous ribbon | Its own world history and release | Connecting unrelated sparks with triangles |

**Spray** means repeated small groups over a bounded interval. **Burst** means one short accent. Either can use a fixed finish. Follow cue requires a targeted sequence. Left and right can match, differ or run alone. Keep Trail as the third motion choice at each tip. No new gameplay input, simulated mass, fuel use, force, heat, collision, damage or global exposure changes.

### Four looks to audition

Use the existing 3,840-tick Festival loop as a working copy. These settings are starting values for art review. All times use the accepted 240 Hz clock. Keep a copy of the unchanged Festival control.

| Look | Cue design | How to tell whether it worked |
| --- | --- | --- |
| Gold fan | Keep the original first two 960-tick cues. At tick 1,920 emit from both tips for 120 ticks, with 96-tick maximum life and intensity 0.50. Keep the final quiet phase. | The pulse of gold peels off the wing. Last birth at 2,028, all gone by 2,124. Gold is readable with glow off. |
| Silver salute | One paired Burst at 1,920, life 60, intensity 0.38. Let only the programmed LEDs carry the rest of the pass. | Read a shorter, finer signature in grayscale at equal exposure. Compare clipping area with Gold. |
| Call and response | Split the third 960-tick cue into 240/240/480. Target port Gold at 1,920, starboard Silver at 2,160, then neither. Preserve the strip targets and review the pattern restart at each split. | The pilot identifies the active side. The unselected tip stays quiet and both navigation colors remain readable. |
| Aurora | In a custom copy, keep both tips as Spray. Split the same cue 240/240/480, use a cyan/violet palette then rose/amber, target both for the first two cues, neither for the last. Choose 144-tick runs and life 120. | A small number of earlier fragments can outlive the palette transition. Check against dark trees and the Club lake. |

For a later experiment, give a minority of older flecks a faint mirrored curl in the frozen tip frame. Compare it with the same seed and straight drift. Drop the curl if it draws a rigid helix, moves with the current roll or needs a live wake query. Use full-scale airshow images for art direction only. RC wake strength needs independent evidence.

## Delivery order

Use these steps as small reviewable changes. Keep new behavior behind explicit opt-in until 19G. Each change that touches a pinned source must carry its own regenerated identities and checks. [Workshop and data](wingtip-sparks/workshop.md) · [C++ and lighting](wingtip-sparks/renderer.md) · [Test cards and release gates](wingtip-sparks/qualification.md)

| Step and owner | Work in order | Evidence needed to advance |
| --- | --- | --- |
| **19A · Baseline** — FW, QA | A1 freeze Festival, Classic, disabled and mixed Spark/Trail builds. A2 capture the first and second 8 s accents, including reset. A3 reproduce the seed, timing, pose, first grant and missing-kit cases in the [audit](../research/night-flight-lighting/wingtip-sparks/README.md). | Matched old frames, event records and a test that distinguishes current behavior from the target. Label unconfirmed hypotheses. |
| **19B · Contract** — AE, AS, FW | B1 freeze v1/v2 reference bytes. B2 add an opt-in lighting v3 custom reader, normalized writer and a test-only paired fixture. B3 close proof, transfer, recovery, import and export paths. B4 resolve physical mount and host availability. | A saved control reopens unchanged, the proposed example round-trips, unsupported fields fail closed and missing anchors are explained. No authoring switch yet. |
| **19C · Birth and motion** — FW, native | C1 add the event cursor and independent sample keys. C2 reconstruct tip pose, velocity and wind at birth. C3 compare a bounded C++ evaluator against the scalar reference and synthetic cases. C4 verify pause, grant loss and resets. | Same admitted inputs produce the same scheduled IDs. No particles attached after release. Zero idle stepping, no change to physical rows. |
| **19D · First playable picture** — VQ, FW, art | D1 compare compact dots and filtered segments for Gold. D2 qualify bounds, per-view projection, exposure and dynamic LOD. D3 add Silver and color ramps with a controlled motion comparison. D4 compare submission paths. | **Milestone 1**. Gold in an advancing Stik pass, a rolling Extra and an isolated Workshop fixture on Compatibility. No new lights needed. Match the pilot inset and preserve the old ribbon. |
| **19E · Authoring** — AE, UX | E1 implement paired and per-side controls. E2 make an isolated cue and moving preview independent of smoke. E3 wire sequence edits, shared history, recovery and descriptions. E4 close the Save → reopen → Test fly → Return loop in English and Spanish. | **Milestone 2**. An author makes all four looks without editing JSON. Repeat after restart, including an aborted edit and a retained paused flight. |
| **19F · Receivers** — FW, VQ, SM | F1 measure what existing bulbs and tape already contribute. F2 qualify optional local illumination for paint, gear and ground. F3 test the existing planar lake and optional traced shadows independently. F4 evaluate smoke interaction and curl last. | Qualify each optional effect behind an independent engineering switch. Drop a failed enhancement without blocking the emission-only version. Do not describe surface illumination as available where it failed. |
| **19G · Release** — QA, release, pilots | G1 run devices and exported builds. G2 measure full workloads and cue windows. G3 obtain pilot readability review, document supported combinations and test rollback. | **Milestone 3**. Ship only passing configurations, with fallbacks recorded. The separate [FW-N pilot gate](night-flight-lighting.md#package-and-pilot-acceptance-fw-rgb-1416-fw-n) remains with its owner. |

**Parallel work.** After B2, the editor can use validated fixture data while the renderer develops C and D. Start receiver control captures with A. Merge the preview only after D2. Treat optional lights, mirrors, smoke and artistic curl as independent comparisons against the same emission-only cut.

**First cut if time is tight.** Ship paired or single Gold and Silver on qualified fixed-wing builds with a cue preview, saved profiles, reduced-flash behavior and measured fallback. Preserve the schema reader for all accepted builds. Leave optional polish out of that release and track unqualified color or receiver features explicitly. Do not ship a setting the selected path silently ignores.
