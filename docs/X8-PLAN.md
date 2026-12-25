# MoonRunner X99 flying wing: integration plan

Checked 2026-10-25 · Aircraft/model owner · Prefix **X8-00…14**. MoonRunner X99 is an original 2.12 m EPO flying wing inspired by multiple flying wings: two elevons, winglets without rudders, an electric pusher and no landing gear (hand launch, belly landing). The owner delivered its Blender game model r4 on 2026-10-25 and asked for a robust catalog integration that reuses the other aircraft's data and a more crash-tolerant foam airframe. This plan states what is done, what is open and how each step is proven. Implementation, passing software checks and physical validation remain separate claims.

## 1. Identity and scope

One configuration: the delivery's UAV build (mapping-camera bay, parachute pack, magnetic hatch, 6S pack), physics from the NTNU Skywalker X8 studies (wind tunnel, CFD and flight identification) and the shared electric, battery and contact laws. The visual model is the author's parametric r4 (`abisal` default skin, `bolido` second skin). Catalog ID and visual family: `moonrunner-x99`. The old `skywalker-x8` identity remains an explicit compatibility alias for saved preferences, skins and frozen Workshop bindings.

Old `.orskin` files remain bound to stock GLB SHA-256 `3e14a512fac3048e45cdeb46cbad7cc16f20fe41e5b6957b7df516c80a9b17ac`. The exact painted derivative `54d67d9bbfe4ce4abdc4bafa523c3bf812422d6336ba1d0f151a2970e087b0f0` has a narrow legacy binding after node, geometry, UV and material equivalence checks; other hashes remain rejected. The original GLB remains available for frozen Workshop variants. The [visual pipeline](../tools/aircraft/moonrunner/README.md) records the reproducible paint change and Bólido copy.

