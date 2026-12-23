# Night-flight lighting qualification

Programmable aircraft lighting works in flight and in the Workshop. This plan owns what is left: fitting accuracy, light leakage, target-hardware cost, imports and pilot readability. **Gate FW-N stays open until pilots can read the aircraft throughout a dusk or night flight.**

[How lighting works](../LIGHTING.md) · [Pilot controls](../AIRCRAFT-LIGHTING.md) · [Ownership](../TRACKS.md) · [Roadmap](../../ROADMAP.md) · [Field acceptance](../FIELD-WORLD-PLAN.md#acceptance-and-research) · [Local lights](local-lights.md)

## Status

| Steps | Delivered |
| --- | --- |
| FW-RGB-00/01 | [Source ledger](../research/night-flight-lighting/2026-10-25-sources.md) and reference captures |
| FW-RGB-02–05, 08–10 | Profiles, one rig over the night kit, creator strip paths, patterns, reactions, isolated Workshop editor, sequences, saved builds and recovery |
| FW-RGB-06/07/11 | Emitters, bounded colored spill, Stik film, sparks and ribbons, grants per world, magnifier detail |
| FW-RGB-12/13 | October fleet, motion and renderer records. They cover older builds. [Implementation record](../research/night-flight-lighting/implementation.md) |
| FW-RGB-17A–17E | Physical bulbs and tape, skin fitting, mounts, colored spill and fleet coverage. [Branch evidence](../research/night-flight-lighting/physical-leds-2026-11-30.md) · [Qualification](../research/night-flight-lighting/physical-led-qualification-2026-12-03.md) |
| FW-RGB-18B raster | [Blocked-receiver test](../../app/tests/test_lighting_spill_receivers.gd) with a 5% leak limit. High passes on renderers with shadowed spill |
| FW-RGB-18C | Lamp wash, now limited to Workshop trials and configured rigs. See [FW-RGB-18](#lamps-that-light-their-surroundings-fw-rgb-18) |

**Open:** the 17 follow-ups below, 18A, 18B ray-traced, 18D, 18E, the current fleet matrix, target budgets, package checks and the pilot gate.

**Deferred (FW-RGB-02/04).** Imported aircraft without a registered lighting companion cannot be customized. That needs a binding provider which pins model, fitter version and layout, reproduces them in preview and trial, and offers a new draft if the fit changes. [Admission test](../../app/tests/test_workshop_presentation.gd)

## Physical aircraft LEDs and automatic installation (FW-RGB-17)

Built-in fixed-wing aircraft come first. Imports come later. Close up, the pilot sees mounted bulbs and tape with backing, contacts and diodes. Far away, a halo with controlled exposure keeps the aircraft visible.

**Current design.** [aircraft_lights.gd](../../app/render/world/aircraft_lights.gd) owns fitting and dimensions. [The rig](../../app/render/lighting/aircraft_lighting_rig_3d.gd) owns profiles and animation. [LightingVfx](../../app/render/lighting/lighting_vfx.gd) owns spill.

- Tape is 15 mm wide and 1.2 mm thick, about 30 LEDs per metre and at most 64 per strip. These are design choices, not measured hardware.
- Fitting projects stations at most 25 mm apart onto the skin, at most 192 per call. Search is ±120 mm for tape and 180 mm for bulbs. A path over budget is refused; a missed contact splits the run.
- One strip belongs to one rigid host. A path across a hinge needs separate strips.
- Spill uses one bounded real light per selected strip, never one per diode. It follows the strip's pattern and releases its grant when the source disappears.
- OFF removes the light. A fitted kit and builder-owned lenses stay visible without emission; the older kit without an installation choice is hidden. NAV also turns orientation equipment off.
- Fitting uses Godot's native `TriangleMesh` queries. Add native project code only after measurement shows a need. [Decision](../decisions/presentation.md#physical-leds-use-native-meshes-and-surface-queries)
- Known edge case: when a hinge moves late under a nonuniform scale, the spill light's clearance is corrected on the next update.

### Research-informed follow-up work

R numbers refer to the [research record](../research/night-flight-lighting/physical-led-research-2026-11-30.md).

| Step | Priority | Work | Research |
| --- | --- | --- | --- |
| **17A.1** · installation description | P0 | Store lamp package, lens, seat, normal, tape section, pitch, cover and ends separately from halo size | R01, R03, R04, R16 |
| **17A.2** · installed and lit states | P0, after 17A.1 | Fitted hardware already stays visible while unlit. Still needed: a full state table and a versioned migration for older saves | R01, R18 |
| **17A.3** · addressed LEDs | P1, only for a real installation | Separate physical pitch from logical groups, reverse and offset | R03, R18 |
| **17B.1** · full tape footprint | P0 | Check both edges, backing, gaps, corners and disconnected shells. Report every unsupported zone | R08, R09 |
| **17C.1** · host lifecycle | P0, after 17B.1 | Qualify joints, late scale changes, replacement, cancelled work and debris | R02, R08, R10, R20 |
| **17D.1** · receivers and leakage | P0, after 17B.1 | The fixture exists. Reduce leakage where shadows are unavailable, or state the limit. Area light is a P2 experiment | R12, R13 |
| **17E.1** · fleet and pilots | P1 | Edge, angle, motion and detail-level views, and matched pilot tests | R02, R04, R06, R07, R11, R17, R19 |
| **17F.1** · materials and platforms | P0 matrix, P1 art | Treat opaque paint, thin film, foam and lens covers separately. Record what each renderer supports | R04, R05, R06, R13–R15 |
| **17F.2** · optimization | P1 | Compare shared geometry, projected detail and instancing on whole flights | R10, R11, R14, R17, R19 |
| **17G.1** · imports | P2 | Show fit confidence and overrides. Pin source, fitter, layout and materials. Skinned meshes need their own support | R15, R16, R20 |

Order: 17B.1, 17C.1 and 17D.1; then 17E.1 and 17F.2 with pilots; then 17A.1 and 17A.2; then 17A.3, 17F.1 art and 17G.1.

### Installation, state and attachment contracts

- **17A.2** must define absent, installed/unpowered, installed/emitting, unsupported and source-lost. The table covers OFF/NAV/ALL, quality levels, reduced flashes, show effects, gear gates, builder lenses, old saves, copy, undo and restore. Old saves keep their meaning until a migration is tested from Home to reload. A lighting migration never re-pins a changed model.
- **17B.1** keeps the triangle's host and shell. A returned surface normal does not identify a shell. Missing support shortens, splits or reports the run; it is never smoothed over.
- Every requested zone, including optional belly tape, ends as installed, shortened, review-required or omitted. The result states host, coverage, largest sampled gap and reason. Sampling must not be described as proof of continuous contact.
- Declared hardware density never changes with detail level.

### Optical treatment and native light experiments

- Unknown material stays opaque. Internal glow needs reference thickness, masks and preserved paint. Stik film is an authored approximation.
- `AreaLight3D` exists in the pinned engine. It must face the receiver, so a panel facing out from a wing cannot light that wing. Compare at most two per owner with the present Omni light. [API](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/AreaLight3D.xml) · [Shader](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/shaders/scene_forward_lights_inc.glsl)
- Compatibility lacks area textures and shadows, and Mobile glow differs from Forward+. Record any fallback. [Feature matrix](../research/night-flight-lighting/physical-led-research-2026-11-30.md#r14--exact-renderer-driver-and-material-capabilities)
- The pinned glTF importer reads emissive strength and point lights, but not transmission or volume. Never remove a required extension to make a file import. [Importer](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/modules/gltf/gltf_document.cpp)

### Discriminating acceptance fixtures

These are proposed engineering limits, not results. Fix the method and tolerance before comparing a candidate, and record the reason for any change.

| Property | Gate |
| --- | --- |
| Tape adhesion | Gap ≤0.5 mm, penetration ≤0.15 mm, no jump to another host or shell. Test ledges, hollows, close skins and small gaps |
| Tape frame | No flips or cracks; width error ≤2% on S, reversed, sharp, mirrored and scaled paths |
| Leakage | Blocked blue light ≤5% of the unblocked reference, on each renderer, also for a second aircraft |
| Lens and exposure | At 0/30/60/80°, near and far, hue holds and the core is not clipped at maximum gain |
| Detail transition | Integrated light changes ≤10% during subpixel motion. Report dropout near a 30 px span |
| Clock | Same accepted ticks at 30/60/144 FPS, with pause, scrub, reverse and reduced flashes. Emitter, skin and spill share one pattern |
| Lifecycle | Every 17A.2 state, extreme joints, lost host, cancelled Home work, replacement and debris leave no orphan light |
| Pilot orientation | ≥95% correct within 2 s at spans ≥30 px, with random poses and matched brightness |

Include controls that remove the emitter, clip its color, bridge a gap or light the blocked side. Keep separate references per renderer and device.

### Verification and delivery

Regenerate after changing hashed presentation sources, then run both generators' checks:

```sh
python3 research/aircraft-standardization/build_models.py
python3 research/aircraft-standardization/build_customization.py
```

Main tests: [geometry](../../app/tests/test_lighting_physical_geometry.gd) · [fleet](../../app/tests/test_lighting_fleet_attachment.gd) · [spill lifetime](../../app/tests/test_lighting_spill_attachment.gd) · [gearless aircraft](../../app/tests/test_ground_gear_lighting.gd) · [rendered path](../../app/tests/test_lighting_path.gd). Home snapshot and gear code are outside the companion hashes, so record their versions separately. Software rendering cannot qualify GPU cost, Metal or pilots.

### Performance, reuse and import delivery

- Compare baseline and candidate against OFF in interleaved runs. Measure fitting separately from flight.
- Try shared geometry and projected detail before new native bindings. MultiMesh may not reduce draws here.
- **17G.1** pins source and geometry hashes, axes, units, stable host IDs, fitter version, paths, optical profile and overrides. Display names are not identities. Preview, save, trial and reload must match or report staleness.
- External repositories are references only; record revision and license. [Choices](../research/night-flight-lighting/physical-led-research-2026-11-30.md#repository-use-decisions)

## Lamps that light their surroundings (FW-RGB-18)

Origin: the [night light audit](../research/night-flight-lighting/night-light-audit-2026-12-11.md). Normal flights use one outward light per lamp, owned by the [local-lights plan](local-lights.md). The older single [lamp wash](../../app/render/lighting/lamp_wash.gd) remains for Workshop trials and configured rigs. The [ray-tracing controller](../../app/render/ray_tracing/controller.gd) takes landing, navigation, strobe and tape lights; it leaves the wash out.

| Step | State | Remaining work and proof |
| --- | --- | --- |
| **18A** · night captures | Two views exist | Add Nav, a rig with tape, High, a 15 m low pass, the landing beam behind the gear, and the ray-traced mode |
| **18B** · blocked receiver | Raster test exists at Low, Standard and High. Spill without shadows still leaks | Run the ray-traced mode |
| **18C** · lamp wash | Delivered, with reduced use | None. [First capture](../research/night-flight-lighting/lamp-wash-2026-12-11.jpg) |
| **18D** · traced occlusion | Open | Traced lamps, spill and beam start outside their own housing. 18B passes, and gear and propeller shadow the beam |
| **18E** · exposure match | Open | Compare halo and lit-surface brightness. Retune only for a visible defect |

- **Open question for the raster owner.** On an RTX 3090 with a parked aircraft, the strobe changed only 263 pixels, all on the lamps. Is the tip light's exposure cap meant to leave the surroundings dark? [Views](../research/ray-tracing/VQ-RT-X1/windows-rtx3090-night-flash.jpg)
- AI companions carry no night kit.
- Do not add shadow-mapped landing or spill light on Standard. Both tracks measured it as too costly. Ray tracing supplies that occlusion. [VQ-RT-N2](optional-ray-tracing.md#64-later-tiers)
- Nothing changes in daylight or on Low, and saved builds keep their meaning.

## Fleet art and motion (FW-RGB-04/06/07/11–13)

1. **Repeat the fleet matrix** on every current family, livery and preset. The October images predate mount and lamp changes. [Fleet cameras](../research/night-flight-lighting/implementation.md#fw-rgb-12-seven-view-fleet-inspection-2026-10-26) · [Fixture](../AIRCRAFT-LIGHTING.md#checks)
2. **Review motion** at matched sky, camera and exposure. Repeat the wing/beam comparison with the current Night Radian, and inspect ribbons, view changes and pause. October's approach had a 0.1612 m runway margin, below the 0.5 m E3c1a limit, so it is not a landing result. [Approach](../research/night-flight-lighting/implementation.md#fw-rgb-13-synthetic-entry-approach-matrix-2026-10-26)
3. **Fill missing views:** ground, crossing, climb, approach and inverted, in day, blue hour, moonlight and dark; pilot, zoom, chase, orbit and fly-by. Port stays red, starboard green and aft white. Upper and lower shapes differ with bloom off. Compare native resolution first, then each upscaler.
4. **Check materials and rights.** A foam shell needs its own optical asset. Turbo Lumber may be distributed in the beta under its [notice](../../app/assets/aircraft-notices/turbo-lumber-evolution.txt), with [TT-17](../TIMBER-INTEGRATION-PLAN.md#remaining-work) package checks open. Reference videos give no photometry, reproduction rights or replica claim. [Sources](../research/night-flight-lighting/2026-10-25-sources.md)

## Renderer and whole-scene cost (FW-RGB-06/13)

**Lifecycle.** The beta 1 texture leak on Windows did not appear in the beta 2 High capture. A Windows Mobile run completed 720 frames at 1080p with a clean exit. An earlier continuous Mobile capture crashed for an unknown reason, so the trailer tool guards that path. Other targets need their own check. [December result](../research/night-flight-lighting/physical-led-qualification-2026-12-03.md#geometry-and-receiver-controls) · [Engine migration](../research/engine-upgrade/GDU-12/README.md)

**Timing.** Use the trailer director's `--frametimes` with `--warmup=30 --t=60` or longer. Run three interleaved repeats each of OFF, Classic RC and Festival at 1920×1080, and discard runs with competing work. Then repeat with the largest companion group: `--lighting-flight=normal --lighting-smoke=stock --companions=3 --companions-seed=1`. In December three companions were refused at admission, so that case waits for companion requalification. `--lighting-workload-audit=on` finds bursts but makes a run invalid for timing. [Interface](../../tools/trailer/README.md#real-time-lighting-measurements) · [RTX 3090 solo results](../research/night-flight-lighting/physical-led-qualification-2026-12-03.md#interleaved-1080p-timings)

| Proposed extra cost at 1080p | Limit |
| --- | --- |
| Standard | ≤0.25 ms CPU and ≤1.0 ms GPU, p95 |
| Standard with Show | ≤1.5 ms GPU, p95 |
| High | ≤2.0 ms GPU, p95 |
| Memory per active family | ≤8 MiB Standard, ≤16 MiB High |
| Main-thread staging | ≤20 ms p95, cold and warm measured separately |

Test integrated and discrete GPUs. Lights from aircraft, field and race gates still need one shared policy. [Light budgets](shadows.md#next-shadow-and-light-work-evaluated-2026-11-18) · [Apple targets](apple-silicon-performance.md)

## Package and pilot acceptance (FW-RGB-14–16, FW-N)

- **Physics (05/10/14).** Lighting never changes flight. Compare full physical rows on the current backend; the October check covers only 120 ticks per preset. A checkpoint holds no particle history.
- **Delivery (14/16).** Check generators, notices, packaged assets and exported flights. Exercise old presets, broken and stale builds, import/export, recovery, two instances and repeated Home/Workshop cycles. [October audit](../research/night-flight-lighting/implementation.md#current-completion-audit-2026-10-26) · [Release sequence](../TOOLS.md#release-sequence)
- **Pilots (15, FW-N).** Compare stock, Classic RC, Night Radian and Neon RGB without naming them, at 1080p. Aim for three RC pilots, one outside the art team. Pass: ≥95% correct bank and upright/inverted calls within 2 s at spans ≥30 px, no worse than stock, and a full takeoff, circuit and approach without orientation loss from effects. Publish counts, display, failures and comments. Also test reduced flashes, effects off, color-vision screening, large text, keyboard and controller. A small sample gives a provisional result.
