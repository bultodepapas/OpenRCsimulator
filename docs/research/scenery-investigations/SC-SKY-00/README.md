# SC-SKY-00 · Native sky review and executable checks

**12 December 2026 · First numerical review. Start with the [combined audit](../SC-SKY-REVIEW/README.md) and qualify the shared host before either slice.** Build a single balloon in a surveyed steady corridor and a forced daylight jet in clear sky. Defer automatic handoffs, layer returns, cloud support and default enablement. [Host and delivery sequence](../../../SCENERY-PLAN.md#native-sky-passes) · [Balloon specification](../../../plans/ambient-balloon.md) · [Jet specification](../../../plans/ambient-airliner.md)

A fresh-context Astra 6.3 reviewer challenged the [original candidate](https://github.com/bultodepapas/OpenRCsimulator/tree/7c3b871a6931bf37eafd4a147465b72aa81997a3). The lead checked the findings against [main e6e15d37](https://github.com/bultodepapas/OpenRCsimulator/tree/e6e15d3726db167c92e6148bd1af7262a11efedd) and ran new counterexamples. A second Astra 6.3 pass added independent coverage and straight-ribbon tests. The findings below concern design and arithmetic. No production feature was running.

The [night follow-up](../SC-SKY-NIGHT/README.md) rechecks lighting, masks and the RT paths at a0a1570. Use the [current host sequence](../../../SCENERY-PLAN.md#native-sky-passes) for attachment and budgets.

## Run before implementation

From the repository root on Linux x86-64 with GCC 14.2, Python 3.9+ and Bash, run

```bash
bash research/scenery/verify.sh
```

The [runner](../../../../research/scenery/verify.sh) now builds eight C++17 programs including the [flyby](../SC-FLYBY-00/README.md) with warnings as errors and contraction disabled. It compares optimized and AddressSanitizer plus UndefinedBehaviorSanitizer stdout on the same host, verifies a sanitized balloon sweep, and checks the scenario inputs and interactive data arrays, including the [firefly playback and field checks](../SC-FIREFLY-00/README.md) and the [rainbow table](../SC-RAINBOW-00/README.md). Leak detection is off. Intermediate files live in a temporary directory. Expect `PASS offline checks only`. Cross-platform floating-point results need tolerances and a supported native build.

The [pass tests](../../../../research/scenery/PassLab.cpp) challenge stale publication stamps, hidden and held refreshes, batching, expiry, clock overflow and route continuity. These are contract examples. A local stamp test cannot prove a scene callback meets that contract. Exercise the actual bridge separately.

## Balloon review

Source lines refer to the [proposal before correction](https://github.com/bultodepapas/OpenRCsimulator/blob/7c3b871a6931bf37eafd4a147465b72aa81997a3/docs/plans/ambient-balloon.md) and the original [lab](https://github.com/bultodepapas/OpenRCsimulator/blob/7c3b871a6931bf37eafd4a147465b72aa81997a3/research/scenery/balloon/BalloonLab.cpp).

| Finding and evidence | Decision and regression |
| --- | --- |
| **B1 · Early retirement.** Plan 73, 89 and 97. The path test at 411–440 stopped tracking the old slot at 118,400 while the picture was 12 ticks behind | Keep marker, deadline and retirement separate. `delayedTransfer` checks 1,440 brackets across 12 motion phases, 24 accepted ticks and five fractions including 1. The original terminal pair is 118,392 and 118,404. At pause fraction 1 a zero-weight slot can still be retained. Use the integer release at 118,412. Replay queued frames and a paused reset in engine |
| **B2 · Short proof.** Plan 96–113. Lab 528–546 follows a successor through the blend only. A 60 s rolling forecast can succeed with 80 s remaining even when admission needs 90 s | Reject that case. Require at least 90 s plus uncertainty and drain and a proven solo exit. Test exact deadline and one tick short. The 52/64 experimental count in the [older study](../SC-BAL-00/README.md) is a timing result only |
| **B3 · False parity.** Both [native weather](../../../../research/native-kernel/src/nk_weather.hpp) and [FlightSession](../../../../app/sim/flight_session.gd) clamp interpolation to supplied endpoints | A sample at tick 12 with window [10,11] returned a plausible 2 m/s. The [new lab](../../../../research/scenery/balloon/BalloonLab.cpp) rejects it and gets 3 m/s from [11,12]. Reject stale source stamps even when timestamps coincide at reset. Validate the real accepted interval in the native bridge |
| **B4 · Allocating boundary.** [WeatherBinding](../../../../research/native-kernel/src/nk_weather_binding.hpp) constructs a vector and result array in `weather_component`. [Provider identity](../../../../app/sim/native/weather_adapter.gd) rebuilds and compares detached data | Use bind-time validation and storage, typed sampling and a saved scalar endpoint. Instrument allocations at activation, ordinary steps, simultaneous boundaries and teardown |
| **B5 · New moving wind.** Main advanced 23 commits. [Spatial weather](../../../../research/native-kernel/src/nk_spatial_weather.hpp) now includes a transverse band | At h 105 m and t 245 s the [authored exercise](../../../../app/data/scenarios/traveling_crosswind_final_v1.json) gives −4.1 m/s north at E 245 m and −2.1 at E 0. Epoch +100 at t 145 gives the same peak. The C++ probe supplies coefficients directly. The [checker](../../../../research/scenery/balloon/check.py) checks the relevant JSON values. Native admission, decoder refusal and GDScript parity remain open |

Re-running the older experiments before and after these edits on the reconciled headers produced identical bytes for trace, box, sweep, slow and fine CSV files. Nominal hull clearance with at least four turns remained 204/600 at 20 and 40 Hz, 201/600 at five-second decision intervals. All four embedded arrays matched. The route survey, swept hull test and visual exit are still required.

## Airliner review

The [earlier plan](https://github.com/bultodepapas/OpenRCsimulator/blob/7c3b871a6931bf37eafd4a147465b72aa81997a3/docs/plans/ambient-airliner.md) lines 24–28, 48, 66–76 and 87–100 motivated these tests. The [current lab](../../../../research/scenery/airliner/AirlinerLab.cpp) retains the original 18,432-pass distribution and [camera fixtures](../SC-JET-00/README.md).

| Finding | Measured result and change |
| --- | --- |
| **J1 · Missing fragments** | At 64 subpixel offsets for each of six rotations, sample centers missed the 1.657 × 0.611 px rectangle in 106/384 cases and the 8 × 0.31 px rectangle in 172/384. A fixed half-pixel pad still missed 214 and 698 overlapping pixels. Edge-normal support conserved total rectangular area within 1.4 × 10⁻¹⁵ px² with exact square clipping. Test the filtered silhouette and shader on real devices |
| **J2 · Excess geometry** | Test a constant transverse axis and linear width at t = 45 s, offsets 9/12/24 km, east and west courses, calm and four 50 m/s cardinal winds, vertical FOV 6°, 50° and 95°. Across 130,386 on-screen center stations the four-corner strip matched dense pre-filter edges within 3.5 × 10⁻¹² px. Corrected age error stayed below 2.3 × 10⁻¹² s. Two triangles suffice for the unsplit silhouette |
| **J3 · Wrong depth** | The same strip with radial endpoint compression differed from pointwise proxy depth by up to 2,339.785 m. A separate test at 71,645 synthetic edge samples included 12 plane crossings. Forward-depth capping at 20,500 m without splitting missed by up to 7,327.231 m in that stress set. Splitting at the plane reduced error against the intended cap to 7.28 × 10⁻¹² m. These are different input sets. Neither test verifies occlusion beyond the cap or GPU depth precision |
| **J4 · Tail culling** | In `pilot_north` with 50 m/s headwind the body projects at x = 2,105.57 at +132 s and has faded completely at +192 s. Ice aged 75 s is visible geometrically at x = 1,275.37 and 1,796.08 respectively. Cull the two independently |
| **J5 · Lost visual history** | [Main](../../../../app/main.gd) retains post-edit sky data and clears scenario provenance on restore. The [checkpoint](../../../../app/app_state/sky_checkpoint.gd) lacks the initial traffic key and original upper wind. Keep unverifiable restores hidden. Require explicit visual context for exact replay |
| **J6 · Stale material** | `_refresh_sky` can consume the [cloud update](../../../../app/render/atmosphere.gd) before the next frame. Invalidate by revision even on pause. A single [layered cloud](../../../../app/render/sky.gdshader) can transmit 2% at maximum alpha. Test the proposed zero-contribution threshold while the camera and clock remain stationary |

## Decision still requiring hardware

The [historical scene budget](../../../../tools/scenery/scene_budget.json) records 362 pilot draws against a limit of 360 before adding the meadow, on a particular 720p Compatibility capture. It cannot demonstrate spare room today. Compare identical tapes in both orders with actual backend identity, native class calls, CPU and GPU timings, allocations, total primary and secondary draws, source triangles, first-use stalls and the worst individual frame. Include the 800 ms cold-build target from [Gate SC](../../../SCENERY-PLAN.md#remaining-work). Require owner review of a moving RC aircraft before changing defaults. No existing scene allowance or physics gate changes here.
