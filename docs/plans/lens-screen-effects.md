# Lens and screen effects

The lens stack shows impact blood, rain and contact grime on five vehicle activities. It reads simulation events, accepted poses and the active camera. The vehicle session owns collision response, damage and flight termination. LENS owns the screen effects, their tests and their qualification. The [track registry](../TRACKS.md) identifies neighboring owners and the [roadmap](../../ROADMAP.md) sets project priorities.

## Player controls

Open **Settings → Lighting** from Home or a paused activity. Choices preview immediately. **Keep changes** saves them in the normal profile, `user://settings.cfg.display`, under `[lens]`. A live activity rebuilds its stack when the lens choices or its effective Automatic tier change. [Settings rows and actions](../../app/ui/settings_screen.gd) · [Profile and activity dispatch](../../app/app_root.gd) · [Saved keys](../../app/app_state/display_preferences.gd)

| Control | Behavior |
| --- | --- |
| Lens effects | **Automatic** follows Scene detail. Low, Medium, High and Extreme resolve to Low, Medium, High and Ultra. Choose a tier directly or choose **Off** to disable the whole stack. |
| Impact effects | **Classic curtain** is the owner-selected default (D1). **Lens splatter** leaves splats and runners on camera glass. A pilot without glasses gets an edge pulse instead. **Off** suppresses impact blood and its strike caption. |
| Impact color | Red (default), Dark or Desaturated change the curtain and blood stamps. The edge pulse has its own red tint. |
| Rain on the lens / Lens grime and damage | Both default to On. Rain controls weather streaks and beads. Grime controls contact stamps, dust, cracks and wheel throw. The oil-film exception is described [below](#7-impact-grime). |
| Keep the screen center clear | Off by default. On masks the curtain around the center. Splats, grime and drops have their own drawing paths. |

Pilot glasses default to Off (D3). Set `glasses="on"` in the profile's `[lens]` section or pass `--lens-glasses=on` on a route that accepts lens arguments. The pilot can see falling rain without glasses. The six Lighting rows leave glasses as a file or command-line choice. [Settings resolution, tier limits and switches](../../app/render/lens/lens_settings.gd)

## What each activity supplies

| Activity | Strike, grime and rain inputs |
| --- | --- |
| [Airplane](../../app/main.gd) | New fixed-wing contact records, a ground-crash fallback and a sweep of the model's crash-hull points near the pilot. The scene supplies the sky preset, horizontal wind from the accepted aircraft endpoint, presented lightning and running-engine state. Scripted wind is zero. |
| [Helicopter](../../app/helicopter_main.gd) | The accepted crash supplies the contact point and `obstacle_kind`. Only a named person triggers crash blood. A ground or other obstacle crash beside a spectator produces surface effects. Normal impact speed grades the strike, with body speed as fallback. The station sweep uses the vehicle center. Weather rain needs a rate override. |
| [FPV quad](../../app/vehicles/multirotor/multirotor_scene.gd) | On “Obstacle strike” the adapter checks scenery bounds within 0.6 m of the accepted crash position. It grades the hit with pre-impact speed. Other crash reasons skip the query. The center sweep and sky preset are connected. The session's separate survivable-impact and prop-damage events do not drive this crash lens path. |
| [RC blimp](../../app/vehicles/airship/airship_scene.gd) | For an obstacle crash the lens checks bounds within the envelope radius plus 0.6 m. The session includes an obstacle label in the reason, but the lens uses its prefix and proximity. The center sweep and sky preset are connected. |
| [RC cars and trucks](../../app/vehicles/ground/ground_scene.gd) | Four body points sweep the driver's station across views. Damage and hard landings can throw dirt. Wheel mud and water activity reaches a nearby camera, strongest inside 1.5 m and gone by 6 m. Wheel water also requires rain enabled. **Clean vehicle** resets the lens. The scene supplies the sky preset. |

Airplane scripted, capture and trace setups, and helicopter capture and trace setups, default the stack off. Those adapters pass their arguments to the resolver. An explicit `--lens-effects=on` or tier admits setup, and `--lens-rain-mmph=14` sets the nominal rate. The airplane's dedicated capture loop bypasses ordinary frame advancement. The quad, blimp and ground adapters pass an empty argument dictionary. They use saved preferences and their own world, scripted-pilot or vehicle-effects gates. Use the live debug bridge for controlled visual checks. [Resolver](../../app/render/lens/lens_settings.gd) · [Bridge](../../tools/debug/README.md)

## Impact blood

**5.1 Triggers.** On an accepted airplane tick, `ImpactTrigger` admits new, uniquely identified events with a three-component NED point above the reset or restore tick floor. It skips persistent samples. Person severity uses `measure.impact_energy_j`, falling back to kinetic energy from mass and `measure.speed_mps`. Strength scales with the square root of energy up to 60 J. The classifier adds a bonus for a propeller probe. The camera then scales non-player hits by distance. A resulting strength below 0.08 gives an edge pulse. [Contact producer](../../app/sim/aircraft_contact_events.gd) · [Admission and severity](../../app/render/lens/impact_trigger.gd)

**5.2 Timing and 5.3 film.** Classic curtain starts with projected splats and a pulse. The sheet descends, holds, drains and dries. A new qualifying hit can restart it. Splatter alone lasts up to 22 s in dry conditions. Rain accelerates the wash. The film uses absorption, refraction and screen derivatives to give the moving edge thickness. The descending curtain takes its visual cue from *GoldenEye 007*. OpenRC supplies its own shader and timings. [Lens controller](../../app/render/lens/lens_stack.gd) · [Film](../../app/render/lens/lens_film.gdshader) · [Stamps](../../app/render/lens/lens_stamp.gdshader)

**5.4 Player strike (D2).** Within 15 horizontal meters of the station, the controller observes accepted body poses at presentation cadence and sweeps consecutive points against a 0.335 m radius capsule. It re-arms when all swept points are more than 3 m from the capsule axis. The sweep can show a full pilot or driver strike while the vehicle continues through the station. Separately, a reported person hit within 1.2 horizontal meters is attributed to the player. A non-brush hit can show a five-second localized safety message above the effect, on the quad's HUD or the other activities' lens layer. D4's text is authored for the simulator. The AMA code calls for avoiding direct overflight of unprotected people and using a safety line. [Sweep](../../app/render/lens/pilot_strike.gd) · [Scenery proxies](../../app/scenery/collision_world.gd) · [AMA Safety Handbook, p. 3](https://www.modelaircraft.org/sites/default/files/documents/100.pdf#page=4)

## Rain and camera motion

**2.3 Rain physics and 6.3 arrivals.** The interim mapping gives `prestorm` 1.6 mm/h and `electrical_storm` 14 mm/h. The other seven selectable presets, including `overcast` and `distant_storm`, are dry at the field. A reserved `tornado_challenge` value of 28 mm/h has no selectable preset. The override accepts 0–200 mm/h. A seeded burst varies the nominal rate over time. Only the airplane adapter supplies lens wind and the presented lightning level, including the storm's Reduced and Off choices. [Rain model](../../app/render/lens/rain_model.gd) · [Selectable weather](../../app/data/sky/weather_presets.json) · [Lightning presenter](../../app/render/weather/lightning.gd)

The model uses Marshall–Palmer number density and samples diameters from 0.5–4 mm. The arrival rate multiplies lens area, density and a per-view gain by the positive closing speed plus 0.35 times mean fall speed. At 5 mm/h and 30 m/s into the rain, unit gain gives about nine drops/s on a nominal 12 mm lens. The rest term, gain and display cap are visual choices. The implementation approximates flux with a mean speed. [Marshall & Palmer (1948)](https://www.atmos.albany.edu/facstaff/rfovell/ATM562/marshall-palmer-1948.pdf) · [Observed drop sizes](https://ntrs.nasa.gov/api/citations/20180002207/downloads/20180002207.pdf) · [Atlas & Ulbrich (1977)](https://ntrs.nasa.gov/citations/19780038711) · [Worked check](../../app/tests/test_lens_effects.gd)

**6.4 Drop motion and 6.5 rendering.** A bounded CPU pool samples arrivals per frame. Small beads pin to glass, larger drops slide under projected gravity, and camera acceleration displaces them. In chase, close-up and FPV, forward camera motion pushes beads outward. Merges sum volumes and weight velocity by volume, subject to a maximum drop radius. Higher tiers add trails and fine wetness. Instanced quads invert and soften the background inside individual drops. [Pool](../../app/render/lens/drop_pool.gd) · [Drop shader](../../app/render/lens/lens_drop.gdshader)

**6.6 World streaks.** A camera-following 3D MultiMesh draws world-anchored, refracting streaks even in pilot view. Integrated travel keeps streaks continuous as wind changes. The volume expands in steps with zoom. Low through Ultra allow 24/64/128/192 lens drops, 12/24/36/48 stamps and 2,000/5,000/9,000/14,000 base streaks. The 3D mesh reserves four times the base streak count for auto-zoom. [Streak shader](../../app/render/lens/rain_streaks.gdshader) · [Tier allocation](../../app/render/lens/lens_stack.gd)

## 7 Impact grime

**7.2 Contact materials.** The airplane classifier reads scenery kind and lake material. For hull impacts the lens looks up the field surface at the contact point. Rough ground or mud can leave mud and grass, mown areas and foliage leave grass, hard surfaces leave dust, and lake water injects spray. Contacts below 2.5 m/s are filtered on this path. Camera distance limits how much reaches the viewer. Grass blows away, mud dries or rinses off, and forward speed clears dust. Crash kinematics supply ground grime when an accepted event has not already covered the impact. [Admission](../../app/render/lens/impact_trigger.gd) · [Surface lookup, stamps and crash fallback](../../app/render/lens/lens_stack.gd)

A nearby surface strike at 12 m/s or faster can crack the lens in close-up or FPV (D6). The crack persists until reset. A running fixed-wing engine with model propulsion kind `glow_prop` builds oil in close-up. This tests the model family, irrespective of the fuel label. The current oil update also runs with grime switched off if another channel keeps the stack active. [Airplane binding](../../app/main.gd) · [Oil and crack policy](../../app/render/lens/lens_stack.gd)

### 7.3 Alternatives considered for the third effect

Grime uses observable contacts and surfaces. Analog FPV breakup needs an RF-link quality model before interference can represent range. FW and SUN own storm flashes and dazzle. Turbine heat haze belongs in world-space exhaust. Speed lines obscure the model, and condensation had lower priority than contact feedback. [Quad OSD inputs](../../app/vehicles/multirotor/osd_model.gd) · [Camera and FPV optics](camera-views.md)

## Draw order, clocks and cost

World streaks sample the 3D screen texture. The SUN afterimage draws on canvas layer −10. The LENS canvas on −9 draws drops, stamps, the shared full-screen film, then its caption below the HUD. The crack draws first among stamps because sampling the earlier background over mud or blood would erase them. Godot documents a first-reader back-buffer copy for 2D and a separate 3D copy after opaque geometry. Layer order alone cannot establish which earlier effects a mipmapped sample contains or the number of copies on a particular renderer. CAM-12's proposed FPV warp must consume the completed scene, including transparent prop blur and smoke, before LENS draws the camera glass. [Godot screen-reading rules](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html) · [SUN layer](../../app/render/landscape_upgrade/sun_glare.gd) · [CAM-12](camera-views.md)

**4.2 Clocks and replay.** Fixed-wing event IDs, ticks and underlying severity repeat for identical accepted contacts. Event-keyed stamp randomness repeats given the same inputs. The view still controls brush admission, strength and projection. The station sweep, rain pool and wheel throw depend on frame sampling. The supplied clock sets the burst phase and pilot observation time. Frame delta, clamped to 0.1 s and zeroed during the route's pause hold, advances effect ages and motion. Shaders receive uniforms and never read `TIME`. Fixed-wing checkpoint restore clears effects and sets the admission floor to the restored tick. Compare accepted event lists for replay and hold view, frame cadence and weather fixed for image comparisons. [Stack lifecycle](../../app/render/lens/lens_stack.gd) · [Session integration fixture](../../app/tests/test_lens_person_strike.gd)

With master Off or all three channels disabled, the adapters skip stack construction. With effects enabled, setup creates stamps and film for impact or grime and the drop pool for rain, with a three-frame warm-up. World streaks allocate when rain starts. An enabled, idle stack hides draws after warm-up and still receives frame updates. Drops use one packed mesh upload when output changes, keyed by pool changes, gravity, rain, height and mesh identity/capacity/generation. [Stack allocation](../../app/render/lens/lens_stack.gd) · [Drop writer](../../app/render/lens/drop_pool.gd) · [Visible-film uniform caching proposal, F34](../research/performance-audit-2026-11-19/README.md#f34)

## Evidence and qualification

| Recorded evidence | What it establishes |
| --- | --- |
| 12 Nov 2026, Windows, Godot 4.8-beta2, Compatibility, RTX 3090, 1920×1080 | In FPV at nominal 14 mm/h, reported whole-frame GPU medians were 2.04 ms on and 1.92 ms off. Root CPU was 2.5 vs 2.0 ms. VSync affected the readings and several optimizations followed. The session visually checked curtain, splatter, rain, mud, grass and crack. Later field observations included wheel spray on the MT8 and lens presence on the blimp. Screenshots stayed in local scratch. [Dated report](https://github.com/bultodepapas/OpenRCsimulator/blob/65d2c409aaffd7dc1b17aab996c6f931f43d8f89/docs/plans/lens-screen-effects.md#L591-L679) |
| Windows headless, 20 Nov remediation | 77 lens checks and 14 person-strike checks passed. The fixed-wing fixture flies into an installed spectator capsule. Prescribed helicopter crashes distinguish a named person from a nearby spectator. [CR-AUD-30 and results](../research/crash-damage-investigations/CR-AUD-2026-11-17/remediation-2026-11-20.md) |
| Apple M1 | The reduced ARM64 fixture passed 77 lens checks, including drop-cache invalidation. In a separate Mobile/Metal daytime Stik run with reference physics and mirrored external 1080p, enabling lens/impact **and aircraft lighting** changed FPS by +0.1 ± 0.5. Neither result isolates active rain, curtain or crack. F5b timed SUN's glare callback separately. [Fixture](../research/desktop-delivery-investigations/DT-MAC-11a/README.md#implemented-prerequisite-fixes) · [L08 ladder](../research/desktop-delivery-investigations/DT-MAC-03b/README.md) · [F5b measurement scope](global-performance-visual-quality.md#november-28-presentation-and-ground-profile) |

**LENS-12 planning budgets** are incremental GPU/main-thread CPU milliseconds at 1920×1080. Use matched camera paths, seeds, tiers, settings and the same production backend. [Debug-bridge bench](../../tools/lens/bench.py) provides 240-frame samples for live lens scenarios. Its off case disables an already-built stack and hides the canvas. Check a genuinely disabled launch separately for setup, memory and idle cost. Record active counts, CPU/GPU medians and p95, first activation hitches and screen copies on an idle device, with time scale restored between cases.

| Case | GPU | CPU |
| --- | ---: | ---: |
| All channels enabled, dry and idle | ≤0.02 | ≤0.01 |
| Moderate rain, Medium | ≤0.30 | ≤0.10 |
| Heavy rain, High | ≤0.50 | ≤0.20 |
| Active curtain | ≤0.40 | ≤0.02 |
| Grime, 24 stamps | ≤0.15 | ≤0.02 |

### Remaining acceptance by owner

| Steps | Open evidence or decision |
| --- | --- |
| LENS-00 · research and release | Retain the [asset and license records](#sources-and-reuse), resolve wet-bead upstream provenance, and check the coefficient and units used by the fall-speed approximation against the original Atlas–Ulbrich equation. Review D4's existing safety captions and any separate crash-card wording with the crash/UI owners. |
| LENS-01 · LENS/CAM | Count actual back-buffer copies and inspect mip blur, including SUN active, 3D streaks, transparent geometry and 3D upscaling. Verify cold first hit, first rain and disabled allocations on each renderer. |
| LENS-02 · LENS/crash | Compare accepted airplane IDs, ticks and severity during two matching replays. Exercise a brush, propeller probe, repeated contact and restore. |
| LENS-02b · multirotor/physics | Publish a typed quad strike with obstacle ID, kind, point and speed. Include a ground crash beside a person before replacing the proximity lookup. |
| LENS-03 · LENS | Capture curtain descent, hold and drain at 0, 0.3, 0.8, 1.5, 3 and 5 s by day, dusk and night. During continuing flight, verify center readability for ≥0.6 s and ≥90% coverage for ≤1.5 s. Time first activation. |
| LENS-04 · LENS/UI | Inspect splatter, pilot-eye fallback, clear-center mode and color-vision variants. Measure repeated-hit flashes and obtain play/content review. [WCAG 2.3.1](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html) |
| LENS-05 · LENS/scenery | The unit fixture catches a 40 m/s crossing at 20/60/144 FPS and rejects a pass about 0.5 m clear of the capsule. Verify neighboring pilot placements and sweep/contact deduplication in the activities. |
| LENS-05b · physics/scenery/field | An optional physical player proxy would change collision inventory and could end a flight. It requires physics-owner agreement, golden-flight and companion-airspace checks, and a separate change. |
| LENS-06 · Field World/LENS | Replace the D5 preset mapping with an owned precipitation rate (value, unit, kind, source) and local/distant coverage. Test dry-field and local-rain cases. |
| LENS-07 · LENS/performance | Inspect streaks at 0/15/40 m/s and pilot auto-zoom across renderers. A cost comparison with GPU particles would be needed to establish a performance advantage for MultiMesh. |
| LENS-08 · LENS/CAM | Compare fixed-seed drops at matched view and cadence. Check merges, inversion/defocus, wet-sun glare and budgets across views. Qualify ordering with CAM-12 if its warp ships. |
| LENS-09 · Field World/LENS | Fly the night electrical storm with flashes, bursts and wind changes. Funnel-relative rain, shear and debris need FW-89's field and scenario. [Weather work](sky-clouds-weather.md) |
| LENS-10 · LENS/crash | Capture known contact materials, lake and wheel spray, dust, rinse and reset/clean behavior in the relevant activities. |
| LENS-11 · LENS/CAM | Qualify persistent cracks and engine oil, including the grime-off case. Record crack cost and obtain FPV owner review. D7's optional pilot-strike stinger stays with AUD for audition and owner choice. |
| LENS-12 · LENS/UI, visual quality and performance | Qualify these budgets, derivative shading, composition and accessibility on Compatibility (including the applicable ANGLE path), Apple Mobile and Forward+. Include a lower-end GPU, native Apple Retina pixels where applicable, 1440p/4K and finally 720p, following [display priorities](../../AGENTS.md#display-resolution-priorities). Check English and eight translation catalogs in the UI, then obtain independent and owner flight reviews. |

## Sources and reuse

- Dino0040's CC0 ink brushes supply the eight shapes in the grayscale splat atlas. The manifest records the original download, member names, archive hash and atlas hash. The builder's `--check` reproduces the atlas in memory. [Source manifest](../../app/assets/lens/sources.json) · [Atlas builder](../../tools/lens/build_splat_atlas.py)
- The checked-in MIT notice credits Lord0Sanz's radial crack, Gerardo LCDF's static wet beads and Inigo Quilez's uneven-capsule outline. The GodotShaders wet-bead source is labeled MIT. A separately published port of BigWings' *Heartfelt* carries a CC BY-NC-SA 3.0 notice and uses a similar seeded-cell fade in `StaticDrops`. LENS-00 retains the upstream-rights check before clearing reuse. Preserve the notices and exclude NC/SA-derived code. [Runtime notices and author links](../../app/render/lens/IMPACT_GLASS_LICENSE.txt) · [Rain on Glass](https://godotshaders.com/shader/rain-on-glass/) · [Identified Heartfelt port](https://github.com/yasuohasegawa/UnityRainDropShader/blob/master/Assets/Scripts/RainDrops.shader)
- Shawn Hargreaves' account of *MotoGP* informed outward drop motion at speed. Lucas Bebber's *RainEffect* illustrates inversion behind a water bead. Both are visual references. [MotoGP rain](https://shawnhargreaves.com/blog/motogp-raindrops-keep-falling-on-my-lens.html) · [Codrops study](https://github.com/codrops/RainEffect)
