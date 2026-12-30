# US-V20 · Jensen Das Ugly Stik 60 exterior audit

2026-12-30 · Stock `jensen-das-ugly-stik-60` · Baseline `485e5504d` · [Acceptance plan](../UGLY-STIK-PLAN.md) · [Authoring commands](../../assets/aircraft/ugly-stik-60/README.md)

The selected variation combines the Jensen 60-inch kit, fixed tricycle gear, two wing servos, red film and crosses, and the owner's exposed O.S. MAX 61 SF Special Edition on an O.S. 905 mount. The flight inventory still specifies the MAX-61FX. The visual changes leave simulation data, airframe contacts, inertia, propulsion laws and replay inputs for the flying aircraft alone.

## Sources and method

1. Compare both [Jensen oz1253 sheets](https://outerzone.co.uk/plan_details.asp?ID=1253) at 100 dpi with [sheet 1 metrology](ugly-stik-model-v3-metrology.md) and the [rib and wing trace](../../research/ugly-stik/model-v3/wing-trace.json). The local PDF has SHA-256 `d5a79f156901fd6ed2c7948a186d0c17e66b99b7d1e84eb8732e8e533fd056bc`. The 0.58% chord disagreement on sheet 1 and different rib enlargement on sheet 2 preclude one scale for every view.
2. Check the [owner engine and mount](../../assets/aircraft/ugly-stik-60/engine/source-manifest.json), engine and exhaust images, and [assembled drive spacing](../../assets/aircraft/ugly-stik-60/engine/engine-build.json). Use the local APC Sport 12 × 6 table `12x6-PERF.PE0` v2022-0915, SHA-256 `925184e21c1ffddba5b7156875f97450f46d1801f829d81813c9b95bf8b6d21e`, for rounded blade stations. The wood finish, bore, section profile, neck and fracture are visual estimates. The installed 14.25 mm gap takes precedence over the catalogue hub thickness.
3. Export the visible neutral assembly from [the stock builder](../../app/aircraft/ugly_stik_model.gd) with Godot's GLTFDocument. Compare baseline and candidate in Blender 5.2.2 LTS on Uranio using the same 15 orthographic views. Measure world vertices in millimetres, test triangle overlap between objects, and weld coincident vertices within 0.001 mm on temporary mesh copies to inspect seams. Verify the resulting model again in Godot, including moving and parked configurations.

## Findings and decisions

| Area | Finding | Action |
| --- | --- | --- |
| Fuselage | The sheet 1 widths at F4, F5 and F6 are about 103.4, 95.5 and 76.2 mm. The independent width residual is 1.27 mm, within the scan uncertainty. | Keep the box taper, hatch, ply firewall, wing seat and crossed bands. F1 stays 176.276 mm ahead of the wing leading edge. |
| Wing | Each root crossed the centre plane by 1.162 mm on one face and stopped short on the other. The traced nose had a sharp first segment. | Mitre W1 to meet the centre plane after rotation. The regression probe checks emitted vertices because collision faces round coordinates by up to 0.05 mm. Round the nose with a vertical tangent and retain each measured station. The 1,524 mm developed span projects to 1,522.1 mm at the estimated 2.86° dihedral. Chord remains 304.8 mm. |
| Ailerons | The sine wave continued across areas where the drawing is straight. | Use ten shallow arcs per side from 138 to 585 mm. Pitch is 44.68 mm and depth is 4.1 mm. Preserve the plain inboard strip, raked ends and hinge clearances. |
| Tail | The straight elevator missed four arcs per half. Rounded edges ended against a single tall quad, leaving 14 non-manifold edges each on the stabilizer, fin and rudder. | Add 45.72 mm pitch and 4.5 mm depth within the 558.8 mm horizontal span. Match the height samples on each end face. All four tail meshes now have zero non-manifold edges after the weld. |
| Tail linkage | The elevator and rudder horn bases sat 33 and 22 mm **ahead** of their pivots on the fixed surfaces. Their rods still closed, hiding the error. | Seat the 20 mm feet 17 and 15 mm aft respectively. Put each clevis over its hinge. [Control checks](../../app/aircraft/verify_controls.gd) probe the actual brass against the moving sheet at both ends. |
| Engine and drive | Retain the owner's crankcase, fins, carburettor, mount, silencer and lines. The former 19.6 mm thick solid hub covered 6 mm of the driver. | Bore the 25.4 mm wide hub and fit both faces to the driver and washer within 0.02 mm. The shaft stays 5 mm below the datum. [Mesh checks](../../app/aircraft/visual_checks.gd) also probe the intake, exhaust and firewall. |
| Propeller | At 75.34 mm radius the old chord was about 40.5 mm. | Loft 14 blade stations in Blender. At that radius use 25.13 mm chord and 19.38° twist. Keep 304.8 mm diameter, opposed blades, wood grain and separate broken ends. |
| Gear | The drawing and installed contact stations disagree. A count-based parked reduction missed the front support by 10.93 mm. | Retain the tapered 0.090 in aluminium plate, wire and spring, 69.85 mm nose and 76.2 mm main wheels. The [parked baker](../../tools/scenery/bake_parked_aircraft.gd) rejects reductions that lose an original tread support beyond the existing 10 mm limit. |

Extending the elevator tip to 49.5 mm aft of the hinge as suggested by the scan produced 21.6 mm of worst-case visible ground penetration. The accepted contour keeps a slight flare within 36.83 mm, giving **9.5 mm** against the existing 12 mm threshold. A full flare would require separate contact review. The parked assembled wheel coordinates are recentered with the recooked mesh, including a 43.46 mm longitudinal shift from the legacy reduction. The spacing is unchanged. The parked collision boxes retain the previous fit to within 1e-15 m of serialized precision.

## Verification and limits

- The neutral exterior increased from 176,364 to 179,954 triangles across 89 mesh objects. Two previously isolated objects (elevator and rudder) now touch their fittings. This intersection check cannot certify clearance or structural strength. The engine's separate castings and internal lining have open boundaries. The assembly is a game asset, unsuitable as a sealed manufacturing solid.
- The [propeller generator](../../assets/aircraft/ugly-stik-60/engine/build_propeller.py) rebuilt byte-identically. Reimport checks passed for orientation, closed edges, volume, diameter and seat. The saved Blender review scene reopened with 18 packed images, 15 cameras and all control pivots.
- Pinned Godot 4.8 beta 2 passed 955 visual checks including 71 poses, 451 control checks, 46 contact checks with 120 exact replay rows, and 30 electric overlay checks. Gear flex, blur, strike recovery, shadows, grain, film mips, paint, FPV mounts, tail downwash and Club pits passed targeted checks.
- Uranio captured 28 simulator views at 1920 × 1080 in OpenGL Compatibility on an RTX 3060 Ti. The parked checks passed at 21,088 assembled and 20,061 service triangles. The shared reduction was also checked with the GP Extra 300S. These are geometry checks. No frame-time benchmark, full suite or pilot evaluation was run.
- Existing paint templates retain the same UV projection. Regenerated Workshop descriptors follow the new model identities. Older pinned variants, exports and drafts may require recreation as described in the [asset guide](../../assets/aircraft/ugly-stik-60/README.md).

## Remaining evidence

Before claiming a match to a particular build, measure its shaft line, installed driver and washer, wing incidence and dihedral, aft corners, loaded axle stations and actual horn locations. Compare square-on views with a scale in the same plane. Review the underside markings and wear with the owner. Keep any change to the flight model or contact envelopes in a separate, measured step.
