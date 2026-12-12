# Workshop · Build, fly, refine

**Proposed delivery order for AE-03, AE-08…11, AE-19/20 and AE-24/25** · 12 December 2026 · revised after independent review

[Start here · review and restart tests](../research/aircraft-editor/AE-00-R3/README.md) · [Inventory and findings](../research/aircraft-editor/AE-00-R2/README.md) · [Test cards and performance protocol](workshop-qualification.md) · [Existing AE contracts](aircraft-editor.md) · [Project priorities](../../ROADMAP.md)

A pilot paints the wing of an Ugly Stick blue, gives it bright amber tips, adds a pair of smoke trails and checks the silhouette against the trees. On the first pass the model is hard to read in a bank. Back at the bench, the pilot changes one thing and flies the same approach again. The reward is being able to see the difference and keep the better build.

**First ship a trustworthy round trip.** Keep the large model, the six familiar pages, the local Library and direct Test fly. Fix the paths that break this loop, measure and remove delays, then add creative choices. This plan sequences work within AE. It leaves the [owner boundaries](../TRACKS.md) and the [parent acceptance gates](aircraft-editor.md#3-delivery-sequence-and-acceptance-gates) in force. Milestones below are proposed review points. None confers physical validation.

| Milestone | What a pilot can do | Merge evidence | Responsible teams |
| --- | --- | --- | --- |
| M1 · Trust the draft | Paint, save, recover, try a build, understand any refusal and return without losing work | [F1–F8](workshop-qualification.md#correctness-cards) including the failing cases on the baseline | AE + UI, AS, BL, AC, SM, flight |
| M2 · Stay in control | Drag a slider, change models and browse a large library without stale values or wasted hidden work | [P1–P6](workshop-qualification.md#performance-cards), paired traces, unchanged accepted outputs | AE + UI, VQ, native owners |
| M3 · Make it mine | Paint a named region, compare two looks and check a lighting cue. Direct picking is a separate extension | [C1–C4](workshop-qualification.md#creative-and-pilot-cards), rendered evidence and input review | AE + art, FW-RGB, SM |
| M4 · Learn from a flight | Compare two local looks, try an orientation exercise and keep a favorite | [C5–C7](workshop-qualification.md#creative-and-pilot-cards), matched run records, pilot feedback and package checks | AE + FL, UI, vehicle owners |

**First change to assign.** Reproduce the two-process blue paint cases. Ship the empty-selector guard and the model-bound overlay lookup together. In [the isolated experiment](../research/aircraft-editor/AE-00-R3/README.md#what-changed-the-recommendation) the lookup alone exposed two engine errors on MoonRunner. Repeat on Jensen, a missing overlay and a second outlet with a different palette. Keep the recovery format unchanged. Use [the PR sequence](#proposed-pull-request-order) to assign the remaining work.

Start all correctness fixtures immediately. Instrumentation can accompany a repair. Ship optimizations only after M1, creative controls after M2 and optional challenges after M3. A failed optional feature stays off independently. Do not block a data-preservation repair on art or pilot testing for a later feature.

## Phase 1 · Repair the round trip

### 1.1 · Separate readable, editable and launchable data

**AE-03/08/19 · AS and BL · F1–F3.** Begin with the two [restart fixtures](../research/aircraft-editor/AE-00-R3/README.md). Promote minimal cases into the owning test suites. Keep each observed failure with the change that resolves it. The full baseline diagnostic remains opt-in.

| Boundary | Responsibility | On failure |
| --- | --- | --- |
| Read | [Store](../../app/workshop/store.gd) and [DraftStore](../../app/workshop/draft_store.gd) check size, structure, digest and committed generation. Use `Presentation.validate_stored` for stored data | Retain a bounded future profile or stale pin as unavailable. A readable primary outranks an older compatible backup. Distinguish corrupt, incomplete and unsupported records |
| Resolve | Extract the closed family dispatch from [Trial.freeze](../../app/workshop/trial.gd). Given verified family, exact base ID, descriptor, model SHA and slot proof, return the selected provider, detached bindings and typed errors. Compare declared pins where present | Reject a missing or mismatched overlay. Keep the historical X8 identity and the existing unpinned empty-legacy exception only where already accepted. No guessed substitutions |
| Edit and preview | [Draft compatibility](../../app/workshop/draft_store.gd), transfer and thumbnail preparation use that proof for a specific revision. Preview and flight use the built instance’s verified bindings for smoke, as the builder already resolves overlays | Refuse a missing mount with the affected region and a repair action. A missing optional light is a reported capability. Never attach mutable materials or scene nodes to a frozen build |
| Publish and fly | Revalidate against current sources at Save, export, freeze and launch. Apply each destination's own policy. Preserve original bytes, compiler and dependency provenance | Show a persistent recovery warning with Retry and Save a copy. Report a named save only after verified readback. Label unavailable export separately from local save |

**Restore the control, then select the value.** In [WorkshopCustomization.restore_editor_state](../../app/ui/workshop_customization.gd) validate the stored slot against the target family. A model without smoke outlets can restore an empty smoke page without selecting index 0. Reject a missing named outlet or a pending color with no target. Rebuild choices for the restored outlet before selecting its step. Refuse an unavailable step instead of clamping. Dry-run the detached panel first, then restore the live one. Any failed preflight must preserve both records and the existing editor.

**Recovery writes.** Retain fixed-wing v1. Select the evaluator twice using `Compiler.version_for(base, recipe)`, once for the immutable baseline and once for the normalized edited candidate. Verify that the baseline’s saved compiler still matches before detaching. Audit every use in `_autosave_draft`, `_bundle_record` and `_check_current_compatibility`. Use the blimp descriptor, verified presentation and a typed dependency manifest with empty `files`. Keep the fixed-wing public bundle closed to blimps. Disable Export with “This blimp can be saved locally. Sharing is unavailable.”

**Rollback constraint.** A blimp writer must use a separate versioned location outside the old reader’s recovery directory, with its own bounded local reader. Never place a new envelope beside an old backup. Scan both roots on entry. If both have drafts, present both and require an explicit choice. Leave the unselected record byte-identical. Derive one write target from the active family. Serialize destructive changes under its lock and compare the observed primary and backup identities, including absence, under that lock. An unknown primary blocks cleanup. A conflict reopens review. Do not reclaim locks by age. Ship the new reader first. Disabling the writer leaves both roots and the reader available. [F3](workshop-qualification.md#correctness-cards) requires real downgrade and re-upgrade proof.

**Trial ancestry.** A named revision may transition from generic controls to per-surface controls, measured mass or virtual size. Keep the source revision pinned. First ship an explicit “Try as a new draft” action when the validated candidate requires a different current evaluator. Create a detached candidate with no variant ID, revision 0 and empty saved display baseline. Keep source and dependency proof and validate it with the new evaluator. Preserve the working document and unsaved state through refusal or return. Only the explicit Save a copy path may publish. Retain hard refusal for an obsolete or unverifiable source. Do not silently exchange a saved pin for the latest compiler. A refused mismatch is a working safeguard. The missing feature is a safe, explicit way to try the changed draft.

### 1.2 · Tell the truth before launch

**AE-09/10/11 · UI, flight and BL · F4–F5.** Use one detached trial context for the summary, assessment and candidate. Derive it at entry and refresh after a base, field, weather, light, controller or recipe change. At launch freeze the current edit, recheck dependencies and requalify. A preview badge can never authorize a start. Compute cheap capability hints on edit. Run the real assessment once per explicit launch attempt, including retries. No solver per slider event.

- Identify vehicle, base/revision, installed landscape and field, weather source, light, start, power supply, controller and any reset to defaults. For a paused technical flight use its installed session. For the blimp show the activity's actual wind and launch mode. For pack-capable aircraft say when the trial uses fixed voltage. Reserve fuel copy for configurations with fuel.
- Show **Airborne** on MoonRunner and explain the absence of landing gear. Distinguish “Unavailable”, “Needs assessment”, “Checking” and “Ready”. A scaled aircraft can still fail the real ground solver. Offer Airborne where independently supported. The 35% Jensen runway failure between passing 10% and 50% cases rules out a general “reduce size” instruction. Leave half-power a technical qualification case until UI, host and reset support it together.
- Keep the error and the next valid action beside Test fly, including compact View. Put the short reason first, open the detailed list on demand, move focus to the repair and announce it. Example for a failed ground assessment, “The wheels could not settle at this size. Choose Airborne or review the setup.” Keep the underlying diagnostic. Restore the previous flight, audio, sky, input and focus on cancellation or rejection.
- If Home has a supported blimp selected, open its stock build. For a helicopter, truck or quad, make the destination explicit with “Open aircraft library” or its own supported editor. Keep the Home selection unchanged. Preserve the current stock vs Creator separation.

### 1.3 · Make edits and exits predictable

**AE-09/24 · UI, BL, AC and SM · F5–F8.**

| Change | Smallest implementation | Exit criterion |
| --- | --- | --- |
| Family-aware Compare | Use one metric list for summary and comparison with key, unit, precision, applicability and evidence type. Derive mass policy from the effective compiler summary. Include fin travel, buoyancy, envelope, reachable weigh-off, ballast and trim for the blimp | A 1 g change is visible, no wing-loading claim on a blimp, no percent from a zero baseline. Unsupported factors vanish even in All values |
| Honest profile transfer | Bind source revision, destination draft generation and both proofs to review. [Transfer](../../app/workshop/profile_transfer.gd) can replace whole audio and lighting dictionaries. Show old→new policies, applied entries, unfitted requests, skipped and preserved values. Re-review on either change | Missing mounts and unsupported hardware are visible, skipped fields stay intact, undo restores the whole previous profile |
| Smoke presets | Define Alternating Tips as two colors swapping every 120 ticks. Use a shared two-color step palette and a half-second phase by **role** for new applications. Preserve the selected interval while a palette remains multicolor | Two opposite colors at 0/119, reversed at 120/239, restored at 240. Pastel Cloud retains 1.1 s on 4→5 colors. Existing materialized profiles remain unchanged |
| Nested exit | Request consent from Creator, stock and any recorder before disposing a screen. Scope each decision to this exit attempt. On cancellation restore focus and both dirty contexts. Preserve explicit saves already committed | Leave Creator then cancel stock exit or trace disposal keeps the authoring session usable. A second Quit asks again. Do not infer loss from a missing screen alone |
| Unavailable controls | Distinguish unsupported hardware, stale data and pending input. Link each supported repair to the actual field or page. Give one visible Cancel path to raw edits | A failed action works with muted audio, keyboard and controller. No change disappears on page switch, history or failed import |

**Conflicting inputs.** Changing master travel intentionally resets accepted per-surface overrides. The current [factor setter](../../app/ui/workshop.gd) can also clear uncommitted per-surface text. Gate the gesture before history capture if any affected input is pending. Offer Apply or Cancel at that field and block Apply for invalid text. No-op gestures leave history untouched. Resolve pending input before Save, trial or profile replacement. Retain raw text separately for recovery. Only then consider coalescing.

**Exit transaction.** In [Workshop.request_navigation](../../app/ui/workshop.gd) collect save, discard or cancel intents for both editors. Reuse [AppRoot’s exit generation](../../app/app_root.gd) and its authorized editors. Check stock dirtiness independently because `has_unsaved_changes` includes Creator. Settle recorder and statistics vetoes before executing deferred editor discards, clearing backups, disposing screens or committing Quit. A save is durable immediately. On cancellation invalidate the attempt ID, restore focus and keep every uncommitted draft. Reject stale callbacks and duplicate window-close events. Treat this as a source risk until F6 reproduces it.

**M1 review.** Publish the before/after list by assertion name. A completed restore with an engine error is a failure. Treat the synthetic downgrade experiment as a guard against a shared directory. Keep it separate from the release test against the versioned location. Require a named save, restart, Restore into a new build, reopen, rollback and trial return. Confirm exact saved inputs and pin identities. Keep previous builds available even if a family cannot fly. Then freeze the corrected baseline for timing.

## Phase 2 · Make the bench responsive

**AE-08/09/24d · UI and VQ · P1–P6.** The following are candidates from source inspection. First measure redundant compiles and off-page comparison rebuilds. Choose subsequent work by measured waiting time, interrupted edits and memory growth. Keep a control build for each candidate. [Menu performance](menu-performance.md) owns cross-screen scheduling and [global performance](global-performance-visual-quality.md) owns flight limits.

### 2.1 · Measure the cost of one gesture

Mark input, proposal, validation, summary, scene update, first correct image and readiness for the next input. Attach a short-lived request number, family, revision and dirty domains. Count compiles, panel rebuilds, comparison cells, file opens/bytes, hash work, cache hits, scene instances, particle allocations, redrawn pixels, discarded responses and pending jobs. Separate wall time from time on the main thread. Exclude personal build names, paths and uploaded art from logs.

First compare opening an empty Library, a 120-event slider drag, a color change, a lighting edit with active smoke, a cold Corsair load, a warm model swap, idle inspection, Creator return and failed then successful Test fly. A timer ending at button release misses the first correct image. A cached launch is a separate case from a cold launch.

### 2.2 · Remove repeated work without losing an edit

Treat the existing wide-view Creator return as a regression control. [URANIO measurements](../research/menu-investigations/2026-12-12-menu-performance/uranio-workshop.json) show zero stationary child updates across 12 samples after the repair, with playback still updating. [DEVIL on RTX 3090 Compatibility](../research/menu-investigations/2026-12-12-menu-performance/windows.json) reproduced the same counts. The [paired observers](../../research/performance/menu_idle/README.md) distinguish an isolated preview from an AppRoot run with the world clock. Require a new compact or other-device failure before touching idle rendering. Do not freeze Home globally. An earlier cached Home displayed the wrong aircraft after a model switch.

| Candidate and source evidence | Proposed change | Keep or revert |
| --- | --- | --- |
| P1 · [Editor startup](../../app/ui/workshop.gd) loads and compiles a base, refreshes variants and compiles again. [Store](../../app/workshop/store.gd) validates records. Filter changes already skip the full scan but reload favorites | Count duplicate compiles first. Keep one accepted initial result. Defer the full Library scan until requested if selection and recovery allow. Snapshot favorites until refresh, mutation or disk conflict | Prove cold open and first Library together. Warm filtering reads zero files. Preserve unreadable, unavailable, stale and removable-favorite states |
| P2 · Factor updates compile on accepted changes. [Compiler](../../app/workshop/compiler.gd) validates a duplicated base. Compare rebuilds its grid even off-page | Keep raw text, constraints and focus synchronous. Coalesce drag proposals to the latest per rendered frame. Mark the previous result pending. Reuse unchanged comparison rows or build when visible. Flush exact input on release, focus commit, Save, Compare and trial | Same accepted recipe, errors and one undo per gesture. No speculative launch. Reject stale completions after Undo, page change or new source |
| P3 · [Presentation synchronization](../../app/ui/workshop.gd) configures several panels. [Preview](../../app/ui/workshop_preview.gd) already differentiates some domains, reuses a same-ID model and requests still redraws | Update the initiating panel and dependent fields. Defer hidden projections with generation checks. Paint invalidates lighting skins. Audio cannot invalidate geometry. Keep the existing idle policy and verify covered states | No loss of raw fields or focus. Same image after reveal, zero child passes after settling. Keep the existing simpler path if already idle |
| P4 · [Smoke reset](../../app/render/smoke/profile_smoke.gd) can recreate GPU emitters to clear particles. [Tests](../../app/tests/test_workshop_smoke_preview.gd) deliberately count allocations | Measure pristine vs played edits. Drop redundant resets only for a proven clean generation. Batch one committed change per frame. Keep explicit Restart, seed and motion semantics | No hidden stepping, draws or births. Retain paused puffs and resume at the correct phase. Preserve the shared 768-particle budget. Revise allocation expectations only with a stronger visual and lifecycle oracle |
| P5 · [Thumbnail](../../app/ui/workshop_thumbnail.gd) preparation freezes saved inputs. [Copied-pixel cache](../../app/workshop/thumbnail_cache.gd) already has bounds | Debounce selection before `Store.load_variant` and `Trial.freeze`, including cache hits. Keep a single generation in flight. Reuse a verified result for the same revision and dependencies. Separate cold decoding, validation, scene construction and GPU readback | Publish only the final generation with matching UUID, revision, content digest, binding identity and camera. Invalidate on rescan, delete or close. Keep text actions when previews fail. Preserve 16 entries, 4 MiB and 512 px bounds. Measure additional GPU memory separately |

### 2.3 · Decide where C++ earns its cost

**P6 · Measure Test fly end to end.** Instrument [AppRoot](../../app/app_root.gd) from accepted action through freeze, qualification, tentative detach, candidate setup and first controllable frame or restored rejection. [Qualification](../../app/workshop/start_qualification.gd) uses a reference session in the SceneTree. Its 16-second check happens after reset. It cannot interrupt an expensive solve. [Main](../../app/main.gd) currently sets up the candidate synchronously without Home’s startup checkpoint. Record both costs and `launch_trim_cache_stats()` deltas before claiming a duplicate solve.

1. **Remove duplicate work first.** Reuse one checked decoding result within a single Store read if profiles show repeated base parsing. Measure compiler base derivation and domain collection separately. Retain exact identity checks, candidate validation, negative cases and fresh checks at publication. For a slider, measure the last value even if the panel is closed before the next frame.
2. **Compare one native operation.** If mesh bounds dominate model swaps, try Godot’s transformed AABB against the eight-corner reference in preview and thumbnail. If call overhead still dominates, compare one C++ batch over detached bounds and transforms. Include conversion, allocation and return costs. Test off-center, rotated, mirrored and nonuniform instances. Reject clipping at the chosen camera. Never add a kernel dependency just to edit a color. A native math leaf for trim must pass the existing float64 solver and failure oracles.
3. **Schedule only measured stalls.** If trim is still material, reuse [LaunchTrimCache](../../app/sim/launch_trim_cache.gd), [its job](../../app/sim/launch_trim_job.gd) and [FlightSession](../../app/sim/flight_session.gd) staged setup. The cache holds two successful entries and 1 MiB of keys. Its worker currently calls the reference solver. Keep reset, scene ownership, live runway environment callbacks, rendering and UI on the owning thread. No generic worker around `qualify`.
4. **Require completion before promotion.** Before adding an await, replace the immediate `candidate.startup_error` assumption with an explicit success, refusal or cancellation handshake. Hold a unique attempt ID, editor generation, family, base and dependency proof, recipe, appearance and installed context. Keep the old world and recorder recoverable. Commit only the latest matching candidate. On exit invalidate publication rights, disconnect and drain owned jobs, release the candidate once and restore the retained world once. Test delayed error after cancellation and a second launch before the first result returns. Keep synchronous launch until those cases pass.
5. **Prove execution.** Follow [P6 and native evidence](workshop-qualification.md#native-execution-and-launch). Preserve the existing ABI, `Simulation` publication and rollback, and the reference backend. Distinguish a native stage from a tick integrated by C++. Changes to mirrored sources can invalidate installed kernel receipts.

**M2 review.** Before measuring, name the primary cost, the attributable workload and a regression guard. Require the paired median reduction to reach 5% and exceed variation under the [test protocol](workshop-qualification.md#performance-cards). A separately demonstrated correctness or lifecycle fix may ship without a speed claim. Reject hidden deferred cost on the next click. Record unchanged or failed experiments. No C++ rewrite or background queue is a milestone by itself.

## Phase 3 · Give pilots more creative control

### 3.1 · Make the aircraft the selector

**AE-09/24 · UI and art · C1.** First let players select by the existing list, preview a named swatch, hold Compare and cancel without publishing. Keep a single temporary appearance state on the visible instance. Apply it to every authored target in the selected group. One Apply creates one history entry. Cancel, focus loss or model replacement restores the accepted instance before any new preview. No autosave, stale thumbnail, flight input, or persistent profile change during audition. Add direct picking only after this path works with keyboard and controller.

Retain the [current composition](../media/ui-workshop-appearance.png). At 1080p aim for roughly three fifths of the usable width for the aircraft. Keep a stable inspector, readable build name and save state, history and a visible primary action. At enlarged text use the existing View/Edit split with a persistent result line. Keep the same framing when switching tabs unless the pilot asks to focus a part.

| Pilot action | Immediate feedback | Keyboard and controller equivalent |
| --- | --- | --- |
| Point at the wing (optional picking) | Thin outline over the exact registered surfaces and a named chip such as “Wing · both sides” | Cycle supported regions in the existing selector. Use Focus region to frame the part |
| Choose a swatch | Hold to compare the edited appearance with its previous value in one viewport, with identical scale, pose and camera. The existing 100% stock comparison cannot control for size. Show the proposed and previous swatches with names and hex | Select a named color, type a value or open the shared picker. Apply once, Cancel restores the last accepted appearance |
| Drag on empty space | Orbit. A drag crossing a surface does not select or paint it | Keep discrete views, keyboard orbit, zoom and Reset. Escape backs out of the innermost interaction |
| Change the lighting | Day, Dusk or Night inspection with the selected region retained. A badge says “Preview only” | Cycle conditions or return to the neutral reference with one action |

Resolve a pick against the visible instance, active LOD, surface and authored target IDs. Map the hit back to the accepted slot. If a shared material covers both tips, highlight both. Never imply independent sides without separate bindings. Keep the list as a complete route for occluded parts or an unsupported renderer. Do not add pick colliders to the flight model.

### 3.2 · Paint and lettering

**AE-24 · AS and UI · C1–C2.** Deliver in increasing order of data risk.

1. **One color control.** Reuse the picker and popup fitting logic. Keep the seven current named colors, Stock, recent project colors, an eyedropper for a registered color and a typed sRGB field. Accept `#RRGGBB` and opaque `#RRGGBBFF` for solid paint. Preserve the smoke alpha channel and the lighting schema. Show an opacity error instead of silently changing intent. A textured stock finish is a named reference, never a fabricated hex value.
2. **First scheme and optional follow-up.** “Club Trainer” pairs a navy body `#142C50` with amber tips `#FFB23D` and white wing `#F7F8F4`. Once Club Trainer passes C2, “Sunset” can pair a pearl body `#F6F0DD` with coral wing `#E45745` and midnight tail `#19243A`. Apply only explicitly mapped regions. Show the list of skipped parts on Twin Porter or MoonRunner. One changed application produces one undo entry. If nothing maps, disable Apply with the reason. Preserve stock texture detail, markings and the untouched material channels.
3. **Lettering.** Offer a registration preview such as `RC-27` on verified mounts, with live glyph and width feedback, high-contrast outline option and Reset. Never truncate a name or manufacture a mount. A printed number is separate from the build's name and UUID.
4. **Home paint handoff, experimental.** First show “Workshop starts from factory paint” when an alternate skin is active. Then prototype explicit “Start with this finish” for one stock material override and one Corsair GLB. Pin source type, content hash, model and slot map. Validate the exact combination for preview, thumbnail, damage, replay and exported package. Keep the current Home preference unchanged. Missing custom art requires Relink or an explicit new factory copy.
5. **Finish and decals, deferred.** Try satin film, gloss and metal only on authored materials. A decal prototype needs UV or surface anchors, angle, scale, clipping, ordering, author rights and bounded memory. Start with one local number and mirror option on a static wing. Require deformation, hinge, LOD, crash and rights evidence before broader placement or sharing. Use the existing [decal study](https://github.com/bultodepapas/OpenRCsimulator/blob/6ac2f0955aba3420d5c5d04c3e9ea1e9f7ac51f1/docs/plans/sponsor-decal-workshop.md) as design input. Keep stored solid profiles readable.

### 3.3 · Light, motion and sound

**AE-24 · FW-RGB, SM and audio · C3–C4.** Build on the existing zone editor, effects and sequence controls.

- **Light check.** Select a lamp or strip in the inspector and locate it on the model. Show requested, fitted, unavailable and reduced-by-quality states separately. Expose the mount and receiver budget behind Details. Preview one pass with steady orientation cues, then enable show effects. Keep thumbnails still. A reduced-flash option offers steady inspection without rewriting the saved show.
- **Sequence rehearsal.** Offer a lighting-only cue inspector on a detached clock with smoke stopped. Restore the original playhead on exit. Keep combined playback continuous at 240 Hz. Pair opposite strips by semantic side. Show the missing fitting before applying a copied show. Demonstrate reactive throttle, airspeed and roll/pitch using labeled synthetic inputs or a compatible recorded trace. Never write the live throttle or expose the illustrative pass as a physical result.
- **Smoke rehearsal.** Start from the nine existing presets. Filter by endpoint with a visible explanation. Distinguish source, pump request and show trail. Keep Play, Pause and Restart. A seek backwards or beyond 24 ticks can [reset particle history](../../app/render/smoke/profile_smoke.gd) even when the call succeeds. Defer arbitrary smoke seeking until a bounded reconstruction matches continuous playback in phase, lifetime, color and GPU cost. Keep old particles' birth colors. Expose quality or capacity limits near the affected control.
- **Mechanical bench, optional follow-up.** Offer a short reversible surface sweep and a servo sample if the selected model has that actuator. Show hinge and throw limits. Retract preview requires a verified gear binding. Respect mute and user level. End playback on tab change, suspend, return or close. The demo must never move a paused simulation or imply a torque improvement.

**M3 review.** A newcomer can create a recognizable build, check it from below, undo a mistake, see what is unsupported and save a copy without knowing hex notation. An experienced pilot can still type exact values and start a trial directly. Test both routes with real users.

## Phase 4 · Turn experiments into a reason to fly again

### 4.1 · A workbench for two builds

**AE-10/20/24 · FL and UI · C5.** Let pilots pin a saved revision as A, try the current draft as B and switch with one action. Keep the existing stock comparison available. Show a short list of changed parts with units, a synchronized camera, then expandable details. Separate **Appearance**, **Calculated** and **Observed in trial**. Show “No comparable run” for an unmatched setup.

- **Start small.** For the Jensen, keep size at 100% and first compare two builds with explicit elevator multipliers of 1.05 and 1.10. Both use the same evaluator. Test a generic saved baseline separately through the detached path in M1. Show the compiled throw, fly a short marked pass and return to the selected control. For the blimp, compare envelope and static trim. Explain why an unavailable hardware setting cannot change. No arbitrary speed, stability or realism stars.
- **Pin the run.** Use the frozen base, compiler, dependencies, physical and presentation identities, field, wind, seed, trim/start, initial energy, controller conditioning, timestep, backend, log version and measured interval. Store a small local note referencing the flight record. Deleting a note cannot delete a build or log. Live manual passes are observations. For a controlled comparison, declare one independent change and prove every other required field equal. Match policy and external conditions. Log derived differences in trim and state. Reject a mismatched tape, noncomparable start or undeclared change.
- **Keep evidence honest.** Use the existing [bounded experiment evaluator](../../app/workshop/experiments.gd) for explicitly supported cases and [flight logging](../FLIGHT-LOGGING.md) for replay. The current fixed-tape evaluator uses a reference session and requires solver identity. Keep the first comparison local and descriptive. Do not promise packaged native replay of a changed recipe. An identical-input replay cannot retest a pilot's reaction to a new paint job. A changed physical model needs a compatible comparison with a new identity. Stop at the first invalid result, explain the limit and keep the previous build available.

### 4.2 · Short, optional club activities

**AE-24/25 · FL and UI · C6.** Offer a dismissible “Try a build idea” entry. Launch each activity from a copy, preserving the current draft through the same navigation guard. No currency, unlock requirements, compulsory tutorials or handling bonuses. Keep personal milestones local and separate from [ordinary flight statistics](flight-statistics.md).

| Activity | What the pilot does | Completion and feedback |
| --- | --- | --- |
| Which way up? | Choose two finishes and identify bank direction during six seeded passes against sky and trees. Reuse the same poses in counterbalanced order | Show accuracy, missed orientations and median response for correct answers per finish. Offer “Edit the wing” on a miss. Small samples stay personal observations |
| Sunset circuit | Set steady left/right cues, rehearse the light sequence and fly a short dusk circuit with an obvious return point | Record completion only with a valid trial and explicit return. Ask whether orientation stayed clear. Offer a quieter or steady version. Never reward excess flashing |
| Two ribbons | Pick compatible show outlets, plan one burst and a color change, then time the display past a fixed landmark | Compare scheduled and requested onset in ticks when actually recorded. With missing events show only a visual review. Save a favorite sequence without changing the aircraft's mass |
| Match my model | Enter one sourced component mass, review the resulting CG shift and the uncertainty of the estimate, then test a copy | Mark the measurement and comparison complete after valid readback. Preserve inferred vs measured status. A valid virtual setup makes no claim about a real model |

The first playable activity is **Which way up?** on the Jensen with two supported schemes. Use prevalidated practice views or compatible recorded poses, a large stop control, reduced motion and a score-free mode. Add a favorite card with an on-demand thumbnail, a short pilot note and **Try again**. Defer the other activities until their data and rendering checks pass.

**First playable scope.** Use six poses per finish in two blocks. Hide the finish label during each decision. Reverse the presentation order across pilots, counterbalance left/right rotations and randomize the second block without consecutive repeats of a pose. Report misses and timeouts separately. A skip earns no completion. Start latency measurement at the first displayed pose, pause on focus loss, and discard interrupted samples. Offer a large stop control and a score-free route. Keep only a voluntary local result with seed, pose IDs, finish identities and display settings. Offer “Keep A”, “Keep B” and “Neither”. Choosing a favorite cannot replace a draft. No network, leaderboard or new physical parameter is required.

### 4.3 · Share the shell, preserve each vehicle

**AE-19/25 · AC, BL and vehicle owners · C7.** Reuse search, favorites, compare layout, color controls, feedback, dirty-state handling, preview camera and return behavior. Keep one owner for each domain.

| Boundary | Reuse | Owner retains |
| --- | --- | --- |
| Stock airplane | Shared bench and revision library | AE and flight own compiler, model manifest, frozen identity and field/start qualification |
| RC blimp | Same shell and named saves | BL owns skin bindings, buoyancy, wind source, trim and airborne/wheel initialization |
| Creator, ClearView and Phoenix | Transfer a verified appearance subset only after a compatibility review | AC owns source bytes, installation, donor disclosure, draft and publication approval. Keep [published flight refusal](../../app/workshop/creator/published_trial.gd) until its own gates pass |
| Helicopter | Begin with the existing paint gallery and a disclosed visual model | Rotorcraft owner qualifies rotor clearance, articulation, setup, start and logs. No airplane modifiers |
| Truck | Use [Home Vehicles → DRIVE](../../app/ui/home.gd), then the [in-activity garage](../../app/vehicles/ground/ground_scene.gd). Later try a supported body | Ground owner qualifies tire/contact, steering, suspension, damage and track comparison |
| FPV quad | Start with a capability summary and an explicit route to racing | Multirotor owner owns controller, inertia, camera, race and gates. No fixed-wing start or score |

For each family implement four questions independently. Can it **display** this look, **edit** this field, **persist** this revision and **run** this test? A positive answer in one column grants nothing in another. Keep the [attachment branch](https://github.com/bultodepapas/OpenRCsimulator/blob/6ee8857cec7ebb4cba8c8604d8b7158bca9578b5/docs/plans/workshop-aircraft-attachments.md) behind its fit and installation checks. A visible accessory needs authored transforms, camera/hinge and damage checks. A physical installation also needs mass, CG, inertia, contact, drag or power effects when applicable, plus new compilation and replay proof.

**M4 review.** Run a complete novice and expert journey on packaged builds. A trial must remain possible without saving, scoring, sharing or network access. Keep direct flight and Pause return as short as before. Close only the tested families and devices. The parent AE-25 twenty-airframe goal stays open.

## Proposed pull request order

| PR | Deliver one reviewable change | Ready when |
| --- | --- | --- |
| 1 | Guard empty and mismatched palettes, then repair overlay recovery. Validate both changes together | F1 overlay, Jensen and no-outlet cases. No engine errors. Stale and missing pins stay unavailable |
| 2 | Reuse verified bindings in smoke preview and flight | F2 with Jensen, 6S, a fabricated MoonRunner outlet and disabled smoke |
| 3a → 3b | Ship blimp local read and conflict handling, then enable its isolated writer | Remaining F1 structural, cross-family and full-fleet checks plus F3, downgrade and interrupted-write evidence. Switch off the writer independently |
| 4a → 4b | Correct summary and refusal feedback. Separately support explicit detached trials across compiler changes | F4 including the ancestry payload without A/B UI, F7 refusal checks. Never weaken saved pin checks |
| 5 | Defer nested disposal through the final exit decision | F6 including recorder cancellation, failed save and double Quit |
| 6a → 6b → 6c | Protect pending inputs and correct family metrics. Review transfer labels and preset behavior independently | F5, F7 raw buffers and input, F8. Review all F1–F8 at M1 |
| 7 | Capture P1–P6 controls, then one measured change per follow-up | M2 report per workload. Revert a losing candidate. A new worker or C++ port is optional |
| 8a → 8b | Named color audition, undo and camera-locked comparison, then one mapped scheme | C1 list path and C2 stock path. No new persistence format |
| 9 | Lighting cue inspection and supported smoke controls | C3 and C4 core. Review M3. Keep optional servo demo separate |
| 10 | Pin two looks and inspect their differences. Add the same-evaluator flight comparison separately | C5 on stock Jensen. Preserve direct Test fly and previous documents |
| 11 | Pilot the local orientation activity behind its own enable switch | C6, formative tasks and M4 review. Remove the entry on failure |
| 12+ | Admit each additional vehicle route or asset extension separately | C7 per family. Picking, alternative GLB, decals, servo audition and smoke seeking each require their own applicable card before exposure |

Each arrow denotes a separate review. Dependencies run forward within a row. Inside M1, 2–6 may proceed independently after the relevant negative fixture exists. Do not wait for M1 sign-off to release a verified recovery fix. Keep source regeneration, migration and UI changes reviewable separately. A local milestone never closes the parent AE-19 or AE-25 qualification.
