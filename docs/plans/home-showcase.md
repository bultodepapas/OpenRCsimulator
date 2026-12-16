# A cinematic, responsive Home

**UI-25-R3 · Proposal · 16 December 2026.** Open on the parked Ugly Stik with the club behind it. As the player looks on, move past the wingtip, rise enough to see the paint across the wing, then ease back to reveal the field. The moment the player compares finishes, give them a steady camera and the same light on both paints. Fly works at every point in the shot.

**Build the moving view and the cheaper menu together.** Keep one camera and the real selected landscape. Spend full detail on the model, its contact with the ground and the scenery that establishes the place. The best early bets are to overlap startup work, keep speculative builds out of visible frames, remove pilot-only rendering and cut the cost of shading the field. A static image is useful only for specific states.

[UI owns Home](../MENU-PLAN.md). CAM and VQ own camera and rendering review, FW and the landscape owners own world data, and UI-34c / DT-11a own launch. These are proposed experiments under the [current priorities](../../ROADMAP.md). No new timings, visual approval or default changes are claimed.

[Shot and controls](#the-shot) · [Ten priority trials](#optimization-shortlist) · [Preparing for Fly](#what-to-prepare-for-fly) · [26 other ideas](#other-ideas-screened) · [Acceptance](#delivery-and-acceptance)

## What Home pays for

Source review started at `2d76dd4de` on main, with concurrent preview, shadow and flight work in the checkout. Freeze a new baseline after those changes settle. Separate four costs when profiling.

| Boundary | What runs today | Implication |
| --- | --- | --- |
| Process start | [Startup](../../app/ui/startup.gd) draws the brand, then loads the shell. Normal unskipped startup waits for the [4.8 s mark](../../app/ui/brand_intro.gd) before instantiating AppRoot. [AppRoot](../../app/app_root.gd) overlaps selected asset I/O with staged world construction, draws the model under cover and allows a nominal [2.5 s extra for predictions](../../app/ui/home_preview_stream.gd). A synchronous build can overrun the deadline before the next check. The normal fade takes 0.65 s. | The two sequential presentation intervals alone total **5.45 s nominally**. Even perfect asset loading cannot meet the 5 s cold or 3 s warm target on that schedule. Separate brand, Skip, reduced motion, first correct draw and first usable input. |
| Parked scene | [HomeScene](../../app/ui/home_scene.gd) uses [World](../../app/render/world/world.gd) and the [landscape adapter](../../app/landscapes/catalog.gd). It poses a visual model, shadow and lights. `_frame_aircraft` fits the camera, updates World at **37 s**, then refreshes aircraft lighting. This happens on framing events. | The scene has no continuously stepping flight, crash director, live flight HUD or flight recorder. Its root 3D view still draws, and child effects can process. Calling the whole framing path on every orbit frame would introduce work. |
| Options and browsing | [ScreenStack](../../app/ui/screen_stack.gd) deactivates the lower [screen](../../app/ui/screen.gd). Its 3D sibling survives. `_home_stream_visible` admits prediction under several dialogs. [HomeRenderBudget](../../app/render/home_render_budget.gd) restores the player's scale when Home loses top position. | A side panel can expose a more expensive background just as widgets are built. Test the gallery separately. Its [0.18 dim](../../app/ui/livery_picker.gd) leaves the model in plain view. |
| Preparation and Fly | [HomeFlightPreparation](../../app/ui/home_flight_preparation.gd) can pre-load `main.tscn` and request trim after a Home draw and 350 ms of stable eligible intent. [prepare_menu_trim](../../app/sim/flight_session.gd) makes and frees a temporary session before acquiring private numeric work. [Main](../../app/main.gd) installs contacts and crash presentation on flight entry. | Count script loading, temporary setup, worker CPU and actual simulation ticks separately. Keep Home at zero live ticks. [Lake geometry](../../app/render/lake/lake_world.gd) still needs validated ground surfaces. |

**How much physics can actually be deferred?** At the starting revision, a static walk from `app/app_root.gd` reached 542 scripts including the root, 125 under `physics/` or `sim/`. For reproduction, scan tracked `app/*.gd` recursively, remove text from the first `#` on each line, follow literal `preload("res://…gd")` edges and count unique paths. Dropping the direct edge to `flight_session.gd` removed **zero** paths. Removing it also from [preferences](../../app/app_state/preferences.gd) and [Home](../../app/ui/home.gd) still removed zero. Only after also cutting [Creator trial](../../app/workshop/creator/trial.gd) and [Workshop qualification](../../app/workshop/start_qualification.gd) did 46 paths disappear, 45 in physics or simulation. This is a dependency estimate. Dynamic loads, other entry points, compiled package costs and actual allocations require tracing. Preserve start eligibility and invalid-data refusals.

**Crash work has two different costs.** The flight director is absent, yet the shared [aircraft builder](../../app/render/airplane.gd) still validates and tags [Extra 300 EP crash sections](../../app/aircraft/extra_300_electric_crash.gd) on a parked build. Intact scenery also stores damage ranges. Time those setup operations separately. If material, let the owners separate validation from flight-only annotations in trial 14. Preserve rejection of malformed models and verify the first impact after Fly.

### Evidence that changes the order

| Recorded workload | Observation | Decision for this plan |
| --- | --- | --- |
| [Intel UHD 630, Club, Compatibility, virtual 1080p at 75%](../research/god-test/2026-11-22-intel-green-club-screen.md#default-home-view) | Default view took about 40 ms median. Looking toward the lake took about 25 ms. Flat ground saved 9.21 ms in the default view, hiding trees 3.78 ms and hiding birds 0.13 ms. [Simple ground](../research/god-test/2026-11-22-intel-green-club-screen.md#23-november--player-graphics-options-on-primis) saved 8.67 ms but had five gaps over 50 ms. | Test turf first, then trees. A camera turn alone can masquerade as an optimization. Those diagnostic savings overlap. |
| [RTX 3060 Ti, 1080p, still Stik](../research/menu-investigations/2026-12-12-menu-performance/README.md) | 430 visible 3D calls per frame in the initial trial. Five pairs at an experimental 30 FPS saved 25% root GPU time and 5.93 W, with later p95 input dispatch. A held texture took about 4.4 versus 205 ms of GPU work per second but **still showed the Stik after selecting the Corsair**. | Keep the orbit live. Check the first visible pixels after every wake. Leave the cap experimental. |
| [M1, Mobile/Metal, 2880×1800 window](../research/god-test/2026-12-12-angela-standard/README.md#home-settings-and-paint) | Single observed action-to-draw times included Settings 348 ms, Controls 270 ms and Workshop 2.853 s. [Wider prediction under Settings](../research/menu-investigations/2026-12-13-home-wide-m1/README.md) improved a later resource wait but raised idle p95 gaps from about 25 to 29 ms. | Measure opening the panel, using it and the next selection together. Internal pixels and scanout were unqualified. |
| [RTX 3090, Forward+, staged probe](../research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md#first-implemented-steps) | Returning arrow median fell from 419 to 29 ms while p95 remained 973 ms. Observed cold builds ranged from 49 ms to 1.06 s. Two staged neighbours added about 0.9 s under cover. | Preserve useful predictions. A 1.2 s quiet period cannot make a one-second synchronous job fit a moving shot. This probe bypassed the brand and used reference preparation. |

## The shot

Use the [UI-40 Home still](../research/menu-investigations/UI-40/captures/after-home.jpg) for the opening relationship between plane, windsock and shelter. The [Hangar still](../research/menu-investigations/UI-40/captures/after-hangar.jpg) shows why a fixed left margin can lose a wingtip. Both are historical composition references.

[Gran Turismo's Scapes photography lesson](https://www.gran-turismo.com/gb/gt7/apex/how_to_get_started/in_game/03) suggests scouting small changes of height and angle for silhouette. [DJI's filming guide](https://store.dji.com/event/content-how-to-use-a-zoom-camera) uses layered parallax to give rotation depth. Let the grass pass quickly below the gear while the pavilion drifts slowly against the trees. Borrow the separate path and aim controls of a [camera rail](https://dev.epicgames.com/documentation/en-us/unreal-engine/camera-rigs?application_version=4.27). Keep the aircraft still, the horizon level and both model and distant field in focus. No handheld noise, automatic lens zoom, cuts, blur or artificial prop rotation.

### First Club take

Prototype this **128-second continuous orbit**. Times are seconds of travel at full playback speed. The first phase uses the existing 32° fit azimuth and 40° vertical FOV. The camera pulls back by up to 10% at mid-lap to give the landscape room, then draws close enough to read the finish on the return.

| Time | Fit azimuth | Downward pitch | Direction for the shot |
| ---: | ---: | ---: | --- |
| 0 s | 32° | 9.1° | Open three-quarter. Keep the wheels, prop, shelter and runway diagonal distinct. |
| 16 s | −5° | 12.5° | Rise past the side. Separate the fin from the windsock and read the fuselage. |
| 32 s | −58° | 10.4° | Round the tail and let the far wing emerge as the view widens. |
| 48–64 s | −111° to −148° | 8.3° to 11.7° | Open the northeast view. Look for water or the meadow in the gap above the wing. |
| 80 s | −185° | 14.3° | Near the crest, read the opposite wing's graphics. Hold the horizon below the header. |
| 96–112 s | −238° to −291° | 10.4° to 6.5° | Drift lower past the opposite flank and nose. Let the landing gear establish scale. |
| 128 s | −328° | 9.1° | Match opening position, velocity and acceleration through the loop. |

The [runway](../../app/data/fields/default.json) puts the parked root near north 15 m, east 7 m. The [lake origin](../../app/data/fields/lake.json) lies about 51° east of north from there. In the [fit convention](../../app/ui/home_presentation.gd) the optical heading is azimuth + 180°, crossing that bearing near 55 s. Scout several seconds either side for actual water visibility, terrain occlusion and overlap with the model. Use the [field postcards](../../app/scenery/postcards.gd) to choose landmarks. These are shot intentions, pending captures.

For normalized travel `u`, divide accumulated travel seconds by 128 and wrap at one. Use radians inside the trigonometric functions. The following starting curves give a continuous 2.03–3.60°/s pan, with a gentle rise and descent. They are tuning inputs.

```text
azimuth_deg = site_start_deg - 360u + 8 sin(4πu)
pitch_deg   = degrees(atan(0.16)) + 3 sin(4πu) + 1.3 (1 - cos(2πu))
pullback    = 1 + 0.05 (1 - cos(2πu))
```

- **Fit the shot before playing it.** Generalize the existing eight-corner off-axis solve using the installed parked transform, cached bounds and [vertical FOV policy](https://docs.godotengine.org/en/stable/classes/class_camera3d.html). Start with the [38–48% width goal at 16:9](menu-redesign.md#framing-contract). Derive the usable rectangle from visible controls after layout in viewport coordinates, including the top bar, rail, detail panel, Hangar, paint panel, bottom action and focus outlines. Inset by 2% of the shorter side. Keep the whole silhouette, including rotor, prop and gear, ahead of the near plane. If too little room remains, compact the panel or offer a static unobscured inspection view. Preserve model scale and contact.
- **Avoid a breathing zoom.** For each geometry, field and layout revision, sample minimum safe distances around the route at 2° intervals off the input path. Fit a smooth periodic upper envelope, then apply the pullback. Check intermediate poses at 0.25° or finer, including tube-like blimps and long rotors. Use the existing distance floors as a starting point. Keep a cheap exact corner guard at runtime. A recurring guard correction fails the path. Hold the valid still while planning, bound the work per frame and discard obsolete plans.
- **Keep the eye clear.** Test the swept eye, near-plane corners and sightlines to the subject against local surface heights and conservative render bounds for nearby opaque scenery. Include grass at the low point, barriers, tree cards and the raised runway. Never build the flight collision inventory for this. If a sector fails, shorten to a surveyed arc, ease to rest before returning at a different height, or use the existing still. No sudden boom retractions. Inspect sky glare, fence tangencies and shadow shimmer in motion.
- **Art-direct by site.** Start Club with the full loop. Try a lower, tighter arc over [Green's grass strip](../../app/landscapes/green_paradise/landscape.gd). Start [Kyoto](../../app/landscapes/kyoto_pontocho/landscape.gd) at its authored 204° with a ±20° riverfront trial. Keep [calibrated photo sites](../../app/landscapes/phoenix_flight.gd) on their fixed-eye route outside the ordinary Home selector. Default an unfamiliar site to its still until reviewed.

### Interaction and camera ownership

AppRoot supplies route, focus, display trial and activity state. Home and the gallery supply a layout revision and exclusion rectangles. HomeScene owns one small camera controller and the existing Camera3D. Use Godot's built-in transforms and projection, with GDScript for UI policy. The [flight rig](camera-views.md) keeps its own settings and history.

| Event | Camera and draw policy |
| --- | --- |
| First usable Home | Show the fitted still immediately. After 1.5 s free of deliberate input, ease speed from zero over 1.2 s. Integrate a smooth speed ramp such as `6x⁵ − 15x⁴ + 10x³`. Never gate controls on motion. |
| Navigation, text entry or option edits | Ease speed to zero over 0.4 s for ordinary focus movement. Ignore raw stick drift and tiny pointer jitter. Freeze immediately for comparison, a pending preview, an edit requiring a new pose or a modal. Resume from the saved phase after quiet. |
| Hangar or Change skin | Hold one angle. Refit once for the panel if required. Keep light, exposure, zoom and pose identical across compatible paints. Offer explicit previous/next inspection views for side, top three-quarter and opposite side. Retain that angle across try-ons. Keyboard and pad focus remain with the picker. |
| New geometry | Fit before publication. Keep the angle and screen anchor where safe. For a blimp → quad size change, cut once to the correctly fitted model on the same draw, with no zoom chase or additional wait. Reset temporal history once for the cut. A failed load keeps the last correct image with a retry indication. |
| Field, resize or text reflow | Rebase at the authored start on a new site. Refit immediately on layout changes and resume only when the swept path is safe. Preserve temporal history during smooth travel. |
| Help, Settings, Controls, Workshop or loss of focus | Stop travel. Distinguish a visible dimmed background from full occlusion. Preserve live previews on edits. On restore, refresh before exposure and discard elapsed hidden time. |
| Fly, Cancel, failed launch, Back or Quit | Stop before handoff. Release display overrides. No camera callback may act on a detached world. On rollback rebind to the current scene, restore the last valid framing and focus, then allow motion. A fresh Home starts on its opening still. |

Use a Home-only elapsed presentation time, advancing on visible frames. Clamp isolated long gaps to 50 ms with no catch-up. Provide deterministic phase seeking for tools. Keep headless, direct flight and existing still captures unchanged. Add **Home camera · Cinematic / Still** under Interface, with live preview and existing persistence, translation and rollback rules. [Reduced motion](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/117) always wins, including before the first draw. Stop at the current safe pose immediately when enabled. Respect explicit Still across restarts.

## Optimization shortlist

Of 36 candidates, advance the first ten to separate, reversible trials. Rank by evidence of player-visible delay, frequency, potential savings across devices and risk to the selected image or launch. The order below is the proposed order of investment. The camera safeguards in 3 and 4 precede any moving default. Reserve larger projects for confirmed costs.

| Rank | Trial and owner | Why it earns a trial | Effort and decisive measurement |
| ---: | --- | --- | --- |
| 1 | Overlap Home with the brand, UI-28 | Removes a guaranteed serial wait on every ordinary start. | High · launch to usable Home and worst intro gap |
| 2 | Budget optional work against real frame headroom, UI-05 / UI-39 | A single predicted build can stall many frames. | Medium · orbit p99, first press and next correct draw |
| 3 | Separate camera motion from world and model updates, UI-25 / CAM | Prevents multiplied setup, geometry and light work. | Medium · CPU per frame and zero unwanted rebuilds |
| 4 | Omit pilot eye effects and their skyline preparation, SUN-09 / FW | A moving eye can keep generating new skyline jobs. | Medium · field startup, worker joins and glare parity review |
| 5 | Preserve near turf and simplify distant shading, VQ | Largest measured lever on integrated graphics. | High · GPU time by angle, grass shimmer and p99 |
| 6 | Reuse stable 3D views behind translucent menus, UI / VQ | Long reading and editing sessions can redraw the same expensive view. | High · GPU time per second, memory and first correct reveal |
| 7 | Build the visible page first, UI-24 / UI-15 | Repeated heavyweight Settings and Controls openings. | Medium · first usable panel, first tab visit and reopen |
| 8 | Share immutable field products, FW / DT-11a | Repeated builds span startup, field changes, Fly and return. | High · whole journey, peak residency and rollback |
| 9 | Reduce distant scenery submissions, SC / VQ | Wide angles expose foliage and many small batches. | High · worst-sector GPU, draws and silhouette quality |
| 10 | Keep gallery and option changes local, UI-40 | Preserves immediate comparison and prevents unnecessary redraw work. | Medium · first focus, try-on, Apply and Revert |

### 1 and 2 · Protect the first frame and every frame after it

Start the existing staged Home path as soon as the shell load finishes under the intro. Separate the start of construction from releasing input. Keep the skip listener, audio, progress, close ownership and held-input guard valid throughout. Test ending the intro with a short, interruptible dissolve as soon as the first correct frame is ready. Overlap alone leaves the nominal 5.45 s floor if the entire intro and fade remain mandatory. Preserve the full brand sequence as the comparison. Report the ordinary unskipped result even if Skip passes.

Compare the current optional cover allowance with **zero extra wait**. Keep useful work that fits inside mandatory stages. Once interactive, service cancellation and input first, current selection or accepted launch next, then eligible selected preparation. Let the existing broker choose predictions with the remaining capacity. Orbit motion never resets intent timers. While browsing, selection retains priority over speculative flight setup.

Trial one small optional main-thread task per frame, starting with thumbnail and field preparation. Admit it when its measured upper cost fits `min(1 ms, target interval − recent p95 busy time − 2 ms reserve)`. Check CPU and GPU headroom separately where available, exclude VSync waits and skip new optional tasks when uncertain or under pressure. Demand always proceeds. Continue draining owned requests.

**Do not apply that limit to today's whole predicted models.** Even 49 ms exceeds the allowance. First log hypothetical admissions beside the existing policy. Extend the limit to model builds only after UI-39 can yield between bounded chunks or produce detached data safely with a measured final attachment. Compare useful hits, late guesses, memory pressure, p95 next selection, first Fly and orbit gaps together. Retain the current policy if browsing regresses.

**Coordination with the switching work.** [UI-39-S1…S9](instant-home-vehicle-switching.md#7-desktop-follow-up-steps) owns build costs, model capacity, shelf lifetime, geometry records, hidden warmup, prediction order, coalescing and paint application. Agree on an allowance for optional work and consume its published visual identity and bounds. Keep the previous selection valid until publication. No second cache, loader, paint chooser or writer. Rebaseline with the integrated changes and keep their settings identical across comparisons. Edits to HomeScene or the fit helper affect the [preview derivation digest](../../app/addons/home_preview_export/source_digest.gd). Coordinate regeneration and package verification with that owner before comparing cache hits.

### 3 and 4 · Make camera travel cheap

Split the event-driven bind and fit path from the per-frame pose update. During a steady sweep, write the camera transform and update only genuinely view-dependent consumers such as lamp distance, visible glare, LOD and listener position. Hold exposure at the opening solution for a given lighting setup, then recompute on the relevant presentation change. Compare night crops. [World.adapt](../../app/render/world/world.gd) has zero elapsed time at a fixed clock. Keep [shader time](../../app/render/AGENTS.md), weather, RGB phase and the 240 Hz simulation independent. Require zero mesh walks, light-layout searches, shadow rebindings, world rebuilds or preference writes caused by travel.

Today [SunGlare](../../app/render/landscape_upgrade/sun_glare.gd) defaults to pilot-eye optics. Moving more than 2 m from a [skyline](../../app/render/sun/skyline.gd) origin can join its last worker and rebuild. Trial Home lens optics first. Review the extra ghost pass against a subdued Home veil with no retinal afterimage. If no Home consumer uses the eye skyline, bypass [Field's source capture](../../app/render/field.gd) too. Count captures, retained mesh arrays, jobs and joins. Require zero on that route and unchanged pilot occlusion after Fly. Keep the solar disc, clouds, lighting direction and shadow contact consistent.

### 5, 8 and 9 · Build less landscape and shade it once

Pass a Home presentation purpose through the existing staged and synchronous field builders. Default all other callers to their existing behavior. Do not toggle process-wide [field preferences](../../app/render/field_detail_preferences.gd) to implement a temporary Home tier.

1. **Turf.** Compare current Full and Simple at fixed scale. [World.ground_share](../../app/render/world/world.gd) puts about 72% of the frame below the horizon at the opening, 85% at 80 s and 66% at 112 s. These geometric estimates identify useful test angles. Measure actual overdraw separately. Trial baking static parcel boundaries, path wear and macro colour into a mipmapped field texture. Keep near detail, runway edges, bank cuts, lighting and model contact live. Use a bounded material variant, with no new synchronous generation on startup.
2. **Field reuse.** Extend the role of [WorldResourceHold](../../app/render/world/world_resource_hold.gd), which already holds disk-backed resources through returns. Start with one measured generated cost such as static scenery cell geometry or meadow placement beyond existing layout reuse. Prefer a build-time product for stock fields. Key it by source bytes, generator, placement seed, exclusions, detail and relevant lighting or import inputs. Cap by bytes including in-flight copies. Rebuild normally on a miss. Keep materials, shadow state, damage, audio and tree nodes private. Include the peak while rollback Home and candidate coexist.
3. **Distant detail.** Determine the union of views, shadow casters and reflection contributors across approved poses. A full circle can need every compass direction. Start with [treeline](../../app/render/treeline.gd) overdraw and [scenery cells](../../app/scenery/scenery.gd). Compare smaller spatial batches with merged distant groups using [hierarchical LOD](https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html). Pick stable levels across the small travel range, protect pavilion, windsock and skyline silhouettes, and retain selected quality overrides. Omit only proven invisible work before construction. No change to collision or field identity.

### 6 · Spend according to actual visibility

[Help](../../app/ui/help_screen.gd), Settings, Controls and Workshop dim the world by 0.55, 0.58, 0.56 and 0.72 respectively. Treat all four as visible until coverage is proven. The opaque Fly screen has little opportunity here because AppRoot already detaches Home after its first loading checkpoint. Focus the trial on long, unchanged views under panels. Measure the break-even dwell including capture, extra memory, composition and wake.

| Surface | Rendering action | Work that must continue |
| --- | --- | --- |
| Live orbit or active gallery | Keep the normal live target. No idle cap during movement, pending work or feedback. | Input, lighting edits and current preview publication |
| Dimmed dialog, Still or reduced motion | Freeze the camera first. If repeated draws dominate, compare the existing opt-in cap with a validated retained view only after settlement. | Native-resolution UI, audio, focus, display watchdog and required jobs |
| Verified full opaque replacement or minimized window | Trial suppressing Home 3D submissions and its subordinate passes. Check Workshop borders and transparency before classifying it. | Top screen, capture and loading acknowledgements, cancellation, device events, audio policy and worker drains |
| Focus lost but window still visible | Stop travel and new guesses. Leave a valid visible image. | Recovery, display rollback, outstanding ownership and input releases |

Compare live drawing with a [one-shot viewport](https://docs.godotengine.org/en/stable/classes/class_subviewport.html) using the [retained frame contract](menu-performance.md#32--retain-one-validated-home-frame). Never disable the shared root 3D route across a candidate draw. Require target-specific draw confirmation against world, geometry, paint, camera, lighting, late scenery, display policy and size generations. Protect the displayed texture from pending writes. Fall back to live on any uncertainty, temporal reconstruction, graphics preview or capture. Preserve HDR, listener and current camera ownership. Reproduce the failed Stik → Corsair case before attempting this.

Keep [HomeRenderBudget](../../app/render/home_render_budget.gd) as sole Home scale writer. Its first confirmed reduction takes at least 450 frames including settling, two slow windows and comparison, or 7.5 s at 60 FPS. A 1.5 s opening cannot supply that evidence. Trial monitoring for sustained misses during travel. On two slow windows, ease to a composed stop and run the existing comparison from scratch at that pose. Keep controls live. Resume only if cadence recovers. Otherwise stay still for that visit and retain normal adaptation. Measure time moving and reject repeated stops.

Discard samples across edits and roll back unproven steps. Never judge a scale change against a different landscape sector, loading stall, idle cap or hidden interval. Keep existing bilinear and FSR 1 eligibility, the latest player policy and restoration on cover or exit.

### 7 and 10 · Keep options and skins responsive

- [Settings](../../app/ui/settings_screen.gd) constructs several categories together. Keep one complete draft and validation model, build the active controls first, then materialize heavy pages on demand or within measured slack. Preserve GPU capability updates, Keep/Revert, the 15-second deadline and immediate language changes. On [Controls](../../app/ui/controller_setup.gd), separate building mapping rows from device discovery and live calibration. A first tab that inherits the original stall fails.
- The gallery already loads the selected thumbnail first, one synchronous texture per frame, and updates the two changed cards. Prioritize visible rows next, reserve space for captions and cancel invisible work after scroll or close. Use the existing broker if a measured upload blocks. Focus and hover only provide hints. A real selection can update paint, never the camera phase. Test factory, favourite, retry, custom archive and immediate Fly.
- Distinguish edits affecting text, layout, preview materials, sky and the field itself. Keep the volume-only fast path. For an interface edit, avoid reapplying unchanged graphics policy unless the viewport actually changed. Coalesce same-frame visual invalidations while retaining every accepted preference and save error. Reuse `refresh_presentation` for same-field time changes. Keep the staged replacement, focus return and rollback for different fields.

## What to prepare for Fly

Keep the existing [selected preparation and cancellation contract](home-to-flight-loading.md#selected-preparation-while-home-is-visible). In the [five-second dwell study](home-to-flight-loading.md#selected-preparation-while-home-is-visible), five matched 1080p pairs showed a median first click-to-ready improvement from 7.482 to 1.698 s with preparation. That evidence covers the combined path on that setup. It leaves the individual value of trim open. Compare immediate Fly, 350 ms, 2 s, 5 s and a full lap. Separate scene-only, trim-only, combined and off. Measure from process launch as well as the click.

| When | Eligible work | Stop or reject when |
| --- | --- | --- |
| Under the intro | Selected visual, needed field products and actual first Home draw. | Skip or a ready Home ends optional waiting. A [previous early flight preload](../research/visual-quality-implementation/VQ-01c/loading/scene-warmup-2026-10-21/README.md) delayed Home and left warnings. |
| Stable eligible selection | Existing dedicated [scene loader](../../app/ui/flight_scene_load.gd) and exact private trim. Trial one measured, immutable missing flight input at a time. | Browsing, interruption, memory pressure, changed identity or contention stops new speculation. Never advance selection RNG, write paint history or publish a speculative session. |
| After accepted Fly | Acknowledge input, adopt matching work and show the opaque cover. Complete validation, contacts, audio, crash readiness and first covered draw. | Recheck cancellation after each wait. Reject stale setups, release optional resources and restore the exact prior selection and focus on failure. No new first-use hitch on throttle, impact or sound. |

Keep the two-resource broker, exact trim bounds and route-specific handling of helicopters, driving, FPV, airship, Workshop and Natural Random. Match immutable arguments and revisions, including fuel, start, field and weather where applicable. Match trim by the solver's actual key. Never reparent a preview into flight. Use detached worker inputs, poll readiness, drain each token once and attach on main. [Godot background loading](https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html) and [thread safety](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html) explain the hazards. Recheck behavior on the [pinned engine](../../app/get-godot.sh).

## Other ideas screened

These 26 alternatives complete the 36-candidate review. Promote one only when its trigger is observed. The last four are rejected for this design.

| # | Candidate | Trigger or reason to defer |
| ---: | --- | --- |
| 11 | Decouple the five eager session dependencies described above through a small shared start-capability API and lazy trial entry. | Shell parsing dominates. Check that later trim and immediate Fly do not stall. |
| 12 | Move the opt-in debug bridge behind a lightweight request check. | Removing its direct preload isolated 14 paths in the same static scan. Measure ordinary exported startup and preserve early diagnostic attachment. |
| 13 | Extract help text providers from the three vehicle HUD imports in AppRoot. | Script loading dominates. Verify all mapped controls and locales against actual activities. |
| 14 | Defer wreck annotations and [damage range snapshots](../../app/scenery/damage_batches.gd) for intact Home visuals. | Count copied ranges first. The pristine mesh is a reference. Keep rig validation, shadow grouping IDs and flight breakage intact. |
| 15 | Precompute a checked stock [ambience loop](../../app/scenery/ambience_player.gd) or let its current worker outlive a departing player. | Early Fly blocks on synthesis or exit join. Check mute, seed, panning and single playback. |
| 16 | Sleep [bird polling](../../app/scenery/birds/birds_runtime.gd) after the fixed-clock transition settles. | CPU trace warrants it. Wake on sky, cloud and preference changes. |
| 17 | Refresh [lake probe](../../app/render/lake/lake_reflection.gd) inputs by revision. | Signature polling dominates. The normal cubemap already refreshes on change. |
| 18 | Limit optional [planar reflections](../../app/render/lake/lake_planar_reflection.gd) by visible water area. | Only if this separate High mode is active and measured. Check reflection lag and bank edges. |
| 19 | Cache static sky radiance for the selected lighting revision. | Repeated expensive sky passes occur at a fixed clock. Retain cloud, moon and weather edits. |
| 20 | Cull night lamp contributions outside the entire allowed camera range. | Night GPU cost dominates. Retain fixtures, glow, navigation lights and spill on the model. |
| 21 | Eliminate repeated parked shadow-mask submissions on unchanged inputs. | Prove repeats first. [Projected shadows](../../app/render/projected_shadow.gd) already support one-shot updates. |
| 22 | Bake distant terrain and skyline into a depth-aware background layer. | Far geometry still dominates after LOD. Reject swimming, broken parallax or excessive time-of-day variants. |
| 23 | Stream the next landscape sector ahead of the camera. | A complete field cannot fit. Require a seamless resident fallback, including after inspection jumps. |
| 24 | Reduce Home-only MSAA under a separately selected economy preset. | Pixel cost remains high. Check thin wires, markings, prop edges and restoration. |
| 25 | Render only the uncovered 3D rectangle beside a truly opaque rail. | Large opaque area and useful fill savings. Recheck projection, glare, depth and UI transitions. |
| 26 | Prewarm only missing field pipelines at actual display formats. | Cold trace identifies variants. Check the [Forward+ and Mobile distinction](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html). Compatibility needs an actual covered draw. |
| 27 | Lazy-build Help key tables by family and tab. | Help opening remains slow. Verify indicators, keyboard layout and first Radio visit. |
| 28 | Stage Workshop entry behind immediate feedback, separating prep drain, script load, library and preview. | Attribute its long first opening. Protect draft recovery and trial admission. |
| 29 | Keep only visible Hangar rows alive on very large rosters. | Layout dominates on an expanded catalog. Existing selection updates already localize work. |
| 30 | Prepare immutable audio-bank metadata for the selected powertrain. | [Launch spans](loading-screen-responsiveness.md) isolate bank I/O. Keep voices and actual mixer activation in flight. |
| 31 | Prepare a detached stock contact inventory after sustained intent. | Preparing contacts dominates. [The cache](../../app/scenery/collision_world.gd) bypasses workers. Require exact main-thread validation and publication, existing bounds, native identity and replay parity. |
| 32 | Move a proven hot field-generation loop into a shared native batch. | Pure CPU generation still dominates after reuse. Compare total transfer cost, matching outputs and portable fallback. |
| 33 | Keep a running, paused flight behind Home. | Reject. It retains mutable state, competes for resources and complicates cancellation. |
| 34 | Preload every field, aircraft and paint. | Reject. It competes with real requests and consumes scarce graphics memory. |
| 35 | Replace the moving world with a flat looping video. | Reject. It loses correct parallax, lighting edits, custom paints and selectable landscapes. |
| 36 | Apply a permanent 30 FPS cap to every menu. | Reject. It couples input latency and motion cadence and can distort resolution trials. |

## Delivery and acceptance

1. **Baseline.** Freeze source, imports, engine, package, cache state, private profile, actual renderer, GPU, driver, refresh, cap, VSync, power and audio. Use the [menu observers](../../research/performance/menu_idle/README.md), [switch probe](../../research/performance/README.md#home-vehicle-and-paint-switching) and [loading probe](../../research/performance/README.md#homefly-loading-and-lake-geometry). Capture ordinary startup externally. Extend these observers with phase, camera transform, selected and displayed identities, pending work and visibility state. Separate timing runs from readbacks.
2. **Camera prototype.** Behind an independent switch, compare the current still, the orbit at current quality, the same orbit with each optimization, then optimized Still. Seek identical phases for paired views. Record two complete laps, the seam, first 10 s and wake at 30/60/120 Hz. Inspect with UI visible and invite blinded comparison of silhouette, field recognition, comfort while reading and ability to distinguish finishes. Reject clipped parts, clipping through scenery, exposure pumping, abrupt acceleration, visible LOD swaps or a camera jump on try-on.
3. **Optimize one cause at a time.** Trial 1 and 2 independently. Pair 3 and 4 with camera qualification. Choose 5–10 by the measured dominant cost. Require the [menu performance gate](menu-performance.md#phase-5--qualification-and-rollback) against each parent and again against the frozen baseline. Keep a gain beyond variation of at least 5% on the affected complete workload or elimination of a reproducible hitch or memory defect. Revert any loss in first response, correct draw, first flight use, cleanup or clarity. Retain the static, live-rendered path as an independent fallback.
4. **Exercise the real journeys.** Stik first, then a heavy imported jet, Corsair alternate scene, compatible repaint, custom skin, helicopter, quad, truck and blimp. Sweep the live roster for framing. Include Club, Green and supported Kyoto combinations, day, dusk and night. Try rapid A → B → A during a sky edit, favorite and retry, panel close mid-load, reflow at 200%, language change, disconnect, Alt-Tab, minimize, Keep/Revert/timeout, double Fly/Drive, cancel, failed start, trial return and Quit. Include settings over Pause as a negative control. Preserve real keyboard, controller and radio behavior.
5. **Measure on target.** Start at 1920×1080 on discrete and integrated graphics, then higher resolutions, then 720p. Include narrow, 4:3 and ultrawide layouts. On [Apple Silicon Retina](apple-silicon-performance.md), target native panel pixels first. Record output, drawable and internal 3D sizes separately. Cover actual Forward+, Mobile/Metal and Compatibility. Alternate at least five fresh-process pairs and five warm repetitions, 20 transitions and the separate 50-cycle/30-minute soak. Preserve the switch plan's sample requirements. Verify supported native flight selection and fallback separately.

| Result | Proposed pass condition or existing target |
| --- | --- |
| Camera and cadence | At 60 Hz target 16.7 ms frames, p95 gap ≤33.4 ms and zero orbit-attributable gaps above 50 ms. Check the [≤1 ms p95 incremental motion target](menu-redesign.md#performance-and-release) over at least 300 warm frames against matched static poses. Report p50/p95/p99/max by sector, counts above 33/50/100 ms, CPU and GPU busy ms/s, watts where available and peak RAM/VRAM. Seek matching phases across frame rates. Check actual first changed pixels and input-to-display latency separately from engine callbacks. |
| Interaction | [Switch gates](instant-home-vehicle-switching.md#what-counts-as-instant) at ≥60 Hz include p95 ≤33 ms for feedback, ≤50 ms for prepared draws and ≤100 ms per first stock or burst-final class. Report first focusable panel, thumbnail, complete model and save status separately. A stale, blank, obscured or secretly downgraded draw fails. |
| Startup and handoff | [Usable Home ≤5 s cold / ≤3 s warm, loading feedback ≤100 ms, loading-frame p95 ≤33 ms, interactive Fly ≤2 s](home-to-flight-loading.md#acceptance-and-stop-conditions). No Home simulation steps, duplicate solve, skipped validation, orphaned job, stale camera, lost focus or retained memory growth. Confirm control and first-use audio, smoke and impact after reveal. |

Extend [framing](../../app/tests/test_home_presentation.gd), [layout](../../app/tests/test_ui_home_layout.gd), [budget](../../app/tests/test_home_render_budget.gd), [gallery](../../app/tests/test_livery_picker.gd), [paint](../../app/tests/test_home_parked_paint.gd), [startup](../../app/tests/test_brand_startup.gd), [staged routes](../../app/tests/test_home_staged_routes.gd), [preparation](../../app/tests/test_home_flight_preparation.gd) and [cancellation](../../app/tests/test_flight_loading_cancel_wait.gd). Include a deliberately stale draw and an interrupted scale trial as negative controls in disposable fixtures. Follow [verification scope](../tools/shared.md#verification-scope). Headless results establish state and ownership. Motion, actual displayed paint, energy and player preference require separate rendered and human evidence.
