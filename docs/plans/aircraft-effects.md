# Five rare aircraft effects

**UI-FS-07 · Official design selection · 12 December 2026**

[Achievement rules](aircraft-achievements.md) · [Original materials](earned-aircraft-finishes.md) · [Concept notebook](../research/twenty-impossible-skins-2026-12-12.md) · [Measurements and reproducible checks](../research/earned-finishes-2026-12-12.md#five-effects-source-checks)

**Start with Sun Eater.** In one head-on pass the Corsair should carry a black center behind its spinning propeller, bend the real tree line into a loop and show its own gull wings twice. The pilot must still be able to tell which way the aircraft is banking.

The five designs below are selected for the F4U. Reactor Green replaces El Cóndor de Nobsa in the selection. The four original finishes remain independent. The team still needs to build and qualify these effects. All numerical art settings, budget targets, IDs and unlock thresholds below are proposals.

| Design priority | Proposed paint ID | The shot that earns its place | Section |
| --- | --- | --- | --- |
| 1 · **Sun Eater** | `earned_sun_eater` | A real object beside the runway travels around a second image of the horizon. | [E1](#e1-sun-eater) |
| 2 · **The Last White Bird** | `earned_white_bird` | A dark flock tears free of the high wing. A single white leader dives home. | [E3](#e3-the-last-white-bird) |
| 3 · **The Pilot Inside** | `earned_pilot_inside` | Land once and watch two smaller aircraft land a second apart inside your fuselage. | [E4](#e4-the-pilot-inside) |
| 4 · **Reactor Green** | `earned_reactor_green` | Through a clear shell, an electric-green wave runs up a bulkhead, leaves a wet line and rolls back. | [E2](#e2-reactor-green) |
| 5 · **Private Thunderstorm** | `earned_thunderstorm` | A pearl cloud swells behind the canopy. A red crown grows out of the cloud at level-off. | [E5](#e5-private-thunderstorm) |

## Delivery order

Run the optics and liquid experiments early because each can expose a fundamental rendering limitation. Develop against a disposable authorized fixture. Keep the original [Gold journey](aircraft-achievements.md#delivery-sequence) as the first production proof of earned access.

| Review | Owner | Work in dependency order | Evidence to proceed |
| --- | --- | --- | --- |
| 01 | Model and rendering | E0 identity, masks and reset. E1.1 stock propeller test. | Exact imported surface report, unmodified reference aircraft, no hidden hub. |
| 02 | Graphics | E1.2–1.4, first a marked grid, then the live field and the moving windsock. | Head-on lens, foreground and edge tests prove the effect. Keep the grid alongside the beauty shot. |
| 03 | Shell and QA | E1.5 and E6 for Sun Eater. Begin E2.1 on an isolated chamber in parallel. | Prove selection, preview, flight, cancellation, deletion and restart with a disposable test rule. Record the full cost of screen reads. |
| 04 | Presentation and native | E0 accepted samples. Run E2 chamber motion and E4 delayed landing independently on the shared observations. | Stable fluid volume and delayed contacts at equal ticks. No change to recorded flight. |
| 05 | Animation and art | E3 flock and E5 storm independently. Reuse E0 ownership, visibility and animation timing. | The bird and weather settings retain their original meanings. Each effect passes its own motion and still tests. |
| 06 | Release | After Gold 07c.4 and U3/U4, admit each approved E7 rule. Repeat the saved production journey and E6 per effect. | Each effect can ship, fall back or be disabled independently. Hold an unsuccessful effect without delaying the others. |

## E0 Shared presentation contract

**E0.1 · Bind only after authorization.** Extend the [common resolver](aircraft-achievements.md#paint-and-workshop-integration). A single ID selects one base finish plus an optional effect. Keep geometry, shader templates, tier-specific textures, bounds and test thumbnails in a signed-off content inventory with hashes and source rights. Resolve transitive dependencies and require the correct aircraft, purpose, pilot and saved-view token before full loads, at the end of staging and before adoption. A locked card loads a thumbnail. A direct ID, old preview, copied kit or variant never grants access.

**E0.2 · Establish the visual boundary.** Follow [F0 and F1](earned-aircraft-finishes.md#f0-prove-the-model) on the verified Midnight model. Reconcile the 30 imported targets including the four differing source indices. Restore from neutral bindings between candidates. Keep Workshop on factory materials. Use a render-only sibling under the presentation owner for moving geometry and optical patches. Follow the presented transforms of the cowl and hinges without parenting effects under the spinner or the model subtree used for crash inventory, camera framing or shadow measurement. Any replacement skin panels require separate reviewed geometry and caster proofs. Keep the approved stock model, physical shape and calibration intact.

Stage one candidate with operations for prepare, bind, accepted sample, present, suspend and dispose. Keep its resources instance-local apart from immutable templates and maps. Give each worker result a model generation and request token. Release canceled candidates, pending uploads and old roots after safe teardown. Watch [material retention](../../app/render/airplane.gd#L306-L321) and the [closed presentation proof](../../app/render/presentation_sources.gd#L31-L61). A new source in that proof requires a versioned migration. Keep earned assets out of Workshop exports.

**E0.3 · Separate flight observations from drawing.** Sun Eater needs the final view and accepted clock only. For stateful finishes, factor the existing [presentation connection](../../app/main.gd#L1268-L1271) into a dispatcher. Sample before [render cadence coalescing](../../app/main.gd#L1526-L1542). Preserve wind sampling order and cost when disabled. No second simulation subscription, achievement event or random draw from the flight. Consume only the fields needed for the active finish.

| Input | Source and use |
| --- | --- |
| Flight identity, branch after restore, integer tick and interval | Use [accepted intervals](../../app/sim/simulation.gd#L717-L734). A [reset sample](../../app/sim/simulation.gd#L318-L348) initializes history. [Restore emits no stepped sample](../../app/sim/simulation.gd#L1088-L1118). Initialize on attachment. Reject duplicates and missing intervals. |
| Previous and current accepted body values | Read the [13-component state](../../app/physics/rigid_body.gd#L1-L18) in float64. Convert through the [shared frames](../../app/render/frames.gd#L1-L41). Keep display interpolation out of triggering and acceleration. |
| Intended wheel support, general contact, clearance and terminal state | Reuse the accepted contact facts. Distinguish [intended main support](../../app/statistics/fixed_wing_adapter.gd#L128-L149) from damage or any compression. [Cached compressions](../../app/sim/flight_session.gd#L3633-L3641) can be absent. Share a detached observation or measure the existing fallback once. Unknown evidence disarms the affected cue. |
| Presented root, fold, camera, pose fraction and view | Follow [the posed aircraft](../../app/main.gd#L4033-L4062) after all articulation. Bind view-dependent data after [final camera correction](../../app/main.gd#L1692-L1708). Apply the same order to Home and [fixed captures](../../app/main.gd#L4088-L4125). |

Use bounded numeric state. Prefer one packed native C++ update for the chamber math if profiling justifies its binding cost. Batch new data for display once per presented frame. Avoid per-bird calls, per-tick scene changes, disk access, texture uploads and history queries. Keep render objects on their owning thread.

**E0.4 · Clocks and discontinuities.** Use [ShaderClock](../../app/render/shader_clock.gd) for repeating detail and unwrapped accepted ticks for one-shot events. Register globals before prewarming. Home defaults to its still 37 s frame. Offer **Play effect** on the authorized, focused model with an isolated 240 Hz demonstration and an orbit control. Stop on parking, blur or close. Scripted capture bypasses the normal signal, so feed a recorded cue sequence or a named fixture. Never fabricate history from a single pose.

On a hold freeze time-dependent state and keep camera-dependent perspective correct. On impact freeze the last accepted state and retire external patches before wreck handoff. On [accepted reset](../../app/main.gd#L3392-L3429) retire the old epoch. On [restore](../../app/main.gd#L2899-L2933) validate and install matching history after successful commit and before posing, even at the same tick. Match source flight, branch, checkpoint or trace digest, model and effect hashes, cue version and tick. Re-stamp validated history into the new epoch. A failed physics restore keeps the previous state. A successful physics restore with failed visual adoption retires old effects. Save only required presentation state, including the chamber normal, relative angular velocity, reversal axis, zero-g latch, previous pair, wet-film and bubble state, seeded ages, trigger latches and delayed ring. Alternatively replay the detached sequence from a known start. Respect [existing checkpoint exclusions](../../app/main.gd#L2788-L2825). Without history, start settled, clear stale effects and rearm on fresh samples. Mark such captures as missing continuity. Never change a physics checkpoint or player ledger to recover an animation.

## E1 Sun Eater

### E1.1 Measure the opening and prove the rotor

The source [measurements](../research/earned-finishes-2026-12-12.md#five-effects-source-checks) show that painting the cowl leaves an open center. The [model nose points toward −Z](../../app/data/aircraft_models/f4u-corsair-250.json#L13-L19). Try an optical insert centered on the nonrotating thrust line at **Z = −0.365 m** in neutral model space, just ahead of the lip. Start with a 0.052 m central clearance and 0.134 m reference radius. The engine projects through the center. Leave it, the hub and blade roots in front. Use a recessed near-black surround and a razor-thin white rim to read as an eclipse. Inspect the seam and oblique clearance before signing off the position.

**Stop if the factory hub disappears.** The [blur profiler](../../app/render/propeller_blur.gd#L125-L145) filters by surface radius. Its [copies](../../app/render/propeller_blur.gd#L376-L408) use the returned blade surfaces, while [update](../../app/render/propeller_blur.gd#L551-L583) hides an entire original mesh. The authored hub shares a rotor node with the blades but falls below the radius threshold. The [fleet test](../../app/tests/test_propeller_blur.gd#L11-L15) omits the Corsair. Compare stock and dressed hub masks at rest, 239/240/241, 600, 959/960/961 RPM and spin-down for three blades. Confirm measured count, actual [diameter scaling](../../app/render/airplane.gd#L369-L381) and broken-prop teardown. If reproduced, repair the common blur copy rules before tuning the lens. This is an import-dependent risk.

### E1.2 Build the eclipse before distorting scenery

1. Start with the noncasting insert and a charcoal airframe with two high-contrast underside bars. A primary white ring and a fainter, thinner inner ring must read even with glow and sky reflections off. Keep the hub visible. A bright sector drifts once every 1,920 accepted ticks independently of RPM. Use pixel derivatives to broaden a subpixel ring and bound its energy.
2. Build a synthetic test field with a horizontal line, numbered vertical posts, two different wingtip colors and an occluding pole. Project the center C and the ends of the two model-space rim axes into **internal 3D pixels**, using the final camera and actual viewport. For head-on views, R is the projected reference radius. At oblique angles assemble the two projected radius vectors as columns of B. Compute `q = inverse(B) × (P − C)` for output pixel P. This is a local approximation. Compare against ray-plane intersection at close range. Fade out before a singular basis, near-plane intersection, behind-camera point or rear-facing view.
3. Draw only a bounded patch within 2.5 radii. Use ordinary scene depth testing and no shadow or depth writes on the warp. The core is a separate opaque insert or a strictly masked inner portion of the same draw. Keep the insert inside its approved opening and limit it to front-facing exterior views. Try fading the optical effect between 0.75 and 0.35 on the dot product of the nose direction and the unit vector from the cowl to the eye. Retain a fixed painted lip underneath. Derive the view from the current camera pass, including projection jitter. Outside the rim, test each destination against the projected lens plane. Occluding poles, blades and nearby parts win.

### E1.3 Bend the actual field

Prototype a signed inverse lookup. In the head-on case B is R times the identity in aligned screen axes. This is an art-directed optical model. [NASA’s visualization](https://science.nasa.gov/svs/black-hole-accretion-disk-visualization/) guides the asymmetric light and repeated images. [Bruneton’s beam tracing](https://ebruneton.github.io/black_hole_shader/) is a comparison for a later precomputed lookup if the simple curve fails.

```text
r = length(q)
n = q / max(r, epsilon)
1 ≤ r < 2       b = 4.8 × (r − 4 / r)
2 ≤ r < 2.5     t = 2 × (r − 2)
                b = 4.8t − 2.6t² + 0.3t³
r ≥ 2.5         leave the destination unchanged
S = C + B × (b × rotate(n, phi(r)))
```

- **Secondary wings.** Begin with zero twist. Negative b samples across the center and reverses image parity. A far, front-facing wingtip about 10.365 radii out appears again at **1.193 R**. Check both marked tips against their actual projected positions. At close range solve with measured tip coordinates. Add a slight radial twist only after the reference matches. Fade twist and its slope to zero at the outer join. Keep the original tips outside the effect.
- **Outer edge.** The cubic reaches 2.5 with slope 1. At the inner join it starts at zero with slope 9.6. Keep the rim independent of the field warp. Test an unbroken line across both joins. The radial lookup reaches 14.4 R before filtering, far wider than the output. Budget a full screen copy or a correctly padded source. A 5 R square alone cannot supply the second wings.
- **Filtering.** Read immutable opaque color and depth. Compute source gradients before divergent branches. At strong compression try two or four footprint taps versus prefiltered color. Inspect all contributing depth taps and reject samples outside the frame, nearer than the effect plane or contaminated by the foreground. Treat clear sky separately. Near silhouettes prefer a valid single tap or the original destination. Avoid edge clamping, one-pixel sparkle and depth-blind mip bleed. Follow the [existing renderer-specific depth reconstruction](../../app/render/lake/water.gdshader#L137-L148) and [refraction guard](../../app/render/lake/water.gdshader#L188-L195).
- **Actual horizon.** Near `b = 0` the source is usually the hub or other foreground hardware. A radial lookup cannot see through it. In a narrow band around `r = 2` try a second mapping from a visible strip beside the airplane. Use a projected horizon tangent h, screen-down perpendicular v, clear strip start A and length L. Compute `u = fract(atan2(n.y,n.x) / TAU − seam)` and sample `A + L × u × h + k × R × (r − 2) × v`, where k controls strip thickness. Feather the strip into valid radial taps on either side. Hide the seam under a thin filament and protect both ends. Derive the angle in a horizon-aligned screen frame, compensating for roll in B. Begin with a level head-on camera. Use a test pass that moves a real windsock along the strip. Its echo should travel one turn per strip length. Track the unwrapped angle against `2π × travel / L`. Verify the reversed image at the crown. If the strip is occluded, clipped, unstable or absent, fade to a faint ring. The lap is a staged optical illusion, never a promise to show a hidden object.

### E1.4 Choose the draw path

**First candidate.** One unshaded, fog-disabled spatial warp with screen and depth samplers. Place it after opaque geometry and sky, ahead of the transparent rotor fades using an explicitly tested [material priority](https://docs.godotengine.org/en/stable/classes/class_material.html). Keep the shell depth-tested. Godot’s [3D screen copy](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html) omits transparent objects. Inspect the [cutout tree line](../../app/render/treeline.gdshader#L95-L101) and [windsock](../../app/render/windsock_fabric.gdshader#L26-L53) in the actual opaque source. Transparent water, rain, stars, smoke, canopy and propeller fade cannot be required in the sampled image. Check both sides of a lake crossing and disable the bend where ordering cannot be resolved.

**Comparison if necessary.** On supported Forward+ or Mobile configurations, compare a [pre-transparent compositor pass](https://docs.godotengine.org/en/stable/classes/class_compositoreffect.html) after sky with explicit resolved source, depth, crop bounds and separate write destination. Never read a neighboring pixel from a buffer being modified in place. Test MSAA, viewport resize, HDR and reconstruction. Register and remove only our own effect. Preserve [the RT controller’s compositor list](../../app/render/ray_tracing/controller.gd#L947-L951) and its [post-transparent pass](../../app/render/ray_tracing/shadow_composite.gd#L151-L162). Compare RT on/off for double darkening. Retain the spatial or rim path on [unsupported renderers](https://docs.godotengine.org/en/stable/tutorials/rendering/compositor.html). A second live field render is outside the baseline.

### E1.5 Prove the illusion

| Shot | Inspect | Failure action |
| --- | --- | --- |
| Locked grid, then left and right low passes | Original tips plus two inverted echoes, straight outside 2.5 R, one smooth windsock lap on a valid strip. | Compare the raw source, depth, validity mask and final image. Disable the strip separately. |
| Propeller sweep with fence in front | Rotor occludes the eclipse correctly in every blur state. No second fence, pasted hub or luminous hardware. | Fix depth or stock blur first. Hold the advanced pass. |
| Orbit, edge exit, camera cut, FPV and magnifier | Edge samples fade. No bending of controls, HUD, cockpit or the other viewport. | Keep the local rim and shut off screen reads. |
| Small or distant aircraft | Try enabling at projected minor radius ≥24 px, disabling below 18 px. At 1080p compare mip shimmer, silhouette and the cost of the first copied frame. | Use a passive rim for tiny views. Release the screen-reading material when inactive. |

**First playable milestone.** From a verified disposable grant, orbit the actual Corsair, fly the pass, turn away, pause, return to Home, switch to factory and reopen. Retain paired images and timings. For a 50° vertical FOV and 1080p, 24 px requires a lip distance of about 6.47 m or less. The 18 px exit is near 8.62 m. A full span of 30 px gives only about 1.45 px of nose radius. Prove the full lap in a framed close pass and the distant tip ratio in a narrow-FOV fixture. At ordinary distance preserve a bright rim and a dark, unmistakable gull-wing pattern. Record the active tier. Do not change the [pilot camera defaults](../../app/spec.gd#L59-L81) to force an effect. A decorative ring alone cannot pass the full Sun Eater review.

## E2 Reactor Green

**The look.** A clear, thick-walled airframe with black ribs carries brilliant fluorescent green fluid. The viewer sees the field through the dry part, a luminous curved meniscus, darker emerald depth, tiny rising bubbles and a streak that drains after the liquid falls away. On braking the fluid piles up at the front. In a smooth coordinated turn it stays pressed toward the belly. Liquid Metal remains a reflective exterior. Reactor Green is an actual moving volume inside the airframe.

### E2.1 Prove a transparent chamber

1. Build one sealed, half-filled convex test bay with an opaque frame, thin clear outer surface, independently closed fluid and a visible air gap. Place a striped pole behind it. Orbit through both sides and invert it. A stripe must remain visible through air. The liquid surface must close the volume at every angle. A glowing green tint over the original opaque fuselage fails.
2. Fit the first bay in the fuselage clear of the cockpit and retracts. Open both opposing panels within the reviewed masks and clear any interior liners from the dry sightline. Build watertight returns around cut edges. Commit replacement panels, matching caster structure, sibling bays and opaque fallback closures as one unit. Map three more chambers to the center wing and two outer panels. Conceal partitions at spars, keep real controls, glass, nav lights, propeller and landing gear untouched. Keep independent volume in each bay. There is no fluid transfer across a hinge.
3. Bind each outboard chamber to the real [fold hierarchy](../../app/aircraft/f4u_corsair_geometry.gd#L459-L529). Verify 0°, 56° and 112° plus a continuous sweep in both directions. The [ground fold](../../app/main.gd#L2225-L2247) advances on frame time. Use its presented pose to transform the plane at draw time. Do not differentiate it as a flight acceleration. For continuity checks pin or record that pose. During folding at rest use gravity and ignore fold-induced slosh.

### E2.2 Give the fluid weight

Use the two accepted endpoints, model meters and seconds. Let M map body forward/right/down to model right/up/aft, `M(f,r,d) = (r,−d,−f)`. R rotates those model axes into render-world axes. For a rigid chamber center let a be its fixed model-space arm from the actual state velocity datum. With [finite resources](../../app/physics/fixed_datum_body.gd#L1-L19) use [authored datum O](../../app/physics/mass_inventory.gd#L175-L181) throughout fuel burn. Do not move the reference to the changing CG. Keep the nominal arm fixed during normal unfolded flight.

```text
v_cell[j] = R[j] × (M(v_body[j]) + cross(M(omega_body[j]), a))
down      = (0, −g, 0) − (v_cell[1] − v_cell[0]) / dt
target_up = transpose(R[1]) × (−normalize(down))   when down is sufficiently large
```

Here R times a vector denotes rotation. Use the simulation gravity magnitude. Differencing world velocities includes rotation of the cell arm. Adding angular acceleration and centrifugal terms again would double count. [Apparent gravity](../../app/physics/glow/fuel_feed.gd#L92-L107) provides an independent sign check. Leave engine fuel, mass, inertia, trim and flight response completely separate. Avoid [start-of-step loads](../../app/sim/simulation.gd#L29-L37) as a substitute for both endpoints.

**Motion model.** Hold one unit normal n, relative angular velocity w and last turn axis per chamber in the unfolded body frame. Damping relative to the aircraft lets a steady turn settle. At each accepted step calculate the shortest rotation from n to the target. Use `angle = atan2(length(cross(n,target)), clamp(dot(n,target),−1,1))`. At an exact reversal use the previous perpendicular turn axis or a fixed least-aligned basis fallback. For aligned vectors set error to zero. Integrate the following damped response with bounded angular travel, remove spin around n and renormalize. Interpolate the result only for display.

```text
omega0² = magnitude(down) × k × tanh(k × H)       k = pi / L
w      += dt × (omega0² × angle × axis − 2 × damping × omega0 × w)
n       = rotate_by_rotation_vector(n, dt × w)
```

Use the chamber’s representative length L and fluid depth H. Start damping around 0.35. Compare the [moving-container reference](https://ntrs.nasa.gov/citations/19670006555) and [effective gravity](https://www.me.psu.edu/cimbala/Learning/Fluid/Rigid_body/rigid_body.htm). This is an artistic first-mode approximation. Bound the frequency and angular speed against the fixed step. For near-weightlessness, enter below 0.05 g and leave above 0.10 g. Hold the last valid world-space direction, transform it into each new body frame and damp remaining velocity. Do not normalize noise. On invalid inputs settle safely and report the lost interval.

### E2.3 Conserve the fill and light it

- **Volume.** Interpolate the previous and current normal in the unfolded body frame, choosing a stable arc on reversal. Rotate to world, then into each rigid bay’s current local frame. Solve height and clip once per displayed pose. Keep frame-driven fold pose out of accepted wet-film history. Fill `dot(n_local,x) ≤ h`. The center plane exactly bisects a centrally symmetric half-filled bay. For tapered bays or a richer 60% fill, bracket h between the minimum and maximum projected vertices. Bisect against the clipped volume of a validated tetrahedral decomposition. Compare a precomputed direction-to-height table against that reference before using it. Test random directions, upside down and edge-on. Target ≤0.5 percentage point absolute fill error per chamber.
- **Closure.** Intersect the plane with chamber edges. Weld coincident cuts, sort around the plane, wind the cap toward the air and share the same height with sides and contact line. Handle coplanar edges and near-empty cells. Change small ripple normals without displacing the seam. Fit persistent, bounded vertex buffers to the convex hull. Avoid rebuilding a scene node per frame.
- **Light.** Start with emerald `#044C32` in thick sections, vivid lime `#72FF23` in the body and a yellow-green `#DFFF83` rim. Treat these as sRGB art swatches. Use path length through the liquid for absorption, a narrow edge emission mask and a separate decaying wet film. Composite a few seeded bubbles along the bounded wet ray in the liquid shader. Let them rise to the cap. Interior billboards would be hidden behind the opaque liquid. Preserve bright green with glow off. Keep the lamps distinguishable at night. No world light or radioactive simulation.
- **Order.** Start with depth-writing liquid sides and cap, then one backface-culled clear shell with Fresnel highlights and restrained thickness cues. Keep the dry bay truly open. Inspect [transparency ordering](https://docs.godotengine.org/en/stable/tutorials/3d/3d_rendering_limitations.html#transparency-sorting) against canopy, folded bays, smoke, lake and neighboring wings. Optional transmission through the liquid can use a single bounded ray segment against a convex cell. Keep one composite per cell. Avoid piled transparent front/back walls. Start every tier with the same symmetric half-filled cells. Low uses one shell highlight with no scene copy or bubbles. Keep geometry and fill constant across distance changes. Admit a different fill only with its own complete reload and volume proof.

### E2.4 Flight acceptance

Use [existing sign fixtures](../../app/tests/test_overlay_telemetry.gd#L63-L79). At rest the surface is world-level. Forward acceleration raises the aft level and braking raises the front. At the center of a steady coordinated 60° turn, apparent down is about 2 g bellyward and lateral load is near zero. Sustained inverted negative g wets the roof. Positive g at the top of a loop can keep the belly wet. Differentiate those shots. Add a sideslip, 180° reversal, near-zero-g excursion and reload while the wave is returning. Hold the turn until settled and measure residual lateral lean. Record per-cell volume, direction error, settle time and first visible leak. Failure of the clear dry gap blocks this rendition.

## E3 The Last White Bird

**E3.1 · Seat the flock.** The parked aircraft is a tight mosaic of black starlings, with one white bird above the cowl and two pale bars below the wings. Sample area-weighted positions from verified neutral triangles. Assign each bird a stable seed, host, local frame, departure order and return slot. Exclude hinges, propeller sweep, gear, glass and lamps from the excursion. The [existing bird planform](../../app/scenery/birds/bird_planform.gd#L1-L16) faces +Z. Rotate it into the airplane’s −Z convention. Preserve its keel, wrists and tail articulation.

**E3.2 · Choreograph the break.** Start with the following 240 Hz demo. Derive signed bank from the accepted model right and up axes against world up. Select the high wing by the vertical component of the right axis. Inhibit initiation while inverted, near vertical, on the ground or without reliable flight context. Suppress drawing on folded wings without feeding render-time fold state into the cue.

| Phase | Cue | Result |
| --- | --- | --- |
| Gather | 48 consecutive airborne ticks beyond 35° absolute bank in the same direction | Latch one high side and a start tick. Small control corrections cause no flicker. |
| Peel | First 96 ticks | Release swept rows above the fuselage. The white leader pulls ahead. Leave a readable dark skeleton and protected tips. |
| Dive | Bank falls through 25°, reverses or 360 ticks elapse | Latch peel age. Send the white bird through the arch. Return only released rows from their current positions in reverse order over at most 96 ticks. Complete even on a sustained turn. |
| Rejoin | After return, require 120 ticks below 8° | Lock every bird to its current host immediately on return. Use the level dwell only for rearming. A snap reversal cannot start a second flock in midair. |

**E3.3 · Draw the flock.** Use cubic paths with matched endpoint positions and tangents. Resolve final anchors against the posed wing. Keep one leader and a bounded set of [MultiMesh batches](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) grouped by carrier. Test 128, 512 and 2,048 birds. Send the event age once per batch and static offsets per instance. Fit conservative bounds to the whole excursion. [Compatibility custom data](../../app/scenery/birds.gd#L25-L33) cannot preserve large tick IDs. Reuse [wing motion](../../app/scenery/birds/sky_birds.gdshader#L167-L199) and study [murmuration silhouettes](https://www.rspb.org.uk/whats-happening/news/starlings-murmurations). Keep this flock independent of [world bird scheduling](../../app/scenery/birds/birds_runtime.gd#L1-L14). No per-bird simulation or all-pairs neighbor scan.

**E3.4 · Reveal daylight.** Start with real air between the lifted flock and a feathered backing. In the full version, separately prove approved openings between spars on the high wing with sealed internal edges. Compare native, projected and RT shadows. The silhouette, tip markers and bank must stay legible. Low uses the backing, a traveling feather pattern and the white leader. Test opposite banks, aggressive reversal during peel, scenery birds disabled, pause, wing folds, shadow view and collision interruption. A missing wing must never masquerade as actual damage.

## E4 The Pilot Inside

**E4.1 · Sell the scale.** Frame a miniature flying field inside an oval wooden former on each fuselage flank. Bake original miniatures from the project’s [pilot and radio](../../app/scenery/people.gd#L71-L80), [folding chair](../../app/scenery/pit_chair.gd#L15-L48) and [windsock motion](../../app/render/windsock_motion.gd#L42-L51). Place a red thermos next to one boot. On an orbit it must cover the boot, then uncover it. Keep the tiny pilot looking at the approaching aircraft.

**E4.2 · Make a deep window.** Use [interior mapping](https://joostdevblog.blogspot.com/2018/09/interior-mapping-real-rooms-without.html) inside a depth-writing body material. Construct an eye ray in a rigid local frame for each aperture. Bound it to a shallow box, sample the far landscape, ground and a few depth-separated cutouts, then take the nearest covered surface. Reject parallel misses and fade to the frame at grazing angles. Test both flanks with independent handedness so lettering and turn direction remain correct.

Intersect a moving aircraft card in the same local ray test. A separate mesh behind the opaque material would be hidden. Its side holds a second, finite moving field. Stop after two inner worlds. The final dot can still be airborne as the first miniature lands. No self-sampling render texture, recursive viewport, second World, second physics session or additional pilot record. On Low use two parallax layers, a keyed aircraft strip and a small terminal inset. At distance retain the varnished oval and wing marks.

**E4.3 · Delay the real motion.** Keep 482 fixed-size samples at 240 Hz. Write the current sample first. Each entry includes epoch, full tick, relative height, signed runway position, pitch, bank, approach direction and intended support. Read the first inset at `t−240` and the second at `t−480`. Require matching stamps. For smooth playback blend adjacent displayed transforms from the same tick interval and latch contact edges on the exact accepted tick. Use (t−241, t−240) and (t−481, t−480) as brackets. With only 481 slots writing t would overwrite t−481. A previous display frame can be eight ticks old at 30 fps. Carry contact edges across skipped display frames.

Compress approach distance into a short runway. Keep height monotone and put the wheels on the miniature surface at the original support sample plus the delay. Show bounce, rejected approach, go-around and touch-and-go with their original spacing. A touchdown visible inside the model never counts toward Statistics. If a flight ends before the delayed moments, freeze with the flight. Allow a separate inspection replay of the captured ending. Any extra demonstration time belongs to the private preview.

**E4.4 · Prove timing.** Test `T+239/240/241` and `T+479/480/481` with a second edge at `T+37`. Exercise a sidehill, missing samples, early exit, a mid-delay restore and two successive launches. Keep the miniature parked during warmup. No pilot from the last session can appear.

## E5 Private Thunderstorm

**E5.1 · Sculpt a storm.** A graphite belly holds a local rain curtain. Pearl towers rise behind the canopy, lit from inside by a muted blue pulse. A branching red crown grows upward at the crest. Use [NASA’s red sprites](https://science.nasa.gov/earth/earth-observatory/sprites-camera-action-153422/) for shape and [volume compositing](https://developer.nvidia.com/gpugems/gpugems/part-vi-beyond-triangles/chapter-39-volume-rendering-techniques) for depth. Keep the navigation lamps exposed against dark, fixed panels.

**E5.2 · Light a bounded volume.** Begin with two scrolling, prefiltered relief layers over an opaque base. Compare a close rendition with 6–8 samples along a ray limited to an authored thickness field. Use a small tileable 3D density texture, baked directional attenuation and front-to-back accumulation. For each step use `alpha = 1 − exp(−density × extinction × step_length)`. Weight the contribution by remaining transmission. Stop when nearly opaque. Check total brightness as sample count changes. The [sky field](../../app/render/cloud_field.gdshaderinc#L1-L49) and [weather cards](../../app/render/weather/storm_bank.gdshader#L1-L36) suggest color and relief. Neither supplies the aircraft’s volume.

**E5.3 · Drive a single crest.** Start with an airborne climb above +3 m/s for at least 240 consecutive ticks and at least 3 m net gain. Use accepted world vertical velocity and height. Arm once. On descending through +0.25 m/s vertical velocity start a single event. Stagger three soft internal layers at ages 0, 12 and 24 ticks. Grow the crown over 36 ticks and fade everything by tick 144. Block retriggering while active. Measure a 1,440-tick cooldown from ignition. Only then may a new 240-tick climb begin. Disarm and retire the event on landing, reset, loss of evidence or impact. A nose-up glide with no gain cannot fire.

**E5.4 · Keep the illusion local.** Scale an original seeded fork mesh to the aircraft and one short, world-down rain veil to the belly. Cap both by visibility, height above terrain and the protected rotor envelope. Hide the veil near the ground, when inverted or without clearance data. The [field lightning controller](../../app/render/weather/lightning.gd#L1-L70) schedules real storm effects with sound and a scene light. Never activate it for paint. Honor the most restrictive applicable flash and motion preferences. No thunder, aircraft light bill, sky edits, weather RNG, precipitation, exposure change or actual wind. Reduced flashes retain dim fixed veins, with no flare or detached crown. Low keeps the two relief layers. Check 239/240/241 climb ticks, 1,439/1,440/1,441 cooldown ticks and a coincident field flash. Check in clear air, rain and a real electrical storm at noon and dusk, with global glow off.

## E6 Qualification and rollback

### E6.1 Keep every view readable

| View or event | Required policy |
| --- | --- |
| Ground pilot, orbit, chase, flyby, close-up | Select detail from actual projected size at the current internal resolution. Use separate enter and exit thresholds. Check input response and attitude recognition against Midnight. |
| Magnifier and reflections | [The magnifier](../../app/render/camera/magnifier.gd#L1-L18) draws an aircraft-only layer. Keep its static signature visible. Reserve a reviewed layer for the warp. Explicitly remove it from the [lake mirror’s copied mask](../../app/render/lake/lake_planar_reflection.gd#L89-L94). The magnifier tags the model subtree only. Include needed sibling shells or draw per-view opaque closures. Never leave an opening unfilled on FPV, fallback, teardown or parked views. No sampling from the main camera, no inherited world warp and no frame-wide material toggle between simultaneous cameras. |
| FPV, camera inside bounds or near clip | Suppress external distortion, detached flock, rain and flare. Keep clearance, framing and instruments unchanged. |
| Home and parked gallery | Thumbnails only while locked. Free rich resources after swaps. A preview demonstrates each cue without contributing a tick to Statistics. Scrub, cancel, relight, return from Workshop and close during cold compilation. |
| Wreck, broken rotor, reset or re-equip | Use a stable surface rendition before [wreck duplication](../../app/render/crash/wreck.gd#L215-L242) or explicitly remap copies before visibility. Preserve chip colors and scuffs. A replacement bay needs its own opaque wreck closure. No free-floating ring, fluid leak, bird or flash after release. |
| Shadows and RT | Explicitly exclude optical patches and transient flourishes from all caster registries. A [projected material check](../../app/render/projected_shadow.gd#L82-L121) alone cannot prove [whole-mesh RT eligibility](../../app/render/ray_tracing/engine_scene.gd#L70-L88). Use separate reviewed structure for cut skins. Use full casters until separately qualified. The [Midnight proxy](../../app/render/aircraft_shadow_proxy.gd#L18-L39) does not check the earned paint metadata. Compare actual live Compatibility flight as well as captures. |

Check [reduced motion and reduced flashes](../../app/app_root.gd#L2437-L2457) separately and together. With motion reduced, hold one deliberate pose and disable moving distortion, shake, one-shot animation and delayed playback. Keep ordinary perspective. With flashes reduced, cap glints and remove flashing events. If aircraft visual effects are off, keep the approved static paint with no effect controller, copy or extra draw. Support a simple still card for each effect even if all five fail on a device. Tell the pilot which rendition is active.

### E6.2 Measure the actual cost

Use the pinned [Godot build](../TOOLS.md#developer-setup) and [visual checks](../tools/graphics.md). Keep F7’s original base-paint budget intact. Extra draws here are separate experiments. Start with these **provisional total increments over stock Midnight** at 1920 × 1080. A slower device can select a verified simpler rendition. Prove the full effect close up and the automatically selected rendition at ordinary pilot distance.

| Effect | Close p95 GPU target | Flight p95 GPU target | Count separately |
| --- | ---: | ---: | --- |
| Sun Eater | 0.75 ms | 0.25 ms | Screen copy, depth resolve, filtering, patch and RT interaction |
| Reactor Green | 0.80 ms | 0.30 ms | Shell overdraw, cell caps, dynamic uploads and bubble count |
| The Last White Bird | 0.60 ms | 0.25 ms | Projected area, instance batches, culling and silhouettes |
| The Pilot Inside | 0.45 ms | 0.15 ms | Visible aperture pixels, depth layers and ring-buffer transfer |
| Private Thunderstorm | 0.75 ms | 0.25 ms | Density samples, overdraw, veil and crown |

1. Compare factory, static, lightweight and full modes on a Ryzen 5900X / RTX 3090, M1 Air and Intel integrated graphics. Cover Forward+, Mobile/Metal and Compatibility where supported. Repeat native Retina separately. Record output, drawable and internal dimensions and actual renderer. First fix scale and disable frame generation, then restore normal upscaling, dynamic resolution and optional RT for interactions.
2. Run five paired 30 s passes with identical recorded inputs, a cold first selection, 100 swaps and immediate quit after compile. Report paired CPU/GPU p50/p95/p99, worst first frame, peak RAM/VRAM, texture residency after teardown, draws and copied bytes. Track bisection, cap updates and GPU uploads separately. The [Corsair already skips flight shell batching](../../app/render/airplane.gd#L247-L254). On later aircraft measure lost [batching](../../app/render/aircraft_flight_shell.gd#L131-L145) when applying shaders. Charge the first full-screen copy even if a water scene can share one. Test a dry field with the lens stack disabled. Proposed extra CPU p95 ≤0.15 ms per frame including catch-up. No effect allocations, upload or screen copy when disabled. Recheck [A10](flight-statistics.md#11-measurable-acceptance-criteria) separately.
3. Extend `test_propeller_blur`, `test_birds`, `test_storm_events`, `test_shader_clock`, `test_visual_checkpoint`, `test_fpv_airplane_routes`, `test_rt_engine_scene`, `test_aircraft_shadow_proxy` and `test_quit_teardown`. Add isolated tests for signed lookup, chamber clipping, flock transitions, delayed poses and storm rearming. Check identical accepted flight bytes with every effect on/off. Verify event ages at 30/60/120 fps and around ticks 245759–245761, including an event that crosses the wrap.
4. Recheck the integrated branch against [main at 1a9c2ea3](https://github.com/bultodepapas/OpenRCsimulator/tree/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453), especially lighting proofs, RT caster color, late lamp handoff during capture and pipeline-cache shutdown. Retain per-shot view, aircraft pose, trigger state, renderer, branch, effective rendition, reason and paired images. Target-device evidence and pilot review are separate decisions.

### E6.3 Roll back one effect at a time

On cost or capability failure drop the expensive pass, then use the same earned ID’s validated lightweight or static rendition, then clean factory. If even a static choice is missing, preserve the requested preference and explain the fallback. On unavailable or revoked access, block every new earned presentation. Retire old previews and pending work. Never change physics, history or another finish during rollback.

## E7 Proposed achievement bindings

The **five designs** are official. The following is a balancing proposal for playtests. Only a verified saved lifetime view for `f4u-corsair-250` can earn them. The visual maneuvers demonstrate the effect after selection. They never grant it.

| Rule key | Proposed inclusive minimum | One below / exact |
| --- | --- | --- |
| `f4u.sun_eater.v1` | 50 successful landings, M5 | 49 / 50 |
| `f4u.white_bird.v1` | 25 confirmed touch-and-goes, M6 | 24 / 25 |
| `f4u.pilot_inside.v1` | 100 confirmed full stops | 99 / 100 |
| `f4u.reactor_green.v1` | 10 airborne hours, M1 at 240 Hz | 8,639,999 / 8,640,000 ticks |
| `f4u.thunderstorm.v1` | 25 confirmed full stops | 24 / 25 |

Use the [U3 contribution checks](flight-statistics-upgrade.md#u3-qualify-measurements-independently) to expose the already validated `full_stops` and `touch_and_go` parts of M5 as separate allowed rule metrics alongside `landings` and `airborne_ticks`. No additional saved counter. Exercise each threshold one below, exactly at and one above. Reject incomplete or unverified evidence for the affected metric. At 25 confirmed stops, 25 touch-and-goes and less than 10 airborne hours, expect exactly three of these five effects to unlock. They are Sun Eater, The Last White Bird and Private Thunderstorm. Replaying the same saved flight must add nothing. Verify a single grouped acknowledgment for simultaneous new grants, silent historical backfill, no cross-model credit, counter reset preserving access and aircraft history deletion removing it. With all nine finishes active, 13 delivered models give 22 gallery choices before custom entries. The proposed GLB limit is independent.
