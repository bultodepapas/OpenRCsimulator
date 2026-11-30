# Turbine measurement and qualification

**Scope:** observations and acceptance for the identified Vantage Jet / 2017 non-BL P100-RX installation. The [implementation plan](../plans/turbine-realism.md) owns mechanisms and AV status; the [AV-18 register](../research/turbine-realism/AV-18/README.md) owns publications and source applicability. These numerical/physical thresholds are **proposed engineering targets**, not achieved results or manufacturer accuracy claims. The independent software fixtures can run before physical observations are available.

## Measurement campaign

Physical operation belongs to the owner/qualified operator following manufacturer procedures. This guide specifies the evidence to collect.

| Campaign | Required observations and purpose |
| --- | --- |
| Configuration | Engine/ECU/firmware and actual response presets; fuel/oil convention; dry inventory, tank/pickup/inlet/tube geometry; calibrated ambient conditions. Prevent cross-variant or installation ambiguity. |
| Steady bench | Randomize 0/10/25/50/75/90/100% commands, with at least three repeat runs; measure actual RPM, force, fuel and EGT. Separate command, thrust and fuel maps. |
| Dynamic bench | Idle→25/50/100%, 25→75%, 50→100% and reverse steps; reversals while spooling; biased low-amplitude sinusoids and ramps; cold/warm starts, normal stop and emergency cut. Separate transport, ECU, rotor and thrust timing. |
| Installation | Paired bare/fitted inlet and tube at matching settings/conditions; keep installation loss separate from airframe drag. |
| Feed/supply | Instrumented interruptions of stated duration with supply voltage/flow; identify buffering before admitting advanced faults. |
| Aircraft balance | Same hardware at full/half/reserve/empty: scales, CG and where available inertia. Do not rebalance between fills. |
| Flight | Synchronized radio/ECU/airspeed/altitude, known maneuvers, mass/fill/weather and configuration; compare installed response and energy. |

Target thrust sampling **≥200 Hz** and timestamp the command edge independently. Record the ECU's real update rate; repeated/interpolated values are not new observations. Acquire RPM/demand/EGT at the fastest documented real rate and report stale intervals/quantization. Gravimetric fuel measurement is valid with stated temporal resolution; pump voltage is not measured fuel flow.

Calibrate force zero/gain before and after. Bound stand dynamics/tare, scale error, ambient drift and timing skew; state sensor locations. Preserve unchanged raw series, calibration/synchronization metadata and discarded-run reasons. Document filter phase/group delay so filtering does not erase the response. Use actual mixture density for volume conversion.

Fit steady maps, then dynamics at fixed conditions, then thermal/cutoff, then installation/ambient corrections. Hold out **whole runs, days or conditions**, not random rows from an autocorrelated run. Digitized plots can bound behavior with pixel/time uncertainty; they are not precise raw calibration data. Publish parameter intervals, correlations, sensitivity and identifiability limits: RPM alone cannot identify thrust, fuel, pump and compressor efficiency.

Proposed measurement order is response/static/fuel maps, installation loss, tank mass properties, thermal/cutoff, ambient maps, then rotor sense/inertia and advanced feed behavior. This is an engineering prioritization by expected effect on go-around height, mission fuel and trim/CG, not an owner-approved campaign.

## Metrics and investigation grid

For a measured transition from steady `F0` to `F1`, use `z=(F-F0)/(F1-F0)`. On up/down steps, measure latency and t10/t50/t90/t95 from the recorded **command edge**. The duration t90−t10 is a separate metric. Absolute 5%/95% rated-thrust crossings apply only when the source uses those definitions. Require a declared sustained crossing/settling dwell against noise, and report command, RPM and thrust timing separately.

The existing [response reducer](../../research/avanti-s/av18/response_metrics.py) handles explicit edge/endpoints, dwell, sample gaps and uncertainties; [its tests](../../research/avanti-s/av18/test_response_metrics.py) preserve analytic controls. Its ready-made `transition_duration_10_to_95_progress_s` reports t95−t10. Compute t90−t10 from its separate progress-90 and progress-10 crossings for that metric. Match its actual input schema rather than inventing time origins.

Investigation grid:

- Stopped/cold/warm/idle and 25/50/75/100% RUN; major up/down pairs and command reversals at **0.25/1/2 s**.
- Fuel full/half/reserve/unusable; axial flow **0/20/40/60/70/85 m/s**; both signs of sideslip/body rotation.
- Ambient **0/15/35 °C**, illustrative field elevations **0/1500/2500 m**, equal-density/different-pressure-temperature and uniform-wind Galilean cases.

These points are not certified envelopes. Unsupported combinations retain an experimental label or an explicit domain refusal.

## Acceptance gates

Apply the same identified configuration and independent reference to baseline and candidate. Proposed physical tolerances require discriminating observations; if uncertainty is too large, improve the measurement or narrow the claim. In-domain fitting never validates extrapolation.