The generated ideal and finite-pack physics files use the `moonrunner_x99` filenames and canonical ID. Their parsed contents otherwise match the earlier data exactly. Each retained 16-tick old-ID reference recording replayed exactly with the same source solver identity; open-loop comparisons against the new data on those same tapes had no differences in the recorded CSV columns. This is bounded software evidence, not physical validation. Existing native receipts pin the earlier catalog and input bytes, so old native exact replay requires its original verified source or package; the new candidate needs fresh native qualification. See [flight logging](FLIGHT-LOGGING.md#export-inspect-and-replay).

## 2. Gaps found in the shared code

The X8 is the first catalog aircraft outside the conventional wing-tail/tractor/geared family. The [standardization plan](plans/aircraft-standardization.md#control-surfaces-and-actuators) rules that elevons, a flying-wing aero layout and a pusher each need an explicit capability, not a data trick. Each extension below is opt-in: existing aircraft keep byte-identical data, trims and golden flights.

| Gap | Evidence | Resolution |
| --- | --- | --- |
| No elevon mixing; four conventional surfaces required | `controls: conventional` only; `ControlSurfaces`, `_controls()`, model roles and identity surfaces fixed to aileron/elevator/rudder | **X8-03** `controls: elevon`: radio-style mix with pitch and roll shares and servo end-point saturation; physics receives the exact symmetric/antisymmetric decomposition; no rudder (zero throw, zero rudder derivatives, zero fin control effectiveness); trim replaces the rudder unknown with bank angle |
| The local aero law needs a horizontal tail | `aero.surfaces.horizontal` mandatory; every wing strip acts at the reference point | **X8-04** optional capability `airframe_layout: tailless`: no horizontal element; wing strips at their own swept quarter-chord stations; elevons act on their strips with a section camber couple; the loader solves effectiveness, station offset and section moment so the local wing reproduces the oracle's CLδe, Cmδe, Cmα and Cm0 |
| Pusher not representable | `single_tractor` forced for every propeller | **X8-05** `propulsion_layout: single_pusher`: propeller aft of the CG, axial thrust; no wake modules (electric has none) |
| No crash tolerance per airframe | Terminal hull energy and depth are global constants | **X8-08** `damage: tolerant_hull` with an evidence-bearing `crash_tolerance` block threaded into the contact policy, its law identity and the crash presentation |
| No hand launch | Gearless aircraft fall back to a trimmed start at 30 m | **X8-07** `hand_launch` start choice for airplanes without landing gear |
| Elevon hinges are not a model role | Model manifest roles closed | **X8-02** roles `elevon_left`/`elevon_right`, exclusive of the conventional four |

## 3. Steps

| ID | State | Work / proof |
| --- | --- | --- |
| X8-00 | Done 2026-10-25 | Delivery r4 frozen in `assets/source-deliveries/skywalker-x8-r4/` without images (owner rule) or the demo GLB; zip kept local in `references/source-deliveries/`. [manifest.py](../research/skywalker-x8/X8-00/manifest.py) writes [source-manifest.json](../assets/aircraft/skywalker-x8/source-manifest.json): 50 of 147 author hashes match, 97 omitted by rule. Both GLBs pass the generic preflight (38,504 triangles, 9 materials, span 2.117 m). |
| X8-01 | Done 2026-10-25 | [Sources](research/skywalker-x8/X8-01/README.md): NTNU wind tunnel, CFD and flight identification (2018–2026), measured part masses and inertia, retail specifications, UIUC propeller data, EPO material data; 36 records in [sources.json](research/skywalker-x8/X8-01/sources.json), local copies in `references/skywalker-x8/`. |
| X8-02 | Done 2026-10-25 | [Model family](research/skywalker-x8/X8-02/README.md): both skins in `app/assets/aircraft/skywalker-x8/`, `compile_model.py` geometry, elevon model roles exclusive of the conventional four (`model_manifest.gd`, `imported_model.gd`, `build_models.py`). Proof: `verify_moonrunner_x99.gd` 36/36, `test_elevon_model_contract.gd` 25/25, `test_models.py` 19/19, F4U and livery suites unchanged. |
| X8-03 | Done 2026-10-25 | Elevon controls: radio mix with end-point clipping, no rudder, bank-angle trim ([X8-04 evidence](research/skywalker-x8/X8-04/README.md)). |
| X8-04 | Done 2026-10-25 | Tailless strip law with loader-derived elevon effectiveness, station shift, section moment and elevon couple ([evidence](research/skywalker-x8/X8-04/README.md)). Proof: golden flights 4/4 unchanged, `test_moonrunner_x99.gd` 37/37, contract 3587/0, schema–loader agreement 112/0. |
| X8-05 | Done 2026-10-25 | `single_pusher` for electric propellers, hub aft of the CG required. |
| X8-06 | Done 2026-10-25 | [Physics data](research/skywalker-x8/X8-06/README.md) from [derive_physics.py](../research/skywalker-x8/X8-06/derive_physics.py): 3.13 kg, CG 435 mm (4.4 % MAC margin), 28-point hull from the drawn model, ideal-bus and 6S-pack files. |
| X8-07 | Done 2026-10-26 | [Hand launch](research/skywalker-x8/X8-07/README.md): start choice `hand_launch` for airplanes without landing gear (session, Home, preferences, `--start`, Quick Flight, trace, Spanish). Released from the runway edge in front of the pilot, 1.9 m up, into the along-runway wind, wings level at +5°, 6.5 m/s over the ground (estimated), motor at full throttle; refusals fail closed. Proof: `test_hand_launch.gd` 136/0 (including a dead-motor control), Home and preference suites, golden flights unchanged, running app via the debug bridge. A measured throw belongs to X8-11. |
| X8-08 | Done 2026-10-25 | `tolerant_hull`: 12.5 J/kg and 0.12 m terminal thresholds, presentation durability 4 (estimates). A 3 m/s belly touchdown is survivable; under the shared balsa thresholds it is terminal. |
| X8-09 | Done 2026-10-25 | Catalog (experimental, after the Turbo Lumber Evolution), Spanish texts, Workshop descriptor, [economy dossier](research/skywalker-x8/X8-09/economy.md) (12 of 19 lines priced, the rest explicitly unpriced), parked bakes, fleet lists and counts. |
| X8-10 | Done 2026-10-25 | [Verification](research/skywalker-x8/X8-10/README.md): fleet suites, flight-test card v5 30/40 valid with no script errors. |
| X8-11 | Owner | Physical evidence: piloted `.orfl`, measured mass/CG/throws of a real X8. |
| X8-12 | Done 2026-10-26 | [Optimization round](research/skywalker-x8/X8-12/README.md): electric trim stops at its residual floor (X8 launch trim 5.9× faster, Turbo Lumber Evolution 4.6×), generic trim reuses the steady rpm across surface probes (glow 1.6×, bit-identical), one cached data load answers both ground starts. Tick cost, data load and model asset measured and left unchanged. |
| X8-13 | Done 2026-12-24; Linux native renewed | [Roll response from raw flight data](research/skywalker-x8/X8-13/README.md): elevon roll power set by the measured helix ratio (0.339), elevon span from the NTNU scan. Replay of 23 unseen real manoeuvres improves from R² 0.59/0.80 to 0.76/0.90. Linux [native renewal](research/fixed-wing-unification/2026-12-24-native-renewal.md). Open: Windows, macOS and pilot review. |
| X8-14 | Done 2026-12-24; Linux native renewed | [Pitch response and negative stall](research/skywalker-x8/X8-14/README.md): the pitch coefficients match flight (R² 0.93) and stay. CL_min −0.70 → −0.85, because the real wing did not stall where the model did; inverted flight now holds. Shares X8-13's native renewal. |

## 4. Owner decisions

| ID | Decision | State |
| --- | --- | --- |
| D1 | Aircraft identity | Owner selected "MoonRunner X99" on 2026-10-29; the active catalog and visual family use `moonrunner-x99`, with `skywalker-x8` retained as a compatibility alias and in unchanged historical source records |
| D2 | Asset distribution | On 2026-10-30 the user confirmed authority to authorize binary and source distribution with this beta. The [notice](../app/assets/aircraft-notices/moonrunner-x99.txt) records the limited scope; the original delivery's `LICENSE.txt` remains unchanged. Other terms are not established. |
| D3 | Configuration | Delivery UAV build, 6S pack (working choice) |
