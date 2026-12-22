# FWU-03 · Airframe response, signed stall onset and launch wind

22 December 2026. [Reproduction and patches](../../../research/fixed-wing-unification/README.md#airframe-response-and-launch-wind-fwu-03). Both changes are isolated trials. The installed solver and aircraft data remain unchanged.

## Common flight condition

At 20 m/s, 4° angle of attack, 1.225 kg/m³ and zero body rates, apply a quarter of the available roll command directly to the control mixer. Use the installed reference mass, CG and inertia. Exclude thrust, wake lag, ground interaction and the separate gear increment. These are instantaneous predictions. Servo speed, trim, pilot rates, power and fuel state all matter in flight.

| Installation | Drag / mass (m/s²) | Lift / weight | Added roll acceleration (rad/s²) |
| --- | ---: | ---: | ---: |
| Ugly Stik | 1.8402 | 1.7196 | 21.7177 |
| Stik MAX-61FX | 1.7491 | 1.6344 | 21.7019 |
| Stik electric 6S | 2.0374 | 1.9038 | 21.9525 |
| Mega Stick | 1.0830 | 1.0119 | 21.7614 |
| Extra 300 electric | 3.0488 | 1.8827 | 155.1946 |
| Big Gasser 123 | 1.2424 | 0.7672 | 23.5388 |
| P-51D | 0.5853 | 0.6378 | 3.8320 |
| MoonRunner X99 | 3.0604 | 2.7489 | 10.3020 |

The fleet test passed all 326 checks across 25 catalog configurations on both versions. These cover gravity and force balance, fourfold loads at twice the relative speed, roll moments against the inertia tensor, rudder authority or absence and retractable gear power loss. A blanket size multiplier would obscure the existing differences in loading and control power.

## Signed onset trial

The attached-to-local blend takes the maximum over the body, sideslip, rotation, wing strips and tail. The body used positive stall onset for both signs. The strips already selected by sign. The v5 trial uses the negative onset magnitude for negative body angle, preserving unsigned rate guards. With other terms below threshold the smoothstep must give ½ halfway from the attached limit to either onset.

- Five of 334 strip checks failed on v4 and all passed on v5. Three isolate the body using modified incidence. Two retain the installed MoonRunner geometry. With full down elevons at −9.09052°, both battery modes changed from 0.27538 to 0.5. The standalone native selector went from seven failures to zero in 30 cases.
- Across six static v5 flight cards, only the −10° samples changed. Twin Porter local weight fell from 0.472 to 0.315 and drag coefficient from 0.0931 to 0.0926. Turbo Lumber changed from 0.194 to 0.117 and 0.0837 to 0.0834. Both Stiks, Big Gasser and neutral MoonRunner were unchanged.
- A separate 50 ms unpowered free response at 240 Hz changed pitch rate from 0.358747 to 0.357993 rad/s on Twin Porter (−11°) and 1.158726 to 1.156054 rad/s on Lumber (−13.25°). Basic and 61FX Stiks and Big Gasser were unchanged at −11°. Steps at 480 and 960 Hz reduced the successive pitch-rate differences. Across both versions the largest linear impulse, angular impulse and work residuals were below 4.2e−8 N·s, 4.2e−10 N·m·s and 4.8e−7 J respectively.

## Hand launch trial

The throw is ground-relative. The initial propeller solve in uniform weather omitted wind while the running model used relative flow. Subtract the new session's initial wind, including seeded turbulence, before projecting onto the shaft. Keep the existing spatial hub sample.

Fresh MoonRunner starts changed from 10590.86 to 10587.52 RPM in steady headwind (ideal) and 11380.93 to 11378.26 RPM in gentle practice (pack). Pure crosswind was unchanged. The initial RPM and continuous rotor state matched the independently sampled inflow solve in both weather modes. The pack solve still uses its reference temperature of 288.15 K. Hot and cold release equilibrium remains open.

## Scope and adoption

Linux x86-64, Godot 4.8-beta2, solver and aircraft inputs from `a438862dc`. Copies shared unrelated files. SHA-256 identities follow.

| Input | SHA-256 |
| --- | --- |
| Engine | `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564` |
| Baseline native ABI 2 | `831cd8dfb2dc0f90608dd581e1e6bc4a2a3a398ea7fd9c01ccc2a95d1d235dcc` |
| Baseline solver | `5f1fb7125483aa506d15cdb5b77d5677972c13001e8618d4bc571dcbca3122ef` |
| Combined trial solver | `0e264dfe79de6881f04ca534c4aa9dc61ac2bf5dc0b3bb0864a3185f711f60ea` |

Using the [fleet harness](../../../research/native-kernel/fleet.gd) with soft hull off, record ticks 0–60 (one warmup and 59 sample ticks). Use calm Ugly Stik trim, steady Big Gasser trim and the three hand launches above. For five additional calm trim starts, reset body velocity to 20 m/s at the angles above for 61FX, Twin Porter, Lumber and both MoonRunners. Settle tail wake where present and set MoonRunner pitch servo to −1.

All ten baseline tapes replayed exactly on each recorded backend (native and reference, `solver_changed=false`). The [candidate comparisons](../../FLIGHT-LOGGING.md#compare-a-physics-change) completed all 61 rows on the reference backend with `solver_changed=true`. Final pitch-rate changes were +0.00006556 rad/s for Twin Porter, +0.00022222 for Lumber and about +0.00001491 for each MoonRunner negative-angle case. The remaining six CSVs matched byte for byte. Replay restores the initial RPM, so launch evidence requires fresh starts. All four Stik goldens passed unchanged.

Before adoption, qualify the integrated native stage, run full affected flight cards, check companion replay and renew publication fixtures with the [required identity checks](../../plans/fixed-wing-physics-unification.md#identities-to-renew-on-each-adoption). No physical, pilot or performance acceptance follows from this study. Start individual comparisons with finite-fuel 61FX against the basic Stik and electric 6S. Compare powered roll entry and coast-down at matched lift demand before adjusting throws or damping. Follow the [per-aircraft route](../../plans/fixed-wing-physics-unification.md#per-aircraft-route) for descendants and specialist installations.
