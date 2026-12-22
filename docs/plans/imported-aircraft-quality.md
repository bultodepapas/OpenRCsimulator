# Imported aircraft quality

**IAQ-00…08 and IAQ-T1…T9 · In progress.** Imported aircraft should look right, move the right parts and fly on honest estimates. Phoenix import has delivered materials, conventional moving parts, source-derived flight packages and fixed gear. The largest gaps are rendered flight evidence, moving flaps and extra propellers, dual rates and servo speed, smoke and other effects, rotorcraft, and a faster way to browse models.

The [Phoenix priorities](phoenix-aircraft-import.md#72-priorities-after-the-installation-audit) set the order for Phoenix work. This page owns the quality steps, their acceptance and the [translation targets](#9-translation-model-and-tuning-plan-2026-11-20). The [ClearView contract](aircraft-creator.md#clearview-import) owns estimated and donor routes for that format.

## Current position

| Area | Now | Gap |
| --- | --- | --- |
| Coverage | 220/220 stock Phoenix models convert. 110 of 114 fixed-wing and glider definitions compile and 91 have an admitted start ([23 November audit](../research/aircraft-creator/phoenix-import-audit-2026-11-23.md#windows-workshop-start-checks-23-november)). | Start checks are not completed flights. |
| Appearance | Correct shape, scale and livery; glass and alpha; welded vertices; mipmapped anisotropic filtering. | GEO specular unused. No matched view against Phoenix. ClearView and generic GLB materials not compared. No LOD. |
| Moving parts | Ailerons, elevator, rudder and one propeller, from the source hinges. | [`visual_parts.gd`](../../app/workshop/creator/visual_parts.gd) allows two parts per role and cardinal axes. Flaps, elevons, V-tails, more propellers, doors and retracts stay static. |
| Flight | Per-model packages from decoded weight, balance, polars, surfaces and power. | Reference GDScript backend. Numerical gate [AC-12](aircraft-creator.md#6-gates) open. Inertia, section moment, side force and battery stay borrowed. |
| Controls | Throws and Phoenix expo. | No low-rate switch or source servo speed. |
| Ground | Fixed gear and runway starts. | No brakes, retract rig or player gear editing. |
| Effects | Propeller blur, crash director, lens effects and audio. | `main.gd` turns smoke off for Workshop trials and donor flights. No lights, pilot, streamers or onboard cameras. |
| Rotorcraft | ClearView helicopters fly as a labelled X-Cell donor. Phoenix ones are appearance only. | Phoenix rotorcraft lack a [family restriction](phoenix-aircraft-import.md#known-defects-to-fix-first) and a flight route. |
| Workshop | Drafts, honest notes in nine languages. | One file at a time. No browser, thumbnails, schemes or presets. Saved and Home flight gated by AC-12/18/19. |

## Principles

1. **Label every estimate.** The player always sees whether a flight uses a source-derived estimate, a donor or a qualified model, and never a claim of Phoenix equivalence.
2. **Add capabilities, not per-aircraft branches.** New behavior enters through `VehicleModel`, v2 capabilities and Creator packages.
3. **Share the pipeline.** Materials, bindings, smoke mounts, guards and the browser should serve GLB, ClearView and Phoenix alike.
4. **Measure each step** on the local corpus and with a rendered or flight check. Widen a limit only with a package and evidence behind it, because a wider limit alone hides bad flight.
5. **Keep stock bytes local.** Commit only code and metadata.

## Open work

Effort is a November estimate in lead time.

| Step | Work | Acceptance |
| --- | --- | --- |
| **IAQ-00** Evidence | Rendered in-app audit and 1080p captures with frame times for a trainer, warbird, twin, glider, helicopter and multirotor. Exact replay of two sample models. Investigate the five models whose flight-card runs could not trim at half throttle. The November live path was blocked by that host's `.godot` junction; use the current [debug bridge](../../.agents/skills/openrc-debug/SKILL.md). | One command reproduces the corpus table. Captures and frame percentiles exist for an imported and a stock aircraft. Two models replay exactly. |
| **IAQ-01** Materials | Map GEO specular. Compare ClearView and generic GLB materials. Match a Phoenix view. | Matched 1080p views. No admission regressions (220/220). |
| **IAQ-02** Binding v2 | Any axis, more than two parts per role, flaps, elevons, V-tail and every propeller. Update Trial and Store readers together. | Correct neutral and end poses for every declared surface, with oblique-hinge tests. |
| **IAQ-03** Set-up | Family marker for rotorcraft, then a helicopter donor offer. Canard Typhoons, the pusher ahead of its CG and the Stratos range refusal. `app_root.gd` donor checks still ask `Installation.required()` rather than for ClearView, so only the UI separates providers there. Change it with the AFC-02 manifest renewal. | Every model has a flight, donor or clear refusal. Refusals name the failing field. |
| **IAQ-04** Controls and feel (1–2 weeks) | Low rates, dual-rate switch and servo speed, with radio-side rates still authoritative. Inertia from mesh and equipment layout (deviations of 0.4–2.9× were reported). Tail polars. Start policy for models needing more than half throttle. High roll rates, remaining spiral divergence, and `Clr`/`Cnr`. | Decoded curves and surface timing reproduced. Inertia warnings resolved. Flight-card changes explained by one cause at a time. |
| **IAQ-05** Presentation (1–2 weeks) | Smoke from a validated exhaust or player mount with source colour. Lights through the existing rig. Pilot, streamers, onboard and cockpit cameras. Contact dust. Wreck behavior of bound parts. Engine sound chosen from the player's local files. | Smoke, lights and cockpit view on three imported aircraft at 1080p. Disabled effects allocate nothing. |
| **IAQ-06** Physics breadth (multi-month) | Each capability has its own owner and preregistered campaign: motorless flight and launch, several engines, EDF energy, retracts (AC-25), canards. **IAQ-06b** (3–5 weeks): helicopters from decoded rotor heads on the existing helicopter kernel, then multirotors. | An AC-12-style campaign and flight logs per capability. Stock golden flights unchanged. |
| **IAQ-07a** Library (1–2 weeks) | Installation browser with thumbnails, class, level and flight status. "Import and set up" in one action. Schemes and `.var` presets. Cancellable batch conversion. | Any of 220 models flying in two clicks. Schemes switch without reconverting geometry. |
| **IAQ-07b** Saved flight | Home launch, bundles, LOD and per-preset budgets after AC-18/19 and AC-12. | Save, reopen and launch from Home. Budgets measured at 1080p. |
| **IAQ-08** Release | Native backend qualification, package gates, copied installs on Linux and macOS, packaged evidence on three platforms, player guide in every site language. | Phoenix aircraft launch from Home in clean packages. |

Also open: UI tests for importing, adopting and cancelling a `.mod`. Physics changes can disable the native backend, so requalify it after one.

<a id="81-what-the-stock-models-carry"></a>
## What the stock models carry

| Content | Models | Used now |
| --- | --- | --- |
| Classes | 107 fixed-wing, 7 gliders, 96 helicopters, 8 multirotors, 2 others | Flight for fixed-wing and gliders |
| Landing gear | 97 fixed-wing: 80 steerable, 21 retractable, 7 on floats | Fixed wheels; retracts held extended |
| Gear doors and other `widgets` | 13 | No |
| `Low_Rate`, `Expo`, `Servo_Speed`, `Trim`, mixes | 212 | Expo only |
| Flaps | 19 | Physics only, not the visible surface |
| Down and right thrust | 110 propellers | Yes, limited to ±5° |
| `Fine_tuning` | Lift 49; elevator/aileron 25; engine or thrust 34 | Yes, limited to 0.25–2 |
| Exhaust smoke with colour | 46 | No |
| Streamers / pilots / onboard cameras | 108 / 68 / 67 | No |
| Paint schemes / `.var` presets | 36 on 22 models / 29 models | No |
| `level` and `style` | 220 | No |
| Rotor heads | 96 | No |
| Airfoil polars | 21 files | Main wing only |
| Preview image per model, engine `.pxe` curves and WAV files | Installation | No. Load locally and never redistribute. |

[Field meanings](../research/aircraft-creator/phoenix-stock-format-2026-11-20.md#36-field-meanings-from-phoenix-builder) come from the Builder guide.

<a id="9-translation-model-and-tuning-plan-2026-11-20"></a>
## Translation targets

The converter follows the [decoded Phoenix flight model](../research/aircraft-creator/phoenix-flight-model-2026-11-20.md). Compare each change with Phoenix's own steady performance ([`phoenix_reference.py`](../../research/aircraft-creator/phoenix/phoenix_reference.py)) and with the [real-model anchors](../research/aircraft-creator/phoenix-flight-model-2026-11-20.md#3-real-world-anchors). The [decision](../decisions/aircraft-import.md#phoenix-aeroplanes-fly-on-packages-derived-from-their-own-data) explains the chosen laws.

| Step | Contract | Status and open work |
| --- | --- | --- |
| T1 Reference | Static thrust, thrust at speed, drag, stall and level speed per model from the decoded formulas | Delivered |
| T2 Drag | Fuselage coefficient 0.75 on the frontal area | Delivered |
| T3 Propeller | Measured APC table stretched by pitch ratio, coefficient × √stretch × blade factor and thrust tuning. Kv fitted to static `Max_RPM`. Static figure of merit at most 0.8 and thrust at most 3 × weight. Target: full-throttle level speed within about 10 % of the reference. | Delivered. Median 1.10 for propellers, 1.02 for jets. |
| T3b Start | Whole-aircraft level trim at 7° body angle, elevator within 80 % of travel, at least 1.2 × stall speed, declared by `wing.start_alpha` | Delivered |
| T4 Jets and EDFs | `turbine` kind with source thrust, idle thrust, spool time and 100 m/s efflux; no reaction torque | Delivered |
| T5 Controls | Phoenix expo fitted into `controls.rates` | Low rate and servo speed open (IAQ-04) |
| T6 Aero options | Stock ground-effect law | Open: main-wing polar as `wing_polar`, whose first row must match the loader's strip slope and offset, so it needs a two-pass compile. `Stall.speed` only scales Phoenix's scripted wing drop; its OpenRC analogue needs that polar. |
| T7 Flaps | 19 models on the hinged trailing-edge law, with the stall shift fitted to `Lift_increase` | Physics delivered. Visible flaps open (IAQ-02). |
| T8 Planform | The model's own aspect ratio (3–30) and taper (0.3–1) | Open: size-class span limits still scale 27 models, so a 3.65 m glider flies at 2.2 m. |
| T9 Static margin | Estimate ignores the fuselage and propeller (domain 8–30 %). Forward-CG 3D models sit at about 29 % and need much elevator at low speed. | Blocked on a kernel pitch couple from the physics owners. Adding fuselage Cmα only to the global coefficients would split the two aerodynamic laws. |

**Propeller wash.** Phoenix sets wash per airfoil, which gives low-speed authority and damping. The packages omit it, so the 3 × weight thrust cap stays. When this plan was written electric records could not carry a wake. The [aircraft contract](../AIRCRAFT_CONTRACT.md) now admits a segmented wake behind an electric tractor propeller, so a mapping can be studied for tractors. Pushers remain outside it.

Several independent engines, Phoenix's attitude-dependent gravity and its self-righting torque are not reproduced. They stay labelled limitations.

<a id="7-progress"></a>
## Delivered steps

All on 20 November 2026 unless noted. Corpus figures are from local stock data and the real set-up, compile and start sequence. Later rows supersede earlier counts. Unlinked figures were recorded here at the time.

| Step | Outcome | Evidence |
| --- | --- | --- |
| IAQ-01 | Glass, alpha, shared textures, welded vertices, filtering for every imported GLB. The white J-3 Cub wing was a texture-decoding fault, fixed 25 November. | [Texture correction](../research/aircraft-creator/phoenix-stock-format-2026-11-20.md#32-textures) |
| IAQ-02 | Hinge-aligned pivots and automatic bindings for 116/116 fixed-wing models: 437 control roles, 101 propellers | [Reader suite](../../app/tests/test_creator_phoenix_readers.gd) |
| IAQ-03 | Phoenix aeroplanes join the declared estimated-configuration route with fitted planform, throws and size class | [Decision](../decisions/aircraft-import.md#phoenix-aeroplanes-join-the-declared-estimated-configuration-route) |
| IAQ-03b, IAQ-03d | Content-addressed packages derived per model, then `Fine_tuning`, thrust angles and inactive ailerons | [Decision](../decisions/aircraft-import.md#phoenix-aeroplanes-fly-on-packages-derived-from-their-own-data) |
| IAQ-03c | Honest rotorcraft and texture-limit notes, notes kept on reopen, size change blocks compile until set-up runs again, old derivations reopen on base packages, case-insensitive folders | [Reader suite](../../app/tests/test_creator_phoenix_readers.gd) |
| IAQ-00 (tools) | Corpus harness and flight cards for exported records | [Tool guide](../../research/aircraft-creator/phoenix/README.md#creator-corpus-and-flight-cards-iaq-00) |
| IAQ-06a | Fixed gear, steering and runway starts. 71 models admitted a runway start in that campaign. | [Decision](../decisions/aircraft-import.md#creator-fixed-landing-gear) |
| IAQ-T1…T8 | Translation above, `DERIVATION_VERSION` 19 | [Results](../research/aircraft-creator/phoenix-flight-model-2026-11-20.md#5-translation-results-2026-11-20) |
| IAQ-04a | Fin efficiency, fuselage and wing-body directional terms; rotor inertia floor for the 0.2 s shaft assumption, without which small fans silently lost all force | [Decision](../decisions/aircraft-import.md#creator-directional-terms-follow-the-stik-study) |

### Recorded flight cards

These software results show where handling needs work. They are not a comparison with Phoenix.

| Measure | Result |
| --- | --- |
| Fleet medians before IAQ-T and IAQ-04a (110 models) | Stall 8.8 m/s, level maximum 33 m/s, best climb 19.7 m/s, glide ratio 8.9, roll rate 335 °/s |
| Hands-off heading change in 30 s, median | 749° before IAQ-04a, 371° after (105 models: 54 above 360°, 18 below 90°). Ugly Stik 68.5°. |
| Roll rate after IAQ-04a | Median 353 °/s. The Habu 2 was measured at 792 °/s. |
| Full-throttle level speed | Habu 2 36.3 m/s, F-4 34.4 m/s, EasyStar 20.0 m/s |
| Stall with flaps | Beaver 10.1 → 9.5 m/s, P-47 7.5 → 6.9, FunCub 7.5 → 7.1 |
| Ground roll | Apprentice takeoff 8.8 m, lift-off 12.2 m/s, landing sink 0.56 m/s, rollout 17 m. Cub takeoff 10.1 m. |

Known handling cases to reproduce:

- The Cub noses over in a tail-up rollout; its CG sits about 9.5° behind the main wheels. Two geared models had unresolved support poses.
- The Katana Mini and Fokker Dr.I, at 2.7–2.9 × weight thrust, torque-roll out of a full-throttle hand throw.
- Rudder-steered models such as EasyStar and Radian failed the hands-off hand-launch check in the IAQ-03d run.
- Five gliders and motor gliders at their true wing loading cannot climb away from the fixed 6.5 m/s hand throw. They still start airborne.
- Spiral divergence remains on low-dihedral, swept and jet layouts.
- Some models cannot hold level flight at half throttle in Phoenix's own law ([list](../research/aircraft-creator/phoenix-flight-model-2026-11-20.md#5-translation-results-2026-11-20)). Check source power before changing the start policy.
