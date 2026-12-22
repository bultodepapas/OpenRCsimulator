# Home-to-flight loading

UI-34c / DT-11a covers the transition from Home to the first complete flight draw: the launch transaction, cache and worker ownership, visible feedback, stall diagnosis and acceptance. UI owns the transition and its feedback (UI-28-R5/R5b owns the activity cue), DT-11a owns measured construction and resource repairs, and VQ owns renderer qualification. Session, world and aircraft owners keep their interfaces. The [menu plan](menu-redesign.md) owns the surrounding player flows.

**Status.** The opaque loading surface, launch transaction, staged world construction, dedicated scene loading, private trim worker, bounded caches and preparation while Home is visible are implemented. The performance targets are not met: main-thread stalls of up to about 1 s were recorded on first entry and about 360 ms on repeats. Foreground cadence, perceived responsiveness, clean engine exit and exported-package acceptance remain open.

## Next work

The last Windows run (RTX 3090, OpenGL Compatibility, native physics, normal audio) placed the longest callback gaps in the stages below. [Measurements, source identities and reproducer](../research/loading-screen-responsiveness/2026-11-28-windows-loading.md)

1. **First entry, Checking flight (978 ms gap).** Time session completion and validation inside the stage. Separate pending detached work, main-thread finalization and the rest. Compare immediate Fly with a settled selection.
2. **Repeated entries, Preparing contacts (about 360 ms gap).** Time field, lake and track installation, collision-world creation or cache retrieval, and session adoption. Capture cache counters to tell misses and bypasses from hits that still pay for decoding or installation.
3. **Preparing sound.** Split crash-director setup around its existing warmup receipt before testing audio reuse. Keep timings-off controls, the real audio driver, and both first and repeated entries. Then choose one reproducible costly operation for a paired experiment. [Stage owner](../../app/main.gd) · [Crash warmup](../../app/render/crash/shader_warmup.gd)

Also open:

- Both Windows runs logged a frame-observer teardown error after host cleanup, so clean engine exit is unproven. The external capture missed the foreground window, so visible cadence is unmeasured.
- One earlier native attempt was refused without explanation; keep its [record](../research/menu-investigations/UI-34c-R5/README.md) for lifecycle work.
- Scene compilation, scenery/contact construction and the first Home aircraft and draw still contain indivisible blocks.
- UI-34c-R6 (conditional): texture or shader warmup changes, only if a trace attributes the remaining stall there.
- UI-34c-R7 / DT-12: the full source matrix, exported package and long soak.
- Consider more electric-pack or selected-setup refitting only with an attributed cost and exact parity.

<a id="intended-experience-and-transaction"></a>

## Launch transaction

- **Request.** Accept one immutable launch request: aircraft/livery, field, start, fuel/battery, weather/lighting, scenario and Workshop identity where applicable. Disable duplicate launch input immediately.
- **Surface.** Show an opaque loading surface with an aircraft/field/setup summary and the stage: **Preparing resources → Building landscape → Preparing aircraft → Checking flight → Ready**. AppRoot/ScreenStack owns it, so detaching Home cannot remove it. On the rendered route, wait for its first `frame_post_draw` before expensive work; a changed button or `process_frame` does not prove a draw.
- **Headless and direct trace/capture routes** keep their synchronous deterministic behavior and must not await a rendering signal.
- **Commit.** Hold simulation while the candidate is incomplete. Commit only after validation, world/collision and controller readiness and the first complete flight draw. Resume from a fresh wall-clock boundary so the loading delay is not integrated. If controls or focus require Pause, show that surface; a paused first draw is not interactive readiness.
- **Ownership.** One transition owner and a generation token invalidate stale results. Failure restores the previous selection, setup, error and focus. Save successful-launch preferences only after acceptance.
- **Cancel/Back.** Acknowledge at the next safe checkpoint, drain pending work, then dispose the candidate. An indivisible chunk cannot be interrupted. A launch cancelled during the Home preparation wait creates no candidate. [Test](../../app/tests/test_flight_loading_cancel_wait.gd)
- **Teardown.** Release old Home resources at measured safe boundaries, so their destruction does not hitch the first active flight frame.
- Add no artificial minimum display time.

