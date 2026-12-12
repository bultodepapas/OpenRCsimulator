# A full-size hot air balloon for OpenRC Simulator

**SC · Field life | Native C++ design proposal · revision 2 | 11 December 2026**

**Review baseline** [OpenRC 1c8f4650](https://github.com/bultodepapas/OpenRCsimulator/commit/1c8f4650322a425502f5cfaa346ae6c164abab8f) · [Scenery owner](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/docs/SCENERY-PLAN.md) · [Gate L and Gate SC](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/ROADMAP.md#L39)

## The experience

On an ordinary Club field flight, look beyond the runway. A gold band catches the morning light above the hills. The balloon slowly crosses the field of view. A short orange pulse lights the throat. The basket continues to sink for a moment before the balloon starts climbing. Fly closer and the basket has an open interior, dark leather rim, woven willow, metal burners, hoses and straps. Nobody is aboard.

**Build one full-scale, wind-driven piece of scenery, with six original skins.** In steady wind, each balloon makes a one-way pass. Start the next pass upwind as the first recedes. In genuinely different wind layers, a change in height can bend the same track. In calm air the balloon holds its horizontal position, heats, cools and gently changes height. The player should be able to tell something true about the air by watching it.

The first release is cosmetic. It receives weather and light and has no contact, aerodynamic wake, player controls, targeting, damage, rewards or flight-log authority. An invisible automatic controller operates the empty basket. This is a deliberate scenery convention. No claim of real uncrewed operation or vehicle-grade performance is intended.

### First decision

Start with **Boyacá** in the Club field, 520 m north of the pilot and 105 m above the field datum. Prototype a single pass, then add the handoff, then finish the art. The steady 1.5 m/s fixture keeps a center in the fixed north view for about 92% of each repeat. Camera tracking and weather change that fraction. The most important go/no-go test is whether the player can still read the attitude of a small RC aircraft crossing the balloon.

### Review the experiments

- Open **Balloon-Study.html** locally. Drag to turn the model. Switch between Full, Basket and Pilot view, select a skin and compare Day with Dusk. The upper trace uses the standalone C++ model. Below it, compare **Steady wind** and **Opposing layers**. The map and pilot view show a steady-wind handoff or a single balloon returning in layers. For the first natural reversal, set the opposing-layers clock near 439 s. The last panel, **Can it stay near the field?**, lets you inspect 600 cases. Start with **Ideal return**, then choose **Same turns, drifting south**. Compare the turn count and time to exit.
- Compile **BalloonLab.cpp** with the commands in §8. The optional build exercises OpenRC's actual numerical weather headers. This proposal includes no engine changes, compiled extension, third-party meshes or game captures.

### What changed after the second review

**Start with a drifting balloon. Earn each return through the weather.** A return is a bonus. The essential feature is a believable presence over the landscape while the pilot watches the RC aircraft. In 600 one-hour sensitivity runs, 255 centers stayed in the test area. Only 213 also made at least four turns. These counts describe a deliberately difficult grid, with equal weight for each case. They do not predict the frequency of good flying weather.

| Decision to make | New evidence | Implementation choice |
| --- | --- | --- |
| Can it come back? | The same six turns can occur with zero sideways drift or 360 m of drift | Track the full swept volume, crosswind accumulation and time remaining for a handoff. Keep one-way service independent of return logic |
| How early should it climb? | In a weak return wind, an earlier request saved a pass but produced only three turns in an hour | Forecast the time to a real change of direction. Never reward extra turns at the expense of clearance |
| How much physics is enough? | Three wind probes can change the answer near an edge. A faster heating fit changed the peak altitude | Keep the simple model by default. Use the alternatives to challenge marginal routes and measure model error |
| Where should art time go? | At 1080p the pilot sees roughly 36–40 pixels across the envelope | Put the first art review on silhouette, broad colors and the brief light inside the throat. Save the woven floor and burner hardware for a close approach |
| What must work across devices? | The engine's built-in fade modes differ by rendering method | Own the size thresholds and pass clock in C++. Test cutout coverage and the lake camera separately |

**Reading guide.** §2 gives the route algorithm and three counterexamples. §3 distinguishes measured response from tuning choices. §5 defines rendering requirements. §§6–8 give the work order, tests and commands. §10 maps 30 research decisions to their sources. The search record follows.

I checked [main at 8302c101](https://github.com/bultodepapas/OpenRCsimulator/commit/8302c101fe6bbee1e8fa3bfda42716f49d69cdf4) against the review baseline. The intervening commit only changed radio documentation. Source links and numerical tests stay pinned to the baseline for reproducibility.

## 1. Set the scale before choosing the route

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

Sample each span uniformly in its own parameter. On the first two levels set `r_actual = r × [1 − 0.003 × (1 + cos(24θ))]`. Seams recede slightly and the widest lobe reaches the measured diameter. Use a single apex fan, seam-split UVs, smooth normals along the joins and an actual open throat. At 24 segments, turn the modulation off to avoid sampling every lobe at the same phase. Carry the seams in the texture. Use a temporary cap for volume tests only.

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
4. **Burner.** The start of a pulse opens a short blue core and amber flame above the coils. A prepainted interior mask warms the throat and lower fabric, stronger at dusk. Decay the glow over about 0.3 s. The climb follows heat and inertia. Avoid a flashing sphere, permanent flame, smoke trail, world light or required bloom. In a later audio pass, reuse this exact event for a quiet, distance-attenuated whoosh, with no extra sound timer.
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

The diagram's `skins` array specifies each panel function, including accent colors. Freeze its output as 24 × 15 unsigned bytes per skin, with column 0 at the reference load tape and row 0 nearest the throat. Six maps total 2,160 bytes before palettes and metadata. Resolve IDs to colors before filtering. Bake padded, seam-wrapped color tiles with linear-light mips, plus shared stitching, roughness and glow masks. One material selects a tile per instance. Change skins on entry only. A seeded shuffle bag prevents immediate repeats and a fixed override supports art review.

### Art direction for the second pass

**Make the wind visible.** At first light, frame the windsock near the runway and the distant balloon in a single locked shot. Run the same shot twice. With uniform wind, the direction of drift agrees with the air at the sock once inertia settles. With genuine directional shear, the two can disagree. Keep the burner dark until the controller calls for heat. This makes the balloon a clue about the air above the field without adding another HUD element. The balloon's travel includes inertia, so it cannot serve as a calibrated wind gauge.

**Make the basket reward a close flyby.** In the close mesh the leather edge rolls over the wall. Two short hose arcs disappear into rear padded uprights. Show zipper seams and short connections at the upper frame. Underneath, carry the suspension lines past scuffed rawhide and under the floor alongside the runners. Offset each strap around a cylinder rather than sinking through it. Keep a patch of worn floor visible between the covers. Review top, side, underside and a banking FPV approach at both suspension limits. In the diagram the new hose arcs and underfloor lines are illustrative. In the model, cut the steps through the wall and test the interior with back-face culling.

**Keep the fabric inflated.** Seat the crown disk against the top panel. Leave only the mouth open in normal flight. Make the dark heat skirt part of the base. An optional scoop can move a few centimeters in response to local air relative to the balloon. In matched flow it settles. Do not drive a continuous flutter from groundspeed. Make the flame stay inside the throat at maximum swing.

**Separate light and lift.** Bake a smooth interior illumination mask in envelope coordinates. Anchor it to the mouth, taper its energy up the lower gores and respect the load tapes. Compare the standard cloth material against one low-cost backlight term `max(0, dot(-N,L)+w)/(1+w)²` on the unlit side, where `L` points to the sun. Keep its strength low, limit it to thin fabric, and check energy against a white reference under locked exposure. This is an art approximation. A dark blue panel and a cream panel can transmit different colors while producing identical trajectory data. The optional lighting term must earn its cost in a moving comparison.

**One quiet sound, if the player can hear it.** First ship silent. For a later experiment, attach a single event ID to each burner pulse, attenuate it through the existing spatial path and check for prior propagation delay. At 530 m and an assumed 343 m/s, the expected delay in still air is about 1.55 s. Use one source of delay. See R30 for the current audio path. Discard events beyond audibility, clear queued sounds on generation change, and ensure an inaudible burner never displaces the engine voice. Cancel this experiment if it masks throttle cues.

## 2. Keep a balloon in the world without giving it an engine

The [FAA Balloon Flying Handbook, chapter 7](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/Balloon_Flying_Handbook_FAA-H-8083-11B/bfh_chapter_7.pdf) describes anticipating burner response and using wind layers. [PolyU's wind-layer lab](https://www.polyu.edu.hk/aae/AAEVirtualLab/modules/hot-air-balloon/steering.html) shows why a return path depends on the available winds. A steady east wind carries the balloon west. Flight direction can reverse only if the air changes sufficiently.

### Club field, first playable composition

Use [the actual pilot and runway geometry](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/data/fields/default.json#L3-L88) and [the named pilot views](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/scenery/postcards.gd#L18-L26). The pilot is at north/east (0, 0), eye height 1.7 m. The east–west runway is centered at (15, 0), 100 m long and 12 m wide. Start with the **centroid at N 520, E +245, height 105**, drifting west. This puts the first balloon in view as the scene becomes ready, already moving at the local wind speed.

For the repeatable fixture use 1.5 m/s FROM 090°, zero gusts and zero turbulence. The actual [Gentle Practice profile](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/physics/wind_config.gd#L16-L30) also has gusts and temporal turbulence. Test it independently. The following numbers are projections, independent of lighting, terrain occlusion, camera motion and visibility settings.

| Fixed 1920 × 1080, 50° vertical, pilot_north | Long corridor | Recommended compact corridor |
| --- | ---: | ---: |
| North offset | 520 m | 520 m |
| East start → end of a complete pass | +900 → −900 m | +495 → −495 m |
| Distance shared with the next pass | 120 m | 48 m |
| Recurrence at 1.5 m/s | 1,120 s | 628 s |
| Gap with neither center inside the camera | 542.96 s | **50.96 s** |
| Time with a center in this view | 51.5% | **91.9%** |
| Two centers in a 21∶9 version of this view | 0 s | 32.00 s |
| Two centers in a 32∶9 version of this view | 34.08 s | 32.00 s |

Both routes start at approximately pixel (1503, 335), with a 39.9 px envelope and a roughly 3–4 px basket. The detailed mesh projects to 36.0 px at E 0. Using only its centered diameter understates off-axis width. In the compact route the old center crosses the left edge at 451.85 s. At 461.33 s it reaches E −447 and the successor starts at E +495. Transfer ends at 493.33 s. The new center enters at 502.81 s. At 628 s the composition repeats. These analytic timings use equal tracks and heights. Wider lenses, chase views and changing weather invalidate the simple visibility guarantee.

### Can one balloon keep crossing the field?

**Yes, if the atmosphere permits it.** The [National Weather Service description of the Albuquerque Box](https://www.weather.gov/abq/clifeatures_balloonfiesta) explains how a balloon can ride opposite currents at different heights and return. Use the idea when accepted winds support it. Never change a player's weather to keep scenery nearby.

I tested this with the OpenRC spatial sampler and an intentionally favorable east–west profile. Free air moves west at 1.5 m/s above the 100 m join. A smooth layer centered at 140 m with 26 m half-thickness adds up to 3 m/s east. Start at N 520, E +245 and 105 m. Request a climb to 140 m once E falls below −145 m. Request 105 m once E exceeds +145 m. Between thresholds retain the previous request. The controller only changes burner demand.

In 3,600 simulated seconds one balloon reversed **six times** with no reset. It stayed between E −374.32 and +305.00 m and between heights 103.68 and 141.70 m, inside the nominal north camera's horizontal view. The first reversal occurred near 439 s, almost 230 m beyond the trigger. A turn ordered near the edge would have been far too late.

The example above is a deliberately favorable development fixture. The stock shear preset has a different altitude and direction. In production, use the next tests to decide whether to try a return.

### A turn can look convincing and still leave the field

Use the final panel of **Balloon-Study.html** to compare the following pairs. The six buttons select rows of the C++ results. They leave the illustrative route player above unchanged. All three pairs start with the centroid at N 520, E +245 and height 105 m. The synthetic test area is N 400–640 m, E −420 to +420 m, h 70–165 m. These bounds test the optional return behavior. The separate steady-wind route in §2 has different endpoints.

| Select these two buttons | Change exactly one input | Observed over one hour | Decision |
| --- | --- | --- | --- |
| Ideal return → Same turns, drifting south | Add a steady 0.10 m/s southward flow at every sampled height. Upper wind is +1.50 east | Both make six turns. The second centroid exits at 1,200.05 s, ends 360 m south of its start and never corrects that drift | Budget the sideways distance even when the east–west cycle looks perfect. All 240 cases with a 0.10 m/s northward or southward component exited |
| Weak return wind → Request the climb earlier | With +0.30 m/s east aloft, request the altitude change at E ±55 m instead of ±145 m | West extreme improves from −432.88 to −342.88 m. The first exits at 485.65 s. The second stays in bounds and turns three times | Approve a quiet, contained pass. Derive the request point from available time and wind. Avoid a fixed global trigger |
| Near the edge → Check three heights | In air at 0.93 kg/m³ and 300 K, +0.75 east aloft, compare one sample with a weighted vertical average | The center reaches −418.74 m versus −421.32 m. Only the latter fails the center test. Both violate the 8.15 m envelope margin | Even the green cell requires a clearance test. Reject both proposed returns |

**A practical deadline.** From N 520, the southern edge is 120 m away. Allow 8.15 m for the hull. With a steady 0.10 m/s southward drift, first possible hull contact is about 1,118.5 s into this idealized run. With a 32 s transfer, start by 1,086.5 s at the latest before allowing for forecast error, controller cadence, obstacles or any extra clearance. A 5 s check would have to act by 1,085 s or earlier. The center-only alarm near 1,200 s is already too late.

### How the native director should decide

1. **Filter winds cheaply.** At accessible heights, resolve the horizontal wind into route and perpendicular components. With steady, horizontally uniform winds and ideal drift, possible time averages lie in the convex hull of the wind vectors. For two layers, test the closest point of the segment to zero. With `d = u1 − u0`, use `a = clamp(−dot(u0,d)/dot(d,d), 0, 1)` and `r = u0 + a*d`. If the denominator is tiny, keep `u0`. Here `r` retains the common sideways flow. A segment through zero has no margin for perpendicular corrections. Three noncollinear vectors enclosing zero could provide that margin. A hull test alone cannot certify a real trajectory. Use it as a diagnostic for sustained drift. Keep useful short passes available.
2. **Check time and space.** For each candidate, integrate the actual heat, vertical motion and horizontal slip through each reachable layer. Include time to brake after entering the new wind. A 35 m change at 0.20 m/s takes 175 s for the target alone. Extend the forecast through the first velocity reversal and a viable exit window. If the forecast expires, loses weather validity or exceeds its work budget before that proof, fall back to an ordinary pass. Carry the last accepted position and velocity through each decision.
3. **Protect the whole shape.** Sweep consecutive positions with a conservative radius of at least 8.15 m, an upper offset of 7.644 m and a lower offset of 13.696 m. Expand for suspension, rotation, model error, coarse-step curvature and forecast uncertainty. Check the field, flight line, height limits and scenery over the segment. Subdivide near obstacles or reject an ambiguous segment. A route that passes by a centimeter cannot survive the uncertainty in this experiment.
4. **Separate short and long forecasts.** Every 5 s and on accepted weather changes, run clearance checks for the next 30–60 s. Reuse a longer forecast keyed by weather revision, slot generation, starting-state tolerance and candidate altitude. Bound candidate count and simulation work. Validate the coarse forecast against the reference integrator over the entire grid before enabling it. Never read future random draws from the flight simulation. If no reliable forecast exists, stop planning returns.
5. **Decide in order.** Reject invalid samples and blocked routes. Reserve time for a handoff. Prefer the feasible route giving the longest comfortable view of the field with the least unnecessary heating and fewest altitude changes. Break ties by stable candidate ID. The score never uses the live camera or aircraft trajectory. A failed return forecast must leave the normal one-way path available whenever that path is valid.

```cpp
// Proposed policy sketch. Only the sensitivity experiments are in BalloonLab.cpp.
if (!binding.valid() || !current.safe_until_next_check())
    return Decision::RetireUnsafe;
if (exit_time <= handoff_duration + check_interval + uncertainty_time)
    return successor.admissible() ? Decision::BeginTransfer : Decision::RetireGracefully;
if (return_candidate.reaches_opposite_flow && return_candidate.reverses_in_time &&
    return_candidate.swept_clear && return_candidate.has_exit_reserve &&
    return_candidate.beats_hold && !recent_change)
    return Decision::RequestAltitude;
return Decision::HoldCourse;
```

Log the first failing constraint for each discarded candidate. Distinguish `NO_REVERSE_FLOW`, `LATERAL_DRIFT`, `TOO_LATE`, `CLEARANCE`, `FORECAST_EXPIRED` and `TRANSFER_RESERVED`. An urgent invalidation takes precedence over a cosmetic fade. Once a transfer starts, use its existing clocks and retirement rules. Never restart a transfer every five seconds.

### Route director

Keep two slots per eligible field. Normally one is live. During a transfer the second one is distant. The camera never steers them. Each slot owns its age, pass ID, skin, heat, pose and fade state.

1. **Admit.** Require an approved field, valid weather, a usable height band and a clear corridor. Test centroid targets of 85, 105 and 130 m above the weather datum. Intersect those with actual terrain and obstacle clearance, forecast drift and all spatial limits. Use 105 m first. Add a measured layer center such as 140 m when testing a feasible return. The floor, crown and full swept radius must fit, including line tilt and forecast uncertainty.
2. **Choose.** Let `u` be the normalized horizontal flow at the selected altitude and `q` its perpendicular. Generate candidate centerlines `p(s) = pilot + b q + s u`. Test both sides, starting with offsets near 520 m. Score the canonical field cameras, sky contrast and separation from runway approaches and the main RC volume. Under a north–south wind accept a side pass. Reuse the east-wind fixture only when it fits. Reject corridors with no feasible exit. These lines are for choosing a start. After admission only the weather model moves the balloon.
3. **Vary.** Hash field identity, a recorded scenery seed, pass index and a purpose string with a fixed versioned hash. Separate the skin, lane and controller streams. Try bounded lane offsets, for example ±35 m, and neighboring height choices. Recompute framing, legal transfer points and clearance after each variation. Never consume aircraft or weather random numbers.
4. **Fly.** Use the 5 s decision cycle and two forecast horizons above. For uncertain future turbulence, use a mean and conservative bounds without advancing the provider. Hold a selected altitude request for at least 90 s unless it jeopardizes clearance or the exit reserve. Changes in target altitude affect burner demand only.
5. **Transfer.** Trigger by predicted time to exit. The compact fixture uses 32 s. In the favorable layer case, defer transfer while the track stays inside the verified swept corridor. Let `p` advance monotonically from 0 to 1 on accepted simulation time. Set incoming coverage to `p²(3−2p)` and outgoing coverage to its complement. Keep both velocities physical. Use distant, haze-blended coverage with a stable object-space dither or a tested screen-door material. Prefer an occluded exit. Never translate a visible mesh to the other side. If a chase camera catches a transfer, maintain the same coverage clock in each view. If that creates an unacceptable close cut, reject that route during review. Score visible transfers separately on ultrawide monitors. Under no circumstances let this alter the aircraft or its weather.
6. **Retire.** Recycle only at zero coverage. If the air changes during transfer, finish the clock, recheck both envelopes, and retire any invalid slot safely. Bounded two-slot operation prevents accumulation. A continuous world presence is the target under admitted conditions. It cannot guarantee exactly one balloon in every possible view.

| Case | Required behavior |
| --- | --- |
| Calm or tiny horizontal speeds | On a calm start, use a validated stationary anchor directly. Below 0.25 m/s sustained for 15 s, hold the current pass and skip direction normalization. Resume forecasting above 0.45 m/s for 10 s. Keep clearance checks, real velocity and small heat cycles active. Never synthesize a breeze |
| Strong flow, large gusts or downdrafts | Forecast exit, top and bottom limits with inertia. Suppress new passes if they cannot remain clear for at least 90 s or cannot complete a visually acceptable handoff. This is a game-quality threshold |
| A thermal crosses the envelope | Apply the sampled vertical air component once through drag. Reduce heat demand, check projected peak and retain altitude reserve after leaving the cell |
| Missing data, refusal, exceptional time jump | Leave the flight session alone. Stop issuing invalid samples. Hide the affected visual or use a short last-valid fade only while clear. Expose a reason code and retry on a new eligible epoch |
| Player intentionally flies toward the basket | Preserve the view for inspection. Keep it non-solid. Suppress the near interior before camera penetration. Record any distracting foreground overlap for route review |

**Clearance policy for the prototype.** Use a 300 m horizontal exclusion around the pilot and an expanded runway/approach corridor supplied by the field owner. Test the swept world bounds against terrain, water, towers, wires, trees, ridgelines and scenery. Start with 40 m clearance under the lowest modeled point and 20 m margin above the crown below the weather ceiling. Increase these margins using predicted excursions and positional error. These are game design values. Where the distant visual terrain lacks reliable obstacle data, require an authored conservative corridor envelope or leave the site disabled. Never claim obstacle clearance from a single ground sample.

## 3. A small native model with a visible thermal delay

**Inputs.** Use double precision, SI units and the accepted session clock. At the native boundary, position and wind are North, East, Down (NED). The fixture uses positive-up height `h = −D` and velocity `w = −v_D`. Convert once. In the renderer use the project's [Frames convention](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/render/frames.gd#L1-L9), `XYZ = (E, −D, −N)`. Sample the centroid. A later three-height sample is justified only if paired tests reveal excessive response to thin shear layers.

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

**Starting calibration.** `m = 300 kg` for structure, equipment, fuel and equivalent ballast, zero people. `A = π D²/4`, `Cd = 0.50`, `C_added = 0.50`, `cp = 1,005 J/(kg·K)`, `P_eff = 2 MW`, `H = 7,000 W/K`. The 300 kg is an assumed effective mass, not a measured empty weight. In standard fixture air the starting equilibrium is 324.24 K. Do not initialize a cold balloon in the sky.

**Controller.** Advance motion at 20 Hz and make burner decisions at 10 Hz. Rate-limit the setpoint to 0.20 m/s. Use `T_goal = T_eq + clamp(0.10(h_goal−h) − 3w, −3, 3)` K, with gains in K/m and K·s/m. Start a four-second pulse when `T ≤ T_goal − 0.5 × 4s × P_eff/C(T)` and the four-second rest has elapsed. The handbook's four-second training burn, typical 25–40 s spacing and 6–15 s response are plausibility references. Use the physical state to select firing times. Check altitude overshoot across density, ambient temperature and abrupt wind variations before widening the operating envelope.

### What the new measurements change

**Let the wind do the braking.** For constant `k` and wind, speed error decays as `s(t) = s0/(1 + k s0 t)`. Its half-time is `1/(k s0)` for nonzero slip. After ten such intervals 9.09% of the initial error remains. The standard lab values give 15.81 s to halve a 4 m/s slip and 284.66 s to remove 90% of a 2 m/s slip. That second number is a convergence time. A velocity reversal can happen sooner. Avoid a global easing constant or a snap to wind on a weather edit.

**Use external work to challenge the heat model.** A published simulation of another balloon reports roughly −0.256 K/s with the burner off and +1 K/s during heating [R01]. In standard air, the lab evaluates cooling over 42.5 s from 373.1 K and heating over 3 s from 370 K. These are diagnostic windows. They do not represent the full duty cycle of the proposed Club flight.

| Thermal case | Effective heat loss | Effective power | Mean cooling | Mean heating |
| --- | --- | --- | --- | --- |
| Original | 7,000 W/K | 2.000 MW | −0.26121 K/s | +0.67502 K/s |
| Alternative fit | 6,862 W/K | 2.673 MW | −0.25648 K/s | +1.00011 K/s |

Keep the original as the reference until comparable logged data can settle the choice. The second pair deliberately fits two slopes. It cannot independently validate the physics. Compare predicted peak height, time to first climb and duty cycle on a separate trace with known mass, air, burner events and altitude. Keep mean gas temperature, fabric temperature and displayed brightness separate.

**Test the gradient before paying for extra weather samples.** Where a layer crosses the hull, a point estimate may be misleading. In the lab, compare the center sample to the mean of winds at `h−5, h, h+5` m with weights 1, 2, 1 divided by four. A weighted mean followed by nonlinear drag differs from integrating drag over a body. Treat the spread as a warning. In production start with a center sample plus a forecast margin. If borderline cases justify the cost, evaluate section forces with area weights derived from the actual rings, and test convergence against a denser reference. Do not query invalid heights or multiply the shared turbulence update.

**Let the direction of slip select the test coefficient.** The higher sink-drag variant changes only vertical drag for downward velocity relative to the air. It can activate while the balloon climbs more slowly than an updraft. Look for changes in timing and peak height even when the pass count stays the same.

## 4. Where it belongs in OpenRC

The source review found a useful precedent in [birds](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/scenery/birds.gd#L1-L17). They share the world clock and react to lighting. A hot air balloon requires stateful local wind, heat and pass management. Keep them independent. The existing airship is a separate drivable vehicle. The [simulation kernel](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/sim/simulation.gd#L20-L36) retains its installed vehicle and 240 Hz transaction.

| Existing implementation | Consequence for the proposed change |
| --- | --- |
| [Club adapter](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/landscapes/club_field/landscape.gd), [catalog](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/landscapes/catalog.gd#L1-L16), [scenery options and layout eligibility](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/scenery/scenery.gd#L57-L103) | First admit ordinary fixed-wing Club flights with the default bundled layout. Require `club_field`, field `default`, no explicit layout override and matching normalized geometry. An explicit file can pass `layout_file_applies` by design. Field ID alone is insufficient |
| [Staged build](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/scenery/scenery.gd#L396-L465), [attachment](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/render/field.gd#L278-L317), [wind cue dispatch](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/render/field.gd#L531-L560) | Add a cached `Scenery/Balloons` sibling. Keep it outside `wind_cues`, whose non-flag path expects a windsock. Attach only when the field build succeeds. Observe the lighting commit near [the birds update](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/scenery/scenery.gd#L1030-L1044) |
| [Stepped observer](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/main.gd#L1219-L1223), [presentation flush](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/main.gd#L1477-L1506), [world presentation](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/render/world/world.gd#L1034-L1057) | Sample at exact committed boundaries. Use the render flush to publish a pose only. A coalesced end-of-frame wind reading would lose history |
| [Aircraft wind and temporal turbulence](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/sim/flight_session.gd#L624-L649), [environment queries](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/sim/environment.gd#L48-L117) | `session.wind_at(t)` defaults to the aircraft. Use `environment.wind_world(balloon_ned,t)` and `air_world` as comparison oracles. `ground(N,E)` includes lake and circuit. Wind height uses the flat datum |
| [Native snapshot builder](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/sim/native/weather_adapter.gd#L136-L185), [WeatherBinding](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/research/native-kernel/src/nk_weather_binding.hpp#L293-L379) | Prepare a detached native weather binding per accepted weather revision. Reuse its `wind` and `air` paths. Validate asset, weather and field generations before using the handle |
| [Uniform provider](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/research/native-kernel/src/nk_weather.hpp#L114-L181), [spatial field](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/research/native-kernel/src/nk_spatial_weather.hpp#L349-L403) | Uniform turbulence requires the accepted auxiliary interval. Spatial v5 already combines profile, gusts, modes and thermals. Check horizontal bounds, height, elapsed horizon and epoch-adjusted horizon, including the thermal domain. No second gust or thermal |
| [Existing native presentation state](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/research/native-kernel/src/nk_kernel.cpp#L1027-L1054) and [class registration](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/research/native-kernel/src/nk_kernel.cpp#L5336-L5343) | Add a dedicated `OpenRCNativeBalloon` class in the existing GDExtension. Keep the numerical core free of Godot types. No per-aircraft evaluator or global singleton |
| [Wrapped shader time](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/render/shader_clock.gd#L1-L10), [visual checkpoint keys](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/app_state/visual_checkpoint.gd#L112-L125), [restore ordering](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/main.gd#L2822-L2857) | Use the absolute accepted tick for flight. Only periodic material detail may use `sim_clock`, with wrap-compatible frequencies. Never read shader `TIME`. Preserve checkpoint keys and digest |
| [Graphics UI](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/ui/settings_screen.gd#L415-L439), [scene tiers](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/render/scene_detail.gd#L28-L36) | Birds and meadow already share a row to fit 1080p. Add an expandable scenery control or a detail subpage. Test localization, keyboard, controller, Apply and Cancel. Keep the existing Birds preference independent |
| [Green Paradise](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/landscapes/green_paradise/landscape.gd), [Home](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/ui/home_scene.gd#L199), [airship scene](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/vehicles/airship/airship_scene.gd#L809) | Separate builds and clocks need explicit integration. Home can receive a fixed composition later. Do not infer live wind from a zero render vector or enable a 3D pass over a panorama without depth review |

### Proposed files and boundaries

| Proposed path | Responsibility |
| --- | --- |
| `research/native-kernel/src/nk_balloon.hpp` | Plain double state, thermal step, slip drag, controller, suspension, invalid-input handling |
| `research/native-kernel/src/nk_balloon_director.hpp` | Fixed two-slot pool, clearance, seed streams, layer feasibility, entry and retirement |
| `research/native-kernel/src/nk_balloon_binding.cpp` | GDExtension class, native weather handle, accepted-tick observer, scene-thread transform and material publication. Register in `nk_kernel.cpp` and include the translation unit in every package build |
| `tools/scenery/balloon/` | Offline original C++ mesh and texture baker, reference grid, validation and reproducibility checks. Emit importable data once. No rebuild while flying |
| `app/data/scenery/balloon/` and `app/scenery/balloon/` | Versioned profile, corridor, palette maps, imported LODs and shader. Minimal scene and preference binding only. All motion, decisions, randomization and per-frame animation belong to C++ |
| `app/tests/test_native_balloon.gd` and `tools/scenery/check_balloon.py` | Check actual registered class, scene teardown, native sampling against the environment oracle, image projection and camera paths |

**Native interface sketch.** Names below are proposed. The adapter validates Godot values once, uses a typed input for the hot path and never retains an engine-owned array beyond its valid lifetime.

```cpp
struct AirSample { double n, e, down, rho, kelvin; };
struct Pose { double n, e, down, yaw, tiltN, tiltE, glow, coverage; unsigned skin; };
struct Pair { Pose slots[2]; unsigned count; };
class BalloonDirector {
public:
    bool configure(const FieldSpec&, const WeatherSnapshot&, uint64_t seed);
    void reset(uint64_t tick);
    void accepted(uint64_t tick, const CommittedWeatherView&);
    Pair present(uint64_t tick, double fraction) const;
    void shutdown();
};
```

1. **At admission**, verify the loaded class, methods, profile revision and native receipt. If unavailable, disable only this effect and expose a diagnostic. Bind typed handles after staged publication. Cancel and unbind before a field swap. Avoid node-tree searches and script dictionaries per step.
2. **At activation tick k₀**, initialize the two render poses identically and take a sample for the next interval. Decide burner state at relative ticks 0, 24, 48 and so on, before advancing the interval that follows. For a reset at tick 17 the first updates are at 29 and 41, with decisions at 17 and 41. Every 12 accepted 240 Hz ticks, integrate from the cached start sample, publish the candidate only when finite, then sample the new point at that exact endpoint. Every second balloon step gives the 10 Hz decision cadence. For legacy temporal turbulence keep the original 1/240 s interval when calling the provider, even though the visual integrator advances by 0.05 s. A compact read-only endpoint can replace a full auxiliary copy after parity testing. Never pull missed intervals out of the latest turbulence buffer.
3. **At render**, interpolate the last two accepted 20 Hz poses with the current substep fraction, accepting one visual interval of delay. Align flame, coverage and suspension to the same presentation instant. Never blend different slot generations. Skip uploads on pause. Cull draws independently of motion. No allocation, weather query, PRNG draw or clock advancement in `present`. Exclude the visual root from any second automatic interpolation pass. Seed previous and current with the same pose after a generation change.
4. **At discontinuities**, ignore duplicate callbacks and reseed deterministically on an actual reset or seek using the accepted identity and tick. For a live weather edit, swap the validated binding at its accepted tick and refresh the forecast, equilibrium and samples. Split a straddling step at that tick without advancing the control timer twice. Preserve positions, velocities, temperature, skin and transfer progress wherever the new constraints allow. Preserve the old view on a rejected restore. If physics restores but visual publication fails, clear the stale balloon. Version one promises repeatability from a common start with the same inputs and binary. Seeking without saved history may change the picture. Exact visual seeking would require a separately versioned, validated ancillary record for both slots, filters, pending samples and seed counters.
5. **At disable or exit**, disconnect signals, drop references and hide immediately when paused. Test 100 toggles and 20 landscape changes. With the feature off, create no per-field balloon pool, material instances, polling or callbacks. Disconnect before releasing the adapter and use weak or validated runtime handles where ownership would otherwise form a cycle. Follow the [C++ extension lifecycle](https://docs.godotengine.org/en/4.8/tutorials/scripting/cpp/gdextension_cpp_example.html) and [reference-counting contract](https://docs.godotengine.org/en/4.8/classes/class_refcounted.html).

## 5. Rendering and cost

Select by projected diameter in internal render pixels, using actual camera projection and depth. For a centered perspective view, `d_px ≈ H_px D/(2 z tan(FOV_y/2))`. Both the 36 px centered and 40 px off-axis Club views land in Far. At the same centered range a 20.7° vertical lens gives about 91 px and a 9° lens about 211 px. This is why distance alone selects the wrong detail during zoom.

| Initial threshold | Representation | What survives |
| --- | --- | --- |
| Below 5 px | Suppress subpixel clutter in haze | Continue state while admitted |
| 5–63 px | Far | One opaque batch, broad panel colors, dark basket and skirt. Remove shimmering cables |
| 64–191 px | Mid | Coarse rig, four poles, two burner masses, reduced basket, emission mask |
| 192 px or more | Close | Woven surface, real openings, detailed burner, rigging and interior |

Use ±15% hysteresis, a single primary-camera decision for the frame and a conservative moving AABB including burner and suspended basket. No geometry crossfade during a transfer. Allocate the one detailed slot by projected size with hysteresis, regardless of age. Cap the smaller balloon at Far. A chase camera may approach the incoming basket first. Low defaults to disabled until measured, with manual Far available. Medium caps at Mid, High and Extreme allow Close. Preserve manual preferences. In close inspection a low tier still has a three-dimensional empty basket.

- **Shadow and reflection work.** Set shadow casting off in the first implementation and add `Balloons` to the [static ray-tracing exclusion](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/render/ray_tracing/static_casters.gd#L41-L45). The [planar lake camera](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/render/lake/lake_planar_reflection.gd#L89-L92) may otherwise render it again. Exclude it on every tier initially. Measure a Far-only reflection before enabling it on High. A later soft projected shadow must follow sun direction, fade at grazing sun and never darken the flight line enough to hide the RC plane.
- **Source accounting.** Unknown children share the [8,000-triangle other allowance](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/tests/scene_source_budget.gd#L12-L55). Add an explicit balloon bucket and count the actual subtree, including both slots and resident LODs. Check any native draw path with separate submission counters. Retain all existing allowances. Budget against the whole scene.
- **Proposed targets, pending measurement.** Steady Far ≤1 main-view draw, transition ≤2 Far draws, Close plus a Far successor ≤5. Aim for ≤4 MiB extra resident render resources, ≤0.05 ms added CPU p95 and ≤0.10 ms GPU p95 in the ordinary pilot view, with no recurring heap allocation. Measure first-use shader and resource stalls separately. These are working targets. Tighten or revise them using measured variance and owner review.
- **Experiment.** Five alternating pairs on the same candidate binary, identical flight tape, enabled scenery, wind, seed, camera, weather, resolution and backend. Warm up 30 s and sample a full 628 s pass plus 60 s. Collect CPU/GPU frame p50/p95/p99, counts, frame misses, VRAM, memory and loading time. Test 1080p first on Windows RTX 3090 and Linux Intel integrated graphics, and the M1 at native Retina pixels. Record internal, drawable and output sizes separately. Repeat with chase and ultrawide views during transfer because the reference camera misses both slots then. Report the actual render path and uncertainty. A change below noise remains unresolved. [The historical 720p harness](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/tools/scenery/README.md#L14-L30) cannot qualify the current build.

### Make the same scene work on each renderer

1. **Own the thresholds.** Initialize from the table, then keep the current LOD between the low and high thresholds. At the 64 px boundary, promote at 73.6 px and demote at 54.4 px. At 192 px, use 220.8 and 163.2 px. Apply the same policy at 5 px. Allow immediate reclassification across multiple bands after a camera cut. For off-axis or near-plane cases use a conservative clipped bound of the hull and a separate swept bound for the basket. If the eye is inside the volume, do not divide by a small depth. Apply the camera penetration policy. Godot 4.8 documents a fallback without fade or hysteresis for the requested fade modes on Mobile and Compatibility [R25].
2. **Keep the shared material simple.** Where supported, use one fixed per-instance vector such as `instance uniform vec4 balloon_fx : instance_index(0);` after reserving a free slot across every surface. Pack tile index, coverage, glow and a spare. Prebind the atlas as a shared texture. Verify both balloons can show different colors and burner states in one frame. On an unsupported binding, preallocate one material per visible slot sharing the textures. Never clone materials per frame.
3. **Test the transfer as its own render path.** Use an opaque steady state. For partial coverage test a deterministic object-anchored cutout with a bounded hash footprint. At zero, skip the draw. At full coverage, use the normal opaque path. Avoid screen or depth reads and continuous alpha blending. Inspect the draw lists and depth buffer in every backend. Distinct world positions do not share pixels, so complementary scalar weights cannot guarantee constant picture brightness. If cutouts sparkle during zoom or look poor without temporal AA, move handoffs into verified occlusion or haze, or disable that route. Keep the flight clock unchanged.
4. **Exclude secondary work explicitly.** Audit the scene's layer assignments. Reserve a single public bit, remove the default bit from every balloon mesh and enable the new bit only for valid primary views. Compose the lake mask after the lake camera copies the main mask on each refresh. Disable GI participation and shadow casting separately. Assert zero balloon submissions to the lake with reflection support off. If a high-tier experiment warrants it, use one Far proxy sharing the primary pose and a mutually exclusive reflection bit. Never simulate twice.
5. **Prepare only what the tier can display.** Warm the actual mesh, material and transfer variants during loading. On Compatibility verify a genuine draw in a loading view. On rendering-device backends record pipeline counters before and after first entry, first transfer, camera zoom, graphics changes and return to the field. Record each viewport independently. Viewport frame timings use ms. Device capture times use µs on CPU and ns on GPU. Pair delayed results to the frame that issued them. Unavailable or unsupported timing is unknown. Require an independent capture when counters are missing.

A concrete first benchmark uses a fixed approach through 48, 60, 68, 76, 60 and 52 px. The expected sequence starting in Far is Far, Far, Far, Mid, Mid, Far. Repeat with two active slots, a changing internal resolution and a reflected camera. Only the primary size should drive the decision. Save the color and depth frames around a transition.

## 6. Delivery sequence

These are proposed SC work items. Keep them in one focused specification under the [scenery track](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/docs/TRACKS.md#L62-L71) if adopted. Keep the feature opt-in until the flight-line review.

| Step | Implementation slices, in order | Exit evidence |
| --- | --- | --- |
| **SC-BAL-00 · Baseline** | 00a freeze field, wind, seed and camera manifests. 00b record pilot, east, west, close FPV and long-lens views with normal scenery. 00c identify conservative terrain and obstacle bounds | Matched baselines, field eligibility test, corridor clearance map, confirmed actual native backend. Block any unknown corridor |
| **SC-BAL-01 · One honest pass** | 01a implement core, tick ownership and weather binding. 01b draw one neutral 16.3 m shell and suspended box in Club. 01c wire explicit Off, reset, pause, restore and cleanup | Verify sign, size, heat response, v5 refusal and identical vehicle traces. **First reviewable build.** Reject distracting placement before building detailed art |
| **SC-BAL-02 · Continuity** | 02a implement entry scoring and two slots. 02b cover calm, shear, thermal and wind changes. 02c add per-pass IDs, diagnostic overlay and fixed-seed capture | Two-hour repeatable soak. No in-place reversals without wind, no visible teleport, no drift from rest in calm air and no memory growth. Inspect 16∶9, 21∶9, 32∶9, incoming-slot chase and abrupt zoom |
| **SC-BAL-03 · Art** | 03a bake three meshes and anchor checks. 03b finish the empty basket, rig and burner. 03c bake six maps and test sun, backlight and dusk | Single asset pipeline, six daytime and six dusk views, underside, top and side detail, matched LOD transitions. Remove unresolved third-party inputs |
| **SC-BAL-04 · Controls and cost** | 04a add proposed `--scenery_balloon=off\|auto\|on`, `--balloon_seed` and `--balloon_skin` controls. 04b offer Auto, On, Off and Random or fixed skin. 04c measure tiers, lake and RT | Settings persist and cancel cleanly. Verify package resources, tier caps, no additional shadow draws and no disabled work. Share per-device results |
| **SC-BAL-05 · Acceptance** | 05a fly Gate 2 maneuvers. 05b pair on/off projections and review aircraft readability. 05c expand to other vehicle sessions and Green Paradise only after host checks | Owner accepts moving views. Enable Auto only on qualified routes and settings. Keep rollback switch. Prepare native artifacts and identity evidence for each supported OS |

**Preference precedence.** A global scenery opt-out, absent extension, unqualified site or invalid air always disables the effect. Otherwise use CLI override, environment setting, saved choice, then tier default. On can override a conservative tier default within its cap. Keep reference captures, scripted tests, Home, Workshop and panorama sites off until they receive their own fixtures. Never change collision setup to implement a balloon preference.

### Order of experiments within the milestones

- **00d · Record two weather fixtures.** Pin the ordinary Club profile and a separate synthetic opposing layer. Save accepted tick, session identity, wind probes at both heights, sampled density, camera matrices and terrain coverage. The synthetic run must never silently edit a player's weather.
- **01d · Pass a visual test before detailing the basket.** Track a small RC trainer in normal light, at low sun and against the brightest skin. Repeat with a fast jet and a dark silhouette. Reject any route that regularly hides small bank changes. Use the same sticks and camera tape for paired captures.
- **02d · Ship the simpler path first.** Prove the two-slot handoff in one-way wind and the still-air behavior independently. Keep the return planner disabled behind a development option. It must pass the six counterexamples, the full grid and tests with a genuinely changing wind field before promotion. Run a separate unseen set with rotated routes, altitude-varying crosswind, gust onset, weather changes and a time-varying thermal. Compare coarse predictions to the 20 Hz reference. Any predicted clear path that intersects an expanded boundary blocks promotion. If necessary, increase the uncertainty allowance or shorten the time between decisions.
- **03d · Review at two distances.** Look first at the pilot's 36 px silhouette and a distant pulse, then fly past the basket. Approve one finish before baking the other five. Require a top view with an empty center, an underside with runners, and no loose attachments through the swing range.
- **04d · Verify costs and degradation.** Track the main view and the lake separately. Remove optional cloth lighting, distant audio and reflected geometry before reducing the primary silhouette. Disable only the affected route or tier when its handoff is unreliable. Do not move the balloon to hide a slow frame.
- **05d · Document the decision.** Ship a manifest of approved scene, renderer, tier, wind mode and asset revision. Keep one-way passes available if returns fail review. Recheck weather and renderer contracts against the implementation commit before merging.

### Stop conditions and rollback

- First cut reflection, optional sound and close weave if a budget fails. Then raise the pixel size required for expensive levels. Disable Auto on the affected device if the measured regression persists. Never lower flight physics frequency.
- If the balloon competes with the player, move corridors outward or change skin contrast. Review at low sun and with the smallest fleet silhouette. A camera-facing billboard, an abrupt fade next to the player or a scripted U-turn fails review.
- Preserve a kill switch that disconnects the component completely. An extension change requires rebuilt qualification receipts even if the feature is Off. [Native identity](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/sim/native_stage.gd#L282-L296) includes a binary hash. Compare toggles on the same candidate. Keep prior recordings tied to their matching backend.

## 7. Acceptance matrix

| Case | Evidence required before enabling Auto |
| --- | --- |
| Geometry, materials and animation | Independent volume and dimensions, aligned 0/360° panel seam and all cable endpoints. Inspect openings, feet, floor, straps, burner and crown in shadows and strong backlight. One synchronized flame event per pulse |
| Steady wind FROM 090° and 270° | From wind-matched initial velocity, a 60 s, 1.5 m/s test translates 90 m west and east respectively. Horizontal error under 1 cm for the ideal uniform fixture. No angle flip at calm |
| Height and shear | Compare air and wind with the environment oracle at the exact point and tick. [The stock shear layer](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/physics/wind_spatial_presets.gd#L106-L114) spans only 34–50 m. A 105 m pass must show no steering from it. Add a separately validated high-layer fixture to prove a real turn |
| Paired thermal | At the [practice cell](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/physics/wind_spatial_presets.gd#L136-L154) compare center, surrounding sink and outside support. Check thermal-on and thermal-off traces. No injected updraft over the showcase lane. Check strongest allowed excursions |
| Pause, reset and render cadence | Run the same accepted tape at 30, 60, 120 and irregular render rates. Match pose state, heater edges, pass IDs and seed sequence at common ticks on one build. Cover 1,023.95–1,024.05 s, skipped ticks, replay refusal, successful restore, interrupted field build and stale scene removal |
| Safety of presentation state | Toggle only `scenery_balloon`. Require identical aircraft state, flight rows, RNG, weather auxiliary state and collision identity. [The global scenery toggle](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/tests/test_scenery_trace.gd#L35-L58) intentionally changes Club collision identity, so it would confound this test |
| Projection and visibility | At the named starting pose accept center within 3 px of (1503,335) and width within 2 px of 40 at 1080p. Repeat at E 0 with a target width of 36 px. Use a segmentation pass or isolated mask. Check smooth movement, LOD shimmer, giant foreground intersections, hard cuts, distant overlap and accidental camouflage in moving captures |
| Stress and failure | Invalid seed, unknown skin, corrupt profile, missing mesh, unsupported binary, sample NaN, out-of-bounds epoch, new weather, headless launch, 100 toggles. Fail locally, throttle diagnostics and preserve play. [Some existing native tests skip with exit 0](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/tests/test_native_shadow_parts.gd#L24-L29). Require proof of real calls and nonzero sample counts |
| Long run and packaging | Log `tick, generation, pass_id, skin, position_ned, wind_ned, rho, T, goal, pulse, clearance, coverage, LOD, reason`. Retain first divergent tick and short before/after clips. Compare scene cold start, p95/p99, memory and close-up shader compilation on each device |
| Return and lateral drift | Reproduce the six preset cases in §2. Check first exit, sign reversal and hull clearance independently. Reserve the 32 s handoff before any edge. Inject a weather edit at the start of a climb, at reversal and mid-transfer. Never let the two-slot cap break |
| Wind as a visual clue | Locked camera at first light, windsock and balloon in view. Compare one uniform profile and one validated directional shear profile. Verify the high wind against the sampler. No invented shear, canned wobble or pilot-facing turn |
| Readability across skins | Record all six skins in front light, backlight and dusk at fixed exposure. Fly identical bank reversals across sky, seam, broad light panel, dark panel and burner pulse. Randomize enabled/disabled clips. Record incorrect left/right calls and time to reacquire the aircraft. For any repeatable loss of attitude, change contrast or placement and repeat before enabling Auto |
| Rendering independence | Confirm the Far ↔ Mid sequence in §5, no double interpolation, no steady transparent draw, independent skin and glow per slot, zero lake submissions when excluded, and no added static shadow casters. Inspect first-use frame time on each available backend and retain a capture for every failing transition |

Use the [bird capture and bench workflow](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/tools/scenery/README.md#L13-L17) as a template for predicted position, on/off masks and repeated runs. Keep the new test output distinct. A matching picture cannot establish replay invariance or acceptable GPU cost.

## 8. Reproduce the numerical checks

The included source has no third-party dependency for the default build. Run from its directory on Linux with a C++17 compiler.

```sh
g++ -std=c++17 -O2 -Wall -Wextra -pedantic -Werror BalloonLab.cpp -o balloon-lab
./balloon-lab
./balloon-lab --csv > balloon.csv
```

For the additional OpenRC check, set `OPENRC` to a checkout of the review baseline. The following build uses `nk_math.hpp`, `nk_weather.hpp` and `nk_spatial_weather.hpp` from that checkout. Use a toolchain supported by the native math header.

```sh
g++ -std=c++17 -O2 -Wall -Wextra -pedantic -Werror -ffp-contract=off \
    -DWITH_OPENRC -I"$OPENRC/research/native-kernel/src" \
    BalloonLab.cpp -o balloon-openrc
./balloon-openrc
./balloon-openrc --box > opposite-layers.csv
./balloon-openrc --sweep > sweep.csv
```

### Observed in the design lab

Linux x86-64, GCC 14.2. The standalone test uses constant ambient air within each case. Its 480 s demonstration slews the requested height from 105 to 130 m and back through a synthetic layer. Upward air peaks at 1.1 m/s in a finite 185–215 s event. The chart keeps every fifth sample from the 20 Hz CSV.

| Test | Measured result | Design consequence |
| --- | --- | --- |
| 30 min still air, 1.225 kg/m³, 288.15 K | Zero horizontal drift, −1.32 to +1.14 m vertical error, 57 pulses | Calm can remain visually active |
| 30 min still air, 0.93 kg/m³, 300 K | −2.95 to 0 m error, 81 pulses | Ambient density changes heater demand |
| One 4 s pulse at equilibrium | +0.14 m at 4 s, +1.61 m at 10 s | Decouple immediate glow from the gradual rise |
| 4 m/s eastward wind from rest | 3.800 m/s east after 300 s, monotonic approach | Initialize a balloon already aloft with the wind to avoid a lengthy acceleration |
| 480 s synthetic flight | 15 burns, 134.40 m peak at 230.45 s, final height 105.59 m | Peak occurs after the updraft. At 215 s the paired difference was +2.82 m |
| Time resolution | Maximum 3D distance from the 40 Hz run at common 0.1 s samples was 0.908 m at 10 Hz and 0.205 m at 20 Hz | Start at 20 Hz. The 40 Hz run is a comparison, not ground truth |
| Repeatability and invalid inputs | Duplicate 20 Hz state matched at each 0.1 s check. Six invalid-input cases were rejected | Continue with real host rollback and cross-platform checks |
| OpenRC uniform sampler | From E +245 m to E −655 m over 600 s, N fixed at 520 m | Direction convention verified in a free drift check with no route recycling |
| Opposing layers, 3,600 s | Six wind-driven reversals. East extrema −374.32 and +305.00 m. The 1 Hz export shows velocity sign changes near 439, 1,031, 1,609, 2,187, 2,765 and 3,344 s | Allow the same balloon to return only after forecasting the turn. Use the handoff in sustained one-way wind |
| OpenRC spatial sampler | Prepared coefficients modeled on the practice thermal gave 1.2 m/s up on axis at t = 195 s and 100 m height, zero at N 520. Peak height difference from a 400 s moving on-axis start vs thermal disabled was +11.14 m | A reserve based only on the 2.82 m synthetic result would be inadequate. Height 201 m and epoch beyond the 86,400 s horizon were both refused |

The optional checks construct profiles and a cell directly in C++ and use the native numerical samplers. They bypass configuration validation, GDExtension, session timing, imported assets and the production renderer. The diagrams display rounded output, with 1 Hz samples in the one-hour route. The test establishes numerical behavior for these inputs. In-game pacing, actual visibility, flight-log parity, device performance and pilot acceptance remain open.

### Sensitivity grid and independent checks

Run `--sweep` once with the OpenRC headers. Read its CSV as a factorial experiment. Each of the four models changes at most one assumption. Within each model there are two trigger distances, three air states, five northward speeds and five wind increments. Each case runs 3,600 s at 20 Hz, totaling **43.2 million motion steps** across the grid.

- The lower wind is −1.50 m/s east. `layer_delta_e_mps` is the increment, so subtract 1.50 to obtain the upper eastward speed at 140 m. The five upper speeds are 0, +0.30, +0.75, +1.50 and +2.25 m/s. The common northward speeds are −0.10, −0.03, 0, +0.03 and +0.10 m/s. The height of maximum increment is 140 m with 26 m half-thickness.
- The synthetic air pairs in kg/m³ and K are (1.225, 288.15), (0.93, 300) and (1.30, 275). The two thresholds are E ±145 and ±55 m. Each run starts matched to the lower wind. For this grid only, the transition into free air spans 70–90 m. For `--box` it spans 80–100 m. This prevents the lowest of three weather probes from entering a different wind regime. The test asserts the lowest centroid stays above 95 m and checks `N_end = 520 + 3600 U_N`.
- Count an east–west reversal once the opposite velocity exceeds 0.05 m/s. A case continues after the first exit to expose misleading turn counts. `first_exit_s = −1` means the center stayed inside at all sampled times. `qualified` combines containment and at least four turns. It is a test label. Production additionally needs swept geometry and a viable exit. It has no minimum turn count.

| Variant | E ±145 m, contained / both | E ±55 m, contained / both | Out of 75 cases in each column |
| --- | --- | --- | --- |
| `base` | 27 / 27 | 36 / 27 | Original point sampler and heat model |
| `three_heights` | 24 / 24 | 36 / 27 | Use the weighted mean of the three wind samples |
| `sink_drag` | 27 / 27 | 36 / 27 | Increase vertical drag coefficient from 0.50 to 0.90 on downward slip |
| `heat_fit` | 33 / 27 | 36 / 27 | Apply the alternate thermal pair in §3 |
| **Totals per 300** | **111 / 105** | **144 / 108** | **255 centers inside, 213 with four or more turns** |

Across the whole grid the centroid ranged from 101.34 to 148.36 m in height. An earlier request gave 33 more contained centers but only three more runs satisfying both criteria. A field designer should evaluate time in view, clearance and distraction separately. The experiment did not simulate the proposed predictive director or handoff policy.

**Regression checks.** The standalone 480 s export and the optional 3,600 s trace matched the first version byte for byte. The optimized optional build and a build with AddressSanitizer and UndefinedBehaviorSanitizer produced identical sensitivity CSVs on this Linux host. No sanitizer diagnostics were observed in these runs. Leak detection was disabled. This does not cover native object lifetimes inside the game.

```sh
g++ -std=c++17 -O1 -g -no-pie -ffp-contract=off -DWITH_OPENRC \
    -I"$OPENRC/research/native-kernel/src" -fsanitize=address,undefined \
    -fno-omit-frame-pointer BalloonLab.cpp -o balloon-check
ASAN_OPTIONS=detect_leaks=0 ./balloon-check
ASAN_OPTIONS=detect_leaks=0 ./balloon-check --sweep > checked.csv
cmp sweep.csv checked.csv
```

The HTML embeds the trace data and all 600 outcomes, rounded for display. Its model view is a drawn design study. A scripted Canvas test exercised all six skins, the two route modes, the three views, the day/dusk switch and the 600 result selections. It used Node and Skia with a simulated DOM. Verify layout, keyboard focus, touch input and playback in a full browser before using it for a presentation.

## 9. Original reference decisions

| Source | What to take into implementation |
| --- | --- |
| [FAA chapter 7](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/Balloon_Flying_Handbook_FAA-H-8083-11B/bfh_chapter_7.pdf) and PolyU [heat](https://www.polyu.edu.hk/aae/AAEVirtualLab/modules/hot-air-balloon/burner.html), [vertical motion](https://www.polyu.edu.hk/aae/AAEVirtualLab/modules/hot-air-balloon/vertical.html) and [wind](https://www.polyu.edu.hk/aae/AAEVirtualLab/modules/hot-air-balloon/wind.html) | Separate burner timing, delayed altitude response, ambient flow and air-relative drag. Treat examples as educational references |
| [JSBSim FGGasCell.cpp](https://github.com/JSBSim-Team/jsbsim/blob/7a99f438711842fc86231ab6e3be37e184359b73/src/models/FGGasCell.cpp#L254-L362) | Keep gross displaced-air buoyancy separate from gas mass. This is a different gas-cell model using imperial units. Implement the open-mouth approximation directly in SI |
| [FlightGear BalloonSim.cpp](https://github.com/FlightGear/flightgear/blob/807e406dd3bceca816942490a999970e157dbcfa/src/FDM/SP/BalloonSim.cpp#L166-L210) | In the linked revision the air mass is a placeholder and additions of lift and friction are commented out. Do not port this function as a working reference |
| [VTK Bottle](https://examples.vtk.org/site/Cxx/Modelling/Bottle/) and [Spring](https://examples.vtk.org/site/Cxx/Modelling/Spring/) · [meshoptimizer](https://github.com/zeux/meshoptimizer#permissive-simplification) | Use rotational profiles and a short helical sweep for close burner coils. Preserve UV boundaries when simplifying fittings. No new runtime dependency is needed |
| [Flight Simulator burner effects](https://docs.flightsimulator.com/msfs2024/retail/content-configuration/models/modelbehaviors/usingbehaviours/vfx/visual-effects-templates/) | Couple an effect to heater state and a defined attachment point. Build original shader, sound and mesh assets |
| [Innerscene CC0 alternative](https://www.innerscene.com/tools/library/3d-parts/hot-air-balloon-627cc432) | The listing describes a 17.7 MB GLB with 16 gores and a 24.1 m overall height. Its proportions differ. Use only for comparison unless a separate asset review verifies the downloaded mesh, materials, scale, terms and hash. No part of that asset is included |

## 10. Research decisions for revision 2

The review used seven batches of six web searches, followed by inspection of source code, papers, design sheets and manuals. Three independent research agents worked on dynamics, art and native integration. The 42-query count excludes their additional searches, follow-up page opens and searches within pages. The 30 decisions below group overlapping evidence by the work it changes. The decisions are design proposals unless a lab result is identified.

### R01–R06 · Motion, heat and evidence

| ID | Research | Effect on the plan and how to check it |
| --- | --- | --- |
| R01 | [Lladó Gambín, UC thesis, pp. 49–53](https://escholarship.org/content/qt68j7s6j5/qt68j7s6j5.pdf#page=53) | Use transient cooling and heating rates as two independent challenges. §3 reports the original and fitted responses. Retain an independent flight for validation |
| R02 | [Daidzic, vertical performance](https://journals.vilniustech.lt/index.php/Aviation/article/view/15330) · [coefficient discussion](https://journals.vilniustech.lt/index.php/Aviation/article/download/15330/10659/54951#page=8) | Ascent and descent can have different drag. The lab tries 0.90 on downward slip and 0.50 otherwise. These are trial coefficients from another configuration. Keep 0.50 as baseline |
| R03 | [Daidzic, transient horizontal motion](https://doi.org/10.3846/aviation.2022.16621) | Quadratic drag has a long tail. Check the analytic half-time and 90% approach against the integrator. Preserve residual velocity when the air changes |
| R04 | [KNMI, boundary-layer wind from balloon tracks](https://www.knmi.nl/kennis-en-datacentrum/publicatie/observing-boundary-layer-winds-from-hot-air-balloon-flights) | Compare displacement over quiet windows to integrated wind. At a layer crossing display both wind and velocity vectors in the debug overlay to reveal lag |
| R05 | [Ellenrieder, flight validation, abstract](https://journals.sagepub.com/doi/abs/10.1243/0954410991532846) | Flight data can discriminate between vertical models. Separate parameter fitting from a held-out check of height, climb speed, pulse response and settling |
| R06 | [NASA, target detection and contrast](https://ntrs.nasa.gov/citations/20250005652) | Use the role of contrast and clutter as motivation for pilot testing. Pair moving clips at identical aircraft size and ask which wing is low. Aviation detection thresholds do not define a game acceptance score |

### R07–R12 · Keeping life in the landscape

The high-altitude studies in this group provide guidance about wind geometry, reachable layers and evaluation. Their hardware, flight levels, power budgets and performance figures do not transfer to a small hot-air balloon over an RC field.

| ID | Research | Effect on the plan and how to check it |
| --- | --- | --- |
| R07 | [Seasonal and geographic viability of high-altitude balloon navigation](https://pmc.ncbi.nlm.nih.gov/articles/PMC11413015/) | Two opposing winds cannot correct arbitrary sideways drift. Introduce the vector test, track crosswind separately and run the ±0.10 m/s cases in §2 |
| R08 | [Born and Schwager, Riding the Uncertain Wind](https://www.rdborn.me/s/born-schwager-riding-uncertain-wind.pdf) | Include transit time to a layer and wind uncertainty. Compare the two trigger distances and require enough time to complete a handoff |
| R09 | [Bellemare et al., autonomous navigation, abstract](https://pubmed.ncbi.nlm.nih.gov/33268863/) | Separate time inside a region from the count of turns. Track visible time as a further independent outcome. A handful of candidate altitude profiles is enough for the first implementation |
| R10 | [Google Balloon Learning Environment](https://github.com/google/balloon-learning-environment) · [environment description](https://github.com/google/balloon-learning-environment/blob/master/docs/environment.rst) | Give the director a forecast and give the evaluator the realized wind. Replay the same weather and initial state against all policies. Test a forecast error without leaking future random events |
| R11 | [APMonitor, predictive balloon control and code](https://apmonitor.com/pdc/index.php/Main/HotAirBalloonPredictiveControl) | Try hold, climb and descend with explicit input limits. Only the burner controller acts on the motion. Keep the route layer free of position commands and heavy optimizers |
| R12 | [Random123, counter-based C++ examples](https://github.com/DEShawResearch/random123) | Index decisions by field, seed, generation, pass and purpose. Add an extra cosmetic choice in a test build and prove the lane and flight trace stay unchanged. An independent keyed draw avoids a new dependency |

### R13–R18 · Silhouette, basket and light

| ID | Research | Effect on the plan and how to check it |
| --- | --- | --- |
| R13 | [Cameron manual, basket §6.5](https://www.cameronballoons.co.uk/c/download/Hot-Air-Balloon-Flight-Manual-Amendment-18.pdf#page=74) · [crown detail](https://www.cameronballoons.co.uk/c/download/Hot-Air-Balloon-Flight-Manual-Amendment-18.pdf#page=21) | Route hoses inside padded uprights and include rawhide, step openings and underfloor suspension details. Show the crown vent seated in normal flight. Check a slow orbit from above and underneath |
| R14 | [Ultramagic flight manual, envelope components](https://ultramagic.com/openfiles/Manuals04/MV04ar30.pdf#page=76) | Keep the heat skirt and optional scoop distinct. Test whether a small, slip-driven movement is visible in the close LOD. Remove it if it intersects the burner or reads as a flag |
| R15 | [Kubíček BB22XR](https://kubicekballoons.com/en/leisure-balloon-envelope-bb22xr/) · [XR layout](https://kubicekballoons.com/runtime/cache/files/original/g/gds-bb22xr-20240422200247.pdf) | This alternative has the same 2,200 m³ volume and a markedly different 14.6 × 21.0 m profile. Treat it as a possible future shape requiring its own projected area, mesh, panel layout and clearances. Keep all six initial skins on the Z profile |
| R16 | [Albuquerque Dawn Patrol](https://www.balloonfiesta.com/experience-the-fiesta/dawn-patrol/) · [Balloon Glows](https://www.balloonfiesta.com/experience-the-fiesta/balloon-glows/) | Borrow the dawn wind cue and the contrast of a lit throat. A night glow is a ground event. Review a short airborne pulse against a dark horizon and preserve the normal burner schedule |
| R17 | [Filament, cloth shading](https://google.github.io/filament/main/filament.html) | Compare a small normalized backlight term with the existing cloth look. Use matched exposure and profile its cost on integrated graphics. Keep the shell opaque |
| R18 | [Poly Haven wicker study](https://polyhaven.com/a/wicker_basket_02) · [Cappadocian Balloons, example scene](https://github.com/matei-birleanu/Cappadocian-Balloons) | Study weave scale, rim variation, visual depth and shared basket design. Author an original flight basket and use OpenRC wind. Do not import a prop, texture or scripted circular route from the examples |

### R19–R24 · Small objects and transition quality

| ID | Research | Effect on the plan and how to check it |
| --- | --- | --- |
| R19 | [Mara and McGuire, clipped projected bounds](https://jcgt.org/published/0002/02/05/) | Use conservative projected bounds off axis and near the eye. Run a rapid zoom and fly through the near plane. Assert finite bounds and no skipped visible frame |
| R20 | [PBRT, image textures and footprint filtering](https://www.pbr-book.org/4ed/Textures_and_Materials/Image_Texture) | Precompute mip levels for wicker and seams. Inspect oblique views during yaw. When a strand becomes subpixel, preserve the average tone and remove the high-frequency normal response |
| R21 | [Castaño, coverage-aware mipmaps](https://the-witness.net/news/2010/09/computing-alpha-mipmaps/) | If a Mid rigging card is attempted, compare the alpha-tested area across mip levels. Prefer geometry up close and omit far wires if coverage compensation introduces sparkles |
| R22 | [Wyman and McGuire, hashed alpha testing](https://research.nvidia.com/publication/2017-02_hashed-alpha-testing) | Evaluate stable, scale-aware cutouts for distant transfer. Measure visible coverage at 0, 25, 50, 75 and 100% on a flat test patch, then inspect the two moving silhouettes |
| R23 | [NVIDIA, spatiotemporal blue noise](https://research.nvidia.com/publication/2021-12_scalar-spatiotemporal-blue-noise-masks) | Reserve temporal masks for an experiment on an already temporal backend. Test fast panning and a paused camera. Keep a stable non-temporal baseline and avoid a new texture requirement |
| R24 | [Godot 4.8, spatial shaders](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html) · [Forward+](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/forward_clustered/scene_shader_forward_clustered.cpp#L254-L260) · [Mobile](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/forward_mobile/scene_shader_forward_mobile.cpp#L262-L269) · [GLES3](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/rasterizer_scene_gles3.cpp#L237-L258) | Inspect pass classification for ordinary alpha, cutouts and framebuffer reads on the actual backend. The intended opaque and transfer variants need draw evidence. A visually similar still can conceal a transparent draw or extra depth work |

### R25–R30 · Engine contracts and measurement

| ID | Research | Effect on the plan and how to check it |
| --- | --- | --- |
| R25 | [GeometryInstance3D fade modes](https://docs.godotengine.org/en/4.8/classes/class_geometryinstance3d.html) | Give C++ ownership of projected-size hysteresis and the handoff clock. Reproduce promotion and demotion with a camera zoom on each supported renderer |
| R26 | [Shading language, per-instance uniforms](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/shading_language.html#per-instance-uniforms) | Keep textures on the shared material and small scalar values in a reserved instance slot. Validate matching name, type and index across surfaces. Render two skins together with independent glow |
| R27 | [Reducing pipeline stutter](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html) | Precompile eligible variants on modern backends and exercise an in-view loading draw on Compatibility if supported. Record first-ever transfer and zoom, including cold-cache frame times |
| R28 | [Camera cull masks](https://docs.godotengine.org/en/4.8/classes/class_camera3d.html#class-camera3d-property-cull-mask) · [OpenRC lake mask](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/render/lake/lake_planar_reflection.gd#L89-L92) | Keep balloon meshes off the default layer. Reapply reflection exclusion when masks are inherited. Check GI and shadows independently. Verify zero lake draws with the option off |
| R29 | [RenderingServer](https://docs.godotengine.org/en/4.8/classes/class_renderingserver.html) · [RenderingDevice](https://docs.godotengine.org/en/4.8/classes/class_renderingdevice.html) | Enable per-viewport measurement, retain the issuing frame and normalize all counters to milliseconds. Separate rendering from C++ simulation time and profile both slots together |
| R30 | [AudioStreamPlayer3D](https://docs.godotengine.org/en/4.8/classes/class_audiostreamplayer3d.html) · [OpenRC propagation code](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/research/native-kernel/src/nk_kernel.cpp#L2737-L2745) | Check the route to the listener before adding a sound. Test a pulse near and far for duplicate delay and cancel stale events after a restore. Leave the feature silent if no reliable low-cost audio path exists |

**Reuse and licensing.** The supplied C++ and diagrams were written for this study. The listed examples provide algorithms, comparisons and visual references. No third-party mesh, shader, fabric map, photograph or learning framework is included. If production later imports an asset or code, record its revision, source, license and redistribution requirements in the asset manifest first.

### Search record

The queries below record the discovery process. The decision tables identify which evidence informed the design. Search wording includes exploratory terms that did not lead to a recommendation.

<details>
<summary>Round 1 · Thermodynamics, estimation and navigation</summary>

1. `hot air balloon performance dynamic model experimental drag heat transfer convection radiation measured flight ALEKSANDER`
2. `hot air balloon trajectory planning altitude control balloon station keeping wind layers navigation reinforcement learning nature Loon code`
3. `hot air balloon heating modeling identification real flights wind drag mass control University hotairballoon paper dynamic model`
4. `hot air balloon simulation python github open source envelope controls drag matlab numerical model control equations APMonitor`
5. `balloon navigation guidance research github balloon learning environment wind uncertainty ambient planning reproducible forecast errors`
6. `weather hot air balloon wind shear shape distortion safety wind shear FAA balloon envelope fabric pressure wind evidence handbook`

</details>

<details>
<summary>Round 2 · Construction, color and material references</summary>

7. `hot air balloon wicker basket burners technical diagram original manufacturer leather trim steps cameron balloons basket fuel cylinder padding site:cameronballoons.co.uk`
8. `hot air balloon rotation vents turning vents gores parachute crown envelope vent commercial balloon site:kubicekballoons.com`
9. `hot air balloon burners flame power whisper official site:ultramagic.com burner quiet animation`
10. `balloon fiesta official night glows events stationary on ground burners photos glo albuquerque balloon glow`
11. `thin fabric rendering real time cloth translucency filament physically based rendering cloth subsurface model fuzz Google filament material documentation`
12. `3d woven wicker basket procedural texture CC0 Poly Haven woven wicker ambientcg fabric ripstop nylon texture license`

</details>

<details>
<summary>Round 3 · Engine behavior and render backends</summary>

13. `site:docs.godotengine.org/en/stable shading language per instance uniform materials mobile compatibility support 4.6 4.7 4.8`
14. `site:docs.godotengine.org/en/stable visibility ranges fade transparency mobile compatibility shadow casting hysteresis`
15. `site:docs.godotengine.org/en/stable shading spatial shader ALPHA_HASH_SCALE ALPHA writes depth fog`
16. `site:docs.godotengine.org/en/stable physics interpolation manual interpolation jitter reset_physics_interpolation teleport Godot`
17. `site:docs.godotengine.org/en/stable pipeline compilations stutter monitors mesh preloading scene warmup rendering Godot engine`
18. `site:github.com/godotengine/godot 4.8 vertex instance shader parameter compatibility renderer gles3 geometry_instance 4.7 shader per instance`

</details>

<details>
<summary>Round 4 · Alpha, coverage, projection and texture filtering</summary>

19. `NVIDIA hashed alpha testing Eric Heitz Chris Wyman sample code GDC TAA dither screen door alpha coverage`
20. `spatiotemporal blue noise masks renderer dithering real time NVIDIA graphics GitHub license convergence TAA scene motion`
21. `project sphere bounding box perspective clipping 2D sample code projection Mara McGuire 2D polyhedral bounds meshoptimizer projected error`
22. `dynamically sized impostors tiny geometry projected simplification meshoptimizer attribute aware seams lod shadows github example C++`
23. `Physically Based Rendering mip maps aliasing EWA texture filtering implementation PBRT 4e texture filtering oblique surfaces`
24. `stochastic cutout preserving alpha coverage mip maps NVIDIA The Witness Ignacio Castaño mip generation alpha test edge foliage code`

</details>

<details>
<summary>Round 5 · Simulation references, lighting, audio and random streams</summary>

25. `X-Plane scenery hot air balloon ambient aircraft floating wind balloons scenery random balloons simulator official MSFS atmospheric effects balloon gondola techniques`
26. `site:docs.flightsimulator.com MSFS hot air balloon simulation model section envelope pressure thermodynamics FABRIC material system independent burners heat inertia wind knots`
27. `hot air balloon burner sound 3D distance delay audio perception arrival time speed of sound openal soft doppler source delay flight game FMOD propagation`
28. `balloon fiesta official website dawn patrol balloons glow before sunrise take off wind directional sport site:balloonfiesta.com`
29. `C++ game procedural random selection counter based generator Random123 Philippox Salmons deterministic pseudo random seed per object GitHub stable stream replay`
30. `simulation game camera readable air traffic flight simulator visibility screen aircraft occlusion evaluation NASA see avoid visual angle pilot conspicuity size contrast target detection research`

</details>

<details>
<summary>Round 6 · Cross-checks on dynamics, materials and visual detection</summary>

31. `Daidzic 2022 motion first seconds hot air balloons horizontal velocity half time 90.9 drag coefficient 16621 free flight wind`
32. `site:journals.vilniustech.lt Daidzic 15330 steady vertical hot air balloon drag 0.9 coefficient`
33. `site:github.com D E shaw random123 counter based c++ rand stable stream reproducibility Philox library`
34. `site:polyhaven.com wicker basket 02 asset CC0 wicker basket material`
35. `site:docs.godotengine.org/en/4.8 class GeometryInstance3D visibility range fade hysteresis Forward+ compatibility fade modes`
36. `site:ntrs.nasa.gov aircraft detection contrast visual clutter target pilot fields of view contrast perceptibility aircraft identification background visibility models`

</details>

<details>
<summary>Round 7 · Wind geometry, engine timing and open source examples</summary>

37. `station keeping balloons stratospheric convex hull wind vectors controllability station keeping achievable probability opposing layers convex polygon ground speeds balloon navigation`
38. `hot air balloon trajectory planning optimal control wind layers horizontal direction change varying wind altitude Das Mukherjee Cameron linear wind guidance energy`
39. `site:docs.godotengine.org/en/4.8 RenderingDevice get_captured_timestamp_gpu nanoseconds CPU frames Godot`
40. `site:github.com/google/balloon-learning-environment balloon_learning_environment env balloon balloongame wind_field goal distance reward 50km`
41. `site:docs.godotengine.org/en/4.8 AudioStreamPlayer3D max_distance attenuation Doppler mixer optimization HRTF sound propagation`
42. `site:github.com/godotengine/godot-proposals delay speed of sound audio game Godot listener sound delay distance propagation terrain`

</details>

## First build to approve

**Recommended first milestone.** Approve the one-pass grey model only after a pilot can track a small RC plane across it without losing attitude. Success there justifies the basket, art and continuous handoff work. If it fails, adjust the corridor and visual contrast before spending more on mesh detail.
