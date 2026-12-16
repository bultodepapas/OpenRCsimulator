# OpenRC Simulator audit follow-up · 16 December 2026

This register covers the [13 December audit](OPENRC-CONSOLIDATED-RETEST-2026-12-13.md) through local `main` at `38d0151d5`. The original report retains its revision-specific observations and reproduction scripts. Each numbered finding has one row here. The final section covers the two additional findings and the panel-size decision.

The 146 rows include 47 fixes, 25 optimizations, 36 existing resolutions and four reports without a confirmed failure. The remaining rows cover 17 proposals, eight evidence gaps, five policy choices, three partial resolutions and one guarded launch.

## Scope and evidence

All rows received source review. **Fixed** identifies a correction in this series, **Optimized** a change in work performed, and **Existing** a resolution already present on inspection. **Cleared** means the reported failure was not established on the reviewed path. **Partial** and **Guarded** name outstanding limitations. **Policy**, **Proposal** and **Evidence** separate design choices, possible improvements and missing validation. Commit IDs identify implementation and focused checks. Historical measurements in the original report have not been promoted to current results.

The focused runs used Godot 4.8 beta 2 (`cafc17a19`), mainly Linux x86-64 headless with GDScript physics. Selected rendered checks used a GeForce RTX 3060 Ti at 1920×1080 on Linux. Standalone C++ and renderer checks do not qualify native flight. Frame time, physical validation, human acceptance, packaged platforms and full CI remain separate gates. No release recommendation follows from this register.

## Round 1

