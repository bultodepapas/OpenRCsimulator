# OpenRC Simulator · Consolidated audit and retest

**Round 5 · 13 December 2026** · Tested [main at 07cbecdc](https://github.com/bultodepapas/OpenRCsimulator/commit/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6) · [Changes since the previous audit](https://github.com/bultodepapas/OpenRCsimulator/compare/cf96238a9d9afb250fcde4867e59e952ec1f3464...07cbecdc7e269ed7c1dcccd781448ae8af24b5a6)

**Hold the release.** The companion launch failure still reproduces. The highest-priority new finding is that Settings can confirm a save after writing less than half the file. On the next launch the volume returned to 100% and two accessibility choices disappeared without a warning.

This pass adds **19 verified findings**, including one regression isolated to the latest balloon route check. A separate importer limit needs a product decision. The [75 earlier entries](#disposition-of-the-earlier-findings) retain their original verdicts and evidence. A new finding means it was first documented in this pass. Only R5-04 has a demonstrated change from working to failing between these two revisions.

[Save integrity](#save-integrity) · [Club balloon](#club-balloon) · [History and repair estimates](#history-and-repair-estimates) · [Fields and imports](#fields-and-imports) · [Race rules and feedback](#race-rules-and-feedback) · [Executable probes](#round-5-reproduction) · [Earlier report](#rounds-1-to-4)

## Current release order

Use this order for the next build. It incorporates the earlier work that still blocks release. The priority labels below are engineering recommendations. No fixes have been committed with this report.

| Order | Owner and priority | What to change | Evidence to require before closing |
| --- | --- | --- | --- |
| 1 | Flight and AI · blocker | Resolve [R4-01](#why-companion-flights-fail-again) on the final Main script, including the mountain shower and balloon changes. | Pass the four positive suites, the negative mutation test and a real Home launch. Retain the existing refusal behavior for unknown code. |
| 2 | Persistence and Settings · P1 | Protect settings from incomplete writes and stale snapshots. Respect the update preference during profile contention. Fix expired Keep and the D-pad route in the same validation cycle. | R5-01–03 and R3-01–04, R3-12. Reopen actual files after a fault. No false success, unexpected update request or rollback of an unrelated edit. |
| 3 | Progress and economy · P1 | Preserve interrupted attempts correctly during deletion and finish pending archive writes before resetting. Repair the ordering of crash and flight records. | R5-05–08. Read the saved history in a second process. Check a second aircraft and both deletion scopes. The displayed best must never fall on impact. |
| 4 | Field and scenery · P1 for blocked starts and stale content | Qualify the two paved Mustang starts, invalidate stale panorama previews and restore a usable balloon route. | R5-09, R5-11 and R5-04. Exercise all 45 aircraft and calibration pairings, reopen the installed image revision and pass the real Club inventory check. |
| 5 | Conditions, rendering and training · P2 | Continue the previous camera, wind, daylight, ray-tracing and lesson work. Add the Green paradise surface check. | R3-05–10, R3-13–17, R1-21–23, R2-11 and R5-10. Verify UI, disk and actual flight state together. |
| 6 | Racing and content compatibility · P2 | Restore scoring state with the vehicle and derive every race label from the current attempt. Finish ZIP and filename compatibility. | R5-12–19. Use uninterrupted runs as controls. Compare saved awards, record keys, next-gate indications and installation digests. |

**Three patterns explain much of the rework.** Settings and accident reports acknowledge changes before confirming the final write. Aircraft history and jump scoring store related information in different places and restore only part of it. Import and race screens keep a derived result after the selected content changes. First fix the individual cases. Then reuse a verified file writer, a consistent history snapshot and explicit invalidation when the source revision or scoring key changes.

### What changed in the six new commits

The range changed 90 files, 47 under `app/`. I reran the paths below at `07cbecdc`. The earlier discussion of file hashes and menu counts applies to its own snapshot.

| Earlier finding | Observation at 07cbecdc | Current disposition |
| --- | --- | --- |
| R4-01 · Companion launch | The Club flight with one companion and seed 101 still failed at Fly. Two normal manifest checks failed. Of 16 source entries, only [Main](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L1389-L1402) differs. The [required digest](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/data/ai/companions/behavior-manifest.json#L18) still starts with `41df5aa6`. The new actual digest is `b414a2a2b3160c1a5e4531f2087e83525e71f0d7c525075061a29d6132d2ca08`. | Still blocked. Requalify on the actual release tree. |
| R3-01, R3-03 · Controller navigation | The same 24-layout sweep reached 22 of 204 Tab positions. The [isolated focus changes](#two-small-settings-experiments) still reached 204 of 204. | Open in production. A reachable control can still be clipped. |
| R3-09–11 · Time and site | Explicit Legacy daylight still saved `night_dark`. The [quick cycle](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/world/conditions.gd#L65-L70) now takes ten presses including Northern winter noon. It still replaced the custom site. | The old nine-press recipe is obsolete. The daylight defect remains. |
| R3-12 · Expired Keep | The [current handler](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/settings_screen.gd#L1573-L1586) still goes from the pending-draw test to saving. The isolated deadline guard again allowed −1 ms, rejected 0 and +1 ms, and preserved volume 0.45 in the draft. | Still a proposed fix. |

The checked-in display preference suite passed 257 checks, advanced graphics passed 188, and world sky passed 39. The time-of-day UI and habitat suites passed. The additional economy run passed 183 assertions across 13 fixed-wing aircraft. The cases below exercise additional failure paths.

## Save integrity

### R5-01 · Keep can report success after a partial file write

**Player impact.** Open Sound and lower master volume from 35% to 25%. Select Keep. The screen said “Settings saved.” and cleared its dirty flag in every row below. On two runs the next launch loaded full volume and disabled reduced motion and opaque panels.

| Regular-file write limit in the save process | File after Keep | Master on reopen | Frame cap and text size | Recovery message |
| --- | ---: | ---: | --- | --- |
| Unlimited control | 1,103 bytes | 25% | 30 FPS, 175% | None needed |
| 495 bytes, ending before the accessibility section | 495 bytes | 100% | 30 FPS, 175% | None. The partial file parsed successfully. |
| 768 bytes, ending inside a section | 768 bytes | 100% | Uncapped, 100% | Parse failure. Only the truncated data survived in the recovery file. |

This was an isolated Linux short-write test. The old file existed before the limit was applied. [The writer](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/display_preferences.gd#L518-L537) assembles the new configuration and [saves directly to the live path](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/display_preferences.gd#L570-L585). [The store](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/display_preferences.gd#L189-L204) and [Keep](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/settings_screen.gd#L1573-L1596) trust the returned success, then [announce the save](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/settings_screen.gd#L1615-L1621). In a separate control, a 768-byte cap caused the ordinary flight preference writer to return error 16 and preserve all 1,814 original bytes.

**Fix.** Write a sibling candidate. Close it, reopen it and compare the complete serialized bytes against the intended content before publishing. Parsing alone misses the 495-byte case. Preserve the previous accepted file until replacement is verified. Reuse the [verified publication pattern](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences_file.gd#L162-L218) with display-specific validation. A failed Keep must leave the edit pending and the last working settings intact.

### R5-02 · A busy profile can override an automatic update opt-out

Save Spanish, the Extra 300 and automatic update checks off. Open Home while another writer holds the profile lock. [A failed lock attempt](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences.gd#L97-L106) returns defaults, including [automatic checks on](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences.gd#L41-L50). [Home startup](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_root.gd#L3575-L3582) treats that fallback as the current choice. With a fresh cache, the [checker](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/update_checker.gd#L56-L68) requested the release list.

| Startup against the same saved bytes | Loaded profile | Automatic requests | Update card |
| --- | --- | ---: | --- |
| Before the lock | Spanish, Extra 300 | 0 | Hidden |
| Lock held during startup | English, Ugly Stik, read-only | 1 | Visible |
| Fresh startup after release | Spanish, Extra 300 | 0 | Hidden |

The only endpoint was the repository's [loopback server](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/fake_releases.gd#L18-L44). The profile hash never changed. This is an update-check issue. The test did not observe a telemetry upload.

**Recovery matters too.** Releasing the lock after startup did not restore the loaded profile. A subsequent save still returned error 10. A separate process exited after acquiring the lock. Two later loads stayed read-only until the isolated fixture released its own abandoned lock. The [lock code](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences_file.gd#L87-L111) deliberately protects unknown owners. Preserve that protection.

**Fix.** Distinguish an unreadable profile from a first launch. Suppress automatic requests until a trusted preference has loaded. Retry transient contention, offer explicit recovery for an abandoned lock, and preserve the last saved file. Repeat all three startups with opt-out and opt-in profiles. Test manual Check now separately.

### R5-03 · A later save can silently undo an unrelated edit

Two readers loaded the same file before either saved. The first changed Spanish to French. A fresh read confirmed French. The other selected the Ugly Stik and saved successfully, returning the language to Spanish. Two display stores showed the same pattern. Saving 125% text succeeded, then changing volume to 65% from the older store silently restored 175% text.

The [general settings writer](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences.gd#L357-L387) serializes a full snapshot and [publishes it under a lock](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences_file.gd#L150-L174). It does not compare the revision the reader originally loaded. [Display settings](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/display_preferences.gd#L518-L542) also accept the stale snapshot. These were deterministic interleaved store operations with a shared path. No simultaneous write or file corruption was needed.

**Fix.** Compare the last-read revision while holding the write lock. Merge disjoint changes into the latest accepted state or require a reload on conflict. Verify both save orders, conflicting edits to one field and protection of future-schema files.

## Club balloon

### R5-04 · The latest route check rejects the stock Club field

**Regressed at [07cbecdc](https://github.com/bultodepapas/OpenRCsimulator/commit/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6).** The [stock test](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/test_ambient_balloon.gd#L12-L21) stops at “Stock Club corridor obstructed”. The headless process then reached the harness timeout at 160 seconds. The assertion is the failure. The timeout is a consequence of never reaching the script's exit.

[Flight startup](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L1206-L1212) builds the obstacle inventory. [The new route check](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/scenery/ambient/balloon_route.gd#L9-L20) rejects any overlapping object taller than 20 m in a rectangle extending from 375 to 665 m north and ±506 m east. [Installation](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/scenery/ambient_sky.gd#L84-L96) clears the balloon flag when that returns false. An otherwise eligible balloon-only request then has no feature left to install.

| Control | Inventory | Result |
| --- | --- | --- |
| Previous revision `cf96238a` | Same 6,214 entries, identity `f6b5825b…` | Clear. The stock balloon test passed. |
| Current revision `07cbecdc` | Same identity | Blocked. Exactly 17 tree crowns failed the new predicate. Tallest 24.924 m. |
| Current inventory with only the previous predicate | All 6,214 entries | Clear. The old predicate also matches the parent of `07cbecdc`. |
| Current predicate with those 17 entries omitted in memory | Diagnostic copy only | Clear. |

The standalone [native motion test](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/research/native-kernel/ambient_balloon_test.cpp#L11-L32) compiled with GCC and passed. It checks transport and motion. The stock Club obstacle list is examined separately in Godot. This distinguishes a scene admission failure from an animation or GPU timing problem.

**Fix.** Reconcile the [native flight envelope](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/research/native-kernel/src/ambient_balloon.hpp#L129-L140) and its [height limits](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/research/native-kernel/src/ambient_balloon.hpp#L169-L176) with the actual trees. Route around an obstruction or reject only the affected paths after proving clearance along the entire swept volume. Keep the trees and conservative margins. Preserve the obstructed-edge fixture and add the real inventory to CI with an explicit failure exit. Confirm calm and permitted wind cases on a packaged native build.

## History and repair estimates

### R5-05 · A crash can lower a pilot’s personal best

Land, take off again without restarting and crash on the second flight. I fed the statistics service controlled samples at 240 Hz for a 60-second flight with a full stop followed by 70 seconds aloft. The [Statistics screen](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/statistics_screen.gd#L502-L519) went from **best 2 min** to **best 1 min** on impact. After reopening, lifetime airborne time was still 130 seconds, but the best run was only 70. A second full stop and an ordinary exit each preserved 130.

The [detector](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/detector.gd#L514-L521) emits the crash before it closes the flight. The [run calculation](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/reducer.gd#L252-L293) processed the crash at sequence 4, clearing the first 60 seconds before adding the second flight at sequence 5. Count the time up to impact before breaking the run. This case should reopen with a 130-second best, zero current seconds and one crash. A standalone ground crash should still break the run.

### R5-06 · Restart can label an unsaved repair estimate as archived

After an Ugly Stik crash, I saved the **USD 60.00** DIY estimate, blocked the temporary archive file with a directory, selected **Include shop labor** and immediately pressed **Restart flight**. The card offered “View archived accident report” for the **USD 78.75** revision. No save warning appeared. I restored write access, ran another update and closed the recorders. A fresh reader still loaded USD 60.00. With the path writable throughout, the same steps reopened USD 78.75.

[Archive](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/economy/incident.gd#L1688-L1695) ignores the final write result. [Restart](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L3467-L3472) displays the in-memory copy and [clears the failure state](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/economy/incident.gd#L225-L230). Return the save result, label a failed revision as unsaved and keep it available for retry. After a successful retry, the card and disk should agree on USD 78.75.

### R5-07 · Aircraft history deletion leaves interrupted lessons on disk

Start Landing Practice, restart before the simulator registers a flight and end the new attempt at Ready. In Statistics, select the Ugly Stik (listed as “Ugly Stick”) and confirm **Delete this aircraft’s history**. The preview listed one restart. The operation reported completion and the visible count fell to zero. After reopening, both interrupted attempts were still present in the saved session, including field, setup, configuration hash, weather, outcome and tick. Deleting all pilot history removed both.

[Early lesson results](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/service.gd#L246-L265) live in session metadata. [Aircraft deletion](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/store.gd#L224-L249) only processes the records list, and [deletion verification](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/store.gd#L616-L638) checks that same list. Include matching attempts in the preview and remove them from every session before publishing the surviving history. Verify after reopening that unrelated aircraft retain their attempts and that a new lesson can still be saved.

### R5-08 · Leaving without saving can block both history deletion options

I blocked the temporary snapshot file after a 1.25-second save. When End flight failed, I chose **Leave without saving** and restored write access. Back at Home, the statistics service reported zero active flights. Both deletion buttons were enabled, but the store refused both because it still considered the flight active. A separate service test advanced the flight to 1.65 seconds before the failure and confirmed the visible record reverted to 1.25 seconds. Retrying the original save or closing normally and reopening allowed deletion.

[Discard](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/service.gd#L599-L610) closes a copy in memory. The [management check](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/service.gd#L789-L791) accepts it, while the [store checks the older snapshot](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/store.gd#L214-L220). Before deletion, reconcile the saved checkpoint as interrupted without restoring the discarded interval. Both deletion scopes should work immediately once storage recovers, with the active-flight safeguard intact.

## Fields and imports

### R5-09 · The P-51D cannot start on either paved Phoenix runway

**Impact.** The importer offers a calibrated launch to the P-51D Mustang. Both paved calibrations leave the session unable to fly. The [aircraft check](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/home.gd#L2057-L2058) checks gear capability, [Home forces a runway start](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_root.gd#L1763-L1767), and [the field selects its contact table](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L1174-L1180). At reset, the [idle pose solve](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/flight_session.gd#L5081-L5088) fails and [startup rejects the session](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L1368-L1377).

**Reproduce.** For each [calibration](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix/calibrations.json#L3-L20), create a fresh reference `FlightSession`, set up `p51d-mustang-120`, install its field and [specified surface table](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_library.gd#L113-L118), use default calm weather, set `START_RUNWAY` and call `reset()`. Airfield and Carrier returned `numerical_unresolved` with scaled residuals of 0.00044025 and 0.00033649. Both failures repeated at full fuel and at 75%, 50% and 25% fill. With full fuel, each succeeded when only the contact table changed to the default turf table. All three turf calibrations and Club also succeeded. Across nine selectable runway airplanes and five calibrations, these were the only two failures in 45 cases. This exercised the session directly, without proprietary photographs or a rendered launch.

**Fix and test.** Check whether the Mustang can physically hold idle on the paved profile. Until qualified, explain the affected pairing before launch and keep preview available. Preserve the solver tolerance. Expand the [single-airplane calibration test](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/test_phoenix_flight_calibrations.gd#L21-L39) to reset every offered combination and assert a flyable session or an explicit restriction.

### R5-10 · Green paradise changes wheel resistance without a matching ground material

**Impact.** The wheel model treats a 100 × 12 m strip as maintained turf within long grass. The ground material does not mark that transition. [Green paradise builds only rough grass](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/green_paradise/landscape.gd#L18-L48). The [field data](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/green_paradise/field.json#L61-L88) still defines a runway, and [flight installs all the contact rectangles](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/flight_session.gd#L2074-L2102).

**Reproduce.** Build Green paradise through the landscape catalog and pass the same loaded field to `FlightSession.set_field()`. The sole mesh was `rough`. Its material left both surface counts unset, so the [shader defaults](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ground.gdshader#L68-L92) stayed at zero. Query [wheel contact](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/physics/ground_contact.gd#L398-L406) at 15 m north, 0 m east and then 22 m north, 0 m east. The rolling multiplier changed from 2.5 to 7.5 and the lateral friction multiplier from 0.8 to 0.7. The same switch occurred between 50.00 and 50.01 m east at 15 m north. The probe measured coefficients only.

**Fix and test.** If Green paradise should remain uninterrupted grass, retain its logical runway for placement and give the strip the surrounding grass contacts. If the strip is intentional, [configure the material from the same rectangles](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ground.gd#L182-L200). Test both sides of all four edges and preserve the airborne start.

### R5-11 · Rescanning a panorama can install the previous images

**Reproduce.** Open Import scenery, choose a folder and preview a site. Replace its six JPEG panels in place, keeping the descriptor and filenames. Choose the same folder again, then press Install preview. With six red 64 × 64 panels replaced by green ones, the row stayed selected and the installed revision was still `b95325a2…`. A fresh read produced `8a1e64e0…`. Scanning a second folder left the first preview installable even with no selected row.

**Cause and impact.** The [scan result](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/landscape_import.gd#L278-L285) replaces the source rows. [Matching metadata selects the row](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/landscape_import.gd#L164-L190) without decoding the files again. [Install uses the old preview](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/landscape_import.gd#L203-L204). A player updating a field can save the obsolete image set after explicitly refreshing it.

**Fix and test.** Invalidate source selections on a successful rescan and require a fresh preview before enabling Install. Preserve the previous selection on cancellation. Test an unchanged descriptor with changed panels, a different folder, cancellation, and a reload of the installed revision.

### R5-12 · A streamed ZIP64 lists the field but fails when opened

**Reproduce.** Write one working descriptor and its six JPEGs with Python `zipfile.ZipFile`, DEFLATE and `open(name, "w", force_zip64=True)` to a non-seekable output. Choose the ZIP, then select the listed site. OpenRC reported that the scenery descriptor could not be read. Python verified every checksum and extracted identical bytes. The same content worked with a seekable ZIP64 writer and with both ZIP32 writers.

**Cause and impact.** [Discovery lists the entry before reading it](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_source.gd#L92-L110). The [ZIP64 reader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_zip64.gd#L105-L113) reads at most 16 trailer bytes and compares both sizes as 32-bit integers. This writer uses a 24-byte signed data descriptor with two 64-bit sizes. A player must unpack or repackage a valid collection to preview it.

**Fix and test.** Retain each member's ZIP64 size format, read the matching descriptor width and preserve boundary, size and checksum validation. Cover signed and unsigned descriptors plus all four writer combinations above.

### R5-13 · Accented panel names fail after Unicode normalization changes

**Reproduce.** Reference `Café_0.jpg` through `Café_5.jpg` in a Windows-1252 descriptor. Store the files first with precomposed é, then with e followed by U+0301. Both the folder and the ZIP imported the first form as revision `08246e5446…`. Both reported missing or ambiguous panels for the second form. The image bytes and descriptor were identical. This was reproduced on Linux with both filename encodings.

**Cause and impact.** The [descriptor reader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_source.gd#L382-L395) produces a precomposed character. The [index and lookup](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_source.gd#L292-L315) normalize case and separators only. Copying a field between tools that store accents differently can make all six files appear missing.

**Fix and test.** Normalize both lookup keys to the same Unicode form, retain the exact original paths for reads and refuse ambiguous matches. Test loose files, ZIP members, mixed case and two distinct files that collapse to one key.

### Decision · Which panel size limit should the importer enforce?

A six-panel folder of uncompressed 4096 × 4096 RGB24 DDS files was discovered correctly. Each file was 50,331,776 bytes. [The decoder](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_images.gd#L22-L38) produced a 1024 × 1024 image directly, yet [preview preparation](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_library.gd#L37-L45) refused panel 1. A 2048 × 2048 set with the same format and names succeeded. The [preview limit](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_library.gd#L6-L9) is 64 MiB, but [the source reader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_source.gd#L138-L147) caps every read at [32 MiB](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_source.gd#L8-L11). The smaller limit may be deliberate. Use one effective limit throughout the import path and show the player the affected filename, its size and the permitted size. Test loose and archived panels on both sides of that limit.

## Race rules and feedback

The MT8 jump and the three-lap race used real scenes with scripted inputs. The gate and medal boundary tests used controlled samples. The guidance check used dot counts, marker state and calculated origins. Visual assessment in a rendered scene remains open.

### R5-14 · A saved truck jump loses its score on restore

Drive the MT8 from **Circuit · Ramps**, release the throttle at takeoff and save in the air or just after touchdown. [Restore](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_scene.gd#L1125-L1136) calls the [reset routine](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_scene.gd#L1298-L1308), which clears both the takeoff time and the pending award. The [event history survives](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/ground_vehicle/session.gd#L978-L983), but the [landing observer](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_scene.gd#L1339-L1350) needs those fields to finish scoring.

In a scripted run the wheels left at tick 330 and touched down at 442. An uninterrupted drive and a restore at tick 280 both earned **0.47 s** at tick 562. Restoring at 375 or 486 left the best at zero. All four runs were valid and reached byte-identical vehicle states.

Rebuild the current jump or the remaining [120-tick settling period](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_scene.gd#L601-L621) from the restored events. Repeat all four runs, then check that a bounce cancels the pending award and a completed award never fires twice.

### R5-15 · Switching crash rules shows the other category’s best

Finish **Practice oval 1** with graded crashes, restart on the pad and switch to strict crashes. The [record key includes the impact model](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/multirotor/session.gd#L733-L738). The [course refresh](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_scene.gd#L1673-L1696) skips the [record lookup](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_scene.gd#L1718-L1728) when the gate layout stays the same.

A scripted three-lap finish credited 18 gates in 65.221723 s. Strict mode had no saved entry, yet its pause menu showed **Best 1:05.22**. Switching to Tower sprint and back showed **No finish yet** for that same strict record key.

Refresh the record display whenever the active record key changes. Retest both directions with different best times in each category and with one category empty.

### R5-16 · A new course can announce a finish before the first start

After the oval finish, restarting and choosing **Tower sprint** left the ready menu showing **FIRST FINISH!** alongside **No finish yet**. The session was idle at tick zero. Starting a new countdown cleared the old title.

[Flight reset](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_hud.gd#L1208-L1220) retains the last result. The [menu](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_hud.gd#L868-L874) appends its title until a [subsequent start](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_hud.gd#L1075-L1085) clears it. Clear the previous attempt on a successful pad reset and check the current attempt before displaying a deferred result. Verify that pausing immediately after a finish still shows the result and that restarting or changing courses clears it.

### R5-17 · A slow pass far outside a gate triggers a missed-gate warning

On approach to gate 1, crossing its extended plane well to one side can trigger **“Gate not counted: fly straight through it”**. A controlled 240 Hz crossing 15 m from the center of the 3 m opening returned [outside](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/race/gate_crossing.gd#L66-L72). At 0.5 m/s perpendicular to the plane, the [director](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/race/race_director.gd#L285-L295) changed that to unresolved, [incremented the counter](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/race/race_director.gd#L311-L319) and triggered the [notice](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_scene.gd#L1757-L1770). At 2 m/s the same miss stayed silent. Neither scored.

Preserve a definite outside classification on qualified paths before applying the low-speed check. Repeat both speeds at the offset and at the center. Only the slow center crossing should raise the notice, and only the fast center crossing should advance the gate.

### R5-18 · Race guidance repeats the launch route on flying laps

Cross gate 6 on the oval and turn toward gate 1. The [director](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/race/race_director.gd#L326-L337) advances the lap, but the [scene](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_scene.gd#L1773-L1783) passes only the gate index to the route display. [Gate 1 always starts its dotted path at the pad](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/race_course_visual.gd#L687-L709). On laps two and three that origin is 15.14 m from the usual guidance point just beyond gate 6.

In the scripted run, gate 1 used the same nine dots on all three laps. Gate 2 correctly used a separate 29-dot leg. The [amber following-gate marker](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/race_course_visual.gd#L621-L633) also pointed to gate 1 on the final approach to gate 6, even though crossing it finished the race. Pass the lap count into guidance, use the pad only for launch and suppress the following marker at the final gate. Retest all three laps on both courses.

### R5-19 · The results card can show a medal target met without awarding it

For a close oval finish, the [card](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_hud.gd#L439-L453) truncates [times to hundredths](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_hud.gd#L917-L920), while [medals use the full time](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/race_records.gd#L165-L182). Controlled results of 63.600 and 63.606 s both displayed **1:03.60**. The first earned bronze. The second displayed that same time as an unmet bronze target. At 63.611 s the display visibly changed to **1:03.61**. The silver target itself displayed **0:39.79** for a 39.800 s cutoff.

Format targets directly from integer tenths. Keep the precise award decision and show the additional precision or the time missed whenever displayed values tie. Test each medal at its cutoff and a few milliseconds either side.

## Round 5 reproduction

**Environment.** Linux x86-64, Godot `4.8.beta2.official.cafc17a19`, headless, Dummy audio, isolated profiles. Flight used the GDScript reference backend. The standalone C++ balloon check ran separately. The second checkout reused the earlier import cache. The route check runs on collision data before the balloon is drawn. Import probes used generated images. This pass makes no claims about packaged native gameplay, GPU costs, final artwork or other operating systems.

**Run the three probes below.** Use a disposable checkout at [07cbecdc](https://github.com/bultodepapas/OpenRCsimulator/commit/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6) and an absolute path to the Linux editor. Copy the four files from the expandable section into one empty directory outside the checkout. Run the following from the repository root, replacing the two example paths.

```bash
export GODOT=/absolute/path/to/godot
"$GODOT" --headless --audio-driver Dummy --path app --import
python3 /absolute/path/to/probes/reproduce.py
```

The Python runner gives the probes a temporary home, captures output through a pipe and sets `RLIMIT_FSIZE` only in the two constrained save processes. The 768-byte case deliberately produces a parse error in a disposable profile. The update probe uses the project's loopback fixture.

| Probe | Failing signature at this revision | Expected after repair |
| --- | --- | --- |
| R5-01 | Compare each `KEEP` with its next `REREAD`. The last two say saved and reopen at 1.0. | Both short writes fail visibly and retain the previous 0.35 and accessibility choices. The unlimited control saves 0.25. |
| R5-02 | The three `APP` lines show request counts 0, 1, 0 with unchanged profile bytes. | All three counts are zero under opt-out. |
| R5-04 | The stock inventory rejects 17 tree crowns. `Stock Club clear false` produces exit 1. | An eligible path is clear with the complete inventory. A deliberately obstructed route still fails its negative test. |

The first two probes print observations. The final exit code reflects the route check unless a probe fails to execute.

<details>
<summary>Show the four files for the Linux reproduction</summary>

`reproduce.py`

```python
import os
import re
import resource
import signal
import subprocess
import sys
import tempfile
from pathlib import Path

app = Path("app").resolve()
probes = Path(__file__).resolve().parent
engine = Path(os.environ["GODOT"]).resolve()
assert (app / "project.godot").is_file()
assert engine.is_file()
env = os.environ.copy()

def run(name, action="", limit=None):
    def cap():
        signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
        resource.setrlimit(resource.RLIMIT_FSIZE, (limit, limit))

    env["ACT"] = action
    result = subprocess.run(
        [engine, "--headless", "--audio-driver", "Dummy", "--path", app,
         "--script", probes / (name + ".gd")],
        env=env, cwd=app, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        preexec_fn=cap if limit else None, timeout=120
    )
    output = result.stdout.decode(errors="replace")
    print(name, action, limit, "exit", result.returncode, output, flush=True)
    if "SCRIPT ERROR" in output or result.returncode not in (0, 1):
        raise RuntimeError(name)
    if result.returncode and name != "route_check":
        raise RuntimeError(name)
    return output, result.returncode

with tempfile.TemporaryDirectory() as home:
    for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        folder = Path(home) / key
        folder.mkdir()
        env[key] = str(folder)
    env["OPENRC_UPDATE_URL"] = ""
    seed, _ = run("liveprefs", "seed")
    boundary = int(re.search(r"BOUNDARY (\d+)", seed)[1])
    path = next(Path(home).rglob("pilot.cfg.display"))
    original = path.read_bytes()
    for size in (None, boundary, 768):
        path.write_bytes(original)
        run("liveprefs", "keep", size)
        run("liveprefs", "read")
    run("locked")
    _, status = run("route_check")
    sys.exit(status)
```

`liveprefs.gd`

```gdscript
extends SceneTree
const P=preload("res://app_state/preferences.gd")
const D=preload("res://app_state/display_preferences.gd")
const Driver=preload("res://tests/ui_driver.gd")
const Settings=preload("res://ui/settings_screen.gd")
const disp="user://pilot.cfg.display"
func _initialize(): go.call_deferred()
func go():
	var act=OS.get_environment("ACT")
	var d=D.new(disp)
	if act=="seed":
		var cfg=d.config.duplicate(true)
		cfg.master_volume=0.35
		cfg.max_fps=30
		cfg.ui_scale=1.75
		cfg.opaque_panels=true
		cfg.reduced_motion=true
		print("seed ",d.save(cfg))
		print("BOUNDARY ",FileAccess.get_file_as_string(disp).find("[accessibility]")," whole=",FileAccess.get_file_as_bytes(disp).size())
	elif act=="keep":
		var ui=Driver.new(self)
		TranslationServer.set_locale("en")
		root.size=Vector2i(1920,1080)
		var s=Settings.new(d,"en")
		root.add_child(s)
		await ui.settle()
		s._category_buttons[2].grab_focus()
		await ui.tap(KEY_ENTER)
		s._master_slider.value=0.25
		await ui.settle()
		print("BEFORE ",s._saved.master_volume," -> ",s._draft.master_volume)
		s._keep_button.grab_focus()
		await ui.tap(KEY_ENTER)
		await ui.settle()
		print("KEEP ",s._status.text," memory=",d.config.master_volume," saved=",s._saved.master_volume," dirty=",s._draft!=s._saved," bytes=",FileAccess.get_file_as_bytes(disp).size())
		s.queue_free()
		await process_frame
	elif act=="read":
		print("REREAD master=",d.config.master_volume," fps=",d.config.max_fps," text=",d.config.ui_scale," reduce=",d.config.reduced_motion," opaque=",d.config.opaque_panels," note=[",d.note,"] kept_bad=",FileAccess.file_exists(disp+".bad"))
	quit()
```

`locked.gd`

```gdscript
extends "res://tests/test_ui_update_notice.gd"
const PF = preload("res://app_state/preferences_file.gd")
func _run() -> void:
	ui = UiDriver.new(self)
	OS.set_environment("OPENRC_UPDATE_URL","")
	root.size=Vector2i(1920,1080)
	var server=FakeReleases.new()
	if not server.start(FileAccess.get_file_as_string(FIXTURE)):
		quit(3)
		return
	var prefs=Preferences.load_from(PREFS)
	prefs.language="es"
	prefs.check_updates=false
	prefs.aircraft="extra-300-electric"
	print("SAVE ",Preferences.save_to(PREFS,prefs,true))
	var digest=FileAccess.get_sha256(PREFS)
	for x in ["free","busy","released"]:
		if x=="busy":print("LOCK ",PF._acquire(PREFS))
		var app=_new_app()
		app.update_state_path=STATE+x
		app.update_running_version="0.1.0-rc6"
		app.update_check_url=server.url()
		var count=server.requests.size()
		root.add_child(app)
		await ui.settle()
		if app.update_checker!=null:await _wait_idle(app,server)
		for i in 8:
			server.poll()
			await process_frame
		print("APP ",x," locale=",app.preferences.language," plane=",app.preferences.aircraft," writable=",app.preferences.writable," updates=",app.preferences.check_updates," checker=",app.update_checker!=null," requests=",server.requests.size()-count," card=",app.home.update_notice!=null and app.home.update_notice.visible," samefile=",digest==FileAccess.get_sha256(PREFS))
		if x=="busy":
			PF._release(PREFS)
			print("AFTER_RELEASE save=",Preferences.save_to(PREFS,app.preferences)," checker=",app.update_checker!=null)
		await ui.close_app(app)
	server.stop()
	quit()
```

`route_check.gd`

```gdscript
extends SceneTree
const Catalog = preload("res://landscapes/catalog.gd")
const Fields = preload("res://data/field_loader.gd")
const Route = preload("res://scenery/ambient/balloon_route.gd")

func _initialize():
    var field = Fields.load_from(Fields.DEFAULT_PATH)
    var result = Catalog.collision_world("club_field", field.field, {})
    if not result.ok:
        quit(2)
        return
    var rejected := []
    var accepted := []
    var highest := 0.0
    var rejected_types := {}
    for item in result.world.proxies:
        if Route.clear({"identity": "test", "proxies": [item]}):
            accepted.append(item)
        else:
            rejected.append(item)
            highest = maxf(highest, -item.bounds_down_min)
            rejected_types[item.kind] = rejected_types.get(item.kind, 0) + 1
    print("Inventory ", result.world.identity, " total ", result.world.proxies.size())
    print("Rejected ", rejected_types, " tallest ", highest)
    print("Clear with rejected entries omitted ", Route.clear({"identity":"test", "proxies":accepted}))
    var clear = Route.clear(result.world)
    print("Stock Club clear ", clear)
    quit(0 if clear else 1)
```

</details>

## Rounds 1 to 4

The 75 entries below preserve the findings, controls and reproduction steps at `cf96238a`. The [current release order](#current-release-order) supersedes the earlier ordering. For the latest companion digest, time cycle and controller checks, see the [six-commit review](#what-changed-in-the-six-new-commits).

**13 December 2026** · Four audits reconciled against [main at cf96238a](https://github.com/bultodepapas/OpenRCsimulator/commit/cf96238a9d9afb250fcde4867e59e952ec1f3464) · Engineering release review

**Hold the release until companion flights start reliably.** On the Club field with one companion, Fly rejects the current scripts and qualification data. Restoring one previously qualified script in a test copy brought back the flight and all four companion suites. The Settings menu is the next priority. It can save a display trial after its deadline and can silently replace newer atmospheric conditions when the pilot asks for a saved wind.

**Keep the repairs that passed.** Radio recovery, FPV record persistence, Creator dimensions, the palette editor, trim rollback, battery warnings and update notices all survived direct tests. The landing lesson now starts and retries in both directions. Its feedback and neutral-stick guidance still need work.

[Previous release order](#previous-release-order) · [Companion evidence](#why-companion-flights-fail-again) · [Settings experiments](#two-small-settings-experiments) · [Test repairs](#two-practice-tests-need-new-navigation) · [Round 1](#round-1) · [Round 2](#round-2) · [Round 3](#round-3) · [Round 4](#round-4) · [Reproduction](#reproduction-and-limits)

## Disposition of the earlier findings

| Round | Fixed | Partial | Open | Regressed | Cleared | Unverified | Decision | Total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 · Flight and performance | 15 | 4 | 3 | 0 | 1 | 7 | 3 | 33 |
| 2 · Controls and Creator | 9 | 1 | 0 | 0 | 1 | 0 | 0 | 11 |
| 3 · Settings and graphics | 1 | 1 | 14 | 0 | 1 | 0 | 1 | 18 |
| 4 · Workshop, FPV and Home | 12 | 0 | 0 | 1 | 0 | 0 | 0 | 13 |
| **Overall** | 37 | 6 | 17 | 1 | 3 | 7 | 4 | 75 |

The 75 entries include defects, tests, design choices and requests for measurements. **Fixed** means the original failure was addressed in the scope described. **Partial** identifies a specific remaining gap. **Open** means the defect or requested capability remains outstanding. **Regressed** means an intervening repair was subsequently lost. **Cleared** retires a prior interpretation or an unreproduced warning, with the reason recorded. **Unverified** requires different evidence. **Decision** requires a product or engineering choice. Each count refers to a checklist entry.

Two additional findings emerged during retesting. The Practice tests share an outdated assumption about menu order. A reused ray-tracing session can report the previous request after switching Off. Both are discussed below and excluded from the historical counts. The duplicate Round 2 retests are counted only in Round 1.

## Previous release order

| Order | Owner and work | Evidence required to close |
| --- | --- | --- |
| 1 · Release blocker | Flight and AI · R4-01. Qualify the final flight scripts and enforce source identity in CI. Include the changed balloon initialization in review. | Four normal suites pass. Home starts one companion. The retained three-pilot scenario still matches. A deliberately modified copy is refused with a useful reason. |
| 2 · Before the next player build | Settings and input · R3-12, then R3-01–04. Recheck the trial deadline at Keep. Remove the scroll container from the focus path and explicitly link the wrapped Graphics actions. Constrain the help area. | Correct saved mode at −1, 0 and +1 ms and after a stall. Match the 204 reference positions. Then prove that each enabled control can be seen, edited and exited at 720p and 200% in English and Spanish. |
| 3 · Protect the next flight | Conditions and camera · R3-05–10. Restore only the wind fields, carry explicit daylight intent, and capture live zoom before previews. | Compare Home, saved preferences and the actual next flight. Air data must survive a wind recall. Revert and Close must restore live camera state on both aircraft. |
| 4 · Before expanding ray tracing | Rendering · R3-13–17. Give the active session sole responsibility for its marker. Fail safely on storage errors, reset status on reuse and report aircraft-specific eligibility. | Test interrupted startup, write failure, Off → On, both renderer paths and the Extra alongside a control aircraft. Prove who casts the shadow on a real device. |
| 5 · Finish landing practice | Training · R1-21–23 and R2-11. Preserve the working retry. Distinguish short from long landings, show the correct side and give one correction supported by pre-contact samples. | Replay both directions and a held-stick restart. Ask pilots to describe the outcome and retry unaided. |
| 6 · Spend performance effort on measured waits | Simulation and platform · R1-10, R1-12, R1-14, R1-18 and R1-33. Move long checkpoint review off the interactive path. Measure off-camera shadow cost and native dispatch separately. | Compare the same recordings, clocks and camera path in packaged builds. Report p99 frame time, worst pause, active simulation pace, input age and peak memory. |

Repair the two Practice tests and isolate the Forward+ test fixtures with the next CI change. Keep their downstream assertions. Once steps 1–6 pass, prioritize local comparison and safe Workshop launch over public rooms or additional rendering options. The actionable changes use the existing Godot UI, Python checks and native test harness. There is no measured case here for a new engine or a wholesale C++ migration.

## Why companion flights fail again

**Reproduction.** Start with isolated preferences, the Club field and the stock Jensen Das Ugly Stik 60. Enable one companion with seed 101. From a fresh 1920 × 1080 Home, focus Fly and press Enter. The normal launch returns without a flight. Its diagnostic reads `behavior source 'res://main.gd': current source does not match the qualified manifest`. This finding concerns the companion route. Separate solo flight probes entered flight.

**Isolation.** In a disposable copy of the current tree I replaced only `app/main.gd` with its bytes at [6e524f8b](https://github.com/bultodepapas/OpenRCsimulator/commit/6e524f8be2bfb83c30a28c0641244b65553be70d). I kept the current loader, profile, manifest, tests, assets and preference values. The same input reached `FLIGHT companion_active=1`. The four standard suites below ran with normal admission in both copies.

| Probe | Current build | Single-file control |
| --- | --- | --- |
| [Behavior manifest](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_behavior_manifest.gd#L43-L60) | 2 of the first 7 checks failed | 39/39 passed |
| [Club and Stik profiles](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_profiles.gd) | Rejected after the solver identity check passed | 95/95 passed |
| [Session restore](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_restore.gd#L44-L49) | First check failed with the source reason | 36/36 passed |
| [Draft refresh](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_draft_refresh.gd) | Home failed to start on check 2 | 60/60 passed |

These four red suites trace to one rejection. Restoring the older script isolated the trigger. Shipping it would also remove the newer balloon behavior. The experiment says nothing about the flight dynamics of a newly qualified build.

### What changed between the repair and the regression

I recalculated all 16 source digests from each listed Git revision. The profile's manifest digest was correct at every checkpoint. The discrepancy is inside the list of source files to which that manifest refers.

| Checkpoint | Matching source entries | Reading of the diff |
| --- | ---: | --- |
| [964432aa](https://github.com/bultodepapas/OpenRCsimulator/commit/964432aa7093b2d23c1465de69060efd37f82121) → [476f4f8a](https://github.com/bultodepapas/OpenRCsimulator/commit/476f4f8ad3ba98135dc230ff5ac4afc9f470f912) | 16 → 15 | The original Round 4 failure involved Main. |
| [45229b16](https://github.com/bultodepapas/OpenRCsimulator/commit/45229b16919ac8bceb59060559f6601e7db79280) | 14 | This commit changed nine application files, including AppRoot. The two mismatches were Main and AppRoot. |
| [a478949b](https://github.com/bultodepapas/OpenRCsimulator/commit/a478949b251a6ae6e43def39959899ee4642b40c), [783cf960](https://github.com/bultodepapas/OpenRCsimulator/commit/783cf960486ffb0db7f50349c7a4586a5f5f97cc), [36725505](https://github.com/bultodepapas/OpenRCsimulator/commit/367255053b63f01549727ff5b5e1155c72fcc3f2), [6e524f8b](https://github.com/bultodepapas/OpenRCsimulator/commit/6e524f8be2bfb83c30a28c0641244b65553be70d), [94f26a96](https://github.com/bultodepapas/OpenRCsimulator/commit/94f26a966052469a0e39f87ad0b22e6adbed9963) | 16 each | The updated manifest and profile were aligned at all five sample points. |
| [acce36e6](https://github.com/bultodepapas/OpenRCsimulator/commit/acce36e6fbcc904d1f7e6a494f08537a71ce532f) | 15 | Interactive starts gained ambient scenery initialization. Main changed to `d80d6ada7…`. |
| [c7292033](https://github.com/bultodepapas/OpenRCsimulator/commit/c7292033b11ec29487ca1927c943055bec843db2) → [cf96238a](https://github.com/bultodepapas/OpenRCsimulator/commit/cf96238a9d9afb250fcde4867e59e952ec1f3464) | 15 | Main gained the [field-detail dependency](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/main.gd#L14) and [balloon condition](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/main.gd#L1391-L1392). The expected digest stayed unchanged. |

The [manifest](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/data/ai/companions/behavior-manifest.json#L18) requires `41df5aa645ec0628b2cfe2aa94ee6bf69f6168f2932e436b52b8d394504b173d`. [The loader](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ai/companions/profile_loader.gd#L694-L720) normalizes CRLF to LF and hashes each complete file. I measured `cd8689d3b4e9df557f122119b5b34205aa4c4c3f1bb7426e1e38bc3dc51192e5`. The [solver identity check](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/tools/companions/rebind.py#L649-L658) can return successfully while this separate condition fails.

**Repair and acceptance.** Review the two ambient changes on the intended release tree. Run the qualified companion scenario and compare the retained trajectories, commands and outcomes for that exact tree. If accepted, regenerate the manifest and its profile reference together. Preserve the refusal path. Require normal admission on every candidate merge that touches any listed source, plus a separate intentionally changed-source job. An eight-check run with `OPENRC_BEHAVIOR_EXPECT_REFUSAL=1` proves rejection only. Require all four normal suites, one active companion through Home and a three-companion restore and replay before closing R4-01.

### Quick identity check

Run from the repository root with Python 3.9 or newer. This read-only check follows the current digest convention. The game loader remains authoritative for path membership, schema and the other qualification inputs.

```python
import hashlib
import json
from pathlib import Path

app = Path("app")
base = app / "data/ai/companions"
manifest = base / "behavior-manifest.json"
profile = base / "aircraft/jensen-das-ugly-stik-60.json"

def digest(path):
    data = path.read_bytes().decode("utf-8").replace("\r\n", "\n")
    if not data or "\r" in data:
        raise ValueError(path)
    return hashlib.sha256(data.encode("utf-8")).hexdigest()

pins = json.loads(manifest.read_bytes())["sources"]
bad = []
for source, expected in pins.items():
    actual = digest(app / source.removeprefix("res://"))
    if actual != expected:
        bad.append((source, expected, actual))
pinned_manifest = json.loads(profile.read_bytes())["behavior_manifest"]["sha256"]
if digest(manifest) != pinned_manifest:
    bad.append(("profile", pinned_manifest, digest(manifest)))
print(len(pins), "sources checked", bad)
raise SystemExit(int(bool(bad)))
```

## Two small Settings experiments

These are controlled changes in test instances. Neither is in the audited game. They show where to start and what must remain under test.

### Controller reachability · R3-01 to R3-04

From each category tab, activate with A. Traverse each reachable control with all four D-pad directions, excluding horizontal edits on sliders. Record the control names on the active page. Compare with a separate Tab pass from that category. Repeat for six categories, two resolutions and two text sizes. The reference set was identical in all three runs. A position means one named control in one layout. The reference set includes disabled controls. On the full Home route, two Down presses took focus from Display to the scroll container and then to Keep, skipping all six pickers. Reaching a position does not prove that it is visible or editable.

| Isolated change | 1280 × 720 | 1920 × 1080 | Total |
| --- | ---: | ---: | ---: |
| Current Settings | 22/102 | 0/102 | 22/204 |
| Remove the scroll container as a focus target | 101/102 | 102/102 | 203/204 |
| Also connect Meadow and Details in both directions | 102/102 | 102/102 | 204/204 |

The only missing control in the second run was `ShadowGroupToggle` in Graphics at 720p and 200%. In the last run the fixture applied these properties after [the controls were built](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L432-L454).

```gdscript
_scroll.focus_mode = Control.FOCUS_NONE
_runway_meadow_picker.focus_neighbor_bottom = _runway_meadow_picker.get_path_to(_shadow_group_button)
_shadow_group_button.focus_neighbor_top = _shadow_group_button.get_path_to(_runway_meadow_picker)
```

Keep `follow_focus` enabled. Check a real pad, wheel scrolling, disabled rows, an open picker and focus when Details expands or collapses. The zero-height list and focus left above the viewport remain independent failures. This experiment addresses navigation only.

### Expired display preview · R3-12

[The frame callback](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L241-L247) handles expiry. [Keep](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1569-L1581) can run first after a stall. A test subclass checked the same monotonic clock immediately before saving. It reused the [existing rollback routine](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1638-L1659) and expired message. Insert the following after the pending-draw rejection and before any persistence branch.

```gdscript
if _trial_deadline_msec > 0 and _trial_now_msec() >= _trial_deadline_msec:
    _expire_display_trial()
    _set_status("expired")
    return
```

| Keep input | Current mode on disk | With the guard | Other edit with the guard |
| --- | --- | --- | --- |
| 1 ms before expiry | Borderless | Borderless | Master volume 0.45 saved |
| At expiry and 1 ms late | Borderless | Windowed | 1.00 on disk, 0.45 in draft |
| Input processed first after a 15.05 s stall | Borderless, 56 ms late | Windowed, 53 ms late | 1.00 on disk, 0.45 in draft |
| Frame expiry processed first, then Keep | Windowed | Windowed | Later Keep saved 0.45 |

Inject the three boundary times through `_trial_now_msec()`. Also test a real delay and a frame-first control. Exercise the same path under adapter review, pending draws, write errors and suspend/resume before accepting the production fix.

## Two Practice tests need new navigation

**Additional finding A · Test navigation.** The current [Practice page](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L730-L777) places Statistics and Landing practice before Natural Random. Both checked-in tests assume the old order. This caused two reproducible suite failures unrelated to the trim transaction.

| Stock test | Observed stock failure | Control with navigation changed only |
| --- | --- | --- |
| [Failure practice](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_failure_routes.gd#L119-L133) at 720p | Two Down presses stopped at LandingPractice. Enter opened the wrong screen. | Four reached Failures. The complete suite passed. |
| [Trim practice](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_trim_practice_routes.gd#L42-L56) at 1080p | Three Down presses stopped at NaturalRandom. The test exited before exercising trim. | Five reached TrimPractice. The complete suite passed. |

In the disposable copies a bounded search sent Down until the named target received focus. Neither run needed a fallback. The observed sequence was NavPractice → Statistics → LandingPractice → NaturalRandom → Failures → TrimPractice. Fix the fixtures with a bounded named-target walk that fails on a repeated node or the wrong page. Log the visited names. Keep a separate explicit order test if order is part of the UI specification. Direct `grab_focus()` on the target would skip the route under test.

## Round 1

**Flight, recovery and performance**

Reviewed the original findings at [cf96238a](https://github.com/bultodepapas/OpenRCsimulator/tree/cf96238a9d9afb250fcde4867e59e952ec1f3464). The [first repair commit](https://github.com/bultodepapas/OpenRCsimulator/commit/a294933d9fe4a9de5df1d029e6a21c83f270662f) changed session return, race persistence, lake contact, rendering and training together. The probes use the current departure guard, recorded replay origin, adapter keys and sampling deadline. Timing results describe headless work under shared load.

### Session and simulation

| Original finding | Verdict | Current evidence and fix quality | Remaining work |
| --- | --- | --- | --- |
| R1-01 · Staged Change aircraft focused Fly | Fixed | [Home completion](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L5534-L5559) retains the flown ID, then focuses it after construction. Both synchronous and staged returns opened Hangar with focus on Ugly Stik. | Repeat with a physical pad during a rendered return. |
| R1-02 · FPV retry lost the personal best | Fixed | [Separate book revisions](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/vehicles/multirotor/multirotor_scene.gd#L1577-L1604) protect against double counting. Normal and repaired storage each reloaded one attempt, one bronze finish at 60.0 s and zero pending writes. | Check real storage exhaustion and OS shutdown. |
| R1-03 · Help inherited the last helicopter | Fixed | [Context and bindings](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L4103-L4144) now follow the active family. After a helicopter, both runs reported multirotor, ground and airship for FPV5, Bisonte and the blimp. | Verify physical transmitter remapping and localization in flight. |
| R1-04 · Imported runway accepted activities or showed the previous field | Fixed | [Dialog](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/landscape_import.gd#L363-L371) disables launch with an explanation. [Pause](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L5500-L5517) and [history](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L4707-L4715) use the installed scene. Bisonte displayed the restriction and emitted zero launch requests. | Verify a real imported landscape end to end. |
| R1-05 · Airplane and helicopter shared tutorial dismissal | Fixed | [Family and input keys](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L3524-L3563) support Show again. Reopening the airplane hint and dismissing the helicopter hint yielded separate keyboard values, false and true. | Test migration from legacy keyboard-only preferences. |
| R1-06 · Airship hit water up to three ticks early in replay | Fixed | [Validated origin](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/airship/session.gd#L600-L634) drives [wave time](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/airship/session.gd#L359-L369). From ticks 0, 60 and 120, live and replay all hit at 202. The verifier matched all 202, 142 and 82 rows respectively. | Retain a historical recording as a compatibility fixture. |
| R1-07 · Helicopter refused a clear pass | Fixed | [Hull, skid and rotor sweeps](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/helicopter_flight_session.gd#L471-L489) refine the initial proximity check. 450.2 mm clearance allowed tick 1. Immersion still prevented the first step. | A true strike still stops simulation as unsupported. Decide whether to model a terminal crash. |
| R1-08 · FPV5 crashed with 9 cm clearance | Fixed | [Frame and rotor sweep](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/physics/multirotor/controlled_plant.gd#L1117-L1126) separates a hit from unresolved geometry. 5, 9 and 10 cm gaps all cleared tick 1. A submerged control crashed at tick 1. | Keep fast shoreline, inverted and grazing passes in regression tests. |
| R1-09 · Mixed vehicle changes logged a null material | Cleared | The [mixed Help route](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_ui_help.gd#L266-L290) produced no material errors over both headless sequences. No causal fix isolated. | Check visually on a real renderer. The earlier warning was intermittent. |

### Performance and graphics

| Original finding | Verdict | Current evidence and fix quality | Remaining work |
| --- | --- | --- | --- |
| R1-10 · FPS could mask slow simulation or stale input | Partial | [512-row timing capture](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/debug/input_timing.gd#L209-L257) pairs polls, accepted ticks and eligible draw callbacks, with missing coverage explicit. [240 Hz and 12 steps](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/project.godot#L54-L55) still imply 75% maximum pace at sustained 15 FPS. | Validate active pace and input age on hardware. Callbacks cannot establish physical display latency. |
| R1-11 · Optional telemetry rebuilt property lists | Fixed | [One session lookup and direct membership](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L3784-L3815) preserve the consent gate. Median full context cost was 13.46 µs per call across six batches of 200 in a consented trainer flight. A separate benchmark of the four legacy property checks took 2.30 ms per group. | Profile all families in a package, with consent on and off. |
| R1-12 · Ground checkpoints expanded the whole tape | Partial | [Detached, chunked encoding](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/ground_vehicle/session.gd#L803-L873) and a [save worker](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/vehicles/ground/ground_scene.gd#L1166-L1193) remove the duplicate JSON array. At ten synthetic minutes, JSON shrank from 10.18 to 6.15 MB. At one hour the snapshot took 1 ms, review 1,349 ms and restore 2,021 ms. The synthetic tape restored at tick 864,000. | [Review still walks chunks](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/ground_vehicle/session.gd#L1615-L1654). Move long reviews off the UI thread. Measure peak memory and cancellation. |
| R1-13 · Extra 300 detail switched early at 4K | Fixed | [Projection](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/aircraft_flight_shell.gd#L517-L529) uses scaled output pixels and aspect. All six ratios were 1.000 at 1080p, 1440p and 4K at 100% and 75% scale. Native 4K correctly kept the detailed mesh. | Inspect live resolution changes, inset zoom and camera cuts. |
| R1-14 · Off-camera projected shadow kept updating | Open | The roll still requested 90 updates in 90 calls with zero receiver centers or corners in view. [Projector](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/projected_shadow.gd#L596-L610) counts requests only. | Measure cost before culling. Cover all views, filtering margin and re-entry. |
| R1-15 · Adapter upgrade left 11 stale defaults | Fixed | [Review and undo](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_state/display_preferences.gd#L255-L294) preserve manual edits. Without IDs, 11 differences remained. With UHD 630 and RTX 3090 IDs, review offered 19 changes, Keep matched every default and reload offered undo. | Legacy profiles lack a prior adapter identifier. Test across a real upgrade. |
| R1-16 · CPU pressure left High eligible | Decision | 600 samples at 4 ms GPU, 24 ms render CPU and 34 ms interval returned CPU-bound, offset 0 and High allowed. [Policy](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/auto_calibration.gd#L315-L335) blocks increases and reserves High rejection for GPU pressure. | Measure a reversible draw-cost reduction before changing this policy. |
| R1-17 · 24–27 FPS missed 300 GPU samples | Fixed | [Active window](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/auto_calibration.gd#L243-L249) extends from 20 to at most 40 s. 24, 25 and 27 FPS each reached 300 reads after 25.0, 24.0 and 22.2 s. All 124 calibration checks passed. | Confirm on a separate render thread with actual timings. |
| R1-18 · Native helicopter always refused lakes | Partial | C++ [hub](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/research/native-kernel/src/nk_helicopter_stage.hpp#L201-L227) and [skids](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/research/native-kernel/src/nk_helicopter_skids.hpp#L47-L54) now sample the installed lake. Standalone GCC 14.2 matched GDScript byte-for-byte in 18 dry/wet terrain and skid cases over a flat base. The editor reported zero native calls because the library was absent. | Require recorded native calls, reference parity and measured pad, hover and shore timings in release builds. |
| R1-19 · Cloud layers and imported grass might cost GPU time | Unverified | The [sky](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/sky.gdshader#L216-L244) and [imported grass](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/scenery/imported_near_grass.gd#L243-L277) remain profiling candidates. | Separate cold weather changes from steady scenes. Compare grass batching without losing runway markers. |

### Landing practice, recording and delivery

| Original finding | Verdict | Current evidence and fix quality | Remaining work |
| --- | --- | --- | --- |
| R1-20 · Trainer pitch response lacked validation | Unverified | Recomputed 0.36924 kg·m², 2.021× reference. The virtual 0.2477 kg still accounts for 37.24% of pitch inertia. [Virtual balance mass](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/data/aircraft/jensen_ugly_stik_60.json#L644-L669) is an authored estimate. | Match elevator, pitch-rate and fuel traces to a real reference before tuning. |
| R1-21 · No interactive landing start or immediate retry | Fixed | [Practice](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L738-L745) now opens a stock trainer lesson. Both [12 m/s, 6 m, 94 m approaches](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/scenarios/runway_approach.gd#L9-L11) paused at [Ready](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2121-L2125). The shared lesson test reproduced the same initial state, inputs and camera on retry. | Check a live radio, held controls and device loss through Ready. |
| R1-22 · Landing grade lacked runway evidence and debrief | Partial | [Accepted wheel support](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/scenarios/landing_attempt.gd#L37-L101) gates success. [Local metadata](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L4707-L4729) records direction, fuel, weather and rules. East stopped at tick 8,660 after touching down 6.2 m beyond the threshold. West identified a propeller strike at tick 2,877. Retry had focus in both. | West [feedback](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2128-L2140) read “-34.3 m past threshold”. Say “34.3 m short” and use left or right for lateral errors. |
| R1-23 · Human lesson usability | Unverified | [Automated lesson](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_landing_practice.gd#L46-L108) exercises scripted inputs. | Run the proposed five novice and five experienced pilot check. Target eight able to explain the result and retry unaided. |
| R1-24 · Pilot hid the T recording | Fixed | [Pilot status](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/main.gd#L3260-L3284) displays trace and flight-log state. The live Pilot label showed T and F10 together, then confirmed a 16-row trace. F10 saved 47 ticks. | Check readability at minimum viewport size. |
| R1-25 · Failed F10 close went unnoticed | Fixed | [Exit handling](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L5973-L6024) checks the close result, gives a path and offers Stay or Continue. Injected [footer failure](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_exit_transaction.gd#L274-L295) kept the file and Pause on Stay. Continue then opened Hangar. | Test real last-block short writes and sudden shutdown. Recovery is limited to complete packets. |
| R1-26 · Saved Workshop revision unavailable in My aircraft | Open | [Published trial admission](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/workshop/creator/published_trial.gd#L130-L133) still returns unavailable. | Validate geometry, trim, contact and field compatibility before launch. |
| R1-27 · No local two-attempt comparison | Open | [Results are stored](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/statistics/service.gd#L248-L263), while [Home history](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L1822-L1837) still limits per-vehicle summaries to airplanes. | Expose comparable local attempts with the same rules and conditions. |
| R1-28 · Reference ghost and public rooms | Decision | [Replay](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/airship/flight_log.gd#L303-L341) verifies recorded state. There is no landing ghost in the practice route. | Keep any reference pass visual-only. Defer public play until authority and disconnect rules are defined. |
| R1-29 · Update opens a page, package recovery unknown | Unverified | [Download](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L3979-L3983) still opens the release URL. [Manifest checks](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/tools/release/manifest.py#L315-L384) bind native binaries and archives. | Test a real upgrade, settings retention and rollback. |
| R1-30 · Renderer choice and advanced effects | Decision | [Aircraft shadows and Full](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/settings.gd#L32-L48) are now delivered options. Official defaults remain Off. [Engines with scene queries](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/settings.gd#L68-L77) request Full. [Frame generation](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/frame_generation.gd#L71-L79) still requires startup flags. | Preserve [renderer rollback](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_state/renderer_preference.gd#L95-L113). Record actual backend, scale, reconstruction and latency after restart. |
| R1-31 · Magnifier, foliage and emissive costs | Unverified | [Magnifier handoff](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L276-L287), [coverage cache](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/foliage_coverage.gd#L31-L44) and [emission updates](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/emissive_casters.gd#L75-L95) are present. Headless fixtures passed 91 settings, 76 light, 23 foliage and 42 emission checks. | Measure cold reads, cache hits, [engine light limits](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/light_selection.gd#L79-L87), shadow gaps and switched-off lamps on a capable build. |
| R1-32 · Companion batching speed | Unverified | [Research planner](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/research/ai-companions/planning_batch.gd#L47-L75) still restores pilots, copies traffic and waits for workers. Eleven [reporting tests](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/research/ai-companions/test_native_performance_report.py#L6-L33) passed on synthetic traces. | Compare inline, one and two workers with three companions. Verify command order and separate copy, wait and p99 costs. |
| R1-33 · Desktop release qualification | Unverified | [Tour](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/tools/godtest/catalog.py#L247-L260) generated nine cases for three aircraft over three repeats. All require native execution, none includes landing. [Separate routes](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/tools/godtest/catalog.py#L30-L47) include landing and all other families. | Test the distributed build across the matrix below. |

**Remaining release evidence.** Pair one cold run and five warm runs on Windows RTX 3090 at 1080p and 4K, M1 MacBook Air at panel resolution and 1080p, Intel Mac Compatibility at 720p and 1080p, and Linux x86-64 discrete and fallback. Include ten Home cycles, a 30-minute flight, blocked saves, radio recovery and relaunch. Track actual backend, memory, median, p95, p99, worst interval, stalls over 50 ms and the slowest supported one-second pace window. The suggested targets of 60 FPS on mainstream machines, 30 FPS on modest hardware and a 0.99–1.01 active pace ratio are proposals. Investigate repeated p99 regressions above 5%.

## Round 2

**Control recovery, Creator, sound and Home**

Compared with `9b799013`. Most of the repairs landed in [a86770e8](https://github.com/bultodepapas/OpenRCsimulator/commit/a86770e8518a24fd0880449db5715a8cdaac120b). The repeated findings from §12 appear under R1-01 to R1-03, R1-06 to R1-09 and R1-13. Those cover the Hangar, FPV save retry, vehicle Help, replay, both water contacts, the dummy renderer warning and aircraft detail. R1-22 covers touchdown grading and the wording of the debrief.

| ID and original condition | Verdict | Current evidence and quality of the change | Remaining work |
|---|---|---|---|
| R2-01 · §3 · A rejected helicopter profile let the keyboard and pad buttons control the flight | Fixed | [Profile rejection](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/helicopter_flight_session.gd#L974-L999) records loss when no valid radio exists. [Button routing](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2865-L2875) blocks flight commands. All 18 staged checks passed. Four presses left tick 0, trainer and motor unchanged. [Mode 2](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/input/rc_input.gd#L409-L414) armed only after centering and held pause. Resume restored 0.564 roll. | Verify with a physical transmitter. |
| R2-02 · §4 · P held a controller fault, but F5 allowed keyboard flight | Fixed | [Input loss opens Pause](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L575-L579). [Reset](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/flight_session.gd#L1266-L1282) preserves the reason and checks readiness independently of menu holds. All seven checks passed. P and F5 held tick 47. Menu restart and F5 after forcibly closing Pause both held tick 0 with zero roll and preserved the fault. | Retain menu and direct reload checks. |
| R2-03 · §5 · Two recovery focus assertions failed | Cleared | [The fixture](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_controller_recovery_focus.gd#L52-L93) now separates before close, on show and after return with a keyboard or second pad. All 99 checks passed, including two extra immediate on-show assertions. Resume was focused and flight stayed frozen. | Include both immediate on-show assertions in the stock suite. |
| R2-04 · §6 · A 1.20 m span became 1.80 m after reopening and changing axes | Fixed | [Reorientation](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/workshop/creator/authoring.gd#L746-L778) reapplies known width. Reopening held 1.20 m across the same axis change. Explicit metres kept scale 1 and correctly changed width from 2.40 to 3.60 m. | Keep the existing [legacy scale check](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_creator_persistence_ui.gd#L306-L312). |
| R2-05 · §6 · Partial datum and invalid span edits disappeared on save, switch or recovery | Fixed | [Draft state](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/workshop/creator/authoring.gd#L1136-L1139) and [unsubmitted edits](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/aircraft_creator.gd#L3053-L3068) now survive. Save, Ctrl+S, switching and backup retained X = 0.5 and Y = 0.25. The second draft stayed intact. Reopened `1..3` blocked Test fly, with zero flight requests. | Keep cross-draft and backup round trips in regression coverage. |
| R2-06 · §7 · A 2% resize hid the Phoenix setup needed to fly again | Fixed | [Setup remains available](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/aircraft_creator_installation.gd#L85-L95) and [recalculates at the chosen scale](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/workshop/creator/authoring.gd#L315-L348). At 1.02 scale the model reopened and compiled at 1.53 m. Cancel and missing physics preserved the draft. [235 checks](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_creator_phoenix_readers.gd#L1163-L1191) passed, including manual edits, measured inventory and class changes. | Validate flight behavior on a measured conversion. |
| R2-07 · §8 · Home blocked on two history scans | Fixed | [A worker](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/statistics/service.gd#L722-L740) [validates once](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/statistics/reducer.gd#L92-L102). The service [rejects outdated results](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/statistics/service.gd#L613-L622). With 5,000 records, median refresh returned in 0.16 ms, a Down press moved focus in 6.37 ms and correct totals appeared after 502 ms. Duplicate sequences made both cards unavailable. | Measure first usable input in a packaged build. |
| R2-08 · §9 · The lake stayed audible through both pauses and held restart | Fixed | [Helicopter startup](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/helicopter_main.gd#L124-L128) suppresses the [second audio stream](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/field.gd#L334-L336) before playback. The [lake node](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/lake/water_effects.gd#L318-L334) stayed idle. Master reached the −200 dBFS capture floor on all three holds. Both resumes restored shore and rotor sound. | Check real output devices. |
| R2-09 · §10 · A disabled second ambience player generated a 1,058,400-byte WAV | Fixed | [Fixed-wing startup](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/main.gd#L915-L918) now [chooses ownership before construction](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/field.gd#L287-L293). The trainer built zero legacy players. Standalone scenery played both sounds. Forcing the old player into a test scene still delayed removal 329–442 ms across three cold seeds. | Time immediate Back on packaged builds. |
| R2-10 · §11 · Scene lights saved an inactive setting without explaining the override | Fixed | [Ordinary launches](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/lighting/scene_light_policy.gd#L33-L45) now honor explicit choices. [The selector](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1339-L1347) shows requested and active levels before Keep. Ordinary and managed launches saved and applied 1 → 5 → 1 with 0 → 5 → 0 active floodlights. Forced level 3 kept five active and disclosed the override. | Check rendered visibility and cost at dusk. |
| R2-11 · §13 · The trainer lesson called for neutral controls and coaching | Partial | [The lesson](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L2738-L2762) held tick 0 until explicit Resume. Initial and repeat approaches showed [“Controls ready”](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/pause_menu.gd#L647-L654) with +0.7 held. After Resume the [verified gamepad](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/input/rc_input.gd#L409-L414) produced 0.564 roll. Device loss correctly interrupted the attempt. [Feedback](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/scenarios/landing_attempt.gd#L120-L129) named the propeller strike without suggesting a corrective action. | For practice, require neutral input at Ready and Retry, then use pre-contact data to suggest one correction. |

Home timing used five trials per history size under concurrent load. With 0, 100, 1,000 and 5,000 records, median time from requesting totals to keyboard focus moving was 6.35, 6.38, 6.30 and 6.37 ms. The revised probe waits for publication after “Loading…”. For the isolated audio test, the old suppression helper was removed, so the fixture explicitly disabled and stopped a standalone player.

## Round 3

**Settings, camera, weather and graphics**

The Round 3 checklist starts at `964432aa`. The focus sweep compares the same named controls at 720p and 1080p, each with 100% and 200% text. The 204 positions include repeats and disabled controls.

| ID and original condition | Verdict | Current evidence and quality of the change | Remaining work |
| --- | --- | --- | --- |
| R3-01 · §2 · D-pad reached only 22 of 204 Tab positions | Open | [The scroll container](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L314-L320) still takes focus. The replay reached 22/204 again, including 0/102 at 1080p. Two Down presses from Display reached Keep. [The existing test](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_settings_ui.gd#L179-L185) begins inside the page. | Remove the extra focus stop and compare named targets in all 24 layouts. |
| R3-02 · §3 · Help hid RC circuit and Keep | Open | [Help](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L733-L737) still sits outside the list. At 720p and 200%, the list was 0 px high and the popup opened. Keep started at y=791 in English and y=911 in Spanish. Both passed at 100%. | Bound help height, provide keyboard and controller scrolling, and assert picker and footer visibility after focus settles. |
| R3-03 · §4 · Wrapped Graphics buttons skipped Details | Open | [Graphics actions](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L530-L548) lack an explicit route. Starting directly on Meadow at 720p and 200% text, Down reached Restore defaults, then Restart. | Connect Meadow to Details and provide an Up route back from the first usable row. |
| R3-04 · §4 · Opening Details hid the focused button | Open | [The reveal](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1239-L1249) scrolls without transferring focus. After Tab then A at 720p and 200%, focus stayed on Details at y=146–217 above the list at y=290–399. Down went to Restart. | Move focus to the first usable row only when the button owned focus. Test mouse activation and fast input. |
| R3-05 · §5 · Identical Gentle saves gave different views after Z | Open | [The zoom switch](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/camera/camera_settings.gd#L80-L94) compares only the saved enable flag. At 400 m, direct Gentle versus Off → Gentle gave 50.00° vs 32.37° on the [Ugly Stik](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/main.gd#L2647-L2652) and 18.54° vs 11.60° on the [X-Cell](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/helicopter_main.gd#L338-L342). | Treat a law change as explicit zoom intent and preserve Z for unrelated edits. |
| R3-06 · §5 · Revert and Close lost manual zoom | Open | [Preview](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2383-L2396) snapshots the window. [Revert](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1622-L1634) reapplies saved values. On both aircraft, Revert re-enabled auto zoom and reset chase from 0.840896 to 1.0. Close also lost both overrides. | Snapshot live camera overrides on entry and after Keep. Restore them on discard through the shared camera interface. |
| R3-07 · §6 · Custom wind replaced newer air | Open | [The shortcut](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L1652-L1660) copies the whole weather record. Step seven overwrote 34.25 °C and 2,450 m with 22 °C and 1,500 m on disk. Computed density rose 18.19%. | Merge wind alone, retain all five current air fields, validate and verify the saved result. |
| R3-08 · §6 · Custom vanished after flight | Open | [Home reconstruction](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L952-L975) omits the [availability flag](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L501-L508). The cache survived ending a flight, but cycling ended on Calm. The uninterrupted control reached Custom. | Derive availability from the cache whenever Home is built. |
| R3-09 · §7 · Conditions described daylight during quick night | Open | [The summary](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/time_of_day_controls.gd#L670-L681) reads only the detailed draft. The [legacy branch](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/time_of_day_controls.gd#L694-L700) said Legacy daylight while Home showed Night, no moon. | Show the effective quick override on entry, then show the draft when explicitly edited. |
| R3-10 · §7 · Selecting Legacy daylight launched night | Open | [Apply](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L5173-L5197) still compares dictionaries. After an explicit [Legacy selection](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/time_of_day_controls.gd#L412-L431), Home, disk and flight retained `night_dark`. Noon worked. | Carry an explicit selection through Apply. Preserve night on cancel and untouched Apply. |
| R3-11 · §7 · Quick time cycle lost the custom location | Decision | [Each quick choice](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L1626-L1641) resets detailed lighting. After nine presses, the test site in Duitama on 12 December became the synthetic reference field at noon UTC on 20 March. | Decide whether to restore Custom or explain that quick presets replace the site. |
| R3-12 · §8 · Late Keep saved an expired mode | Open | [Keep](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1569-L1581) checks pending draws only. Borderless saved at −1, 0 and +1 ms and 56 ms late after a 15.05 s stall. Processing expiry first saved Windowed. | Check monotonic time again before saving. At or beyond expiry, revert display keys and leave audio pending. |
| R3-13 · §9 · A blocked ray-tracing test looked ready | Open | [Reasons](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/capabilities.gd#L133-L140) put pending first. [Admission](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/admission.gd#L86-L93) requires it to stand alone. Both mode descriptions promised a blocked test. Off and Keep allowed retry. | Prioritize the Off and Keep recovery instruction when an interrupted session blocks the test. |
| R3-14 · §9 · Keeping Off removed a live marker | Open | [Settings](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1586-L1592) clears the shared file independently of the [owner](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L266-L273). Off then On left the simulated session claiming a missing marker. Normal retirement cleared its ownership flag. | Identify the owning session, clear only stale markers from Settings and handle failed deletion. |
| R3-15 · §9 · Failed marker write still allowed setup | Open | [Session startup](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L213-L225) stores a boolean and continues. A blocked directory returned error 12 and no marker. Configuration still reached the headless renderer guard. | Stop before configuration when a required write fails and report a recoverable storage error. |
| R3-16 · §10 · Graphics advertised active Extra 300 EP shadows | Partial | [Flight](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L145-L160) now distinguishes the engine scene from the script path. Aircraft shadows admitted 12/13 models and 9/10 selectable aircraft with batching on or off. The Extra also failed under Full fallback. Full with simulated scene queries admitted all 13. [Graphics](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1320-L1336) still predicts generic fixed-wing eligibility. | Use the selected aircraft and actual path for eligibility. Reserve Active for confirmed ownership and verify shadow handoff on both engines. |
| R3-17 · §11 · Forward+ failure suggested Off created a controller | Cleared | Default passed 117/117 and forced Forward+ 114/116. Menu Off had one queued child, direct Off three. Controllers were null with empty admission. A one-frame wait before each case restored 116/116. [Direct](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_rt_admission.gd#L313-L319) and [menu](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_rt_admission.gd#L485-L489) assertions run before [deletion](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L220-L228). | Use fresh fixtures or wait one frame. Retain the controller, admission and child checks. |
| R3-18 · §11 · Intermittent Green Paradise launch and cancellation failures | Fixed | [Fly](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L2765-L2769) now ignores inactive Home callbacks. [The test](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_home_launch_summary.gd#L159-L187) challenges the covered screen and waits for readiness. Two fresh runs passed 113/113 each, including loading, cancellation and retry across three setups. | Keep cold-start repetitions and logs. The original intermittent failure still lacks a definitive trace. |

**Test scope for R3-17.** Two assertions in the old probe assumed only Aircraft shadows shipped and helicopters were ineligible. [Current tests](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_rt_admission.gd#L152-L172) include Full and all supported vehicle families. The counts above use those current expectations.

**Additional finding B · RT status on reuse.** Reusing one [session](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L111-L139) after a failed start and then requesting Off left zero children but retained the old Aircraft shadows request and renderer error. A fresh Off session had neither. [The test helper](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_rt_admission.gd#L402-L406) clears that record before every call. Clear it in the session at the start of each request and test reuse without the helper.

The layout probes use synthetic controller input and Godot layout coordinates. Ray-tracing tests used a simulated GPU. Every admitted fleet case then stopped at the headless renderer guard. Hardware checks remain for controller editing and help in English and Spanish, monitor changes and wake, and ray-traced shadow ownership on the Extra and a control aircraft. Run the controller sweep and saved-file assertions in CI with separate default and Forward+ checks.

## Round 4

**Workshop, flight instruments and Home**

The original queue ran from 00 through 12. R4-01 through R4-13 follow that order. The final two rows assess the tests themselves. The [initial repair](https://github.com/bultodepapas/OpenRCsimulator/commit/45229b16919ac8bceb59060559f6601e7db79280) changed nine application files. Later commits fixed edge cases in palette edits, refused resets, notice placement, and saved metadata. Reapplying the historical patches would lose some of that work.

| Original condition | Verdict | Current evidence and fix quality | Remaining work |
| --- | --- | --- | --- |
| R4-01 · Fly refused a qualified Club companion | Regressed | [Profile admission](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ai/companions/profile_loader.gd#L317-L330) rejected the current Main. Restoring only the previously qualified file let the same pilot fly with one companion. See the comparison above. | Requalify the final tree and require normal admission before merge. |
| R4-02 · Applying a recovered Step 4 altered another color | Fixed | The [palette edit](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/workshop_customization.gd#L492-L500) now writes one selected slot. [The follow-up](https://github.com/bultodepapas/OpenRCsimulator/commit/b8241f1b4dfdf59cc8831c061964f53ca15b895c) also protected the base color. A clean restore allowed Test fly. A pending one required Apply. Only Step 4 changed to `#894DA1FF` in the named build and frozen trial. | Keep the [clean and pending cases](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_workshop_recovery_ui.gd#L150-L191) and invalid-index rejection. |
| R4-03 · A canceled launch changed the next flight | Fixed | [Launch copies the registry](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L1970-L1974) and [accepts it on success](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2046-L2050). After 60% → 80% → Cancel → 60%, the original unit and +0.02 aileron trim survived. [Loading](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_flight_loading.gd#L670-L769) also passed late failure, quit and retry. | Repair the stale navigation test described below. Keep the check for live trim changes after handoff. |
| R4-04 · Hiding voltage hid three other readings | Fixed | [Each item](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/vehicles/multirotor/multirotor_hud.gd#L1132-L1163) is independent. All 16 combinations matched. With voltage off, the readout retained 12.0 A, 375 mAh, 197 W and 333 mAh/km. LAND NOW remained visible. A packless model showed no battery data. | Check real goggles and native telemetry under load. |
| R4-05 · An empty pack could be mistaken for a crash | Fixed | [Warning priority](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/vehicles/multirotor/osd_model.gd#L243-L252) placed depletion above arming refusals. At tick 468, depletion without impact displayed BATT EMPTY with arm held and released. A real crash still won the priority check. | Retain [combined warning cases](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_mr_osd.gd#L111-L124). |
| R4-06 · A fresh pad showed the previous flight | Fixed | [Successful restart](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/vehicles/multirotor/multirotor_scene.gd#L983-L1028) cleared the timer, statistics and home after armed and disarmed flights. Normal disarm kept results. [Refused replacement](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_mr_activity.gd#L667-L692) retained the active flight, statistics and home. | Repeat with a transmitter through disconnect and reconnect. |
| R4-07 · A late update covered a Home action | Fixed | [Placement](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L1595-L1606) follows the occupied panel. All 270 page states showed the notice with zero intersections with visible buttons or text fields. All 12 pointer checks reached the expected target. | Extend [the stock layout loop](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_ui_update_notice.gd#L144-L176) to all five selectable scales. Retain [the detail-width test](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_ui_update_notice.gd#L212-L260). |
| R4-08 · Removing the notice lost keyboard focus | Fixed | [Dismissal](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L2526-L2532) checks who owns focus. Withdraw, Later and Skip returned it to Fly. Removing the card while Settings had focus left it there. | Repeat with a real controller on a preview aircraft. |
| R4-09 · Home showed stale download metadata | Fixed | [Announcement](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_state/update_checker.gd#L214-L229) distinguishes replacement from a new release. For the same tag, cache, Settings and Home followed 1.50 GB → 250 MB → no package → 400 MB. [The integrated test](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_ui_update_notice.gd#L412-L459) retained Later and Skip behavior. | Keep the package removal and replacement cases. Installation and rollback remain separate under R1-29. |
| R4-10 · Volume changes reapplied graphics | Fixed | [The early return](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2508-L2531) requires an actual audio-only change. After warm-up, 600 slider assignments produced zero reconstruction calls and zero flag refreshes. A mixed 30 FPS preview reverted to the prior cap and saved volume 0.55. | Retain [explicit reapply checks](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_ui_settings_integration.gd#L94-L120). Profile on-device frame times before claiming an FPS gain. |
| R4-11 · Alternating Tips produced steady colors | Fixed | [The preset](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/workshop_customization.gd#L769-L773) offsets the two emitters by half a second. Four samples 0.5 s apart alternated gold and blue. Twin Ribbons stayed steady. The trial retained both phases. | Check motion, trail persistence and contrast on a rendered pass. |
| R4-12 · Restore kept waiting after refusal | Fixed | [The guard](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_restore.gd#L44-L49) exited 1 on the first failed check with the source reason. [Cleanup](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_restore.gd#L222-L230) completed. The admitted control passed 36 checks. | Keep both accepted and rejected routes in CI. |
| R4-13 · Manifest test read missing identity after rejection | Fixed | [Early exit](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_behavior_manifest.gd#L43-L60) reported two failed checks and exited 1. Explicit refusal mode passed eight checks on a modified copy. The accepted control passed 39. | Require separate expectations for positive and negative jobs. |

### Boundaries of the Home result

The notice sweep covered nine registered languages, 1280 × 720 and 1920 × 1080, all three pages, and [all five menu sizes](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L72). It compared clipped control rectangles with the card. The pointer probes covered English and Spanish at 720p, 100% and 200%, with the release absent, present before navigation or arriving afterwards. Only those 12 cases used actual click events.

A separate French 720p probe at 145% exhausted the Godot message queue when a bare Home was instantiated and Hangar opened, both with and without a notice. The harness stopped each run at its log-size limit. [The saved-file validator](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_state/display_preferences.gd#L666-L670) accepts 145%. The menu does not offer it. **The full AppRoot loaded the same saved locale and size and opened Hangar in both cases.** Treat this as an isolated fixture discrepancy. Preserve an AppRoot comparison if investigating it. There is no demonstrated player-facing freeze here.

## Reproduction and limits

| Source checklist | Git baseline | First-parent commits since baseline | Files changed under `app/` |
| --- | --- | ---: | ---: |
| Flight, recovery and performance | [1a9c2ea3](https://github.com/bultodepapas/OpenRCsimulator/commit/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453) with follow-up [1b04096d](https://github.com/bultodepapas/OpenRCsimulator/commit/1b04096d85eab0e5fa057baad30941e56d68cea1) | 99 | 295 |
| Input, Creator and audio | [9b799013](https://github.com/bultodepapas/OpenRCsimulator/commit/9b799013e0f00c6990315db069e6df25b2936f14) | 90 | 266 |
| Visual settings and menus | [964432aa](https://github.com/bultodepapas/OpenRCsimulator/commit/964432aa7093b2d23c1465de69060efd37f82121) | 81 | 264 |
| Workshop, instruments and Home | [476f4f8a](https://github.com/bultodepapas/OpenRCsimulator/commit/476f4f8ad3ba98135dc230ff5ac4afc9f470f912) | 61 | 248 |

These are overlapping comparisons to the same snapshot. The first row counts from the original baseline. Earlier reports and their evidence packages supplied cases to investigate. Each verdict uses current source, observed behavior or an explicit limit. Source links are pinned to the audited Git revision. A commit title alone was never sufficient to close a finding.

**Environment.** Linux x86-64, Godot `4.8.beta2.official.cafc17a19`, headless, Dummy audio, isolated user data, simulated input, and GDScript reference physics for editor flights. The standalone C++ comparison in R1-18 is separate. All 7,170 tracked non-Markdown files under `app/` were checked against the Git tree. The checkout matched 7,137 byte for byte and 33 after newline normalization. Raw file identity tests used the checkout's configured line endings. Interrupted runs and incomplete asset imports were excluded from the verdicts.

### Run the standard checks

Use a disposable checkout at the audited commit. From its root set `GODOT` to the absolute path of the editor. These are selected repository suites. The loop isolates preferences for each test, runs each even if a previous one fails and returns a nonzero exit status if any test fails. Preserve each log, including failures. Run the identity check above separately.

```bash
set -eu
: "${GODOT:?Set GODOT to the absolute path of the Godot editor}"
scratch="$(mktemp -d)"
export HOME="$scratch/home" XDG_DATA_HOME="$scratch/data"
export XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache"
mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
unset OPENRC_BEHAVIOR_EXPECT_REFUSAL
printf 'Logs in %s\n' "$scratch"
"$GODOT" --headless --audio-driver Dummy --path app --import >"$scratch/import.log" 2>&1
rc=0
for name in companions_behavior_manifest companions_profiles companions_restore \
  companions_draft_refresh flight_loading out_of_trim trim_practice_routes \
  failure_routes controller_verifier_loss creator_phoenix_readers \
  workshop_recovery_ui workshop_smoke_controls mr_osd mr_activity \
  ui_update_notice update_check ui_settings_integration home_launch_summary \
  rt_admission rt_admission_forward
do
  export HOME="$scratch/$name/home" XDG_DATA_HOME="$scratch/$name/data"
  export XDG_CONFIG_HOME="$scratch/$name/config" XDG_CACHE_HOME="$scratch/$name/cache"
  mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  set --
  script="$name"
  if [ "$name" = rt_admission_forward ]; then
    script=rt_admission
    set -- --rendering-method forward_plus
  fi
  if "$GODOT" --headless --audio-driver Dummy --path app "$@" \
    --script "res://tests/test_${script}.gd" >"$scratch/$name.log" 2>&1
  then
    printf 'PASS %s\n' "$name"
  else
    printf 'FAIL %s\n' "$name"
    rc=1
  fi
done
exit "$rc"
```

**Reading the results.** On the audited tree expect four companion failures from one invalid qualification, two Practice navigation failures and two failed assertions in the forced Forward+ suite. Treat any change in the failure reason as a new observation. The standard suites do not include the isolated controls, synthetic history, timing injections, or extended focus and notice sweeps described above. Run those as additional acceptance cases.

**What remains unproven.** GPU timings, actual ray-traced output, controller hardware, display wake and recovery, speaker output, packaged native dispatch and real installation rollback require target machines. The timings were collected on a shared host and describe the particular workload. They cannot establish an FPS gain or a hardware latency guarantee. This report changes documentation only.
