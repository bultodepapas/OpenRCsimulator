# Aria 27 · second independent vehicle art audit

Reviewed 2026-12-29. This report describes the **revision B** visual master before corrective edits. SHA-256 of `Aria-27.blend` was `f13cb6a34b2bf3df09d565221b10f82ad5cf6f1b40f168cefd2e2b84d7d1da2a`. All file and line references use the frozen B generator. Coordinates are millimetres in design order (starboard X, station aft, Z up).

**Decision.** Keep the deep moulded shell, the long blue hatch, the red shoulder and white field, the black-blue belly and the asymmetrical upper-wing identity. The most valuable improvements are a proper seat for the gear, consistent external fittings in both views, and a more readable gold race number. The editable master warrants a separate lightweight exterior if intended for interactive use.

## Evidence and scope

- Opened the actual file in Blender 5.2.2 LTS in background mode on Megatrón with factory settings, auto-execution disabled and one thread. Evaluated the dependency graph, collected the world triangles, object parents, layers, material assignments and UV loops, checked signed volumes, edge direction balance, driver evaluation, selected skin clearances by first-hit rays, and candidate triangle crossings by BVH. Included the evaluated lettering in the cost figures. Did not save the scene.
- Examined the B sheets and individual images. The 24 views were portrait, rear, profile, right, front, aft, plan, belly, nose, open, gear, tail, drive, transmission, installation, radio, wing, servo, service, exchange, sockets, servobay, deflection and register. Also inspected the two grey renders, two reflection-stripe renders and all four isolated attitude images. Close inspection used the original profile, right, plan, nose, tail and register frames. The sheets repeat several views. The exploded register deliberately translates the right panel by 124 mm (`register.py`), so its suspended parts do not establish a broken assembly.
- Compared the supplied Glacial, Proteus WC, Sensation and Evolaris photographic sheets against the [photo index](../../photos.csv). Glacial 03–04 support a deep polished shell and a clean wing entry, 08–10 and 19 support broad underside bars different from the upper graphic, and 35–40 illustrate thin composite edges and dark local reinforcement. Proteus 57 has a clear root-to-tip sweep and well-separated accent colours. Sensation 58–59 and Evolaris 60–62 reinforce the importance of large contrasting fields. These are proportional and finish references. No camera or lens calibration supports copying their dimensions from the photographs.
- Blender's stock camera is Portrait, orthographic width 2,236.6 mm at 2560 × 1440, clipping at 5 mm and 45 m. At 1920 × 1080 that width gives 0.858 px/mm. Explicit widths give 1.98 px/mm in nose, 1.70 in tail and 3.12 in register. A fine edge in the close-up may therefore occupy less than one pixel in portrait. No Godot integration, device timings, pilot acceptance, flight or manufacturing claims follow from this study.

## What holds up

Both profiles show the same aft-rising lower ribbon, with readable left-to-right lettering on each flank. Plan shows upright ARIA on port and 27 on starboard. The front and aft views show consistent staggered planes and strut splay. The apparent contraction of the far lower tip in portrait is projection. The continuous leading-edge glint, symmetric red ends and white return on the spats are convincing. Keep the physical hinge break, spinner gaps, nose gasket, canopy lip and the cheek inlet's rolled edge. Faint raised lettering in grey clay agrees with the geometry. Sampled outward vertices of the upper-wing lettering clear the painted foil by 0.320–0.342 mm, the starboard flank graphics by 0.319–0.330 mm and starboard nose crest by up to 0.366 mm. No missing samples in those groups.

The stripe images show a generally clean long highlight on the main side. The tighter lines on the crown and fin root and the interrupted reflection at the fixed tail joint merit a slower look during future edits. The fin and fuselage are intersecting shells (`markings.py` 9–30, 82–123). There is no proof of tangent continuity across their joint. The narrow trough under the lower wing in bow clay follows a separate part and its shadow. Avoid reshaping the side from that shadow alone. The service, equipment and transmission views reward proximity with nested links, cooling ribs, keyed plugs and distinct alloy, brass and rubber. Preserve the blue moulded canopy as painted composite.

