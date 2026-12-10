# Twenty ways to reduce menu work while keeping the aircraft visible

10 December 2026 · UI-34c / DT-11a · UI-FS · VQ-07h I2 · [Return to the performance audit](2026-12-10-menu-performance.md) · [Subsequent review and test limits](2026-12-10-external-review.md)

**Keep the aircraft, paint, camera, field, lighting and controls as they are.** The best GPU experiment is to draw the same settled 3D composition once and reuse it underneath the live menu. The safest first changes are smaller. Fix a possible return to continuous drawing in Workshop, stop producing hidden diagnostics and avoid copying data that the visible controls never display.

This is a research supplement for [OpenRC 330d3a6](https://github.com/bultodepapas/OpenRCsimulator/commit/330d3a6816db0d54f6eb77fe35c2cac57c2be7ed). Engine code links point to [Godot 4.8-beta2](https://github.com/godotengine/godot/commit/cafc17a192acf67903910a68aeb3c076c0907a4b), matching the [project pin](../../../app/get-godot.sh#L4-L12). The guides explain APIs. GitHub issues, Reddit and forum discussions suggest cases to test. [Three isolated checks](#isolated-checks) ran on Godot 4.7.2. All changes below are proposals. No rendered OpenRC benchmark was run.

| Player action | Keep live | Work to suppress or defer | First check |
| --- | --- | --- | --- |
| Look at the parked aircraft | Current image, input, feedback, useful selected-flight preparation | Repeated field, lake, shadow and aircraft passes once the view settles | Count Home 3D passes per idle second |
| Hover, scroll, change language or open Help | Full-resolution controls, focus, sounds and dimming | Refreshing an unchanged 3D view or rebuilding every row | Compare input-to-visible-response p95 and 3D submissions |
| Change aircraft, paint, conditions or window | Current valid image while the replacement is built | Intermediate selections and stale completions | Rapid A → B → C must end on C with matching Fly state |
| Open Settings or Workshop | Live graphics trials, rollback, requested interaction and playback | Hidden reports, static preview redraws, repeated signal setup | Exercise Details, Creator and display timeout |
| Fly, cancel or return | Existing loading feedback, exact selected assets and rollback | Unneeded waits and repeated parsing | Time click to feedback, first draw and first controllable frame separately |

## Rendering the same aircraft with less work

### 1. Recheck Workshop after closing Create aircraft

[Godot issue 97019](https://github.com/godotengine/godot/issues/97019) describes an update mode that changes unexpectedly. The [container implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/gui/subviewport_container.cpp#L110-L126) explicitly selects `ALWAYS` on entry or visibility change when visible, and `DISABLED` when hidden. [WorkshopPreview](../../../app/ui/workshop_preview.gd#L121-L160) sets `UPDATE_ONCE`, then parents the viewport. Its visibility handler stops hidden playback. [Creator](../../../app/ui/workshop.gd#L2285-L2315) hides and restores the panel containing [the preview](../../../app/ui/workshop.gd#L476-L487).

**Reproduce first.** In a wide window let the preview settle with playback off. Open **Create aircraft…**, close without edits, then leave the window untouched. Count actual preview passes. Move the camera once as a control. A resize or camera refresh can conceal the problem. The isolated container switched to `ALWAYS` on 20/20 reveals. The entire Workshop route still needs a capture.

If confirmed, defer one call on reveal or re-entry. Check tree membership, visibility, viewport validity and the current playback state inside the callback. Reuse [`_request_redraw`](../../../app/ui/workshop_preview.gd#L1084-L1086). [Visibility propagates from the ancestor down](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/main/canvas_item.cpp#L102-L122), so an immediate write can lose. Extend [the preview test](../../../app/tests/test_workshop_preview.gd#L304-L310) with same-size reveal, hide again before the callback, playback and orbit. Keep smoke moving when requested.

### 2. Redraw Home only when its 3D content changes

[Godot's update modes](https://docs.godotengine.org/en/stable/classes/class_subviewport.html) and [the visibility test](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_viewport.cpp#L828-L866) explain why `WHEN_VISIBLE` still updates a texture consumed by a visible panel. [One-shot rendering disables the target after the pass](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_viewport.cpp#L968-L970). [Home already frames the real aircraft at a fixed time](../../../app/ui/home_scene.gd#L191-L212). A [Reddit shader discussion](https://www.reddit.com/r/godot/comments/1bai8pa/pausing_shaders_in_godot_4x/) illustrates a separate concern. A fixed clock stabilizes the picture. The renderer can still draw it every frame.

Prototype one `SubViewport` with its own `World3D` hosting the existing Home scene. Show its texture through a sibling `TextureRect` under the existing UI, with mouse filtering set to ignore. Use a live path while changing the scene and request a final one-shot draw when ready. Leave the root free of a duplicate Home camera. Aim for **zero further Home 3D passes** during an unchanged 30-second interval, even when only the UI changes.

The parenting change affects [direct detach](../../../app/app_root.gd#L1698-L1705), [rollback](../../../app/app_root.gd#L2147-L2162) and [the budget's parent lookup](../../../app/render/home_render_budget.gd#L243-L261). Centralize mount, detach and restoration for every vehicle route, inject the screen owner and bind scaling to the actual preview viewport. Preserve [one live sky owner](../../../app/render/world/world.gd#L637-L646). Gate the prototype behind a switch.

[Presentation settings](../../../app/app_root.gd#L2322-L2328) and [unsaved resize policy](../../../app/app_root.gd#L2417-L2435) target the root. Keep the original live path during graphics trials and rollback. On return, apply the active size, level of detail, antialiasing and supported reconstruction policy to the preview. Rebind the size signal if its viewport changes. The current connection is made only in `HomeScene._ready`.

### 3. Keep the image on the GPU

[ViewportTexture](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/ViewportTexture.xml#L7-L12) supports direct display and warns about high-resolution allocation and HDR encoding. [`get_image()`](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) fetches GPU data. Reuse `get_texture()` for the lifetime of the mounted view. Avoid screenshots, CPU copies, re-upload and one render target per livery. Preserve [the existing bounded model cache](../../../app/ui/home_scene.gd#L215-L218) independently.

At 3840 × 2160, one RGBA8 color image alone occupies 31.64 MiB. Depth, multisampling, other attachments and the previous image during replacement add to the peak. Check how much extra memory is actually resident on M1 and Intel shared memory. Compare sky brightness, night lights and wing edges at native scale. Reject a darker result, double drawing, allocation on hover or a delayed return from flight.

### 4. Publish a replacement only when it is ready

[Godot issue 106957](https://github.com/godotengine/godot/issues/106957) and [the forum discussion on completion](https://forum.godotengine.org/t/how-to-tell-when-a-subviewport-has-finished-rendering/143742) motivate a timing test. [`frame_post_draw`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/RenderingServer.xml#L4754-L4758) covers a whole frame. [The node's stored mode](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/main/viewport.cpp#L5738-L5747) and the renderer's one-shot state are separate. Neither the signal alone nor polling the property proves a particular texture contains the requested aircraft.

Coalesce invalidations into a generation keyed by committed model, livery, pose, lighting, loaded scenery, camera, pixel size and render policy. Reject obsolete generations **before** drawing. Keep the committed scene in place until the replacement is valid. Require attachment, size above 1 × 1 and completed scene work. Recheck generation, visibility, size and attachment after an eligible draw. A live texture points to the same target, so a late check cannot undo an overwrite. Fall back to live rendering on resize or uncertainty. If atomic replacement needs a second target, bound it to the swap and measure the peak. Reissue on restore. Preserve [the launch draw checkpoints](../../../app/app_root.gd#L2021-L2042) and [current selection checks](../../../app/ui/home_scene.gd#L543-L591). Test rapid changes, minimize mid-draw, cancel and failed asset load. A stale or blank frame fails the experiment.

### 5. Avoid freezing a noisy first frame

[Godot's antialiasing guide](https://docs.godotengine.org/en/stable/tutorials/3d/3d_antialiasing.html) explains how TAA and FSR2 combine multiple frames. [Home's scale eligibility](../../../app/render/home_render_budget.gd#L224-L234) checks scaling mode. Inspect standalone `use_taa` and actual provider state separately. Start the retained-view experiment on a non-temporal profile with the player's settings intact. Keep temporal and unverified provider paths live until qualified.

Compare the settled reference with the first frame and a short sequence after a livery change. Inspect thin struts, propeller edges, tail markings, projected shadows and distant foliage at native size. Only allow a measured convergence period if the final result matches the reference. Exclude retained or capped frames from [adaptive timing](../../../app/render/home_render_budget.gd#L101-L139). Restore the player's policy on exit.

### 6. Compare a temporary frame cap with change-driven redraw

[Godot's OS guide](https://docs.godotengine.org/en/stable/classes/class_os.html) describes low-processor mode. The [engine loop](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/main/main.cpp#L5101-L5141) still processes the scene before checking for rendering changes. [Frame delay](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/os/os.cpp#L688-L704) takes the larger of the low-processor sleep and the cap interval when both apply. An [attempt to throttle the engine](https://forum.godotengine.org/t/how-to-throttle-down-engine-cpu-usage/46093) illustrates why changing several switches at once obscures the cause.

Use separate runs for today's behavior, a temporary 60 or 30 FPS ceiling, low-processor mode alone and the retained 3D view alone. Restrict the first two experiments to settled Home with no pending draw, trial, capture or loading. Use the lower of the proposed cap and any nonzero player ceiling. Restore the [current user setting](../../../app/app_root.gd#L2322-L2326), including unlimited, before leaving idle. Keep the [fixed simulation clock](../../../app/project.godot#L50-L59) untouched.

Measure time from a physical event to visible feedback, including the first event after idle. A 30 FPS interval is 33.3 ms. [The engine's event wake flag](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/main/main.cpp#L5218-L5223) depends on accessibility state. A handler that restores speed on input cannot recover time already spent waiting. Prefer retaining just the 3D view if limiting the UI feels slower.

### 7. Treat focus loss as a separate state

[osu-framework's GameHost](https://github.com/ppy/osu-framework/blob/master/osu.Framework/Platform/GameHost.cs) configures inactive update and draw rates. A [Godot focus-loss thread](https://forum.godotengine.org/t/pausing-the-rendering-engine-when-application-loses-focus/98821) reports success with very low rates. OpenRC has [focus-sensitive radio, pause and loading behavior](../../../app/app_root.gd#L3705-L3736). An unfocused visible window and a minimized window need separate tests.

Start with minimized, settled Home only. Coalesce preview changes while minimized and draw the most recent valid state on restore. Test a lower CPU wake rate only if traces show residual work. Leave visible unfocused windows alone initially. Restore once, redraw the latest state and require fresh control releases. Test Alt-Tab, a second monitor, embedded dialogs, a pending display trial and Quit. Keep the normal path through Pause, live flight, loading and capture.

## Menu data and interaction

### 8. Stop producing invisible graphics reports

[Hidden controls can keep processing](https://forum.godotengine.org/t/set-visible-to-false-or-queue-free-menu/109279). [Settings](../../../app/ui/settings_screen.gd#L191-L234) runs a half-second refresh alongside the display watchdog. [The visible summary and collapsed diagnostics](../../../app/ui/settings_screen.gd#L495-L520) share [a full multiline builder](../../../app/ui/settings_screen.gd#L1235-L1274). Each `text +=` changes the intermediate string and can dirty [Godot's Label](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/gui/label.cpp#L1201-L1214).

Build the summary and its tooltip independently on visible changes. Format the detailed text once in a local buffer only while expanded, then assign once if changed. Refresh on reveal, expansion, locale, output, policy or SDK change. Keep capability validation and the 15-second wall-clock rollback active. On Sound or a covered screen expect zero report builds from the periodic callback. Verify pending Reflex transitions and rollback after a blocked draw.

### 9. Keep statistics available without copying a ledger

[Godot signals](https://docs.godotengine.org/en/stable/getting_started/step_by_step/signals.html) support event-driven updates. The statistics service already exposes [`changed`](../../../app/statistics/service.gd#L8-L14) and a [summary without history](../../../app/statistics/service.gd#L643-L683). [Home asks twice for lifetime records](../../../app/ui/home.gd#L1734-L1753) to show a few totals.

Use `summary` for both cards. Cache the pilot values by service revision and the aircraft values by revision and selected ID. Read current availability and writer state separately where shown. A completed or failed write can emit `changed` at the same revision. Reformat on translation. Mark hidden cards dirty and update before reveal. Skip the unsupported aircraft query while retaining pilot totals and unavailable messages. Preserve recording, writes, reset, export and detailed Statistics. Test empty data, an unavailable store, deletion and a flight return. [The original reducer check](2026-12-10-menu-performance.md#isolated-checks-and-reproduction) found equal displayed values with 1,500 fewer history entries across the two results for 1,000 synthetic flights.

### 10. Keep radio sampling fast and avoid per-frame copies

[AppRoot](../../../app/app_root.gd#L540-L545) checks the UI radio each frame. On a stable matching device, [the last predicate](../../../app/app_root.gd#L2711-L2720) calls [`device_for_id`](../../../app/input/controller_registry.gd#L128-L150) for one flag. [`duplicate(true)`](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) copies [the record](../../../app/input/controller_registry.gd#L173-L196). Give the registry a read-only `device_connected(id)` returning false for unknown handles. Keep the detached snapshot API for setup, the device selection check, generation check and all input timing. The isolated comparison found a small absolute cost per check.

Also return immediately for an empty [release queue](../../../app/app_root.gd#L2741-L2749). Keep copy-and-clear before dispatch for nonempty queues to protect re-entry. Set the [hint](../../../app/app_root.gd#L2805-L2823) on creation and [translation changes](https://docs.godotengine.org/en/stable/classes/class_node.html), updating visibility on transitions. Count copies and writes over 600 settled frames. Exercise held Accept across a popup, disconnect, reused IDs, focus recovery and [fresh OFF evidence](../../../app/tests/test_radio_menu.gd#L440-L452).

### 11. Normalize Hangar search fields once

[Godot's `String::to_lower`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/string/ustring.cpp#L1392-L1409) constructs a new string for nonempty input. [Hangar filtering](../../../app/ui/home.gd#L979-L1007) repeatedly translates and normalizes fields while typing. Prepare the family, translated short name, raw full name and translated summary once per roster and language, preferably on the first search. Keep the three lowered strings separate so a query cannot match across field boundaries. Normalize the query once as today.

Apply visibility changes only where membership changed. Preserve the unfiltered rail, empty state, livery navigation and focus fallback. Rebuild after import, rename, language or roster updates. [The isolated loop comparison](#isolated-checks) favors this change for large lists. Measure the first search as well as repeated typing. The default list may be too small to warrant a persistent index.

### 12. Limit selection updates to the affected rows

[Godot's Button setter](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/gui/button.cpp#L600-L612) returns early for identical text and translation. [Home](../../../app/ui/home.gd#L1166-L1177) has already looked up the entries, translated the strings and formatted the tooltip for every row by then. Avoid attributing a complete text reshape to every assignment.

Keep a row lookup by stable ID. On selection change update the old and new pressed states, details, Fly eligibility, caption and requested preview. Refresh all labels on roster, capability or language changes. Test rejected previews, an unavailable livery, rapid selection and focus while filtered. Count per-row formatting calls per click and verify the visible selection agrees with the launched model.

### 13. Configure labels once when building the page

[Godot's Node reference](https://docs.godotengine.org/en/stable/classes/class_node.html#class-node-method-find-children) flags recursive searches as expensive. [`_select_page`](../../../app/ui/home.gd#L1256-L1279) visits every descendant label of the selected page to apply wrapping and expansion. Set both properties at construction or register affected labels once. Preserve the aircraft count exception and initialize dynamic labels when added.

Repeat page navigation in English and Spanish at compact and wide sizes, including larger type. Expect zero recursive label searches on revisits. Keep the scroll reset, reveal, launch admission and responsive layout passes until a trace shows more can safely move.

### 14. Reserve recycled rows for measured large-list costs

[LazyListBox](https://github.com/spinalcord/lazy-list-box-godot) demonstrates a visible row pool, a scrolling buffer and targeted row updates. [Home creates individual controls](../../../app/ui/home.gd#L665-L691). [Statistics already pages its rows](../../../app/ui/statistics_screen.gd#L549-L596), although it still stores a deep copy of all history. Fix the data copy before changing the widget.

Compare stock, 300 and 1,000 synthetic entries after studies 11–13. Only prototype pooling if construction or scrolling still misses budget. Rebind by stable ID, detach old callbacks and preserve focused identity, keyboard navigation, screen-reader order, localized heights and expanded records. Reject pooling if it complicates the small roster without a measured benefit.

### 15. Batch the audio observer when a menu opens

[`node_added`](https://docs.godotengine.org/en/stable/classes/class_scenetree.html) fires for nodes entering the tree. [Deferred calls](https://docs.godotengine.org/en/stable/classes/class_object.html#class-object-method-call-deferred) can accumulate in one idle period. While an earlier menu is observed, [pushing a new one](../../../app/ui/screen_stack.gd#L43-L62) schedules [one deferred check per added control](../../../app/ui/menu_audio.gd#L168-L201). [AppRoot](../../../app/app_root.gd#L491-L497) also [walks the new subtree](../../../app/ui/menu_audio.gd#L276-L295). An existing guard already prevents duplicate connections.

Measure callbacks that immediately find an observed control. If numerous, collect distinct instance IDs for one deferred drain, discard IDs already wired, and recheck liveness, current ancestry and exclusions after `_ready`. Preserve the first audible cue. Compare Settings-open p95, cue counts, [dynamic controls and reparenting](../../../app/tests/test_menu_audio.gd#L312-L340), detach and flight-only exclusions.

## The transition into flight

### 16. Follow one selected asset from intent to completion

[A forum question about duplicate threaded requests](https://forum.godotengine.org/t/is-it-ok-if-load-threaded-request-called-two-times/72794) has a useful answer in source. Godot can [share the load token and increment its user count](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/io/resource_loader.cpp#L700-L722). Each successful engine request needs a [matching terminal retrieval](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/io/resource_loader.cpp#L932-L990). For a non-helicopter launch with a nonempty path and an existing broker, OpenRC [requests at Fly](../../../app/app_root.gd#L1693-L1709) and [again when waiting](../../../app/app_root.gd#L2055-L2066). [Its broker](../../../app/ui/home_preview_resources.gd#L48-L68) already merges active and cached paths and [drains outdated work](../../../app/ui/home_preview_resources.gd#L116-L140). Two calls here do not establish two disk reads.

Count actual requests, callback replacements, retries, final gets and [manifest parses](../../../app/ui/home_preview_resources.gd#L26-L46) by path and intent. If redundant, resolve one validated asset descriptor per selection and pass it to Fly with explicit failure and retry handling. Invalidate on manifest, imported asset or livery changes. For staged returns only, check whether a matching [parked model](../../../app/ui/home_scene.gd#L360-L379) already covers [the direct request](../../../app/app_root.gd#L777-L792). Use a pure validity check because `_has_preview` transfers ownership. Measure subsequent Fly too. Procedural models have no GLB to skip.

### 17. Separate cold construction from loading and first draw

[Developers discussing large Godot scenes on Reddit](https://www.reddit.com/r/godot/comments/1ukjxpr/how_do_you_guys_handle_big_loading_scenes_without/) describe separate stalls during resource loading, instantiation and tree entry. [The Home installer](../../../app/app_root.gd#L820-L831) calls [synchronous `finish_construction`](../../../app/ui/home_scene.gd#L162-L178), attaches the scene and waits for the first draw before installing the menu.

Time file readiness, model construction, bounds, shadow and light preparation, `add_child`, first draw and interactive UI separately. If construction dominates, borrow the [staged selection sequence](../../../app/ui/home_scene.gd#L541-L591) for divisible work. Use startup checkpoints while detached. Do not await an in-tree preview signal there. Keep scene mutations on the main thread and reveal aircraft and menu together. Check immediate Fly and cancellation during each new yield.

### 18. Let an ambience job finish outside the departing scene

[WorkerThreadPool requires eventual completion waits](https://docs.godotengine.org/en/stable/classes/class_workerthreadpool.html). [The player](../../../app/scenery/ambience_player.gd#L23-L62) starts a bound worker and joins it on exit. [Home detaches during Fly](../../../app/app_root.gd#L1698-L1705). Check whether a cold job is actually pending at that point. A [forced cold teardown](2026-12-10-menu-performance.md#isolated-checks-and-reproduction) demonstrates exposure, without predicting a typical click delay.

If the wait recurs, move job ownership and data out of the player. Share one pending synthesis per seed. Unsubscribe a departing consumer, drain the task once after completion and publish to valid consumers on the main thread with independent stream state. Stop polling when idle and drain at shutdown. Test immediate Fly, field change, rollback and Quit. Removing only the wait risks accessing a freed player.

### 19. Compare a baked default sound with runtime synthesis

[Godot's audio import guide](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_audio_samples.html) describes how trim and normalization alter samples. [The scenery builder](../../../app/scenery/scenery.gd#L924-L926) uses [the default seed and format](../../../app/scenery/ambience.gd#L9-L19). [The stream builder](../../../app/scenery/ambience.gd#L84-L107) yields 24 × 22,050 × 2 = **1,058,400 bytes** of mono PCM before packaging.

As an alternative to study 18, generate seed 1253 at build time and load it only when ambience is enabled. Preserve 16-bit PCM, 22,050 Hz, loop from sample 0 to exclusive end 529,200, and −17 dB playback. Keep pausable playback and [a separate mutable stream for each player](../../../app/scenery/ambience_player.gd#L39-L44), including when the baked source is shared. Disable trim, normalization, resampling and lossy conversion. Compare decoded samples to the pinned generator, loop seam, package delta and cold disk latency. Keep runtime fallbacks for other seeds. Prefer the simpler approach if both meet the handoff budget.

### 20. Check mixed viewport MSAA before adding warmup

[Godot's pipeline guide](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html) calls out different MSAA levels across viewports on Mobile and Forward+. [Project settings](../../../app/project.godot#L68-L79) specify a 3D setting. [Workshop](../../../app/ui/workshop_preview.gd#L133-L140) leaves its level implicit. [The crash warmup viewport](../../../app/render/crash/shader_warmup.gd#L9-L18) explicitly inherits the owner's value.

Log the actual renderer and both effective levels first. If they differ, compare today's behavior with matching settings for Workshop and the proposed Home target independently. Track pipeline counter deltas, worst frame, memory and GPU time through Workshop → Home → Fly. Matching by increasing samples may cost more than it saves. For non-headless Compatibility only, preserve the [two non-presented light-state draws](../../../app/render/crash/shader_warmup.gd#L78-L85) and count them separately. Measure first visible material use separately on that backend. Avoid warming unrelated aircraft or effects on Home.

## Isolated checks

Linux x86-64, Godot `4.7.2.stable.official.ed1daf0bf`, headless, Dummy audio, minimal project, [checked runner](../../../tools/godot/run_checked.py). These are local mechanism checks with no rendered frame, actual radio, driver timing or power measurement. Rerun on the pinned engine before using the numbers for decisions.

| Check | Procedure | Observed result |
| --- | --- | --- |
| Workshop update property | A 720 × 420 stretching container and a sibling viewport displayed by a `TextureRect` shared a `Control` ancestor. Arm both once after parenting. Hide and show that ancestor, wait a process frame, inspect the node modes, defer rearming the container child and wait a process frame. Repeat 20 times. | Container child showed `ALWAYS` 20/20 times. The deferred write produced `ONCE` 20/20 times. The sibling stayed `ONCE` 20/20 times. This checks property changes only. |
| Radio connection predicate | Use the unchanged registry and JETI helper with a test subclass adding the scalar getter. Compare the flag and the selection + generation + flag predicate for empty, selected, disconnected, reconnected and reselected states. Try −1, 7 and 11 with original, current and invalid generations. | All 45 comparisons matched. After warmup, 11 alternating pairs of 10,000 stable checks gave medians of 43,475 µs with copied records and 14,058 µs with scalar lookup. The difference is about 2.94 µs per check, a small cleanup. |

**Hangar filter loop.** Compare [the original loop](../../../app/ui/home.gd#L987-L996) with an array of precomputed family and three lowercase fields plus a changed-only visibility assignment. Use detached real Buttons, a dictionary-backed roster stub, alternating prop and jet families, short name `family + space + ID`, name `Árbol <ID>` and summary `Avión de Bogotá <ID>`. No translation catalog, layout, controller focus or drawing was involved.

For each size compare every row's visibility and the count in Hangar and rail mode, for all, prop and jet filters, with the empty query and `j`, `je`, `jet`, `ár`, `avión`, `bogotá`, `ninguno`, `7`, `7 t`, `19`, `e`. Invert visibility before the candidate comparison to catch skipped changes. All 216 cases matched. For timing use Hangar only, warm both loops once, then alternate order over 11 pairs. Each sweep contains **36 queries**. The build column is a separate median. The timings combine caching and visibility changes.

| Synthetic rows | Prepare fields once | Original sweep | Indexed sweep |
| ---: | ---: | ---: | ---: |
| 14 | 0.042 ms | 1.057 ms | 0.247 ms |
| 300 | 0.944 ms | 21.175 ms | 5.193 ms |
| 1,000 | 3.646 ms | 77.681 ms | 20.707 ms |

## How to choose what ships

1. **Capture a baseline.** Use the [audit matrix](2026-12-10-menu-performance.md#verification-and-release-decisions). On RTX 3090, M1 and Intel integrated graphics record the actual backend, power mode, resolution, refresh, VSync, cap, AA and aircraft. Compare equal settings, cold and warm launches separately. Use [the visual and script profilers](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/debugger_panel.html) separately. Use a platform GPU capture where available. The visual profiler is unavailable on macOS Compatibility.
2. **Start with narrow changes.** Reproduce study 1, then test 8–12 independently. Prioritize 9 for long histories and 11 for large catalogs. Keep 13–15 and the radio cleanup proportional to measured costs. Measure Home idle for 30 seconds, then 30 seconds of menu-only input. Record preview passes, presented frames, CPU and GPU work per second, memory and power where available.
3. **Pick the cheapest rendering change that passes.** Compare studies 6–7 with 2–5 independently. Keep a fixed-camera reference for day, night, two liveries, compact, wide and Retina layouts. Compare crops without UI animations and inspect first input after settling. Preserve live motion in Workshop playback and in any view where motion is deliberate.
4. **Check for moved stalls.** Run immediate Fly, Fly after idle, cancel, return and an aircraft switch. Use at least 20 warm cycles per candidate, retain raw samples, worst frames and the paired differences. Investigate 16–20 where time is missing. Reject a saving if repeatable input delay, load time, first-use stutter, memory pressure or visible quality regresses beyond baseline variation. A stale aircraft, lost input, broken rollback or changed flight behavior is a hard failure.
