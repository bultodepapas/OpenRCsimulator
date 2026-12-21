# FWU-40 · Can strip drag explain the sideslip exceptions?

21 December 2026 · `spanwise-drag-v1` · [Reproduce](../../../research/fixed-wing-unification/README.md#fwu-40-strip-loads) · [Decision](../../decisions/flight-models.md#give-every-airplane-the-same-physical-baseline)

**Keep both projections offline.** They bring all five exceptions inside the default bands, but the same comparison admits very different drag allocations. The F4U exposes the risk of applying whole-aircraft drag at the wing.

## Experiment

Use each of the 20 base catalog files at its start-speed level trim. Hold elevator fixed, other controls neutral, zero rates, still air, no propwash or propulsion. Compare the [attached and local aerodynamic loads](../../../app/physics/aero.gd) separately, before blending. Follow the [lateral test](../../../app/tests/test_lateral_regime_consistency.gd) for body axes, CG moments, dynamic pressure, reference area and span. Differentiate centrally at ±0.25° and repeat at ±0.125°.

For each strip with CG arm `a`, area `Sᵢ` and local velocity `(u,v,w) = V + ω × a`, retain the section-plane speed `Vp = sqrt(u² + w²)`. Add only

```text
Y = −½ ρ Vp Sᵢ C (1 − separation) v
Δmoment = (−a.z Y, 0, a.x Y)
```

The **profile** proxy uses `min(aircraft CD0, strip CD)`. **Total** uses the whole strip CD, including induced drag and any separated contribution in the transition. Both fade to zero at full separation. Zero lateral velocity or zero section-plane speed leaves the local result unchanged. The force dissipates power `Y v ≤ 0`. Neither projection supplies a physical answer for pure spanwise flow or separated crossflow.

## Attached comparison

Derivatives per radian at the larger step, rounded to six places. The Stik is the reference. The other rows are the production exceptions.

| Airplane | Slope | Attached | Local | Profile | Total |
| --- | --- | ---: | ---: | ---: | ---: |
| Ugly Stik | CYβ | −0.536408 | −0.500459 | −0.543858 | −0.546555 |
| Mega Stick glider | CYβ | −0.279263 | −0.239348 | −0.282748 | −0.283002 |
| Mega Stick biplane | CYβ | −0.203022 | −0.177375 | −0.205585 | −0.205714 |
| MoonRunner X99 | CYβ | −0.319305 | −0.275068 | −0.313783 | −0.324331 |
| P-51D | Cnβ | 0.047138 | 0.052229 | 0.051638 | 0.051462 |
| F4U | Cnβ | 0.041105 | 0.045909 | 0.045142 | 0.044912 |

At each step both projections met all 60 default derivative bands (CYβ, Clβ and Cnβ across 20 airplanes). Local alone missed the same five each time. The limit is 10% of the attached magnitude with floors of 0.01 for force and 0.002 for moments. Halving the step changed any slope by at most 0.000053 per radian across the four methods. Steady roll helix was checked only for the existing laws.

## Where the force acts

The [F4U drag estimate](../../../research/f4u-corsair/F4U-07/derivation.md) gives the wing 0.0116 m² out of 0.0375 m² before the common excrescence factor. Tails, fuselage, cowl and cooling account for the rest. All sampled trim strips here have CD above CD0 and zero separation. Scaling the profile projection therefore scales the yaw correction linearly.

At 0.25°, the upper Cnβ limit is 0.045216. Reaching it takes `(0.045909 − 0.045216) / (0.045909 − 0.045142)`, about 90% of the profile correction. The estimated wing share of 31% gives 0.04567, outside the band. The same check at 0.125° needs about 89%. These are sensitivity estimates. The build-up does not measure lateral drag.

The [Mega Stick generator](../../../research/mega-stick/build_aircraft.py) also includes struts and interference in biplane CD0. Moving all that drag to wing stations risks assigning the wrong moment or counting forces already present in the body model. Resolve component drag and force locations independently before changing the local law or removing exceptions.

## Verification and limits

- Linux x86-64, flight sources and data at `00152938f`, pinned Godot `4.8.beta2.official.cafc17a19` on Primis, reference GDScript. The checked lateral, strip antisymmetry and wing-body roll tests passed 155, 140 and 40 checks respectively. Both changed scripts parsed.
- Standalone GCC 13.3 on Linux matched 1,680 strips (20 airplanes × 14 states × 6 strips). Inputs include trim slopes, zero slip, signed rates and ailerons at trim and α = 0.3, ±0.8 rad, and pure spanwise motion. The last cases check algebra only. Section CL, CD, separation and aft shift come from the reference. C++ reconstructs the local velocity, control and incidence angle, chord-dependent pitch couple, forces and moments. Angles agree modulo 2π within 2 × 10⁻¹² rad. Loads compare by exact numeric equality. Truncation and a one-bit change to a projected force both failed.
- The C++ checks include the flat-wing answer `CY = −CD cos β sin β` at fixed speed, and rotational power after subtracting free-couple work. With 40 m/s forward speed held fixed, the constrained lateral solution is `v(t) = 3 exp(−20t)`. RK4 over 0.1 s at 240, 480 and 960 Hz gave final speed errors of 3.50 × 10⁻⁷, 2.11 × 10⁻⁸ and 1.30 × 10⁻⁹ m/s. Work residuals were 2.35 × 10⁻⁶, 1.43 × 10⁻⁷ and 8.79 × 10⁻⁹ J. Impulse and work also agreed with the analytic changes to within 2 × 10⁻⁷ N s and 3 × 10⁻⁶ J.
- Geometry checks use the [Stik aileron root](../../../assets/aircraft/ugly-stik-60/geometry.json) for a linear partial-span angle average and [F4U elbow and tip heights](../../../assets/aircraft/f4u-corsair-250/geometry-r59.json) for opposite roll arms. With the Mega Stick's gap and stagger, two equal strips give cancelling side forces and a nonzero damping couple. The catalog comparison keeps the current equivalent biplane wing. MoonRunner uses its installed swept arms and elevon coverage. All section planes remain parallel to body XZ.
- Still open are nonlinear partial-control equivalence, local sweep and gull orientation, interacting wings, wake sampling and an independent force allocation. The experiment does not qualify the native flight backend, full-tick integration, pilot handling or performance. No flight settings, replay identities or goldens changed.

SHA-256 of the generated comparison and little-endian samples

```text
a1aa50da441985a0215ce220ef57e6101106d5c4133fa69432cc185e5338a0ab  derivatives.csv
c057dc159ac07267ecaa9db89559b2634001bddaa50a85149a7e953826624a4e  strips.bin
```
