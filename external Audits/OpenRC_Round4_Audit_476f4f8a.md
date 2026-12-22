# OpenRC Simulator | Workshop, flight instruments and Home

**12 December 2026** · [bultodepapas/OpenRCsimulator at 476f4f8ad3ba98135dc230ff5ac4afc9f470f912](https://github.com/bultodepapas/OpenRCsimulator/tree/476f4f8ad3ba98135dc230ff5ac4afc9f470f912) · [Baseline 964432aa](https://github.com/bultodepapas/OpenRCsimulator/tree/964432aa7093b2d23c1465de69060efd37f82121)

Source links point to the version tested. Run logs, probes and experimental patches are in OpenRC_Round4_Evidence_476f4f8a.zip.

## 01. Release decision

**Restore companion flights before the next release. On the newer revision, the simulator refuses a flight that worked on the earlier build. The change affects pilots with AI companions enabled.**

### What to fix first

| Order | What the pilot experiences | What the evidence shows |
| --- | --- | --- |
| 1 · Launch | Fly returns to Home with a source mismatch. The same aircraft launched with a companion on the earlier revision. | The new ray-tracing code changed main.gd. The companion profile still expects the previous file. See page 13. |
| 2 · Preserve edits | Applying a restored Step 4 color changes Step 1. Cancelling a practice launch loses +0.02 aileron trim. | The trial kept the intended palette, the original aircraft and the pilot’s trim. |
| 3 · FPV | Seven of 16 battery layouts hide selected readings. Restart shows old statistics. A depleted battery can read CRASH. | The corrected instrument tests matched the selected data and accepted flight state. |
| 4 · Home | The update card intercepts Hangar clicks, loses focus or shows an obsolete package size. | All 12 trial clicks reached the target. Home followed changes to the same release. |
| 5 · Feedback | Every menu-volume step reapplies graphics. Alternating Tips stays steady. | The audio path skipped the measured graphics calls. A proposed cadence switched the smoke colors. |

### How to use the report

Three reviewers followed Workshop edits, flight instruments and practice sessions. The first run used 964432aa. When GitHub main advanced to 476f4f8a, we reran the 13 player probes and isolated the companion regression on that revision.

> Review the final changes together. Both main.gd and app_root.gd are checked during companion admission. A test profile with matching hashes cannot qualify a production release.

12 December 2026 · Local experiments with executable code, saved state and runtime traces. No repository documentation supplied evidence. The accompanying archive separates each build.

**Source code**

- [app/main.gd:3924-3936](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/main.gd#L3924-L3936)
- [app/data/ai/companions/behavior-manifest.json:15-18](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/data/ai/companions/behavior-manifest.json#L15-L18)
- [app/ai/companions/profile_loader.gd:694-708](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/ai/companions/profile_loader.gd#L694-L708)
- [app/ui/workshop_customization.gd:450-473](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/ui/workshop_customization.gd#L450-L473)

## 02. A recovered color lands on the wrong step

**Autosave correctly recorded the tail emitter, Step 4 and the pending color. Recovery selected Step 1. Applying the edit then carried the wrong palette into a saved aircraft variant and the Test fly setup.**

### Reproduce on the Ugly Stik

In Workshop, open Smoke, choose Rainbow Burst and select Step 4. Type #894DA1FF without pressing Apply. Autosave the draft, recreate the editor and restore it. Check the selected step before applying the color. Save a named variant, reload it and inspect the frozen Test fly configuration.

| Palette entry | Original after Apply | Intended and trial |
| --- | --- | --- |
| Step 1 · red | #894DA1FF · overwritten | #E54646FF · preserved |
| Step 4 · green | #40B982FF · unchanged | #894DA1FF · updated |

### Where the reference changes

The restore function validates the step against the correct emitter’s palette. It then selects index 3 on a picker that still has a single entry from the previous emitter. Godot reports an index error. Rebuilding the picker afterward leaves it on the first entry while restoring the text for the fourth.

An untouched Step 4 also failed. Recovery treated its color as a pending edit and disabled Test fly. A genuinely invalid step was correctly rejected in both versions.

> Review change · Build the new emitter’s choices, restore the validated index and only then derive the displayed color. Keep unapplied text separate from the accepted palette.

Probe @palette · 9 of 14 checks passed on main and 14 of 14 in the trial. The accepted palette stayed intact until Apply. Recovery alone did not overwrite the saved file. Include the clean and pending paths in CI.

**Source code**

- [app/ui/workshop_customization.gd:334-361](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/workshop_customization.gd#L334-L361)
- [app/ui/workshop_customization.gd:450-473](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/workshop_customization.gd#L450-L473)
- [app/ui/workshop.gd:3697-3709](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/workshop.gd#L3697-L3709)
- [app/ui/workshop.gd:3734-3746](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/workshop.gd#L3734-L3746)

## 03. Cancel changes the next flight

**At the instant the pilot can still press Cancel, the simulator has already replaced the previous practice airframe and its trim. The candidate is held at simulation tick zero.**

### One aircraft, three launch attempts

Use the Ugly Stik with First flight only. Apply aileron trim during the first flight and end it. Change only the practice intensity, then cancel during Preparing effects. Restore the original intensity and fly again.

| Checkpoint | Original session | Trial session |
| --- | --- | --- |
| 60% flight ends | Original airframe, +0.02 trim | Original airframe, +0.02 trim |
| 80% launch cancelled | 80% record and zero trim | 60% record and +0.02 trim |
| Next 60% flight | Different airframe, zero trim | Same airframe, +0.02 trim |

### What changed before takeoff

AppRoot passes the session’s shared dictionary to the staged aircraft. The flight resets before the next cancellation point. A successful reset writes the generated airframe and pilot trim into that dictionary. Cancelling frees the candidate but leaves the write in the session.

The test used Enter for the Trim practice dialog, Apply, Fly and Cancel. It compared the saved unit, intensity and pilot offset both before and after cancellation. The defect affects the current session. The probe made no claim about permanent storage.

> Review change · Give the candidate a private copy until the launch succeeds. Then share the accepted registry so later pilot adjustments still reach Home.

Probe @trim · 12 of 16 checks passed on main and 16 of 16 in the trial. Existing flight loading, out-of-trim and practice route tests also passed with the change. Add failure injection at every other post-reset exit.

**Source code**

- [app/ui/trim_practice_menu.gd:95-101](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/trim_practice_menu.gd#L95-L101)
- [app/app_root.gd:270-272](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L270-L272)
- [app/app_root.gd:1935-1944](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L1935-L1944)
- [app/main.gd:1287-1302](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/main.gd#L1287-L1302)
- [app/sim/flight_session.gd:175-180](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/sim/flight_session.gd#L175-L180)
- [app/sim/flight_session.gd:4884-4892](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/sim/flight_session.gd#L4884-L4892)
- [app/app_root.gd:1978-2013](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L1978-L2013)
- [app/app_root.gd:2170-2184](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L2170-L2184)

## 04. One checkbox hides three other readings

**In a live ION R5 climb, the pilot disabled Battery voltage and left three other readings selected. At 8.54 m above ground the quad was drawing 20.81 A. The whole battery row was empty.**

### All 16 combinations of four switches

Each row groups the combinations by voltage and the number of other selections. The other switches are Current and mAh, Power and Efficiency. The test compared each requested element with the text that the HUD actually produced.

| Voltage | Other readings | Main | Trial |
| --- | --- | --- | --- |
| Off | None · 1 case | Correct | Correct |
| Off | One · 3 cases | Missing | Correct |
| Off | Two · 3 cases | Missing | Correct |
| Off | Three · 1 case | Missing | Correct |
| On | Any · 8 cases | Correct | Correct |

### What the flight confirmed

The settings panel retained the choices correctly. The HUD built every electrical reading inside the voltage check. The trial made each line depend on its own selection. The resumed flight then showed 20.8 A, 6 mAh and 511 W. At the low ground speed, Efficiency displayed the expected placeholder.

A separate controlled input at 10 m/s produced 333 mAh/km. The low pack warning still appeared with voltage hidden. An aircraft without a battery produced no phantom readings.

> Acceptance · Keep all four switches independent. The gauge follows voltage. A genuinely empty selection hides the row. Warnings remain available in every layout.

Evidence · @masks covers all combinations, @custom checks the panel and low pack controls, and @live exercises Pause and Resume at ticks 408 and 420. The in-flight probe uses scripted keyboard polling plus a viewport Escape event.

**Source code**

- [app/vehicles/multirotor/osd_settings_panel.gd:51-66](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/vehicles/multirotor/osd_settings_panel.gd#L51-L66)
- [app/vehicles/multirotor/osd_model.gd:139-157](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/vehicles/multirotor/osd_model.gd#L139-L157)
- [app/vehicles/multirotor/multirotor_hud.gd:1129-1165](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/vehicles/multirotor/multirotor_hud.gd#L1129-L1165)
- [app/vehicles/multirotor/multirotor_hud.gd:1420-1429](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/vehicles/multirotor/multirotor_hud.gd#L1420-L1429)

## 05. A fresh pad shows the previous flight

**Press R while the quad is flying. After restart, the on-screen timer reads 00:00.0. A 466 × 660 statistics panel still reports a maximum altitude of 7.6 m and a maximum speed of 66 km/h.**

### Two different state errors

| Trigger | What the pilot sees on main | What the simulation recorded |
| --- | --- | --- |
| R at tick 408, armed | Old statistics cover the centre of the new view. | The new quad is disarmed at tick 12. The previous flight qualified for a report. |
| Pack empties with arm held | CRASH appears above a battery depletion hint. | At tick 468, height is 7.72 m. Depletion is true and crash is false. |
| Arm request released | The warning changes to BATT EMPTY. | The terminal cause is unchanged. |

### Restart carries an old transition

Restart clears the statistics flag but leaves the previous armed state. The first disarmed update can interpret that as a landing and rebuild the report. Statistics suppress the central warning slot until dismissal, rearming or the 60-second simulation timeout. A normal disarm before restarting avoided the panel.

### An arm block has two causes

The controller uses a shared terminal block after either impact or battery depletion. The warning resolver interpreted the block as a crash when the arm request stayed on. The trial checks the actual cause first, preserving priority for a genuine crash.

> Regression rule · Reset the previous arm state, home point and flight accumulators together. The arm switch must never change the displayed cause of a completed event.

Evidence · @fpv passed 12 of 16 checks originally and all 16 in the trial. @keyboard sent an R event through the viewport. @battery started at 0.5% charge with statistics disabled to isolate the warning. Keyboard polling was simulated.

**Source code**

- [app/vehicles/multirotor/multirotor_scene.gd:980-996](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/vehicles/multirotor/multirotor_scene.gd#L980-L996)
- [app/vehicles/multirotor/multirotor_scene.gd:1473-1477](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/vehicles/multirotor/multirotor_scene.gd#L1473-L1477)
- [app/vehicles/multirotor/multirotor_hud.gd:1207-1244](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/vehicles/multirotor/multirotor_hud.gd#L1207-L1244)
- [app/vehicles/multirotor/multirotor_hud.gd:1259-1264](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/vehicles/multirotor/multirotor_hud.gd#L1259-L1264)
- [app/vehicles/multirotor/osd_model.gd:243-259](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/vehicles/multirotor/osd_model.gd#L243-L259)
- [app/physics/multirotor/controlled_plant.gd:771-782](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/physics/multirotor/controlled_plant.gd#L771-L782)

## 06. A late update can take the click

**The order in which two panels appear changes which one receives the mouse click. At 720p, an update arriving after the Hangar opens can block a filter that worked a moment earlier.**

### Twelve clicks at the same control centres

The test used English and Spanish. At 100% text it clicked the drone filter in English and the airplane filter in Spanish. At 200% it clicked the Aircraft navigation button on the starting page. Each row covers two languages and two text sizes.

| Card arrival | Original successful clicks | Trial successful clicks |
| --- | --- | --- |
| No notice | 4 of 4 | 4 of 4 |
| Before navigating | 2 of 4 | 4 of 4 |
| After target was present | 0 of 4 | 4 of 4 |

The English filter at (683, 170) worked before the card arrived. Afterward the hovered control was the notice’s text container and the filter did not change. No download, skip or postponement was triggered. These were injected mouse press and release events through the viewport.

### A separate keyboard defect

When the checker withdrew the release while Download was focused, the original Home screen lost keyboard focus. Choosing Later or Skip already returned focus to Fly. The trial returns focus to the launch action only when the withdrawn card owned it. The Settings button kept focus in the unrelated control case.

> Review change · Allocate space after the visible menu or Hangar. Stack the notice when a single row cannot fit. Keep the notice out of Home’s general button-wrapping loop.

Evidence · @click and patches/notice.patch. Six mouse checks and one withdrawal check failed originally. All passed with the layout and focus changes. Page 7 shows why geometry and actual input must be tested separately.

**Source code**

- [app/ui/home.gd:884-923](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/home.gd#L884-L923)
- [app/ui/home.gd:1020-1049](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/home.gd#L1020-L1049)
- [app/ui/home.gd:1440-1448](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/home.gd#L1440-L1448)
- [app/ui/home.gd:2437-2464](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/home.gd#L2437-L2464)
- [app/ui/update_notice.gd:32-70](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/update_notice.gd#L32-L70)
- [app/app_root.gd:3852-3856](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L3852-L3856)

## 07. Where the update card overlaps controls

**At 1280 × 720, 28 of 54 page states contained at least one overlap. At 1920 × 1080, all 54 were clear. The trial removed every measured overlap in the full set of 108.**

### Affected pages at 720p

Each cell counts affected pages out of three. Contact means any intersection with a visible button or input field. Centre means the card contains at least one control’s centre. The card was present before switching pages.

| Language | 100% contact | 100% centre | 200% contact | 200% centre |
| --- | --- | --- | --- | --- |
| English | 1 | 1 | 1 | 1 |
| Spanish | 1 | 1 | 3 | 1 |
| Simplified Chinese | 0 | 0 | 0 | 0 |
| Brazilian Portuguese | 1 | 1 | 3 | 1 |
| German | 1 | 1 | 1 | 1 |
| French | 1 | 1 | 3 | 1 |
| Italian | 1 | 1 | 3 | 2 |
| Russian | 1 | 1 | 3 | 1 |
| Japanese | 1 | 1 | 3 | 1 |

### What the overlap test catches

The original Spanish notice started at x = 118 with 200% text and extended across the Flight, Aircraft, Practice and Workshop controls. Overall, 17 states put at least one centre inside the card. Draw order can still leave a partially overlapped control clickable.

> Keep the test broad. An early stacked layout passed the targeted clicks yet touched the Japanese paint control. Tightening the spacing cleared it in the repeat sweep.

Evidence · @card and data/home_layout.csv. Each case used the same synthetic release tag and file size. The geometry checks exclude the card’s own children. Long tags, intermediate scales, rendered text and monitor changes still need desktop verification.

**Source code**

- [app/ui/home.gd:1365-1384](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/home.gd#L1365-L1384)
- [app/ui/home.gd:1473-1505](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/home.gd#L1473-L1505)
- [app/ui/home.gd:1548-1554](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/home.gd#L1548-L1554)
- [app/ui/update_notice.gd:38-67](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/update_notice.gd#L38-L67)
- [app/ui/ui_scale.gd:9-31](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/ui_scale.gd#L9-L31)
- [app/tests/test_ui_update_notice.gd:55-79](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/tests/test_ui_update_notice.gd#L55-L79)

## 08. Home can keep an obsolete download size

**Settings correctly reported that a release had no Linux package. Home continued to advertise the original 1.50 GB download, even after a successful check.**

### Republish a package without changing its tag

A local test server returned a synthetic v0.2.0 release to a v0.1.0 build. Each revised response carried a different ETag. Enter activated Check now in Settings. The probe compared the on-disk cache, the status line and the Home notice.

| Linux package | Settings | Original Home | Trial Home |
| --- | --- | --- | --- |
| Initial upload | 1.50 GB | 1.50 GB | 1.50 GB |
| Replace archive | 250.0 MB | 1.50 GB | 250.0 MB |
| Remove archive | No package | 1.50 GB | Size hidden |
| Restore archive | 400.0 MB | 1.50 GB | 400.0 MB |

### Why the two views disagree

The checker updates the cache on a new response. Settings refreshes on completion. Home waits for a new release announcement, and that signal is suppressed whenever the tag matches the previous one. Closing Settings revealed the stale 1.50 GB value on the visible card.

### Keep the user’s decision

The follow-up patch separates an announcement from a metadata refresh. Home receives the changed information through its existing handler. Pressing Later still suppressed a further size change to 500 MB. A new v0.2.1 release appeared normally.

> Acceptance · Keep one announcement per tag. Refresh a visible card when its displayed facts change. Never show a stale size after package removal.

Evidence · @same_tag and followup/metadata.patch. Six of nine checks passed originally and all nine passed in the trial. Responses were local fixtures. No real releases were created, downloaded or changed.

**Source code**

- [app/app_state/update_check.gd:166-211](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_state/update_check.gd#L166-L211)
- [app/app_state/update_check.gd:363-393](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_state/update_check.gd#L363-L393)
- [app/app_state/update_checker.gd:177-208](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_state/update_checker.gd#L177-L208)
- [app/app_state/update_checker.gd:212-223](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_state/update_checker.gd#L212-L223)
- [app/app_root.gd:3761-3773](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L3761-L3773)
- [app/app_root.gd:3831-3856](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L3831-L3856)
- [app/ui/update_notice.gd:73-91](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/update_notice.gd#L73-L91)
- [app/ui/settings_screen.gd:2024-2051](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/settings_screen.gd#L2024-L2051)

## 09. Alternating Tips produces steady colors

**The Workshop stores a half-second offset for one wingtip but gives the smoke scheduler no timed palette. Both emitters produce the same colors at every sampled point.**

### What reaches the particle material

The probe stepped the Workshop preview at 24 updates per second for two seconds. It sampled the first birth event on each emitting side four times at half-second intervals. Each pair is ordered left then right.

| Sample | Original | Trial | Twin Ribbons control |
| --- | --- | --- | --- |
| 1 | Gold / blue | Gold / blue | Blue / red |
| 2 | Gold / blue | Blue / gold | Blue / red |
| 3 | Gold / blue | Gold / blue | Blue / red |
| 4 | Gold / blue | Blue / gold | Blue / red |

### Why the offset has no effect

Alternating Tips starts from a smoke entry with an empty palette, a zero step duration and continuous emission. The timing code requires two or more colors and a positive interval. For an untimed entry it ignores the offset and returns the base color. The frozen flight trial contained the same empty palette.

### A small change with a visible design choice

The trial supplies a shared two-color palette and derives a 0.5-second step from the existing offset. That choice makes the trails switch sides twice per second. It preserves the existing gold and blue and leaves Twin Ribbons steady.

> Design decision · Check the cadence against the full trail lifetime on a moving aircraft. If two fixed colors are intentional, rename the preset so pilots know what it produces.

Evidence · @alternating and patches/alternating.patch. Three of four checks passed originally and four passed in the trial. The alternating cadence is proposed. The measured values are shader inputs, with no claim about final pixels or trail readability.

**Source code**

- [app/ui/workshop_customization.gd:716-739](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/workshop_customization.gd#L716-L739)
- [app/ui/workshop_customization.gd:750-775](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/workshop_customization.gd#L750-L775)
- [app/render/smoke/profile_smoke_schedule.gd:265-289](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/render/smoke/profile_smoke_schedule.gd#L265-L289)
- [app/render/smoke/profile_smoke_schedule.gd:332-345](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/render/smoke/profile_smoke_schedule.gd#L332-L345)

## 10. Volume changes reapply graphics

**Each menu-volume step reached the viewport reconstruction path and refreshed the landscape flag group. A narrow audio path removed all 1,800 measured calls to each during the timed trial.**

### Cost of one slider update on this host

The timer covered assigning the slider value and its synchronous callbacks. Each process ran six 120-event batches. Discarding the warm-up left five batches per process, three processes per version and 1,800 timed updates per version.

| Measurement | Original | Trial | Difference |
| --- | --- | --- | --- |
| Median of batch medians | 582 µs | 28 µs | −95.2% |
| Median of batch p95 values | 871 µs | 54 µs | −93.8% |
| Reconstruction calls | 1,800 | 0 | −1,800 |
| Flag group callbacks | 1,800 | 0 | −1,800 |

### What the trial skips

Both volume controls emit the full presentation dictionary. AppRoot applies shadows, scene detail, lighting and viewport reconstruction, then broadcasts a flag refresh. Some consumers already reject unchanged values. They still receive the call. The trial compares against the last applied configuration and bypasses graphics only when the change is confined to audio.

A keyboard mute, an unsaved preview, a saved value of 0.55, a 30 FPS preview, another volume edit and Revert all produced the expected final states. Identical profile reapplication and mixed changes retain the full path.

> Interpretation · The reliable result is the removal of unnecessary calls. The elapsed times are a Linux headless microbenchmark. They do not measure frame rate, GPU work or input-to-display latency.

Evidence · @volume and logs/performance. The 15 batch medians ranged from 549 to 1,024 µs on main and 20 to 34 µs in the trial. Other work ran on the host. The test uses a counting subscriber for the flag group.

**Source code**

- [app/ui/settings_screen.gd:786-798](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/settings_screen.gd#L786-L798)
- [app/ui/settings_screen.gd:1514-1521](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/settings_screen.gd#L1514-L1521)
- [app/app_root.gd:2314-2324](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L2314-L2324)
- [app/app_root.gd:2442-2496](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L2442-L2496)
- [app/app_root.gd:2554-2580](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L2554-L2580)
- [app/render/reconstruction.gd:266-292](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/render/reconstruction.gd#L266-L292)
- [app/render/flag.gd:133-145](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/render/flag.gd#L133-L145)
- [app/tests/test_ui_settings_integration.gd:84-127](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/tests/test_ui_settings_integration.gd#L84-L127)

## 11. How to review the eight game changes

**Start with the independent launch regression on page 13. Once a companion flight succeeds, review these changes in order. Repeat the companion tests whenever AppRoot changes.**

| Review order | Implementation boundary | Required evidence before release |
| --- | --- | --- |
| 1 · Workshop | Restore the emitter and step before interpreting pending text. Preserve invalid-input rejection. | Close and reopen both clean and pending drafts. Save and relaunch a named build. Verify every color. |
| 2 · Practice | Give launch preparation a private trim record. Publish it only at the successful handoff. | Cancel before and after reset. Inject a failed load. Check First flight only and Every flight separately. |
| 3 · FPV | Separate telemetry visibility, flight transitions and the terminal cause. Keep the warning priority explicit. | Run 16 combinations, restart armed and disarmed, then test depletion and a real simulated impact. |
| 4 · Home | Size the card against the active controls. Restore lost focus. Refresh metadata independently of release announcements. | Check both arrival orders, current and changed tags, Later and Skip. Exercise mouse, Tab and controller. |
| 5 · Audio | Review the audio-only shortcut. Preserve the full update for mixed changes, retry and restoration. | Compare preview and Keep with disk. Profile the same inputs with a running renderer and live flight. |
| 6 · Smoke timing | Confirm the intended cadence before accepting the shared palette. | Check both wings against the sky, trees and runway. Compare a new build with a saved older variant. |

### Technology decision

Use the existing Godot input driver, SceneTree tests and deterministic flight stepping for these regressions. Add the probes to the relevant jobs and retain their logs on failure. The measured bottleneck is avoidable work in a callback. Removing that work is the first optimization.

> Hold a release candidate if a restored edit changes another value, Cancel replaces an accepted practice record, or the on-screen warning contradicts the accepted flight state.

The proposed order reflects player impact and the cost of recovery. It is independent of how frequently these failures occur in the live player base.

**Source code**

- [app/tests/ui_driver.gd:12-51](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/tests/ui_driver.gd#L12-L51)
- [app/ui/trim_practice_menu.gd:95-102](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ui/trim_practice_menu.gd#L95-L102)
- [app/app_state/update_checker.gd:197-223](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_state/update_checker.gd#L197-L223)
- [app/vehicles/multirotor/osd_model.gd:243-261](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/vehicles/multirotor/osd_model.gd#L243-L261)

## 12. A menu edit can block companion flights

**The original game admitted a companion. The trial changed AppRoot, which the companion system verifies in full. Its refusal exposed a separate failure in the restore test.**

### Why a sound edit matters to the flight team

Trim, audio and update metadata all change app_root.gd. The manifest identifies the exact contents of that file. The aircraft profile in turn identifies the manifest. The loader rejects either mismatch. The solver check in rebind.py can return success independently of these checks.

| Isolated build | Home draft test | Companion restore test |
| --- | --- | --- |
| Original revision | 60 checks passed | 36 checks passed |
| Eight game changes only | Flight refused, including three repeat runs | Null manager at line 55. The process reached the 280-second timeout. |
| Same code with matching test identities | 60 checks passed | 36 checks passed |

### The test has its own defect

The restore script records that admission failed, then continues and asks a missing manager for its instance ID. An extra three seconds of waiting in the Home test made no difference. Reading the startup error identified the exact mismatched source.

The proposed test guard ends the refused case with one explicit failure and the rejection reason. With an admitted companion the guarded test still passed all 36 checks.

> Before release · Review all AppRoot changes together. Verify the source and manifest identities for the final diff, run normal admission and rejection tests, and qualify the resulting behavior. The local identity fixture is solely for reproducing this experiment.

Evidence · logs/repeats, test_fix/guard.diff and fixture/local_identity.patch. The final local run also passed 39 behavior manifest checks and 95 profile checks. Matching the two hashes establishes identity. It cannot establish flight equivalence.

**Source code**

- [app/tests/test_companions_restore.gd:36-56](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/tests/test_companions_restore.gd#L36-L56)
- [app/tests/test_companions_draft_refresh.gd:39-56](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/tests/test_companions_draft_refresh.gd#L39-L56)
- [app/ai/companions/profile_loader.gd:317-330](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ai/companions/profile_loader.gd#L317-L330)
- [app/ai/companions/profile_loader.gd:694-708](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/ai/companions/profile_loader.gd#L694-L708)
- [app/data/ai/companions/behavior-manifest.json:13-17](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/data/ai/companions/behavior-manifest.json#L13-L17)
- [app/data/ai/companions/aircraft/jensen-das-ugly-stik-60.json:64-68](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/data/ai/companions/aircraft/jensen-das-ugly-stik-60.json#L64-L68)
- [tools/companions/rebind.py:641-658](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/tools/companions/rebind.py#L641-L658)
- [app/tests/test_companions_behavior_manifest.gd:43-53](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/tests/test_companions_behavior_manifest.gd#L43-L53)

## 13. Why a companion flight now fails

**On 476f4f8a, pressing Fly with one companion enabled returned to Home. The launch error named main.gd. This happened on the untouched revision, before any experimental game patch.**

### Isolate the changed input

Start with an isolated profile in English, the default Club field, one companion and seed 101. Focus Fly and press Enter. Repeat on both revisions. Then change only the two identity records on the newer build and repeat with identical game logic.

| Build | Home result | Evidence |
| --- | --- | --- |
| 964432aa · original | Flight started with one companion. | The manifest matched the flight script. |
| 476f4f8a · original | No flight. The error names main.gd. | The pinned digest starts 0a292b13. The current script starts 2b457154. |
| 476f4f8a · local identity control | Flight started with one companion. | Home draft, restore, profile and manifest tests passed. |

### A rendering change reaches the flight menu

The newer Main delegates ray tracing to a shared flight session. The companion loader checks the whole file before admitting an aircraft. That check rejects the build even on the official headless engine. The isolated control kept the new rendering code in place.

### A second test masks the reason

The manifest test records the mismatch, then reads a missing identity at line 58 and reaches the 100-second timeout. The guarded version exits with the two failed checks and prints the refused source. The successful path still runs all 39 checks.

> Release decision · Keep the validation active. Review the changed flight behavior, regenerate the matching evidence for the final revision, then require successful Home launch, restart and restore. Check the refusal path separately.

Evidence · @route, @manifest_guard and logs/latest, logs/latestcontrol and logs/routing. The local control isolates the admission failure. It provides no assurance about real-time ray tracing or companion flight equivalence.

**Source code**

- [app/main.gd:432-448](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/main.gd#L432-L448)
- [app/main.gd:3924-3936](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/main.gd#L3924-L3936)
- [app/data/ai/companions/behavior-manifest.json:15-18](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/data/ai/companions/behavior-manifest.json#L15-L18)
- [app/ai/companions/profile_loader.gd:694-708](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/ai/companions/profile_loader.gd#L694-L708)
- [app/main.gd:1469-1482](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/main.gd#L1469-L1482)
- [app/app_root.gd:1978-2008](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/app_root.gd#L1978-L2008)
- [app/ui/home.gd:2223-2234](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/ui/home.gd#L2223-L2234)
- [app/tests/test_companions_behavior_manifest.gd:43-60](https://github.com/bultodepapas/OpenRCsimulator/blob/476f4f8ad3ba98135dc230ff5ac4afc9f470f912/app/tests/test_companions_behavior_manifest.gd#L43-L60)

## 14. What the evidence supports

**Pages 2 through 12 show the original investigation on 964432aa. The comparison on page 13 uses 476f4f8a. Run the verifier to check both revisions against their own recorded output.**

| Evidence | What was exercised | Limits |
| --- | --- | --- |
| Source inventory | 7,073 application files matched the first revision. The new revision changed 48 app paths. The second inventory matched 7,077 files. | This verifies the test tree. It does not imply exhaustive behavioral coverage. |
| Existing tests | 46 existing scripts passed on 964432aa. All 52 existing scripts and 13 probes passed on its final local trial. | The selection covers related features. Tests outside this selection can still fail. |
| New probes | 13 scripts cover actions, layout measurements, disk state, telemetry, callback counts and local update responses. | Some probes observe state and exit successfully on both versions. The offline verifier checks their contents. |
| Local changes | On 476f4f8a, the eight game changes plus matching test identities passed all 13 probes and five existing scripts. | The test fixture is specific to these exact edits. No changes were merged into GitHub. |

### How to check the findings

Extract the evidence archive and run python3 verify.py. The verifier validates checksums and recalculates the results from recorded output. The README gives the pinned checkout, patch order, runtime requirements and replay commands. The queue in data/release_queue.csv identifies the next test for each finding.

### Remaining hardware work

Use the RTX 3090 desktop to profile audio edits and inspect smoke on a moving aircraft. Repeat enlarged text and Hangar navigation on the M1 and Intel integrated graphics machines. Repeat the FPV restart and practice cancellation with a physical transmitter and the native backend where available.

Environment · Godot 4.8.beta2.official.cafc17a19 on Linux x86-64, headless with Dummy audio. Fixed-wing flights used reference physics. The quad probes stepped the multirotor scene with visuals and sound reduced. All release responses, player profiles and controller inputs were isolated fixtures.

**Source code**

- [app/tests/test_ui_update_notice.gd:131-162](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/tests/test_ui_update_notice.gd#L131-L162)
- [app/tests/fake_releases.gd:18-44](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/tests/fake_releases.gd#L18-L44)
- [app/tests/test_ui_settings_integration.gd:54-90](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/tests/test_ui_settings_integration.gd#L54-L90)
- [app/app_root.gd:1978-2011](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/app/app_root.gd#L1978-L2011)

