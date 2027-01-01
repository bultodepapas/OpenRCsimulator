# RCV-33 · Native contact and deformable soil

[Phase order](README.md) · [Material transfer](presentation.md) · [Test cards](qualification.md)

**Two products of one contact calculation.** The vehicle model can change the ground that supports the next tick. A detached presentation observer can decorate the ground and vehicle. All visual quality choices are downstream of acceptance. No GPU texture, visible tire pose, plant, particle, photo, LOD or camera determines a force.

## Where to work

| Owner today | Change to investigate |
| --- | --- |
| [Ground dynamics](../../../app/physics/ground_vehicle/vehicle_dynamics.gd) and [native kernel](../../../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp) | Preserve the 31-value chassis, steering and wheel state and the two extra nitro states. Reuse the existing hub kinematics, contact basis, combined friction and spin. Keep vehicle laws out of the general kernel. |
| [Ground extension](../../../research/rc-monster-truck/native/src/) | Add pure C++ functions beside the kernel. Use `ground_vehicle_step.hpp` for accepted integration pieces and `ground_vehicle_native.cpp` to bind packed results. Test the [native build](../../../research/rc-monster-truck/native/README.md) separately from the aircraft extension. |
| [Airfield course](../../../app/physics/ground_vehicle/airfield_course.gd), [track](../../../app/physics/ground_vehicle/airfield_track.gd), [prepared geometry](../../../research/rc-monster-truck/native/src/airfield_geometry.hpp) | Retain immutable base height, derivatives, surface rectangles, fractional coverage, scenery and bridge boxes. Apply the accepted soil correction in an activity-local road adapter. No changes to cached base geometry. |
| [Water and mud](../../../app/physics/ground_vehicle/vehicle_environment.gd) | Reuse wheel and body cells, wheel immersion and signed drag. The shore query margin is 2 m, with a 0.9 m mud band. A wet query can have zero depth. Lake level is the mean datum. Visual waves have no authority. |
| [Session](../../../app/sim/ground_vehicle/session.gd), [VehicleModel](../../../app/sim/vehicle_model.gd) and [Simulation](../../../app/sim/simulation.gd) | Preserve the fixed 240 Hz transaction, replay, damage, event order and fault behavior. Introduce a versioned layout only on the deformable course. |
| [Data loader](../../../app/physics/ground_vehicle/vehicle_data.gd) and [vehicle data](../../../app/data/vehicles/ground/) | Keep tire geometry and tread volumes with the installation, soil and water with the course, pose and material bindings with the asset. Update generators and validation before regenerating. |