| Gate | Required proof / proposed threshold |
| --- | --- |
| Data and units | Exact conversions/source endpoints; ordered finite tables and valid shapes/identities. Reject malformed modules and numeric strings/null/booleans used as physical quantities. |
| Governor | Constant-target unrestricted lag matches its analytic solution within float64-scaled tolerance; rate limits and reversals remain finite without hidden overshoot. |
| Numerical refinement | Compare **120/240/480/960 Hz** to an independent refined reference. At 240→480, representative smooth RPM/thrust/fuel changes **≤1%**, selected flight measures **≤2%**. Report absolute near-zero errors; do not presume RK4 order across events. |
| Events | Analytic exhaustion/timeout timing within **0.1 ms**, or a stricter justified local bound; no negative committed fuel, duplicate event or lost remainder. Verify simultaneous order and report absolute timestamp rounding separately. |
| Mass and geometry | Independent mass/first-moment/full-tensor results, positive principal inertias and symmetry; no structural/render/contact datum jump or duplicated fuel. |
| Conservation | Known-answer open-system and gyro/mount cases below; no artificial acceleration from co-moving loss or double-counted reaction. |
| Lifecycle | Every mode's success, abort/fault and rejected transition; pause/reset/reload/checkpoint/trace continuation across starts, cuts, exhaustion and cooling. |
| Steady physical fit | Thrust error **≤max(0.15 N, 5% of measured thrust) plus combined expanded uncertainty**; measurement uncertainty **≤half the target band**. Catalog endpoint checks are a separate nominal verdict. |
| Dynamic physical fit | Held-out thrust RMSE **≤3%** and peak error **≤7.5%** of the tested thrust span; t10/t90/t95 error **≤max(0.15 s, 10% of measured elapsed time)**. Report each operating bias, not only aggregate error. |
| Fuel physical fit | Integrated consumption error **≤5% per held-out mission/steady bin**, with density/scale/timing uncertainty. Evaluate reserve and exhaustion timing separately. |
| Thermal physical fit | Held-out EGT RMSE **≤25 K**, plus correct guard/start/cooling times. Sensor-lag tuning cannot conceal wrong heat history. |
| Flight physical fit | Matched-build acceleration/climb/trim/endurance within observation uncertainty declared **before tuning**. Pilot delayed-power/recovery ratings and input evidence are separate acceptance. |
| Performance | Use the authoritative [Gate P](../../ROADMAP.md#execution-order-and-release-gates): **≤500 µs per complete tick at p95 of 120-tick batch averages**, per aircraft/regime. Report p50, individual-tick tails and event cost separately. Investigate repeatable **>5% baseline regression** on an idle accepted target host; serialize timing work. |
| Compatibility and delivery | Inactive configurations preserve complete trajectories/state; affected generators/schema/fleet, full suite, fresh-clone and actual export checks accompany runtime integration. Follow [verification scope](../tools/shared.md#verification-scope). |

### Independent known-answer fixtures

1. Exponential governor and a constant-rate saturated transition, with reversal before settling.
2. Constant net force `F`, depletion `k`, no drag/gravity: `m=m0-k*t`, `v-v0=(F/k)*ln(m0/m)`. Net thrust already includes relative exhaust momentum; an added rocket term must fail.
3. Zero-force co-moving mass departure produces no translational acceleration. A freely spinning annular mass draining at local rotational velocity gains no artificial spin from an isolated `I_dot` term.
4. Independent two-mass/box CG and tensor, symmetric fuel removal, off-axis tanks and fixed-datum/moving-CG equivalence.
5. Known intake/nozzle arms, wind-translation invariance, signed stage gyro and no hot RUN thrust from a noncombusting starter.
6. Closed-form constant-flow exhaustion before/at/after a tick boundary, simultaneous events and no repeated consumption after cutoff.
7. Rejected k2/k4 derivative or endpoint projection restores body, engine, fuel, mass properties, modes/timers and weather exactly.

### Deliberate defect controls

Use disposable copies and a valid unmutated control. Demonstrate detection of each intended defect: instantaneous RPM cut; endpoint RPM substituted for stage RPM; duplicate fuel inventory; ml/min treated as kg/s; throttle-driven consumption; stale restored mode/timer; double ram drag; hot map on cold/starter state; lost event remainder; doubled density correction; unsupported relight accepted.

## Flight comparisons

Hold aircraft build, input tape, configuration and environment constant where the comparison permits it.

| Scenario | Observe |
| --- | --- |
| Idle/full-power at several speeds | RPM/thrust delay, along-path acceleration, thrust-arm pitch, trim, airspeed and groundspeed. |
| Go-around from sustained idle and modest power | Height loss, minimum airspeed, time to positive excess power and command clipping; no invented boost. |
| Approach energy reduction and throttle blips | Idle residual thrust, drag/descent, overshoot and command reversal during spool response. |
| Full/half/reserve with fixed hardware | Mass/CG/tensor, stall/trim, climb and maneuver acceleration. |
| Constant power and representative missions | Consumption, usable remainder, exhaustion and post-cut glide. |
| High/low speed and sideslip | Installed force budget/domain limits; no drag compensation for unsupported inlet physics. |
| Hot/high and wind | Shared ambient state, operating point, controller limits and deterministic input history. |
| Engine-off and attempted relight | Rundown, altitude loss, permissions and timeout; no guaranteed recovery. |
| Taxi/takeoff/landing with AV-09/F | Contact, flaps, rollout and go-around under separately qualified ground/aero assumptions. |

Evidence belongs in the [implementation plan's step records](../plans/turbine-realism.md#14-verification-and-evidence), with full identities, sample timing, uncertainty, complete outputs and explicit limits. A simulator trace is a software observation; physical acceptance requires independent measurements.
