# FWU-24 ground effect on the tailless law (2026-12-17)

Step FWU-24 of the [fleet plan](../../plans/fixed-wing-physics-unification.md), kind A (admission) with a law extension. The loader refused `aero.ground_effect` on `airframe_layout: tailless`. The [M5-GE-1 law](../ground-effect/M5-GE-1/README.md) has two parts: each wing strip keeps σᵢ of its induced angle and induced drag, and the horizontal tail keeps σ_ε of the wing's downwash. A flying wing has only the first part.

## The law on a tailless wing

- **Block.** The tailless form carries `induced_coefficient` and `induced_exponent` only. The loader, the structural contract (`aircraft_contract.gd`, `aircraft-contract-v2.json`), the generated v2 schema (`build_schema.py`) and the native decoder refuse the downwash pair on a tailless file and still require it on a wing-tail file. The module registry never forbade the block; it needed no change.
- **Strip heights.** Conventional strips use the reference point's x and z at each station's y: that is where their force acts. Tailless strips act at their swept `station_x` with the reference point's z, so `GroundEffect.factors` now takes each strip's own x. In a 10° nose-up attitude the X99 tips sit 62 mm lower than the root strips and keep less of their induced angle. Washout and dihedral do not move a strip's force point in the strip law, so they do not move its height either. `reach()` bounds the farthest swept strip. The tail factor is exactly 1.
- **Local strips.** These are unchanged: they already applied `base += (1 − σᵢ)·(a₀(αᵢ + α_s) − baseᵢ)` at their own stations, and the strips' pitching moment follows from their swept arms.
- **Oracle.** At uniform α, the freed angle of strip i is `(α + α_s)(1 − Σₖ Eᵢₖ) + gᵢ − Σₖ Eᵢₖ gₖ`, where g = washout + elevon strip angle. The conventional branch leaves g out. Each increment acts at its station, so it adds a pitching moment, ΔCm = −Σ ΔCLᵢ (xᵢ − x_ARP)/(n c), as well as the roll moment. Induced drag at equal lift scales by σ_mean, as before. The tail term is skipped.
- **Unchanged.** Trim, linearisation and static solves remain out of ground effect. `flight_session.gd` samples the terrain whenever `reach() > 0`, independent of gear, so the gearless X99 receives the ground on its belly.

## Known answers

`app/tests/test_tailless_ground_effect.gd` covers an in-memory X99 carrying its VLM fit (c 17.344, e 1.1707). It runs 52 checks with 0 failures. All values are at the 12.77 m/s level trim (α 3.33°):

- **Above two spans.** At and above `reach` (5.27 m CG height), in three attitudes with 20° of bank, no factors are produced and loads are byte-identical to the no-ground loads. At the 1.9 m hand-launch height, lift rises 1.2 %.
- **Belly height** (CG 0.053 m, reference-point h/b 0.026, σ_mean 0.197). At fixed α, lift rises 27.7 %. At equal lift (α 2.16° instead of 3.33°), drag is 17 % lower. Lift rises monotonically from 4 m down to the belly.
- **Oracle against the strips.** ΔL of the oracle equals the strips' mean Δcl × q̄S, and ΔMy equals the strips' increments × their swept arms, both to 1e-9. On 9 states (α 3.3/6/8°, CG 0.053/0.3/1 m), oracle and strips agree within the bands of `test_ground_effect.gd`. Lift agrees exactly. Drag agrees within 2.2 %. Pitch agrees within 1.5 %, including 8°, where the blend weight is 0.175.
- **Pitch sign: nose-up.** At the belly, ΔMy is +0.605 N·m (ΔCm +0.020 about the reference point). The increment's centroid is at x 0.064 m, 7 cm ahead of the CG. The inner strips, which lie ahead of the CG on this swept wing, gain the most. An independent check used the lift distribution of the image-VLM lattice (one chordwise panel, `fit_ground_effect.py` geometry). At h/b 0.025 it gives ΔCm +0.033 (planar) and +0.036 (pitched 4°), with 82 % of the increment on the inner two thirds of the span and its centroid at x 0.104 m. The sign agrees; the strips put the centroid 4 cm further forward.
- **Bank.** At 10° bank and 0.4 m, the lower wing gains lift. The roll moment is −0.148 N·m, mirrored to within 1 %.
- **Refusals.** The test rejects a downwash constant on a tailless file at the contract and in the loader's own law check, a missing induced constant, an out-of-range coefficient, and a wing-tail file without the downwash pair. `test_schema_v2.py` adds three schema and loader cases (187 cases, 0 failures).

## Absent-path identity

A scratch harness loaded the previous `aero.gd` and `ground_effect.gd` next to the edited ones and compared every fixed-wing file in `app/data/aircraft`: 25 files, 15 of them carrying ground effect. It covered `reach`, `factors`, `Aero.loads`, `_global_loads`, `_local_loads` and the wing wake velocity over 2 speeds × 6 α × 3 β × 2 attitudes × 6 heights × 2 rate/wind/control sets × 3 grounds (none, 0 and −0.3 m). Result: 324,025 comparisons, 0 byte differences. A second harness loaded the previous `aircraft_data.gd` and compared the whole load result for all 27 aircraft files: all were byte-identical. `test_ground_effect.gd` still passes 58 of 58 checks.

## Native parity

`nk_aero.hpp` mirrors the strip heights, the tail factor of 1 and the tailless oracle branch in the same operation order. `nk_kernel.cpp` decodes the induced-only block on the tailless law and refuses the downwash pair there, with the message `tailless ground effect has no tail downwash constants`. The component oracle gained the variant `variant_tailless_ground_effect` (the catalog X99 with the induced pair, 1,500 states, 775 with ground effect active) and two refusals.

A build of this source (`build.py --jobs 4`, uninstalled) passed the oracle with 646,548 of 646,548 comparisons identical. It refused both new cases for the exact reasons. Installation status is in the [MoonRunner record](FWU-moonrunner-landing.md#native).

## Limits

The strip model's induced map is planar and unswept, so the spanwise split of the increment on a swept wing is approximate. The lattice puts the centroid 4 cm further aft than the strips do. The fit is supported from h/b 0.06; the belly rests at 0.026. This is implementation evidence, not physical validation.
