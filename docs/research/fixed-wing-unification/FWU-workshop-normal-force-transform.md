# Workshop virtual transforms for the propeller normal-force law (2026-12-17)

The [Stik promotion](FWU-stik-family-promotion.md) gave the basic Ugly Stik `normal_force` and `pfactor_moment` tables. The module registry then removed its Workshop scale, weight and power recipes. This record decides whether that exclusion still holds.

## The law (app/physics/propulsion.gd)

- `_crossflow`, lines 628–650: `scale = −C(J)·ρ·n²·D^p / V`, `p = 4` for `normal_force`, `p = 5` for `pfactor_moment`; the result is `v_c · scale`, with `v_c` the air velocity minus its shaft component and `J = max(v_axial, 0)/(n·D)`. So `F = −C_N(J) ρ n² D⁴ sin α_p` and `M = −C_M(J) ρ n² D⁵ sin α_p`. The tilted-shaft form (`_tilted_loads`, 735–762) is the same arithmetic.
- Thrust is `C_T(J) ρ n² D⁴` (`thrust_torque`, 684–686). `coefficient()` (47–59) reads all three tables alike: clamp below J = 0, linear extrapolation above the last row.
- Both tables are `[[J, value], …]`, unit `1`. The Stik's are McCormick blade-element results scaled by the propeller's own `ct_table` and solidity (FWU-34), so they hold no length, chord or Reynolds number.
- Optional `hover_h_force` (`_hub_force_scale`): `k₄ρπD²·(πnD)` is dimensionless in the same sense. Its blend radius is `0.3·πnD`.

## Similarity

With lengths × s, `n' = n·rf`, `V' = V·rf·s` (same J) and the same incidence: `F' = F·rf²s⁴`, `M' = M·rf²s⁵`. For Froude similarity (`rf = s^(−1/2)`) that is `F × s³` (as thrust and weight) and `M × s⁴`. The moment about the CG divided by `q S b` is invariant, so the stability contribution is unchanged. The compiler already leaves `ct_table` and `cp_table` untouched (compiler.gd `_transform_candidate`: only `diameter`, `thrust_line_offset`, `rotating_inertia`, slipstream geometry and the engine RPM change). Normal force and P-factor therefore need no table transform: `diameter × s` and `thrust_line_offset × s` carry them. `thrust_angles` are angles. `_transform_slipstream` scales hub, piece areas, roots, spans and chords; `wash_factor`, `swirl_factor`, `vertical_drift` are nondimensional.

- **Weight, scale:** RPM follows `sqrt(r_dry)/s²`, the reference speed `sqrt(r_total)/s`, so the reference J is unchanged exactly when dry and liquid scale alike (geometric policy) and moves by `sqrt(r_total/r_dry)` otherwise (documented in AIRCRAFT-WORKSHOP.md; measured 0.5 % at s = 0.8, 1.1 % at weight 0.7). Worst case for the Stik (liquid about 5 % of mass): +21 % at s = 5, constant wing loading, weight 0.5.
- **Power:** only `max_rpm_static × p^(1/3)`. J moves by `p^(−1/3)`, 0.79 to 1.26 over the 0.5–2 limits. At the Stik's cruise J ≈ 0.26 the product is far inside the tables (normal force and P-factor reach J = 1.05; `ct_table` ends at 0.788). Beyond a table end both extrapolate by the same rule as thrust, so no new failure mode.
- **Absolute constants:** `SWIRL_SPEED_FLOOR = 1 m/s` in the wake momentum flow (slipstream.gd) is the only length-time constant on this path. Static induced speed scales with `nD`, about 5 m/s at s = 0.1, so it does not bind in the permitted range.

## Why V1 excluded it

`git log -S` finds the string first in 0bccdc655 (2026-10-13, the bulk registry commit; its message names no decision) and unchanged since. No record argues a physical reason. On that date only the P-51 and Extra carried normal force, and shaft/installation laws already blocked them. I read it as a conservative "not qualified yet" default, not a finding. The one reason that could hold, Reynolds-dependent tables, applies equally to `ct_table`, which V1 scales.

## Change

- `app/data/schema/aircraft-modules-v1.json`: removed `compiler_transform_reason` and `compiler_transforms` from both `propeller.normal_force` entries (`glow_prop`, `electric_prop`). No registry hash pin exists in app, research or tools; historical evidence manifests keep their old hashes.
- `compiler.gd`: no change. Tables stay bit-identical, as `ct_table`, so there is no per-quantity note.
- `docs/AIRCRAFT_CONTRACT.md`, `docs/AIRCRAFT-WORKSHOP.md`: one sentence each.
- Tests: `test_workshop_virtual_size.gd` adds the similarity checks (6 compiled recipes on the Stik at 0.8 and 1.25 with both mass policies, weight 1.5/0.7 and power 1.5/0.6; hand-scaled Extra 300S, P-51D, Big Gasser (hub force) and X99 tables). `test_workshop_compiler.gd` adds table and wake-geometry checks.

## Results

- Compiled Stik at 0.8 and 1.25 (geometric), Froude conditions: `F'/(F s³) − 1` and `M'/(M s⁴) − 1` print exactly 0; the tests assert ≤ 1e-9 over 3 directions × 3 RPM × 6 speeds (J from 0 to beyond the table end), and also thrust, N/T and the CG-referred moment coefficient.
- Counts, before → after: `test_workshop_compiler` 357 checks / 32 failed → 441 / 0; `test_workshop_virtual_size` 47 / 7 → 181 / 0.
- Only the basic Stik regains recipes. Extra 300S, 55AX/61FX/FS64V (finite-glow installation), P-51D, F4U, Big Gasser (shaft), the electric airplanes and X99 (electric family) stay blocked by their own reasons. Descriptors hold modules and source hash, not transform flags, so none changes (`build_descriptors.py --check`: current).
- Other runs, all green: `test_aircraft_modules` 96, `test_aircraft_contract` 5850, `test_aircraft_data` 88, `test_electric_propeller_laws` 58, `test_modules.py`, `build_schema.py --check`, `test_descriptor_checkout.py`, and 37 of the 39 `test_workshop*.gd` scripts (the two red ones are below).

## Open

- `test_workshop_starts`: 1 failure. The Stik at 10 % has no runway start (`idle support pose unresolved`). A probe on the compiled model isolates the tail wake: removing `slipstream` restores it, removing normal force and P-factor does not. Not caused by this change; the recipe merely became reachable. 20 % and 35 % fail the same way. Owner: the wake repair.
- `test_workshop_store`: 2 failures. It pins a historical X99/Skywalker snapshot (`9aa8e517…`) rebuilt from the current X99 data by an ID swap. That premise has been false since 778383c68 (2026-10-29). The FWU record's "old Stik bytes" is wrong. The bytes are not in git. Leave it; keep the legacy descriptor and add a stored fixture of those bytes if they are found.
- Reference J drift under constant wing loading (above) is a pre-existing compiler policy, not changed.
- The ledger row in `docs/plans/fixed-wing-physics-unification.md` that cites the missing recipes needs updating by its owner.
