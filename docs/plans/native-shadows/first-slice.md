# First implementation slice

**VQ-04b-S00/S01/S03/S11 · In progress 0.1 → 1.1 → 1.2 → 1.3** · [Backlog](work-packages.md) · [Scene and device contracts](implementation.md) · [Qualification](qualification.md)

Start with a repeatable answer to one question. When the same wing crosses the edge of a shelter, which surface loses direct light on the first draw? Establish that answer before fitting cascades, simplifying the aircraft or comparing frame times. The [runnable lab](../../../native/README.md) covers the CPU tape, two-sided ray checks, M01–M17, a one-slot Vulkan window, [windowed and offscreen Metal](../../../native/README.md#window-feedback), hard and manual PCF comparison, and the first hard wing split. Keep the [research checks](../../../research/native-shadows/README.md) independent.

The device proof samples known pixels in a fixed horizontal scene. It waits for submission completion before reuse. Complete asynchronous retirement, structured evidence for missing and failed views, the error analysis, additional geometry controls, sustained Metal presentation and remaining physical device checks before closing the corresponding gates. The live provider remains open.

## Freeze the comparison

Record the exact checkout, dirty paths affecting the run, input and executable hashes, host, driver, active renderer, display chain, sampling, exposure, clock and view. Follow the [pair rules](work-packages.md#pair-admission). Compile the independent CPU reference without fast math or contraction. Keep the analytic expectations below outside the candidate writer, fit, loader and shader code.

| Review | Smallest change to accept | Keep open |
| --- | --- | --- |
| 0.1 · QA | Hand-computed hits below, a binary64 ray versus triangle oracle, two views and an immutable manifest. Demonstrate that a wrong roof height fails. Run the original eleven programs, ordering check and mutation controls. | Installed aircraft and device precision |
| 1.1 · Core | C++20 writer and bounded reader, immutable CPU frame, canonical round trip and negative cases. Prove the CPU build on a runner without a graphics SDK. | Raster and presentation |
| 1.2 · Platform | One backend at a time, one slot, fixed fit, unfiltered depth and one linear receiver pass. Show Off, hard and a rejected allocation in a window. Inspect link closure and the actual loaded modules. | Second backend until independently exercised, multi-slot retirement and display latency |
| 1.3 · Rendering | Read back identity and visibility asynchronously. Add manual 2×2 comparisons in a separate change after hard passes. Check orientation, coverage, linear terms and negative controls. | Cascades, real assets, live flight and budgets |

Run 0.2 timing admission and [1a provider inventory](implementation.md#admission-of-a-live-producer) in parallel. Neither blocks the CPU proof. A single working backend can continue lab work. Keep the interface provisional through both API tests. A missing live provider blocks the installed Stik and fleet work.

## Analytic scene for 0.1

Use [render coordinates](math.md#coordinates-and-stable-bounds) in metres. Start with two-sided opaque quads, upward normals on horizontal receivers, no fog, no cloud, no indirect bounce, fixed linear exposure, no jitter, AA or history. Use a unit white direct term on an unobstructed horizontal diffuse patch and add a constant 0.125 grey ambient term independently. Include a separate emissive-only patch. Fix the ray toward the light to `L=(1,1,0)/√2`. A point at height h projects to receiver height r along −L at `x' = x − (h−r)`, with z unchanged.

| ID | Geometry | Role |
| --- | --- | --- |
| 1 | Runway at y=0, x and z each in [−12,12] | Receiver |
| 2 | Roof at y=2, x in [1,3], z in [−2,2] | Receiver and blocker |
| 3 | Horizontal wing at y=4, x in [3.5,4.5], z in [s−1,s+1] | Moving blocker |
| 4 | Emissive patch at y=0.01, x in [−5,−4], z in [4,5] | Constant red (1,0,0), excluded from blocking |

For a receiver point P cast a ray from P toward L, excluding its own primitive at the origin. Report the closest positive blocker and all blocking IDs for diagnosis. A depth map seen from the light stores the **light-side** surface, which can differ from the first blocker seen from P. Never compare these IDs as if they meant the same thing. Require binary hard visibility and the following results strictly inside the quads. Offset all four probe points by +0.125 m in z for the interior check to avoid diagonal ties. The table gives their nominal centres.

| Receiver probe (x,y,z) | Wing centre s=0 | Wing centre s=4 | What a failure isolates |
| --- | --- | --- | --- |
| R (2,2,0) | 3, blocked | Clear | Flattened roof or stale wing |
| G (0,0,0) | 2 then 3, blocked | 2, blocked | Lost roof or double attenuation |
| T (0,0,4) | Clear | 3, blocked | Stale region or clipped caster |
| C (−2,0,4) | Clear | Clear | Wrong direction or unrelated dimming |

At half strength, the direct term at G is 0.5 in both poses. With ambient the linear value is 0.625. At full strength the blocked result is 0.125. Off with the beam present yields 1.125 everywhere on these receivers and zero shadow passes. With the beam removed the result is 0.125 everywhere. Preserve the emission in every arm. Change only the wing's shadow eligibility for a second pair, retaining the same camera hits. Never read hidden ground through the roof to score a visible image.

Use a top-down orthographic view from (0,16,0) with up −Z, width 32 m, 16:9 aspect, near 0.1 m and far 40 m. Repeat with up +Z at 1920×1080. Check the projected probe pixel centres against their actual surface intersections. For an off-screen control narrow the first view to width 5 m centred over T. The wing is outside the eye frustum and must still block T. Begin with a fixed light volume enclosing all vertices with margin, 1024² D32F where supported and no culling. Record the exact padded bounds, depth encoding and selected format. Derive an error bound for the uploaded transforms and format before testing edges. For interior binary checks require exact IDs and bits. On a linear FP32 diagnostic target require absolute error ≤0.00001 per channel for these normalized terms.

Then move through s=0, 1.5, 2, 2.5, 4 and back. Compare cuts on both sides of the roof edge to the independent oracle. Classify exact geometric ties separately. Test a hold, same-tick eligibility change, removal and restore with a fresh epoch. Add the [hinge, fence, wheel and mask controls](work-packages.md#start-with-a-failure-that-matters) individually after the four probes pass. Repeat at 5° with the receiver extent and fit recomputed for the longer footprint. Preserve the analytic 45° answers only for the original scene.

## Deliverable interface for 1.1–1.3

Follow the [build and test commands](../../../native/README.md#build-and-run) in a disposable directory. Use `SHADOW_DEVICE=none`, `vk` or [`metal`](../../../native/README.md#metal-on-apple-silicon).

- **CPU.** Register separate CTest cases for hand-derived hits, M01–M17, admission, round trip and failure injection. Make `shadow_tests` produce a canonical tape and its SHA-256 as a test fixture. Replay those same bytes in every arm. An independent reader must reject a corrupted digest and reject malformed records even after the digest is recomputed.
- **Tape.** Freeze one annotated byte example with the first reader. Follow the [v1 header](implementation.md#in-memory-contract). Use little-endian fixed-width integers, IEEE binary64 geometry in this fixture and byte offsets from file start. Declare each chunk's kind, offset, length, count, stride and digest. Check file size and count caps before allocation, then containment, disjoint spans, exact required kinds, uniqueness and references. Reject trailing unaccounted bytes, cycles, stale handles, NaN, invalid winding metadata and overflow. Preserve the last accepted installation and count zero GPU work for a rejected replacement.
- **Device.** Build `shadow_lab` with the chosen SDK and offline shader artifacts. Run the same tape in Off, hard and manual 2×2 modes, then force a missing pipeline and a rejected depth allocation. Report unavailable separately from failed. A fallback cannot satisfy a test for its requested mode. Repeat one run with an obsolete readback tag and one with only the sampling Y axis inverted relative to rasterization. Require the intended diagnostic in each case.
- **Evidence.** Emit one run manifest and one row per expected view and sequence, including failed or skipped submissions. Key by run, world epoch, render sequence, view, light, mode, pass and physical resource generation. Join the input digest, accepted operation, actual device, owner IDs, fit, submitted and executed counters, completion token, probe IDs, raw depth, linear terms, status and reason. Reject duplicate or missing rows, stale completion and nonfinite measurements. Preserve acquired, submitted, presented and observed-display states separately. Archive the first mismatch with its reproducer. Keep bulk buffers outside Git.

Close only the tested slices of Q01/Q02/Q04/Q18/Q23/Q38. Start 2.1 on the same inputs with forced full redraw. Use [the Stik gate](stik.md) for 3.1 and [the hardware protocol](qualification.md#comparison-design) for any speed claim. A lab failure must leave the existing flight package, saved settings and simulation untouched.
