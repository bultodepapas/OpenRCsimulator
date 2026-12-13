# Can flight statistics support aircraft achievements?

**UI-FS-07 · Source audit · 12 December 2026**

[Statistics upgrade sequence](../../plans/flight-statistics-upgrade.md) · [Achievement plan](../../plans/aircraft-achievements.md) · [Current behavior](../../FLIGHT-STATISTICS.md) · [Metric contract](../../plans/flight-statistics.md#3-metric-dictionary) · [Audited revision d623cb04](https://github.com/bultodepapas/OpenRCsimulator/tree/d623cb04a0e0f580a1542076744a2a7e1f0c4bcf)

**Follow-up** · [Executable audit, corrected findings and timing data](45229b16-review.md) on `45229b16`. The ledger can support the first four Corsair finishes once the store and individual contributions are verified. A structurally readable total alone is insufficient. The blimp needs a separate observer.

This review followed the production calls, validators, fixtures and existing performance reports at the revision above. Source findings below are reproducible paths or missing contracts. They are not claims that a player encountered the issue. The arithmetic experiment ran separately. Godot, GPU captures, hardware profiling, upgrade and human acceptance were not run for this audit.

## What is recorded today

[AppRoot](../../../app/app_root.gd#L4501-L4520) attaches the observer after launch. The [fixed-wing adapter](../../../app/statistics/fixed_wing_adapter.gd) reads accepted endpoints. The [detector](../../../app/statistics/detector.gd) classifies flight and contact. The [service](../../../app/statistics/service.gd#L249-L332) updates records, then publishes detached semantic events. The [reducer](../../../app/statistics/reducer.gd#L143-L284) supplies Home, Statistics and the optional HUD. The [writer](../../../app/statistics/writer.gd) commits snapshots through the [store](../../../app/statistics/store.gd). Observation, aggregation and disk acknowledgement happen at different times.

| Measure | Stored evidence or reducer output | Suitable use |
| --- | --- | --- |
| M1 · Airborne time | Sum `airborne_seconds` for started flights, including saved active and partial intervals | Diamond and Liquid. Exclude elapsed menu time and time on supports. |
| M2–M3 · Starts and completions | Flight records, `start_kind`, `outcome=completed` | Separate takeoffs from air starts and full stops from touch-and-goes. |
| M4 · Average duration | Closed, fully observed rows and `average_count` | Descriptive. Never multiply a rounded average by all starts to recover M1. |
| M5–M6 · Successful landings and touch-and-goes | `full_stops + touch_and_go`, with separate counts | Gold. A confirmed touch-and-go is already included once. |
| M7 · Accidents displayed as crashes | `kind=crash`, at most one count per activity generation in the detector | Retain for compatibility. V1 covers terminal crashes, v2 adds survivable gear-up accidents and v3 adds qualifying component failure. A ground event may precede any flight. |
| M8 · Restarts | `kind=restart` after accepted lifecycle transitions | Distinguish a restart from an accident or an application crash. |
| M9 · Speed records | Validated maximum TAS and horizontal groundspeed, separately | Descriptive only. No speed incentive. |
| M10 · Touchdown success | Successful / (successful + failed), unknown contacts excluded | Show denominator and unknowns. An empty denominator is unavailable. |
| M11–M12 · Clean streaks | Current and best clean completions and airborne time | Hold new rewards until S7 is resolved. |
| **Proposed · Crashed flights** | Distinct positive-time, fully observed flight rows ending as `crashed` | Lava. Derive inside the reducer and display next to M7. No extra physical crash event or new persisted counter. |

The three periods are session, lifetime and since reset. Pilot-wide and aircraft windows reset independently. Use aircraft lifetime for every award. The session overlay is deliberately smaller. History also includes IDs, sequence, times, configuration hash, rules, scenario and failure context where present. A configured failure does not prove activation. [View provenance](../../../app/statistics/record_view.gd) and [bounded event detail](../../../app/statistics/service.gd#L363-L384) matter for any future condition-based challenge.

### Aircraft coverage

Intersect [catalog entries](../../../app/app_state/aircraft_catalog.gd#L23-L184) with player-selectable, flyable fixed-wing IDs, then compare against [reviewed physical bindings](../../../app/statistics/profiles.gd) and the [fleet fixtures](../../../app/tests/test_flight_statistics_detector.gd#L119-L194). Ten selectable fixed-wing aircraft remain after excluding three hidden glow configurations and the helicopter.

| Review state at this revision | Aircraft | Consequence |
| --- | --- | --- |
| Reviewed wheel metadata · 7 | Jensen Ugly Stik, GP Extra 300S, Extra 300 Electric, P-51D, F4U Corsair, Vantage Jet, Turbo Lumber | Check the actual installation at runtime. Only the F4U gets the first content set. A matching map establishes classifier availability, not real-world validation. |
| Unreviewed wheels · 2 | `stik-electric-6s` and `guaro3d-twin-porter` | Do not promise landing rewards. Exercise each supported pack and actual clearance in S5. |
| Unreviewed hull · 1 | `moonrunner-x99`, including the historical `skywalker-x8` alias within its namespace | Keep gearless landing criteria separate. Review airborne credit independently. |
| Separate activities | `rc-blimp-5m`, rotorcraft, quad and ground vehicles | No equivalent fixed-wing statistics admission. A log file, elapsed timer or race result does not supply M1 or M5. |

The current guide calls out the electric Stik. Extend that warning to the Twin Porter and MoonRunner when updating player documentation. Keep disabled classifications visible as unavailable where relevant, without a locked card that cannot be earned.

## Repair order

**S1–S4 and S9–S12 block the first achievement release.** S5 and S13 qualify specific measurements. S6 governs historical credit. S7 and S14 cover streaks and speed separately. S8 covers performance. S15 covers history and reset presentation. Follow the [dependency order](../../plans/flight-statistics-upgrade.md). Each change should reproduce the case on the pinned base, preserve that fixture, then run it against the fix.

### S1 · Keep automation out of the player profile

**Source path.** [Bridge setup](../../../app/app_root.gd#L369-L372) and [store setup](../../../app/app_root.gd#L539-L544) are independent. The persistence predicate allows rendered default-preference sessions. In a debug build the requested [bridge](../../../app/debug/debug_bridge.gd#L247-L249) can [start an ordinary Home flight](../../../app/debug/debug_bridge.gd#L1283-L1303). The [attachment check](../../../app/app_root.gd#L4501-L4517) rejects trials but does not check the launch origin. Direct technical routes that leave before Home setup are different. This is a potential path when the launcher has not already isolated the profile.

**Fix and test.** Resolve the execution profile before opening statistics. Route automation, bridge, replay, scripted and test launches to memory or explicit disposable roots. Pass the same admission token through Home, random launch, restart and resume. Use a rendered debug build with default-style paths inside a disposable OS profile. Record file opens, directory contents and checksums before and after a bridge flight. Require zero player-store access, including lock creation. Repeat with an ordinary player flight as positive control. Preserve trial suspension and single reattachment.

### S2 · A live counter can outrun the save

**Source path.** [Ordinary ticks](../../../app/statistics/service.gd#L229-L246) do not mark every interval as a revision. [Worker completion](../../../app/statistics/service.gd#L595-L610) uses the event revision for dirty state. [Summary and query](../../../app/statistics/service.gd#L643-L682) can include newer seconds even when `save_pending` is false. The [lifecycle test](../../../app/tests/test_flight_statistics_lifecycle.gd#L164-L175) already demonstrates live time exceeding the joined snapshot. `changed` also fires on failed writes. The event bus fires before a durable write.

**Fix and test.** Expose a separate immutable saved view, use the joined writer result and its matching candidate, and handle synchronous finalization too. Use an open-instance token, pilot and store generation. The same tick may recur after Restart and the record sequence may stay unchanged while time grows. Start one tick before Diamond, delay the writer, advance 24 ticks and join. Provisional progress may cross, access must wait. Fail the next commit, discard the tail and reopen. Repeat with a successful retry. Include [failure after slot publication](../../../app/statistics/store.gd#L194-L211), where an uncertain return requires verified reconciliation before announcing anything.

### S3 · A scoped deletion can bring back a closed session

**Source path.** [Clean close](../../../app/statistics/service.gd#L768-L774) marks the row closed and leaves its ID. [Reopen](../../../app/statistics/service.gd#L89-L117) clears the service copy's current ID. [Deleting one aircraft](../../../app/statistics/store.gd#L214-L249) builds from the store copy. [The service](../../../app/statistics/service.gd#L742-L759) imports it again. An existing ID is enough for `_ensure_session` to return. The [schema](../../../app/statistics/schema.gd#L125-L139) checks membership but does not require this ID to be open.

**Fix and test.** Fly A and B, quit cleanly, reopen, delete A before flying, then fly B. B's earlier results must be lifetime-only. Require a fresh open ID, no append to a closed session, survivor equality and no new unlock message. Normalize session pointers whenever adopting a committed snapshot, distinguish clean historical pointers from current open sessions and enforce an open session at admission. Preserve the clean-exit format for older readers.

### S4 · Management may be enabled while deletion will refuse

**Source path.** A ground-only checkpoint may contain `active_context` without an active flight row. Reopen clears context in service memory, but [recovery](../../../app/statistics/service.gd#L89-L104) flushes only if it converted an active flight. [Discard](../../../app/statistics/service.gd#L545-L555) can also normalize only the service copy. [Management](../../../app/statistics/service.gd#L700-L714) can then be available while [the store](../../../app/statistics/store.gd#L784-L790) still considers the activity active.

**Fix and test.** Reproduce both paths with retained prior history. Normalize the last acknowledged snapshot under the existing writer lock, persist only that normalized state before allowing deletion, and expose retry on failure. Never save a discarded tail. Distinguish `refused` from `committed_pending` and `completed` by [receipt](../../../app/statistics/service.gd#L722-L761), even if the operation returns false. Kill between fence and cleanup, reopen and verify neither deleted rows nor rewards return. Test missing survivors and stale UI callbacks with [the deletion suite](../../../app/tests/test_statistics_delete_commit.gd).

### S5 · Unknown support is not a failed landing

**Source path.** An unreviewed [profile](../../../app/statistics/profiles.gd#L160-L187) can return `rest_height_m = -1`. The [GDScript sample](../../../app/statistics/fixed_wing_adapter.gd#L177-L182) and [C++ sample](../../../research/native-kernel/src/nk_stats_sample.hpp#L117) add it to the required clearance. At 0.25 m clearance this produces a −0.75 m threshold relative to the reference surface. An unsupported sample can clear this test too easily. Other gates still matter. [Synthetic detector tests](../../../app/tests/test_flight_statistics_detector.gd#L197-L235) inject clearance and cannot prove a real aircraft takes off early. [Statistics](../../../app/ui/statistics_screen.gd#L465-L496) can present zero landings when classification is unavailable.

**Fix and test.** Carry separate known/unknown flags for launch clearance, timing, landing and terminal outcome, with a reason. Require a reviewed reference height before using this expression. Keep air-start eligibility explicit. Exercise actual endpoints on level, sloped and raised terrain, each available pack, wrong geometry and the unknown hull. Check native execution with a positive call count and compare accepted results to reference. A [skipped native run](../../../app/tests/test_native_stats_sample.gd#L70-L75) or a bound object using fallback does not establish parity. Hold unqualified goals for that installation. Do not move physical laws into statistics.

**Boundary to characterize.** [First support](../../../app/statistics/detector.gd#L346-L365) opens an episode. Later samples add dwell. At 240 Hz record exact outcomes for 119/120/121 stable samples, 479/480/481 stop samples after qualifying stable support or 479/480/481 rearm samples and 239/240/241 samples at takeoff. State whether the first endpoint represents an elapsed interval. Freeze the convention before changing any detector rule. Verify one [success plus touch-and-go event pair](../../../app/statistics/detector.gd#L560-L579) yields one M5. Do not award from raw event count.

### S6 · Validate eligibility beyond file structure

**Source path.** [Schema v1](../../../app/statistics/schema.gd#L299-L347) checks type, range and closure flags. It permits a structurally valid row with ten full stops or a completed row with no stop. The reducer sums those fields. The current detector normally closes a flight at the first full stop. These are malformed-input cases, not observed detector output. Event detail may be truncated before 128 entries by the 64 KiB metadata limit. It is insufficient for reconstruction.

**Fix and test.** Add a versioned contribution check after structural validation. Require a recognized rules contract, one stable aircraft identity and unique record IDs. Under current rules require exactly one full stop for a completed flight and zero otherwise. Check physically possible counts against the applicable [rule thresholds](../../../app/statistics/rules.gd#L9-L16). For the default 240 Hz profile, launch confirmation needs 240 airborne ticks and each successful touch-and-go needs at least 480 more for rearm. A necessary lower bound is `airborne_ticks >= 240 + 480 × touch_and_go`. First check `airborne_ticks >= 240`, then compare the count to the integer quotient of the remainder by 480. An abandoned one-second flight claiming ten touch-and-goes must fail. A real ten-touch flight needs at least 21 unsupported seconds plus its supported intervals. Derive the bound from the actual rules for other versions. Reject inconsistent outcomes for credit and report excluded coverage. Test duplicate event revisions, missing optional events, omitted detail, future versions and mixed valid/invalid rows. Keep verified unaffected contributions. Preserve the original history and never rewrite an old rule as v3.

Backfill only reviewed historical rule versions that document the metric and fixed rate. Include a valid historical F4U row even when modern provenance fields are absent. Label this “Recorded history” because earlier debug activity cannot always be separated retrospectively. Never infer new distinctions such as wind, assistance or repair status from absent fields. A missing version mapping needs explicit fixture review. Old statistics remain readable even when they cannot prove a reward.

### S7 · Streak logic needs independent fixtures

**Source path.** [The contract](../../plans/flight-statistics.md#3-metric-dictionary) preserves a clean streak across a ground restart before a new flight. [The reducer](../../../app/statistics/reducer.gd#L238-L284) clears both streaks for every restart. It also sorts a closed flight at `end_seq` and a crash at its earlier `seq`. The crash resets the prior run before the final flight's time is considered. With 60 clean seconds and a 40-second flight ending in a single terminal crash, this can leave a best of 60 instead of 100. An earlier survivable accident makes the exact split more complex.

**Fix and test.** Compare two clean completions → ground Restart → one clean completion against the mid-flight Restart case. Treat the interrupted flight outcome as the break and avoid a second break from a redundant restart marker. Require independent handling of gaps and partial records. Verify that the final clean interval before a crash contributes exactly once. Where a legacy row cannot locate the first incident, label that split unknown. For future precise streaks record the accepted pre-incident airborne ticks in bounded validated evidence. Never reconstruct them from a truncated event list. Verify cold reduction and live [summary deltas](../../../app/statistics/service.gd#L659-L682) after a survivable accident.

### S8 · Large histories and package upgrades remain open

[Existing measurements](../../FLIGHT-STATISTICS.md#verification-and-remaining-qualification) report 3.118–5.802 seconds for five individual synchronous commits at 10,000 records on the cited Windows setup. The [optimization review](../optimization-roi-review-2026-12-04.md) distinguishes cheap warm Home summaries from cold validation. [A10](../../plans/flight-statistics.md#11-measurable-acceptance-criteria) still requires no commit-induced main-thread stall above 2 ms. The historical numbers are not new measurements.

- Benchmark 0, 1,000 and 10,000 flights with up to 100,000 detailed events across flights. Measure open, first card, first history page, warm aircraft switch, checkpoint, final save, reset and deletion separately. Report p50/p95/p99, worst main-thread stall, allocations and bytes written. Include 100 repeated transitions and an intentionally slow writer.
- Keep the existing 100,000-record, 10,000-session and 64 MiB snapshot bounds. Test the first applicable limit and an oversized candidate without losing prior data. Start with one verified pass for all models. Do not call full `query` per card or expose the mutable ledger as trusted data. Keep any mutable projection out of [the shallow snapshot](../../../app/statistics/service.gd#L583-L592).
- Measure worker queue delay separately from disk time. The roughly five simulated seconds between checkpoint requests do not guarantee a five-second loss bound. Preserve the single writer and forward-only deletion recovery when moving final saves off-thread. Stop at the old verified view on failure. Test Windows and Linux lock recovery and conservative macOS read-only behavior, including unsupported-schema protection.

## Follow-up review

S9–S15 were traced at [cf1e9bfb](https://github.com/bultodepapas/OpenRCsimulator/tree/cf1e9bfb4d9d6859efe80ff1daaccff2d8f4105c). The reviewed statistics implementation is unchanged on [main at 1a9c2ea3](https://github.com/bultodepapas/OpenRCsimulator/tree/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453). These are source findings and proposed regression cases. Runtime reproduction remains open.

### S9 · Unsupported snapshots can reach the UI before fence selection

**P0 · Source risk.** A valid outer frame with a [future codec or schema](../../../app/statistics/store.gd#L441-L462) can return a payload before the inner checksum and schema checks. [Slot enumeration](../../../app/statistics/store.gd#L400-L411) returns early. [Open](../../../app/statistics/store.gd#L74-L94) assigns this data before selecting verified deletion survivors. The [service](../../../app/statistics/service.gd#L63-L72) treats a nonempty payload as available. [Aircraft choices](../../../app/statistics/service.gd#L685-L697) can expose old identities. A future codec carrying a current-schema ledger can also reach queries. Read-only access alone does not protect deleted history.

**Test.** With an active fence and prepared survivors, put pre-deletion rows in a future codec in slot A, then B. Repeat with a future schema, good and bad inner digests, a second reader and no fence. Require an opaque unsupported status, zero exposed rows or names and unchanged snapshot, survivor and fence bytes. Replace the raw-data expectation in [the current fixture](../../../app/tests/test_flight_statistics_store.gd#L190-L208) explicitly. Retain its overwrite protection. A supported container with an unknown row classification version remains an S6 coverage issue.

### S10 · A background save can race the discard decision

**P0 · Source risk.** [End processing](../../../app/statistics/service.gd#L507-L528) calls [ingest](../../../app/statistics/service.gd#L318-L332), which can schedule a checkpoint. Rollback restores the flight state but leaves the request pending. [Retry after five seconds](../../../app/statistics/service.gd#L625-L638) can allow [the service loop](../../../app/statistics/service.gd#L559-L574) to run while [the pilot decides](../../../app/app_root.gd#L4534-L4595). A simulation hold alone cannot serialize this decision.

**Test.** Save one tick short of a reward, cross it, fail finalization before publication, restore writability and leave the dialog open for more than five seconds. Count writer starts. Require zero during the decision. Discard and reopen at the prior prefix. Repeat with Retry, Cancel, double confirmation and a stale completion from an older request.

### S11 · Publication can succeed before an operation reports failure

**P0 · Corrected after reproduction.** [Publication](../../../app/statistics/store.gd#L202-L209) can succeed while [reset](../../../app/statistics/service.gd#L705-L719) returns failure. The [interruption hook](../../../app/statistics/store.gd#L1099-L1106) also disables writes. The attempted successor was refused and a fresh open retained the new epoch. Separately, after a **successful** reset, a writable [commit](../../../app/statistics/store.gd#L149-L179) accepted a prior snapshot with the same sequence and retained IDs, reverting the epoch. This demonstrates a missing guard at the store boundary. A player-facing race remains unproven. See [S17](45229b16-review.md#s17-save-transitions).

**Test.** Interrupt a pilot reset after publish. Attempt a checkpoint with the prior epoch, then retry the same reset. Require reconciliation under lock before any successor, one epoch increment after reopen and no duplicate response. Repeat for aircraft reset, final save, recovery and each deletion receipt state. An acknowledged fence always wins.

### S12 · Valid readback can belong to a different candidate

**P0 · Hardening case.** [Normal readback](../../../app/statistics/store.gd#L183-L199) checks validity and generation. [Deletion](../../../app/statistics/store.gd#L263-L273) additionally checks survivor equality. At `after_snapshot_temp_write` substitute an independently valid frame with the same pilot, generation and record IDs but a different epoch. Let the hook continue. Require a canonical content match before removing the inactive slot. Preserve both prior slots and publish neither the intended nor the substituted projection on mismatch.

### S13 · The first unsupported tick can span two sorties

**P1 · Source risk.** [Takeoff](../../../app/statistics/detector.gd#L321-L343) resets its cursor on support. [Full stop](../../../app/statistics/detector.gd#L427-L448) can return to ground-ready without clearing it. If the very next endpoint is unsupported, the [next event](../../../app/statistics/detector.gd#L534-L542) can carry the prior loss-of-support tick. [Failure attribution](../../../app/statistics/service.gd#L273-L284) uses that boundary.

**Test.** Follow the final stop endpoint with 240 clear samples. Repeat with one extra supported tick. Assert the true second start, pre-start and in-window failure ownership, backfilled time and unchanged generation-wide accident behavior. Reset only sortie-local state at closure.

### S14 · Speed exclusion needs a two-sided test

**P1 · Contract gap.** [M9](../../plans/flight-statistics.md#valid-speed-policy) excludes samples on both sides of an impulse. [Reference collection](../../../app/statistics/detector.gd#L645-L666) and [native collection](../../../research/native-kernel/src/nk_stats_speed.hpp#L61-L82) clear the previous window and can collect again immediately. [Delayed publication](../../../app/statistics/detector.gd#L754-L770) cannot remove an already included post-incident sample.

**Test.** Use 240 launch ticks, an unsupported nonterminal incident at 241 and 120 stable valid samples. Track the membership of the first mature candidate for each speed. Vary samples at ±59, ±60 and ±61 ticks. Test another impulse inside the exclusion and restore midway. Freeze the endpoint convention before updating both implementations. No speed-based reward depends on this repair.

### S15 · History detail and pilot breakdown need their own scope

**P1 · Source and design gap.** [History](../../../app/ui/statistics_screen.gd#L711-L746) feeds individual records to [a formatter](../../../app/ui/statistics_screen.gd#L1029-L1035) expecting aggregate active and partial counts. Use the [row fields](../../../app/statistics/reducer.gd#L201-L214). Also, [selecting an aircraft](../../../app/statistics/reducer.gd#L53-L60) chooses its own epoch. Reusing that query to break down a pilot-wide counter would combine different windows.

**Test.** Inspect active, recovered partial, interrupted and complete rows. Fly A, reset A, fly A and B, reset pilot, then fly both. Pilot breakdown rows must share the pilot cut. The standalone A view keeps its own cut. Compare additive metrics against the parent and compute rates, means, maxima and streaks using their own definitions.


## Time at the threshold

[The detector](../../../app/statistics/detector.gd#L152-L164) adds float64 intervals and backfills observed takeoff time. [The screen](../../../app/ui/statistics_screen.gd#L1057-L1066) rounds seconds for display. Neither the rounded label nor a raw floating-point comparison is precise enough for an inclusive threshold.

| Binary64 experiment | Sum in seconds | Consequence |
| --- | ---: | --- |
| One 4,320,000-tick flight | 18,000.0000011945 | A direct comparison passes. |
| Five independently accumulated 864,000-tick flights | 17,999.99999984325 | The same time split five ways can fail. |
| One 17,280,000-tick flight | 71,999.99998862165 | A direct 20-hour check can be one tick late. |

Reproduce the arithmetic in JavaScript. This isolates rounding and makes no assumption that a 20-hour continuous flight is practical.

```js
function elapsed(ticks) {
  let seconds = 0
  for (let i = 0; i < ticks; ++i) seconds += 1 / 240
  return seconds
}
for (const n of [4320000, 17280000]) {
  for (const t of [n - 1, n, n + 1]) {
    console.log(t, elapsed(t), Math.round(elapsed(t) * 240))
  }
}
console.log(5 * elapsed(864000))
```

**Proposed comparison for schema v1.** For recognized 240 Hz flight rows use the already validated nonnegative seconds. Multiply the original row value by 240 and require a residual within 0.05 tick of the nearest integer **before** applying any cap. Keep the sum of accepted integer ticks in a checked 64-bit accumulator. Clamp only the displayed progress to each threshold. An off-grid value such as `72000 + 0.5/240` must still fail. At schema limits, even 100,000 rows of 315,576,000 seconds each sum to 7,573,824,000,000,000 ticks, within signed 64-bit range. This tolerance is a proposed legacy conversion check. It exceeds the largest absolute residual in the six boundary probes (under 0.003 tick) and is below half a tick. It cannot establish provenance on its own. Exclude off-grid or unknown-rate values from time credit with a reason. Preserve their display and the raw M1 sum. Never apply a seconds-wide epsilon, round minutes per flight or round the final display up to a locked threshold.

**Partition check performed.** In a separate JavaScript calculation, all 42 combinations recovered the intended integer total. Use each target at −1, 0 and +1 tick. For each total N, split it across k = 1, 5, 20, 50, 200, 500 and 10,000 flights. Let q be the integer quotient and r the remainder of N divided by k. Use the loop above for q ticks, then add one more interval for the r longer flights. Apply the grid check and nearest integer to each duration, multiply by its number of flights and add. Reject the off-grid half-tick case above. These results exercise arithmetic only.

Repeat in the simulator across takeoff backfill, save/reopen, a partial flight and a long single flight. For future non-240 Hz families or stronger provenance, persist integer intervals and the rate in a separately reviewed, migration-tested record extension. Count only the exact same accepted intervals as M1 and keep versioned restore behavior. No new field is needed for the initial fixed-wing proposal.

## Verification handoff

Start with [eligibility](../../../app/tests/test_flight_statistics_eligibility.gd), [lifecycle](../../../app/tests/test_flight_statistics_lifecycle.gd), [reset and aliases](../../../app/tests/test_flight_statistics_resets.gd), [store](../../../app/tests/test_flight_statistics_store.gd), [writer](../../../app/tests/test_flight_statistics_writer.gd), [terrain](../../../app/tests/test_flight_statistics_terrain.gd) and [deletion UI](../../../app/tests/test_statistics_delete_ui.gd). Extend these suites with the failing paths above. Follow the [checked runner and integration scope](../../tools/shared.md#verification-scope). Keep player data isolated.

Ship only after identical accepted inputs give identical physics checkpoints and compatible replay with observation on and off, each installed classifier path is exercised, the [award acceptance cards](../../plans/aircraft-achievements.md#acceptance-cards) pass, and the parent release gates have actual evidence. Track storage, UI comprehension, aircraft handling and hardware results independently.