## Findings and acceptance checks

Severity reflects impact on this visual master. High means a visible assembly or articulation discrepancy. Medium covers detail, readability or reuse. Low covers off-axis or authoring limitations.

### D01 · High · Exposed mounting stock

First hits from below on the assembled fuselage skin place the outside corner of `Gear pad` **17.07 mm** below the skin at (52.76, 489.30, −154.10), and the two tan `Gear attachment angle` pieces up to 6.29 mm below it near station 491. The dark landing-gear mount can legitimately overlap the shell. Its rectangular stock and tan side pieces have no fitted transition. The cream `Tailwheel ply doubler` reaches 7.02 mm outside at (−10.85, 1791.4, −77.95). The wedge is visible above the tail spring in tail, around x1117 y789. See `body.py` 159–163 and the gear close-ups.

Shape the internal backing to the inner laminate and keep a deliberate dark saddle wherever the spring needs an external seat. Accept when underside rays outside the intended saddle find paint before raw backing, the spring still seats against the mount, and both gear close-ups show a continuous edge without tan corners.

### D02 · High · External hardware changes with view layer

`build.py` 111–118 drops groups 05–08 from Exterior. This removes all six 9 mm lock surrounds, quarter turns and alignment marks, plus visible hinge parts in `wings.py` 149–153 and 251–263. The quarter turns actually stand 1.24–1.31 mm proud of the painted underside. The group switch also removes the gear pad. Separate externally visible fittings from ribs. Accept when the lock and hinge sets remain present on both layers, the underside comparison shows no missing support and hidden ribs have stayed excluded.

### D03 · High · Rudder hinge geometry

The five 4 mm diameter hinge spools at station 1830 occupy stations 1828–1832. The fixed skin ends at 1829, the lower closeout at 1828.8 and the moving skin returns to 1830.4 (`markings.py` 41–48, 70–74, 111–119). The same overlap recurs at each hinge. The narrow dark seam is appropriate. Metal passing into the skin is avoidable. Fit a smaller axial pin with alternating bearings on distinct leaves. Require positive radial skin clearance, an attached fixed pin, separated rotating and fixed leaves, and no pin or bearing crossing either skin at neutral or over ±30°. Keep the visible knuckle rhythm.

### D04 · Medium · Side number almost disappears in the port highlight

`markings.py` 207–226 paints both 34 mm side numbers in the same gold as the piping. The nominal 29 px glyph height at full side view is adequate. Tonal separation varies. In the profile crop (1328,489)–(1368,517), 10th to 90th percentile luminance ratio with a 0.05 offset is **1.30**, against **2.31** in the corresponding right crop (980,496)–(1020,524). These are approximate image measurements using RGB raised to 2.2 and standard luminance weights. The dark 78 mm wing number survives the plan view. Keep the gold identity, with deeper brass or a fine dark edge on the side figures. Accept when each original side crop reaches 2.0 under matched lighting and both digits stay discernible downsampled by half. Verify no new enamel overlap.

### D05 · Medium · Carbon weave and texture mapping

`studio.py` 53–81, 210–223, 287–290 and `drive.py` 78–114 use two checkers. Object-space carbon gives a 1.96 mm cell cut by the changing normals of a bore. The 1.26 mm bias weave on adjacent rods gives noticeably different scale and direction at the register joint. A checker with abrupt square height changes looks like inlaid tiles there. Tube caps inherit a constant longitudinal coordinate, collapsing UV area. On `Floating joiner`, 75 of 156 triangles fall below 0.001 UV-to-physical area ratio, with a median of 1.001 on the full mesh. Each front blade has 1,440 bias triangles with median ratio 0.980, minimum 0.073 at steep curvature and opposite UV signs on the two faces. That mirroring suits repetitive fabric. Do not use those coordinates for independent lettering.

