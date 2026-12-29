# Sky, clouds and storm scenarios

Field World (FW) owns nine sky profiles, their cloud motion and the distant and electrical storms. All are implemented. FW-76–90 cover the remaining flight, art and performance gates. Tropical rain bands, clouds you can fly through and an interactive tornado are proposals. [Player controls](../FIELD-WORLD-PLAN.md#sky-and-cloud-controls) · [Roadmap](../../ROADMAP.md)

## What the player can change

**Home → Conditions → Sky & clouds** and **Pause → Time of day & sky → Sky & clouds** share one gallery. The IDs are `classic`, `clear`, `cirrus`, `fair_cumulus`, `broken`, `overcast`, `prestorm` (Building Storm), `distant_storm` and `electrical_storm`. A card changes appearance only; the Wind page marks presets that also change the air. Apply validates first, and Cancel discards. [Catalog](../../app/data/sky/weather_presets.json) · [Sky controls](../../app/ui/sky_controls.gd) · [Conditions dialog](../../app/ui/weather_dialog.gd)

- Electrical Storm offers Full, Reduced and Off flashes, thunder volume and **View at night**. That action needs an editable time and a sun below −18°, so it can be unavailable at high latitude or while the clock is held.
- **Random sky at startup** is on by default and draws a different card at each launch. Applying a card turns it off. [Preferences](../../app/app_state/preferences.gd)
- Airplanes, cars and trucks, drones and airships use the saved card. Cards switch in one frame; [LGT-67](dynamic-lighting.md#phase-f--spectacle) proposes a blend over minutes. Natural Random starts with Classic and accepts an edit for the session. Helicopters use Classic and have no sky editor. [Time preset](../../app/environment/time_of_day_config.gd) · [Paused dialog](../../app/ui/time_of_day_dialog.gd) · [Launch](../../app/app_root.gd)

## Appearance, lighting and physical weather

- **Appearance.** `openrc-sky-appearance v1` holds preset, seed, motion, aloft wind, flash mode and thunder volume. The catalog owns layers, colors and bank geometry. A checkpoint without sky data restores Classic. A damaged preference falls back to Classic with a notice. An invalid launch option refuses the launch. [Validator](../../app/environment/sky_appearance_config.gd) · [Resolver](../../app/render/weather/sky_appearance.gd)
- **Lighting.** Classic retains its calibrated sky gradient. Sky cards separately control optical density and coverage. With [natural light](../LIGHTING.md#natural-light), the deck changes the direct beam, fill and metered exposure. [Local shade](../LIGHTING.md#cloud-shade-on-every-surface) uses one eligible deck. [Cooked tiles](graphics-performance-1080p.md) can replace analytic noise. The visible [cloud relief](../../app/render/cloud_relief.gdshaderinc) cools sheltered daytime cumulus and stratocumulus with the existing light-path samples. It changes neither cloud coverage nor the sun mask. The deck is still a plane.
- **Flight.** A sky card cannot change air density, wind, friction, forces or random numbers. No storm or tornado wind law exists. [Weather contract](../WIND-ATMOSPHERE-REFERENCE.md) · [Lens effects](lens-screen-effects.md) · [Field audio](../../app/audio/field_audio_scene.gd)

### Cloud transport and restore

- **Classic** uses the original drift. **Still** holds clouds and shadows. **Wind aloft** takes a speed of 0–50 m/s and a FROM direction.
- **Follow wind** uses the configured mean or the spatial profile's reference wind. It is a visual proxy and never samples air at cloud height. Zero mean holds the clouds even with gusts.
- **M5-W-AUD-05 / FW-81.** Transport v2 stores the spatial reference wind. Version 1 used zero for spatial weather. Restore checks each saved segment against its own version, and an old deck keeps its motion until the next sky edit or reset. [Transport tests](../../app/tests/test_cloud_transport.gd) · [Restore tests](../../app/tests/test_sky_checkpoint.gd)
- World motion is `(east, −north)`. The shader adds an offset to position, so its velocity is `(−east, north) × drift_multiplier / scale_m` cells/s. Wind from the north moves clouds south.
- Clouds advance in one-second steps of simulation time and wrap at 64 cells. The visible shadow-casting deck and its shade move smoothly between steps; other layers do not. Frame time, shader `TIME` and physics random numbers never drive the sky. [Code](../../app/render/weather/cloud_transport.gd) · [Rendering rules](../../app/render/AGENTS.md)
- Visual checkpoints work for fixed-time, player-only field flights and store configuration, transport and edits. A changed catalog refuses restore. Field World time and progressing clocks refuse save and restore. [Checkpoint](../../app/app_state/sky_checkpoint.gd) · [Lifecycle evidence](../research/field-world/FW-78/README.md)

### Distant and electrical storms

- Both storms draw a tower, cap and crossed rain curtains to the northwest, fixed in the world. Close or overhead views can reveal the planes. Other profiles do not load these textures. [Storm bank](../research/field-world/FW-83/README.md) · [Placement](../../app/render/weather/storm_cell.gd)
- Lightning comes from the sky seed and time slot. Short flashes survive slow frames, and a bolt stays fixed to its bank through camera cuts. **Full** shows bolts, lit cloud and one shadowless light. **Reduced** keeps a dim pulse. **Off** removes flashes. The light can reach terrain behind a ridge, and reflections do not show flashes. [Schedule](../../app/environment/storm_events.gd) · [Lightning](../../app/render/weather/lightning.gd) · [Evidence](../research/field-world/FW-84/README.md)
- Thunder arrives after the sound travels from the bolt. At most 12 arrivals wait and three play. Cuts recompute waiting arrivals; pause holds them; reset clears them. [Storm audio](../../app/audio/storm_audio.gd)

## Remaining work and acceptance

Each changed slice also passes FW-90.

**FW-81 / LGT-62.** In [matched daylight views](graphics-moonshot.md#first-comparisons-on-the-official-engine), isolate Classic, Fair cumulus and Broken, then use Overcast as a closed-deck control. Lock heading, lens, exposure and seed. Compare a low horizon, 30° up and overhead, facing toward and away from the sun. Pan through the same edge, then move the eye laterally. A tint cannot supply thickness or parallax. Check for elongated streaks at the horizon, detached bright rims, a lighting jump at a tile swap and stepped motion in upper layers. Try bounded deck thickness on one layer only if these survive the colour and transport checks. Preserve sun visibility, the [glare model](sun.md) and the wing silhouette. At dusk judge the rain curtain against the bank and ridge in motion before spending more on shafts.

| Step and owner | What closes it |
| --- | --- |
| FW-76 / FW-77 · FW, TOD | Name the minimum desktop GPU. Qualify any new dependency on the pinned engine. [Source survey](../research/field-world/FW-76/README.md) · [Baseline](../research/field-world/FW-78/README.md#visual-evidence-and-package-inventory) |
| FW-78 / FW-79 / FW-80 · UI, FW, Landscape, CAM | The owner finds the selector, tells the cards apart without labels and flies takeoff, circuit and landing with light and dark aircraft. Check keyboard, controller, EN/ES, short windows and high DPI; cirrus, overcast horizon, shadows and reflections at low sun. [Gallery](../research/field-world/FW-79/README.md) |
| FW-78 / FW-79 / FW-80 · repaired | `overcast` cast a firm sun shadow. [LGT-23](dynamic-lighting.md#b2--light-through-clouds) removed it, and it is part of the default light since 25 December 2026. [Original finding](../research/ray-tracing/VQ-RT-S8/README.md) |
| FW-81 / FW-81-R1 / FW-82 · FW, TOD, M5, NR | Reproduce stepping in fast wind. Interpolate other layers only with correct pause, seek, edits and restore, matching shadows and reflections, and no cubemap rebuild every frame. Otherwise keep one second. NR-07 owns seeded random skies. [Natural Random](natural-random-flight.md) |
| FW-83 · FW, Landscape, CAM | Fly past and above the bank in pilot, zoom, chase and onboard views. Check parallax, seams, sorting, rain, contrast and cost. Tropical bands stay a separate proposal |
| FW-84a · FW, TOD | Events hold at 30/60/144 FPS, off screen, paused mid-flash, after seek, preset change and reset |
| FW-84b / FW-84c · FW | 84b: glow before, at and after the peak, and return to base exposure. 84c: bolt depth and detail against terrain, aircraft, mast and lake, and first-strike cost |
| FW-84d · AUD | Delay, cuts, mute, reset and headroom. Listen on speakers and headphones |
| FW-84e · UI, FW, TOD | Fly day, dusk, moonlit and moonless circuits with Full, Reduced and Off. Quiet intervals stay readable. Record a native night clip with delayed thunder |
| FW-85 · FW, VQ-07f | Optional. Try parallax or volume clouds only for a shown gap, with equal scenes and full cost. A camera-following canopy was rejected for the bank. [Candidates](../research/field-world/FW-76/README.md#godot-and-downloadable-candidates) · [GLES3 limits](../research/landscape-investigations/01-sky-shaders.md) |
| FW-86 / FW-87 · FW, M5-W05/W07 | FW-86 binds admitted spatial wind to a scenario, after FW-82. FW-87 needs a bounded storm or vortex law: calm equivalence, center and ground limits, smooth edges, load signs, step refinement, refusal, replay and native parity. State aircraft and envelope. [Wind gates](rc-airfield-wind.md#open-work) · [Sources](../research/field-world/FW-76/README.md#meteorology-and-flight-physics) |
| FW-88 / FW-89 · FW, CAM, CR, UI | After FW-87. FW-88 draws funnel and dust from the accepted wind field, readable at low detail. FW-89 briefs the player, starts outside the core, refuses unsupported aircraft and covers escape, landing, crash and restart. Physics works with effects off. The owner reviews it |
| FW-90 · FW, release owners | Migration, licensed assets in Windows, Linux and macOS exports, matching physics with visuals on and off, target timing and owner flight. A past Windows export failed on a missing aircraft manifest although its sky files were present. [Package record](../research/field-world/FW-83/README.md#checks-and-limits) · [Scope](../tools/shared.md#verification-scope) |

For the flight matrix, sample each aircraft near, mid and far against bright edges and dark bases, toward and away from the light. Compare still, calm, strong and aloft motion at 0, 10 and 120 s and across a wrap and restore.

## Assets and performance evidence

- The bank uses two unchanged CC0 cloud images by WickedInsignia. Lightning adapts AurelienCaille's MIT Godot3DLightning. Thunder is rubberduck's unchanged CC0 recording. Keep licenses, notices and hashes when replacing a file. ARCFLUX Lite's terms do not settle public redistribution. [Provenance](../../assets/sky/weather/PROVENANCE.md) · [Notices](../../app/assets/sky/weather/LICENSES.md) · [Thunder](../../app/assets/audio/storm/LICENSE.txt) · [Alternatives](../research/field-world/FW-76/README.md#electrical-storms-and-night-lightning)
- October captures were stills at 720p on an RTX 3090 with Compatibility. A later check compared four skies at 1080p on OpenGL and Vulkan. Neither measured minimum-GPU cost or readability in flight. [Comparison](../research/field-world/FW-78/README.md#exposure-and-haze-coherence-2026-11-09)

**Proposed budgets.** Choose the minimum device first. These limits were written for 1280×720; the release matrix starts at 1920×1080, and Apple Retina uses native pixels. [Protocol](global-performance-visual-quality.md#baseline-protocol) · [Apple](apple-silicon-performance.md)

| Workload | Limit |
| --- | --- |
| Ordinary sky over Classic | GPU median ≤0.5 ms, p95 ≤1 ms |
| Distant storm / tornado over Classic | GPU p95 ≤2 / ≤3 ms |
| Electrical storm | Flash p95 ≤1 ms over the same storm without flashes; total p95 ≤3 ms over Classic. Report p99, worst frame and first strike. At most one bolt light, two local pulses and four thunder tails |
| Assets | Sky textures ≤64 MiB resident on Compatibility, ≤32 MiB exported. Thunder ≤8 MiB compressed, ≤16 MiB decoded. The two bank textures hold 21.33 MiB of pixels. [Import evidence](../research/field-world/FW-83/checks/asset-import.json) |

Use at least three alternating pairs, 10 s of warm-up and 60 s per run, on idle hardware with VSync recorded. Include zoom, resize, first use and 20 Home/flight cycles. The whole flight targets 60 FPS without slowing the simulation. [Gate P](../research/simulation-state/Gate-P/README.md) owns physics cost. [Atmosphere tools](../../tools/atmosphere/README.md) · [World tools](../../tools/world/README.md)