Use float64 in SI throughout the model and C++ contact path. Mirror each new physical law and step policy in the selectable GDScript reference. Use plain value types, bounded arrays and indices for the native work. Decode once per call, avoid per-cell variants and inner-loop allocations. Keep assembly, menus and lifecycle in script. Start single-threaded. Only parallelize independently owned pages after a measured need, with deterministic merge order. Verify the actual body, nitro, terrain and new soil functions that ran. [Backend policy](../../STACK.md#native-backend-policy) · [RC qualification](../rc-native-dynamics.md)

## Accepted contact contract

**Phase 1.** The existing endpoint `telemetry()` evaluates the accepted pose and exposes load, longitudinal and lateral forces, slip ratio, slip angle, slip speed, contact flags, suspension and environment. The native slip speed is a magnitude. Read its signed components before the norm. A frame's last snapshot loses intermediate contacts. Extend the existing evaluation, with no second tire solve or read of animated wheels.

| Proposed packed row group | Contents and invariants |
| --- | --- |
| Header | Schema, activity generation, accepted tick, vehicle installation, ordered station, belt or wheel ID, validity and discontinuity bits. Use integer IDs and explicit lengths. |
| Contact | True support point and hub in north/east/down metres, unit outward normal, signed rolling and transverse axes, hub velocity, steer, spin in rad/s, unwrapped phase, loaded width and length. Include the actual radius and axle direction. |
| Load | Positive normal support in N, signed tangential force components, signed contact slip velocities in m/s and hub speed along both axes. Distinguish wall load, unloaded, invalid and unsupported. |
| Surface | Field revision, exact receiving layer and feature, base material, soil profile, track coverage, bed elevation in metres up, water level and local depth, mud fraction, wheel immersion and actual displaced or released amounts if simulated. |
| Body | One shared pose and velocity sample per tick, suspension articulation and existing body immersion. Provide local water-plane coverage for exposed parts through the same read-only course data. |

Order FL, FR, RL, RR. For [Névé](../rc-tracked-groomer.md#two-driven-belts-and-four-contact-patches) use two phases and four support loads. Split a belt's footprint among its loaded stations, normalize overlapping weights, and debit each shoe once. A pivot turn has opposing signed motion. Verify the spin sign using forward free roll, reverse and locked sliding. Never infer reverse from a nonnegative speed. For render conversion use [Frames](../../../app/render/frames.gd), mapping NED to `(east, −down, −north)` once.

Capture immutable compact rows at the session's final accepted boundary next to `tick_advanced`. `Simulation.stepped` can precede telemetry or damage rollback. Do not rely solely on a signal that replay can suppress. Explicitly distinguish silent replay, live publication and rebuilding an effect. Finish any subscription only when enabled. Test a 64-tick preallocated ring for presentation, about 267 ms. A missed row breaks the trail, increments a diagnostic and restarts from the next valid point. Never drop simulation ticks or let the consumer stall physics.

- Join consecutive loaded samples only on a verified continuous path. Break on unload, gaps, generation changes, jumps, rollbacks, reversal or change of supporting layer. Split a continuous soil boundary at its intersection and start adjacent clipped strokes with no cross-layer interpolation.
- At 12 m/s the hub travels 50 mm per tick. Even two loaded endpoints can straddle a narrow gap. For supported speed and feature sizes, intersect the swept patch against course boundaries, include accepted internal contact intervals where needed and reject uncertain joins. A wall scrape alone cannot print a tread. An airborne spinning tire may still throw retained mud.
- The prepared fast paths can omit material identifiers. Extend the compact batch explicitly or resolve the missing metadata from the same frozen base data and layer decision. Compare scalar, dry batch, crowded batch, lake batch, and bridge support. Never infer sticky soil from shader color or wheel-center height alone.

## Installation and terrain data

Every quantity carries value, unit, kind and source. Record fit conditions, uncertainty, valid ranges and source hashes. The [Bisonte](../../../app/data/vehicles/ground/mt8_bisonte.json), [nitro](../../../app/data/vehicles/ground/monster_car_2.json) and [Sendero](../../../app/data/vehicles/ground/sendero_318.json) radii are 100, 87 and 58 mm. Névé's drive radius is not a tire footprint. Width and loaded contact area need verification independent of radius.

1. Record unloaded radius, measured loaded width and patch length versus load, groove depth, pitch, void fraction and tread direction. Estimate a starting chord `2 sqrt(max(0, 2 R δ − δ²))` from measured radial compression δ on a hard plate. Bound it by the measured envelope. Do not use suspension travel as tire compression.
2. Give each deformable polygon a stable ID, base material, finite mobile thickness, initial density, compacted density limit, moisture, root cover, strength and unloading parameters, slope and depth bounds, bottom support and an edge falloff. Validate overlap priority, orientation, cell count, halo and water connectivity before launch. Hard layers and walls win over the soil underneath.
3. Distinguish installed dry earth, grass and existing shore material from an explicitly authored wet test strip. The circuit's painted damp patches do not imply a puddle. Preserve its friction and rolling multipliers in the rigid session. Outside qualified zones use that same base law. Unknown visual material receives no new effect. Refuse a requested physical course with missing or invalid soil data.

## Soil law

**Phases 6 and 7.** Fit a bounded heightfield over a firm bed. Track compactable solid mass per area, density or porosity, permanent elevation derived from mass and density, peak pressure or yield history and root damage per cell. Store additional history only if it changes a validated prediction. Derive normals from a continuous surface with matching edge samples. Start with fixed moisture per authored zone. Use measured data to decide whether a moisture transport law is worthwhile.

### 1. Resolve a finite patch

Use a small quadrature over the loaded tire ellipse or shoe, clipped by layer and material. Weight by overlap area and a normalized pressure shape. Preserve the total force and moment at the hub. Refine sample count and grid spacing independently. A narrow rigid edge carries its actual share. Do not average the height of a bridge with the road below.

For the bench, use prescribed loads. Estimate mean bearing pressure `p = Fn / A` in Pa over loaded area A. On a runtime soft patch solve tire and soil compliance **in series**. Seek a common normal force satisfying geometric closure with tire compression plus recoverable soil deflection and incremental yielding. Start with a bracketed bounded normal solve using the existing tire spring and damper, including their rate terms once. Cap tension at zero. On the hard bed transition to tire-only response. Resolve all samples to one resultant and torque in the existing coupled equations. Reject a nonfinite, unbracketed or unconverged candidate. Do not add another independent upward spring.

### 2. Yield and move material

Try a dimensionally scaled fit `p = p_ref (z / z_ref)^n` for first loading on a specified width, diameter, density and moisture. Invert for the target soil deflection z. Fit unloading stiffness from a separate cycle and retain the plastic remainder. Increase resistance with compaction. Clamp by finite mobile thickness and density. A repeat at the same load should settle toward a limit. Test dwell separately before adding creep. Distinguish plastic settlement from temporary support displacement and from the tire's own compression. Subtract existing plastic depth when evaluating a target measured from virgin soil.

For each accepted interval integrate sliding distance and dissipative work using the signed patch velocity and reaction on the wheel. Use `max(0, −Ft · v_slip) Δt` in J as a first erosion budget. Audit the **unclamped** work too. Use a measured energy per volume to bound material cut loose. Apply shear damage to turf only after the mat's protective threshold. Use bounded slip-directed transport toward the sides and downstream lip, with a gentler repose slope for slurry. A locked skid smears forward, wheelspin digs back. Verify signs with transparent side views.

- Compaction raises density at constant dry mass. Only mobile solids removed from cells can enter ridges or the measured export budget. Spread the available mass among eligible neighbors with normalized weights. If a receiver saturates, redistribute or leave the remainder at its source. Limit iterations and recheck slope and mass. Never invent a berm equal to total volume lost through compaction.
- Combine overlapping wheel requests against the same starting cell supply before allocation. Use fixed cell, station and neighbor order with explicit tie breaks. A signed exported-solids ledger accounts for material that leaves physical terrain. Optional vehicle deposits illustrate this flux. Decorative redeposition cannot change soil mass.
- The initial model leaves fine throw outside the mechanical domain after export. If physical redeposition is introduced, simulate parcel storage, collisions and return in the model at every tier. Keep a finite capacity, include it in checkpoints and close the mass budget before enabling it.

### 3. Resist without double counting

Keep the shared friction solver and static hold. Fit a local strength cap such as `τ_limit = c + p tan(φ)` in Pa from shear tests. Bound the existing combined friction ellipse by available patch strength, including lateral demand. Test a slip-distance mobilization curve only if the transient measurements justify additional contact memory. Preserve zero-speed hold, reverse and loss of contact. Replace overlapping mud friction or rolling penalties within the new profile and blend back at the boundary. Charge compaction work once. Any additional plowing drag must oppose travel, tend smoothly to zero at rest and have a measured residual after normal and slip work. Include recoverable contact energy, drivetrain work, losses, and moving support in a work audit. Unexplained energy gain blocks admission.

[Small-wheel evidence](https://www.sciencedirect.com/science/article/pii/S0022489811000024) motivates fitting across diameters. [Chrono SCM](https://api.projectchrono.org/classchrono_1_1vehicle_1_1_s_c_m_terrain.html) offers an independent comparison of footprint and soil behavior. The equations here are hypotheses to test, with no adopted full-size or lunar coefficients.

## Transaction and storage

**Use the existing endpoint mechanism first.** The ground session currently installs zero auxiliary values, reconstructs empty auxiliary state in `_restore_kernel_state` and returns only a packed state from `_tick_policy`. Merely adding a mutable native map behind the road callback would evade validation and rollback.

1. **Prepare.** For a laboratory patch declare a fixed `aux_size`, state layout identity and validator. Start with a bounded 32 × 64 cell strip at a trial 20 mm spacing. Four float64 channels cost 64 KiB before copies or borders. This is a storage and convergence experiment. It cannot establish adequate resolution for Sendero. Declare exact sizing and maximum allocation before installing the course.
2. **Evaluate.** Freeze the accepted ground for all trial stages. The installed ground step policy may use detached provisional substep states for stiff contact, with prescribed ordering and no shared mutation. Return compact accepted patch intervals through the kernel's policy result and `integration_receipt`. Update the current packed-only adapter and its native and wrapped reference paths together. An RK stage is never an extra pass of the tire.
3. **Transition.** A pure `endpoint_transition` verifies tick, layout, course, old-state revision, receipt bounds and absence of an invalidating body filter. Apply the accepted changes once to detached auxiliary state. Reject invalid cell IDs, duplicates outside the reduction contract, negative mass, out-of-range density and nonfinite values. Let `Simulation` validate and commit body and soil together. Test split error by reducing the internal interval, including a front and rear wheel crossing the same cell.
4. **Observe.** Evaluate endpoint telemetry on the new surface. Distinguish the preceding interval's work from endpoint forces. If telemetry or damage fails, restore the pre-step kernel checkpoint, including the soil, before publishing anything. Follow the session's existing recording interruption behavior for an already accepted tick. Publish only accepted dirty cells and a consistent detached revision.
5. **Scale.** Measure all copies, validation scans, serialization and checkpoint time before increasing area. A 20 × 20 m zone at 10 mm and four float64 channels already costs 128 MB for one copy. For a larger course, prototype immutable fixed-size pages with copy-on-write dirty pages and canonical ordered serialization. That requires an SF-reviewed generic transaction and ownership contract if arrays cannot meet the budget. Keep the bounded course until that proof passes. Never encode a pointer as simulation state, evict a physical rut on a camera cut, or fall back to a cheaper grid mid-drive.

**Receipt size is a real constraint.** `_endpoint_event_value` permits at most 256 items per array and a total traversal budget of 4,096 values including containers. Four stations × four pieces × 12 scalars is 192 values. Prove the worst supported interval count, use validated packed chunks and reject overflow before commit. Never truncate a landing. Rasterize the intervals in the transition, keeping the cell grid out of the receipt. The kernel discards receipts. Derive published changes from the accepted state difference and keep any required interval summaries in the declared state.

### Every consumer must agree

Apply the same elevation and gradient correction to spawn fit, substep planning, native and reference wheel and hull probes, accepted telemetry, water cells, collision diagnostics, camera clearance, drawn surface and affected gameplay queries. Keep the lower ground separate from `bridge_deck`. The visual `_drawn_surface` choice cannot decide physics. Recompute local water depth from the new bed only inside the admitted lake or connected water polygon. Preserve clipped displacement, wheel torque, drag and the mean water datum. Depressions above or isolated from water stay dry. Leave modeled walls and bridge boxes rigid. Exclude foundations and spawn safety margins from erosion.

Preserve the original base mesh cache. For a physical zone replace its covered surface triangles with a session-owned patch generated from the same grid, including a shared border, matching normals and a bounded transition to unchanged ground. A second raised sheet cannot represent a depression if the intact old surface still fills it. Update only changed regions and a normal halo. Keep shadow, depth, reflection and main passes on the same revision. Retire stale views atomically on restore. If a decorative upload lags, omit its detail. Never hide a physical hole or stall simulation waiting for a decorative texture.

### Identity and recovery

Version the new law, loader, native ABI and receipts, course profile, grid origin and resolution, state layout, policy, model and source identities. Update checkpoint review, binary mirrors and validators, recordings, export and replay. Keep old rigid formats under their existing compatible identities. Refuse an unsupported old or foreign state clearly. An absent native library can select a qualified reference at preparation. A live solver failure rejects the candidate. Never retry on another backend.

Serialize authoritative cells, order, history, export totals and tick exactly, including the **starting soil snapshot for a recording begun mid-run**. Validate size limits, ranges, identities and integrity before allocation or mutation. Restore while paused and rebuild terrain-dependent telemetry against the candidate. Recovery relocates the car on existing ground and breaks the stroke. Restart creates fresh ground. A failed save or restore preserves the current run. Quality, camera, decorative history and Clean never enter a physical identity.

## Later physical coupling

Weigh retained mud before changing mass, inertia, wheel balance, effective tread friction or suspension clearance. If measured effects exceed repeatability and matter at RC scale, add a separate RCV law for attached and shed mass, momentum transfer, imbalance, clogging, clearing and cleaning commands. Resolve variable mass and rotor coupling with SF first. That would require authoritative reservoirs and replayable interventions even at Off. Keep the current cosmetic Clean action incapable of changing handling.