Use a common pitch, developed bias on the exposed sleeves and tube walls, planar cut ends and restrained smooth highlights. Require a visible continuation around the curved wall in register, a clean end face, no near-zero mapped area on the plain joiners and no conspicuous checkering at portrait size. A subtle satin fallback should carry blade contrast without procedural microdetail.

### D06 · Medium · Inspection residue and delivery cost

Four `Servo entry` cutter objects remain in groups 06 and 07. The branch at `wings.py` 161–171 misses the relevant rib station, so these helpers never enter `studio.finish_cuts()`. They are inside near the access opening. A ray through that opening reaching the far foil is not evidence that they protrude. Create tools on demand or explicitly retire unused tools. Require zero cutter objects after reopening, an open access bay and no change to the lead routing.

| Layer | Aircraft renderables | Evaluated triangles | Used object and material pairs |
| --- | ---: | ---: | ---: |
| Complete | 1,966 | 1,070,042 | 2,129 |
| Airframe | 1,844 | 508,246 | 1,886 |
| Power and radio | 538 | 176,888 | 550 |
| Exterior | 596 | 722,016 | 749 |

Studio excluded. These are geometry and material counts, not measured draw calls. Complete has 544,605 evaluated vertices, 26 aircraft materials, zero image datablocks and 12,760 triangles from 30 equipment text curves. Only 132 of 1,936 meshes have UV layers, including collateral Boolean attributes. Only 21 use the UV-based bias weave on actual triangles. Solid colours and geometric decals work without a general atlas. The paired shells alone cost 133,452 triangles, the three horizontal panel groups 263,884. Exterior still carries inner returns and mechanisms.

Preserve the detailed master. For a desktop exterior keep separate moving nodes, retain returns visible through gaps and merge static colour-compatible geometry. For mobile omit enclosed wiring, laminate and hardware below a pixel, simplify cross-sections first on flat colour fields, and retain red tips, the crest, twin rotors, controls and the lower bars. Compare both derivatives at 1920 × 1080 with matched framing, open and closed silhouettes where supported and backface culling. Target no more than one pixel of silhouette drift at the intended switching size and report actual triangle, material, memory and timing results before claiming a gain.

### D07 · Low · Numerical sensitivity and operation

All 1,936 mesh objects had positive signed volume, positive transform determinant and balanced directed triangle edges. Text evaluation returns split boundaries on the 30 extruded font objects. Keep the source curves editable and check converted labels separately. On a millimetre position snapshot rounded to float32, disjoint BVH pairs appeared near the Shell R joiner opening (79.274, 512.049, 155.815) and Engine cover R inlet. Re-solving their triangle edge intersections gave maximum segment lengths 0.000592 mm and 0.00000021 mm. These are precision-sensitive candidates at apertures, invisible at review scale. Retest full-precision geometry before altering a surface and reject reproducible crossings at display scale.

The nine drivers evaluated valid, including front input +0.28 radians giving rear −0.28 and motor +1.085. Sampled hinge inputs moved the corresponding servos. All four layer presets have their visible geometry parents. Only Complete is enabled for rendering. Retain this behaviour and verify the seven axes, F12 composition and hatch access after changes. These checks do not certify constant linkage length.

### D08 · Low · Distant identification

The four square attitude captures in order show upright, belly, inverted and top. With a 60° horizontal field and 1,920 pixels the 1,994 mm length projects to about 22.1 px at 150 m and 11.1 px at 300 m. The upper span gives 19.5 and 9.8 px. At 300 m even a 55.5 mm letter occupies only 0.31 px. The navy keel, broad pale dorsal field, bright tips and staggered bars must carry the distinction. Preserve those areas through filtering, compare all four poses over light and dark backgrounds, and leave actual recognition to a controlled pilot check.
