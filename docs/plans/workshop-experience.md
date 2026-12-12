# Workshop · Build, fly, refine

**Proposed delivery order for AE-03, AE-08…11, AE-19/20 and AE-24/25** · 11 December 2026

[Inventory and findings](../research/aircraft-editor/AE-00-R2/README.md) · [Test cards and performance protocol](workshop-qualification.md) · [Existing AE contracts](aircraft-editor.md) · [Project priorities](../../ROADMAP.md)

A pilot paints the wing of an Ugly Stick blue, gives it bright amber tips, adds a pair of smoke trails and checks the silhouette against the trees. On the first pass the model is hard to read in a bank. Back at the bench, the pilot changes one thing and flies the same approach again. The reward is being able to see the difference and keep the better build.

**First ship a trustworthy round trip.** Keep the large model, the six familiar pages, the local Library and direct Test fly. Fix the paths that break this loop, measure and remove delays, then add creative choices. This plan sequences work within AE. It leaves the [owner boundaries](../TRACKS.md) and the [parent acceptance gates](aircraft-editor.md#3-delivery-sequence-and-acceptance-gates) in force. Milestones below are proposed review points. None confers physical validation.

| Milestone | What a pilot can do | Merge evidence | Responsible teams |
| --- | --- | --- | --- |
| M1 · Trust the draft | Paint, save, recover, try a build, understand any refusal and return without losing work | [F1–F8](workshop-qualification.md#correctness-cards) including the failing cases on the baseline | AE + UI, AS, BL, AC, SM, flight |
| M2 · Stay in control | Drag a slider, change models and browse a large library without stale values or wasted hidden work | [P1–P5](workshop-qualification.md#performance-cards), paired traces, unchanged accepted outputs | AE + UI, VQ, native owners |
| M3 · Make it mine | Paint directly on a supported region, audition a light sequence and inspect the result at flight distance | [C1–C4](workshop-qualification.md#creative-and-pilot-cards), rendered evidence and input review | AE + art, FW-RGB, SM |
| M4 · Learn from a flight | Save two versions, try the same challenge, keep the evidence and choose a favorite | [C5–C7](workshop-qualification.md#creative-and-pilot-cards), matched run records, pilot feedback and package checks | AE + FL, UI, vehicle owners |

Start all correctness fixtures immediately. Instrumentation can accompany a repair. Ship optimizations only after M1, creative controls after M2 and optional challenges after M3. A failed optional feature stays off independently. Do not block a data-preservation repair on art or pilot testing for a later feature.

## Phase 1 · Repair the round trip

### 1.1 · Use one definition of a compatible build

**AE-03/08/19 · AS and BL · F1–F3.** First commit the minimal red cases from [AE-00-R2](../research/aircraft-editor/AE-00-R2/README.md). Make the same tests pass at the boundary that failed. Cover a normal Jensen, Electric 6S, MoonRunner, the blimp and a historical record before changing all consumers.

1. **Resolve by family once per operation.** Extract the closed dispatch already used in `trial.gd` and `store.gd`. Feed it validated base type, exact base ID, visual family, verified model SHA and expected slot SHA when pinned. Use the stock companion, verified overlay or airship provider. Keep the historical X8 identity when reopening its records. Reject ambiguous, absent and mismatched providers with a typed reason. A missing overlay must never fall back to Jensen or the legacy registry.
2. **Keep the proof attached.** Validate the presentation against that result at Save, readback, recovery, profile copy, thumbnail, freeze and bundle admission. Preview and flight should consume the built instance's checked bindings after matching family, model and slot hashes. Eliminate the second base-only smoke lookup. Recheck on a changed source or reopen. Never attach UI nodes or mutable materials to the frozen trial. Retain the negative directory and tamper cases in [the overlay tests](../../app/tests/test_moonrunner_overlay.gd).
3. **Protect recovery separately from sharing.** Compare the loaded recipe with its original family compiler using `Compiler.version_for(base, recipe)`. Bind the edited snapshot to the effective evaluator. For blimps, either add a tagged local recovery codec or extract a shared bounded record validator with a family adapter. Preserve v1 fixed-wing readers, names, raw invalid buffers, dependency proof, digest conflicts, backup and lock behavior. Never relax the public bundle reader to make local recovery work. Until a portable blimp contract passes AE-19, disable Export with “This blimp can be saved locally. Sharing is unavailable.”
4. **Handle failures where pilots can act.** If autosave fails, keep a persistent recovery warning with Retry and Save a copy. A successful named save must identify its verified revision. A stale recovery stays readable with the conflict reason and explicit choices. Reopen a restored build under a new identity. Never overwrite its source or discard a last good backup on failed validation.

**Rollout.** Land fixed-wing resolution and smoke first, then airship recovery. Keep old bytes readable before enabling a new writer. Rollback disables the new writer and preserves all stored versions. Convert source-text tests that count resolver calls to behavior tests before removing those calls.

### 1.2 · Tell the truth before launch

**AE-09/10/11 · UI, flight and BL · F4–F5.** Use one detached trial context for the summary, assessment and candidate. Derive it at entry and refresh after a base, field, weather, light, controller or recipe change. At launch freeze the current edit, recheck dependencies and requalify. A preview badge can never authorize a start.

- Identify vehicle, base/revision, installed landscape and field, weather source, light, start, power supply, controller and any reset to defaults. For a paused technical flight use its installed session. For the blimp show the activity's actual wind and launch mode. For pack-capable aircraft say when the trial uses fixed voltage. Reserve fuel copy for configurations with fuel.
- Show **Airborne** on MoonRunner and explain the absence of landing gear. Distinguish “Unavailable”, “Needs assessment”, “Checking” and “Ready”. A scaled aircraft can still fail the real ground solver. Keep Airborne available for explicit selection. Leave half-power a technical qualification case until UI, host and reset support it together.
- Keep the error and the next valid action beside Test fly, including compact View. Put the short reason first, open the detailed list on demand, move focus to the repair and announce it. Example for a failed ground assessment, “The wheels could not settle at this size. Try Airborne or reduce size.” Keep the underlying diagnostic. Restore the previous flight, audio, sky, input and focus on cancellation or rejection.
- If Home has a supported blimp selected, open its stock build. For a helicopter, truck or quad, make the destination explicit with “Open aircraft library” or its own supported editor. Keep the Home selection unchanged. Preserve the current stock vs Creator separation.

### 1.3 · Make edits and exits predictable

**AE-09/24 · UI, BL, AC and SM · F5–F8.**

| Change | Smallest implementation | Exit criterion |
| --- | --- | --- |
| Family-aware Compare | Use one metric list for summary and comparison with key, unit, precision, applicability and evidence type. Derive mass policy from the effective compiler summary. Include fin travel, buoyancy, envelope, reachable weigh-off, ballast and trim for the blimp | A 1 g change is visible, no wing-loading claim on a blimp, no percent from a zero baseline. Unsupported factors vanish even in All values |
| Honest profile transfer | Name mechanical audio, light zones and skipped source policies in the review. Show enabled/available counts and old→new values, then recheck target identity on Apply | Missing mounts and unsupported hardware are visible, skipped fields stay intact, undo restores the whole previous profile |
| Smoke presets | Define Alternating Tips as two colors swapping every 120 ticks. Use a shared two-color step palette and a half-second phase by **role** for new applications. Preserve the selected interval while a palette remains multicolor | Two opposite colors at 0/119, reversed at 120/239, restored at 240. Pastel Cloud retains 1.1 s on 4→5 colors. Existing materialized profiles remain unchanged |
| Nested exit | Request consent from Creator, stock and any recorder before disposing a screen. Scope each decision to this exit attempt. On cancellation restore focus and both dirty contexts. Preserve explicit saves already committed | Leave Creator then cancel stock exit or trace disposal keeps the authoring session usable. A second Quit asks again. Do not infer loss from a missing screen alone |
| Unavailable controls | Distinguish unsupported hardware, stale data and pending input. Link each supported repair to the actual field or page. Give one visible Cancel path to raw edits | A failed action works with muted audio, keyboard and controller. No change disappears on page switch, history or failed import |

**M1 review.** Publish the before/after failure list. Require a named save, restart, Restore into a new build, reopen, rollback and trial return. Confirm exact saved inputs and pin identities. Keep previous builds available even if a family cannot fly. Then freeze the corrected baseline for timing.

## Phase 2 · Make the bench responsive

**AE-08/09/24d · UI and VQ · P1–P5.** The following are candidates from source inspection. Choose implementation order by measured waiting time, interrupted edits and memory growth. Keep a control build for each candidate. [Menu performance](menu-performance.md) owns cross-screen scheduling and [global performance](global-performance-visual-quality.md) owns flight limits.

### 2.1 · Measure the cost of one gesture

Mark input, proposal, validation, summary, scene update, first correct image and readiness for the next input. Attach a short-lived request number, family, revision and dirty domains. Count compiles, panel rebuilds, comparison cells, file opens/bytes, hash work, cache hits, scene instances, particle allocations, redrawn pixels, discarded responses and pending jobs. Separate wall time from time on the main thread. Exclude personal build names, paths and uploaded art from logs.

First compare opening an empty Library, a 120-event slider drag, a color change, a lighting edit with active smoke, a cold Corsair load, a warm model swap, idle inspection, Creator return and failed then successful Test fly. A timer ending at button release misses the first correct image. A cached launch is a separate case from a cold launch.

### 2.2 · Remove repeated work without losing an edit

Treat the existing wide-view Creator return as a regression control. [URANIO measurements](../research/menu-investigations/2026-12-12-menu-performance/uranio-workshop.json) show zero stationary child updates across 12 samples after the repair, with playback still updating. Measure the compact and other-device cases before touching that code.

| Candidate and source evidence | Proposed change | Keep or revert |
| --- | --- | --- |
| P1 · [Editor startup](../../app/ui/workshop.gd) loads and compiles a base, refreshes variants and compiles again. [Store](../../app/workshop/store.gd) validates records. Filter changes already skip the full scan but reload favorites | Count duplicate compiles first. Keep one accepted initial result. Defer the full Library scan until requested if selection and recovery allow. Snapshot favorites until refresh, mutation or disk conflict | Prove cold open and first Library together. Warm filtering reads zero files. Preserve unreadable, unavailable, stale and removable-favorite states |
| P2 · Factor updates compile on accepted changes. [Compiler](../../app/workshop/compiler.gd) validates a duplicated base. Compare rebuilds its grid even off-page | Keep raw text, constraints and focus synchronous. Coalesce drag proposals to the latest per rendered frame. Mark the previous result pending. Reuse unchanged comparison rows or build when visible. Flush exact input on release, focus commit, Save, Compare and trial | Same accepted recipe, errors and one undo per gesture. No speculative launch. Reject stale completions after Undo, page change or new source |
| P3 · [Presentation synchronization](../../app/ui/workshop.gd) configures several panels. [Preview](../../app/ui/workshop_preview.gd) already differentiates some domains, reuses a same-ID model and requests still redraws | Update the initiating panel and dependent fields. Defer hidden projections with generation checks. Paint invalidates lighting skins. Audio cannot invalidate geometry. Keep the existing idle policy and verify covered states | No loss of raw fields or focus. Same image after reveal, zero child passes after settling. Keep the existing simpler path if already idle |
| P4 · [Smoke reset](../../app/render/smoke/profile_smoke.gd) can recreate GPU emitters to clear particles. [Tests](../../app/tests/test_workshop_smoke_preview.gd) deliberately count allocations | Measure pristine vs played edits. Drop redundant resets only for a proven clean generation. Batch one committed change per frame. Keep explicit Restart, seed and motion semantics | No hidden stepping, draws or births. Retain paused puffs and resume at the correct phase. Preserve the shared 768-particle budget. Revise allocation expectations only with a stronger visual and lifecycle oracle |
| P5 · [Thumbnail](../../app/ui/workshop_thumbnail.gd) preparation freezes saved inputs. [Copied-pixel cache](../../app/workshop/thumbnail_cache.gd) already has bounds | Debounce rapid selection before readback. Keep a single generation in flight. Reuse a verified result for the same revision and dependencies. Separate cold decoding, validation, scene construction and GPU readback | Only the final selected ID can publish. Keep text actions when previews fail. Preserve 16 entries, 4 MiB and 512 px bounds. Measure additional GPU memory separately |

### 2.3 · Keep ownership explicit

Start with fewer calls. When profiling still shows an expensive pure operation, compare a detached worker against a small native implementation for model analysis, stable hit maps or image processing. Include copies and thread synchronization in the result. Reuse the qualified C++ path for simulation. Keep the UI, scene tree and render publication on the main thread. Keep the reference path for parity and unsupported hosts.

- A request carries document generation, exact base and dependency hashes, recipe and presentation identities, plus the relevant field, weather or view inputs. A newer edit cancels its right to publish. On close, disconnect callbacks and drain owned work.
- Keep immutable imported resources shared. Duplicate the material or surface being edited. No global cache of mutable draft nodes. Evict by retained bytes as well as count. Revalidate a revision before destructive actions and a source before launch.
- Preserve binding and source proof. Some presentation scripts participate in generated hashes. Inspect the actual manifest dependencies and rerun the generators before assuming a refactor is identity-neutral. Use AS-owned regeneration and an explicit old-record migration test for changed hashes.

**M2 review.** Keep a patch only when it improves the affected whole workload beyond run variation by at least 5% or removes a named reproducible hitch or memory defect. Reject hidden deferred cost on the next click. Record unchanged or failed experiments. No C++ rewrite or background queue is a milestone by itself.

## Phase 3 · Give pilots more creative control

### 3.1 · Make the aircraft the selector

**AE-09/24 · UI and art · C1.** Retain the [current composition](../media/ui-workshop-appearance.png). At 1080p aim for roughly three fifths of the usable width for the aircraft. Keep a stable inspector, readable build name and save state, history and a visible primary action. At enlarged text use the existing View/Edit split with a persistent result line. Keep the same framing when switching tabs unless the pilot asks to focus a part.

| Pilot action | Immediate feedback | Keyboard and controller equivalent |
| --- | --- | --- |
| Point at the wing | Thin outline over the exact registered surfaces and a named chip such as “Wing · both sides” | Cycle supported regions in the existing selector. Use Focus region to frame the part |
| Choose a swatch | A temporary before/after split or hold-to-compare from the same camera. Show the proposed and previous swatches with names and hex | Select a named color, type a value or open the shared picker. Apply once, Cancel restores the last accepted appearance |
| Drag on empty space | Orbit. A drag crossing a surface does not select or paint it | Keep discrete views, keyboard orbit, zoom and Reset. Escape backs out of the innermost interaction |
| Change the lighting | Day, Dusk or Night inspection with the selected region retained. A badge says “Preview only” | Cycle conditions or return to the neutral reference with one action |

Resolve a pick against the visible instance, active LOD, surface and authored target IDs. Map the hit back to the accepted slot. If a shared material covers both tips, highlight both. Never imply independent sides without separate bindings. Keep the list as a complete route for occluded parts or an unsupported renderer. Do not add pick colliders to the flight model.

### 3.2 · Paint and lettering

**AE-24 · AS and UI · C1–C2.** Deliver in increasing order of data risk.

1. **One color control.** Reuse the picker and popup fitting logic. Keep the seven current named colors, Stock, recent project colors, an eyedropper for a registered color and a typed sRGB field. Accept `#RRGGBB` and opaque `#RRGGBBFF` for solid paint. Preserve the smoke alpha channel and the lighting schema. Show an opacity error instead of silently changing intent. A textured stock finish is a named reference, never a fabricated hex value.
2. **Two starter schemes.** “Club Trainer” pairs a navy body `#142C50` with amber tips `#FFB23D` and white wing `#F7F8F4`. “Sunset” pairs a pearl body `#F6F0DD` with coral wing `#E45745` and midnight tail `#19243A`. Apply only explicitly mapped regions. Show the list of skipped parts on Twin Porter or MoonRunner. One acceptance produces one undo entry. Preserve stock texture detail, markings and the untouched material channels.
3. **Lettering.** Offer a registration preview such as `RC-27` on verified mounts, with live glyph and width feedback, high-contrast outline option and Reset. Never truncate a name or manufacture a mount. A printed number is separate from the build's name and UUID.
4. **Home paint handoff.** First show “Workshop starts from factory paint” when an alternate skin is active. Then prototype explicit “Start with this finish” for one stock material override and one Corsair GLB. Pin source type, content hash, model and slot map. Validate the exact combination for preview, thumbnail, damage, replay and exported package. Keep the current Home preference unchanged. Missing custom art requires Relink or an explicit new factory copy.
5. **Finish and decals.** Try satin film, gloss and metal only on authored materials. A decal prototype needs UV or surface anchors, angle, scale, clipping, ordering, author rights and bounded memory. Start with one local number and mirror option on a static wing. Require deformation, hinge, LOD, crash and rights evidence before broader placement or sharing. Use the existing [decal study](https://github.com/bultodepapas/OpenRCsimulator/blob/6ac2f0955aba3420d5c5d04c3e9ea1e9f7ac51f1/docs/plans/sponsor-decal-workshop.md) as design input. Keep stored solid profiles readable.

### 3.3 · Light, motion and sound

**AE-24 · FW-RGB, SM and audio · C3–C4.** Build on the existing zone editor, effects and sequence controls.

- **Light check.** Select a lamp or strip in the inspector and locate it on the model. Show requested, fitted, unavailable and reduced-by-quality states separately. Expose the mount and receiver budget behind Details. Preview one pass with steady orientation cues, then enable show effects. Keep thumbnails still. A reduced-flash option offers steady inspection without rewriting the saved show.
- **Sequence rehearsal.** Add playhead scrubbing and one-cue looping on the isolated 240 Hz clock. Pair opposite strips by semantic side. Show the missing fitting before applying a copied show. Demonstrate reactive throttle, airspeed and roll/pitch using labeled synthetic inputs or a compatible recorded trace. Never write the live throttle or expose the illustrative pass as a physical result.
- **Smoke rehearsal.** Start from the nine existing presets. Filter by endpoint with a visible explanation. Distinguish source, pump request and show trail. Add hold-to-preview and extend the existing shared lights-and-smoke playhead with scrubbing through bounded deterministic reconstruction. Keep old particles' birth colors. Expose quality or capacity limits near the affected control.
- **Mechanical bench.** Offer a short reversible surface sweep and a servo sample if the selected model has that actuator. Show hinge and throw limits. Retract preview requires a verified gear binding. Respect mute and user level. End playback on tab change, suspend, return or close. The demo must never move a paused simulation or imply a torque improvement.

**M3 review.** A newcomer can create a recognizable build, check it from below, undo a mistake, see what is unsupported and save a copy without knowing hex notation. An experienced pilot can still type exact values and start a trial directly. Test both routes with real users.

## Phase 4 · Turn experiments into a reason to fly again

### 4.1 · A workbench for two builds

**AE-10/20/24 · FL and UI · C5.** Let pilots pin a saved revision as A, try the current draft as B and switch with one action. Keep the existing stock comparison available. Show a short list of changed parts with units, a synchronized camera, then expandable details. Separate **Appearance**, **Calculated** and **Observed in trial**. Show “No comparable run” for an unmatched setup.

- **Start small.** For the Jensen, compare the same 100% aircraft at two allowed elevator travels. Show the compiled throw, fly a short marked pass and return to the selected control. For the blimp, compare envelope and static trim. Explain why an unavailable hardware setting cannot change. No arbitrary speed, stability or realism stars.
- **Pin the run.** Use the frozen base, compiler, dependencies, physical and presentation identities, field, wind, seed, trim/start, initial energy, controller conditioning, timestep, backend, log version and measured interval. Store a small local note referencing the flight record. Deleting a note cannot delete a build or log. Live manual passes are observations. Only matched starts and compatible command tapes can support a controlled response comparison.
- **Keep evidence honest.** Use the existing [bounded experiment evaluator](../../app/workshop/experiments.gd) for explicitly supported cases and [flight logging](../FLIGHT-LOGGING.md) for replay. An identical-input replay cannot retest a pilot's reaction to a new paint job. A changed physical model needs a compatible comparison with a new identity. Stop at the first invalid result, explain the limit and keep the previous build available.

### 4.2 · Short, optional club activities

**AE-24/25 · FL and UI · C6.** Offer a dismissible “Try a build idea” entry. Launch each activity from a copy, preserving the current draft through the same navigation guard. No currency, unlock requirements, compulsory tutorials or handling bonuses. Keep personal milestones local and separate from [ordinary flight statistics](flight-statistics.md).

| Activity | What the pilot does | Completion and feedback |
| --- | --- | --- |
| Which way up? | Choose two finishes and identify bank direction during six seeded passes against sky and trees. Reuse the same poses in counterbalanced order | Show accuracy, missed orientations and median response for correct answers per finish. Offer “Edit the wing” on a miss. Small samples stay personal observations |
| Sunset circuit | Set steady left/right cues, rehearse the light sequence and fly a short dusk circuit with an obvious return point | Record completion only with a valid trial and explicit return. Ask whether orientation stayed clear. Offer a quieter or steady version. Never reward excess flashing |
| Two ribbons | Pick compatible show outlets, plan one burst and a color change, then time the display past a fixed landmark | Compare scheduled and requested onset in ticks when actually recorded. With missing events show only a visual review. Save a favorite sequence without changing the aircraft's mass |
| Match my model | Enter one sourced component mass, review the resulting CG shift and the uncertainty of the estimate, then test a copy | Mark the measurement and comparison complete after valid readback. Preserve inferred vs measured status. A valid virtual setup makes no claim about a real model |

The first playable activity is **Which way up?** on the Jensen with two supported schemes. Use prevalidated practice views or compatible recorded poses, a large stop control, reduced motion and a score-free mode. Add a favorite card with an on-demand thumbnail, a short pilot note and **Try again**. Unlock the other activities for development only when their data and rendering checks pass.

### 4.3 · Share the shell, preserve each vehicle

**AE-19/25 · AC, BL and vehicle owners · C7.** Reuse search, favorites, compare layout, color controls, feedback, dirty-state handling, preview camera and return behavior. Keep one owner for each domain.

| Boundary | Reuse | Owner retains |
| --- | --- | --- |
| Stock airplane | Shared bench and revision library | AE and flight own compiler, model manifest, frozen identity and field/start qualification |
| RC blimp | Same shell and named saves | BL owns skin bindings, buoyancy, wind source, trim and airborne/wheel initialization |
| Creator, ClearView and Phoenix | Transfer a verified appearance subset only after a compatibility review | AC owns source bytes, installation, donor disclosure, draft and publication approval. Keep [published flight refusal](../../app/workshop/creator/published_trial.gd) until its own gates pass |
| Helicopter | Begin with the existing paint gallery and a disclosed visual model | Rotorcraft owner qualifies rotor clearance, articulation, setup, start and logs. No airplane modifiers |
| Truck | Link to the existing garage. Later try the same color control on a supported body | Ground owner qualifies tire/contact, steering, suspension, damage and track comparison |
| FPV quad | Start with a capability summary and an explicit route to racing | Multirotor owner owns controller, inertia, camera, race and gates. No fixed-wing start or score |

For each family implement four questions independently. Can it **display** this look, **edit** this field, **persist** this revision and **run** this test? A positive answer in one column grants nothing in another. Keep the [attachment branch](https://github.com/bultodepapas/OpenRCsimulator/blob/6ee8857cec7ebb4cba8c8604d8b7158bca9578b5/docs/plans/workshop-aircraft-attachments.md) behind its fit and installation checks. A visible accessory needs authored transforms, camera/hinge and damage checks. A physical installation also needs mass, CG, inertia, contact, drag or power effects when applicable, plus new compilation and replay proof.

**M4 review.** Run a complete novice and expert journey on packaged builds. A trial must remain possible without saving, scoring, sharing or network access. Keep direct flight and Pause return as short as before. Close only the tested families and devices. The parent AE-25 twenty-airframe goal stays open.

## Proposed pull request order

| PR | Deliver one reviewable change | Ready when |
| --- | --- | --- |
| 1 | Convert the Electric 6S and MoonRunner failures to stable test cases and route the verified bindings through recovery, smoke preview and flight | Fixed-wing F1 and F2 pass plus negative overlay checks |
| 2 | Add family-correct local blimp recovery, accurate unavailable actions and backup tests | Blimp F1 and F3 pass on fresh and already-saved drafts |
| 3 | Show real trial conditions, preserve compact rejection feedback and cover nested exits | F4 and F6 pass with refused and permitted starts |
| 4 | Repair metric precision, comparison, transfer labels and smoke timing | F5, F7 and F8 pass. M1 review |
| 5 | Collect matched traces and submit one measured change at a time | P1–P5 reviewed. M2 review |
| 6 | Deliver the accessible picker and camera-locked comparison, then one mapped scheme | C1–C2 pass. Old builds load unchanged |
| 7 | Deliver lighting and smoke rehearsal, then optional sound audition | C3–C4 pass. M3 review |
| 8 | Ship one local A/B task with retry and no rewards affecting physics | C5–C6 pass with actual pilots |
| 9 | Admit one additional route at a time, retain refusals and validate packaged returns | C7 and M4 review per family |

Use separate commits for source generation, user-facing changes and migrations when they can be reviewed independently. An unsuccessful pilot feature can be disabled while retaining the underlying fixes, readable records and evidence.
