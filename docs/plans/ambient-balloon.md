# A full-size ambient balloon for the Club field

**SC-BAL · Revision 6 · Proposal for an opt-in C++ prototype**
Owner [Scenery and field life](../SCENERY-PLAN.md) · [Track boundaries](../TRACKS.md) · [Priority and acceptance](../../ROADMAP.md) · [Independent review](../research/scenery-investigations/SC-BAL-00/REVIEW.md) · [Evidence and commands](../research/scenery-investigations/SC-BAL-00/README.md) · [Research sources](../research/scenery-investigations/SC-BAL-00/SOURCES.md) · [Distant airliner](ambient-airliner.md) · [Night lighting](ambient-night-lighting.md#n2--a-balloon-lit-from-the-inside)

**Player flight.** The installed solo balloon follows the Club wind corridor. Its current entry rules, supported weather and measured altitude trace are in the [flight path record](../research/scenery-implementation/SC-BAL-models/README.md#flight-path).

**Start here.** Follow the [shared host sequence](../SCENERY-PLAN.md#native-sky-passes) and [joint review](../research/scenery-investigations/SC-SKY-00/README.md). First demonstrate the 16∶9 steady flight with a single body and a verified solo departure. Keep the transfer shader, forecast search and automatic admission out of that build.

**First build.** A single **Boyacá** balloon drifts past the hills above the default runway. Its lower panels briefly light up. The basket keeps sinking for a moment before the first climb. A closer pass reveals a stitched rim, the coils of the burner, two secured cylinder covers and an empty wicker interior. At the flight line the player can still see which wing of the RC plane is low.

Work toward a continuous presence using successive wind-driven passes. Give one balloon a chance to return if the air actually changes direction. Accept a gap when a replacement would appear in open sky without a credible entrance. In calm weather the balloon slowly heats and cools in place. There is no invisible horizontal propulsion.

**Recommendation.** Start with a single pass behind a disabled-by-default switch. No automatic route, production native class, shipped mesh or measured frame budget comes with this proposal. The balloon has no collision, wake, scoring, targeting, damage or vehicle authority. Its invisible heat controller is a deliberate scenery convention.

| Finding verified against the reviewed build | Consequence |
| --- | --- |
| Live weather selection is refused during a flight. Restores pause without a step | Bind by accepted transition generation. Refresh once even when paused |
| The locked extension profile omits typed scene wrappers | Keep the C++ state and decision code in a RefCounted extension. Use a small scene adapter with cached references |
| The stock Gentle Practice seed gives only 29.20 s inside a proposed 32 s transfer zone | Reserve an exact start tick before attempting a transfer. A failed reservation leaves one normal departure |
| A 5 s polling delay changed route outcomes. Twelve apparently contained centers in the original 600 cases fail the physical envelope test | Test the actual decision cadence and swept shape. Leave layer returns experimental |
| A planning spike every five seconds can disappear from p99 frame statistics | Record per-event costs, deadlines, maximum frame time and the worst affected frames |

For a visual review, download [Balloon-Study.html](../../research/scenery/balloon/Balloon-Study.html) and open locally. Try **Basket** at dusk. In the last panel select **Six turns, different clocks**, then switch between 0.05 s and 5 s. The envelope changes from fitting the test box to crossing its boundary. The upper route animation is a geometry illustration. The bottom experiment uses recorded [C++](../../research/scenery/balloon/BalloonLab.cpp) outputs.

## 1. Native integration contract

### Keep the extension small

[OpenRC's toolchain lock](../../research/native-kernel/toolchain-lock.json) pins a 4.8 beta engine, extension API 4.7 and a narrow godot-cpp profile. Maintain the profile for this slice. Use the existing [RefCounted class registration](../../research/native-kernel/src/nk_kernel.cpp) pattern. A separate decision to add typed Node3D, ShaderMaterial or Camera3D calls would require regenerated bindings, a profile digest change, package rebuilds and new admission evidence.

| Proposed file or boundary | Responsibility |
| --- | --- |
| `research/native-kernel/src/nk_balloon.hpp` | Pure C++ doubles, validated air, thermal and slip integrator, burner and suspension. No rendering types or exceptions crossing the extension boundary |
| `research/native-kernel/src/nk_balloon_director.hpp` | Admitted corridors, generations, seed streams, one active slot and at most one successor. Deterministic work quotas and independent transfer deadlines |
| `research/native-kernel/src/nk_ambient_binding.cpp` | Register the [single host](../SCENERY-PLAN.md#native-boundary) once. Give the balloon a versioned subpacket, immutable weather, accepted-tick input, projection, LOD and fixed-capacity output. Verify its capability separately on each package |
| `app/scenery/balloon/` | Cache root, meshes and materials on the scene thread. Connect and disconnect signals, supply camera parameters and apply returned transforms, visibility and uniforms. No random choice, altitude control, pose integration, fade logic or per-frame tree lookup here |
| `tools/scenery/balloon/` and `app/data/scenery/balloon/` | Offline C++ geometry and atlas baker, original panel recipes, anchor tests, imported LODs, corridor and material metadata |
| `app/tests/test_native_balloon.gd` | Verify the actual loaded class and call counts, restore publication, on/off equality, scene disposal, masks and draw evidence |

Use a typed core. Map its output to a versioned fixed-width boundary. A packed signed integer array carries schema, generation, tick, active mask and both slots' IDs, skin, LOD and flags. A second integer header identifies the pose buffer. Its packed float64 payload carries world poses, suspension angles, glow and coverage for each slot. Keep integer identities out of floating-point storage. Specify field order and lengths in one shared contract test. Validate both packets against a common publication serial, expected generation, ranges and finiteness before touching either node. Reject partial results. Budget and measure any array copies, reference churn and signal marshalling. If packing allocates repeatedly, benchmark a preallocated double buffer before widening the binding profile. Both integer headers echo the entire request. The callback ticket is outside the buffers. A valid zero-coverage slot retains identity until retirement and costs zero draws.

```cpp
// Proposed internal API. All host inputs are detached read-only data.
struct Token { uint64_t session, transition, field, settings; };
struct Stamp { Token owner; uint64_t tick, view, serial, revision; };
struct SlotView { uint64_t pass_id; Pose pose; uint32_t skin, lod; };
struct Frame { Stamp stamp; SlotView slots[2]; uint8_t active; };
class Director {
public:
    Result bind(Token, uint64_t tick, const FieldSpec&, const WeatherSnapshot&, uint64_t seed);
    Result accept(Token, uint64_t tick, const CommittedWeatherView&);
    Result present(Stamp, double fraction, const Projection&, Frame&) const;
    void invalidate(Token);
};
```

Selection hysteresis belongs to a separate native presentation cache updated once per primary render frame. `present` reads its resolved selection. A render frame never mutates numerical motion, starts a passage, consumes a random draw or requests weather.

### Session boundaries and recovery

Use [FlightSession](../../app/sim/flight_session.gd) `resetting` and `last_transition()`, [Simulation](../../app/sim/simulation.gd) `stepped`, and the [main restore owner](../../app/main.gd). `resetting` is a notification during protected publication. Invalidate the old presentation token synchronously and defer configuration until the owner has finished. Do not call back into a reset, mutate the session or infer a new generation from a tick number.

Stage each detached window during the step and publish motion only after the owner accepts the interval. Test rejected resets, a stale auxiliary index and two resets at the same tick. Use the [shared history and presentation rules](../SCENERY-PLAN.md#time-and-history) for entry, capture, pause and restoration.

| Event | Required operation | Regression |
| --- | --- | --- |
| First attachment or `start` | Require committed field, session, native receipt and air binding. Seed previous and current from the same pose. Sample at the actual activation tick | Two starts at tick zero with a queued callback from the first. Only the second may publish |
| `weather_selection` or `shaft_selection` | Invalidate and hide. Wait for a committed start. A pending selection is insufficient | At tick zero change weather, pause before reset, then reset. Never draw against the old weather |
| Rejected weather edit or rejected restore | Preserve the active token, slot state and pending transfer | Call `setup_weather` after tick zero. Verify refusal and unchanged trajectory |
| `restore` accepted | Hide stale slots immediately. Wait until the complete visual commit including lighting and water succeeds. Rebuild locally and publish **once while paused**, without advancing time | Restore the same tick and a different tick. Reject stale callbacks. On partial visual failure keep balloons hidden |
| Ordinary step | Accept each next tick exactly once. Ignore duplicates of the same generation. On a missing interval fail closed and re-anchor from a fresh valid endpoint, recording the discontinuity | Bursty render frames, skipped ticks, an interrupted build and a pause in transfer |
| Disable or exit | Invalidate before releasing handles, disconnect, clear pending work and hide even on pause. Old results lose the generation race | 100 toggles, 20 field changes and zero surviving observers |

No live weather replacement is part of this integration. Within a flight, ordinary gusts, turbulence, altitude gradients and thermals continue normally. Keep discontinuous weather swaps in detached experiments. Replayed starts with the same inputs and build must match. A restore starts a new visual epoch. The existing [paired checkpoint schema](../../app/app_state/visual_checkpoint.gd) has no balloon state. Exact visual seeking would need a separately versioned ancillary snapshot. Leave the aircraft checkpoint and recording formats unchanged.

### Clock and weather

Use the accepted 240 Hz clock. Each new slot has its own origin tick. Evaluate burner demand at relative ticks 0, 24, 48 and so on. Integrate the 20 Hz state at 12, 24, 36 and so on using the previous endpoint's sample. At coincident boundaries finish the prior interval before commanding the next. A slot born at tick 17 first integrates at 29 and 41. A scheduled handoff can start between motion updates. Define the balloon presentation cursor as `n + f − 12` host ticks for accepted tick `n` and host fraction `f` in [0,1]. Subtract local integer origins before converting to doubles. Hold the initial pose until a bracket exists. Before birth the incoming slot has zero coverage. Interpolate the last two complete motion poses on each slot's own phase. Evaluate pulse edges and coverage at that same cursor, without adding a second interpolation delay. Freeze the last cursor on pause, including the exact endpoint. If a restore has no previous pose, seed both poses from the new epoch. Never blend across slot IDs.

Prepare a read-only [native snapshot](../../app/sim/native/weather_adapter.gd) and [WeatherBinding](../../research/native-kernel/src/nk_weather_binding.hpp) at a successful start. Sample `wind(position_ned, time, aux, turbulence_index, dt)` and `air(down_m)` at the balloon, using the provider's absolute time. Check against [Environment](../../app/sim/environment.gd) `wind_world` and `air_world` at that point and instant. Never substitute the aircraft's wind or a windsock reading.

- [Uniform wind](../../research/native-kernel/src/nk_weather.hpp) with turbulence needs the original 1/240 s window. At each due endpoint consume the synchronous committed sample with its source generation and tick. Match the bound auxiliary index, exactly seven trailing values and finite entries. Require `aux[index+6] == max(0,n−1) * dt`, using the owner's multiplication order. Tick zero has equal endpoint triples. Ticks zero and one share timestamp zero, so never relabel an old window with the requested tick. Do this before comparing to the reference. Both samplers clamp out-of-range times. A stale window can pass parity.
- At bind time allocate scratch for the actual auxiliary layout. Use typed `wind` and `air`, avoiding `weather_component` in the hot loop. The latter copies a vector and returns a packed array. Save the detached wind triple and air scalars for the next interval. At each motion boundary advance with the saved sample, then sample the resulting endpoint before setting the next command. Never retain mutable auxiliary storage. No replay of the lab's private noise generator in the observer.
- [Weather v5](../../app/physics/wind_config.gd) is the outer format for [spatial wind](../../app/physics/wind_spatial_config.gd). Spatial wind v1 and thermal v2 use native snapshot v1. The new traveling spatial v3 band requires `openrc-nk3-weather-snapshot-v2` with six validated coefficients and no thermal cells. Reject older decoders, a lost band, a band plus thermal field or an identity mismatch. [Adapter](../../app/sim/native/weather_adapter.gd) validation and provider reconstruction belong at owner boundaries. Use [native spatial queries](../../research/native-kernel/src/nk_spatial_weather.hpp) with absolute simulation time. They add the epoch offset once. Check domain, altitude and remaining horizon. No extra turbulence, vehicle evaluator or RNG advances.
- Use the [traveling final](../../app/data/scenarios/traveling_crosswind_final_v1.json) as a held-point regression. At t = 245 s and h = 105 m, north wind at E 245 m is −4.1 m/s while at E 0 it is −2.1 m/s. The aircraft's wind would be a poor proxy. Confirm the actual loaded binding and committed reference on every supported package.

## 2. Route policy and deadlines

Admit the bundled `club_field`, `default` field, normal fixed-wing flight, standard layout and matching geometry first. Check [layout eligibility](../../app/scenery/scenery.gd) beyond the field name, including overrides. Attach `AmbientSky/Balloons` under a sibling of the field only after a successful staged build. Keep it outside the recursive lake layer setup. Keep it separate from the [windsock list](../../app/render/field.gd), [birds](../../app/scenery/birds.gd), parked fleet and drivable airship. Hold Home, Workshop, replay captures, imported landscapes and novel vehicle hosts off until they have matching contracts.

### The reference pass

Use the [field data](../../app/data/fields/default.json) and [pilot_north](../../app/scenery/postcards.gd). Start the centroid at N 520 m, E +245 m and h 105 m. At 1920 × 1080 with vertical FOV 50°, expect center (1503, 335) within 3 px and diameter 39.9 px within 2 px. At E 0 expect 36.0 px. Use an isolated segmentation mask and normal lighting. Check aircraft readability in the real tracking camera too.

In **uniform** 1.5 m/s wind from 090°, with no gusts or turbulence, the full pass spans E +495 to −495 m. These are centroid markers for a timing experiment. The authored corridor must extend beyond them by the swept hull and all margins. The first slot starts partway through that pass. Its E coordinate is `245 − 1.5t`. At E −447 a successor starts at +495. The exact first start is host tick 110,720 relative to activation. Duration is 7,680 ticks. Repeat every 150,720 ticks (628 s). The center falls outside the fixed 16∶9 view for about 51 s each cycle. The wider 21∶9 and 32∶9 fixtures can see both centers throughout all 32 s. A hidden transfer in one camera cannot qualify a different view.

**Two different proofs.** The 1.5 m/s fixture is a mathematical baseline. The [Mac native domain](../../app/sim/native_macos_domain.gd) screens exact presets. [Gentle Practice](../../app/physics/wind_config.gd) includes gusts and turbulence. Replacing it with uniform air invalidates a native comparison. The stock world was renewed again with the Club hedge. Record the active fingerprint, proxy count, actual first tick, calls and receipts in both arms. Keep scenery enabled. A disabled backend or different collision world invalidates the pair.

For a separate M1 candidate try the untouched `steady` preset from 270°. Survey the opposite departure first. At N 520 m, E −245 m, h 105 m, **if** the sampled east velocity stays at +3 m/s with matching initial slip, E +495 is 740 m away, or 59,200 accepted ticks after activation. Allow the 12-tick presentation drain through tick 59,212 and another 0.15 m of drift plus hull, uncertainty and safety margin. Use relative ticks. Compare measured point wind and displacement to this ideal. Reject or recompute on mismatch. The original 443.61 m side-clearance estimate would leave only about 17.13 s to the marker at this speed. Never reuse the original 32 s handoff. Neither the corridor nor a successor is approved by this calculation. Vary zoom, tracking and ultrawide aspect during exit. A visible pop disqualifies that camera.

**Do not retire at the distance marker.** In the original 1.5 m/s westward fixture the outgoing slot reaches −495 m at tick 118,400. Its motion phase needs poses at 118,392 and 118,404. Retain the old ID through tick 118,411 and release on accepted tick 118,412. At 118,411 with `f=1` its weight is already zero. Use the integer clock to retire. Other phases may need a sample as late as 118,411. Survey through at least −495.075 m for the delay alone in this steady case, plus hull and uncertainty. A hard deadline of 118,400 instead forces a start by 110,708 with zero other uncertainty. If the available concealment fails, cancel the transfer. Do not silently change the tested 628 s route.

**First solo exit.** For the westward pass and fixed reference camera the cylinder clears the side at about 443.61 m in absolute east coordinates. Start the terminal visibility ramp only after a conservative swept check clears that edge, finish it before the validated deadline and drain the delayed poses. For a wider or moving view require a separately surveyed longer corridor or a demonstrated natural occluder. A camera change can suppress an unqualified presentation. It cannot redirect the balloon or extend a survey. A visible abrupt loss blocks admission for that view.

### How to run a pass

1. **Admit the volume.** Score both sides of the field. For normalized flow `u` and perpendicular `q`, start from candidates `pilot + b q + s u`, using `b` near ±520 m. Try 85, 105 and 130 m if reachable. Vary the offset within ±35 m only after rechecking visibility and clearance. A north–south wind may support an east or west side pass. Never force the original track through it.
2. **Vary the appearance.** Key a versioned hash by saved scenery seed, field and layout identity, pass index and purpose. Use separate keys for skin, height and lane. Shuffle the six skins without adjacent repeats. Transient resource generations reject stale results and must never perturb the seed. Keep the skin fixed for the life of a slot.
3. **Integrate.** Match the first sampled horizontal wind when spawning aloft. Apply only air-relative forces afterward. On a calm start use a surveyed stationary position. Enter calm handling below 0.25 m/s for 15 s and leave above 0.45 m/s for 10 s. Skip normalizing a tiny vector. Keep inertia, heat and clearance checks active. A thermal acts once through relative drag.
4. **Reserve the exit early.** Before spawning either slot require a conservative certificate covering at least 90 s of viable flight plus the 12-tick drain and uncertainty, and a valid solo departure through its own deadline. The longer requirement wins. Subtract any epoch offset from the provider time remaining. A clear first minute with only 80 s left fails admission. For the first build use an authored steady corridor with analytic bounds. For later dynamic admission, recheck at most 5 s apart. A rolling lookahead of `max(60 s, transfer duration + 5 s + uncertainty + presentation delay)` can maintain an already proven exit. It cannot establish the original admission or replace the exit certificate. Cache an exit with a tick deadline independent of the next forecast. Check it against every motion step and evaluate due events on host ticks. A slow planning poll must never be the trigger. Unknown future OU samples require an error envelope. A statistical estimate cannot certify clearance.
5. **Depart or transfer.** Keep the ordinary departure feasible even if the successor fails. If both swept tracks fit, choose an interval inside their validated overlap. For an exit deadline `D`, a transfer of `L` ticks, error allowance `B` and presentation delay `P`, the latest start is `D − L − B − P`. Reserve no later than one recheck interval before that. Require a nonempty intersection with the concealment window. At the scheduled tick recheck identities, clearance and eligibility. Start once, never reset the clock mid-transfer. Set incoming coverage to `p²(3−2p)` for clamped accepted-time fraction `p` and outgoing coverage to its complement. Recycle only after the delayed picture reaches zero. The normal two-slot limit includes retiring slots.
6. **Degrade predictably.** A missing reservation means no forced replacement. Use a verified solo departure. Allow an interval with no balloon. If the current path itself loses clearance, immediately remove invalid visuals, record the first failed constraint and inhibit admission until a fresh eligible opportunity. Log camera-visible transfers for review. The live camera must never steer the trajectory or change the pass sequence.

**Experimental timing choice.** A 32 s transfer remains the ideal regression case. A 24 s replacement fits the stock seed in the lab but fails other seeds. Test a 16 s candidate when the departing hull clears the fixed side plane by at least 3 m in east coordinates, with an additional five seconds of endpoint margin. In a matched 64-seed comparison it passed 52 cases versus 37 for 24 s. The trigger and duration changed together. Twelve failures remain. This is a candidate for the reservation logic, never an unconditional fallback. The paired experiment evaluates the successor during the blend only. It proves neither 90 s of viability nor a solo departure. Measure other views, FOVs, physical obstacles, changing winds and repeated passes before enabling automatic admission.

### Clearance and optional layer returns

Use an upright cylinder with radius 8.15 m, top 7.645 m and bottom 13.696 m about the centroid as the minimum proxy. Expand it by the rig's rotated extremities, motion uncertainty, sampling error and curved-path deviation. Sweep continuous segments against the site volume. Subdivide ambiguous segments or reject. Include the presentation interval in the last valid time. The lab's sampled cylinder comparison against a rectangular box is only an initial filter.

Use a 300 m horizontal exclusion around the pilot and a separately supplied expanded approach corridor. Start with 40 m underneath the lowest part and a 20 m margin above the crown below the weather ceiling. Test terrain, water, trees, structures, wires and ridgelines. Use a conservative authored height envelope in the distance. Unknown terrain blocks the route. These are proposed game-design values. A player approaching the basket sees a non-solid object. Test a near-camera suppression policy separately.

**A return is optional.** In the separate synthetic box N 400–640, E ±420 and h 70–165 m, the lab requests 140 m on the west side and 105 m on the east. A true return requires available wind at those heights. The [stock shear preset](../../app/physics/wind_spatial_presets.gd) at 34–50 m cannot drive this maneuver.

- Compare along-track drift and lateral drift independently. For steady horizontally uniform winds `u0,u1`, let `d = u1−u0`. The ideal minimum residual is `u0 + clamp(−dot(u0,d)/dot(d,d),0,1)d`. Use `u0` for a negligible denominator. Even exactly opposite vectors offer no lateral restoring authority. Three noncollinear vectors surrounding zero may provide some. This is a cheap feasibility check only.
- A 35 m setpoint change at 0.20 m/s needs 175 s before allowing for thermal response and braking. Compare hold, climb and descend through the first genuine reversal and a reserved exit. Simulate the same discrete controller, phase, state, sampling and deadlines as playback. Use a minimum 90 s between altitude decisions except when abandoning a route. The published threshold sweep does not enforce this hold and cannot validate the planner.
- Accept a change only when it preserves the entire swept volume, increases useful time over the field and retains the previous departure option. Use stable candidate IDs for ties. Log `NO_REVERSE_FLOW`, `LATERAL_DRIFT`, `TOO_LATE`, `CLEARANCE`, `FORECAST_EXPIRED` or `TRANSFER_RESERVED`. Reject on work exhaustion. Never score a candidate by number of turns.
- At a common 0.10 m/s southward drift, the hull reaches the south wall after 1,118.5 s. With 32 s of coverage the unbuffered deadline is 1,086.5 s before any extra allowances. The center exits only at 1,200.05 s. In the new [gusty final scenario](../../app/data/scenarios/gusty_crosswind_final_v1.json), a signed wind bound gives at most 44.28 s to hull contact from N 520 for an initially wind-matched balloon remaining in the band. Reject this box under that scenario. Require at least 90 s of viable flight before launching a new pass.

## 3. A small native model with a visible thermal delay

**Inputs.** Use double precision, SI units and the accepted session clock. At the native boundary, position and wind are North, East, Down (NED). The fixture uses positive-up height `h = −D` and velocity `w = −v_D`. Convert once. In the renderer use the project's [Frames convention](../../app/render/frames.gd), `XYZ = (E, −D, −N)`. Sample the centroid. A later three-height sample is justified only if paired tests reveal excessive response to thin shear layers.

**Model.** For an inflated, nearly ambient-pressure envelope, let `V` denote volume, `m` the non-air mass, `Ta` and `T` absolute temperatures, `ρ` external density, and `b` the binary burner command. The toy model uses the same gas properties inside and out. The following update keeps the hot air in the inertia term and counts its weight once.

```text
T_eq    = Ta / (1 − m/(ρV))
m_hot   = ρV Ta/T
F_up    = g (ρV − m_hot − m)
M       = m + m_hot + C_added ρV
C(T)    = cp m_hot
C(T) dT/dt = b P_eff − H (T − Ta)

For constant air and burner over dt
T_lim   = Ta + b P_eff/H
λ       = H T_lim/(cp ρV Ta)
T_next  = T_lim / [1 + (T_lim/T − 1) exp(−λ dt)]

At the midpoint temperature
k       = ρ Cd A/(2M)
v_NE'   = U_NE + (v_NE − U_NE)/(1 + k |v_NE − U_NE| dt)
q       = w + F_up dt/(2M) − U_up
w'      = U_up + q/(1 + k |q| dt) + F_up dt/(2M)
position' = position + (velocity + velocity') dt/2
```

The horizontal law solves quadratic slip drag exactly for fixed air and inertia over one step. It stays finite at zero slip. The vertical half-kicks split buoyancy around drag. This is an approximation with separate horizontal and vertical drag, a well-mixed interior, fixed nominal fuel, no venting or envelope deformation, and no claim of measured coefficients. For moving atmospheric columns freeze the sampled air over one step and update equilibrium on the next. Reject impossible equilibrium, nonfinite air, invalid density, insufficient burner authority or invalid predicted state before publication.

**Starting calibration.** `m = 300 kg` for structure, equipment, fuel and equivalent ballast, zero people. `A = π D²/4`, `Cd = 0.50`, `C_added = 0.50`, `cp = 1,005 J/(kg·K)`, `P_eff = 2 MW`, `H = 7,000 W/K`. The 300 kg is an effective mass assumption pending real weighing. In standard fixture air the starting equilibrium is 324.24 K. Do not initialize a cold balloon in the sky.

**Controller.** Advance motion at 20 Hz and make burner decisions at 10 Hz. Rate-limit the setpoint to 0.20 m/s. Use `T_goal = T_eq + clamp(0.10(h_goal−h) − 3w, −3, 3)` K, with gains in K/m and K·s/m. Start a four-second pulse when `T ≤ T_goal − 0.5 × 4s × P_eff/C(T)` and the four-second rest has elapsed. The [FAA handbook](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/Balloon_Flying_Handbook_FAA-H-8083-11B/bfh_chapter_7.pdf)'s four-second training burn, typical 25–40 s spacing and 6–15 s response are plausibility references. Use the physical state to select firing times. Check altitude overshoot across density, ambient temperature and abrupt wind variations before widening the operating envelope.

### Model sensitivity

**Let the wind do the braking.** For constant `k` and wind, speed error decays as `s(t) = s0/(1 + k s0 t)`. Its half-time is `1/(k s0)` for nonzero slip. After ten such intervals 9.09% of the initial error remains. The standard lab values give 15.81 s to halve a 4 m/s slip and 284.66 s to remove 90% of a 2 m/s slip. That second number is a convergence time. A velocity reversal can happen sooner. Avoid a global easing constant or a snap to wind on a weather edit.

**Use external work to challenge the heat model.** A published simulation of another balloon reports roughly −0.256 K/s with the burner off and +1 K/s during heating [R01](../research/scenery-investigations/SC-BAL-00/SOURCES.md). In standard air, the lab evaluates cooling over 42.5 s from 373.1 K and heating over 3 s from 370 K. These are diagnostic windows. They do not represent the full duty cycle of the proposed Club flight.

| Thermal case | Effective heat loss | Effective power | Mean cooling | Mean heating |
| --- | --- | --- | --- | --- |
| Original | 7,000 W/K | 2.000 MW | −0.26121 K/s | +0.67502 K/s |
| Alternative fit | 6,862 W/K | 2.673 MW | −0.25648 K/s | +1.00011 K/s |

Keep the original as the reference until comparable logged data can settle the choice. The second pair deliberately fits two slopes. It cannot independently validate the physics. Compare predicted peak height, time to first climb and duty cycle on a separate trace with known mass, air, burner events and altitude. Keep mean gas temperature, fabric temperature and displayed brightness separate.

**Test the gradient before paying for extra weather samples.** Where a layer crosses the hull, a point estimate may be misleading. In the lab, compare the center sample to the mean of winds at `h−5, h, h+5` m with weights 1, 2, 1 divided by four. A weighted mean followed by nonlinear drag differs from integrating drag over a body. Treat the spread as a warning. In production start with a center sample plus a forecast margin. If borderline cases justify the cost, evaluate section forces with area weights derived from the actual rings, and test convergence against a denser reference. Do not query invalid heights or multiply the shared turbulence update.

**Let the direction of slip select the test coefficient.** The higher sink-drag variant changes only vertical drag for downward velocity relative to the air. It can activate while the balloon climbs more slowly than an updraft. Look for changes in timing and peak height even when the pass count stays the same.

## 4. Original 3D design and skins

The [Kubíček BB22Z](https://kubicekballoons.com/en/leisure-balloon-envelope-bb22z/) and its recommended [K13 basket](https://kubicekballoons.com/en/leisure-basket-k13/) provide compatible dimensions. Use the manufacturer for proportions and construction references. Author original geometry, panel art and materials.

| Feature | Dimension or count | Basis |
| --- | ---: | --- |
| Air volume | 2,200 m³ | Manufacturer. Fixed for every render detail level |
| Envelope | 16.30 m maximum diameter × 16.40 m mouth to crown | Manufacturer. The suspension and basket add height |
| Fabric | 24 gores, 15 numbered rows | [Manufacturer's flat design sheet](https://kubicekballoons.com/runtime/cache/files/original/g/gds-bb22z-20240422200420.pdf). Treat the crown and heat-resistant base separately |
| Basket | 1.25 × 1.16 m, 1.12 m inside height | Manufacturer. Four uprights, handle 1.88 m above floor |
| Suspension | Mouth 4.80 m above floor, runner bottom 0.14 m below floor | Proposed proportions. Check against side photographs before final art |
| Overall | 21.34 m runner to crown | Derived from those assumptions. The livery never changes the bounds |
| Origin | Volume centroid 8.756 m above mouth | Computed from the detailed mesh. Lowest runner 13.696 m below origin, crown 7.644 m above it |

All coordinates use metres. Store the volume centroid for weather sampling independently of the visual pivot and the center of mass. At a 105 m centroid over a flat field, the runners sit about 91.3 m high. A reserve measured from the center alone would overstate clearance.

### A tested envelope recipe

Revolve two cubic Bézier spans around the vertical axis. Pairs are **(height above mouth, radius)** in metres. These control points are original design choices.

```text
Lower   (0, 2)       (2.5, 4.5)    (4.5, 8.15)    (8.8, 8.15)
Upper   (8.8, 8.15)  (13.5, 8.15)  (16.4, 5)      (16.4, 0)
```

Sample each span uniformly in its own parameter. On Close and Mid set `r_actual = r × [1 − 0.003 × (1 + cos(24θ))]`. Seams recede slightly and the widest lobe reaches the measured diameter. Use a single apex fan, seam-split UVs, smooth normals along the joins and an actual open throat. At 24 segments, turn the modulation off to avoid sampling every lobe at the same phase. Carry the seams in the texture. Use a temporary cap for volume tests only.

| Render level | Segments around × lower + upper intervals | Body triangles | Capped volume computed in C++ | Proposed assembled cap |
| --- | --- | ---: | ---: | ---: |
| Close | 96 × (16 + 14) | 5,664 | 2,200.75 m³ | 14,000 triangles, 4 color draws |
| Mid | 48 × (8 + 7) | 1,392 | 2,180.95 m³ | 2,400 triangles, 2 draws |
| Far | 24 × (5 + 5) | 456 | 2,152.51 m³ | 600 triangles, 1 draw |

The detailed estimate differs from nominal volume by 0.034%. The lab integrates similar polygon frusta. The shipped mesh checker must independently measure signed triangle volume, winding, degenerate faces, open edge loops, symmetry, radius, seam continuity and all anchor offsets. Require detailed volume error under 0.5% and radius error under 2 cm. Use the original 2,200 m³ for dynamics even when the whole mesh is culled.

### Put detail where it reads

1. **Silhouette.** Keep a round shoulder, tapered lower panels, dark skirt, open lip, a recessed crown disk with radial tapes, and clear sky between the lip and basket. Fabric is matte with restrained transmitted sunlight on backlit seams. The body writes opaque depth. Use a two-sided interior only where a low pass exposes it.
2. **Empty basket.** Model wall thickness, rounded corners, two actual foot openings, bound wicker courses, stitched rim, plywood floor, runners, corner protectors, four padded poles, a tubular frame, twin coiled burner heads, valves, hoses, two strapped cylinder covers, and small instrument fittings. Leave the center floor visible. Check inside from above and underneath in motion. Fade the repeating weave through mipmaps. Keep the strands in a normal map except for close silhouette edges.
3. **Rigging.** Map the 24 load tapes to grouped frame anchors. Give the basket a damped two-axis suspension. A small-angle starting model is `θ″ + 2ζωθ′ + ω²θ = −a_horizontal/L`, with `ω = sqrt(g/L)`, `L = 3.5 m`, `ζ = 0.55` and a soft 3° limit. Drive it with the filtered acceleration of the envelope, never a looping sine in constant wind. Derive the moving cable ends from the same pose. Verify no detached cables or clipping at either limit. These are visual tuning values.
4. **Burner.** The start of a pulse opens a short blue core and amber flame above the coils. A prepainted interior mask warms the throat and lower fabric, stronger at dusk. Use the same delayed cursor for ignition and a 960-tick burn. Turn the flame off at cutoff and fade the cloth over 72 ticks. Keep the broad emission mask in every visible LOD. See the [paired evening and night photographs](../research/scenery-investigations/SC-SKY-NIGHT/README.md). The climb follows heat and inertia. Avoid a flashing sphere, permanent flame, smoke trail, world light or required bloom. In a later audio pass, reuse this exact event for a quiet, distance-attenuated whoosh, with no extra sound timer.
5. **Atmosphere.** Use the existing sun, fog, exposure and weather appearance. Validate depth against trees, ridges, water and the aircraft. Test sunset and a backlit envelope without auto-exposure hiding the RC model. Weather appearance may suppress a pass in severe conditions. It cannot supply a second wind vector.

### Six skins on one model

| Skin | Read from the flight line | Main sRGB swatches |
| --- | --- | --- |
| **Boyacá** · first choice | Dark emerald gores, gold and ivory mountain steps | `#0A4142` `#078066` `#F2BE4E` `#FBEFD1` |
| Sol | Crimson through orange to yellow vertical lobes | `#892133` `#D33B23` `#F57926` `#FFC334` |
| Lago | Lake blues, broken white reflection, orange trim | `#142D54` `#266C99` `#42B9C6` `#F3EEDC` |
| Café | Cream diamonds, umber base, narrow red stripe | `#41202A` `#843D2A` `#CC7742` `#F8E9C5` |
| Páramo | Layered blue-grey ridges with an amber crown | `#293B52` `#526C83` `#AFC3C9` `#ED9137` |
| Fiesta | Broad blocks of coral, saffron and turquoise | `#263451` `#ED5842` `#FAC33A` `#0CA19B` |

The HTML study’s `skins` array specifies each panel function, including accent colors. Freeze its output as 24 × 15 unsigned bytes per skin, with column 0 at the reference load tape and row 0 nearest the throat. Six maps total 2,160 bytes before palettes and metadata. Resolve IDs to colors before filtering. Bake padded, seam-wrapped color tiles with linear-light mips, plus shared stitching, roughness and glow masks. One material selects a tile per instance. Change skins on entry only. A seeded shuffle bag prevents immediate repeats and a fixed override supports art review.

### Art review

**Make the wind visible.** At first light, frame the windsock near the runway and the distant balloon in a single locked shot. Run the same shot twice. With uniform wind, the direction of drift agrees with the air at the sock once inertia settles. With genuine directional shear, the two can disagree. Keep the burner dark until the controller calls for heat. This makes the balloon a clue about the air above the field without adding another HUD element. The balloon's travel includes inertia, so it cannot serve as a calibrated wind gauge.

**Make the basket reward a close flyby.** In the close mesh the leather edge rolls over the wall. Two short hose arcs disappear into rear padded uprights. Show zipper seams and short connections at the upper frame. Underneath, carry the suspension lines past scuffed rawhide and under the floor alongside the runners. Offset each strap around a cylinder rather than sinking through it. Keep a patch of worn floor visible between the covers. Review top, side, underside and a banking FPV approach at both suspension limits. In the diagram the new hose arcs and underfloor lines are illustrative. In the model, cut the steps through the wall and test the interior with back-face culling.

**Keep the fabric inflated.** Seat the crown disk against the top panel. Leave only the mouth open in normal flight. Make the dark heat skirt part of the base. An optional scoop can move a few centimeters in response to local air relative to the balloon. In matched flow it settles. Do not drive a continuous flutter from groundspeed. Make the flame stay inside the throat at maximum swing.

**Separate light and lift.** Bake a smooth interior illumination mask in envelope coordinates. Anchor it to the mouth, taper its energy up the lower gores and respect the load tapes. Compare the standard cloth material against one low-cost backlight term `max(0, dot(-N,L)+w)/(1+w)²` on the unlit side, where `L` points to the sun. Keep its strength low, limit it to thin fabric, and check energy against a white reference under locked exposure. This is an art approximation. A dark blue panel and a cream panel can transmit different colors while producing identical trajectory data. The optional lighting term must earn its cost in a moving comparison.

**One quiet sound, if the player can hear it.** Keep the first release silent. For a later experiment, attach a single event ID to each burner pulse, attenuate it through the existing spatial path and check for prior propagation delay. At 530 m and an assumed 343 m/s, the expected delay in still air is about 1.55 s. Use one source of delay. See R30 for the current audio path. Discard events beyond audibility, clear queued sounds on generation change, and ensure an inaudible burner never displaces the engine voice. Cancel this experiment if it masks throttle cues.

## 5. Rendering and cost

Select by projected diameter in internal render pixels, using actual camera projection and depth. For a centered perspective view, `d_px ≈ H_px D/(2 z tan(FOV_y/2))`. Both the 36 px centered and 40 px off-axis Club views land in Far. At the same centered range a 20.7° vertical lens gives about 91 px and a 9° lens about 211 px. This is why distance alone selects the wrong detail during zoom.

| Initial threshold | Representation | What survives |
| --- | --- | --- |
| Below 5 px | Suppress subpixel clutter in haze | Continue state while admitted |
| 5–63 px | Far | One opaque batch, broad panel colors, filtered throat glow, dark basket and skirt. Remove shimmering cables |
| 64–191 px | Mid | Coarse rig, four poles, two burner masses, reduced basket, emission mask |
| 192 px or more | Close | Woven surface, real openings, detailed burner, rigging and interior |

Use ±15% hysteresis, a single primary-camera decision for the frame and a conservative moving AABB including burner and suspended basket. No geometry crossfade during a transfer. Allocate the one detailed slot by projected size with hysteresis, regardless of age. Cap the smaller balloon at Far. A chase camera may approach the incoming basket first. Low defaults to disabled until measured, with manual Far available. Medium caps at Mid, High and Extreme allow Close. Preserve manual preferences. In close inspection a low tier still has a three-dimensional empty basket.

- **Shadow and reflection work.** Disable shadow casting and GI. Keep the sibling outside the [static RT walk](../../app/render/ray_tracing/static_casters.gd). Shadow-off meshes can still enter the engine scene. Prove exclusion for both owners using [N5](ambient-night-lighting.md#n5--prove-isolation-in-raster-and-ray-tracing). The [planar lake camera](../../app/render/lake/lake_planar_reflection.gd) may otherwise render it again. Exclude it on every tier initially. Measure a Far-only reflection before enabling it on High. A later soft projected shadow must follow sun direction, fade at grazing sun and never darken the flight line enough to hide the RC plane.
- **Source accounting.** Unknown children share the [8,000-triangle other allowance](../../app/tests/scene_source_budget.gd). Extend the field census to the sibling, add an explicit balloon bucket and count the actual subtree, including both slots and resident LODs. Check any native draw path with separate submission counters. Retain all existing allowances. Budget against the whole scene.
- **Proposed targets, pending measurement.** Steady Far ≤1 main-view draw, transition ≤2 Far draws, Close plus a Far successor ≤5. Aim for ≤4 MiB extra resident render resources, ≤0.05 ms added CPU p95 and ≤0.10 ms GPU p95 in the ordinary pilot view, with no recurring heap allocation. Measure first-use shader and resource stalls separately. These are working targets. Tighten or revise them using measured variance and owner review.

### Make the same scene work on each renderer

1. **Own the thresholds.** Initialize from the table, then keep the current LOD between the low and high thresholds. At the 64 px boundary, promote at 73.6 px and demote at 54.4 px. At 192 px, use 220.8 and 163.2 px. Apply the same policy at 5 px. Allow immediate reclassification across multiple bands after a camera cut. For off-axis or near-plane cases use a conservative clipped bound of the hull and a separate swept bound for the basket. If the eye is inside the volume, do not divide by a small depth. Apply the camera penetration policy. Godot 4.8 documents a fallback without fade or hysteresis for the requested fade modes on Mobile and Compatibility [R25](../research/scenery-investigations/SC-BAL-00/SOURCES.md).
2. **Keep the shared material simple.** Where supported, use one fixed per-instance vector such as `instance uniform vec4 balloon_fx : instance_index(0);` after reserving a free slot across every surface. Pack tile index, coverage, glow and a spare. Prebind the atlas as a shared texture. Verify both balloons can show different colors and burner states in one frame. On an unsupported binding, preallocate one material per visible slot sharing the textures. Never clone materials per frame.
3. **Test the transfer as its own render path.** Use an opaque steady state. For partial coverage test a deterministic object-anchored cutout with a bounded hash footprint. At zero, skip the draw. At full coverage, use the normal opaque path. Avoid screen or depth reads and continuous alpha blending. Inspect the draw lists and depth buffer in every backend. Distinct world positions do not share pixels, so complementary scalar weights cannot guarantee constant picture brightness. If cutouts sparkle during zoom or look poor without temporal AA, move handoffs into verified occlusion or haze, or disable that route. Keep the flight clock unchanged.
4. **Exclude secondary work explicitly.** Audit the scene's layer assignments. Reserve a single public bit, remove the default bit from every balloon mesh and enable the new bit only for valid primary views. Compose the lake mask after the lake camera copies the main mask on each refresh. Disable GI participation and shadow casting separately. Assert zero balloon submissions to the lake with reflection support off. If a high-tier experiment warrants it, use one Far proxy sharing the primary pose and a mutually exclusive reflection bit. Never simulate twice.
5. **Prepare only what the tier can display.** Warm the actual mesh, material and transfer variants during loading. Follow [graphics policy](../decisions/graphics-policy.md). Keep Compatibility disabled for initial qualification. If a reduced fallback is later approved, verify a genuine draw in a loading view. On rendering-device backends record pipeline counters before and after first entry, first transfer, camera zoom, graphics changes and return to the field. Record each viewport independently. Viewport frame timings use ms. Device capture times use µs on CPU and ns on GPU. Pair delayed results to the frame that issued them. Unavailable or unsupported timing is unknown. Require an independent capture when counters are missing.

A concrete first benchmark uses a fixed approach through 48, 60, 68, 76, 60 and 52 px. The expected sequence starting in Far is Far, Far, Far, Mid, Mid, Far. Repeat with two active slots, a changing internal resolution and a reflected camera. Only the primary size should drive the decision. Save the color and depth frames around a transition.

### Measure the cost of rare work

At 60 fps a decision every five seconds affects one frame in 300. Even p99 can miss every such event. The [kernel step counter](../../app/sim/simulation.gd) is updated before the stepped signal. Instrument the balloon observer, binding and presentation separately. A 180 s rollout at 20 Hz costs 3,600 motion calls per candidate. Do not perform that work as one synchronous callback.

- For the one-pass prototype, omit all return searches. For experimental returns start with at most three candidates and a quota of 32 simulated substeps per accepted motion step **across** candidates. Charge weather samples separately. At that quota five seconds provides 3,200 substeps, less than one 180 s rollout. Reuse a verified prefix or schedule earlier. Do not enable the planner until its worst case fits. If deadlines expire or inputs change, discard partial results and retain the verified departure. Test 0, 1 and 32 quotas. Elapsed wall time is telemetry, never a choice of trajectory.
- Record per-event maximum and distribution, accepted tick, issue and completion frame, sampler calls, draw submissions per viewport, allocations, missed deadlines and p50/p95/p99 frame times. Save the worst frames around activation, planning, both edges of transfer, cold material use, zoom and cleanup. Pair event and non-event captures. Flag every event exceeding the target frame budget.
- On the same candidate binary alternate five enabled/disabled pairs with identical flight tape, seed, weather, backend, resolution and scenery. Warm 30 s and sample at least 688 s. Add repeated forced triggers and a two-hour integration soak. Retain cold starts as a separate cohort. Check Windows RTX 3090 and Linux integrated graphics at 1080p first and M1 at native Retina pixels. Record actual API, internal and output sizes and uncertainty. Missing counters and effects below noise remain unresolved.

## 6. Delivery and acceptance

| Step | Work in order | Required evidence before advancing |
| --- | --- | --- |
| SC-BAL-00 · Ground truth | 00a freeze field and weather inputs. 00b survey the corridor and certify a solo exit including the drain before the first spawn. 00c capture the normal aircraft against the selected sky | Field manifest, exclusion geometry, conservative terrain envelope, signed exit per lens and route, normal flight tape and validated native identity |
| SC-BAL-01 · One pass | 01a reuse SC-SKY-01 and qualify the balloon subpacket. 01b implement one gray volume and suspended basket with heat. 01c wire opt-in, pause, restore and teardown | Actual class, calls and finite weather observations on each package. Refusal tests. Matching aircraft state, events, weather aux, RNG, collision identity and flight rows on the same candidate. First owner review |
| SC-BAL-02 · Continuity | 02a recheck the existing solo certificate under transfer failure and a lens change. 02b add a second slot with exact reservation. 02c challenge it with stock weather, seed variation and side views | No visible reset. Both slots’ swept clearances, overlap and masks. No stale slot after invalidation. Show ordinary departure when a successor fails. Keep automatic transfers off if any admitted path fails |
| SC-BAL-03 · Art | 03a bake the original silhouette and validate anchors. 03b inspect the empty basket, cables and burner. 03c finish the six skins. 03d qualify the Far glow, dark crown and hardware response with N2 | Top, side, underside, banking FPV, sunlight, backlight, dusk and moonless captures. No detached rigging or throat clipping. No third-party asset without provenance |
| SC-BAL-04 · Controls and budgets | 04a extend the prototype opt-in with seed and skin overrides. 04b qualify per-tier caps, reflection exclusion and disabled cost. 04c add settings after measurement | Persistent Apply and Cancel, localization and keyboard/controller navigation. Test 16∶9, 21∶9, 32∶9, rapid zoom and approach to either slot. Record paired event costs and cold shader creation |
| SC-BAL-05 · Flight review | 05a fly Gate 2 maneuvers and blind attitude trials. 05b document approved combinations of field, weather, device and tier | Owner accepts moving footage and costs under Gate SC. Only those combinations can enable Auto. New landscapes and other vehicle sessions require independent admission |
| SC-BAL-06 · Optional returns | 06a run the planner in observation-only mode. 06b replay identical controllers at all poll phases. 06c introduce unseen cross-flow, thermal, time horizon and deadline failures | No forecast accepted as clear may violate an expanded bound. Every forced timeout must preserve a valid exit. Prove a fallback in an unseen rejection case. Keep one-way service independent |

**Readability gate.** Randomize paired clips of the OgleStick, Avanti and a dark silhouette crossing each skin, seam and burner pulse. Ask which wing is low. Measure wrong calls and reacquisition time against the same background without the balloon. If a pilot repeatedly loses orientation, adjust contrast or position and retest. A favorable still frame cannot pass this gate.

**Controls and rollback.** Proposed developer flags are `--scenery_balloon=off|on|auto`, `--balloon_seed` and `--balloon_skin`. Global scenery Off, invalid identity, unsupported field or invalid weather disables the effect. Otherwise use CLI override, saved choice and tier default in that order. Preserve Birds independently. Keep Low disabled pending evidence. Never lower flight frequency. Remove optional reflections, sound and fabric effects first. Fall back to the qualified one-pass version or disconnect completely. Disabling must stop signals, callbacks, draws, planning and resource retention. A native binary change requires new identity and replay qualification even when this option is off. Use the [flight logging workflow](../FLIGHT-LOGGING.md) and the latest ORFL packet integrity checks. Compare on/off within a single build and retain historical binaries for their recordings.
