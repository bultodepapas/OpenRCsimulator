# Menu performance with the aircraft in view

**Start with the [external review](../research/menu-investigations/2026-12-10-external-review.md) and the resolution test.** It takes no GPU capture, has a reproducible failure and protects preview quality. In parallel, capture the cost of the actual Home view. Use those results to decide whether to change 3D rendering or the loading path.

UI-34c / DT-11a · UI-FS · VQ-07h I2 · Proposed work against [OpenRC 330d3a6](https://github.com/bultodepapas/OpenRCsimulator/commit/330d3a6816db0d54f6eb77fe35c2cac57c2be7ed). The [roadmap](../../ROADMAP.md) sets project priorities. [Menu design](menu-redesign.md), [launch semantics](home-to-flight-loading.md) and [loading responsiveness](loading-screen-responsiveness.md) retain their existing contracts. This plan orders small changes for review. It includes research tools only.

| If the symptom is… | Start here | Evidence to bring back |
| --- | --- | --- |
| Aircraft looks softer after Help or Alt-Tab | [1A and 1B](#phase-1--protect-aircraft-quality) | Scale before and after, same-size Workshop pass count |
| Warm, noisy or busy computer at rest | [0B](#phase-0--establish-the-baseline), then [2](#phase-2--remove-hidden-and-repeated-work) or [3](#phase-3--reuse-the-settled-view) | CPU / GPU work per second by layer and first input latency |
| Slow Hangar, Settings or Statistics | [2A–2E](#phase-2--remove-hidden-and-repeated-work) | Query, formatting and row counts, visible interaction times |
| Slow Fly, Cancel or Return | [4](#phase-4--shorten-the-measured-transition) and [native setup](menu-native-loading.md) | First and repeat timings, exact backend and dominant span |
| Paused flight remains expensive | [5](#phase-5--reduce-covered-pause-work) | Frozen tick, presentation and controller recovery |
| Candidate ready for review | [Test recipes and handoff](menu-performance-tests.md) | Matched runs, failures, images, evidence and revert point |

### Scope and ownership

- Keep the actual aircraft, current livery, framing, runway contact, shadows, sky and scenery. Preserve all controls, translations, hints and sounds. No new player setting is needed for the first experiments.
- Home already uses a [fixed clock](../../app/ui/home_scene.gd#L1-L36). It has no running flight. Pause retains one. A panel covering Home can leave 3D visible. Treat these as separate states. Preserve the fixed 240 Hz clock, accepted shader time, native selection and [runtime boundaries](../STACK.md#godot-runtime-boundaries).
- UI owns controls and visibility. Rendering owns cameras, quality and frame lifetime. AppRoot owns navigation and transition commitments. Session and kernel owners review any change touching native configuration. Keep scene-tree work on the main thread. Give a worker only detached data and a bounded lifetime.
- One hypothesis per review. A team can ship a verified fix without finishing later experiments. Keep captures, new instrumentation and candidate changes separable. Revert the individual change if its checks fail.

## Phase 0 — Establish the baseline

**0A · Test owner.** Freeze the workload and decision metric before collecting results. Run [the offline reader and test recipes](menu-performance-tests.md). Use the same source, imports, user profile seed, driver, display mode, cap, power state and cache treatment across roles except for the candidate change. Confirm actual backend in flight. Record both the initial Home and a warm return. Production preparation uses `scene_trim` after 350 ms, subject to eligibility. Record immediate Fly separately from a settled 5 s dwell.

**0B · UI and renderer owners.** Split Home into 30 s idle, 30 s of UI-only input, aircraft/paint changes, Help over Home, Workshop still, Workshop playback and minimized/restore. Measure CPU main/worker work, GPU busy time and power when available, 3D passes by target, presented frames, memory, first response and largest gap. Repeat Settings over Pause. Use [the capture matrix](menu-performance-tests.md#rendered-home-and-fly) to avoid attributing a standalone screenshot to AppRoot.

**0C · Choose one branch of work.** Main-thread formatting or copying points to phase 2. Repeated 3D passes dominating an unchanged view point to phase 3. A long worker wait, checkpoint or first-draw gap belongs to phase 4. If the GPU is mostly idle and wake latency is good, leave the graphics path intact. Missing attribution calls for a narrower capture.

## Phase 1 — Protect aircraft quality

### 1A. Finish interrupted resolution decisions

VQ-07h I2 owns this change. Run the [strict probe](menu-performance-tests.md#scale-regression) against the parent first. The initial two-line proposal solves the interrupted trial but fails five of six external-writer cases. The [review](../research/menu-investigations/2026-12-10-external-review.md#resolution-experiment) gives the measurements. Keep the following two edits together in the next experiment.

1. Remove [the early ownership check](../../app/render/home_render_budget.gd#L83-L86). Keep the existing covered and idle returns. Immediately **before** the stopped return, check even when the budget has never written a scale. [Restoration](../../app/render/home_render_budget.gd#L203-L213) checks ownership before writing and clears stale budget metadata.

```gdscript
	# Watch for other writers even before our first adjustment or after a rejected step.
	var current := _owns(viewport) if _set_scale >= 0.0 else _same_setting(viewport)
	if not current:
		_restore(viewport)
		_begin(viewport)
		return
```

2. Extract [_uncover's setting comparison](../../app/render/home_render_budget.gd#L154-L169). Use the following replacement through the changed-setting return and trial rollback. Keep the existing tail from `if _step > 0:`. The unchanged tail reapplies only a proven step and either respects a stopped decision or restarts sampling.

```gdscript
func _same_setting(viewport: Viewport) -> bool:
	return is_equal_approx(viewport.scaling_3d_scale, _base_scale) \
		and is_same(_policy(viewport), _base_policy)


## Home shown again: under the same player setting the kept step returns at once; otherwise start afresh.
func _uncover(viewport: Viewport) -> void:
	if not _same_setting(viewport):
		_begin(viewport)
		return
	if _judging:
		_step -= 1
```

Repeat on the pinned engine with a [real policy application](../../app/render/reconstruction.gd#L268-L286), resize, display trial and rollback. Check FSR 1 and excluded modes separately. Preserve policy identity and the last player scale on Home exit. Verify that repeated identical policy applications during resize do not starve adaptation once the display settles. Profile the new check on stable Home, including when stopped. Add the cases to the production fixture before merging a runtime change.

### 1B. Stop an unintended Workshop redraw loop

UI and rendering share this check. In a wide window open Workshop → Create aircraft… → close unchanged. Do not resize or orbit before counting passes. [The existing callback](../../app/ui/workshop_preview.gd#L151-L160) stops playback on hide. Godot can reset the child to continuous rendering when the container reappears. Confirm the actual route before changing it.

On reveal or tree re-entry coalesce one deferred rearm. Recheck liveness, visibility, viewport and current playback before [requesting a redraw](../../app/ui/workshop_preview.gd#L1084-L1086). Do not force a single frame while smoke is playing. Require the final still image, no continuing 3D passes after settling, live orbit/resize/playback and no late callback on close. If the existing layout already rearms every affected route, keep the regression test alone.

### 1C. Defer hidden model work conditionally

Compact editing can hide the preview while model preparation still runs. Coalesce draft changes to the latest selection. Build before first reveal or an action that requires real [lighting validation](../../app/ui/workshop.gd#L2970-L2988). Preserve Save, Test Fly, undo and camera state. For night liveries try the [existing exact layout key](../research/menu-investigations/2026-12-10-menu-performance.md#10-reuse-night-lighting-measurements-earlier) before the geometry snapshot. Require zero jobs on proven hits and misses when pose or geometry changes. Drop the change if first reveal gets slower.

## Phase 2 — Remove hidden and repeated work

Each row is an independent patch. Choose the first costly row for the captured workload. [Focused checks](menu-performance-tests.md#focused-regressions) give the starting fixtures.

| Patch and owner | Implementation boundary | Completion test and stop condition |
| --- | --- | --- |
| 2A · UI-FS | Change [the two Home cards](../../app/ui/home.gd#L1734-L1753) to [`summary(id, "lifetime")`](../../app/statistics/service.gd#L660-L683). Use the current activity on translation and skip unsupported aircraft totals. Refresh on service, selection or visibility changes. Preserve store recovery and writes. | Zero history rows for either card at 0, 100 and 1,000 records. Verify totals, unsupported activity, unavailable store, deletion and pilot totals after return. Leave full queries for genuine consumers. |
| 2B · Settings | Separate [display safety and capability polling](../../app/ui/settings_screen.gd#L201-L234) from [report formatting](../../app/ui/settings_screen.gd#L1235-L1274). Track visibility of page, Details and covering surface. Build one changed string on demand. | Zero periodic graphics reports on Sound or under a cover. Refresh before reveal. Force a pending SDK change, lost draw and real 15 s rollback. Revert on stale capability or delayed recovery. |
| 2C · Hangar | [Format old/new selection only](../../app/ui/home.gd#L1166-L1177). Cache separate normalized search fields by roster and language on demand. Initialize [label flags](../../app/ui/home.gd#L1256-L1270) at construction except the count. | Compare stock and 300 / 1,000 synthetic rows. Verify first search, clear, accents, empty list, focus fallback, rollback and changed paint. Keep the current unfiltered rail. Recycle only if measurement still warrants it. |
| 2D · Radio and sound | Check connection via a scalar [registry](../../app/input/controller_registry.gd#L128-L150) accessor. Skip empty [release copies](../../app/app_root.gd#L2741-L2749), retain nonempty copy-before-dispatch. Update hint on creation/locale change. Batch [deferred audio checks](../../app/ui/menu_audio.gd#L168-L201) only if costly. | Count zero device snapshots from the matching-device predicate over 600 stable frames. Preserve generation checks, OFF gating, hotplug, focus, button repeat, dynamic controls and one cue per interaction. |
| 2E · Secondary screens | Defer [history data and keyboard alternatives](../research/menu-investigations/2026-12-10-menu-performance.md#work-that-can-wait-for-a-visible-screen) to real consumers. For history, keep counts and ordering independent of a bounded page. Use page-local offsets, preserve expanded IDs across pages and read writer status on each change even at the same revision. See [S1–S2](menu-route-regressions.md). | No initial hidden rows. Verify expanded history, filter/order, scroll and focus through deletion, accessible navigation, keyboard capture and first open. Stop if held data or first-use time grows. |

### 2F. Let completed preparation rest

Before changing scheduling, reproduce [R1–R6](menu-route-regressions.md). Keep Fly usable after Back, bind a pending request to the selection that created it and recheck cancellation after every yielded drain. Separate an adoption request from actual reuse. A completed private solve and a busy reservation require different wake paths.

1. Keep [the draw, route and stability gates](../../app/app_root.gd#L600-L626). Compute catalog paths only when the selection, setup, battery or eligibility changes. Keep the last intent and the broker's two-resource bound. Refresh recency on broker changes. Suspend **new speculative starts** on focus loss or minimize. Continue to drain existing work.
2. Separate [snapshot production](../../app/ui/home_flight_preparation.gd#L141-L182) from progression. Publish a detached snapshot on a state or counter change, and provide an explicit fresh read to the existing diagnostic consumers before/after Fly and final drain. Check that a settled unchanged frame no longer builds a dictionary. A completed private solve can still be owned.
3. Only suppress completed-job polling after adding explicit wake paths for adoption, replacement, invalidation, abandonment, consumer loss, cancellation, re-entry and shutdown. [Flight alone polls an adopted job](../../app/sim/launch_trim_cache.gd#L239-L288). Recheck ownership after registering a wake to avoid a completion race. If a wake cannot be guaranteed, keep the poll.
4. Verify a matching pending request starts one solve. Exercise A → B → A, completed A → B, immediate Fly before 350 ms, busy broker, blocked preview, rejected launch, Quit and owner removal. No new starts on stable completed Home, stale publication, deadlock or lost trim. Show feedback before any required wait. Keep timing and status visible to the existing probe.

## Phase 3 — Reuse the settled view

**3A · Test the least invasive option.** Compare unchanged behavior against a temporary settled-Home cap and, separately, change-driven redraw. Respect a lower nonzero user ceiling. Restore the latest player setting, including unlimited, on interaction, presentation change or exit. Do not sample capped or retained intervals for adaptive scaling. Exclude graphics trials, load barriers, capture, Pause and flight. Test the first input after sleep. If the UI becomes sluggish or visible motion changes, abandon that arm.

**3B · Prototype only when repeated 3D work is expensive.** Host the existing Home world and camera in a single isolated `SubViewport`. Present its GPU texture below the live, native-size controls through a mouse-ignoring sibling `TextureRect`. Keep one camera and one active sky owner. Preserve materials, AA, shadows, LOD and the effective player policy. Start with supported non-temporal configurations. Stay on the original path for temporal accumulation, unqualified providers, active graphics trials and recovery. No CPU screenshots, permanent second world or per-livery render targets.

**3C · Make reuse safe.** Centralize attach, detach, rollback and viewport sizing across every activity. Replace [the parent-depth assumption](../../app/render/home_render_budget.gd#L243-L261) with an explicit owner and rebind the size signal when the target changes. Respect [unsaved resize policy](../../app/app_root.gd#L2428-L2438). Add one internal experiment switch defaulting to the current path.

Before retaining a frame, test three dependencies at the actual target.

- **Sound.** Transfer the 3D listener explicitly for an isolated world. Compare an enabled, audible [lake source](../../app/render/lake/water_effects.gd#L316-L332) with the live path in range. Cover, roll back and launch. Require one intended listener per world, unchanged panning and no duplicate loop.
- **Color.** [Detached builds can skip viewport configuration](../../app/render/world/world.gd#L381-L384). Apply the [Mobile HDR policy](../../app/render/viewport_color.gd#L5-L10) to the correct target after attachment. Compare dark decals and night lights on the final composite. Check for double conversion.
- **Late changes.** [Birds can settle after 0.25 s of a stationary clock](../../app/scenery/birds/birds_runtime.gd#L13-L70). The current `_process` drops the result of `poll()`. Invalidate the retained view when that call reports a change in lighting, preferences, cloud or settlement. Complete or invalidate on pending changes. A fixed clock alone cannot prove that a draw is final.

| State | Required behavior | Leave state when |
| --- | --- | --- |
| Live | Draw current committed content. Complete pending geometry, light, shadow, resource and camera work. | View stable, no trial or outstanding dependency |
| Final draw | Request one eligible draw for a generation and a valid target. Reject stale results before applying or drawing. | Same generation, target, attachment and dimensions after the draw |
| Retained | Preserve the last valid image. UI-only hover, focus and dimming can redraw without another 3D pass. | Model, paint, pose, field, camera, environment, quality, lighting, streaming, drawable size or device state changes |
| Restore or handoff | Invalidate pending generations. Restore the current root policy, release target ownership and reframe on return. | Rendered loading acknowledgement, safe return or normal live fallback |

A sampled texture aliases its render target. A late check cannot repair overwritten pixels. Keep the previous committed model until the replacement validates. If a resize or uncertain result prevents a safe swap, return to live drawing. Bound any temporary overlap and measure peak shared memory. [The timing and color pitfalls](../research/menu-investigations/2026-12-10-menu-source-studies.md#rendering-the-same-aircraft-with-less-work) include global post-draw signals, hidden containers and HDR.

**3D · Exit test.** Zero extra Home 3D submissions in the settled 30 s case, continued visible UI response, no stale model, no second camera, no changed aircraft or runway crop, no growth across returns. Include first active flight frames and display rollback. Remove the experiment if retained memory, first use or wake costs offset the benefit. Only investigate [construction omissions](../research/menu-investigations/2026-12-10-menu-performance.md#8-separate-the-cost-of-building-the-field-from-drawing-it) separately when measured startup cost remains high. Prove invisibility across aspect ratios, shadows and reflections first.

## Phase 4 — Shorten the measured transition

Run this stream after phase 0 independently of the viewport experiment. Start with [4A–4E, the C++ investigation](menu-native-loading.md). Use the dominant span to choose one branch below. Never apply all alternatives in one patch.

| Observation | Next bounded change | Keep or reject |
| --- | --- | --- |
| 4F · Early Fly blocks while detaching Home | Count a pending [ambience join](../../app/scenery/ambience_player.gd#L47-L62). If reproduced, compare a longer-lived job owner against [a baked default loop](../research/menu-investigations/2026-12-10-menu-source-studies.md#the-transition-into-flight). | Preserve per-player stream state, pausing, volume, loop seam, alternate seeds and eventual join. Reject moved disk stalls or late playback. |
| 4G · Model acquisition or first Home dominates | Count actual engine requests and terminal gets through [the current broker](../../app/ui/home_preview_resources.gd#L98-L140). Separate initial construction, tree entry and first draw. Stage only the measured divisible part with existing startup checkpoints. | Matching requests already coalesce. Keep all accepted tokens drained, exact livery checks and bounded parked-model reuse. No preloading the fleet. |
| 4H · First-use GPU stall | Record actual root and child AA, provider and pipeline deltas. Test matching AA only on the affected renderer. Measure material first use separately on Compatibility. | Retain [crash warmup](../../app/render/crash/shader_warmup.gd#L78-L85) unless disproved by a separate trial. Count its non-swapping draws separately. |
| 4I · Commit or return dominates | Split preference writes, old scene disposal, audio handover, [resource hold release](../../app/app_root.gd#L839-L845) and time to first accepted command. | Preserve failure rollback, durable accepted choices and camera restoration. No hitch shifted to controls, crash, smoke or sound. |

## Phase 5 — Reduce covered Pause work

**5A · UI.** Gate hidden stick/log formatting and covered Pause status presentation. Repaint before focus restoration. Keep aggregate warnings, the flight recorder, control release, disconnect checks and Continue eligibility. Test [the exact producers](../research/menu-investigations/2026-12-10-menu-performance.md#pause-and-nested-screens) in turn.

**5B · Rendering and audio.** Test retaining the pilot magnifier first when the tick and camera are stable. Invalidate for camera, visual effect, lens, setting or viewport changes. [Magnifier visibility](../../app/render/camera/magnifier.gd#L126-L167) [sets continuous updates again](../../app/render/camera/magnifier.gd#L212-L216). Separate pass scheduling from actor tagging, camera links and VFX. Count actual inset submissions across repeated paused updates and actor replacement. Resume before Continue. Test stable audio source reuse only after fades settle. Preserve listener and bus changes, audition, rewind and pop-free resume. Leave world motion live where intentional.

**5C · Telemetry.** On the opt-in path, avoid repeated property discovery for a known owner. Invalidate on owner replacement. Preserve consent changes, queue expiry, active Home sampling and activity boundaries. Verify the opt-out path stays dormant. Exit with unchanged tick and controller state, working recovery, no lost warnings or events and measured savings.

## Phase 6 — Decide and hand off

1. Run the [qualification matrix](menu-performance-tests.md#acceptance-and-review) for the affected routes. Compare one change with its parent, then the integrated candidate with the original baseline. Keep negative results.
2. For each patch record the revert point, the metric it improved and the cases still open. A missing native, physical input or package run leaves that claim open. Preserve the live path until its replacement qualifies.
3. Stop when the measured problem is resolved. Leave unneeded experiments out of the production diff. The [21 code findings](../research/menu-investigations/2026-12-10-menu-performance.md) and [20 follow-up studies](../research/menu-investigations/2026-12-10-menu-source-studies.md) remain evidence for later decisions.

| Work stream | Original findings | Follow-up studies |
| --- | --- | --- |
| Quality and Workshop | 7, 10–11 | 1, 5 |
| UI, catalog, statistics and preparation | 1–6 | 8–15 |
| Retained view, memory and idle policy | 8–9 | 2–7 |
| Launch and return | 12–16 | 16–20 |
| Pause and overlays | 17–21 | Reuse the visibility and ownership checks from 1–8 |