| ID | Outcome | Evidence or boundary |
| --- | --- | --- |
| R1-01 | Existing | Home carries the flown ID through construction and focuses the Hangar entry on return. |
| R1-02 | Existing | FPV retries use separate record revisions, preserving the saved best without duplicating the attempt. |
| R1-03 | Existing | Help resolves bindings and context from the current vehicle family. |
| R1-04 | Existing | Imported-field admission excludes incompatible activities. Pause and history use the installed field. |
| R1-05 | Existing | Tutorial dismissal keys distinguish family and input device. |
| R1-06 | Existing | Airship replay derives wave time from the validated origin tick. |
| R1-07 | Existing | Helicopter water proximity is refined against hull, skids and rotors. Water contact remains unsupported. |
| R1-08 | Existing | The FPV frame and rotor sweep distinguishes clearance from immersion and unresolved geometry. |
| R1-09 | Cleared | No reproducible material failure identified on the mixed Help route. Retain a rendered vehicle-switch check. |
| R1-10 | Evidence | Captures distinguish input polls, ticks and draws. The 240 Hz clock and catch-up bound remain intentional. Measure input age and pace under sustained load. |
| R1-11 | Existing | Telemetry gates collection on consent and avoids per-call property enumeration. |
| R1-12 | Partial | Ground saves encode detached chunks. Review and restore still validate the tape synchronously. See [long checkpoints](#long-checkpoints). |
| R1-13 | Existing | Extra 300 detail selection uses projected pixels at the actual render scale. |
| R1-14 | Proposal | Mask requests alone cannot establish wasted draws. Cull only after checking the filtered receiver footprint in all cameras and reflections. See R6-15. |
| R1-15 | Existing | Adapter review and undo retain explicit player choices across hardware changes. |
| R1-16 | Policy | CPU pressure blocks quality increases. A lower GPU preset requires evidence of a benefit on the limiting path. |
| R1-17 | Existing | Calibration can extend the active sampling window for slower displays. |
| R1-18 | Fixed | `78585f5f8` corrects stale lake guidance. Linux and Windows require qualified native admission, macOS follows the reference path. Linux without the library exercised fallback. |
| R1-19 | Evidence | R6-14 and R6-18 reduce specific work. Profile imported vegetation and weather changes separately on hardware. |
| R1-20 | Evidence | The Stik inertia discrepancy needs physical mass distribution and flight evidence. Keep the accepted calibration. |
| R1-21 | Existing | Practice has interactive entry and retry. R2-11 covers neutral input on both. |
| R1-22 | Fixed | `9ded6e06c` describes short or long touchdown and lateral direction relative to approach. Both directions and localized layouts checked. |
| R1-23 | Evidence | Scripted approaches do not establish that novice and experienced pilots can interpret the debrief unaided. |
| R1-24 | Existing | Pilot status distinguishes the trace recorder and flight log. |
| R1-25 | Existing | Failed log close reports the path and offers Stay or Continue. Power loss can leave only complete packets recoverable. |
| R1-26 | Policy | Published Workshop revisions still need geometry, trim, contact and field admission before normal flight. Keep this restriction. |
| R1-27 | Proposal | Comparable local attempts need a history view and matching rules and conditions. The stored results alone do not provide that view. |
| R1-28 | Policy | A visual ghost and public rooms are new features. Replay verification supplies neither network authority nor disconnect rules. |
| R1-29 | Evidence | The updater opens the release page. Upgrade, rollback and preference retention need a packaged installation. |
| R1-30 | Policy | Keep official RT defaults off and preserve renderer rollback. Verify actual backend and latency after restart. |
| R1-31 | Evidence | Measure inset, foliage and emissive passes with cold and warm resources. See R6-02. |
| R1-32 | Evidence | The companion planner still needs inline, one-worker and two-worker comparisons covering command parity, traffic copies and waits. |
| R1-33 | Evidence | The desktop release matrix, including sustained flight, real radio recovery and cold starts, remains open. |

### Long checkpoints

`CheckpointReview.inspect` classifies the in-memory candidate as well as files and ordered backups. It reads the live session and constructs a probe. Moving that whole call to a worker would share session and backend state. Moving JSON parsing alone leaves the full tape walk on both paths. A detached validator must bind its result to the exact candidate, verify v3 hashes and v4 chunks, handle cancellation or a changed session, and preserve action-time inspection before restore. This remains a latency limitation. No checkpoint acceptance rule was relaxed.

## Round 2

| ID | Outcome | Evidence or boundary |
| --- | --- | --- |
| R2-01 | Existing | Helicopter profile rejection leaves the lost-controller hold in place and blocks flight actions. |
| R2-02 | Existing | Restart preserves the controller fault. Readiness is checked independently of the menu hold. |
| R2-03 | Cleared | `63b0177b4` adds immediate focus assertions at Controls close for keyboard and second pad. All 99 recovery checks passed. |
| R2-04 | Existing | Reorientation reapplies the known span while explicit metric imports keep their units. |
| R2-05 | Existing | Creator retains partial datum and unsubmitted span edits through save, switch and recovery. |
| R2-06 | Existing | Phoenix setup remains accessible and recalculates at the edited scale. |
| R2-07 | Existing | A history worker validates once and the service drops obsolete results. Hardware latency remains unmeasured here. |
| R2-08 | Existing | Helicopter startup suppresses duplicate lake audio before playback, including held restart. |
| R2-09 | Existing | Fixed-wing ambience ownership is chosen before generating the legacy stream. |
| R2-10 | Existing | The scene-lights selector distinguishes selected and effective levels. Ordinary launches respect explicit settings. |
| R2-11 | Fixed | `5d281b9ff` checks live, unmasked controls before practice and retry. `1d9ef28d0` uses 60 consecutive airborne sink samples and suppresses unreliable advice. Both approaches tested. |

## Round 3

| ID | Outcome | Evidence or boundary |
| --- | --- | --- |
| R3-01 | Fixed | `24f0c32d2` removes the scrolling viewport from focus traversal. Combined with R3-02–04, synthetic D-pad sweeps reached all 208 positions per language in English and Spanish. The later modal matrix passed 4,290 cases. |
| R3-02 | Fixed | `bf9d35d7c` bounds the help area, keeps descriptions scrollable and preserves footer access at 720p and 200% text. |
| R3-03 | Fixed | `5de129e1d` links wrapped Graphics actions both ways and preserves telemetry links. |
| R3-04 | Fixed | `e65ccd24c` moves focus into Details and allows immediate return. The previous toggle could sit 231 pixels above the visible list. |
| R3-05 | Fixed | `9405e69db` applies the selected zoom law after a live Z override. |
| R3-06 | Fixed | `b400f63e3` restores live zoom on Revert or Close. Stik and X-Cell previews checked. |
| R3-07 | Fixed | `379b8ccfd` recalls Custom wind over the current atmosphere and respects installation support. |
| R3-08 | Fixed | `1aa43c10f` restores the Custom choice when Home is rebuilt after flight. |
| R3-09 | Fixed | `4a1192cc1` carries the active quick choice into the Conditions summary. |
| R3-10 | Fixed | `4a1192cc1` carries explicit Legacy daylight through Apply and launch. |
| R3-11 | Fixed | `4a1192cc1`, `04e740694` retain the detailed site across quick presets and show the active light in Workshop. Re-select astronomical time to use the site. |
| R3-12 | Fixed | `f33fce244` checks the deadline inside Keep. Expired requests rolled back even before the next frame and a request 1 ms early succeeded. |
| R3-13 | Fixed | `568d773d9` presents the blocking RT reason ahead of pending checks. |
| R3-14 | Fixed | `0d544ad3d`, `14190d621`, `717fd1fa7` preserve live marker ownership and retry busy cleanup after saving Off. Temporary contention and three-process recovery were exercised. An interrupted file transaction can leave a [manual lock](../docs/plans/optional-ray-tracing.md#46-settings-admission-and-fallback). Close every instance before removing an abandoned lock. |
| R3-15 | Fixed | `0d544ad3d`, `14190d621` refuse setup when the marker cannot be persisted. Interrupted recovery and admission checked. |
| R3-16 | Fixed | `2b9146e51` labels the next flight’s RT eligibility as expected and accounts for the selected flight shell in the UI and eight catalogs. A real GPU handoff needs separate proof. |
| R3-17 | Cleared | Off created no controller. `3602701cc` detaches a rejected controller and separates the stale receipt defect below. Default and forced Forward+ checks passed. |
| R3-18 | Cleared | The existing launch guard held in two clean Home profiles and flight loading. The original intermittent failure remains unattributed. |

## Round 4

| ID | Outcome | Evidence or boundary |
| --- | --- | --- |
| R4-01 | Fixed | `aa6b2f394`, `13cf9488c`, `be373f2bf`, `9e3afcb9d` renew reviewed inputs. Linux staged Home launches with one and three companions and the modified-source refusal were rechecked. Profiles, restore, draft refresh and recording passed 95, 36, 60 and 156 checks. See [Club circuit](#club-circuit). |
| R4-02 | Existing | Recovery palette edits target the selected slot and preserve the base color. |
| R4-03 | Existing | A launch stages trim privately and adopts it only on success. Cancellation preserves the prior unit and pilot trim. |
| R4-04 | Existing | FPV voltage, current, consumption and efficiency visibility are independent. |
| R4-05 | Existing | Battery depletion takes priority over arming refusals. Impact remains distinct. |
| R4-06 | Fixed | The original fresh-pad reset was present. `ada2fedad` also prevents rejected replacement from aborting a live race or losing its recording. Integrity, session and replay exercised. |
| R4-07 | Existing | Home positions the notice against occupied content. Retain the full scale and device matrix for release. |
| R4-08 | Existing | Dismissal returns focus only if the notice held it. |
| R4-09 | Existing | A same-tag replacement refreshes cached and displayed download metadata. |
| R4-10 | Existing | Audio-only changes bypass graphics reconstruction. Mixed changes retain the normal path. |
| R4-11 | Existing | Alternating Tips offsets the two smoke emitters. Twin Ribbons remains steady. |
| R4-12 | Existing | Restore exits on refusal before waiting for a nonexistent flight. The positive lifecycle passed 36 checks. |
| R4-13 | Existing | Manifest refusal returns before reading identity. The admitted and deliberately changed copies passed 39 and 8 checks respectively. |

### Club circuit

The three-companion production check at `38d0151d5` completed 28,800 ticks on Linux at 240 Hz in calm weather with Club pits seed 1. Minimum ground clearance was 34.57 m. The report matched the [Linux reference](../docs/research/ai-companions/AFC-02-R6/2026-12-13-club-pits-renewal.json) byte for byte. An initial run with the Mac world identity stopped at tick zero as required. The [M1 receipt](../docs/research/ai-companions/AFC-02-R6/2026-12-16-club-admission.json) covers the earlier revision only. The report compares the airspace and scenario outcomes. It does not compare every aircraft state.

## Round 5

| ID | Outcome | Evidence or boundary |
| --- | --- | --- |
| R5-01 | Fixed | `a96e53f10` verifies the staged display profile before replacement. A short write retained the previous readable bytes. |
| R5-02 | Fixed | `65252fa4c` suppresses automatic requests when preference access fails. `6d2f28407` and `38d0151d5` exercise both choices through Home relaunch. Startup retries after delays of 2, 4 and 8 ms. The startup log identifies the exact lock and explains recovery. A read-only session requires restart after release. [Abandoned lock recovery](../docs/TOOLS.md#preference-file-recovery) is manual. |
| R5-03 | Fixed | `640e399fd`, `9cf4f9717` compare the loaded path and content inside the writer lock, reject stale snapshots and explain conflicts. Both writer orders tested. |
| R5-04 | Existing | The current stock Club balloon route passed corridor and view checks. Native flight qualification is separate. |
| R5-05 | Fixed | `7016b7067` accounts for elapsed flight before a crash closes the streak. Controlled 60 s and 70 s detector samples covered. |
| R5-06 | Fixed | `53b85c677` keeps a failed repair estimate in memory across flight restart and supports retry. The saved USD 60 and pending USD 78.75 cases stayed distinct. The archive holds the latest report only. |
| R5-07 | Fixed | `a8adecd17` includes interrupted lessons in aircraft history deletion. Legacy recovery, both slots, aliases and subsequent attempts checked. |
| R5-08 | Fixed | `e8165a775` closes the persisted checkpoint on discard before opening deletion. No discarded progress is credited. |
| R5-09 | Guarded | `30a263dc8` makes both paved Phoenix P-51D starts preview-only after all four fuel levels failed qualification. Restore flight there only after validating a viable start. The failed solver attempts do not prove physical impossibility. |
| R5-10 | Fixed | `2cdc94819` displays the maintained strip as grass at Green paradise. Physics unchanged. Headless and Vulkan landscape checks passed. |
| R5-11 | Fixed | `28a20c62d` invalidates a preview after a successful source rescan. Failure and cancellation retain the previous selection. |
| R5-12 | Fixed | `58dd78067` reads signed and unsigned streamed ZIP64 descriptors by member format. Checked 24 variants and sparse large archives. |
| R5-13 | Fixed | `4405a426c` matches canonical accents within the supported Windows-1252 repertoire and rejects ambiguous names in folders and ZIP files. |
| R5-14 | Fixed | `bfd185787`, `0dbca16e7` rebuild the pending jump from validated history. Takeoff, landing, bounce and settlement restore the same award once. |
| R5-15 | Fixed | `dfd6afcbb` refreshes records in both crash-rule directions while retaining gate geometry. |
| R5-16 | Fixed | `97575e913`, `02543f71a` clear old results, filter deferred completion by attempt and refresh an already open pause menu. |
| R5-17 | Fixed | `4ae4e4bdd` separates definite wide misses from uncertain slow crossings. Race identity changed deliberately. Prior incompatible envelopes remain refused. Exact replay covered 16,374 ticks. |
| R5-18 | Fixed | `99138c4cf` starts flying laps at the previous final gate and stops guidance at finish. Both courses and three laps passed 53 checks including Vulkan. |
| R5-19 | Fixed | `c8490d49a` disambiguates near-threshold times using milliseconds or a strict comparison. Award rules remain unchanged. Card, menu and OSD checked. |

The race changes required requalification at `13cf9488c`. Nine companion candidate tapes matched 25,929 retained rows byte for byte. This checks the recorded command paths only. After further solver or behavior edits, admission must be checked against the new source identity.

## Round 6

| ID | Outcome | Evidence or boundary |
| --- | --- | --- |
| R6-01 | Optimized | `eafed0ba7` tracks nested and internal viewports while measuring. Moving a branch or freeing the target or probe releases the right leases. Lease 38, probe and diagnostics 33 passed. |
| R6-02 | Proposal | A stationary inset camera cannot establish a frozen image. A hold needs zoom, lighting, moving effects, size and RT invalidation, plus first-frame checks. |
| R6-03 | Partial | `a0b570729` separates sustained comparable long Home draws from isolated stalls. The Compatibility flight controller reports insufficient coverage for sustained outliers and rolls back trials. Its tests deliberately exclude 200 ms stalls. The suggested new flight trial remains open. |
| R6-04 | Policy | Preserve the cap. Paced recovery needs recent affordability evidence at the next level. At an equal cap, regular intervals alone cannot demonstrate headroom. |
| R6-05 | Proposal | A faster skyline kernel does not remove the first-view scheduling budget. Require first usable skyline and refresh latency with the same sampled geometry. |
| R6-06 | Proposal | Monster Car suspension already shares identical tracks. Include the native bridge, rest poses and node writes before choosing a batch implementation. |
| R6-07 | Proposal | Damage signatures already skip unchanged panels. Compare a full impact including mesh upload, normals and bounds before replacing the deformation path. |
| R6-08 | Optimized | `568ee6c8a` retains full shell validation at activation and spreads subsequent checks over 120 frames. A changed material can take one sweep to detect. |
| R6-09 | Optimized | `2e6f55fec`, `e5894b9a2` skip ribbon geometry after fade while preserving lifecycle. Regenerated aircraft identities. Rebind and Workshop presentation checks passed. |
| R6-10 | Optimized | `4397fed48` rejects off-screen afterimage patches while retaining exposure. Flight 39 and optics 118 passed. |
| R6-11 | Optimized | `d2f313fcd` collapses invalid or fully faded ghost quads. The main veil is independent. Flight checked on Forward+ and Compatibility at 1080p. |
| R6-12 | Optimized | `48a8993dd` hides the wet film only without visible beads or a current glint. Lens 89 and strike 14 passed. |
| R6-13 | Optimized | `c6abbb3e2` suppresses disabled field queries while preserving aircraft checks. Motion, whole-scene, engine and static cases covered. |
| R6-14 | Optimized | `da9589842` skips cloud density beyond deck horizon fades. Checked 18 variants, optics, moon and flight on both renderers. |
| R6-15 | Optimized | `80e7e2f13` stops suppressed windsock mask requests and refreshes at handback. Visibility of other cameras remains a separate question under R1-14. |
| R6-16 | Proposal | The indexed-water experiment reproduces expanded attributes. Changing the bake also requires triangle diagnostics, shore UV2, wave and target GPU comparisons. |
| R6-17 | Partial | `93dbe9f42` fixes the Simple detail mismatch on the bank. Lake world passed 53 checks headless and on Vulkan. Clipping the basin requires seam and custom-mask validation. |
| R6-18 | Optimized | `e346d4d26` gives fallback grass a conservative end range only with real bounds. Checked every root in four batches on Vulkan, plus dummy-renderer fallback and imported grass. |

## Round 7

| ID | Outcome | Evidence or boundary |
| --- | --- | --- |
| R7-01 | Proposal | Creator has a separate viewport. A current Home camera does not prove an extra pass. Measure actual draws and cover entry fade, rejected trials and the first frame back before suppressing the root. |
| R7-02 | Optimized | `f23fd1e6d` uses on-demand draws for a fitted draft outside Original view with power off, no smoke and no pass. The clock continues. Auto night, power changes, camera moves and plume tails covered in 150 smoke-preview checks. |
| R7-03 | Fixed | `084b1f7ed`, `235d4c657` refresh selection on rescan and index verified thumbnails. Changed registry bytes rejected a warm hit. Flight and finite-pack inputs still compile. |
| R7-04 | Proposal | Compact editing still consumes geometry-derived lighting diagnostics and the global repair action. Deferral must preserve accurate reports, editing and first reveal latency. |
| R7-05 | Proposal | Scuff trees are prepared at launch and retained on restart. Staging or baking needs identical contact queries, prompt cancellation and measured first-use cost. |
| R7-06 | Optimized | `02bebc930` collects scuff candidates once per contact pose. Three regressions reproduced, then contact and cache tests passed. |
| R7-07 | Fixed | `e5f8b17d3` advances pre-impact smoke independently of the frozen flight tick. Stik and jet plumes, pause, legacy smoke and appearance rebind checked. |
| R7-08 | Optimized | `6d7c02c36` holds the hidden Stik after wreck handoff. Visible water impacts continue updating. Crash poses, smoke and water checked. |
| R7-09 | Optimized | `cfe982d1d` caches just the helicopter help text. In-place remapping, glyphs, reconnection, language reload and live HUD updates passed 85 HUD and 40 action checks. |
| R7-10 | Proposal | Precomputed ION blur textures need cold-load and memory comparisons including upload, plus parity for each rotor and skin. |
| R7-11 | Optimized | `d7dbc928d` follows blimp light anchors once per lit frame. First light, standalone presentation and reveal checked. |
| R7-12 | Optimized | `a7d808d87` skips hidden helicopter LED updates and restores the current phase on reveal. |
| R7-13 | Optimized | `eb312a9c5` filters excluded airfield lights before projection. Headless and 127 rendered checks passed. |
| R7-14 | Proposal | Additional cloud bakes trade storage and residency for fewer analytic paths. Measure preset use and transition cost before shipping more tiles. |
| R7-15 | Fixed | `c73ec6d65` wakes eligible cloud waiters after ownership changes. Bounded retries run only for waiting materials. Reorder and capacity tests passed. |
| R7-16 | Optimized | `cc0aa663b` rejects dark paths and expired reply windows. The standalone GCC comparison matched 72,000 frames before the separate timing correction. |
| R7-17 | Fixed | `e4792d23d` accounts for early calls from negative jitter. Standalone sanitizer and patch checks recovered the pulse at 32896.25 and preserved 884 female replies. Engine module execution remains unverified. |
| R7-18 | Fixed | `b06754a93`, `0fd768433` bound visible habitat sampling to 3,000 per batch. Headless 32 and rendered 42 passed. Dense batches can select different sites. |

## Round 8

| ID | Outcome | Evidence or boundary |
| --- | --- | --- |
| R8-01 | Proposal | The 10 cm drive grid exceeds the flight mesh cache budget. Shipping a baked track needs field, surface, lake, track and generator identities plus a validated fallback. No cache budget increase or new asset. |
| R8-02 | Optimized | `59af61c63` detaches only owned grime passes at zero dirt and wetness. Both cars, rewetting and foreign overlays checked. Monster Car passed 661 rendered checks. |
| R8-03 | Optimized | `a7129ab79` caches offsets by radius, reuses the inverse pose and retains live loads and normals. Both vehicles matched direct mesh arrays through toggles and radius changes on Vulkan. |
| R8-04 | Optimized | `bad6b56b0` skips inactive trajectories and drop slots while retaining active droplets and diagnostics. Wet, dry and activity transitions checked. |
| R8-05 | Optimized | `27e59363e` defers vehicle shadow geometry and rotor tagging while Off. Re-enable, replacement and projected-cue tests passed. |
| R8-06 | Optimized | `b891d267c` replaces the finite matrix expansion with signed entries. 4,096 byte comparisons and cross-family checks passed. See [render evidence](#render-evidence). |
| R8-07 | Fixed | `7cf6ac9ce` tracks the four blimp shafts and hides zero-alpha discs. Both spin directions and four skins passed. Moving shadows may redraw more often. |
| R8-08 | Fixed | `297da6a56` interpolates velocity in NED, subtracts wind, then takes the norm. Six start conditions, turning and visible lamp bindings covered. |
| R8-09 | Fixed | `fb53b6df5` centers the steering pivot on unlock before wheel and lamp presentation. Both steering signs, reset and seek checked on four installations. |
| R8-10 | Optimized | `9e3afcb9d` reuses exact finite terrain heights only within one solve. On 120 translated poses with alternating slopes, calls fell from 3,120 to 2,199 with byte-identical transforms. No cross-frame reuse. |
| R8-11 | Proposal | Held extensions already reuse exact setter values. Predecoding moving tracks requires drift-free sampled compression, rebinding and saved model identity checks. The stock pose comparison passed. |
| R8-12 | Proposal | Turbo Lumber spring batching requires the whole update, including upload and bounds. Standalone position parity cannot establish a frame-time gain. |
| R8-13 | Optimized | `3bd7fe96c` shares the successful held-pose policy across pilot and companions. A failure retries and live motion resumes. Replacement bindings invalidate the result. Installed mechanisms are assumed stable in place. |
| R8-14 | Proposal | Keep the moving linkage solver until a complete native batch beats the current path including transfer, node writes and diagnostics. |
| R8-15 | Proposal | Sharing immutable Stik geometry requires separate material, fracture, lighting and linkage ownership. Fleet memory and teardown remain measurement gates. |
| R8-16 | Fixed | `83de10b40`, `be373f2bf` validate the selected archive, retain conflict and inventory checks, and restore card and visible paint on failure or cancellation. Loading passed 73 checks. Direct invalid CLI selection still fails. |

### Render evidence

The change to `frames.gd` keeps the dense fallback for non-finite inputs. The complete Stik wreck layout was regenerated using the pinned engine. Its director and frame source hashes changed. The remaining bytes matched. An independent wreck observer and the standalone CTest cases `asset_admission`, `stik_wreck` and `stik_wreck_reference` passed. The separate native landing witness and native terrain path were not qualified.

The Workshop appearance identities changed with the ribbon and smoke renderers. Older saved builds may require appearance review. The checks above establish software behavior under the stated conditions. Draw-call savings, pixel equivalence, native engine integration and sustained performance still require the original hardware gates.

## Additional findings

| Item | Outcome | Evidence or boundary |
| --- | --- | --- |
| A · Practice navigation | Existing | Both fixtures now walk to named targets. Failure and trim practice routes passed with the complete aircraft authoring inputs. |
| B · RT session reuse | Fixed | `3602701cc` clears the prior receipt on every start, including Off. The session tests reuse the object without the former helper reset. |
| Panel size | Policy | `98c8e0d95` keeps 32 MiB per panel consistent across loose files, ZIP32 and ZIP64. The 2048 DDS fixture passed and the oversized 4096 fixture was refused with actual and allowed sizes. |
