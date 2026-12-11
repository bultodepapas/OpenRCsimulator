# A matching flight can still stop early

**NK-6d / SF / FUEL · numerical finding · 54cab7a4**
[Return to the audit](README.md) · [Reproducer](../../../research/performance/godot-native-2026-12-11/glow_probe.gd) · [Seven observations](glow.json) · [Work sequence](../../plans/godot-native-boundaries.md)

The 55AX runway fuel test failed at attempt **2,210** in the C++ driver, the script driver over the native stage and the full script reference. Both driver paths over the same native stage agreed byte for byte. The test is designed to verify agreement and can succeed even when a trajectory stops early. Preserve that parity check and add a separate completion assertion for this case.

The [prior NK-6d report](../native-kernel/NK-6d/README.md#L85-L96) recorded the failure on Windows and suggested a mismatch between time and RPM tolerances. A Linux reference trace now shows the bracket reached **one representable time increment**. The fourth RK stage switches between static hold and moving friction across that interval. More root iterations cannot supply an interior binary64 time.

See the [expanded fuel sweep and controlled trial changes](math-review.md) for three more failing margins and the [separate near-tie analysis](tie.md) for timing semantics.

## Fleet result

The [native tick driver suite](../../../app/tests/test_native_tick_driver.gd#L74-L131) passed 1,995 checks. A first run hit the external 225 s timeout during the negative controls. A full retry with a 1,000 s allowance finished. Its 89 logged flight pairs span 13 airframe IDs and 18 configurations including pack variants. `xcell-60-research` did not prepare as fixed wing. One declared event case on `moonrunner-x99` did not fire from that start. The test uses two native-stage sessions, toggling native integration on only one. Their [snapshots](../../../app/tests/test_native_tick_driver.gd#L171-L184) include contact bookkeeping.

| Scenario | Pairs | Paired attempts | Native requests | Native answers | Stage calls per arm |
| --- | ---: | ---: | ---: | ---: | ---: |
| Takeoff including weather variants | 28 | 39,755 | 39,753 | 39,753 | 197,916 |
| Landing | 18 | 16,795 | 16,795 | 16,795 | 67,180 |
| Throttle cut | 18 | 25,920 | 25,920 | 25,920 | 169,728 |
| Fuel | 7 | 16,610 | 16,610 | 16,609 | 66,786 |
| Rotor stop | 10 | 24,000 | 24,000 | 24,000 | 230,566 |
| Battery | 5 | 12,000 | 12,000 | 12,000 | 126,280 |
| Gear cycle | 3 | 5,751 | 5,751 | 5,751 | 23,004 |
| **Total** | **89** | **140,831** | **140,829** | **140,828** | **881,460** |

Sum `ticks`, `kernel_ticks`, `kernel_answers` and the first element of `stage_calls` over the [NK6A_FLIGHT records](../../../app/tests/test_native_tick_driver.gd#L309-L352) grouped by scenario. Both stage totals agreed, the other arm made no whole-tick kernel calls and there were zero snapshot mismatches. The two Extra 300 Electric takeoffs each recorded one attempt without a kernel call. The one unanswered native call was the 55AX fault. Attempt counts include terminal iterations. Do not infer a production acceptance rate. The stage count exceeds four times the attempts by 318,136, substantial work from refinement and event trials in these deliberately demanding scenarios. Preserving that refinement matters more than minimizing the count.

## Isolated fuel test

Use the [fuel initialization](../../../app/tests/test_native_tick_driver.gd#L272-L305) on the runway in calm conditions at full throttle. Initial total fuel equals line inventory plus unusable mass plus the margin below. The test edits a prepared state. No frequency estimate in user flights follows.

| Aircraft | Margin above reserve | Driver | Fuel exhaustion and engine stop | Rotor stop | Last accepted tick |
| --- | ---: | --- | ---: | --- | ---: |
| 55AX | 0.20 g | Native | 502 | Refused at 2,210 | 2,209 |
| 55AX | 0.20 g | Script with native stage | 502 | Same refusal | 2,209 |
| 55AX | 0.20 g | Full script, with and without tracing | 502 | Same refusal | 2,209 |
| 55AX | 0.19 g | Native | 488 | 2,158 | 2,400 |
| 55AX | 0.21 g | Native | 516 | 2,262 | 2,400 |
| 61FX | 0.20 g | Native | 437 | 2,217 | 2,400 |

Both native-stage digests match each other. The reference digest differs from the native-stage digest but matches its instrumented peer. The trace wraps [the resource step](../../../app/physics/glow/flight.gd#L733-L742) only for the extra reference run, adding logging to an in-memory copy of the [locator](../../../app/physics/resource_event_step.gd#L254-L315). The full script reference enters the failing trial at **0.5486215591 RPM**. The locator returns `event failed time and surface residual bounds` for `rotor_stop`. The policy returns a one-element NaN sentinel. [Simulation](../../../app/sim/simulation.gd#L625-L633) exposes a generic integrated-state error that also mentions the quaternion. The traced reason rules out diagnosing the message alone as a quaternion bug.

## Why the root search runs out of time values

The [surface](../../../app/physics/glow/flight.gd#L326-L336) measures RPM. Acceptance requires both a bracket no wider than 10⁻¹² s and an upper-side absolute residual at most 10⁻¹⁰ RPM. The C++ [limits](../../../research/native-kernel/src/nk_tick.hpp#L789-L794) and [acceptance loop](../../../research/native-kernel/src/nk_tick.hpp#L986-L1027) follow the same rule.

- At an offset near 0.0022032029130966 s the bracket width **computed before formatting** was 4.336808689942 × 10⁻¹⁹ s. That is 2⁻⁶¹ s, one binary64 spacing in this binade. Decimal printing rounds the individual endpoints, so use the logged width. The [proposal](../../../app/physics/event_bracket.gd#L15-L21) correctly refuses a midpoint that rounds to an endpoint.
- The lower and upper residuals were +0.09143043031315 and −2.08656179 × 10⁻⁸ RPM. The time test passed, but the upper residual was about **209 times** the allowed magnitude.
- In the last reference trials the fourth stage evaluated exactly 0 RPM with slope 0, and −1.11022 × 10⁻¹⁶ RPM with slope −248.993274206 RPM/s. [The coupling](../../../app/physics/glow/flight.gd#L625-L653) uses static hold at exactly zero under this load, but follows moving friction below zero for a trial. Compare the [C++ counterpart](../../../research/native-kernel/src/nk_glow_coupling.hpp#L54-L124). Internal native stage values were not traced.
- [RK4](../../../app/physics/integrator.gd#L30-L42) weights the fourth derivative by `h/6`. The implied endpoint change is `0.0022032029130966 × 248.993274206 / 6 ≈ 0.09143045118 RPM`. The observed residual jump was 0.09143045118 RPM. The moving-side derivative also varies slightly between positive and negative trial RPM. Simply changing one equality check would need additional evidence.

## Separate correction and validation

1. **Preserve the failing witness.** Keep the original refusal and rollback in a diagnostic fixture. Add a completion test independent of parity. Require each event once, no silent extra tick, nonnegative committed RPM, no invalid transition, correct stop counters and 2,400 completed ticks for the intended corrected case.
2. **Test a continuous pre-stop trial law.** During a step beginning in positive rotation, evaluate a consistent moving-side continuation for all RK trial stages as they approach or overshoot zero. Preserve the incoming segment's physical limit. Project zero once on the accepted event. Start static hold and breakaway only in the subsequent stopped regime. Include exact-zero intermediate stages and near-zero values on either side. Keep the existing reverse-rotation domain check for a genuinely stopped rotor.
3. **Preserve the general solver.** Do not globally loosen residual bounds, increase trial caps, discard a negative value or silently clamp the state. Compare a model-specific tolerance separately only with a physical error bound. Record event-time, angular momentum, torque reaction, energy, remaining fuel and downstream trajectory changes. Prove bounded work under simultaneous fuel, contact and stop events.
4. **Qualify the law separately from speed.** Sweep the margin across 0.19–0.21 g at 1 mg spacing and use adjacent floating-point values at failing boundaries. Include the other glow aircraft, rest, restart, propeller breakaway and malformed inputs. Run [resource](../../../app/tests/test_resource_event_step.gd), [event counter](../../../app/tests/test_glow_event_counters.gd), native parity and replay checks. Obtain numerical and golden-flight review before changing the reference law or its C++ counterpart. No physics change is part of this audit.
