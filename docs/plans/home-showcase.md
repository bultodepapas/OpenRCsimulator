# A cinematic, responsive Home

**UI-25-R3.** Home opens on the parked aircraft at the club. After a short quiet period the camera moves past the wingtip, rises to show the paint, then widens to the field. Any input settles it. In the paint gallery the camera and light stay the same across finishes. Fly works at every point.

**Status.** The moving camera, pit table, mouse inspection and overlapped startup are implemented and on by default in ordinary graphical launches. Target-hardware performance, full scenery in motion and visual review are open.

[UI](../MENU-PLAN.md) owns Home. CAM and VQ own camera and rendering review, FW and the landscape owners own world data, UI-34c / DT-11a own launch, and [UI-39](instant-home-vehicle-switching.md) owns model staging and cache policy.

## Current implementation

- **Camera.** The [controller](../../app/ui/home_showcase.gd) runs one 128 s orbit at Club, a ±65° arc at Green and ±20° at Kyoto. It starts after 1.5 s without input, ramps up over 1.2 s and eases out over 0.4 s. It travels only on the Home Flight page and stops for a panel, preview change, focus loss or handoff. Long gaps never cause a jump. When a model or panel leaves too little room, it follows an arc along the clearing.
- **Setting.** **Settings → Interface → Home camera** offers Cinematic (default) and Static. Reduced motion always wins. `OPENRC_HOME_SHOWCASE=off` restores the original framing. Headless, script, movie and technical-argument routes use fixed framing.
- **Inspection.** [Drag and zoom](../FIRST-LAUNCH.md#3-fly) work in both modes and with reduced motion. In Change skin, **View** cycles four fixed angles and keeps the angle across try-ons. Below the deck or outside the clearing only the aircraft layer is drawn. No collision bodies, second viewport or simulation steps are involved.
- **Startup.** The intro stages Home as soon as the shell is loaded, skips the extra wait for predictions and dissolves over 0.20 s (0.15 s with reduced motion). `OPENRC_HOME_STARTUP=full` restores the older schedule, with its longer fade and up to 2.5 s of prediction work. [Startup](../../app/ui/startup.gd)
- **Cheaper Home.** The world stays at a fixed clock and only camera-dependent consumers follow travel. Home uses lens optics, skips the pilot-eye [skyline capture](../../app/render/field.gd) and omits [damage snapshots](../../app/scenery/scenery.gd) of intact scenery. [Near grass](../../app/scenery/imported_near_grass.gd) keeps one accepted layout across Home, flight and return.
- **Resolution.** [HomeRenderBudget](../../app/render/home_render_budget.gd) is the only writer of Home's 3D scale. It holds the camera while comparing scales, because different sectors cost different amounts.
- **Gallery.** The selected thumbnail loads first, then visible cards, one per frame.

[Showcase checks](../../app/tests/test_home_showcase.gd) cover projected bounds, the loop seam, pit locations, a full Club lap, the lake bearing, interruption and gallery interaction. [Grass checks](../../app/tests/test_imported_near_grass.gd) cover reuse and ownership. A 1080p software render covered part of the Club scenery only.

### Pit table and field kit

The [table](../../app/ui/home_workbench.gd) supports every stock vehicle except the five-metre blimp, which stays on the runway. Deck size follows the selected model. The [activity previews](../../app/ui/home_vehicle_preview.gd) use the bottom of each tire for cars, the belly runner for the Soaring Trainer and the bottom plate for the ION R5 quad. The table exists only in the Home showcase and never enters flight or the vehicle caches. Its site positions and camera clearing are constants in the same file. A custom field without a known clearing uses the runway view.

The frame follows [Triad's build photos](https://balsaandglass.com/images/LarryN/Misc/Starting_Tables.pdf#page=3), the [West London club photos](https://www.wlmac.co.uk/newsletter/2014/10#page=1) and [Fox Valley Aero Club's field photos](https://foxvalleyaero.com/wp-content/uploads/2024/04/FVAC-Field-20th-Anniversary-Issue_Flypaper.pdf#page=21). [ShadowCore](shadows.md#shadowcore-in-club) gives the model and table separate depth maps at Club.

The shelf carries the owner's [Radiolink T12D](../../assets/source-deliveries/radiolink-t12d/README.md), whose redistribution status stays with that delivery. The toolbox and starter are original models informed by [Stanley's toolbox photographs](https://supplyhog.nyc3.cdn.digitaloceanspaces.com/orgill/docs/STANLEY_100084193_Catalog.pdf#page=122) and [the Sullivan S603 profile](https://www.sullivanpower.com/dev/wp-content/uploads/2013/12/S603-Datasheet.pdf#page=1). Photos and brand graphics are reference only.

To rebuild [the shelf resource](../../app/assets/ui/home_shelf.res), run the [Blender generator](../../tools/ui/bake_home_shelf.py) and [Godot packager](../../tools/ui/package_home_shelf.gd) from the repository root with Blender 5.2.2 and an absolute scratch directory in `$work`. Check shelf contacts and the footprints in the [finish shader](../../app/ui/home_workbench.gdshader) after a layout change.

```sh
blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python tools/ui/bake_home_shelf.py -- "$work/shelf.bin"
python3 tools/godot/run_checked.py --timeout 45 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy --script "$PWD/tools/ui/package_home_shelf.gd" -- "$work/shelf.bin"
```

## Rules for the shot

- Keep the aircraft still, the horizon level and both model and field in focus. No handheld noise, automatic zoom, cuts, blur or prop rotation.
- Fit the whole silhouette, including rotor, prop and gear, inside the free area. Start from the [38–48% width goal](menu-redesign.md#framing-contract). Solve distance smoothly so the path never pumps, and reject a pose outside the clearing.
- Keep the eye clear of terrain, barriers, tree cards and the raised runway. If a sector fails, shorten the arc or show the still. Do not build the flight collision inventory for this.
- An unfamiliar site stays on its still until reviewed. [Calibrated photo sites](../../app/landscapes/phoenix_flight.gd) keep their fixed eye.
- Travel must cause no mesh walks, light-layout searches, shadow rebinds, world rebuilds or preference writes.
- New geometry is fitted before it appears. A size change such as blimp → quad cuts once on the correct frame. A failed load keeps the last valid image with a retry.

The [curves and phases](../../app/ui/home_showcase.gd) are tuning inputs. Composition references: [UI-40 Home still](../research/menu-investigations/UI-40/captures/after-home.jpg), [Hangar still](../research/menu-investigations/UI-40/captures/after-hangar.jpg), [Gran Turismo Scapes](https://www.gran-turismo.com/gb/gt7/apex/how_to_get_started/in_game/03), [DJI parallax](https://store.dji.com/event/content-how-to-use-a-zoom-camera) and [reduced motion guidance](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/117).

<a id="optimization-shortlist"></a>

## Open trials

Each is a separate, reversible trial. Take the one with the largest measured cost.

| # | Trial | State in code | Next |
| ---: | --- | --- | --- |
| 1 | Overlap Home with the brand | Implemented | Measure launch to usable Home and the worst intro gap, unskipped and skipped |
| 2 | Budget optional work against frame headroom | Not implemented | Admit one small task per frame only when its measured cost fits the spare time. Predicted model builds are single calls of about 49 ms to 1 s, so they cannot use such a limit until UI-39 can split them |
| 3 | Camera motion separate from world updates | Implemented | Confirm zero rebuilds and measure CPU per frame. Compare night crops with held exposure |
| 4 | No pilot-eye effects or skyline on Home | Implemented | Glare parity review, and pilot occlusion unchanged after Fly |
| 5 | Cheaper distant turf | Not started | Largest measured lever on [integrated graphics](../research/god-test/2026-11-22-intel-green-club-screen.md#default-home-view). Try baked parcel, path and macro colour while near detail, runway edges and contact stay live |
| 6 | Reuse a stable view behind dimmed panels | Prototype failed: it [showed the Stik after selecting the Corsair](../research/menu-investigations/2026-12-12-menu-performance/README.md#rendered-trials) | Only under the [retained frame contract](menu-performance.md#32--retain-one-validated-home-frame) |
| 7 | Build the visible Settings or Controls page first | Not started: [Settings](../../app/ui/settings_screen.gd) builds every category on opening | Keep one draft and validation model, Keep/Revert and its 15 s deadline |
| 8 | Share immutable field products | Near-grass layout only, plus [disk-backed resource holds](../../app/render/world/world_resource_hold.gd) | Try one measured generated cost, keyed by all inputs and capped by bytes |
| 9 | Fewer distant scenery submissions | Not started | Start with [treeline](../../app/render/treeline.gd) overdraw and scenery cells. Protect pavilion, windsock and skyline silhouettes |
| 10 | Keep gallery and option changes local | Volume and motion edits skip the full rebuild | Classify the remaining edits: text, layout, materials, sky, field |

Dimmed panels still show the world, so treat them as visible. A turn toward open sky is cheaper than the pavilion view, so compare the same phase. Evidence that set this order: [Intel UHD 630](../research/god-test/2026-11-22-intel-green-club-screen.md), [RTX 3060 Ti menus](../research/menu-investigations/2026-12-12-menu-performance/README.md), [M1 action times](../research/god-test/2026-12-12-angela-standard/README.md#home-settings-and-paint) and [RTX 3090 switching](../research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md#first-implemented-steps).

<a id="what-to-prepare-for-fly"></a>

Preparation for Fly follows the [selected preparation contract](home-to-flight-loading.md#selected-preparation-while-home-is-visible). Home runs no simulation steps, and a preview is never reparented into flight.

<a id="other-ideas-screened"></a>

## Deferred and rejected ideas

Promote one only when its trigger is observed.

| # | Candidate | Trigger |
| ---: | --- | --- |
| 11 | Decouple eager session imports from AppRoot, preferences, Home, Creator trial and Workshop qualification | Shell parsing dominates. Removing a single edge saves nothing; all five must go |
| 12 | Load the debug bridge behind a small request check | Exported startup measurement |
| 13 | Extract help text from the three vehicle HUD imports | Script loading dominates |
| 14 | Defer [Extra 300 EP crash-section annotations](../../app/aircraft/extra_300_electric_crash.gd) on parked builds | Measured setup cost. Keep model validation |
| 15 | Precomputed [ambience loop](../../app/scenery/ambience_player.gd) | Early Fly blocks on its synthesis or join |
| 16 | Sleep [bird polling](../../app/scenery/birds/birds_runtime.gd) at the fixed clock | CPU trace |
| 17 | Refresh [lake probe](../../app/render/lake/lake_reflection.gd) inputs by revision | Signature polling dominates |
| 18 | Limit [planar reflections](../../app/render/lake/lake_planar_reflection.gd) by visible water | High mode active and measured |
| 19 | Cache sky radiance per lighting revision | Repeated sky passes at a fixed clock |
| 20 | Cull night lamps outside the camera range | Night GPU cost dominates |
| 21 | Skip repeated parked shadow-mask draws | Repeats proven first |
| 22 | Bake far terrain into a depth-aware layer | Far geometry dominates after LOD |
| 23 | Stream the next landscape sector | A complete field cannot fit |
| 24 | Lower Home MSAA in an economy preset | Pixel cost stays high |
| 25 | Render only the uncovered 3D rectangle | Large opaque area |
| 26 | Prewarm missing field pipelines at display formats | Cold trace names the variants |
| 27 | Build Help key tables lazily | Help stays slow |
| 28 | Stage Workshop entry behind immediate feedback | Long first opening attributed |
| 29 | Virtualize Hangar rows | Layout dominates on a larger roster |
| 30 | Prepare audio-bank metadata for the selection | [Launch spans](home-to-flight-loading.md) isolate bank I/O |
| 31 | Prepare a detached contact inventory | Preparing contacts dominates. Needs exact main-thread validation |
| 32 | Native batch for a hot field generator | CPU generation dominates after reuse |

Rejected: a paused flight behind Home (33), preloading every field, aircraft and paint (34), a looping video background (35) and a permanent 30 FPS cap on every menu (36). They keep mutable state alive, compete with real requests, break lighting and paint edits, or add input latency.

<a id="delivery-and-acceptance"></a>

## Acceptance

Qualify under the [menu performance gate](menu-performance.md#phase-5--qualification-and-rollback). Keep the static, live-rendered path as a fallback.

| Result | Condition |
| --- | --- |
| Camera and cadence | At 60 Hz, 16.7 ms frames, p95 gap ≤33.4 ms and no orbit-attributable gap above 50 ms. Added motion cost within the [≤1 ms p95 target](menu-redesign.md#performance-and-release) over at least 300 warm frames against matching static poses. Report by sector |
| Interaction | [Switch gates](instant-home-vehicle-switching.md#what-counts-as-instant). Report first focusable panel, thumbnail, complete model and save status separately. A stale, blank or obscured draw fails |
| Startup and handoff | [Home and Fly targets](home-to-flight-loading.md#acceptance-and-stop-conditions). No simulation steps on Home, duplicate solve, orphaned job, stale camera, lost focus or growing memory |
| Visual review | Two full laps with the UI visible: silhouette, field recognition, reading comfort and ability to tell finishes apart. Reject clipping, exposure pumping, LOD pops or a camera jump on try-on. Record landmark sightlines, fence tangencies and shadow shimmer |

Cover the whole roster for framing, custom skins, Club, Green and Kyoto, day, dusk and night, 200% text, narrow, 4:3 and ultrawide layouts, and Settings over Pause as a control. Start at 1920×1080 on discrete and integrated graphics, then higher resolutions, then 720p. On [Retina displays](apple-silicon-performance.md) target native pixels first. Edits to HomeScene or the fit helper invalidate the [cooked preview catalog](../../tools/home_preview/README.md).
