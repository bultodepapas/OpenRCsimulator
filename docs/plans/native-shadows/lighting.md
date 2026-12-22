# Light and material contract for the lab

**VQ-04b-S04–S09.** What casts, what receives and how light combines in the [standalone lab](README.md).

**Status.** The [Stik flight](../../../native/README.md#stik-self-shadow) uses one hard beam and diagnostic materials. A separate [horizon fixture](#geometric-horizon) tests a synthetic disc. Clouds, lamps, foliage, water, transmission and rotor exposure are proposals for [packets 4 and 6.3](work-packages.md#field-lighting-and-activity-extensions). The [game's S11d](../shadows.md#s11d--restore-direct-lighting-and-realistic-edges) also follows the direct-light equation below.

[Equation](#one-direct-light-evaluation) · [Horizon](#geometric-horizon) · [Content](#content-contract) · [Rotor](#rotor-experiment) · [Clouds and water](#clouds-water-and-atmosphere) · [Lamps](#local-lights-contact-and-ao) · [Runway lights](#club-runway-lights)

## One direct-light evaluation

Compute direct diffuse and specular separately in scene-linear RGB. For a finite disc let Ω be its solid angle and uⱼ nonnegative weights, normalized in **solid angle**. For each sample use the same primary hit and direction ωⱼ. Let Aⱼ, Wⱼ be actor and world visibility, f the world distance fade and w in [0,1] the chosen strength. For lobe ℓ and source i:

`Gⱼ = 1−w + w Aⱼ [(1−f) Wⱼ + f]`

`Dᵢℓ = Ω Σⱼ uⱼ Lᵢⱼ Tᵢⱼ Hⱼ max(0,Ns·ωⱼ) BRDFℓ(ωⱼ,ωout) Gⱼ`

`Lsurface = E + A_d I_d + A_s I_s + Σᵢ (Dᵢd + Dᵢs)`.

- E is emission. I is indirect light and A_d, A_s its accessibility. Start with A_s=1. L is incident radiance before the path transmission T. Keep authored energy apart from w, with w=1 for full strength.
- A local lamp has its own visibility and attenuation. A point or delta source uses its integrated beam and one direction, never a division by zero solid angle.
- For a uniform disc of half-angle α (radians) use `Ω=4π sin²(α/2)`. For normal-incidence irradiance E₀ set `L=E₀/(π sin²α)` before separate attenuation. Label units and included attenuation.
- For importance-sampled Monte Carlo with N draws from density p, positive wherever the integrand contributes, replace `Ω uⱼ` by `1/(N p(ωⱼ))`. Do not normalize by the realized sum. Test the unoccluded integral over independent seeds. Count the cosine once.

**Fast path.** Hard and spatial PCF use one direction and a scalar visibility. For a finite-source claim integrate at shading, keep per-sample coverage until the material is evaluated, or bound the scalar error per lobe and channel with [M09–M11](../../research/native-shadows-2026-12-11/math-review.md#m09--opposite-halves). A spatial PCF kernel has no angular meaning.

**Order.** `Lcamera = Tview Lsurface + LinScatter`, then exposure, tone mapping and display encoding. Keep visibility, haze, cloud path, ambient access and emission separately inspectable. No display-space correction, blanket shadow tint, clamp to display white or black decal on the final color. The blue under a wing comes from sky and bounce. An emissive LED stays legible.

**Day and night.** Use one authoritative primary direction and radiance. Equal direction, occluders and weight require equal visibility in fixed and flowing time. Switch sun and moon atomically with the maps, including angular size. Zero beam releases directional work. A moon above the horizon can contribute. The Vertical aid is a labeled overlay and never feeds collision or weather. Test eclipse, moonless night, reset, acceleration and frozen clock.

### Geometric horizon

**Q38 · Opaque reflection.** The [Vulkan and Metal control](../../../native/README.md#geometric-horizon) tests the hard gate and a synthetic disc on a mirrored triangle. Compute the geometric normal Ng from final deformed edges, with mirroring and face policy. Reject a degenerate surface. Cull a one-sided back face. For a two-sided opaque material orient the visible side to the viewer and use its shading frame Ns. For flat diffuse Ns = Ng. Do not apply a second cosine to a preweighted response.

1. Set `Hⱼ = 1[Ng·ωⱼ > 0]`. A direction below the triangle cannot light its opaque front, also with shadows Off, w=0 or f=1. Keep transmission and thin-sheet models separate.
2. For a uniform disc about unit L with half-angle α use `d=Ng·L` and a proven error ε. Reject the whole opaque reflected term when `d < −sin α − ε`. For `d > sin α + ε` every direction is in front. In between test each direction. Skip only that receiver's work: other lights and the object's casting stay. A hard source tests one direction.
3. Compare the [straight-edge integral](../../research/native-shadows-2026-12-11/field-review.md#finite-sun-on-a-tilted-surface) with explicit directions on a wire, flexed strap, mirrored wing and normal-mapped finish. Check facet banding. Inspect the direct buffer before changing bias.

**Low-sun diagnosis.** Use the [VQ-RTL A0–A1 comparison](../ray-traced-realism.md#1a-give-the-sky-and-field-separate-roles) with fixed beam, exposure and camera, and remove one blocker. For the same diffuse patch with unblocked direct D, indirect I and visible fraction v, expected contrast is `(1−v)D/(D+I)`. With D=1 and v=0.2, raising I from 0.25 to 3 cuts contrast from 0.64 to 0.20 at identical visibility. Then vary sky access and lower-hemisphere radiance separately. Reject a change that darkens an emissive marker or hides an error under exposure.

## Content contract

The [activity rows](work-packages.md#field-lighting-and-activity-extensions) own eligibility and field changes. Use displaced triangles on Club water, fixed geometry on the Kamo, and background radiance only for Phoenix imagery.

| Family | Caster | Receiver and test |
| --- | --- | --- |
| Fuselage, wing, gear, spars | Full mesh first, with stable part, installation and pivot IDs. Shadow-only mesh for verified rigid opaque parts. Correct mirrored winding. | Real self-shadow. Stopped wheel, loaded stance, gear up/down, folds, 90° bank, 180° roll. Missing part data rejects a proxy. |
| Controls, mechanisms, retracts | One interpolated transform buffer for both passes. Visibility includes ancestors. Separate hidden, never bound and destroyed. | Full deflection, spawn hidden then reveal, reparent, teardown, rest pose. |
| Rotorcraft, blimp, propellers | Slow blades cast. Blur geometry never does. Model ducts and hubs by real material. | Every rotor, counter-rotation, blade loss, a view through a disc. Do not inherit the fixed-wing aid. |
| Ground vehicles, debris | Current pose for wheels, suspension and body. Debris changes owner once. | Jump, wheel separation, rollover, rest. Remove old wreck planes when physical casts are valid. |
| Runway, terrain, pits, roofs | Terrain and structures with conservative bounds. Match seams and height morph. | Nearest visible surface. Wing above and below a roof, eave, slanted bank, shoreline. |
| Props, people, gates, fences | Eligibility per instance in mixed cells. Cutouts and sidedness survive batching. | Mixed batches and gate crossings against brute force. The game's 100 m collection radius is not a physical limit. |
| Trees, grass, windsock | Shared deformation, wind phase, centerline, inflation and cloth pose. Sway bounds in every cull. Near grass receives first, casts opt-in. | Gust, calm, freeze, restart, LOD and frustum edges. No rectangular tree shadow, no motion on pause. |
| Canopy, film, smoke, blur, effects | Explicit class. Ordinary blends and sprites cast no opaque depth. Unknown material reports a reason. | Glass may receive light. Smoke may sample transmittance. |
| Home, Workshop, inspector | Isolated light and visibility per world. Keep unshadowed previews cheap. | No live resource overwrite, phase drift or atlas resize. Home → Fly → Workshop → Fly. |
| Imported aircraft and sites | Geometry, cutout, proxy and installation without stock IDs. Name unsupported classes. | A photo backdrop cannot receive correct shadows. Admit only an authored receiver mesh with alignment evidence. |

The [Stik flex contract](stik.md#publish-final-geometry) applies at a fixed root too. For [weather and holds](stik.md#weather-and-holds) share one deformation across color and depth.

### Three cases where source geometry alone is insufficient

**Extra 300 and magnifier.** [Aircraft setup](../../../app/render/airplane.gd) can install a [flight shell](../../../app/render/aircraft_flight_shell.gd) with noncasting color batches and separate shadow-only geometry, while the original node still reports visible. Inventory effective ownership per carrier. Pick exactly one source or batch per covered part and light. Switching, repaint or replacement changes the keys atomically. The [magnifier](../../../app/render/camera/magnifier.gd) is a separate color view, also for [helicopters](../../../app/helicopter_main.gd). Auto shows it below 4% of view height and hides it above 5%. Its visibility mask must not affect lighting. Compare [shell](../../../app/tests/test_aircraft_flight_shell.gd) and [magnifier](../../../app/tests/test_camera_magnifier.gd) fixtures in Q20.

**Field ownership.** The [field projector](../../../app/render/field_projected_shadows.gd) installs the windsock and keeps a whole old cue group if one member fails. [Scenery](../../../app/scenery/scenery.gd) supplies population, worktop and cell contacts. Map each to a stable owner and tagged receiver in the cook. Never import a pre-darkened contact mesh as a blocker. Start F with one 1024² field map plus an optional aircraft tile, admitted only if Q19 passes. Replace whole groups atomically. The game's `--field-shadows=off` keeps fallback contacts and differs from global Off.

**Crash fragments.** The [wreck](../../../app/render/crash/wreck.gd) updates contact poses, then applies the [distance fade](../../../app/render/shadow.gd) per receiver. The [ownership test](../../../app/tests/test_shadow_ownership.gd) swaps near and far fragments and moves the paused camera. The lab must also transfer ownership per view and epoch. Direct geometry and a full-strength contact proxy cannot coexist.

**Cook.** Index rigid opaque geometry by exact position inside one carrier, keeping bounds and material ranges. For masked or deformed parts include UV, vertex alpha, weights, joints, phase and morph. Zero padding before hashing. LOD needs a conservative light-plane error in texels plus thin-part and motion tests. Mask IoU alone cannot qualify self-shadow. On a digest mismatch draw the full source.

**Alpha and wind.** Share cutoff, sampler, UV transform and deformation in color and depth. Start with coverage-preserving mips. Test hashed coverage only on subpixel foliage, with stable rest-space hashes, interpolated derivative scales and a remap back to uniform thresholds. Never vary seeds per frame, split or view. Measure discards, early-depth loss and overdraw.

## Rotor experiment

Optional, and independent of the baseline inset. A fast prop can look still when every frame samples one phase. An opaque disc exaggerates the shadow. Compare a blade-only radial occupancy model with exposure integrated over accepted presentation time.

1. Cook a 36×240 polar grid per blade layout in rotor space: union of blades per radius, without hub and spinner. One R16F fraction per ring is 72 bytes. For partial exposures 36×241 unsigned 16-bit prefix counts are 17,352 bytes.
2. Intersect the light ray from P with the plane at C, normal N: `t=dot(C−P,N)/dot(L,N)`. Require positive distance inside the emitter segment. Near-parallel, deformed or edge-on blades need geometry or a bypass. Use the scaled rotor basis.
3. Blend instantaneous coverage and the angular mean through the current 12–48 blade-passages/s range as a perceptual comparison. For a physical shutter use [timestamped knots and the signed prefix integral](../../research/native-shadows-2026-12-11/math-review.md#m12--time-occupancy). A single sweep needs a certified affine phase law. Never run extra physics ticks. Remove the instantaneous blade from depth only when the replacement includes it. The hub stays a separate blocker.
4. Combine one rotor's transmission per ray with other visibility before filtering. Products of separate time averages are biased for overlapping synchronized rotors. Invalidate on broken blade, fold, pitch or installation change. Fall back to current geometry.
5. Compare 64/256/1024 **time** samples with the analytic controls. Test contact and cockpit views at 30/60/120/144 Hz, near-commensurate RPM and reversal. Reject a solid disc, double hub, phase jumps or unbounded cost. Score shutter fidelity apart from pilot comfort.

**Tinted film trial.** For an authored thin sheet with absorption σ per metre, path d and coverage a use RGB `T=(1−a)+a exp(−σd)`, only behind the sheet and once per film. Nearest R32F depth plus RGBA8 at 512² is 2 MiB. Test before, between and behind two films against multi-hit rays. Reject one layer if overlapping skins matter. No deep maps for the fleet without a shown benefit.

## Clouds, water and atmosphere

- **Density.** Start with an analytic native function driven by accepted seed, transport and clock. Cache only if profiling supports it, keyed by recipe, seed, resolution and generation. A stale or full cache returns to analytic. The field is noise, not a measured optical depth. The game's [tile cache](../../../app/render/cloud_shadow_map.gd) staggers its bakes and reads back. The lab starts with no texture round trip. In Q22 drop the last consumer mid-bake, request the seed again and deliver the old result late.
- **Projection.** For a thin deck at H and receiver P below it `q=P.xz+(H−P.y)L.xz/L.y`, only for a clearly positive L.y. Fade at the horizon and return one above the deck. Apply drift once. Compare linear coverage with `Tcloud=exp(−∫σ_t ds)`. Do not exponentiate radiance that is already attenuated. Keep visible cover, mean overcast and beam contrast separate. A relative multiplier can exceed one, physical transmission stays in [0,1].
- **Receivers.** Evaluate at the true position on aircraft, people, foliage, roof, banks, water and soil. Test near-deck samples, a shore transect and a climb through the deck. Never change atmospheric physics.
- **Water.** Attenuate direct diffuse and specular once. A reflected image already carries lighting. A static probe excludes moving shadows as well as meshes. A planar view shares maps only where its receivers are covered, so include its frustum in the fit or report a simpler mode. Never borrow screen-space contact from the main camera.
- **Haze.** Analytic at first. Optional shafts replace in-scattering with steps of `Tview(s) σ_s phase Li Tcloud(s) V(s) Δs`. A quarter-size 1080p grid × eight steps is 1,036,800 samples. No second fog term, no shaft through a shelter, identical color at zero extinction.

### Separate the displayed sky, beam and transport clock

The game's [world lighting](../../../app/render/world/world.gd) keeps stepped source identity and strength, and may interpolate the visible direction between like sources. On handover it keeps the current source until the step. Never interpolate between opposite directions. In the lab use exactly one displayed beam vector for lighting and depth. Carry the stepped light ID and strength, disc direction, two cloud-light weights and directions, physical angular diameter and visual radius. [Large Moon](../../../app/render/world/sky_state.gd) changes apparent size, not the penumbra. Do not refresh a static probe every frame.

[Shader phase](../../../app/render/shader_clock.gd) wraps at 1,024 s. [Cloud transport](../../../app/render/weather/cloud_transport.gd) instead snaps full accepted time and its anchor to the step in float64, then applies velocity and wraps position. Record both times and the weather generation. Invalidate on change or rewind at equal tick. Toggling cloud shade keeps [disc masking](../../../app/render/sky.gdshader), [glare](../../../app/render/landscape_upgrade/sun_glare.gd) and [star occlusion](../../../app/render/world/stars.gdshader).

## Local lights, contact and AO

Three separate decisions per emitter:

1. **Admit a visible source.** Keep [scene policy](../../../app/render/lighting/scene_light_policy.gd), [owner budget](../../../app/render/lighting/lighting_scene_budget.gd) and [installed rig](../../../app/render/lighting/lighting_vfx.gd) distinct. Legacy level 0 gives Low/Standard/High totals of 0/2/4, at most two per ordinary owner or four for a fitted one. Standard can add a third to a fitted owner that already has two. The strobe is separate. Managed levels 1–5 distinguish inherited from explicit quality. Order in the rig: navigation tips, tape, tail, wash. Publish decreases before increases.
2. **Grant shadow faces.** Start Q21 with one tape light. Extend to tip, strobe and tape under High aircraft lighting with native shadows and permission (legacy or level 5). Wash stays shadowless. [Club fixtures](../../../app/render/landscape_upgrade/club_fixtures.gd) have their own gate for work lights and the beacon: powered, visible and intact mounts, high scenery, Forward+/Mobile, native High/Ultra or Current with the High profile, plus level 5 and a grant if managed. Keep [caster claims](../../../app/render/shadow_field_policy.gd) apart and test both release orders. A spot costs one face, an omni six. Four 256² D16 cubes cost 3 MiB. If a face fails release the whole grant and keep the lamp lit. Do not extend this to every lamp.
3. **Optional local RT after H05.** The game's [selection](../../../app/render/ray_tracing/light_selection.gd) uses source-ID or positional capacity. Missing limits mean zero for IDs and eight for positions. Use stable emitter and binding generations, also for two lamps within 2 cm. Refuse ambiguous transfer. Keep emitter size apart from housing exclusion. One shadow result per source. Record standby raster cost.

**Q40 · Lifetime.** For [managed field groups](../../../app/render/landscape_upgrade/airfield_lighting.gd) reserve spot, omni, receiver and view limits atomically, including outside use. A pair of threshold spots fits together or not at all. Deleting one light must not revive the previous grant on its node. Include a night frame with lamps only.

**Fireflies.** [Dusk fireflies](../../../app/scenery/ambient/fireflies.gd) are the stress case. Sprites never cast. Their four reusable omnis are shadowless in raster and may enter the RT list. Swap two flashes in one slot at the same tick after a camera edit. Without a stable identity drop temporal priority and never reuse the last shadow. For the [run 29 control](../../research/scenery-investigations/SC-FIREFLY-RT/README.md) repeat the three pilot views plus one within a metre, with an opaque leaf between source and surface. Equal pilot pixels do not certify a traced lamp.

**Ranking.** Rank by receiver importance, projected area and attenuated luminance per face, ties by owner and lamp ID. Start with a challenger needing 20% more for 0.25 accepted seconds. Revoke at once on loss. Publish a cube only when all faces match. Test seams, near clip, own airframe, a mount under a moving wing, blink and two owners. Landing and flood trials stay off until a real night case passes.

**Indirect trials.** Evaluate O1 diffuse access and R0 reflection occlusion in all four combinations on sky, lacquer and water, against [the specular experiment](../../../tools/graphics/raytracing/patches/0007-openrc-rt-specular-occlusion.patch). Do not count a blocker twice with SSAO or a probe. They are never evidence of a correct directional shadow, and stay apart from H06/H07.

**Contact.** Fix wheel geometry and bias first. AO attenuates indirect diffuse only. A contact ray is a short **direct** refinement with thickness and confidence, zero when depth is missing or off-screen. `lerp(V,min(V,Vcontact),confidence)` is a bounded approximation and never combines independent maps. Reject wall bands, halos, double energy loss and edge popping.

## Club runway lights

Q33/Q40 with the game's [runway owner](../../../app/render/landscape_upgrade/runway_lamps.gd), [stake handoff](../../../app/render/landscape_upgrade/airfield_lighting.gd) and [checks](../../../app/tests/test_runway_lamps.gd). Count built, visible, powered, granted and contributing sources separately per world and view.

1. **Fallback.** Low lighting keeps painted pools. Test the managed near-marker pair with one, then two free spot slots, only while real stakes are inactive. Active stakes leave no duplicate marker light or pool.
2. **Real stakes.** Twelve warm edge omnis, six threshold positions with two opposite spots each, four runway end lights (REIL) and two opposed beacon spots: thirty nodes, all raster-shadowless. Green faces each approach and red the runway. Thirty nodes do not mean thirty RT grants.
3. **Clock.** At full night REIL at 0, 0.07, 0.6 and 1.07 s is dark, full, dark, full. The beacon turns a quarter in one second and fully in four. With reduced flashes expect steady stakes, no REIL or sweep and a dim steady lens. Test day, dusk and return to night.
4. **Aperture.** In the optional [engine selection](../../../app/render/ray_tracing/controller.gd) compare REIL and beacon diameters of 0.08 and 0.30 m with radii of 0.04 and 0.15 m. Keep [housing stops](../../../app/render/ray_tracing/light_selection.gd) independent. Swap two source IDs and invalidate one radius. A missing grant keeps the lamp unshadowed.
