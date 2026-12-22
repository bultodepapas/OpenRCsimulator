# Native shadows after the landing and performance review

**VQ-04b-S00/S04/S05/S07/S11 · 12 December 2026** · [Proposal reviewed](https://github.com/bultodepapas/OpenRCsimulator/tree/a781e7b89f4d99abe39dc41569fc48ea7af8ea2f) · [Application source](https://github.com/bultodepapas/OpenRCsimulator/tree/e6e15d3726db167c92e6148bd1af7262a11efedd) · [Developer checklist](../../plans/native-shadows/stik.md) · [Tests](../../../research/native-shadows/README.md)

**Decision.** Proceed with the procedural hard-shadow lab. For the first Stik flight resolve the displayed gear before optimizing geometry. Keep full raster on landing unless an RT candidate proves current deformed coverage. This review concerns the proposed renderer and its controls. It supplies no new evidence of a shipping visual regression.

The independent review covered all nine original plan files and their CPU probes. The lead checked the seven findings against pinned code, repeated all seven escaping mutations and independently reconstructed the geometry and sampling examples. The follow-up challenged the combined draft. The [earlier review](good-enemy.md) retains its own test counts and dispositions.

## Decisions for implementation

| Priority | Evidence and ruling | Required action and owning gate |
| --- | --- | --- |
| P0 for a landing RT claim | **Confirmed.** The [generator](../../../app/aircraft/ugly_stik_equipment.gd) builds two main legs in one mesh. [Flex](../../../app/aircraft/ugly_stik_gear_flex.gd) applies different displacements inside it. The prior frame sketch carried transforms without a usable channel or vertex payload. | [1a and 3.1](../../plans/native-shadows/stik.md#publish-final-geometry) publish the basis and current weights or final positions. [H05c](../../plans/native-shadows/gpu-routing.md#flexible-geometry-at-h05) rejects unrepresented motion. H05d is optional. |
| P1 · wire | **Confirmed with a numerical qualification.** A surviving hub can hide a missing wire. The worst of 64 tested phases is not a continuous lower bound. | Register the isolated wire and deliberately remove only its casting contribution. Try [bounded refinement](../../plans/native-shadows/math.md#joint-phase-and-local-refinement) only after reproducing the miss. |
| P1 · sampling | **Confirmed.** Both orientations passed every axial dropout check yet missed 20 joint positions each. | Use the CPU sweep to select GPU replay positions for B3 and Q03. A finite sweep cannot prove absence of dropouts. |
| P1 · events | **Confirmed.** A cursor could appear replayable without retained records. Repeated held snapshots could have the correct owner mask and a stale sequence. | Verify ordered IDs and payloads, fail on missing journal entries and inspect both slots. Q17/Q29 include leased recovery below. |
| P1 · receiver identity | **Confirmed as an ambiguity.** The RT instructions already require the correct hit. The general quality rule allowed an implementation to remove the primary wheel when testing its shadow. | Use [fixed sample identity](../../plans/native-shadows/qualification.md#receiver-identity) for every path. Test the kept paint and exposed dirt on opposite sides of a scissored edge. |
| P1 · boot clock | **Partly upheld.** [VQ-01c](../../plans/global-performance-visual-quality.md#gates-to-freeze-in-vq-01c) sets usable Home limits. A 4.8 s nominal intro cannot fit a 3 s unskipped relaunch. This does not establish that all warm returns play the intro. | Split [entry routes and clocks](../../plans/native-shadows/qualification.md#startup-and-return-clocks). Retain the end-to-end result even on failure. |
| P2 · CPU probes | **Confirmed.** Valid lengths, orthogonal light axes and periodic waves were insufficient evidence. | Check a signed reference rotation, time direction, moving crest, exact index sequence and explicit plain versus indexed draw kind. |

## Sampling counterexamples

**Main gear.** The shape along the leg is `t²(3−t)/2` before the rigid sleeve. A 20 mm displacement gives 0, 6.25 and 20 mm at three collinear markers. A single affine transform matching both endpoints must give 10 mm at the midpoint. Frozen and endpoint-matched errors therefore project to 71.437827 and 42.862696 mm on a level plane at 5°. These are marker sensitivities. They do not predict an output-pixel gap.

**Nose gear.** Using the first two [fuselage stations](../../../assets/aircraft/ugly-stik-60/geometry.json) at the authored axle z, the column length is 82.598377 mm. Free spring length 55 mm less ten wire diameters of 1.2 mm gives 43 mm travel. At 44 mm axial travel the bow reaches 5.785833 mm. With bow capped at 15 mm, chord shortening is capped at 6.721261 mm. At 60 mm the extra mount displacement is 10.278739 mm. These are visual equations. Keep them outside the physical contact model.

**Nose wire.** On the straight vertical section at rest, the ten-sided ring presents a width of `4 sin(72°) = 3.804226 mm` along X with the sun in the YZ plane. For a 3 m total tile and hard point sampling let w be width in pitches. Use leading edge u=i/64 and sum overlap of [u,u+w] with cells [j,j+1] whose centers hit that interval. Divide by w. There are no other blockers in this control.

| Side | Complete misses out of 64 | Minimum recovered width among those samples |
| ---: | ---: | ---: |
| 256 | 43 | 0% |
| 512 | 22 | 0% |
| 1,024 | 0 | 62.57% |
| 2,048 | 0 | 77.01% |

At 1,024 the width is 1.298509 pitches. Immediately after u=½ the recovered fraction tends to `(w−½)/w ≈ 61.4943%`. This corrects the initial continuous interpretation. The [executable control](../../../research/native-shadows/receivers.cpp) also checks u=0.5000001. The fraction describes a one-dimensional reconstruction on a straight section, distinct from image-space recall.

**Joint phases.** Translate grid centers to integers. Let (x,y) be (phase − grid point) rotated by ±22.5°. For the region `x²−xy+y² ≤ 0.595²` a hit requires at least one grid center inside. Either index 0 or 32 on the 64² phase grid gives 252 unique positions with zero misses. Both full sweeps miss 20 of 4,096 positions. Witnesses include (16,36)/64 at +22.5° and (28,48)/64 at −22.5°. The initial independent reconstruction used a 4×4 neighborhood. The C++ test needs only the four surrounding centers because the lowest eigenvalue is ½ and the maximum possible hit radius is below one pitch.

## Reproduction and review closure

The [mutation harness](../../../research/native-shadows/mutations.py) compiles one isolated edit at a time. These seven edits originally returned PASS on the reviewed commit with GCC 14.2.0, C++20, `-O1 -DNDEBUG -ffp-contract=off`.

| Mutations | New required observation |
| --- | --- |
| `lost-journal`, `frozen-slots` | Deliver events (2,2) and (3,0) in order after wrap. Sequences 66 and 67 must actually occupy the two slots. |
| `axis-jump` | At normalized (0.6,−0.8,±10⁻⁸) the signed U axis must match an independent shortest-arc quaternion rotation. |
| `water-reverse`, `water-triple` | At x=2 m and t=0.6 s the 8 m, 2.4 s travelling wave is +50 mm. Both mutations produce −50 mm. The sign agrees with [the shader](../../../app/render/lake/water.gdshader). |
| `drop-quad`, `ban-single` | Admit one plain triangle and an indexed quad with the exact six original indices. Reject contradictory stream declarations. |

**Second challenge.** With both slots leased, accept damage masks 1 and 2 then an additional bit 4 while publication is blocked. The draft refused a trusted new checkpoint. Releasing one slot then published epoch 1 with damage 7. The correct result is epoch 2 with damage 0. Install the new authority and journal immediately. Preserve outstanding bytes and retry the latest state on release. A duplicate callback cannot release a reused slot. Test both queued recovery and a release while held. A second test matches every field except epoch so coincidental damage differences cannot mask a failed epoch guard. This checks single-writer semantics only.

**Rejected objections.** The signed NED mapping, world fade identity and corrected M17 midpoint held up. The standalone hybrid executable alone does not validate every frozen M17 row. The documented combined run already compares all five rows. Keep the harness in the checklist.

**Final CPU results.** Linux x86-64, GCC 14.2.0, [documented release and ASan/UBSan builds](../../../research/native-shadows/README.md), leak detection off. Seven executables passed in each mode. All five M17 rows matched. All 91 injected faults failed with the required diagnostic and the benign iteration reversal passed. The 87,021 checks in reference.cpp are loop iterations, separate from these fault cases.

**Performance limits.** The [work counts](../../plans/native-shadows/gpu-routing.md#count-work-before-tuning) are logical comparisons. The [existing menu study](../menu-investigations/2026-12-12-menu-performance/README.md#paused-stik-presentation-on-native-physics) concerns held application presentation. Neither establishes native shadow timing. No GPU, pilot, live application or release package was tested for this review.