Keep `Main._ready`, the world builder, the live session and scene-tree changes on the main thread. A worker may prepare detached immutable CPU data once its purity, cancellation and resource ownership are established. [Runtime boundaries](../STACK.md#godot-runtime-boundaries)

### Routes with different owners

| Route | Sequence and ownership | First place to instrument |
| --- | --- | --- |
| No-argument launch → first usable Home | Startup draws the brand and loads the shell on its own job. AppRoot stages Home under the reveal once the shell is ready ([handoff](home-showcase.md#current-implementation)). Skip shortens the intro; Home input is held through handoff. | First branded draw, shell result, procedural aircraft, first covered 3D draw, menu install, fade end, first usable Home. The debug bridge arrives after the staged build. |
| Home → fixed-wing Fly | The transaction above; it adopts matching selected preparation. | Fly event, first overlay draw, job adoption, builder spans, commit, covered and uncovered draws, first accepted control. |
| End activity → Home | An opaque Home surface covers the rebuild, with no Cancel destination. Disk-backed world resources may be held through the build. | First feedback, view construction, resource hold/release, first Home draw, debrief and focus restoration. |
| Change landscape in Home | A dimmed previous view and solid card cover the rebuild. Queued choices and selector focus have their own restoration path. | Input, cover, old/new world lifetime, success or rollback, selector focus; test Club and Green. |

The helicopter constructs its own script, the blimp shares the cover but stages its own activity, and Workshop trials and ground activities have separate paths. Exercise the affected ones when shared code changes. Headless and technical argument routes bypass the branded startup. [Startup](../../app/ui/startup.gd) · [Transition owner](../../app/app_root.gd) · [Scene job](../../app/ui/flight_scene_load.gd)

## Cache and prefetch policy

- **Bounds.** Keep the two-resource broker and the bounded Home preview. Measure resident RAM/VRAM peaks before adding a byte budget. No fleet preload or persistent disk cache.
- **Launch trim.** At most two successful exact argument tuples, under a 1 MiB total serialized-key bound. Return deep copies; never cache failures or skip validation. [Cache](../../app/sim/launch_trim_cache.gd)
- **Trim worker.** One cold numeric worker holds a reservation and receives only serialization-safe private arguments. Publication follows final validation and is refused after cancellation or invalidation. Oversized, unsafe, busy and thread-start-failure cases fall back to synchronous work. Cancellation acknowledges between frames but joins the running solve before disposal; solver interruption is not implemented.
- **Collision construction.** One exact entry, capped at 8 MiB of serialized key and world together. The key includes normalized field, scenery, lights and freshly read parked-aircraft metadata. Only successful main-thread builds publish; hits decode independent proxies. Unsafe, oversized or off-main requests build uncached. The cap does not describe temporary allocations or RSS. [Collision world](../../app/scenery/collision_world.gd)
- **Keys.** Key resources by path, content and import identity, and preparation by every input that changes output (field content, generator version, aircraft/livery, detail tier, lighting). Workshop edits invalidate by content, not catalog ID. A hit never bypasses the aircraft validity contract.
- **Sharing.** Return independent copies of mutable data. Do not reparent the live preview airplane, retain an old simulation, or share damage, smoke, material, audio or light state between flights. Retaining a whole world is a separate, riskier experiment.
- **Requests.** Allow one outstanding request plus the latest queued intent. Retrieve only completed resources; the broker drains obsolete work.
- **Cold `main.tscn`.** Use ordinary `ResourceLoader.load` on a dedicated `Thread` after the preview broker is idle, because nested threaded loading leaked in a 27-case Godot 4.7.2 fixture. Join only after `is_alive()` is false while the main thread keeps pumping frames, since engine callbacks may need the main queue. Instantiate on main. The root-owned helper outlives a departing AppRoot and discards cancelled results. Forced external termination is outside the controlled-Quit guarantee. Requalify on the [current engine pin](../../app/get-godot.sh) before changing loaders. [Evidence](../research/menu-investigations/UI-34c-R5/README.md)
- **Rejected:** a [pre-Home preload](../research/visual-quality-implementation/VQ-01c/loading/scene-warmup-2026-10-21/README.md) delayed Home and introduced exit leaks. Repeated full aircraft validation measured near 16 ms, so it is not a priority.

Engine contracts: [background loading](https://docs.godotengine.org/en/4.7/tutorials/io/background_loading.html), [resource lifetime](https://docs.godotengine.org/en/4.7/classes/class_resource.html), [thread safety](https://docs.godotengine.org/en/4.7/tutorials/performance/thread_safe_apis.html), [Compatibility shader warmup](https://docs.godotengine.org/en/4.7/tutorials/rendering/jitter_stutter.html), [ResourceLoader at the pin](https://github.com/godotengine/godot/blob/cafc17a19/doc/classes/ResourceLoader.xml).

## Selected preparation while Home is visible

Implemented and enabled for native Home (`scene_trim` mode; headless defaults to `off`). In five matched 1080p pairs with a 5 s dwell, median first click-to-ready fell from 7.482 to 1.698 s; warm stayed at 1.35 s. Preparing the session during world construction later cut the immediate-Fly median by 6.8%. Caches and host load were not fully controlled, so this does not accept cold flight in general. [Dwell evidence](../research/menu-investigations/UI-34c-R5/menu-preparation-2026-10-25/README.md) · [Immediate Fly](../research/menu-investigations/UI-34c-R5/immediate-fly-2026-10-28/README.md) · [Primary sources](../research/menu-investigations/UI-34c-R5/menu-prefetch-2026-10-25.md)

- **Gate.** Start only after Home's first real draw, a settled preview and 350 ms of stable intent. Fly adopts the scene job before requesting its own asset. The broker coalesces later preview requests until the scene drains.
- **Numeric job.** Speculation skips unsafe, oversized or busy requests; foreground requests wait for conflicting work instead of duplicating it. Raw output stays private until final validation. A matching pending request starts exactly one solve.
- **Invalidation.** Battery, fuel, start and weather changes notify the owner. Pending A survives A→B→A, completed A can yield to settled B, and a generation change blocks stale publication. Workshop, ground and Natural Random drain preparation before construction.
- **Immediate Fly overlap.** `FlightSession.setup_staged()` prepares a detached session while Main builds the world; Main publishes it at Checking flight. Cancellation drains it, and raw removal hands it to the abandoned-job owner. Main owns its frame waits, so freeing the session cannot suspend Main. A validated finalization may keep its trim even if a later stage is cancelled.
- **Open.** The full native setup/route matrix, cold blocked-preview latency, resulting selection latency and debounce comparison (0/750 ms), and long-duration DT-12. The first request still uses the default-weather/full-fuel order; changing it needs its own parity check. Windows ignores Thread priority, so keep concurrency bounded.

Extend the existing loading probe. Report the full route including dwell, post-click readiness, Home cadence, input latency, blocked preview time, duplicate starts, adopted and discarded work, and RAM/VRAM. Preparation must not delay the first Home, skip validation, keep a live simulation behind the menu or move a hitch to the first sound or effect.

<a id="implemented-presentation-and-instrumentation"></a>

## Feedback and timing instrumentation

**What the bar means.** Startup and flight share a bar that counts completed top-level stages; real substage events nudge it within a segment. It has no time denominator, and a sweep only shows activity. The sweep wraps at the track edge and keeps moving at zero fill. Loading surfaces hold the atmosphere clock fixed so the sweep is the only activity cue. Reduced motion uses a static bar with real fill updates. Cancelling stops the sweep. [Decision](../DECISIONS.md#loading-bars-count-completed-stages-motion-only-shows-activity) · [Stage logic](../../app/ui/flight_loading.gd) · [Bar](../../app/ui/loading_bar.gd) · [Shader](../../app/ui/shaders/brand_atmosphere.gdshader)

**Reading an apparent freeze.**

| What the pilot sees | Likely cause | What discriminates it |
| --- | --- | --- |
| Same words, sweep moving | A long healthy worker wait; fill advances only by stage | Regular draws, and the worker's eventual completion |
| Words, bar and backdrop stop, then resume together | A synchronous builder, engine call, first 3D draw, upload or cleanup held the frame | Callback gaps aligned with draw signals, worker events and thread samples |
| Screen intentionally still, or a real failure | Reduced motion, a terminal error, or a draining cancel | Motion preference, focus, transaction state, last event and outcome |

**Timing receipt.** Home and Fly record stage times in `AppRoot.last_flight_loading`. For Preparing sound, use the debug bridge on Home: `set node=AppRoot prop=trace_flight_sound_preparation value=true`, press Fly, then `eval expr=app.last_flight_loading` at a terminal state. Set it to `false` for the observer-off arm. `sound_preparation_stamps` uses the same monotonic microsecond clock; compare adjacent stamps only for boundaries that occur. Time after `sound_operations_end` is residual work such as companion setup or flight-log creation. [Receipt owner](../../app/app_root.gd) · [Measured operations](../../app/main.gd)

## Diagnose a stall

Use the existing [loading probe](../../research/performance/README.md#homefly-loading-and-lake-geometry), [bridge frame ring](../../tools/debug/README.md#frame-pacing-and-stutter-captures-pt1h-r15), receipts and GOD TEST stage timestamps rather than another harness.

**Set up.** Start at 1920×1080 on Windows with the normal no-argument startup, then the ordinary Home route with Club, Stik, a fixed keyboard profile and a declared start. Record immediate Fly and a 5 s dwell, and the first process entry separately from repeats. The probe overrides the rendered `scene_trim` default to `off`; pass `--prefetch=scene_trim` for production-like runs. Record build identities, physics backend, renderer, sizes, VSync, focus, motion setting, selection and cache state. Reset only campaign-owned caches.

**Measure four intervals.**

| Measure | Start → end | Notes |
| --- | --- | --- |
| Feedback latency | Input → first opaque loading draw; for startup, process launch → first branded image | `feedback_usec` starts inside the accepted launch, so add earlier input and validation cost. |
| Continuity | First visible cover → last covered frame, including both boundary frames | Report count, p50, p95, max, counts over 33/50/100 ms, worst stage and longest frozen duration. A checkpoint span includes waits. |
| Completion and control | Launch → usable Home; Fly → validated candidate, first uncovered draw, first accepted control while focused and unpaused | Record focus holds, rejection, cancellation and failure as separate outcomes. |
| Recovery | Cancel/Back → acknowledgement → worker drained → selection and focus restored; also close → clean exit | An unresponsive app may need an external watchdog. |

**Avoid false readings.**

- An engine draw signal is not proof of a window update. Crash warmup issues two non-swapping `force_draw(false)` calls, and with a render thread `frame_post_draw` can arrive after a flag around them is cleared. Exclude them and keep unmatched callbacks unknown. A callback gap needs a matching external recording before it counts as a visible freeze. On Windows, PresentMon can supply frame events; validate its coverage on the OpenGL path first. [Source studies](../research/loading-screen-responsiveness/2026-11-28-source-studies.md#frames-work-queues-and-readiness)
- Check the observer in a disposable build against a 300 ms main-thread stall, a 1 s worker-only delay, a held animation clock and reduced motion. It should tell all four apart.
- Compare observer-off runs, and take no screenshots or GPU readbacks inside timed runs.
- For nested timings, clip same-thread child spans to the parent and subtract their union. Keep queue time, worker execution and waits separate; do not subtract worker CPU from main-thread wall time.

**Pick one experiment** by blocked time recoverable on that route × frequency. Change only the attributed operation.

| If the trace shows | Try | Keep it only if |
| --- | --- | --- |
| A named builder repeatedly blocks main for over 100 ms | Split one deterministic unit into ordered batches with main-thread attachment at a safe boundary, shared by the staged and synchronous routes. Start near a 4 ms per-frame budget as an experiment; current staging yields after about 12 ms. Do not impose a draw per object. | The named gap goes away and total time, first input and warm routes stay acceptable. A checkpoint around one indivisible call only changes the text shown. |
| Healthy frames, long worker wait | Separate queue, service, retrieval, instantiation and handoff. Compare immediate and settled Fly, retained and missing resources, rapid A→B→A. | Work is not duplicated, Home selection does not stall and total journey time does not grow. |
| Repeated preparation of the same immutable audio loop | Reuse only the measured expensive result, keyed by source/import identity and parameters, with a declared byte cap and eviction point. Each flight keeps its own players, buses and connections. | Memory, stale voices and emitted PCM check out across aircraft change, cancel and quit. A warm gain qualifies only the warm route. |
| Eager wildlife audio acquisition | Acquire durations up front and resolve the clip before its first call. Preserve order and RNG use for a fixed seed. | No late clip, changed sequence, lost diagnostic or first-use hitch. |
| Audio bank initialization or stream priming | Time request, ready, first buffer, first mix and retirement. | Trigger-to-output and opening-flight frame times match the baseline on a real device; dummy audio supports CPU attribution only. |
| CPU arithmetic | Prefer a Godot native or bulk primitive, then one C++/GDExtension function over immutable inputs that returns detached arrays. Include conversion, scheduling and upload in the trial. | The route improves, with parity, cancellation, fallback and package tests. Preserve float64 and solver order. [Policy](../STACK.md#native-backend-policy) |
| Backdrop CPU/GPU cost on a healthy route | Compare the backdrop, live motes off and a plain fill; then one change, such as updating constant uniforms only on resize. A frozen shader clock still runs the fragment shader. | The limiting path improves on a weak GPU and the result passes visual review. |
| First draw or driver cost (UI-34c-R6, VQ) | Compare the loading UI over a simple world, over the covered world and at the first uncovered frame. Separate engine cache, driver cache and unknown page cache. Then exercise one recurring variant in a budgeted covered draw, change one texture import, or test bounded reuse. | The hitch is not hidden by a longer loader or moved into pilot control, and no renderer switch, leak or warm regression results. Hidden nodes do not prove shader readiness. |

For queue changes, include one indivisible unit above 100 ms, a required result among optional ones, a cancel halfway and A→B→A while the old result is pending: exactly one matching result or error must arrive. For resource races, exercise worker-start failure, cache miss, invalid asset and quit during a job. Do not wait for "all pipelines idle" or a fixed number of extra frames. The first-use marker says a previous attempt completed; it does not inspect the driver cache. [Audio sources](../research/loading-screen-responsiveness/2026-11-28-source-studies.md#audio-preparation-and-first-use) · [Intel first use and warmup](../research/god-test/2026-11-22-intel-green-club-screen.md) · [Pipeline cache write policy](../../app/render/pipeline_cache_gate.gd)

## Qualify the presentation (UI-28-R5/R5b)

Compare the same event timeline as **A** the original bar with moving atmosphere, **B** the current wrapping bar with fixed atmosphere, and **C** reduced motion. Use fast warm hits, long healthy waits and a real stall.

- Keep words tied to work. Update the secondary line when a real unit starts or completes, coalesced to once per draw. Use "3 of 8" only for a fixed verified set. Add no ETA, simulated percentage, rotating tips or elapsed-time failure message. Copy should not promise that all later flights are faster.
- Keep Skip available only while it can shorten the intro. After Cancel, disable duplicate input, show "Cancelling…", drain and restore focus.
- Check zero known completions, an unknown total, rapid tiny increments, a skipped unit and a final unit that fails. Reserve completion for a validated handoff.
- Check keyboard, pad, mouse, EN/ES, a long translation, CJK wrapping, text scale to 200%, high contrast, reduced motion, visible focus and screen-reader output. Announce each meaningful stage or error once. Check that the sweep is visible at zero fill at 1080p, native Retina and 720p. [W3C on interaction animation](https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions.html) · [Microsoft progress controls](https://learn.microsoft.com/en-us/windows/apps/develop/ui/controls/progress-controls) · [Presentation studies](../research/loading-screen-responsiveness/2026-11-28-source-studies.md#what-a-player-can-see-and-understand)

**Proposed pilot study** (no data collected). With 8–12 pilots or first-time players and counterbalanced A/B order, show matched short, long-worker and known-stall clips. Ask what is happening, when it seemed frozen and what they can do. Offer C directly to people who use reduced motion. Decide the paired outcome first: advance B to a larger trial if at least two more participants improve than worsen at falsely reporting a freeze on the healthy clip. Reject B for a repeatable misreading of a real stall or of Cancel/Ready, or for motion discomfort. A tie keeps A. Visual treatment can change perceived duration, so report elapsed time too. [Harrison et al.](https://chrisharrison.net/projects/progressbars/ProgBarHarrison.pdf)

## Acceptance and stop conditions

These targets are pending. They extend the [global loading and performance gates](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c).

| Gate | Required evidence |
| --- | --- |
| Feedback and continuity | On the named 1080p host: Fly input → first loading draw ≤100 ms, loading-frame p95 ≤33 ms, and every main-thread slice above 100 ms explained. Report maxima and counts, because percentiles hide rare stalls. |
| Journey | Home usable ≤5 s process-cold / ≤3 s warm; Fly interactive ≤2 s; no flight before readiness. Report validated readiness, first draw and active control separately. A speed claim needs a gain above paired variation and ≥5% on the affected complete workload, or removal of a named reproducible hitch, without regressing Home, warm selection or first use of crash, smoke, audio or controls. |
| Repetition | Freeze source, import and package identities. Run at least five fresh-process pairs and five warm repetitions, alternating A/B and B/A, plus 20 transitions for cadence. Publish paired deltas, tails, failures and missing data. |
| Coverage | 1080p first on named Windows hardware and the Linux UHD 630. Qualify Forward+, Mobile and Compatibility separately. On Apple Silicon Retina record output, drawable and internal 3D pixels. Then above 1080p, 720p last. Cover the procedural Stik, an imported heavy jet and another propulsion family; Club/Green; runway/airborne; day/night; fuel/battery/setup changes; normal and reduced motion; EN/ES; keyboard and gamepad focus. |
| Transaction and lifecycle | Duplicate Fly, rapid selection, cancel and OS close at early and late checkpoints, invalid field/model/aircraft, focus loss and rollback leave no stale workers. No unexplained growth in nodes, RAM or VRAM over 20 transitions. DT-12's 50-cycle/30-minute gate is separate. |
| Software and package | Start with [startup](../../app/tests/test_startup_loading.gd), [loading transaction](../../app/tests/test_flight_loading.gd), [loading surface](../../app/tests/test_flight_loading_surface.gd) and [Home routes](../../app/tests/test_home_staged_routes.gd). Add parity, exact replay and package checks when their owners change. Check ordinary, Natural Random, Workshop and helicopter routing when the shared shell changes. Exercise the no-argument exported start and an exported Fly. Headless tests cover state, not drawn feedback. [Scope](../tools/shared.md#verification-scope) |

No physics tuning belongs in this work, so existing goldens stay as they are. An unavailable platform or a paused sample leaves its gate open.

**Closing the reported freeze.** Improvements may ship while the complaint stays open. To close the Windows Preparing sound hitch, every first and repeated Fly in a matched campaign needs a maximum ordinary window-update gap ≤100 ms across that stage and its boundary frames. Verify captured-output continuity where motion is expected; for reduced motion, use update timestamps, stage delivery and input acknowledgement. Dropped or borderline samples are inconclusive. One repeatable 500 ms hold keeps the route open even if p95 passes. Qualify each route and device separately.

## Delivered steps

| Step | Outcome | Evidence |
| --- | --- | --- |
| UI-34c-R1 | Audit reproduced seconds-long blocking construction after Fly. | [R1](../research/menu-investigations/UI-34c-R1/README.md) |
| UI-34c-R2 | Loading surface, immutable request, duplicate suppression, rollback; later the pre-candidate cancel check. | [R2](../research/menu-investigations/UI-34c-R2/README.md) · [cancel review, row 8](../research/optimization-roi-review-2026-12-04.md) |
| DT-11a + UI-34c-R3 | Shared world/field stages, Main checkpoints, private cold-trim worker. | [R3](../research/menu-investigations/UI-34c-R3/README.md) |
| DT-11a + UI-34c-R4 | Resource handoff, trim reuse and the collision cache. Repeated contacts fell from 228 to 121 ms median; first contacts rose from 230 to 268 ms. | [R4](../research/menu-investigations/UI-34c-R4/README.md) |
| DT-11a + UI-34c-R5 | Dedicated scene thread, fused electric evaluation, preparation while Home is visible. | [R5](../research/menu-investigations/UI-34c-R5/README.md) |
| UI-28-R5, UI-28-R5b | Shared staged bar; the same staged Home build for End flight, End ground vehicle and landscape changes. | [UI-28-R5](../research/menu-investigations/UI-28-R5/README.md) |
| UI-T2, UI-T3 | Reused preview/light and meadow layouts for faster returns. | [Transition measurements](global-performance-visual-quality.md#frame-stalls-and-sustained-fps) |
