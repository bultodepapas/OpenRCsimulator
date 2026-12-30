# Heron 110 feasibility and water audit · 29 December 2026

**FLP research for the [floatplane plan](../plans/floatplane.md).** Start with a large, lightly loaded high wing and two stepped floats. The strongest evidence is a wheel-to-float comparison on one RC airplane. The most urgent physics finding is positive work by both unpowered hulls in a controlled still-water case. This record separates published numbers, design estimates and software observations.

## Airframe choice

| Candidate | Evidence and design consequence |
| --- | --- |
| **Heron 110**, original sport floatplane in the SIG Rascal 110 class | [SIG 110 EG specifications](https://sigmfg.com/products/sig-rascal-110egarf) give 2.794 m span, 1.924 m length, 0.982 m² wing, flaps, 4.990–5.897 kg flying weight and support for both requested combustion classes. The broad, rounded wing, glazed cabin and single tractor leave room to see the float rig. One family can isolate three power installations. |
| Long-nose utility floatplane in the Turbo Beaver class | [Phoenix PH155 manual, pp. 1 and 43–50](https://phoenixmodel.com/upload2/ManualFiles/Lo_T/PH155-BEVER-A4.pdf#page=43) gives a compact 1.9 m alternative with float bracing and water rudders. The float section pairs 20 cc gasoline or two-stroke glow with an electric option using 6S 5–6 Ah. A useful visual and packaging reference. A 30 cc installation needs fresh sizing. |
| Twin-engine flying boat in the Grumman Goose class | [Model Aviation, Flying From Water](https://www.modelaviation.com/flying-water) documents an RC example. The boat-shaped belly, wing floats and high nacelles offer a distinct second silhouette. They also need main-hull support, outrigger impacts and independently loaded propellers. Defer until the twin-float work has separate evidence. |

Use the references to design original geometry, materials and markings. Keep a source, author, revision and rights record for every imported input. Reference photos, plans and brand art carry no assumed redistribution permission.

### Geometry to recover

- [SIG RC84EGVARF manual, pp. 1–2, 21–23](https://www.lindinger.at/media/3c/3a/92/1629366791/9768803_FR_Manuel.pdf?ts=1629366791#page=21) starts balance **114.3 mm aft of the root leading edge** beside the fuselage, combustion tank empty or electric pack installed. It recommends floats about 56–60 inches long. Use this balance point as a starting hypothesis. Recheck the new wing's neutral point, static margin and float trim.
- The same manual gives low/high aileron travel of ±27.0/34.9 mm at the inboard trailing edge, elevator ±30.2/41.3 mm and rudder ±44.5 mm at the widest trailing edges. Half/full flap travel is 25.4/50.8 mm down. The suggested 11%/20% down-elevator mixes are radio settings. Derive angles from actual hinges and test unmixed before offering a mix.
- [SIGFK004ARF float manual, pp. 1–3 and 6–8](https://s41d7ba00c29659b2.jimcontent.com/download/version/1526268334/module/14037438329/name/sigfk004arf%20sig%20120-class%20RTF%20wood%20floats.pdf#page=3) specifies 1.524 m floats for aircraft up to 16 lb (7.257 kg). Use parallel decks aligned with the wing saddle, step at or just aft of CG, a left pull-pull linkage and a cross-link to the right blade. The 650 mm wire is adjustable. It does **not** establish center spacing.
- For the original rig, start at **0.60 m track**, level decks and steps 5 mm aft of the initial CG. Sweep track 0.55/0.60/0.70 m, step −10/0/+10 mm relative to CG (positive aft here), and deck incidence ±1°. The wide case needs a longer link. The [RC setup guide](https://www.modelaviation.com/flying-water) suggests about one quarter span for track. Check righting moment, bow reserve, tip immersion, blade clearance, air drag and yaw before freezing. Recover cross-sections, deadrise, freeboard, deck height and spreader positions from dimensioned views or measurements. These remain unknown.

## Installed masses

The SIG float manual compares the **same Saito 1.50 four-stroke Rascal** at 12.4 lb on wheels and 15.4 lb afloat, about 5.62 and 6.99 kg. The rounded figures imply **+1.36 kg net**, including the removed gear. Ounce values in the table imply about +1.35 kg. The difference sets the precision of this comparison. Adding 1.36 kg to the top of the EG weight range already reaches roughly 7.26 kg. Fuel state and fit vary between builds.

For a first spreadsheet, assume **3.75 kg** common dry structure, covering, controls, radio and receiver supply, excluding landing gear and propulsion. Estimate removed wheels and gear at 0.30 kg. Budget 0.60 kg per float shell, 0.36 kg for frames, spreaders and fittings, and 0.10 kg for both blades and linkages. That gives **1.66 kg installed float gear**, or +1.36 kg over wheels. Each split is an estimate constructed to match the comparison. Replace the line items independently before claiming calibrated mass.

| Proposed build | Referenced hardware | Estimated additions | Full mass | Wing loading | Static displacement |
| --- | --- | --- | ---: | ---: | ---: |
| G30 | 1.110 kg engine assembly | 0.275 kg installation + 0.225 kg fuel | 7.020 kg | 71.5 g/dm² | 7.03 L |
| N120 | 0.823 kg engine and silencer | 0.265 kg installation + 0.300 kg fuel | 6.798 kg | 69.2 g/dm² | 6.81 L |
| E6S trial | 0.920 kg drive + 0.760 kg pack | 0.110 kg installation | 7.200 kg | 73.3 g/dm² | 7.21 L |

All totals use the 5.41 kg common floating airframe. Allowances cover propeller, spinner, mounting pieces omitted by the supplier, cables and installation-specific items such as empty tank, plumbing, throttle servo and gasoline ignition battery. Use the [fuel registry](../../app/data/fuels/openrc-fuel-registry.json) at each blend's reference temperature. Its 10% nitro, 18% castor glow blend gives 0.350 L × 0.85692 kg/L. The DLE manual specifies 30:1 by volume. With the registry's estimated component densities, 0.300 L × (30 × 0.745 + 0.862) / 31 gives 0.225 kg. A matching blend would need a new entry alongside the existing 40:1. Use 998 kg/m³ fresh water as in [Sprint](../../app/physics/boat/model.gd). Precision here is for checking arithmetic only.

The 6S estimate leaves just **57 g** below the SIG limit. An extra 100 g would exceed it. Require an actual inventory and uncertainty range, including paint, reinforcement and ballast, or revise the design. Use the SIG limit as a conservative screening ceiling for this concept. It cannot certify a new shell. At 7.257 kg, the pair must displace 7.27 L **at rest**. Initially target about twice that enclosed usable volume across the pair, then verify deck clearance, heel, trim and reserve under asymmetric loading. Total volume alone cannot guarantee stability.

## Three power installations

**G30 first.** The [DLE-30 manual, p. 1](https://images.rcplanet.com/images/resources/DLE-30/Manuals/1-DLE-30%20Engine%20-%20Manual.pdf#page=1) gives 30.5 cm³ and 3.7 hp at 8,500 rpm (about 2.76 kW). Its 910 g engine, 60 g muffler, 120 g ignition and 20 g standoffs sum to 1,110 g. Start with an 18×8 two-blade gasoline propeller, radius 228.6 mm. Use gasoline-specific torque, ignition, idle, fuel flow and sound. The published power point does not predict loaded rpm with this propeller.

**N120.** The [O.S. MAX-120AX specifications](https://www.os-engines.co.jp/english/line_up/engine/air/aircraft/catalog/19210.htm) and [manual, pp. 1 and 4](https://www.os-engines.co.jp/english/line_up/engine/air/aircraft/manual/2stglow/120AX_EG.pdf) identify a two-stroke glow engine, 19.96 cm³ (1.218 in³), 3.1 PS at 9,000 rpm (about 2.28 kW), 647 g engine and 176 g silencer. Test a 16×8 and a 350 mL tank. Start with a labeled 10% nitromethane methanol-based fuel estimate, then match the actual blend used in the engine data. Keep its heat, mixture, pickup, idle and consumption distinct from gasoline.

**Electric decision.** SIG's [product page](https://sigmfg.com/products/sig-rascal-110egarf) suggests 8–10S, its [manual](https://www.lindinger.at/media/3c/3a/92/1629366791/9768803_FR_Manuel.pdf?ts=1629366791#page=2) allows 8–12S. Both put the stock motor around 200–270 rpm/V and 1.6–2.6 kW. Test the requested 6S as a different installation.

| Trial | What to simulate | What can disqualify it |
| --- | --- | --- |
| **6S preferred** | [Scorpion A-5025-415 and Tribunus III 160 A combination](https://www.scorpionsystem.com/catalog/aeroplane/a_series/PNP_combo/A_5025_PNP_6s/), 919.6 g with mounts. Try 19×10E and [6S 5 Ah pack](https://www.spektrumrc.com/product/spektrum-22.2v-5000mah-6s-50c-smart-lipo-battery-ic5/SPMX50006S50.html), 760 g. Nominal 111 Wh. 22.2 V × 108 A ≈ 2.40 kW electrical input. | The combo targets smaller aerobatic models. Peak 155 A / 3.44 kW depends on cooling and duration. At 108 A, 80% of 5 Ah lasts only 2.22 minutes at constant current. Measure sag, usable charge, adapter, lead and connector limits, temperatures and sustained climb. |
| **10S fallback** | [E-flite Power 160 instructions](https://www.horizonhobby.com/on/demandware.static/-/Sites-horizon-master/default/Manuals/EFLPower160OutrunnerInstructions.pdf#page=1), 245 rpm/V, 650 g, 60 A continuous, 78 A burst. Assess a 100 A HV ESC, 18×8 electric prop and two matched 5S 5 Ah packs in series. At 33 V under load the manual's continuous example is 1.98 kW input. | Reweigh both packs, mount, leads and ESC. Recheck balance, full-charge rpm, water clearance and float rating. Series connection retains 5 Ah. A heavier installation can fail the same takeoff test. |

Apply [APC's blade-family rpm limits](https://www.apcprop.com/technical-information/rpm-limits/) to the exact propeller chosen. For an APC thin-electric 19-inch blade the suggested ceiling is about 7,895 rpm. A 415 rpm/V motor at 25.2 V gives a theoretical unloaded 10,458 rpm. Resolve actual loaded and in-flight rpm, including unloading in a dive. Reject an over-limit pairing. Neither no-load rpm nor nominal battery watts is delivered shaft power.

Compare measured or explicitly estimated thrust and torque against advance speed at matched air density, charge/fill and propeller identity. Derive shaft power as torque × angular speed. Keep installed mass for flight acceptance. Use a separate matched-mass test to isolate thrust. Admit one electric configuration only after the [mission and reserve test](../plans/floatplane.md#flp-07-three-power-options) passes.

## Water and flight evidence

| Source | What to test | Limit |
| --- | --- | --- |
| [FAA seaplane handbook, chapters 2 and 4–6](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/seaplane_handbook) | Displacement taxi, plowing, the drag hump, planing, porpoising, premature lift-off, glassy-water depth cues and touchdown attitude | Full-scale procedures suggest observable behaviors. RC speeds and control throws need separate evidence. |
| [NACA TN 716, particularly figure 3](https://ntrs.nasa.gov/api/citations/19890067905/downloads/19890067905.pdf#page=2) | Test resistance and trim vs speed at several CG positions. Compare deadrise, spray, bow immersion and aerodynamic penalties. | The tank models have different geometry and scale. Compare trends at stated load and Froude number. Record Reynolds number and roughness before using any coefficient. |
| [Fossen, marine craft model, passivity and relative motion](https://www.fossen.biz/html/marineCraftModel.html) | Account for work from propulsion and moving water, reversible buoyancy and dissipative forces separately. | A still-water energy test can reveal an error without determining a correct lift curve. |

### Club lake screening

The [Club definition](../../app/data/fields/lake.json) places the water at down +0.45 m. It spans 90 m east to west and 59 m north to south in its bounding box. At N110 the polygon cuts E80.83 and E170. The provisional E90–160 centerline there gives **70 m** before checking the entire airframe, obstacles and lateral error. Reserve the final 15 m as an initial margin. A 55 m run to 10.85 m/s requires about 1.07 m/s² average net acceleration by the constant-acceleration estimate. The same speed at touchdown requires comparable deceleration to stop in 55 m.

That speed is only a screening assumption. At 7.020 kg, 0.982 m², air density 1.225 kg/m³ and assumed maximum lift coefficient 1.4, the stall estimate `sqrt(2 m g / (rho S CLmax))` is 9.04 m/s. Multiplying by 1.2 gives 10.85 m/s. Recompute using the installed aircraft, actual wind, flap setting and measured lift. Integrate speed-dependent net force and verify the rejected takeoff and approach path separately. This calculation cannot qualify the site.

## Checked water probes

**Scope.** Local working tree based on `d0b99ff92`, Linux x86-64, pinned Godot `4.8.beta2.official.cafc17a19`, headless, telemetry disabled. One temporary [checked script](../tools/shared.md#one-godot-script) called the existing functions directly. No tracked runtime changes. The [boat session](../../app/sim/boat/session.gd) returned `native_current() == false`. The local receipt differed for the reference model and impact source. All observations below used the **reference** path. The [C++ hull](../../research/rc-speedboat/boat.cpp) has the same pressure expression by inspection. Native execution and gameplay frequency remain unchecked.

Reproduce with `Session.prepare(false, false, vehicle_id, 0)` for Sprint 460, Manta 720 Electric and Manta 720 Nitro. Use calm Club water, body velocities in forward/right/down axes and positions in north/east/down metres. Use zero angular rates throughout. Repeat with the native hull only after verifying its receipt and actual selection.

| Case and call | Observed | Interpretation and regression target |
| --- | --- | --- |
| **W1 · Still-water work.** At (110,125,0.45), pitch −30°, zero yaw and roll, body velocity (4√3,0,−4) m/s, call [water_plane and hull_loads](../../app/physics/boat/model.gd) with the stock stations of each hull. Evaluate force dotted with velocity. Repeat with one cell `[0,0,0.02,-0.02,0.01]`. | **+26.409 W Sprint, +76.301 W both Mantas, +7.852 W single cell.** Translation is horizontal and hydrostatic power is zero. | Residual planing pressure along body −Z can supply horizontal work nose-down. Test nonpositive net dissipative work in calm water including moments. Preserve the hydrostatic balance separately. |
| **W2 · Dry drag.** At (110,125,−1), level, 6 m/s forward, call the installed `stage_sampled` with initial continuous state, free mode, zero commands and `Impact.HULL` first 0 then 1. | Dry forward force changes from zero to **−1.62 N Sprint, −2.16 N both Mantas**. | Damage drag in [Sprint](../../app/physics/boat/model.gd) and [Manta](../../app/physics/boat/manta.gd) survives complete water exit. Scale it with actual wetted area and make dry water forces exactly zero. |
| **W3 · Bank.** Move the dry test to E171. Call [bank_contact](../../app/physics/boat/impact.gd) with the installed shape. | A hit for all three, despite clearance above land. | The boat boundary can act as an invisible wall. Separate course containment from a physical collision. Test real depth crossing and a clear overflight. |
| **W4 · Synthetic crest at 24 m/s.** Replace the JSON wave list with one validated component, amplitude 0.06 m, wavelength 4 m, period 1.2 s, heading 0, phase π/288. Sweep N109.05 → 108.95 at E125, D0.3901 over t=0 → 1/240 s. Supply the component list explicitly. | Water down at start/middle/end is 0.390239869 / 0.390000000 / 0.390239869 m. [sweep_probe](../../app/physics/lake_surface.gd) and [the water-only continuation](../../app/sim/lake_collision.gd) both miss. [LakeShapeSweep.point](../../app/physics/lake_shape_sweep.gd) at zero arm hits. | A 0.1 mm mid-tick entry can escape point sampling. Retain a dry control just above the highest crest. The shape result alone supplies no earliest impact time. |
| **W4b · Stock Club waves.** Same calls and times with the unchanged lake. Move west at 10.8 m/s from E111.367 to E111.322 at N110, D0.39834214. Repeat at D0.398335. | Water down is 0.398346167 / 0.398338115 / 0.398346554 m. Both point paths miss the first case. The shape query hits it and clears the higher control. | A deliberately grazing path can miss by about 4 µm even at the screening speed. The frequency and practical severity in flights remain unknown. |
| **W5 · Mirrored slide.** On both Mantas call [run_up](../../app/physics/boat/impact.gd) with the installed shape, reference slide, fresh damage and one 1/240 s step at N110 E180 D−0.042 on flat land. Forward 3 m/s, yaw and pitch zero. | Hull wear is 0 at +10° roll and 0.00372421875 at −10°. | Only one aft running surface is among the first three features visited. Test mirrored ground contact and abrasion on both sides. |

**Sprint drive follow-up.** At zero shaft speed, full charge and full throttle, `Boat.drive([0,0,1,0],1)` reported 11.9576 V and 11.68 A. The 16 A winding cap implies 19.2 W copper loss against 139.7 W bus input, with zero instantaneous shaft power. Explain the remaining loss or test duty limiting against [Manta's drive](../../app/physics/boat/manta_drive.gd). Keep this issue and W5 with the boat owner.

## Prototype checks

The results below apply to the working tree based on `d0b99ff92`, Linux x86-64, pinned Godot 4.8 beta 2, headless with Dummy audio. The [Heron session](../../app/sim/floatplane_session.gd) uses reference fixed-wing stages. The installed boat binary did not match the source receipt, so these measurements also used reference hull loads. The [C++ hull changes](../../research/rc-speedboat/boat.cpp) passed a syntax check. No compiled parity or real-time performance claim follows.

### Water repairs

- W1 and W2 now dissipate energy in the reported nose-down case and remove dry abrasion drag. Repeating the calm probe gave −23.823 W for Sprint and −68.830 W for Manta, with 0 N dry damage drag for both. The short matched turn gave about 4.5% less peak speed for Sprint and under 0.6% change for Manta. Recalibration needs measured tracks.
- W3 and W5 now reject the clear overflight and account for either Manta shoe once. Both mirrored hull wear observations became 0.00372421875. The [boat dynamics cases](../../app/tests/test_boat_dynamics.gd) failed 12 checks before repair and passed afterwards. Both boat activities passed with the shared [wake renderer](../../app/vehicles/boat/wake_trail.gd).
- W4 and W4b now use bounded earliest-entry refinement. The [surface](../../app/tests/test_lake_surface.gd), [collision](../../app/tests/test_lake_collision.gd), [session](../../app/tests/test_lake_session.gd) and [water checkpoint](../../app/tests/test_water_checkpoint.gd) checks passed, as did the four reference golden flights. Ordinary airplane water contact remains terminal.
- Still open on the boats are continuous bank sweeps, clipping each running surface to the bed and shoreline, the separate Sprint drive question above and native verification.

### Flight cards

Use the [checked runner](../tools/shared.md#one-godot-script) after normal project import. Choose `g30`, `n120` or `e6s`. Append `--landing` after the installation to run the corresponding short-final card.

```sh
python3 research/heron-110/build_aircraft.py --check
OPENRC_TELEMETRY_DISABLE=1 python3 tools/godot/run_checked.py --timeout 65 -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script res://tests/probe_heron_flight.gd -- g30
```

The [takeoff cards](../../app/tests/probe_heron_flight.gd) start at N110 E95, increase throttle linearly over 1.25 s for combustion or 2 s for electric, and command 0.27 pitch above 9 m/s body-forward speed. Roll and yaw commands stay neutral. The first tick with no appreciable water reaction is a diagnostic threshold (0.01 N). The last column measures the datum above mean water at tick 830. Distance is eastward progress from the start.

| Card | First loss of support | Eastward distance | Peak rpm | Final height |
| --- | ---: | ---: | ---: | ---: |
| G30 | tick 514 | 12.34 m | 9,675 | 9.04 m |
| N120 | tick 630 | 13.53 m | 9,235 | 3.72 m |
| E6S | tick 639 | 12.91 m | 8,806 | 3.79 m |

These values and the landing table are from 2026-12-30, after FLP-03c gave the Heron [its own wing and tail terms](#own-aerodynamics). With the Mega Stick's terms the three left the water at ticks 547, 661 and 669.

Separate approaches start on short final at 12 m/s with 0.55 m/s sink. All three remained upright on the lake at tick 720. The N120 at idle was still moving at 9.04 m/s after three seconds, missing the test target of less than 9 m/s. The N120 card now exercises the pilot's F6 cut 0.75 s into the run, after touchdown. It leaves the idle law unchanged.

| Landing card | First water reaction | East coordinate at 3 s | Forward speed at 3 s |
| --- | ---: | ---: | ---: |
| G30 idle | tick 20 | 125.31 m | 8.26 m/s |
| N120 with cut | tick 19 | 126.11 m | 8.52 m/s |
| E6S closed throttle | tick 59 | 125.57 m | 8.25 m/s |

Stopping distance, a rejected run, the return to shore, a complete circuit and sustained thermal margins remain unqualified. A separate early elevator-release trial ended in a water crash. These inputs establish repeatable software cases, with no recommendation for flying a physical model.

The [installation generator](../../research/heron-110/build_aircraft.py) uses the generic gasoline blend, a scaled glow profile and a 6S motor equivalent circuit. The E6S trial uses the [motor specifications](https://www.scorpionsystem.com/catalog/aeroplane/a_series/A_50_series/A_5025_415/) and a Sport-class propeller assumption because the initial thin-electric candidate exceeded its [blade-family limit](https://www.apcprop.com/technical-information/rpm-limits/). The faster 1.25 s ramp reached 151.66 A, above the nominal 150 A pack figure. The two-second card reached 139.79 A. Neither ramp imposes a current limiter. The propeller curves, load limits and heat rejection still require validation.

### Own aerodynamics

FLP-03c on 2026-12-30. The Heron flew on the Mega Stick's coefficients, and its two flight laws described different airplanes. The [generator](../../research/heron-110/build_aircraft.py) now derives wing, tail, fin, fuselage and ground-effect terms from the [drawn geometry](../../assets/aircraft/heron-110/generate.py) with the fleet's shared functions. Values for the G30, coefficient table / wing and tail strips at the 16 m/s trim:

| Term | Before | After |
| --- | ---: | ---: |
| Pitch stiffness `Cma` | −0.72 / −1.45 | −1.74 / −1.74 |
| Pitch damping `Cmq` | −8.9 / −16.6 | −15.9 / −16.0 |
| Elevator power `Cmde` | −1.08 / −1.67 | −1.13 / −1.14 |
| Aileron power, both sides | 0.165 / 0.208 | 0.231 / 0.231, within 1% |

The tail's rigging angle is an estimate, set for level flight near 16 m/s with a neutral stick. In a check at 40% throttle, 15% back stick for half a second and then centered, the G30 used to lose 3.2 m in two seconds. It now gains 2.2 m. Full aileron now gives 113 degrees per second after one second instead of 103. In Sport the ailerons answered more slowly than in Normal around neutral. Both now start equally quick, and Sport keeps full travel. The taxi turn is unchanged. Profile drag, stall limits and separated flow are still the Mega Stick's. The pitching moment of the fuselage and floats is left out, which makes the airplane somewhat too stable in pitch.

### Independent follow-up audit

Four Astra 6.3 High reviewers covered gameplay, presentation, numerical behavior and the integrated session changes. The first three reproduced or traced defects and supplied fixes. The fourth reviewed the combined collision changes without editing them. The following results are from the 2026-12-29 headless checks using Godot 4.8 beta 2 and the reference flight and hull solvers.

| Finding | Reproduction and correction | Regression evidence |
| --- | --- | --- |
| High · FLP-05-R1 · Wrong controller or unexpected power | Connect two devices, select the second, restart under power or change window focus. Bind the selected profile, pause on focus or device loss, require neutral input and mask held keys. Trigger pause, camera and restart once per press. | [Scene](../../app/tests/test_heron_scene.gd) and [Home round trip](../../app/tests/test_heron_activity.gd) with synthetic controls |
| High · FLP-04-R1 · Missed impacts | Cross a low post with the bow alone or rotate a float into and out of solid terrain during one tick. Sweep the combined solid probes against scenery and resolve the earliest ground crossing separately from ordinary water support. | [Float-only post](../../app/tests/test_heron_contacts.gd) across all three installations, including one journal entry and reset. [Water cases](../../app/tests/test_heron_water.gd) compare full and split sweeps. |
| Medium · FLP-04-R2 · Rudder force | Bank the model with a partly wet blade, or place the blade in water with the strip centers ashore. Clip along each blade and apply the force at its wet center. The law identifier advances to `stepped-twin-calm-v2`. | Five water assertions failed before the rudder and sweep corrections. All passed afterward. |
| Medium · FLP-04-R3 · Avoidable air work | Fly above the lake. Skip water support and terminal lake sweeps when all probes stay clear, keep obstacle tests active and skip wheel evaluation on this gearless airframe. | The post case counts zero support sweeps at altitude and one on return to water. The water cases count no dry hull evaluations. No timing claim. |
| Medium · FLP-02-R1 · Incorrect Hangar model | Switch installations. The shared 18-inch propeller and hanging rudders distorted the parked pose. Fit the installed rotor, seat the hull and rudders on the worktop and omit the separate exhaust on E6S. | [Hangar](../../app/tests/test_home_vehicle_roster.gd), [mesh and control edges](../../app/tests/test_heron_110_model.gd) and a Blender export and reimport with 19 meshes and 2,636 triangles |
| Medium · FLP-05-R2 · Sound and spray | Cut the N120 while its shaft spins, then check foam across a shader timestamp reset. Gate firing sound on combustion and publish the clock after trail deposits. | Scene checks cover engine cut and restart, wake lifetime, timestamp reset and HUD bounds at 1920×1080 and 1280×720. |

The tables above give the rerun with the same commands. All three takeoff ticks were unchanged. First N120 water reaction moved from tick 20 to 19, about 4.17 ms earlier. G30 and E6S first reaction ticks were unchanged. All three final approach speeds matched the previous results to 0.01 m/s. The four reference golden flights and the shared lake session, scenery damage, contact ordering and aircraft event checks passed.

**Separate release blocker.** The [AI companion profile check](../../app/tests/test_companions_profiles.gd) failed. The qualified solver prefix was `cf62bc17`. The pre-audit snapshot `57745577d` already yielded `525f9273` and had unqualified changes to `app_root.gd` and `main.gd`. The audited solver yielded `5cb845fa`. Exported companion play remains unavailable until the behavior manifest is reviewed and the committed solver passes the [retained replay procedure](../../tools/companions/README.md). No qualification pins were overwritten.

### Uranio hardware checks · 2026-12-29

Uranio ran the working tree in an isolated Debian 13 guest on a GeForce RTX 3060 Ti with driver 620.70.10. Godot 4.8 beta 2 used Vulkan Forward+ at 1920×1080 on a private display. The report bundle `Heron-110-Uranio.zip` contains the checked logs, source hashes, capture drivers and 24 images. Open `index.html` after extracting it.

- **Water solver.** Rebuilt the [native hull](../../research/rc-speedboat/build.py) from the matching source. Ran each takeoff and landing card with the native hull and again with `OPENRC_BOAT_REFERENCE=1`. All 12 passed. Every pair matched at logged precision for transition tick and position, final position and velocity, peak rpm and pack current. Both paths used reference aircraft stages. The boat regression also exercised the native Sprint and both Manta installations.
- **Gameplay.** The water, float contact, model, scene, Home round trip, roster and boat dynamics checks passed. The first Home test lacked the two aircraft authoring files in the remote copy. Restoring the model bindings and Ugly Stik geometry resolved that failure. A rendered E6S launch with a synthetic second controller returned to Home with the selection intact.
- **Rendering.** Three High-detail takeoffs reached the water-run and climb captures at ticks 400 and 830, changed camera and restarted paused at tick zero. Discarded an earlier capture where automatic simulation callbacks ran alongside external steps. The corrected driver disabled both automatic physics callbacks. The renderer printed `OpVectorExtractDynamic is not supported yet` diagnostics during scene startup.
- **Startup exposure.** Direct scene entry showed nearly black water five frames into all three runs. With the simulation still paused the same view had normal reflections 40 process frames later. This is consistent with the [cold reflection probe](../../app/render/lake/lake_reflection.gd). The E6S launch through Home covered 13 warm-up draws. Its first visible frame already showed lit water.

### Acceptance boundaries

The [water test](../../app/tests/test_heron_water.gd) covers displacement, rudder direction, dry evaluator bypass, clipped support, contact ordering, closing speed at entry, checkpoint identity, journaled crashes and restart. An independent review found that endpoint speed alone could miss a hard landing and whole-tick average speed could flag a benign one. The calm solver reconstructs each dry probe's water crossing and evaluates translational and angular speed there. A 3.5 m/s hard-entry threshold is a gameplay estimate. Solid contact uses a flat-field crossing or a bounded search along the interpolated trajectory over the bank and bed. Ambiguous crossings refuse the tick. The swept probes leave gaps between sampled float points. Support still uses discrete strips with shoreline tests at their centers.

The [geometry](../../app/tests/test_heron_110_model.gd), [controls](../../app/tests/test_heron_scene.gd), [Home roster](../../app/tests/test_home_vehicle_roster.gd) and [Hangar round trip](../../app/tests/test_heron_activity.gd) passed. The last test launches E6S with low-detail scenery, checks lake identity, scenery inventory, propeller blur and foam lifetime, then returns to Home. The Uranio checks used dummy audio and scripted input. Audio quality, physical radio hardware, packaging, frame-rate benchmarks and pilot handling remain unverified.
